#!/usr/bin/env Rscript
# Beispiel- und Messlauf zu M1 (Verteilung und Risikomaße).
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m1.R [minimal|full] [n]
# Ruft sicr() je Realisation auf und weist Laufzeit, Speicherbedarf sowie
# Quantile/VaR/TVaR fuer brutto und netto aus.
suppressPackageStartupMessages(library(sicr))
args <- commandArgs(trailingOnly = TRUE)
datensatz <- if (length(args) >= 1L) args[[1L]] else "minimal"
n <- if (length(args) >= 2L) as.integer(args[[2L]]) else 50L
if (!datensatz %in% c("minimal", "full")) {
   stop("datensatz muss 'minimal' oder 'full' sein.", call. = FALSE)
}
if (is.na(n) || n < 1L) stop("n muss eine positive ganze Zahl sein.", call. = FALSE)

root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "M1.R"))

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

indices <- add_transition_factor(
   expand_historic_indices(historic_indices_xmpl,
                           first_orig_year = first_orig_year,
                           last_orig_year = last_orig_year,
                           index_gross_future = 0.03,
                           index_re_future = 0.02),
   index_year = 2022L)
extended <- prepare_data(claims_data = claims_data,
                         indices = indices,
                         threshold = 400000,
                         first_orig_year = first_orig_year,
                         last_orig_year = last_orig_year,
                         expected_year_of_growing_large = 3,
                         reserve_classes = reserve_classes,
                         pool_of_annuities = pool_annuities)
pools <- generate_pools(extended_claims_data = extended,
                        reserve_classes = reserve_classes,
                        years_for_pools = 2014:2023,
                        start_of_tail = 17,
                        end_of_tail = 50,
                        lower_outlier_limit = -Inf,
                        upper_outlier_limit = Inf,
                        pool_of_annuities = pool_annuities)
large_claims_list <- generate_claims_list(extended, first_orig_year,
                                          last_orig_year)
history <- generate_history_per_claim(extended, "Cl_payment_cal",
                                      first_orig_year, last_orig_year)
ibnr_list <- prepare_ibnr(large_claims_list = large_claims_list,
                          first_orig_year = first_orig_year,
                          last_orig_year = last_orig_year,
                          exposure = exposure_xmpl,
                          years_for_ibnr_pools = 2014:2023)[[1L]]

zeit <- system.time({
   r <- sicr_realisations(n = n,
                          large_claims_list = large_claims_list,
                          first_orig_year = first_orig_year,
                          last_orig_year = last_orig_year,
                          pools = pools,
                          indices = indices,
                          history = history,
                          exposure = exposure_xmpl,
                          years_for_ibnr_pools = 2014:2023,
                          active_annuities = active_annuities,
                          age_shift = age_shift_xmpl,
                          mortality = mortality_xmpl,
                          reinsurance = reinsurance_xmpl,
                          seed = 12345L,
                          progress = FALSE)
})
bericht <- sicr_risk_report(r, views = c("gross", "net"),
                            probs = c(0.5, 0.9, 0.95, 0.99, 0.995),
                            n_boot = 200L, seed = 12345L)
gc_info <- gc()
peak_mb <- NA_real_
status_pfad <- "/proc/self/status"
if (file.exists(status_pfad)) {
   status <- readLines(status_pfad, warn = FALSE)
   hwm <- status[grepl("^VmHWM:", status)]
   if (length(hwm) == 1L) {
      peak_mb <- as.numeric(strsplit(trimws(hwm), "\\s+")[[1L]][2L]) / 1024
   }
}

cat(sprintf("Datensatz: %s, n = %d, Schaeden = %d, IBNR-Schaeden = %d\n",
            datensatz, n, NROW(large_claims_list), NROW(ibnr_list)))
cat(sprintf("Laufzeit sicr_realisations: %.2f s (Schleife %.2f s)\n",
            zeit[["elapsed"]], r$elapsed_seconds))
cat(sprintf("Speicher: Objekt %.2f MB, R max used %.2f MB, Prozess VmHWM %.2f MB\n",
            as.numeric(object.size(r)) / 1024^2,
            max(gc_info[, 6L]), peak_mb))
print(bericht, row.names = FALSE)
