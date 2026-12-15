#!/usr/bin/env Rscript
# Kalibrierungs- und Validierungslauf zu M4: feste und adaptive
# Pooling-Schwellen, validiert mit der M3-Verteilungsabdeckung
# (distribution_coverage(): Intervallueberdeckung, PIT, CRPS) im
# Vignettenbeispiel (Bewertung 2022, Ist 2023).
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m4_adaptive.R [minimal|full] [n]
# Vergleicht die paperkonforme Baseline (keine Buendelung) mit festen
# Schwellen und adaptiven Schwellen aus adaptive_pool_threshold() (Ziel-
# relativstandardfehler, optional mit Obergrenze). Schreibt Abdeckungs-,
# Ranking-, Pool- und Schwellentabellen nach ergebnisse/. Alle Varianten sind
# optional; Defaults und Paper-Konformitaet bleiben unveraendert, keine
# automatische Uebernahme der Empfehlung und keine Kalibrierung auf
# Realbestaenden.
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
   fixed_min_pool_size_10 = list(min_pool_size = 10L,
                                 min_pretail_tail_pool_size = 10L),
   adaptive_rel_se_0_5 = list(adaptive_target_rel_se = 0.5,
                              adaptive_pretail_tail_target_rel_se = 0.5),
   adaptive_rel_se_0_75 = list(adaptive_target_rel_se = 0.75,
                               adaptive_pretail_tail_target_rel_se = 0.75),
   adaptive_rel_se_1_0 = list(adaptive_target_rel_se = 1.0,
                              adaptive_pretail_tail_target_rel_se = 1.0),
   adaptive_rel_se_0_5_cap10 = list(
      adaptive_target_rel_se = 0.5,
      adaptive_pretail_tail_target_rel_se = 0.5,
      adaptive_max_pool_size = 10L
   )
)

res <- sicr_pool_threshold_calibration(
   base,
   variants = varianten,
   n = n,
   seed = 12345L,
   valuation_year = 2022L,
   views = c("claims", "gross")
)

coverage <- cbind(
   data.frame(datensatz = datensatz, stringsAsFactors = FALSE),
   res$coverage,
   data.frame(n = res$n, seed = res$seed, stringsAsFactors = FALSE)
)
write.csv(
   coverage,
   file.path("ergebnisse",
             paste0("methode_m4_adaptive_coverage_", datensatz, ".csv")),
   row.names = FALSE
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
write.csv(
   gruppen,
   file.path("ergebnisse",
             paste0("methode_m4_adaptive_groups_", datensatz, ".csv")),
   row.names = FALSE
)

ranking <- cbind(
   data.frame(datensatz = datensatz, stringsAsFactors = FALSE),
   res$ranking
)
write.csv(
   ranking,
   file.path("ergebnisse",
             paste0("methode_m4_adaptive_ranking_", datensatz, ".csv")),
   row.names = FALSE
)

pool_summary <- cbind(
   data.frame(datensatz = datensatz, stringsAsFactors = FALSE),
   res$pool_summary
)
write.csv(
   pool_summary,
   file.path("ergebnisse",
             paste0("methode_m4_adaptive_pool_summary_", datensatz, ".csv")),
   row.names = FALSE
)

schwellen <- list()
for (nm in names(res$pool_groups)) {
   ig <- res$pool_groups[[nm]]$ibnr
   sg <- res$pool_groups[[nm]]$side
   if (!is.null(ig$adaptive_thresholds)) {
      schwellen[[length(schwellen) + 1L]] <- data.frame(
         datensatz = datensatz, variant = nm, pool_type = "ibnr",
         reserve_class = NA_integer_, dev_year = ig$adaptive_thresholds$dev_year,
         threshold = ig$adaptive_thresholds$threshold,
         stringsAsFactors = FALSE
      )
   }
   if (!is.null(sg$adaptive_thresholds)) {
      schwellen[[length(schwellen) + 1L]] <- data.frame(
         datensatz = datensatz, variant = nm, pool_type = "pretail",
         reserve_class = sg$adaptive_thresholds$pretail$reserve_class,
         dev_year = sg$adaptive_thresholds$pretail$dev_year,
         threshold = sg$adaptive_thresholds$pretail$threshold,
         stringsAsFactors = FALSE
      )
      schwellen[[length(schwellen) + 1L]] <- data.frame(
         datensatz = datensatz, variant = nm, pool_type = "tail",
         reserve_class = sg$adaptive_thresholds$tail$reserve_class,
         dev_year = NA_integer_,
         threshold = sg$adaptive_thresholds$tail$threshold,
         stringsAsFactors = FALSE
      )
   }
}
if (length(schwellen)) {
   schwellen <- do.call(rbind, schwellen)
   rownames(schwellen) <- NULL
} else {
   schwellen <- data.frame(datensatz = character(0), variant = character(0),
                           pool_type = character(0),
                           reserve_class = integer(0),
                           dev_year = integer(0), threshold = integer(0),
                           stringsAsFactors = FALSE)
}
write.csv(
   schwellen,
   file.path("ergebnisse",
             paste0("methode_m4_adaptive_thresholds_", datensatz, ".csv")),
   row.names = FALSE
)

cat(sprintf("Datensatz: %s, Bewertung %d, Ist %d, n = %d, Seed %d..%d, Laufzeit %.2f s\n",
            datensatz, res$valuation_year, res$backtest_year, res$n,
            res$seed_range[1L], res$seed_range[2L], res$elapsed_seconds))
cat("Empfohlene illustrative Variante nach Abdeckungs-/PIT-Score: ",
    res$recommended_variant, " (keine Default-Aenderung)\n", sep = "")
cat("Ranking:\n")
print(ranking[, c("variant", "coverage_error", "pit_error", "score",
                  "mean_crps", "rank")], row.names = FALSE)
cat("Overall-Abdeckung:\n")
print(coverage[, c("variant", "scope", "view", "n_cells", "coverage_50",
                   "coverage_90", "coverage_95", "pit_mean", "crps_mean")],
      row.names = FALSE)
cat("Poolgroessen:\n")
print(pool_summary[, c("variant", "ibnr_groups", "ibnr_adaptive_threshold_max",
                       "pretail_groups", "tail_groups",
                       "side_adaptive_threshold_max")], row.names = FALSE)
cat("Hinweis: ", res$note, "\n", sep = "")
cat("Vollstaendige Tabellen unter ergebnisse/methode_m4_adaptive_*_",
    datensatz, ".csv\n", sep = "")
