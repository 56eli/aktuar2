#!/usr/bin/env Rscript
# Standard- und Messlauf zu M1 + M2 samt optionalem M3/M5-Backtest:
# Verteilung/Risikomaße, getrennte Unsicherheitskomponenten,
# Pool-/Parameterdiagnostik und Zeitreihe ueber Bewertungsstichtage/Versionssaetze
# (Coverage, Ultimate-Backtesting, Drift-Hinweis) in einem Aufruf.
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_standard.R [minimal|full] [n] [n_boot] [n_scenario] [claim|calendar_year]
# Schreibt die maschinenlesbaren Tabellen nach ergebnisse/.
suppressPackageStartupMessages(library(sicr))
args <- commandArgs(trailingOnly = TRUE)
datensatz <- if (length(args) >= 1L) args[[1L]] else "minimal"
n <- if (length(args) >= 2L) as.integer(args[[2L]]) else {
   if (datensatz == "minimal") 5L else 2L
}
n_boot <- if (length(args) >= 3L) as.integer(args[[3L]]) else {
   if (datensatz == "minimal") 5L else 3L
}
n_scenario <- if (length(args) >= 4L) as.integer(args[[4L]]) else {
   if (datensatz == "minimal") 2L else 1L
}
unit <- if (length(args) >= 5L) args[[5L]] else "claim"
if (!datensatz %in% c("minimal", "full")) {
   stop("datensatz muss 'minimal' oder 'full' sein.", call. = FALSE)
}
if (!unit %in% c("claim", "calendar_year")) {
   stop("unit muss 'claim' oder 'calendar_year' sein.", call. = FALSE)
}
if (is.na(n) || n < 1L) stop("n muss eine positive ganze Zahl sein.", call. = FALSE)
if (is.na(n_boot) || n_boot < 1L) {
   stop("n_boot muss eine positive ganze Zahl sein.", call. = FALSE)
}
if (is.na(n_scenario) || n_scenario < 1L) {
   stop("n_scenario muss eine positive ganze Zahl sein.", call. = FALSE)
}

root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Standard.R"))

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

suffix <- if (unit == "claim") datensatz else paste0(datensatz, "_", unit)

# M3/M5-Zeitreihe im Standardlauf: drei Bewertungsstichtage/Versionssaetze mit
# derselben Basis und demselben Seed; die Indexjahresgrenze wird je Stichtag
# auf das Bewertungsjahr gesetzt. Die Szenario-Auswahl entspricht dem
# M5-Messlauf (skripte/methode_m5_backtest.R), damit die Standardausgabe
# dieselbe Coverage-/Drift-Auswertung maschinenlesbar fuehrt.
stichtage <- c(2020L, 2021L, 2022L)
specs_zeitreihe <- stats::setNames(lapply(stichtage, function(vy) {
   list(valuation_year = vy,
        base_overrides = list(index_year = vy))
}), paste0("vy", stichtage))
szenarien_zeitreihe <- sicr_tail_scenario_grid(base)[
   c("tail_fast", "M_high", "annuity_tail_separate", "generation_longevity")
]
benchmark_demo <- 0.10
backtest_konfig <- list(
   specs = specs_zeitreihe,
   scenarios = szenarien_zeitreihe,
   n = n,
   seed = 12345L,
   paid = list(claims = all_claims_paid_xmpl,
               annuities = all_annuities_paid_xmpl),
   reserved = list(claims = all_claims_reserved_xmpl,
                   annuities = all_annuities_reserved_xmpl),
   benchmarks = c(claims = benchmark_demo, annuities = benchmark_demo),
   drift_tolerance = 0.05
)

bericht <- sicr_standard_report(
   base,
   n = n,
   n_boot = n_boot,
   n_scenario = n_scenario,
   seed = 12345L,
   process_seed = 12345L,
   scenario_seed = 12345L,
   level = 0.95,
   progress = FALSE,
   unit = unit,
   thin_below = 5L,
   backtest = backtest_konfig,
   output_dir = "ergebnisse",
   prefix = "methode_standard",
   suffix = suffix
)

occ <- bericht$diagnostics$occupancy
cat(sprintf("Datensatz: %s, Einheit: %s, Prozess n = %d, Bootstrap B = %d x n = %d, Szenarien n = %d\n",
            datensatz, unit, n, n_boot, n, n_scenario))
cat(sprintf("Laufzeit gesamt %.2f s (Prozess %.2f s, Bootstrap %.2f s, Szenarien %.2f s, Diagnose %.2f s, Backtest %.2f s)\n",
            bericht$elapsed_seconds,
            bericht$elapsed_components[["process"]],
            bericht$elapsed_components[["parameter_bootstrap"]],
            bericht$elapsed_components[["scenario_ensemble"]],
            bericht$elapsed_components[["diagnostics"]],
            bericht$elapsed_components[["backtest"]]))
cat("Risikomaße (Prozessverteilung, feste Pools/Parameter):\n")
print(bericht$risk_measures[
   bericht$risk_measures$measure %in% c("mean", "VaR", "TVaR") &
      (is.na(bericht$risk_measures$level) |
          bericht$risk_measures$level %in% c(0.5, 0.95)),
   c("view", "measure", "level", "value", "mc_se")
], row.names = FALSE)
cat("Parameter-Bootstrap (Spanne ueber Replikationen):\n")
print(bericht$parameter_summary[
   bericht$parameter_summary$metric %in% c(
      "n_distinct_source_claims", "n_known_claims", "n_ibnr_claims",
      "gross_mean", "gross_var", "gross_tvar", "net_mean"
   ),
   c("metric", "min", "q05", "median", "mean", "q95", "max", "sd")
], row.names = FALSE)
cat("Szenario-Ensemble:\n")
print(bericht$scenario_ensemble[
   , c("scenario", "gross_mean", "gross_var", "gross_tvar",
       "net_mean", "net_var", "net_tvar")
], row.names = FALSE)
cat("Tornado gross_mean:\n")
print(bericht$scenario_tornado, row.names = FALSE)
cat(sprintf("Pool-Diagnose: %d Zellen (%d Pretail, %d Nachlauf, %d IBNR), Dummy %d, leer %d, duenn (< %d) %d\n",
            nrow(occ), sum(occ$pool_type == "pretail"),
            sum(occ$pool_type == "tail"), sum(occ$pool_type == "ibnr"),
            sum(occ$n_dummy > 0L), sum(occ$empty),
            bericht$diagnostics$thin_below, sum(occ$thin)))
bt <- bericht$backtest
cat(sprintf("Backtest-Zeitreihe: %d Versionssaetze, %d Coverage-Zeilen (Drift-Hinweise %d von %d vergleichbaren), Ultimate-Bestaende %d, Laufzeit %.2f s\n",
            nrow(bt$runs), nrow(bt$coverage),
            sum(bt$coverage$drift_hint %in% TRUE),
            sum(!is.na(bt$coverage$drift_hint)),
            if (is.null(bt$ultimate_summary)) 0L else nrow(bt$ultimate_summary),
            bt$elapsed_seconds))
cat(sprintf("  Hinweis: %s\n", bericht$metadata$backtest_note))
cat(sprintf("Validierung: %d Pruefungen (Fehler %d, Warnungen %d), Reconciliation %d von %d bestanden\n",
            bericht$validation$n_checks,
            bericht$validation$n_errors,
            bericht$validation$n_warnings,
            sum(bericht$validation$checks$passed[
               bericht$validation$checks$area == "reconciliation"
            ]),
            sum(bericht$validation$checks$area == "reconciliation")))
cat("Geschriebene Tabellen:\n")
cat(paste0("  ", bericht$written_files, collapse = "\n"), "\n")
