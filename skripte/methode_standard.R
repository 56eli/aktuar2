#!/usr/bin/env Rscript
# Standard- und Messlauf zu M1 + M2: Verteilung/Risikomaße, getrennte
# Unsicherheitskomponenten und Pool-/Parameterdiagnostik in einem Aufruf.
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
   output_dir = "ergebnisse",
   prefix = "methode_standard",
   suffix = suffix
)

occ <- bericht$diagnostics$occupancy
cat(sprintf("Datensatz: %s, Einheit: %s, Prozess n = %d, Bootstrap B = %d x n = %d, Szenarien n = %d\n",
            datensatz, unit, n, n_boot, n, n_scenario))
cat(sprintf("Laufzeit gesamt %.2f s (Prozess %.2f s, Bootstrap %.2f s, Szenarien %.2f s, Diagnose %.2f s)\n",
            bericht$elapsed_seconds,
            bericht$elapsed_components[["process"]],
            bericht$elapsed_components[["parameter_bootstrap"]],
            bericht$elapsed_components[["scenario_ensemble"]],
            bericht$elapsed_components[["diagnostics"]]))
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
cat("Geschriebene Tabellen:\n")
cat(paste0("  ", bericht$written_files, collapse = "\n"), "\n")
