#!/usr/bin/env Rscript
# Kalibrierungs-/Diagnoselauf zu M6 (Zaehlschicht).
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m6_kalibrierung.R [minimal|full] [n] [n_sim_synthetisch]
# Fuehrt sicr_count_calibration_diagnostic() auf dem Beispieldatensatz aus
# (data_origin = "example", Bewertung 2022, Ist 2023, Varianten fuer
# alpha-Schaetzer, Zellbuendelung, Ueberdispersion und Zaehlmethoden inkl.
# nichtparametrischem O/E-Bootstrap, validiert mit der M3-Abdeckung) und
# zusaetzlich sicr_m6_synthetic_calibration() auf synthetischen NB2-/Poisson-
# Daten mit bekanntem alpha (Groesse/Power der Ueberdispersionspruefung,
# Bias/RMSE der alpha-Schaetzer, M3-Abdeckung gegen die bekannte Wahrheit).
# Schreibt Coverage, Ranking, Modelle, Themenbelege, Empfehlung,
# Entscheidungsvorlage, Metadaten und synthetische Kalibriertabellen nach
# ergebnisse/. Die Empfehlung ist illustrativ, keine Kalibrierung auf
# Realbestaenden und keine Default-Aenderung.
suppressPackageStartupMessages(library(sicr))
args <- commandArgs(trailingOnly = TRUE)
datensatz <- if (length(args) >= 1L) args[[1L]] else "minimal"
n <- if (length(args) >= 2L) as.integer(args[[2L]]) else 2L
n_synthetisch <- if (length(args) >= 3L) as.integer(args[[3L]]) else 50L
if (!datensatz %in% c("minimal", "full")) {
   stop("datensatz muss 'minimal' oder 'full' sein.", call. = FALSE)
}
if (is.na(n) || n < 1L) stop("n muss eine positive ganze Zahl sein.", call. = FALSE)
if (is.na(n_synthetisch) || n_synthetisch < 1L) {
   stop("n_sim_synthetisch muss eine positive ganze Zahl sein.",
        call. = FALSE)
}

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

res <- sicr_count_calibration_diagnostic(
   base,
   valuation_year = 2022L,
   n = n,
   seed = 12345L,
   count_seed = 112345L,
   data_origin = "example",
   portfolio_label = paste0("Beispieldatensatz ", datensatz)
)

prefix <- paste0("ergebnisse/methode_m6_kalibrierung_", datensatz)
write.csv(
   cbind(data.frame(datensatz = datensatz, data_origin = res$data_origin,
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
         res$ranking_method),
   paste0(prefix, "_ranking_method.csv"), row.names = FALSE
)
write.csv(
   cbind(data.frame(datensatz = datensatz, data_origin = res$data_origin,
                    stringsAsFactors = FALSE),
         res$models),
   paste0(prefix, "_models.csv"), row.names = FALSE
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
      n = res$metadata$n,
      seed_start = res$metadata$seed_range[1L],
      seed_end = res$metadata$seed_range[2L],
      count_seed = res$metadata$count_seed,
      n_variants = res$metadata$n_variants,
      variants = paste(res$metadata$variants, collapse = ";"),
      calibration_status = res$metadata$calibration_status,
      default_changed = res$metadata$default_changed,
      limitation_origin = res$limitations[1L],
      limitation_dispersion = res$limitations[2L],
      limitation_bootstrap = res$limitations[3L],
      note = res$metadata$note,
      stringsAsFactors = FALSE
   ),
   paste0(prefix, "_metadata.csv"), row.names = FALSE
)

syn <- sicr_m6_synthetic_calibration(
   n_sim = n_synthetisch,
   seed = 12345L
)
syn_prefix <- "ergebnisse/methode_m6_synthetisch"
write.csv(syn$overdispersion,
          paste0(syn_prefix, "_overdispersion.csv"), row.names = FALSE)
write.csv(syn$alpha_estimates,
          paste0(syn_prefix, "_alpha.csv"), row.names = FALSE)
write.csv(syn$m3_coverage,
          paste0(syn_prefix, "_m3_coverage.csv"), row.names = FALSE)
write.csv(
   data.frame(
      data_origin = syn$metadata$data_origin,
      alpha_values = paste(syn$metadata$alpha_values, collapse = ";"),
      n_sim = syn$metadata$n_sim,
      n_orig = syn$metadata$n_orig,
      n_dev = syn$metadata$n_dev,
      n_cells = syn$metadata$n_cells,
      exposure = syn$metadata$exposure,
      factors = paste(syn$metadata$factors, collapse = ";"),
      dispersion_levels = paste(syn$metadata$dispersion_levels,
                                collapse = ";"),
      cell_pool_widths = paste(syn$metadata$cell_pool_widths,
                               collapse = ";"),
      alpha_methods = paste(syn$metadata$alpha_methods, collapse = ";"),
      levels = paste(syn$metadata$levels, collapse = ";"),
      n_predict = syn$metadata$n_predict,
      seed = syn$metadata$seed,
      calibration_status = syn$metadata$calibration_status,
      default_changed = syn$metadata$default_changed,
      note = syn$metadata$note,
      stringsAsFactors = FALSE
   ),
   paste0(syn_prefix, "_metadata.csv"), row.names = FALSE
)

cat(sprintf("Datensatz: %s (%s), Bewertung %d, Ist %d, Varianten: %d, n = %d, Seed %d..%d, Zaehlseed %d, Laufzeit %.2f s\n",
            datensatz, res$metadata$portfolio_label, res$valuation_year,
            res$backtest_year, res$metadata$n_variants, res$n,
            res$seed_range[1L], res$seed_range[2L], res$count_seed,
            res$elapsed_seconds))
cat("Ranking der Varianten (Score = coverage_error + pit_error, illustrativ):\n")
print(res$ranking[, c("rank", "variant", "alpha_method", "cell_pooling",
                      "cell_pool_width", "dispersion_alpha",
                      "coverage_error", "pit_error", "score",
                      "delta_score_vs_baseline")], row.names = FALSE)
cat("Themenbelege:\n")
print(res$topic_evidence[, c("topic", "n_variants", "best_variant",
                             "best_method", "delta_score",
                             "evidence_status")], row.names = FALSE)
cat("Empfehlung (keine Default-Aenderung):\n")
print(res$recommendation[, c("topic", "best_variant", "best_method",
                             "default_change", "decision_status")],
      row.names = FALSE)
cat(sprintf("Synthetische Kalibrierung: %d Simulationen je alpha (%s), %d x %d Zellen, n_predict = %d, Laufzeit %.2f s\n",
            syn$metadata$n_sim,
            paste(syn$metadata$alpha_values, collapse = ", "),
            syn$metadata$n_orig, syn$metadata$n_dev,
            syn$metadata$n_predict, syn$elapsed_seconds))
cat("Ueberdispersionspruefung (Groesse/Power):\n")
print(syn$overdispersion[, c("alpha_true", "cell_pooling",
                             "cell_pool_width", "dispersion_level",
                             "type", "dispersion_mean", "rejection_rate")],
      row.names = FALSE)
cat("alpha-Schaetzer (Bias/RMSE):\n")
print(syn$alpha_estimates[, c("alpha_true", "cell_pooling",
                              "cell_pool_width", "alpha_method",
                              "alpha_bias", "alpha_rmse", "zero_share")],
      row.names = FALSE)
cat("M3-Abdeckung gegen bekannte Wahrheit:\n")
print(syn$m3_coverage[, c("alpha_true", "model", "alpha_method",
                          "cell_pooling", "cell_pool_width",
                          "coverage_50", "coverage_90", "coverage_95",
                          "pit_mean", "crps_mean")], row.names = FALSE)
cat("Grenzen:\n")
cat(paste0("- ", res$limitations), sep = "\n")
cat("Vollstaendige Tabellen unter ", prefix,
    "_{coverage,ranking,ranking_method,models,topics,recommendation,decision_template,metadata}.csv und ",
    syn_prefix, "_{overdispersion,alpha,m3_coverage,metadata}.csv\n",
    sep = "")
