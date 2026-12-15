#!/usr/bin/env Rscript
# Validierungs- und Messlauf zu M6 (Zaehlschicht) mit der M3-Abdeckung.
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m6_backtest.R [minimal|full] [n]
# Wertet im Vignettenbeispiel (Reservierung 2022, Ist 2023) die
# IBNR-Schaeden aus, die 2023 gross werden, je Zelle
# Origin_year x Dev_year_of_growing_large mit distribution_coverage() aus M3 aus
# (Intervallueberdeckung, PIT, CRPS) und vergleicht die Zaehlmethoden
# (deterministic, poisson, bei Ueberdispersion negbin, bootstrap). Schreibt
# Overall-, Gruppen- und Zelltabellen nach ergebnisse/; Defaults bleiben
# unveraendert, keine Kalibrierung auf Realbestaenden.
suppressPackageStartupMessages(library(sicr))
args <- commandArgs(trailingOnly = TRUE)
datensatz <- if (length(args) >= 1L) args[[1L]] else "minimal"
n <- if (length(args) >= 2L) as.integer(args[[2L]]) else 10L
if (!datensatz %in% c("minimal", "full")) {
   stop("datensatz muss 'minimal' oder 'full' sein.", call. = FALSE)
}
if (is.na(n) || n < 1L) stop("n muss eine positive ganze Zahl sein.", call. = FALSE)

root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "M6.R"))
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
reinsurance <- reinsurance_xmpl
reinsurance$Priority <- 500000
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
   reinsurance = reinsurance
)

res <- sicr_count_layer_calibration(
   base,
   valuation_year = 2022L,
   n = n,
   seed = 12345L,
   count_seed = 112345L,
   progress = FALSE
)

overall <- cbind(
   data.frame(datensatz = datensatz, stringsAsFactors = FALSE),
   res$coverage[, c("count_method", "view", "n_cells", "n_claims",
                    "coverage_50", "coverage_90", "coverage_95",
                    "pit_mean", "pit_sd", "crps_mean", "actual_total",
                    "sim_mean_total")],
   data.frame(n = res$n, seed = res$seed, stringsAsFactors = FALSE)
)
write.csv(
   overall,
   file.path("ergebnisse",
             paste0("methode_m6_backtest_coverage_", datensatz, ".csv")),
   row.names = FALSE
)

gruppen <- do.call(rbind, lapply(res$methods, function(m) {
   do.call(rbind, lapply(res$views, function(v) {
      cbind(
         data.frame(datensatz = datensatz, count_method = m, view = v,
                    stringsAsFactors = FALSE),
         res$coverage_detail[[m]][[v]]
      )
   }))
}))
rownames(gruppen) <- NULL
write.csv(
   gruppen,
   file.path("ergebnisse",
             paste0("methode_m6_backtest_groups_", datensatz, ".csv")),
   row.names = FALSE
)

zellen <- res$cells
zellen$datensatz <- datensatz
zellen <- zellen[, c("datensatz", "cell_id", "Origin_year",
                     "Dev_year_of_growing_large", "Large_since", "expected",
                     "deterministic", "actual_claims", "actual_gross",
                     "active")]
write.csv(
   zellen,
   file.path("ergebnisse",
             paste0("methode_m6_backtest_cells_", datensatz, ".csv")),
   row.names = FALSE
)

cat(sprintf("Datensatz: %s, Bewertung %d, Ist %d, n = %d, Seed %d..%d, Zaehlseed %d, Laufzeit %.2f s\n",
            datensatz, res$valuation_year, res$backtest_year, res$n,
            res$seed_range[1L], res$seed_range[2L], res$count_seed,
            res$elapsed_seconds))
cat("Zaehlmethoden: ", paste(res$methods, collapse = ", "),
    " (Auto-Modell: ", res$auto_method,
    ", Dispersion = ",
    format(res$count_model$overdispersion$dispersion, digits = 4),
    ", p = ", format(res$count_model$overdispersion$p_value, digits = 4),
    ", alpha = ", format(res$count_model$overdispersion$alpha, digits = 4),
    ")\n", sep = "")
cat("IBNR-Zellen mit Grosswerden im Ist-Jahr (aktiv: ",
    sum(res$cells$active), ", Ist-Schaeden: ", sum(res$actual$count),
    ", Ist-Brutto: ", format(sum(res$actual$gross), big.mark = "'"),
    "):\n", sep = "")
print(res$coverage, row.names = FALSE)
cat("Hinweis: ", res$note, "\n", sep = "")
cat("Vollstaendige Tabellen unter ergebnisse/methode_m6_backtest_{coverage,groups,cells}_",
    datensatz, ".csv\n", sep = "")
