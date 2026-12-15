#!/usr/bin/env Rscript
# Beispiel- und Messlauf zu M1 (zweiter Schritt: aeusserer Bootstrap und
# Szenario-Ensemble).
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m1b.R [minimal|full] [n] [n_boot] [n_scenario] [claim|calendar_year]
# Weist Prozessverteilung (feste Pools/Parameter), Parameter-Bootstrap ueber
# historische Schaeden und Szenario-Ensemble getrennt aus, ohne die
# Komponenten zu addieren, und schreibt die Tabellen nach ergebnisse/.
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
source(file.path(root, "methode", "M1b.R"))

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

bericht <- sicr_uncertainty_report(
   base,
   n = n,
   n_boot = n_boot,
   n_scenario = n_scenario,
   seed = 12345L,
   process_seed = 12345L,
   scenario_seed = 12345L,
   level = 0.95,
   progress = FALSE,
   unit = unit
)

dir.create("ergebnisse", showWarnings = FALSE)
suffix <- if (unit == "claim") datensatz else paste0(datensatz, "_", unit)
write.csv(bericht$process,
          file.path("ergebnisse",
                    paste0("methode_m1b_process_", suffix, ".csv")),
          row.names = FALSE)
write.csv(bericht$parameter_bootstrap,
          file.path("ergebnisse",
                    paste0("methode_m1b_bootstrap_", suffix, ".csv")),
          row.names = FALSE)
write.csv(bericht$parameter_summary,
          file.path("ergebnisse",
                    paste0("methode_m1b_bootstrap_summary_", suffix,
                           ".csv")),
          row.names = FALSE)
write.csv(bericht$scenario_ensemble,
          file.path("ergebnisse",
                    paste0("methode_m1b_scenarios_", suffix, ".csv")),
          row.names = FALSE)
write.csv(bericht$scenario_tornado,
          file.path("ergebnisse",
                    paste0("methode_m1b_tornado_", suffix, ".csv")),
          row.names = FALSE)

cat(sprintf("Datensatz: %s, Einheit: %s, Prozess n = %d, Bootstrap B = %d x n = %d, Szenarien n = %d\n",
            datensatz, unit, n, n_boot, n, n_scenario))
cat(sprintf("Laufzeit gesamt %.2f s (Prozess %.2f s, Bootstrap %.2f s, Szenarien %.2f s)\n",
            bericht$elapsed_seconds,
            bericht$elapsed_components[["process"]],
            bericht$elapsed_components[["parameter_bootstrap"]],
            bericht$elapsed_components[["scenario_ensemble"]]))
cat("Prozessverteilung (feste Pools/Parameter):\n")
print(bericht$process[
   bericht$process$measure %in% c("mean", "VaR", "TVaR") &
      (is.na(bericht$process$level) |
          bericht$process$level %in% c(0.5, 0.95)),
   c("view", "measure", "level", "value", "mc_se")
], row.names = FALSE)
cat("Parameter-Bootstrap (je Replikation):\n")
print(bericht$parameter_bootstrap[
   , c("replicate", "draw_seed", "n_distinct_source_claims",
       "n_known_claims", "n_ibnr_claims", "n_pretail_rows", "n_tail_rows",
       "n_annuity_pool_rows", "gross_mean", "gross_var", "gross_tvar",
       "net_mean")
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
cat("Vollstaendige Tabellen unter ergebnisse/methode_m1b_*_", suffix,
    ".csv\n", sep = "")
