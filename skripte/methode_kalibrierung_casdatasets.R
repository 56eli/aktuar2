#!/usr/bin/env Rscript
# Kalibrierungslauf M3-M6 auf dem oeffentlichen CASdatasets-Feuerbestand
# (freclaimset3fire9207) als klar gekennzeichneter FR/Proxy-only-Test.
#
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_kalibrierung_casdatasets.R \
#     <claims_fire.csv> <indices_1992_2007.csv> <exposure_1992_2007.csv> \
#     [out_dir] [n] [seed]
#
# Die Eingaben sind nicht im Repository (Rohdaten/Fixture-Status siehe
# methode/Realdaten.md und methode/Realdaten_Anforderung.md). Renten,
# Sterblichkeit, Age-Shift und Rueckversicherung bleiben deaktiviert (NULL);
# Indizes und Exposure sind deutsche Proxy-Reihen, die Daten sind franzoesische
# kommerzielle Feuer-Schaeden. Es werden keine Defaults geaendert und keine
# Ergebnisse als deutsche Realkalibrierung ausgegeben.
suppressPackageStartupMessages(library(sicr))

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 3L) {
   stop(paste(
      "Aufruf: Rscript skripte/methode_kalibrierung_casdatasets.R",
      "<claims.csv> <indices.csv> <exposure.csv> [out_dir] [n] [seed]"
   ), call. = FALSE)
}
claims_path <- args[[1L]]
indices_path <- args[[2L]]
exposure_path <- args[[3L]]
out_dir <- if (length(args) >= 4L) args[[4L]] else "ergebnisse"
n <- if (length(args) >= 5L) as.integer(args[[5L]]) else 2L
seed <- if (length(args) >= 6L) as.integer(args[[6L]]) else 42L
if (is.na(n) || n < 1L) stop("n muss eine positive ganze Zahl sein.",
                             call. = FALSE)
if (is.na(seed)) stop("seed muss eine ganze Zahl sein.", call. = FALSE)
for (p in c(claims_path, indices_path, exposure_path)) {
   if (!file.exists(p)) stop("Eingabedatei fehlt: ", p, call. = FALSE)
}

root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
for (f in c("M3.R", "M4.R", "M5.R", "M6.R", "Realdaten_Kalibrierung.R")) {
   source(file.path(root, "methode", f))
}
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

claims_data <- utils::read.csv(claims_path, stringsAsFactors = FALSE,
                               check.names = FALSE)
historic_indices <- utils::read.csv(indices_path, stringsAsFactors = FALSE,
                                    check.names = FALSE)
exposure <- utils::read.csv(exposure_path, stringsAsFactors = FALSE,
                            check.names = FALSE)
for (nm in c("Origin_year", "Calendar_year")) {
   claims_data[[nm]] <- as.integer(claims_data[[nm]])
}
claims_data$Cl_payment_cal <- as.numeric(claims_data$Cl_payment_cal)
claims_data$Cl_reserve <- as.numeric(claims_data$Cl_reserve)
if (!all(c("An_payment_cal", "An_reserve") %in%
         names(claims_data))) {
   stop("claims_data braucht An_payment_cal und An_reserve (auch wenn 0).",
        call. = FALSE)
}
if (any(claims_data$An_payment_cal != 0) ||
    any(claims_data$An_reserve != 0)) {
   stop("Der Proxy-Lauf verlangt deaktivierte Renten (An-Spalten = 0).",
        call. = FALSE)
}
historic_indices$Calendar_year <- as.integer(historic_indices$Calendar_year)
historic_indices$Index_gross <- as.numeric(historic_indices$Index_gross)
historic_indices$Index_re <- as.numeric(historic_indices$Index_re)
exposure$Origin_year <- as.integer(exposure$Origin_year)
exposure$Exposure <- as.numeric(exposure$Exposure)

first_orig_year <- min(claims_data$Origin_year)
last_orig_year <- max(claims_data$Calendar_year)
valuation_year <- last_orig_year - 1L
backtest_year <- last_orig_year
# index_year muss <= valuation_year sein; die urspruengliche Browser-Messung
# nutzte index_year = 2007 (ohne Backtest). Fuer den Backtest 2006 -> 2007
# wird auf 2006 indexiert (dokumentierte Annahme, kein Default).
index_year <- valuation_year
base <- sicr_proxy_base(
   claims_data = claims_data,
   historic_indices = historic_indices,
   exposure = exposure,
   valuation_year = valuation_year,
   index_year = index_year,
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year
)
label <- sicr_proxy_portfolio_label()
count_seed <- seed + 100000L
prefix <- file.path(out_dir, "methode_kalibrierung_casdatasets_fire")

kennzeichne <- function(df) {
   if (is.null(df)) return(NULL)
   df <- as.data.frame(df, stringsAsFactors = FALSE)
   df$data_origin <- NULL
   df$portfolio_label <- NULL
   cbind(
      data.frame(
         datensatz = "casdatasets_fire_proxy",
         data_origin = "real",
         portfolio_label = label,
         proxy_only = TRUE,
         stringsAsFactors = FALSE
      ),
      df
   )
}
schreibe <- function(df, name) {
   if (is.null(df)) return(invisible(NULL))
   utils::write.csv(kennzeichne(df), paste0(prefix, "_", name, ".csv"),
                    row.names = FALSE)
   invisible(NULL)
}
sha256 <- function(path) {
   out <- tryCatch(
      system2("sha256sum", shQuote(normalizePath(path)),
              stdout = TRUE, stderr = FALSE),
      error = function(e) character(0)
   )
   if (!length(out) || !nzchar(out[[1L]])) return(NA_character_)
   strsplit(out[[1L]], "[[:space:]]+")[[1L]][1L]
}

# --- M3: Ultimate-Backtesting und Verteilungsabdeckung ------------------------
triangles <- sicr_proxy_ultimate_triangles(
   claims_data, first_orig_year, last_orig_year
)
ultimate <- ultimate_backtest(
   paid = triangles$paid,
   reserved = triangles$reserved,
   benchmarks = c(claims = 0.10)
)
schreibe(ultimate$series, "m3_ultimate")
schreibe(ultimate$summary, "m3_ultimate_summary")
benchmark_cal <- tryCatch(ultimate_history_benchmark(ultimate),
                          error = function(e) NULL)
schreibe(benchmark_cal, "m3_benchmark_calibration")

vignette_base <- sicr_proxy_year_base(base, valuation_year)
case <- sicr_scenario_build(vignette_base)
series_args <- list(
   n = n,
   large_claims_list = case$large_claims_list,
   first_orig_year = vignette_base$first_orig_year,
   last_orig_year = vignette_base$last_orig_year,
   pools = case$pools,
   indices = case$indices,
   history = case$history,
   exposure = vignette_base$exposure,
   years_for_ibnr_pools = vignette_base$years_for_ibnr_pools,
   active_annuities = NULL,
   age_shift = NULL,
   mortality = NULL,
   reinsurance = NULL,
   seed = seed,
   progress = FALSE
)
series_claims <- do.call(sicr_series,
                         c(series_args, list(columns = "Claim_payments")))
actual_claims <- actual_payments_matrix(
   claims_data, case$large_claims_list$Claim_id, backtest_year,
   columns = "Cl_payment_cal"
)
m3_coverage <- list()
for (view in c("claims", "gross")) {
   cov <- distribution_coverage(
      series_claims, actual_claims,
      levels = c(0.5, 0.9, 0.95),
      groups = c("reserve_class", "origin_year", "dev_year"),
      include_overall = TRUE
   )
   m3_coverage[[view]] <- cbind(
      data.frame(view = view, stringsAsFactors = FALSE),
      cov
   )
}
m3_coverage <- do.call(rbind, m3_coverage)
rownames(m3_coverage) <- NULL
schreibe(m3_coverage, "m3_coverage")

# --- M4: Poolstabilitaet, feste/adaptive Schwellen und EB-Pooling ------------
m4_variants <- list(
   fixed_min_pool_size_5 = list(min_pool_size = 5L,
                                min_pretail_tail_pool_size = 5L),
   fixed_min_pool_size_10 = list(min_pool_size = 10L,
                                 min_pretail_tail_pool_size = 10L),
   adaptive_rel_se_0_5 = list(adaptive_target_rel_se = 0.5,
                              adaptive_pretail_tail_target_rel_se = 0.5),
   adaptive_rel_se_0_75 = list(adaptive_target_rel_se = 0.75,
                               adaptive_pretail_tail_target_rel_se = 0.75),
   adaptive_rel_se_1_0 = list(adaptive_target_rel_se = 1.0,
                              adaptive_pretail_tail_target_rel_se = 1.0),
   adaptive_rel_se_0_5_cap10 = list(
      adaptive_target_rel_se = 0.5,
      adaptive_pretail_tail_target_rel_se = 0.5,
      adaptive_max_pool_size = 10L
   ),
   eb_point = list(eb_pooling = list(uncertainty = FALSE)),
   eb_uncertainty = list(eb_pooling = list(uncertainty = TRUE))
)
m4 <- sicr_pool_threshold_calibration(
   base,
   variants = m4_variants,
   n = n,
   seed = seed,
   valuation_year = valuation_year,
   views = c("claims", "gross")
)
schreibe(m4$coverage, "m4_coverage")
schreibe(m4$ranking, "m4_ranking")
schreibe(m4$pool_summary, "m4_pool_summary")

# --- M5: M/T, Tail-Formen (ohne Sterblichkeit/Renten) ------------------------
m5_scenarios <- sicr_proxy_m5_scenarios(base$start_of_tail, base$end_of_tail)
m5 <- sicr_tail_calibration_diagnostic(
   base,
   scenarios = m5_scenarios,
   n = n,
   seed = seed,
   valuation_year = valuation_year,
   horizons = 1L,
   views = c("claims", "gross"),
   data_origin = "real",
   portfolio_label = label
)
schreibe(m5$coverage, "m5_coverage")
schreibe(m5$ranking, "m5_ranking")
schreibe(m5$topic_evidence, "m5_topics")
schreibe(m5$recommendation, "m5_recommendation")

# --- M6: Zaehlschicht-Kalibrierung -------------------------------------------
m6 <- sicr_count_calibration_diagnostic(
   base,
   valuation_year = valuation_year,
   n = n,
   seed = seed,
   count_seed = count_seed,
   data_origin = "real",
   portfolio_label = label
)
schreibe(m6$coverage, "m6_coverage")
schreibe(m6$ranking, "m6_ranking")
schreibe(m6$ranking_method, "m6_ranking_method")
schreibe(m6$models, "m6_models")
schreibe(m6$topic_evidence, "m6_topics")
schreibe(m6$recommendation, "m6_recommendation")

metadata <- data.frame(
   datensatz = "casdatasets_fire_proxy",
   data_origin = "real",
   portfolio_label = label,
   proxy_only = TRUE,
   annuities_enabled = FALSE,
   reinsurance_enabled = FALSE,
   mortality_enabled = FALSE,
   age_shift_enabled = FALSE,
   source_claims_file = basename(claims_path),
   source_claims_sha256 = sha256(claims_path),
   source_claims_rows = nrow(claims_data),
   source_claims_claims = length(unique(claims_data$Claim_id)),
   source_indices_file = basename(indices_path),
   source_indices_sha256 = sha256(indices_path),
   source_exposure_file = basename(exposure_path),
   source_exposure_sha256 = sha256(exposure_path),
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year,
   valuation_year = valuation_year,
   backtest_year = backtest_year,
   index_year = base$index_year,
   threshold = base$threshold,
   expected_year_of_growing_large = base$expected_year_of_growing_large,
   reserve_classes = paste(base$reserve_classes, collapse = ";"),
   years_for_pools = paste(base$years_for_pools, collapse = ";"),
   years_for_ibnr_pools = paste(base$years_for_ibnr_pools,
                                collapse = ";"),
   start_of_tail = base$start_of_tail,
   end_of_tail = base$end_of_tail,
   index_gross_future = base$index_gross_future,
   index_re_future = base$index_re_future,
   m5_scenarios = paste(names(m5_scenarios), collapse = ";"),
   n = n,
   seed = seed,
   seed_range = paste(seed, seed + n - 1L, sep = ";"),
   count_seed = count_seed,
   m6_variants = paste(m6$metadata$variants, collapse = ";"),
   m6_methods_baseline = paste(unique(m6$coverage$count_method[
      m6$coverage$variant == m6$metadata$variants[1L]
   ]), collapse = ";"),
   default_changed = FALSE,
   calibration_status = "public_realdata_proxy_only_fr",
   limitations = paste(
      "Franzoesische kommerzielle Feuerdaten statt deutscher Einzelschaeden;",
      "deutsche CPI-/GDV-Reihen sind Proxys fuer Indizes/Exposure; keine",
      "Renten, Sterblichkeit, Age-Shift- oder echten Rueckversicherungsdaten",
      "(alle NULL/deaktiviert); Ein-Jahres-Backtest 2006 -> 2007;",
      "Ergebnisse sind Proxy-Diagnosen, keine deutsche Realkalibrierung und",
      "keine Default-Aenderung."
   ),
   r_version = paste(R.version$major, R.version$minor, sep = "."),
   sicr_version = as.character(utils::packageVersion("sicr")),
   stringsAsFactors = FALSE
)
utils::write.csv(metadata, paste0(prefix, "_metadata.csv"), row.names = FALSE)

cat(sprintf(
   paste0("CASdatasets FR/Proxy-only: M3-M6, Bewertung %d, Backtest %d, ",
          "n = %d, Seed %d..%d, Laengen: claims %d Zeilen / %d Schaeden\n"),
   valuation_year, backtest_year, n, seed, seed + n - 1L,
   nrow(claims_data), length(unique(claims_data$Claim_id))
))
cat("M3 Ultimate:", ultimate$summary$n_metric[1L], "Kennzahljahre, Mittel",
    format(ultimate$summary$mean_metric[1L], digits = 4), "\n")
cat("M4 empfohlene Variante (illustrativ):", m4$recommended_variant, "\n")
cat("M5 empfohlenes Szenario (illustrativ):", m5$recommended_scenario, "\n")
cat("M6 empfohlene Variante (illustrativ):", m6$recommended_variant, "\n")
cat("Tabellen unter ", prefix, "_*.csv\n", sep = "")
