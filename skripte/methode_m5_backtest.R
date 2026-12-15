#!/usr/bin/env Rscript
# Kalibrierungs-/Diagnoseauswertung zu M5.
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m5_backtest.R [minimal|full] [n]
# Vergleicht die M5-Szenarien (M/T, Tail-Form, Renten-Nachlauf,
# Sterblichkeitstrend, Generationstafel) im Vignettenbeispiel
# (Reservierung 2022, Ist 2023) mit
# der Verteilungsabdeckung aus M3 (distribution_coverage()) und fuehrt das
# historische Ultimate-Backtesting (ultimate_backtest()) auf den vorhandenen
# Dreiecken mit. Schreibt die Tabellen nach ergebnisse/; Defaults bleiben
# unveraendert paperkonform.
suppressPackageStartupMessages(library(sicr))
args <- commandArgs(trailingOnly = TRUE)
datensatz <- if (length(args) >= 1L) args[[1L]] else "minimal"
n <- if (length(args) >= 2L) as.integer(args[[2L]]) else {
   if (datensatz == "minimal") 10L else 2L
}
if (!datensatz %in% c("minimal", "full")) {
   stop("datensatz muss 'minimal' oder 'full' sein.", call. = FALSE)
}
if (is.na(n) || n < 1L) stop("n muss eine positive ganze Zahl sein.", call. = FALSE)

root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "M5.R"))
dir.create("ergebnisse", showWarnings = FALSE)

first_orig_year <- 1989L
last_orig_year <- 2023L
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
   last_orig_year = last_orig_year,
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

szenarien <- sicr_tail_scenario_grid(base)
benchmark_demo <- 0.10
res <- sicr_tail_scenario_calibration(
   base,
   scenarios = szenarien,
   n = n,
   seed = 12345L,
   valuation_year = 2022L,
   paid = list(claims = all_claims_paid_xmpl,
               annuities = all_annuities_paid_xmpl),
   reserved = list(claims = all_claims_reserved_xmpl,
                   annuities = all_annuities_reserved_xmpl),
   benchmarks = c(claims = benchmark_demo, annuities = benchmark_demo)
)

write.csv(res$coverage,
          file.path("ergebnisse",
                    paste0("methode_m5_backtest_coverage_", datensatz, ".csv")),
          row.names = FALSE)
gruppen <- do.call(rbind, lapply(names(res$coverage_detail), function(s) {
   do.call(rbind, lapply(names(res$coverage_detail[[s]]), function(v) {
      cbind(data.frame(scenario = s, view = v, stringsAsFactors = FALSE),
            res$coverage_detail[[s]][[v]])
   }))
}))
rownames(gruppen) <- NULL
write.csv(gruppen,
          file.path("ergebnisse",
                    paste0("methode_m5_backtest_groups_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(res$ultimate_summary,
          file.path("ergebnisse",
                    paste0("methode_m5_backtest_ultimate_", datensatz, ".csv")),
          row.names = FALSE)

cat(sprintf("Datensatz: %s, Reservierung %d, Ist %d, Szenarien inkl. Baseline: %d, n = %d, Seed %d..%d, Laufzeit %.2f s\n",
            datensatz, res$valuation_year, res$backtest_year,
            length(res$overrides), res$n, res$seed_range[1L],
            res$seed_range[2L], res$elapsed_seconds))
cat("Abweichungen der Szenarien gegen Baseline (Overall-Abdeckung/PIT/CRPS):\n")
for (v in res$views) {
   teil <- res$coverage[res$coverage$view == v, , drop = FALSE]
   teil <- teil[order(-abs(teil$delta_crps_mean)), , drop = FALSE]
   cat(sprintf("Sicht %s (n = %d Zellen):\n", v, teil$n_cells[1L]))
   print(teil[, c("scenario", "coverage_50", "coverage_90", "coverage_95",
                  "pit_mean", "crps_mean", "delta_crps_mean")],
         row.names = FALSE)
}
cat(sprintf("Ultimate-Backtesting (Benchmark illustrativ %g %%, historische Dreiecke, unveraenderlich je Szenario):\n",
            benchmark_demo * 100))
print(res$ultimate_summary, row.names = FALSE)
cat("Hinweis: Defaults bleiben paperkonform; keine Default-Aenderung ohne Validierung auf Realbestaenden.\n")
cat("Vollstaendige Tabellen unter ergebnisse/methode_m5_backtest_*_", datensatz,
    ".csv\n", sep = "")
