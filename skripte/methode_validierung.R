#!/usr/bin/env Rscript
# Messlauf zu Punkt 4: Eingabe-/Annahme-Pruefung und Reconciliation.
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_validierung.R [minimal|full]
# Prueft die Beispielbasis mit sicr_validate(), fuehrt einen kleinen
# Standardlauf fuer die Reconciliation (Brutto = Zediert + Netto) aus und
# schreibt den maschinenlesbaren Bericht nach ergebnisse/.
suppressPackageStartupMessages(library(sicr))
args <- commandArgs(trailingOnly = TRUE)
datensatz <- if (length(args) >= 1L) args[[1L]] else "minimal"
if (!datensatz %in% c("minimal", "full")) {
   stop("datensatz muss 'minimal' oder 'full' sein.", call. = FALSE)
}

root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Validierung.R"))
source(file.path(root, "methode", "Standard.R"))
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

input <- sicr_validate(base)
t0 <- Sys.time()
bericht <- sicr_standard_report(
   base,
   n = 1L,
   n_boot = 1L,
   n_scenario = 1L,
   seed = 12345L,
   process_seed = 12345L,
   scenario_seed = 12345L,
   scenarios = list(),
   thin_below = 5L,
   progress = FALSE
)
elapsed <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
validierung <- bericht$validation
pfade <- sicr_validation_write(
   validierung,
   output_dir = "ergebnisse",
   prefix = "methode_validierung",
   suffix = datensatz
)

cat(sprintf("Datensatz: %s, Eingabepruefung %d Pruefungen (Fehler %d, Warnungen %d)\n",
            datensatz, input$n_checks, input$n_errors, input$n_warnings))
cat(sprintf("Standardlauf + Reconciliation: %d Pruefungen (Fehler %d, Warnungen %d), Laufzeit %.2f s\n",
            validierung$n_checks, validierung$n_errors,
            validierung$n_warnings, elapsed))
cat(sprintf("Reconciliation Brutto = Zediert + Netto: %d von %d Pruefungen bestanden\n",
            sum(validierung$checks$passed[
               validierung$checks$area == "reconciliation"
            ]),
            sum(validierung$checks$area == "reconciliation")))
cat("Geschriebene Tabellen:\n")
cat(paste0("  ", pfade, collapse = "\n"), "\n")
if (validierung$n_errors > 0L) quit(status = 1L)
