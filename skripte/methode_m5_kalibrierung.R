#!/usr/bin/env Rscript
# Kalibrierungs-/Diagnoselauf zu M5 auf den Beispieldaten.
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m5_kalibrierung.R [minimal|full] [n]
# Fuehrt sicr_tail_calibration_diagnostic() auf dem Beispieldatensatz aus
# (data_origin = "example", Bewertung 2020, Ist-Horizonte 2021-2023,
# Szenario-Raster aus M/T/Tail-Form/Renten-Nachlauf/Sterblichkeit/
# Generationstafel). Schreibt Coverage, Ranking, Themenbelege, Empfehlung,
# Entscheidungsvorlage und Metadaten nach ergebnisse/. Die Daten sind
# Beispiel-/synthetische Dummy-Daten; die Empfehlung ist nur illustrativ, keine
# Kalibrierung auf Realbestaenden und keine Default-Aenderung.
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
valuation_year <- 2020L
horizons <- 3L

base <- list(
   claims_data = claims_data,
   historic_indices = historic_indices_xmpl,
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year,
   threshold = 400000,
   expected_year_of_growing_large = 3,
   reserve_classes = reserve_classes,
   pool_of_annuities = pool_annuities,
   index_year = valuation_year,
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
res <- sicr_tail_calibration_diagnostic(
   base,
   scenarios = szenarien,
   n = n,
   seed = 12345L,
   valuation_year = valuation_year,
   horizons = horizons,
   paid = list(claims = all_claims_paid_xmpl,
               annuities = all_annuities_paid_xmpl),
   reserved = list(claims = all_claims_reserved_xmpl,
                   annuities = all_annuities_reserved_xmpl),
   benchmarks = c(claims = benchmark_demo, annuities = benchmark_demo),
   data_origin = "example",
   portfolio_label = paste0("Beispieldatensatz ", datensatz)
)

prefix <- paste0("ergebnisse/methode_m5_kalibrierung_", datensatz)
write.csv(
   cbind(data.frame(datensatz = datensatz, data_origin = res$data_origin,
                    portfolio_label = res$portfolio_label,
                    stringsAsFactors = FALSE),
         res$coverage),
   paste0(prefix, "_coverage.csv"), row.names = FALSE
)
write.csv(
   cbind(data.frame(datensatz = datensatz, data_origin = res$data_origin,
                    stringsAsFactors = FALSE),
         res$ranking),
   paste0(prefix, "_ranking.csv"), row.names = FALSE
)
write.csv(
   cbind(data.frame(datensatz = datensatz, data_origin = res$data_origin,
                    stringsAsFactors = FALSE),
         res$ranking_by_view),
   paste0(prefix, "_ranking_view.csv"), row.names = FALSE
)
write.csv(
   cbind(data.frame(datensatz = datensatz, data_origin = res$data_origin,
                    stringsAsFactors = FALSE),
         res$topic_evidence),
   paste0(prefix, "_topics.csv"), row.names = FALSE
)
write.csv(
   cbind(data.frame(datensatz = datensatz, stringsAsFactors = FALSE),
         res$recommendation),
   paste0(prefix, "_recommendation.csv"), row.names = FALSE
)
write.csv(
   cbind(data.frame(datensatz = datensatz, stringsAsFactors = FALSE),
         res$decision_template),
   paste0(prefix, "_decision_template.csv"), row.names = FALSE
)
write.csv(
   data.frame(
      datensatz = datensatz,
      data_origin = res$metadata$data_origin,
      portfolio_label = res$metadata$portfolio_label,
      valuation_year = res$metadata$valuation_year,
      backtest_year = res$metadata$backtest_year,
      backtest_years = paste(res$metadata$backtest_years, collapse = ";"),
      horizons = res$metadata$horizons,
      n = res$metadata$n,
      seed_start = res$metadata$seed_range[1L],
      seed_end = res$metadata$seed_range[2L],
      calibration_status = res$metadata$calibration_status,
      default_changed = res$metadata$default_changed,
      limitation_origin = res$limitations[1L],
      limitation_horizon = res$limitations[2L],
      note = res$metadata$note,
      stringsAsFactors = FALSE
   ),
   paste0(prefix, "_metadata.csv"), row.names = FALSE
)
write.csv(
   cbind(data.frame(datensatz = datensatz, stringsAsFactors = FALSE),
         res$ultimate_summary),
   paste0(prefix, "_ultimate.csv"), row.names = FALSE
)

cat(sprintf("Datensatz: %s (%s), Bewertung %d, Ist-Horizonte %s, Szenarien inkl. Baseline: %d, n = %d, Seed %d..%d, Laufzeit %.2f s\n",
            datensatz, res$metadata$portfolio_label, res$valuation_year,
            paste(res$backtest_years, collapse = ", "),
            res$metadata$n_scenarios, res$n, res$seed_range[1L],
            res$seed_range[2L], res$elapsed_seconds))
cat("Ranking (Score = coverage_error + pit_error, illustrativ):\n")
print(res$ranking[, c("rank", "scenario", "coverage_error", "pit_error",
                      "score", "mean_crps", "mean_delta_crps",
                      "delta_score_vs_baseline")], row.names = FALSE)
cat("Themenbelege:\n")
print(res$topic_evidence[, c("topic", "n_scenarios", "best_scenario",
                             "delta_score", "best_mean_delta_crps",
                             "evidence_status")], row.names = FALSE)
cat("Empfehlung (keine Default-Aenderung):\n")
print(res$recommendation[, c("topic", "best_scenario", "default_change",
                             "decision_status")], row.names = FALSE)
cat("Grenzen:\n")
cat(paste0("- ", res$limitations), sep = "\n")
cat("Vollstaendige Tabellen unter ", prefix, "_{coverage,ranking,ranking_view,topics,recommendation,decision_template,metadata,ultimate}.csv\n",
    sep = "")
