#!/usr/bin/env Rscript
# Messlauf zu M4 Punkt 8: Hierarchisches/empirisches-Bayes-Pooling ueber
# Jahre und Reserveklassen mit ausgewiesener Pooling-Unsicherheit.
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m4_eb.R [minimal|full] [n]
# Vergleicht im Vignettenbeispiel (Bewertung 2022, Ist 2023) die
# paperkonforme Baseline mit der harten M4-Buendelung (min_pool_size = 5) und
# dem optionalen EB-Prototyp (Punkt-Pooling ohne/mit in die Verteilung
# weitergegebener Posterior-Unsicherheit). Schreibt Zell-/Gruppen-/
# IBNR-Skalen-, Coverage-, Ranking-, Pool- und Metadatentabellen nach
# ergebnisse/. Defaults und Paper-Konformitaet bleiben unveraendert.
suppressPackageStartupMessages(library(sicr))
args <- commandArgs(trailingOnly = TRUE)
datensatz <- if (length(args) >= 1L) args[[1L]] else "minimal"
n <- if (length(args) >= 2L) as.integer(args[[2L]]) else {
   if (datensatz == "minimal") 5L else 2L
}
if (!datensatz %in% c("minimal", "full")) {
   stop("datensatz muss 'minimal' oder 'full' sein.", call. = FALSE)
}
if (is.na(n) || n < 1L) stop("n muss eine positive ganze Zahl sein.", call. = FALSE)

root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "M4.R"))
dir.create("ergebnisse", showWarnings = FALSE)

first_orig_year <- 1989L
reserve_classes <- c(1, 200001, 400001, 700001, 1400001)
if (datensatz == "minimal") {
   claims_data <- minimal_claims_data_xmpl
   pool_annuities <- minimal_pool_of_annuities_xmpl
   active_annuities <- minimal_active_annuities_xmpl
} else {
   claims_data <- claims_data_xmpl
   pool_annuities <- pool_of_annuities_xmpl
   active_annuities <- active_annuities_xmpl
}
base <- list(
   claims_data = claims_data,
   historic_indices = historic_indices_xmpl,
   first_orig_year = first_orig_year,
   last_orig_year = 2023L,
   threshold = 400000,
   expected_year_of_growing_large = 3,
   reserve_classes = reserve_classes,
   pool_of_annuities = pool_annuities,
   index_year = 2022L,
   index_gross_future = 0.03,
   index_re_future = 0.02,
   years_for_pools = 2014:2023,
   years_for_ibnr_pools = 2014:2023,
   start_of_tail = 17,
   end_of_tail = 50,
   lower_outlier_limit = -Inf,
   upper_outlier_limit = Inf,
   exposure = exposure_xmpl,
   active_annuities = active_annuities,
   age_shift = age_shift_xmpl,
   mortality = mortality_xmpl,
   reinsurance = reinsurance_xmpl
)

varianten <- list(
   fixed_min_pool_size_5 = list(min_pool_size = 5L,
                                min_pretail_tail_pool_size = 5L),
   eb_point = list(eb_pooling = list(uncertainty = FALSE)),
   eb_uncertainty = list(eb_pooling = list(uncertainty = TRUE))
)

res <- sicr_pool_threshold_calibration(
   base,
   variants = varianten,
   n = n,
   seed = 12345L,
   valuation_year = 2022L,
   views = c("claims", "gross")
)

prefix <- file.path("ergebnisse",
                    paste0("methode_m4_eb_", datensatz))

write.csv(
   cbind(data.frame(datensatz = datensatz, stringsAsFactors = FALSE),
         res$coverage),
   paste0(prefix, "_coverage.csv"), row.names = FALSE
)
write.csv(
   cbind(data.frame(datensatz = datensatz, stringsAsFactors = FALSE),
         res$ranking),
   paste0(prefix, "_ranking.csv"), row.names = FALSE
)
gruppen <- do.call(rbind, lapply(names(res$coverage_detail), function(nm) {
   do.call(rbind, lapply(names(res$coverage_detail[[nm]]), function(scope) {
      do.call(rbind, lapply(names(res$coverage_detail[[nm]][[scope]]),
                            function(view) {
         z <- res$coverage_detail[[nm]][[scope]][[view]]
         cbind(
            data.frame(datensatz = datensatz, variant = nm, scope = scope,
                       view = view, stringsAsFactors = FALSE),
            z
         )
      }))
   }))
}))
rownames(gruppen) <- NULL
write.csv(gruppen, paste0(prefix, "_groups.csv"), row.names = FALSE)

write.csv(
   cbind(data.frame(datensatz = datensatz, stringsAsFactors = FALSE),
         res$pool_summary),
   paste0(prefix, "_pool_summary.csv"), row.names = FALSE
)

eb_fit <- res$pool_groups$eb_uncertainty$eb
write.csv(
   cbind(data.frame(datensatz = datensatz, stringsAsFactors = FALSE),
         eb_fit$cells),
   paste0(prefix, "_cells.csv"), row.names = FALSE
)
write.csv(
   cbind(data.frame(datensatz = datensatz, stringsAsFactors = FALSE),
         eb_fit$groups),
   paste0(prefix, "_group_summary.csv"), row.names = FALSE
)
write.csv(
   cbind(data.frame(datensatz = datensatz, stringsAsFactors = FALSE),
         eb_fit$ibnr_scale),
   paste0(prefix, "_ibnr_scale.csv"), row.names = FALSE
)

write.csv(
   data.frame(
      datensatz = datensatz,
      data_origin = "example",
      valuation_year = res$valuation_year,
      backtest_year = res$backtest_year,
      n = res$n,
      seed_start = res$seed_range[1L],
      seed_end = res$seed_range[2L],
      variants = paste(names(res$variants), collapse = ";"),
      eb_method = eb_fit$metadata$method,
      eb_cells = eb_fit$metadata$n_cells,
      eb_groups = eb_fit$metadata$n_groups,
      eb_ibnr_mixture_size = eb_fit$metadata$ibnr_mixture_size,
      uncertainty_propagated = TRUE,
      default_changed = eb_fit$metadata$default_changed,
      elapsed_seconds = round(res$elapsed_seconds, 2),
      note = res$note,
      stringsAsFactors = FALSE
   ),
   paste0(prefix, "_metadata.csv"), row.names = FALSE
)

cat(sprintf("Datensatz: %s, Bewertung %d, Ist %d, n = %d, Seed %d..%d, Laufzeit %.2f s\n",
            datensatz, res$valuation_year, res$backtest_year, res$n,
            res$seed_range[1L], res$seed_range[2L], res$elapsed_seconds))
cat("Ranking (illustrativ, keine Default-Aenderung):\n")
print(res$ranking[, c("variant", "coverage_error", "pit_error", "score",
                      "mean_crps", "rank")], row.names = FALSE)
cat("Overall-Abdeckung:\n")
print(res$coverage[, c("variant", "scope", "view", "n_cells",
                       "coverage_50", "coverage_90", "coverage_95",
                       "pit_mean", "crps_mean", "sim_mean_total")],
      row.names = FALSE)
cat("EB-Gruppen (Schrumpfungsstaerke):\n")
print(eb_fit$groups[, c("pool_type", "group_id", "n_cells",
                        "n_informative", "mu_log", "between_sd_log",
                        "within_sd_log")], row.names = FALSE)
cat("Hinweis: ", res$note, "\n", sep = "")
cat("Vollstaendige Tabellen unter ", prefix, "_*.csv\n", sep = "")
