#!/usr/bin/env Rscript
# Beispiel- und Messlauf zu M6 (Spaetgrossschadenzahlen stochastisch).
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m6.R [minimal|full|vignette] [n]
# Vergleicht die deterministische Fassung mit der Poisson- und (bei
# Ueberdispersion) Negativ-Binomial-Zaehlschicht sowie dem nichtparametrischen
# multiplikativen O/E-Bootstrap der additiven Faktoren/Residuen um das additive Erwartungsmodell,
# mit gekoppelten Realisationsseeds und gesetzter RV-Prioritaet 500 Tsd. (wie
# in der Empfehlung); schreibt Modell-/Ueberdispersionskennzahlen und die
# Wirkung auf Verteilung, Quantile und RV-Anteil nach ergebnisse/. Zusaetzlich
# vergleicht er die optionalen Varianten des alpha-Schaetzers (Momente/MLE)
# und der Zellbuendelung (keine/Buendelung benachbarter Anfalljahre je
# Abwicklungsjahr).
suppressPackageStartupMessages(library(sicr))
args <- commandArgs(trailingOnly = TRUE)
datensatz <- if (length(args) >= 1L) args[[1L]] else "minimal"
n <- if (length(args) >= 2L) as.integer(args[[2L]]) else {
   if (datensatz == "minimal") 200L else 20L
}
if (!datensatz %in% c("minimal", "full", "vignette")) {
   stop("datensatz muss 'minimal', 'full' oder 'vignette' sein.",
        call. = FALSE)
}
if (is.na(n) || n < 1L) stop("n muss eine positive ganze Zahl sein.", call. = FALSE)

root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M6.R"))

first_orig_year <- 1989L
reserve_classes <- c(1, 200001, 400001, 700001, 1400001)
if (datensatz == "vignette") {
   # Vignettenbeispiel: Reservierung 2022 (wie in M3).
   last_orig_year <- 2022L
   years_for_pools <- 2014:2022
   years_for_ibnr_pools <- 2014:2022
   claims_data <- claims_data_xmpl[
      claims_data_xmpl$Calendar_year <= last_orig_year, , drop = FALSE
   ]
   historic_indices <- historic_indices_xmpl[
      historic_indices_xmpl$Calendar_year <= last_orig_year, , drop = FALSE
   ]
   pool_annuities <- pool_of_annuities_xmpl
   active_annuities <- active_annuities_xmpl[
      active_annuities_xmpl$Entering_year <= last_orig_year &
         active_annuities_xmpl$Annuity_start <= last_orig_year &
         (active_annuities_xmpl$Annuity_end == 0L |
             active_annuities_xmpl$Annuity_end > last_orig_year),
      , drop = FALSE
   ]
   active_annuities$Calendar_year <- last_orig_year
   exposure <- exposure_xmpl[
      exposure_xmpl$Origin_year <= last_orig_year, , drop = FALSE
   ]
   reinsurance <- reinsurance_xmpl[
      reinsurance_xmpl$Origin_year <= last_orig_year, , drop = FALSE
   ]
} else {
   last_orig_year <- 2023L
   years_for_pools <- 2014:2023
   years_for_ibnr_pools <- 2014:2023
   historic_indices <- historic_indices_xmpl
   exposure <- exposure_xmpl
   reinsurance <- reinsurance_xmpl
   if (datensatz == "minimal") {
      claims_data <- minimal_claims_data_xmpl
      pool_annuities <- minimal_pool_of_annuities_xmpl
      active_annuities <- minimal_active_annuities_xmpl
   } else {
      claims_data <- claims_data_xmpl
      pool_annuities <- pool_of_annuities_xmpl
      active_annuities <- active_annuities_xmpl
   }
}
reinsurance$Priority <- 500000
base <- list(
   claims_data = claims_data,
   historic_indices = historic_indices,
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year,
   threshold = 400000,
   expected_year_of_growing_large = 3,
   reserve_classes = reserve_classes,
   pool_of_annuities = pool_annuities,
   index_year = 2022L,
   index_gross_future = 0.03,
   index_re_future = 0.02,
   years_for_pools = years_for_pools,
   years_for_ibnr_pools = years_for_ibnr_pools,
   start_of_tail = 17,
   end_of_tail = 50,
   lower_outlier_limit = -Inf,
   upper_outlier_limit = Inf,
   exposure = exposure,
   active_annuities = active_annuities,
   age_shift = age_shift_xmpl,
   mortality = mortality_xmpl,
   reinsurance = reinsurance
)
fall <- sicr_scenario_build(base)

varianten_def <- list(
   list(alpha_method = "moments", cell_pooling = "none",
        cell_pool_width = 1L),
   list(alpha_method = "mle", cell_pooling = "none",
        cell_pool_width = 1L)
)
for (w in c(2L, 3L, 5L)) {
   for (am in c("moments", "mle")) {
      varianten_def[[length(varianten_def) + 1L]] <- list(
         alpha_method = am, cell_pooling = "origin_cohort",
         cell_pool_width = w
      )
   }
}
varianten_zeilen <- vector("list", length(varianten_def))
modelle <- vector("list", length(varianten_def))
for (i in seq_along(varianten_def)) {
   vd <- varianten_def[[i]]
   m <- ibnr_count_model(
      large_claims_list = fall$large_claims_list,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      exposure = exposure,
      years_for_ibnr_pools = years_for_ibnr_pools,
      alpha_method = vd$alpha_method,
      cell_pooling = vd$cell_pooling,
      cell_pool_width = vd$cell_pool_width
   )
   modelle[[i]] <- m
   o <- m$overdispersion
   varianten_zeilen[[i]] <- data.frame(
      datensatz = datensatz,
      alpha_method = vd$alpha_method,
      cell_pooling = vd$cell_pooling,
      cell_pool_width = vd$cell_pool_width,
      expected_claims = m$expected_total,
      deterministic_claims = m$deterministic_total,
      rounding_difference = m$rounding_difference,
      n_hist_cells = o$n_cells,
      n_hist_cells_positive = o$n_cells_positive,
      n_estimation_cells = o$n_estimation_cells,
      dispersion_df = o$df,
      pearson_chi2 = o$chi2,
      dispersion = o$dispersion,
      dispersion_p_value = o$p_value,
      overdispersed = o$overdispersed,
      alpha_moments_raw = o$alpha_moments_raw,
      alpha_moments = o$alpha_moments,
      alpha_mle = o$alpha_mle,
      alpha_raw = o$alpha_raw,
      alpha = o$alpha,
      negbin_size = o$size,
      loglik_poisson = o$loglik_poisson,
      loglik_mle = o$loglik_mle,
      auto_method = m$method,
      auto_reason = m$method_reason,
      stringsAsFactors = FALSE
   )
}
varianten_tabelle <- do.call(rbind, varianten_zeilen)
modell <- modelle[[1L]]

modell_tabelle <- data.frame(
   datensatz = datensatz,
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year,
   years_for_ibnr_pools = paste(years_for_ibnr_pools, collapse = ";"),
   n_expected_matrix_rows = NROW(modell$expected),
   n_expected_matrix_cols = NCOL(modell$expected),
   expected_claims = modell$expected_total,
   deterministic_claims = modell$deterministic_total,
   rounding_difference = modell$rounding_difference,
   n_hist_cells = modell$overdispersion$n_cells,
   n_hist_cells_positive = modell$overdispersion$n_cells_positive,
   n_estimation_cells = modell$overdispersion$n_estimation_cells,
   dispersion_df = modell$overdispersion$df,
   pearson_chi2 = modell$overdispersion$chi2,
   dispersion = modell$overdispersion$dispersion,
   dispersion_p_value = modell$overdispersion$p_value,
   overdispersed = modell$overdispersion$overdispersed,
   overdispersion_alpha_raw = modell$overdispersion$alpha_raw,
   overdispersion_alpha = modell$overdispersion$alpha,
   negbin_size = modell$overdispersion$size,
   alpha_method = modell$alpha_method,
   cell_pooling = modell$cell_pooling,
   cell_pool_width = modell$cell_pool_width,
   overdispersion_alpha_moments_raw =
      modell$overdispersion$alpha_moments_raw,
   overdispersion_alpha_moments = modell$overdispersion$alpha_moments,
   overdispersion_alpha_mle = modell$overdispersion$alpha_mle,
   overdispersion_loglik_poisson = modell$overdispersion$loglik_poisson,
   overdispersion_loglik_mle = modell$overdispersion$loglik_mle,
   auto_method = modell$method,
   auto_reason = modell$method_reason,
   bootstrap_n_cells = modell$bootstrap$n_cells,
   bootstrap_ratio_mean = modell$bootstrap$ratio_mean,
   bootstrap_ratio_sd = modell$bootstrap$ratio_sd,
   stringsAsFactors = FALSE
)

methoden <- c("deterministic", "poisson", "bootstrap")
if (modell$overdispersion$alpha > 0) methoden <- c(methoden, "negbin")
ergebnisse <- vector("list", length(methoden))
for (i in seq_along(methoden)) {
   methode <- methoden[i]
   kat <- system.time({
      lauf <- sicr_count_layer_run(base, n = n, seed = 12345L,
                                   count_method = methode,
                                   count_seed = 112345L, progress = FALSE)
   })
   zeile <- lauf$metrics
   zeile$datensatz <- datensatz
   zeile$n <- n
   zeile$seed <- 12345L
   zeile$count_seed <- 112345L
   zeile$elapsed_seconds <- kat[["elapsed"]]
   zeile$count_method <- methode
   ergebnisse[[i]] <- zeile
}
effekt <- do.call(rbind, ergebnisse)
spalten_vorn <- c("datensatz", "n", "count_method", "method",
                  "alpha_method", "cell_pooling", "cell_pool_width",
                  "gross_mean", "gross_sd", "gross_var", "gross_tvar",
                  "net_mean", "net_sd", "net_var", "net_tvar",
                  "ibnr_mean", "ibnr_var", "ibnr_tvar",
                  "ceded_mean", "ceded_var", "ceded_tvar",
                  "rv_share_mean", "rv_share_var", "rv_share_tvar",
                  "ibnr_count_mean", "ibnr_count_sd", "ibnr_count_var",
                  "ibnr_count_min", "ibnr_count_max",
                  "expected_claims", "deterministic_claims",
                  "dispersion", "dispersion_p_value",
                  "overdispersion_alpha",
                  "bootstrap_n_cells", "bootstrap_ratio_mean",
                  "bootstrap_ratio_sd", "elapsed_seconds",
                  "seed", "count_seed")
effekt <- effekt[, c(spalten_vorn,
                     setdiff(names(effekt), spalten_vorn))]

dir.create("ergebnisse", showWarnings = FALSE)
write.csv(modell_tabelle,
          file.path("ergebnisse",
                    paste0("methode_m6_model_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(varianten_tabelle,
          file.path("ergebnisse",
                    paste0("methode_m6_variants_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(effekt,
          file.path("ergebnisse",
                    paste0("methode_m6_effect_", datensatz, ".csv")),
          row.names = FALSE)

cat(sprintf("Datensatz: %s, n = %d, Seed %d..%d, Zaehlseed %d, RV-Prioritaet %.0f\n",
            datensatz, n, 12345L, 12345L + n - 1L, 112345L,
            reinsurance$Priority[1L]))
cat("Zaehlmodell und Ueberdispersion:\n")
print(modell_tabelle, row.names = FALSE)
cat("Variantenvergleich (alpha-Schaetzer und Zellbuendelung):\n")
print(varianten_tabelle[, c("alpha_method", "cell_pooling",
                            "cell_pool_width", "n_estimation_cells",
                            "dispersion_df", "dispersion",
                            "dispersion_p_value", "alpha_moments",
                            "alpha_mle", "alpha", "auto_method")],
      row.names = FALSE)
cat("Wirkung auf Verteilung und RV-Anteil:\n")
print(effekt[, c("count_method", "gross_mean", "gross_sd", "gross_var",
                 "gross_tvar", "ibnr_mean", "ibnr_var", "ceded_mean",
                 "ceded_var", "ceded_tvar", "rv_share_mean",
                 "rv_share_tvar", "net_mean", "net_var", "net_tvar",
                 "ibnr_count_mean", "ibnr_count_sd", "ibnr_count_var",
                 "bootstrap_n_cells", "bootstrap_ratio_sd")],
      row.names = FALSE)
cat("Vollstaendige Tabellen unter ergebnisse/methode_m6_*_", datensatz,
    ".csv\n", sep = "")
