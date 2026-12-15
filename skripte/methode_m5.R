#!/usr/bin/env Rscript
# Beispiel- und Messlauf zu M5 (Nachlauf, Renten-Nachlauf, Langlebigkeit).
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m5.R [minimal|full] [n]
# Faehrt die Szenario-Huelle ueber M/T, Tail-Form (Power/Exponential,
# Default linear paperkonform) und Sterblichkeitstrend (age_shift/mortality)
# sowie die optionale Generationstafel (generation_table) mit gekoppelten
# Realisationsseeds und schreibt Kennzahlen fuer Best Estimate, RV-Anteil und
# Netto nach ergebnisse/.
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
source(file.path(root, "methode", "M5.R"))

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
zeit <- system.time({
   res <- sicr_tail_scenarios(base, szenarien, n = n, seed = 12345L,
                              include_baseline = TRUE, progress = FALSE)
})
tornado_gross <- sicr_tornado(res, metric = "gross_mean")
tornado_rv <- sicr_tornado(res, metric = "rv_share_mean")
tornado_net <- sicr_tornado(res, metric = "net_mean")

dir.create("ergebnisse", showWarnings = FALSE)
write.csv(res,
          file.path("ergebnisse",
                    paste0("methode_m5_scenarios_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(tornado_gross,
          file.path("ergebnisse",
                    paste0("methode_m5_tornado_gross_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(tornado_rv,
          file.path("ergebnisse",
                    paste0("methode_m5_tornado_rv_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(tornado_net,
          file.path("ergebnisse",
                    paste0("methode_m5_tornado_net_", datensatz, ".csv")),
          row.names = FALSE)

cat(sprintf("Datensatz: %s, Szenarien inkl. Baseline: %d, n = %d, Seed %s..%s, Laufzeit %.2f s\n",
            datensatz, nrow(res), n, attr(res, "seed_range")[1L],
            attr(res, "seed_range")[2L], zeit[["elapsed"]]))
print(res[, c("scenario", "gross_mean", "ibnr_mean", "claim_mean",
              "active_annuities_mean", "future_annuities_mean",
              "ceded_mean", "rv_share_mean", "net_mean")],
      row.names = FALSE)
cat("Tornado gross_mean:\n")
print(tornado_gross, row.names = FALSE)
cat("Tornado rv_share_mean:\n")
print(tornado_rv, row.names = FALSE)
cat("Vollstaendige Tabellen unter ergebnisse/methode_m5_*_", datensatz,
    ".csv\n", sep = "")
