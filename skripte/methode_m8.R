#!/usr/bin/env Rscript
# Messlauf zu M8 (Evidenzpruefung gemeinsamer Kalenderjahr-Effekte in
# M1-/M3-Residuen). Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m8.R [minimal|full] [n] [valuation_year]
# Baut fuer einen Bewertungsstichtag (Standard 2018, Ist-Jahre 2019-2023) das
# M3-Residualpanel aus sicr_series() gegen die tatsaechlichen Zahlungen, testet
# auf gemeinsame Kalenderjahr-Effekte (PIT- und Normal-Score-Residuen, alle und
# informative Schaeden), ergaenzt die deskriptive Ultimate-Backtest-Sicht und
# eine synthetische Groessen-/Power-Kontrolle und schreibt die CSV-Tabellen
# nach ergebnisse/. Es werden keine Defaults oder Methoden geaendert.
suppressPackageStartupMessages(library(sicr))
args <- commandArgs(trailingOnly = TRUE)
datensatz <- if (length(args) >= 1L) args[[1L]] else "minimal"
n <- if (length(args) >= 2L) as.integer(args[[2L]]) else 100L
valuation_year <- if (length(args) >= 3L) as.integer(args[[3L]]) else 2018L
if (!datensatz %in% c("minimal", "full")) {
   stop("datensatz muss 'minimal' oder 'full' sein.", call. = FALSE)
}
if (is.na(n) || n < 1L) stop("n muss eine positive ganze Zahl sein.", call. = FALSE)
if (is.na(valuation_year)) stop("valuation_year muss eine ganze Zahl sein.",
                                call. = FALSE)

root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "M3.R"))
source(file.path(root, "methode", "M8.R"))
dir.create("ergebnisse", showWarnings = FALSE)

seed <- 12345L
first_orig_year <- 1989L
reserve_classes <- c(1, 200001, 400001, 700001, 1400001)
if (datensatz == "minimal") {
   claims_data <- minimal_claims_data_xmpl
   pool_annuities <- minimal_pool_of_annuities_xmpl
} else {
   claims_data <- claims_data_xmpl
   pool_annuities <- pool_of_annuities_xmpl
}
max_year <- max(claims_data$Calendar_year)
actual_years <- (valuation_year + 1L):max_year
if (length(actual_years) < 2L) {
   stop("Fuer den Test sind mindestens zwei Ist-Folgejahre noetig ",
        "(valuation_year <= max_year - 2).", call. = FALSE)
}

# --- M3-Residualpanel: Bewertungsstichtag valuation_year, Ist actual_years ----
claims_old <- claims_data[claims_data$Calendar_year <= valuation_year, ,
                          drop = FALSE]
historic_indices_old <- historic_indices_xmpl[
   historic_indices_xmpl$Calendar_year <= valuation_year, , drop = FALSE]
indices_old <- add_transition_factor(
   expand_historic_indices(
      historic_indices_old,
      first_orig_year = first_orig_year,
      last_orig_year = valuation_year,
      index_gross_future = 0.03,
      index_re_future = 0.02
   ),
   index_year = valuation_year
)
extended_old <- prepare_data(
   claims_data = claims_old,
   indices = indices_old,
   threshold = 400000,
   first_orig_year = first_orig_year,
   last_orig_year = valuation_year,
   expected_year_of_growing_large = 3,
   reserve_classes = reserve_classes,
   pool_of_annuities = pool_annuities
)
pools_old <- generate_pools(
   extended_claims_data = extended_old,
   reserve_classes = reserve_classes,
   years_for_pools = (valuation_year - 9L):valuation_year,
   start_of_tail = 17,
   end_of_tail = 50,
   lower_outlier_limit = -Inf,
   upper_outlier_limit = Inf,
   pool_of_annuities = pool_annuities
)
lcl <- generate_claims_list(
   extended_claims_data = extended_old,
   first_orig_year = first_orig_year,
   last_orig_year = valuation_year
)
history <- generate_history_per_claim(
   data = extended_old,
   column = "Cl_payment_cal",
   first_orig_year = first_orig_year,
   last_orig_year = valuation_year
)
t0 <- Sys.time()
series <- sicr_series(
   n = n,
   columns = "Claim_payments",
   large_claims_list = lcl,
   first_orig_year = first_orig_year,
   last_orig_year = valuation_year,
   pools = pools_old,
   indices = indices_old,
   history = history,
   seed = seed,
   progress = FALSE
)
serien_sekunden <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
actual <- actual_payments_matrix(
   claims_data, lcl$Claim_id, actual_years, columns = "Cl_payment_cal"
)
cells <- sicr_m3_cell_residuals(series, actual, years = actual_years)
write.csv(cells,
          file.path("ergebnisse",
                    paste0("methode_m8_cells_", datensatz, ".csv")),
          row.names = FALSE)

tests <- list()
year_summaries <- list()
for (residual in c("pit_residual", "normal_score")) {
   for (active_claims in c(FALSE, TRUE)) {
      mat <- sicr_m3_residual_matrix(cells, residual = residual,
                                     active_claims = active_claims)
      res <- sicr_calendar_year_test(mat, n_perm = 999L, seed = seed)
      test_id <- paste("m3_cells", residual,
                       if (active_claims) "active" else "all", sep = "_")
      tests[[length(tests) + 1L]] <- data.frame(
         dataset = datensatz,
         test = test_id,
         method = "M3-Zellresiduen (PIT/normal_score)",
         residual = residual,
         active_claims = active_claims,
         n_units = res$n_units,
         n_years = res$n_years,
         calendar_years = paste(res$years, collapse = ";"),
         statistic = res$statistic,
         p_value = res$p_value,
         n_perm = res$n_perm,
         seed = res$seed,
         between_year_sd = res$between_year_sd,
         max_abs_year_mean = res$max_abs_year_mean,
         null_quantile_95 = res$null_quantile_95,
         permutation_valid = TRUE,
         use_as_evidence = TRUE,
         stringsAsFactors = FALSE
      )
      ys <- res$year_summary
      ys$dataset <- datensatz
      ys$test <- test_id
      ys$residual <- residual
      ys$active_claims <- active_claims
      year_summaries[[length(year_summaries) + 1L]] <- ys
   }
}
tests_df <- do.call(rbind, tests)
year_df <- do.call(rbind, year_summaries)
write.csv(tests_df,
          file.path("ergebnisse",
                    paste0("methode_m8_tests_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(year_df,
          file.path("ergebnisse",
                    paste0("methode_m8_year_summary_", datensatz, ".csv")),
          row.names = FALSE)

metadata <- data.frame(
   dataset = datensatz,
   data_origin = "example",
   valuation_year = valuation_year,
   actual_years = paste(actual_years, collapse = ";"),
   first_orig_year = first_orig_year,
   n = n,
   seed_start = seed,
   seed_end = seed + n - 1L,
   n_claims = attr(cells, "n_claims"),
   n_cells = nrow(cells),
   n_informative_cells = sum(cells$informative),
   n_active_claims = length(unique(cells$claim_id[cells$informative])),
   index_year = valuation_year,
   years_for_pools = paste((valuation_year - 9L):valuation_year,
                           collapse = ";"),
   note = paste(
      "M3-Residualpanel je Schaden und Kalenderjahr aus sicr_series()",
      "(Claim_payments) gegen die tatsaechlichen Zahlungen auf nominaler",
      "Preisbasis; Beispielbestand, keine Realdaten; keine Default-Aenderung."
   ),
   stringsAsFactors = FALSE
)
write.csv(metadata,
          file.path("ergebnisse",
                    paste0("methode_m8_metadata_", datensatz, ".csv")),
          row.names = FALSE)

# --- Deskriptive Sicht: Ultimate-Backtest-Residuen der Beispieldreiecke ------
ultimate <- ultimate_backtest(
   paid = list(claims = all_claims_paid_xmpl,
               annuities = all_annuities_paid_xmpl),
   reserved = list(claims = all_claims_reserved_xmpl,
                   annuities = all_annuities_reserved_xmpl),
   benchmarks = c(claims = 0.10, annuities = 0.10)
)
write.csv(ultimate$series,
          file.path("ergebnisse", "methode_m8_ultimate_residuals.csv"),
          row.names = FALSE)
ultimate_tests <- list()
for (residual in c("benchmark_diff", "own_history_diff")) {
   mat <- sicr_m8_backtest_panel(ultimate, residual = residual)
   res <- sicr_calendar_year_test(mat, n_perm = 999L, seed = seed)
   ultimate_tests[[length(ultimate_tests) + 1L]] <- data.frame(
      test = paste("ultimate_backtest", residual, sep = "_"),
      method = "Ultimate-Backtest (2 Bestaende, Beispieldreiecke)",
      residual = residual,
      n_units = res$n_units,
      n_years = res$n_years,
      calendar_years = paste(res$years, collapse = ";"),
      statistic = res$statistic,
      p_value = res$p_value,
      n_perm = res$n_perm,
      seed = res$seed,
      between_year_sd = res$between_year_sd,
      max_abs_year_mean = res$max_abs_year_mean,
      null_quantile_95 = res$null_quantile_95,
      permutation_valid = FALSE,
      use_as_evidence = FALSE,
      note = paste(
         "Nur zwei verbundene Beispielbestaende mit ausgepraegtem",
         "Fruehjahres-Verlauf; Austauschbarkeit ueber Jahre und",
         "Unabhaengigkeit der Bestaende nicht gegeben - deskriptiv,",
         "nicht als Evidenz fuer gemeinsame Kalenderjahr-Schocks verwenden."
      ),
      stringsAsFactors = FALSE
   )
}
ultimate_tests <- do.call(rbind, ultimate_tests)
write.csv(ultimate_tests,
          file.path("ergebnisse", "methode_m8_ultimate_summary.csv"),
          row.names = FALSE)

# --- Synthetische Groessen-/Power-Kontrolle ----------------------------------
synthetic_szenarien <- c(0, 0.1, 0.2, 0.4)
replicates <- 100L
synthetic <- vector("list", length(synthetic_szenarien))
for (s in seq_along(synthetic_szenarien)) {
   ys <- synthetic_szenarien[s]
   p_werte <- numeric(replicates)
   for (r in seq_len(replicates)) {
      panel <- sicr_m8_synthetic_panel(
         n_claims = 100L, n_years = 4L, year_sd = ys,
         claim_sd = 0.2, noise_sd = 0.3, seed = 1000L + r
      )
      p_werte[r] <- sicr_calendar_year_test(
         panel, n_perm = 199L, seed = seed
      )$p_value
   }
   synthetic[[s]] <- data.frame(
      year_sd = ys,
      n_claims = 100L,
      n_years = 4L,
      claim_sd = 0.2,
      noise_sd = 0.3,
      replicates = replicates,
      n_perm = 199L,
      alpha_level = 0.05,
      rejection_rate = mean(p_werte <= 0.05),
      mean_p_value = mean(p_werte),
      median_p_value = stats::median(p_werte),
      seed = seed,
      stringsAsFactors = FALSE
   )
}
synthetic <- do.call(rbind, synthetic)
write.csv(synthetic,
          file.path("ergebnisse", "methode_m8_synthetic.csv"),
          row.names = FALSE)

cat(sprintf(
   "M8 [%s]: Bewertung %d, Ist %s, %d Schaeden, n = %d, Serien %.2f s, informative Zellen %d\n",
   datensatz, valuation_year, paste(actual_years, collapse = "-"),
   attr(cells, "n_claims"), n, serien_sekunden, sum(cells$informative)
))
print(tests_df[, c("test", "n_units", "n_years", "statistic", "p_value")],
      row.names = FALSE)
cat("Ultimate-Backtest (deskriptiv, nicht als Evidenz):\n")
print(ultimate_tests[, c("test", "n_units", "n_years", "statistic", "p_value")],
      row.names = FALSE)
cat("Synthetische Kontrolle:\n")
print(synthetic[, c("year_sd", "rejection_rate", "mean_p_value")],
      row.names = FALSE)
