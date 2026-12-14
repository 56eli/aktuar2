#!/usr/bin/env Rscript
# Beispiel- und Messlauf zu M2 (Pool- und Parameterdiagnostik).
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m2.R [minimal|full] [n]
# Baut die Pooldiagnose ohne neue Simulation, schreibt die Tabellen nach
# ergebnisse/ und faehrt die Standard-Szenarien (Tornado) mit gekoppelten
# Realisationsseeds.
suppressPackageStartupMessages(library(sicr))
args <- commandArgs(trailingOnly = TRUE)
datensatz <- if (length(args) >= 1L) args[[1L]] else "minimal"
n <- if (length(args) >= 2L) as.integer(args[[2L]]) else {
   if (datensatz == "minimal") 10L else 5L
}
if (!datensatz %in% c("minimal", "full")) {
   stop("datensatz muss 'minimal' oder 'full' sein.", call. = FALSE)
}
if (is.na(n) || n < 1L) stop("n muss eine positive ganze Zahl sein.", call. = FALSE)

root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "M2.R"))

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

zeit_diag <- system.time({
   fall <- sicr_scenario_build(base)
   diag <- pool_diagnostics(
      fall$pools,
      large_claims_list = fall$large_claims_list,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      exposure = exposure_xmpl,
      years_for_ibnr_pools = 2014:2023,
      thin_below = 5L
   )
})
dir.create("ergebnisse", showWarnings = FALSE)
write.csv(diag$occupancy,
          file.path("ergebnisse", paste0("pool_diagnose_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(diag$composition,
          file.path("ergebnisse", paste0("pool_composition_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(diag$parameters,
          file.path("ergebnisse", paste0("pool_parameter_", datensatz, ".csv")),
          row.names = FALSE)

occ <- diag$occupancy
cat(sprintf("Datensatz: %s, Pools: %d Pretail + %d Nachlauf + %d IBNR\n",
            datensatz,
            sum(occ$pool_type == "pretail"),
            sum(occ$pool_type == "tail"),
            sum(occ$pool_type == "ibnr")))
cat(sprintf("Dummy-Zellen: %d, leere Zellen: %d, duenn (< %d): %d, Diagnose %.2f s\n",
            sum(occ$n_dummy > 0L), sum(occ$empty), diag$thin_below,
            sum(occ$thin), zeit_diag[["elapsed"]]))
print(diag$occupancy, row.names = FALSE)
print(diag$composition, row.names = FALSE)
print(diag$parameters, row.names = FALSE)

pool_zahlungen <- unlist(c(
   lapply(fall$pools[[1L]], function(cl) {
      lapply(cl, function(df) as.numeric(df$Ind_cl_payment_cal))
   }),
   lapply(fall$pools[[2L]], function(df) as.numeric(df$Ind_cl_payment_cal))
))
pool_zahlungen <- as.numeric(pool_zahlungen)
pool_positiv <- pool_zahlungen[pool_zahlungen > 0]
q95 <- if (length(pool_positiv)) {
   unname(stats::quantile(pool_positiv, 0.95, type = 7))
} else {
   base$threshold
}
q99 <- if (length(pool_positiv)) {
   unname(stats::quantile(pool_positiv, 0.99, type = 7))
} else {
   5 * base$threshold
}
outlier_limits <- list(
   tight = list(lower_outlier_limit = 0, upper_outlier_limit = q95),
   loose = list(lower_outlier_limit = -Inf, upper_outlier_limit = q99)
)
szenarien <- sicr_scenario_grid(base, outlier_limits = outlier_limits)
zeit_szen <- system.time({
   res <- sicr_scenarios(base, szenarien, n = n, seed = 12345L,
                         include_baseline = TRUE, progress = FALSE)
})
tornado_gross <- sicr_tornado(res, metric = "gross_mean")
tornado_net <- sicr_tornado(res, metric = "net_mean")
write.csv(res,
          file.path("ergebnisse",
                    paste0("methode_m2_scenarios_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(tornado_gross,
          file.path("ergebnisse",
                    paste0("methode_m2_tornado_gross_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(tornado_net,
          file.path("ergebnisse",
                    paste0("methode_m2_tornado_net_", datensatz, ".csv")),
          row.names = FALSE)

cat(sprintf("Szenarien: %d inkl. Baseline, n = %d, Seed %d..%d, Laufzeit %.2f s\n",
            nrow(res), n, attr(res, "seed_range")[1L],
            attr(res, "seed_range")[2L], zeit_szen[["elapsed"]]))
print(res[, c("scenario", "gross_mean", "gross_var", "gross_tvar",
              "net_mean", "net_tvar")], row.names = FALSE)
cat("Tornado gross_mean:\n")
print(tornado_gross, row.names = FALSE)
cat("Tornado net_mean:\n")
print(tornado_net, row.names = FALSE)
