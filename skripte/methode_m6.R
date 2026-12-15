#!/usr/bin/env Rscript
# Beispiel- und Messlauf zu M6 (Spaetgrossschadenzahlen stochastisch).
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m6.R [minimal|full] [n]
# Vergleicht die deterministische Fassung mit der Poisson- und (bei
# Ueberdispersion) Negativ-Binomial-Zaehlschicht um das additive
# Erwartungsmodell, mit gekoppelten Realisationsseeds und gesetzter
# RV-Prioritaet 500 Tsd. (wie in der Empfehlung); schreibt Modell-/
# Ueberdispersionskennzahlen und die Wirkung auf Verteilung, Quantile und
# RV-Anteil nach ergebnisse/.
suppressPackageStartupMessages(library(sicr))
args <- commandArgs(trailingOnly = TRUE)
datensatz <- if (length(args) >= 1L) args[[1L]] else "minimal"
n <- if (length(args) >= 2L) as.integer(args[[2L]]) else {
   if (datensatz == "minimal") 200L else 20L
}
if (!datensatz %in% c("minimal", "full")) {
   stop("datensatz muss 'minimal' oder 'full' sein.", call. = FALSE)
}
if (is.na(n) || n < 1L) stop("n muss eine positive ganze Zahl sein.", call. = FALSE)

root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M6.R"))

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
reinsurance <- reinsurance_xmpl
reinsurance$Priority <- 500000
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
   reinsurance = reinsurance
)
fall <- sicr_scenario_build(base)
modell <- ibnr_count_model(
   large_claims_list = fall$large_claims_list,
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year,
   exposure = base$exposure,
   years_for_ibnr_pools = base$years_for_ibnr_pools
)
modell_tabelle <- data.frame(
   datensatz = datensatz,
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year,
   years_for_ibnr_pools = paste(base$years_for_ibnr_pools, collapse = ";"),
   n_expected_matrix_rows = NROW(modell$expected),
   n_expected_matrix_cols = NCOL(modell$expected),
   expected_claims = modell$expected_total,
   deterministic_claims = modell$deterministic_total,
   rounding_difference = modell$rounding_difference,
   n_hist_cells = modell$overdispersion$n_cells,
   n_hist_cells_positive = modell$overdispersion$n_cells_positive,
   dispersion_df = modell$overdispersion$df,
   pearson_chi2 = modell$overdispersion$chi2,
   dispersion = modell$overdispersion$dispersion,
   dispersion_p_value = modell$overdispersion$p_value,
   overdispersed = modell$overdispersion$overdispersed,
   overdispersion_alpha_raw = modell$overdispersion$alpha_raw,
   overdispersion_alpha = modell$overdispersion$alpha,
   negbin_size = modell$overdispersion$size,
   auto_method = modell$method,
   auto_reason = modell$method_reason,
   stringsAsFactors = FALSE
)

methoden <- c("deterministic", "poisson")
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
                  "gross_mean", "gross_sd", "gross_var", "gross_tvar",
                  "net_mean", "net_sd", "net_var", "net_tvar",
                  "ibnr_mean", "ibnr_var", "ibnr_tvar",
                  "ceded_mean", "ceded_var", "ceded_tvar",
                  "rv_share_mean", "rv_share_var", "rv_share_tvar",
                  "ibnr_count_mean", "ibnr_count_sd", "ibnr_count_var",
                  "ibnr_count_min", "ibnr_count_max",
                  "expected_claims", "deterministic_claims",
                  "dispersion", "dispersion_p_value",
                  "overdispersion_alpha", "elapsed_seconds",
                  "seed", "count_seed")
effekt <- effekt[, c(spalten_vorn,
                     setdiff(names(effekt), spalten_vorn))]

dir.create("ergebnisse", showWarnings = FALSE)
write.csv(modell_tabelle,
          file.path("ergebnisse",
                    paste0("methode_m6_model_", datensatz, ".csv")),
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
cat("Wirkung auf Verteilung und RV-Anteil:\n")
print(effekt[, c("count_method", "gross_mean", "gross_sd", "gross_var",
                 "gross_tvar", "ibnr_mean", "ibnr_var", "ceded_mean",
                 "ceded_var", "ceded_tvar", "rv_share_mean",
                 "rv_share_tvar", "net_mean", "net_var", "net_tvar",
                 "ibnr_count_mean", "ibnr_count_sd", "ibnr_count_var")],
      row.names = FALSE)
cat("Vollstaendige Tabellen unter ergebnisse/methode_m6_*_", datensatz,
    ".csv\n", sep = "")
