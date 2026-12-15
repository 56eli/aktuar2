#!/usr/bin/env Rscript
# Beispiel- und Messlauf zu M3 (Backtesting: Ultimate und Verteilungsabdeckung).
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m3.R [minimal|full] [n]
# Fuehrt das Ultimate-Backtesting auf den vorhandenen Dreiecken aus, wertet im
# Vignettenbeispiel (Reservierung 2022, Ist 2023) die Verteilungsabdeckung aus
# sicr_series() fuer Schadenzahlungen, Renten, brutto und RV-Anteil aus und
# schreibt die Tabellen nach ergebnisse/.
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
source(file.path(root, "methode", "M3.R"))
dir.create("ergebnisse", showWarnings = FALSE)

# --- Ultimate-Backtesting aus den vorhandenen Dreiecken -----------------------
# Benchmark-Herkunft: DAV-Ergebnisbericht S. 22, 43, 49: 9 % (KH-Bestaende)
# bzw. 10 % (Feuer, Sach). Der Beispielbestand ist keiner Sparte zugeordnet;
# fuer die Demonstration wird der Benchmark 10 % gesetzt.
benchmark_demo <- 0.10
ultimate <- ultimate_backtest(
   paid = list(claims = all_claims_paid_xmpl,
               annuities = all_annuities_paid_xmpl),
   reserved = list(claims = all_claims_reserved_xmpl,
                   annuities = all_annuities_reserved_xmpl),
   benchmarks = c(claims = benchmark_demo, annuities = benchmark_demo)
)
write.csv(ultimate$series, file.path("ergebnisse", "methode_m3_ultimate.csv"),
          row.names = FALSE)
write.csv(ultimate$summary,
          file.path("ergebnisse", "methode_m3_ultimate_summary.csv"),
          row.names = FALSE)
cat("Ultimate-Backtesting (Formel: ",
    attr(ultimate, "formula"), ", Benchmark illustrativ ",
    benchmark_demo * 100, " %):\n", sep = "")
print(ultimate$summary, row.names = FALSE)

# Benchmark je Bestand aus der eigenen Ultimate-Historie kalibrieren
# (retrospektiver Mittelwert/Median; rollierende Jahresbewertung ohne
# Look-ahead bleibt own_history_mean in ultimate$series).
kalibrierung <- ultimate_history_benchmark(ultimate)
write.csv(kalibrierung,
          file.path("ergebnisse", "methode_m3_benchmark_calibration.csv"),
          row.names = FALSE)
cat("Benchmark-Kalibrierung aus eigener Historie (retrospektiv):\n")
print(kalibrierung[, c("portfolio", "calibration_from", "calibration_to",
                       "n_metric", "mean_metric", "median_metric",
                       "statistic", "benchmark", "external_benchmark")],
      row.names = FALSE)

cat("Letzte Bewertungsjahre (Auszug):\n")
letzte <- do.call(rbind, lapply(split(ultimate$series,
                                     ultimate$series$portfolio),
                               function(df) tail(df, 4L)))
print(letzte[, c("portfolio", "valuation_year", "best_estimate",
                 "ultimate", "metric", "benchmark", "own_history_mean")],
      row.names = FALSE)

# --- Vignettenbeispiel: Reservierung 2022, Ist 2023 ---------------------------
first_orig_year <- 1989L
last_orig_year_old <- 2022L
backtest_year <- 2023L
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

claims_old <- claims_data[claims_data$Calendar_year <= last_orig_year_old, ]
historic_indices_old <- historic_indices_xmpl[
   historic_indices_xmpl$Calendar_year <= last_orig_year_old, ]
indices_old <- expand_historic_indices(
   historic_indices_old,
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year_old,
   index_gross_future = 0.03,
   index_re_future = 0.02
)
indices_old <- add_transition_factor(indices_old, index_year = 2022L)
extended_old <- prepare_data(
   claims_data = claims_old,
   indices = indices_old,
   threshold = 400000,
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year_old,
   expected_year_of_growing_large = 3,
   reserve_classes = reserve_classes,
   pool_of_annuities = pool_annuities
)
pools_old <- generate_pools(
   extended_claims_data = extended_old,
   reserve_classes = reserve_classes,
   years_for_pools = 2014:2022,
   start_of_tail = 17,
   end_of_tail = 50,
   lower_outlier_limit = -Inf,
   upper_outlier_limit = Inf,
   pool_of_annuities = pool_annuities
)
large_claims_old <- generate_claims_list(
   extended_claims_data = extended_old,
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year_old
)
history_old <- generate_history_per_claim(
   data = extended_old,
   column = "Cl_payment_cal",
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year_old
)
active_old <- active_annuities[
   active_annuities$Entering_year <= last_orig_year_old &
      active_annuities$Annuity_start <= last_orig_year_old &
      (active_annuities$Annuity_end == 0L |
          active_annuities$Annuity_end > last_orig_year_old),
   , drop = FALSE
]
active_old$Calendar_year <- last_orig_year_old
reinsurance_old <- reinsurance_xmpl[
   reinsurance_xmpl$Origin_year <= last_orig_year_old, , drop = FALSE]

# Gemeinsame Konfiguration fuer alle Sichten, damit dieselben Realisationsseeds
# (seed .. seed + n - 1) dieselben Zahlungspfade treffen.
serien_argumente <- list(
   n = n,
   large_claims_list = large_claims_old,
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year_old,
   pools = pools_old,
   indices = indices_old,
   history = history_old,
   active_annuities = active_old,
   age_shift = age_shift_xmpl,
   mortality = mortality_xmpl,
   reinsurance = reinsurance_old,
   seed = 12345L,
   progress = FALSE
)
zeit_serie <- system.time({
   series_claims <- do.call(sicr_series, c(serien_argumente,
                                           list(columns = "Claim_payments")))
   series_annuities <- do.call(
      sicr_series,
      c(serien_argumente,
        list(columns = c("Active_annuities_payments",
                         "Future_annuities_payments")))
   )
   series_gross <- series_claims + series_annuities
   attr(series_gross, "large_claims_list") <-
      attr(series_claims, "large_claims_list")
   series_rv <- do.call(sicr_series, c(serien_argumente,
                                       list(columns = "Reinsurance_sum")))
})

# Tatsaechliche nominale Zahlungen 2023 (gleiche Preisbasis wie sicr_series()).
actual_claims <- actual_payments_matrix(
   claims_data, large_claims_old$Claim_id, backtest_year,
   columns = "Cl_payment_cal"
)
actual_annuities <- actual_payments_matrix(
   claims_data, large_claims_old$Claim_id, backtest_year,
   columns = "An_payment_cal"
)
actual_gross <- actual_claims + actual_annuities

# Tatsaechlicher RV-Anteil 2023 aus den gezahlten Betraegen ueber xl_cashflow().
future_actual <- matrix(
   0, nrow = NROW(large_claims_old), ncol = 250L,
   dimnames = list(large_claims_old$Claim_id,
                   as.character(backtest_year:(backtest_year + 249L)))
)
future_actual[, 1L] <- actual_gross[, 1L]
xl_indices <- generate_xl_indices_per_claim(
   claims_list = large_claims_old,
   reinsurance = reinsurance_xmpl,
   indices = indices_old,
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year_old
)
actual_rv_future <- xl_cashflow(
   future_payments = future_actual,
   claims_list = large_claims_old,
   history = history_old,
   reinsurance = reinsurance_xmpl,
   indices = indices_old,
   xl_indices_per_claim = xl_indices,
   output = "future"
)
actual_rv <- actual_rv_future[, 1L, drop = FALSE]
rownames(actual_rv) <- large_claims_old$Claim_id
colnames(actual_rv) <- as.character(backtest_year)

sichten <- list(
   claims = list(sim = series_claims, actual = actual_claims),
   annuities = list(sim = series_annuities, actual = actual_annuities),
   gross = list(sim = series_gross, actual = actual_gross),
   rv = list(sim = series_rv, actual = actual_rv)
)
uebersicht <- list()
for (sicht in names(sichten)) {
   cov <- distribution_coverage(
      sichten[[sicht]]$sim,
      sichten[[sicht]]$actual,
      levels = c(0.5, 0.9, 0.95),
      groups = c("reserve_class", "origin_year", "dev_year")
   )
   write.csv(
      cov,
      file.path("ergebnisse",
                paste0("methode_m3_coverage_", sicht, "_", datensatz, ".csv")),
      row.names = FALSE
   )
   gesamt <- cov[cov$group == "overall", , drop = FALSE]
   gesamt$view <- sicht
   uebersicht[[sicht]] <- gesamt
   cat(sprintf("<%s>: %d Zellen, %d Schaeden, Overall-Abdeckung 50/90/95 %% = %.3f / %.3f / %.3f, PIT %.3f, CRPS %.1f\n",
               sicht, attr(cov, "n_cells"), attr(cov, "n_claims"),
               gesamt[["coverage_50"]], gesamt[["coverage_90"]],
               gesamt[["coverage_95"]], gesamt$pit_mean, gesamt$crps_mean))
}
cat(sprintf("Serien: n = %d, Seed %d..%d, Laufzeit %.2f s\n",
            n, 12345L, 12345L + n - 1L, zeit_serie[["elapsed"]]))
uebersicht <- do.call(rbind, uebersicht)
rownames(uebersicht) <- NULL
uebersicht <- uebersicht[, c("view", "n_cells", "n_claims", "coverage_50",
                             "coverage_90", "coverage_95", "pit_mean",
                             "pit_sd", "crps_mean")]
print(uebersicht, row.names = FALSE)
cat("Vollstaendige Abdeckungstabellen (je Reserveklasse, Anfalljahr, Abwicklungsjahr) unter ergebnisse/methode_m3_coverage_*_",
    datensatz, ".csv\n", sep = "")
