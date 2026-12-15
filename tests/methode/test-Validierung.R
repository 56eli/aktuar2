library(testthat)
library(sicr)

source(file.path(Sys.getenv("AKTUAR_ROOT", "../.."), "methode", "Validierung.R"))
source(file.path(Sys.getenv("AKTUAR_ROOT", "../.."), "methode", "Standard.R"))

baue_validierungs_base <- function() {
   first_orig_year <- 1989L
   last_orig_year <- 2023L
   reserve_classes <- c(1, 200001, 400001, 700001, 1400001)
   list(
      claims_data = minimal_claims_data_xmpl,
      historic_indices = historic_indices_xmpl,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      threshold = 400000,
      expected_year_of_growing_large = 3,
      reserve_classes = reserve_classes,
      pool_of_annuities = minimal_pool_of_annuities_xmpl,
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
      active_annuities = minimal_active_annuities_xmpl,
      age_shift = age_shift_xmpl,
      mortality = mortality_xmpl,
      reinsurance = reinsurance_xmpl
   )
}

pruefe_zeile <- function(v, check) {
   v$checks[v$checks$check == check, , drop = FALSE]
}

test_that("Validierung: Beispielbasis besteht maschinenlesbaren Gesamtbericht", {
   base <- baue_validierungs_base()
   kopie <- base
   v <- sicr_validate(base)
   expect_identical(base, kopie)
   expect_s3_class(v, "sicr_validation_report")
   expect_equal(names(v$checks),
                c("check", "area", "severity", "passed", "observed",
                  "expected", "message"))
   expect_true(v$valid)
   expect_true(v$ok)
   expect_true(v$all_passed)
   expect_equal(v$n_errors, 0L)
   expect_equal(v$n_warnings, 0L)
   expect_equal(v$n_checks, nrow(v$checks))
   expect_true(all(v$checks$passed))
   expect_true(all(c("parameter", "m_t", "jahreszuordnung", "exposure",
                     "g_vs_rv", "eingabe") %in% v$checks$area))
   expect_true(all(c("parameter_pflichtfelder", "mt_reihenfolge",
                     "mt_horizont", "jahreszuordnung_claims_data",
                     "jahreszuordnung_historic_indices",
                     "jahreszuordnung_exposure",
                     "jahreszuordnung_reinsurance",
                     "jahreszuordnung_index_year",
                     "exposure_vollstaendig", "exposure_werte",
                     "g_vs_rv_prioritaet", "eingabe_claims_data",
                     "eingabe_historic_indices", "eingabe_exposure",
                     "eingabe_reinsurance", "eingabe_indices") %in%
                      v$checks$check))
   expect_false(any(v$checks$area == "reconciliation"))
   expect_equal(v$metadata$first_orig_year, 1989L)
   expect_equal(v$metadata$last_orig_year, 2023L)
   expect_equal(v$metadata$threshold, 400000)
   expect_equal(v$metadata$min_rv_priority, 500000)
   expect_equal(v$metadata$M, 16L)
   expect_equal(v$metadata$T, 50L)
   expect_false(v$metadata$report_included)
   expect_true(sicr_validate(base, tolerance = 0)$valid)

   expect_error(sicr_validate(base, tolerance = -1), "tolerance")
   expect_error(sicr_validate(base, tolerance = NA_real_), "tolerance")

   leer <- sicr_validate(list())
   expect_false(leer$valid)
   expect_false(pruefe_zeile(leer, "base_struktur")$passed)
   falsch <- sicr_validate("keine Liste")
   expect_false(falsch$valid)
   expect_false(pruefe_zeile(falsch, "base_struktur")$passed)
})

test_that("Validierung: Jahreszuordnung erkennt falsche und unsortierte Jahre", {
   base <- baue_validierungs_base()

   b <- base
   b$historic_indices <- b$historic_indices[c(2, 1, 3:nrow(b$historic_indices)), ]
   v <- sicr_validate(b)
   expect_false(v$valid)
   expect_false(pruefe_zeile(v, "jahreszuordnung_historic_indices")$passed)
   expect_match(pruefe_zeile(v, "jahreszuordnung_historic_indices")$message,
                "aufsteigend")

   b <- base
   b$historic_indices <- b$historic_indices[b$historic_indices$Calendar_year != 2000, ]
   v <- sicr_validate(b)
   expect_false(v$valid)
   expect_false(pruefe_zeile(v, "jahreszuordnung_historic_indices")$passed)
   expect_match(pruefe_zeile(v, "jahreszuordnung_historic_indices")$message,
                "Luecken")

   b <- base
   b$historic_indices <- b$historic_indices[b$historic_indices$Calendar_year != 2023, ]
   expect_false(sicr_validate(b)$valid)

   b <- base
   b$exposure <- b$exposure[c(2, 1, 3:nrow(b$exposure)), ]
   v <- sicr_validate(b)
   expect_false(v$valid)
   expect_false(pruefe_zeile(v, "jahreszuordnung_exposure")$passed)
   expect_match(pruefe_zeile(v, "jahreszuordnung_exposure")$message,
                "aufsteigend")

   b <- base
   b$reinsurance <- b$reinsurance[c(2, 1, 3:nrow(b$reinsurance)), ]
   v <- sicr_validate(b)
   expect_false(v$valid)
   expect_false(pruefe_zeile(v, "jahreszuordnung_reinsurance")$passed)
   expect_match(pruefe_zeile(v, "jahreszuordnung_reinsurance")$message,
                "aufsteigend")

   b <- base
   b$claims_data$Calendar_year[1] <- b$claims_data$Origin_year[1] - 1L
   v <- sicr_validate(b)
   expect_false(v$valid)
   expect_false(pruefe_zeile(v, "jahreszuordnung_claims_data")$passed)
   expect_match(pruefe_zeile(v, "jahreszuordnung_claims_data")$message,
                "Origin_year <= Calendar_year")

   b <- base
   idx <- which(b$claims_data$Claim_id == b$claims_data$Claim_id[1])[2]
   b$claims_data$Origin_year[idx] <- b$claims_data$Origin_year[idx] + 1L
   v <- sicr_validate(b)
   expect_false(pruefe_zeile(v, "jahreszuordnung_claims_data")$passed)
   expect_match(pruefe_zeile(v, "jahreszuordnung_claims_data")$message,
                "genau ein Origin_year")

   b <- base
   b$claims_data <- rbind(b$claims_data, b$claims_data[1, , drop = FALSE])
   v <- sicr_validate(b)
   expect_false(pruefe_zeile(v, "jahreszuordnung_claims_data")$passed)
   expect_match(pruefe_zeile(v, "jahreszuordnung_claims_data")$message,
                "eindeutig")

   b <- base
   ids <- b$claims_data$Claim_id
   i1 <- which(ids == ids[1])[1]
   i2 <- which(ids == ids[1])[2]
   ord <- seq_len(nrow(b$claims_data))
   ord[c(i1, i2)] <- ord[c(i2, i1)]
   b$claims_data <- b$claims_data[ord, , drop = FALSE]
   v <- sicr_validate(b)
   expect_false(pruefe_zeile(v, "jahreszuordnung_claims_data")$passed)
   expect_match(pruefe_zeile(v, "jahreszuordnung_claims_data")$message,
                "aufsteigend")

   b <- base
   b$index_year <- 1959L
   v <- sicr_validate(b)
   expect_false(v$valid)
   expect_false(pruefe_zeile(v, "jahreszuordnung_index_year")$passed)
   expect_match(pruefe_zeile(v, "eingabe_indices")$message, "indices")
})

test_that("Validierung: Exposure-Vollstaendigkeit und Werte", {
   base <- baue_validierungs_base()

   b <- base
   b$exposure <- b$exposure[-nrow(b$exposure), , drop = FALSE]
   v <- sicr_validate(b)
   expect_false(v$valid)
   zeile <- pruefe_zeile(v, "exposure_vollstaendig")
   expect_false(zeile$passed)
   expect_match(zeile$message, "fehlen Jahre")
   expect_false(pruefe_zeile(v, "eingabe_exposure")$passed)

   b <- base
   b$exposure <- rbind(b$exposure, b$exposure[1, , drop = FALSE])
   v <- sicr_validate(b)
   expect_false(pruefe_zeile(v, "exposure_vollstaendig")$passed)
   expect_match(pruefe_zeile(v, "exposure_vollstaendig")$message, "doppelte")

   b <- base
   extra <- b$exposure[1, , drop = FALSE]
   extra$Origin_year <- 2024L
   b$exposure <- rbind(b$exposure, extra)
   v <- sicr_validate(b)
   expect_false(pruefe_zeile(v, "exposure_vollstaendig")$passed)
   expect_match(pruefe_zeile(v, "exposure_vollstaendig")$message, "zusaetzliche")

   b <- base
   b$exposure <- NULL
   v <- sicr_validate(b)
   expect_true(v$valid)
   expect_true(pruefe_zeile(v, "exposure_vollstaendig")$passed)
   expect_equal(pruefe_zeile(v, "exposure_vollstaendig")$severity, "info")
   expect_match(pruefe_zeile(v, "exposure_vollstaendig")$message, "konstante")

   b <- base
   b$exposure$Exposure[3] <- 0
   v <- sicr_validate(b)
   expect_false(v$valid)
   expect_false(pruefe_zeile(v, "exposure_werte")$passed)
   expect_match(pruefe_zeile(v, "exposure_werte")$message, "positiv")

   b <- base
   b$exposure$Exposure[3] <- NA_real_
   expect_false(pruefe_zeile(sicr_validate(b), "exposure_werte")$passed)

   b <- base
   b$exposure$Exposure <- as.character(b$exposure$Exposure)
   v <- sicr_validate(b)
   expect_false(v$valid)
   expect_false(pruefe_zeile(v, "exposure_werte")$passed)
   expect_false(pruefe_zeile(v, "eingabe_exposure")$passed)

   b <- base
   b$exposure$Exposure <- NULL
   v <- sicr_validate(b)
   expect_false(pruefe_zeile(v, "exposure_vollstaendig")$passed)
   expect_false(pruefe_zeile(v, "exposure_werte")$passed)
})

test_that("Validierung: G gegen RV-Prioritaet ohne stille Korrektur", {
   base <- baue_validierungs_base()
   kopie <- base
   b <- base
   b$threshold <- 500000
   v <- sicr_validate(b)
   zeile <- pruefe_zeile(v, "g_vs_rv_prioritaet")
   expect_false(zeile$passed)
   expect_equal(zeile$severity, "warning")
   expect_match(zeile$message, "D.2.2")
   expect_true(v$valid)
   expect_false(v$all_passed)
   expect_equal(v$n_warnings, 1L)
   expect_equal(b$threshold, 500000)
   expect_identical(base, kopie)

   b <- base
   b$threshold <- 600000
   v <- sicr_validate(b)
   expect_false(pruefe_zeile(v, "g_vs_rv_prioritaet")$passed)
   expect_true(v$valid)

   b <- base
   b$reinsurance$Limit <- 0
   v <- sicr_validate(b)
   zeile <- pruefe_zeile(v, "g_vs_rv_prioritaet")
   expect_true(zeile$passed)
   expect_match(zeile$observed, "keine aktive XL-Stufe")

   b <- base
   b$reinsurance$Priority[1] <- -1
   v <- sicr_validate(b)
   expect_false(v$valid)
   expect_false(pruefe_zeile(v, "reinsurance_werte")$passed)
   expect_match(pruefe_zeile(v, "reinsurance_werte")$message, ">= 0")

   b <- base
   b$reinsurance$Priority <- NULL
   v <- sicr_validate(b)
   expect_false(pruefe_zeile(v, "g_vs_rv_prioritaet")$passed)
   expect_match(pruefe_zeile(v, "g_vs_rv_prioritaet")$message, "Priority")

   b <- base
   b$reinsurance <- NULL
   v <- sicr_validate(b)
   expect_true(v$valid)
   expect_true(pruefe_zeile(v, "g_vs_rv_prioritaet")$passed)
})

test_that("Validierung: M/T-Konsistenz und Annahme-Horizont", {
   base <- baue_validierungs_base()

   b <- base
   b$start_of_tail <- 2
   v <- sicr_validate(b)
   expect_false(v$valid)
   zeile <- pruefe_zeile(v, "mt_reihenfolge")
   expect_false(zeile$passed)
   expect_match(zeile$message, "start_of_tail muss >= 3")

   b <- base
   b$end_of_tail <- 10
   v <- sicr_validate(b)
   expect_false(v$valid)
   expect_false(pruefe_zeile(v, "mt_reihenfolge")$passed)
   expect_match(pruefe_zeile(v, "mt_reihenfolge")$message, "<= end_of_tail")

   b <- base
   b$end_of_tail <- 251
   v <- sicr_validate(b)
   expect_false(v$valid)
   expect_false(pruefe_zeile(v, "mt_horizont")$passed)
   expect_match(pruefe_zeile(v, "mt_horizont")$message, "250")

   b <- base
   b$start_of_tail <- 17.5
   v <- sicr_validate(b)
   expect_false(v$valid)
   expect_false(pruefe_zeile(v, "mt_parameter")$passed)

   b <- base
   b$end_of_tail <- 122
   v <- sicr_validate(b)
   expect_true(v$valid)
   expect_false(v$all_passed)
   zeile <- pruefe_zeile(v, "mt_annuitaeten_horizont")
   expect_false(zeile$passed)
   expect_equal(zeile$severity, "warning")
   expect_match(zeile$message, "T > 121")

   b <- base
   b$end_of_tail <- 121
   v <- sicr_validate(b)
   expect_true(pruefe_zeile(v, "mt_annuitaeten_horizont")$passed)
})

test_that("Validierung: bestehende Eingabepruefungen und Zusatzstrukturen", {
   base <- baue_validierungs_base()

   b <- base
   b$claims_data$Cl_payment_cal <- NULL
   v <- sicr_validate(b)
   expect_false(pruefe_zeile(v, "eingabe_claims_data")$passed)
   expect_false(v$valid)

   b <- base
   b$historic_indices$Index_gross <- NULL
   expect_false(pruefe_zeile(sicr_validate(b), "eingabe_historic_indices")$passed)

   b <- base
   b$pool_of_annuities$Annual_payment <- NULL
   expect_false(pruefe_zeile(sicr_validate(b), "eingabe_pool_of_annuities")$passed)

   b <- base
   b$active_annuities$Calendar_year[1] <- 2022L
   expect_false(pruefe_zeile(sicr_validate(b), "eingabe_active_annuities")$passed)

   b <- base
   b$age_shift <- rbind(b$age_shift, b$age_shift[1, , drop = FALSE])
   expect_false(pruefe_zeile(sicr_validate(b), "eingabe_age_shift")$passed)

   b <- base
   b$mortality$Gender[1] <- "x"
   expect_false(pruefe_zeile(sicr_validate(b), "eingabe_mortality")$passed)

   b <- base
   b$reinsurance$Limit <- NULL
   v <- sicr_validate(b)
   expect_false(pruefe_zeile(v, "eingabe_reinsurance_limit")$passed)
   expect_match(pruefe_zeile(v, "eingabe_reinsurance_limit")$message,
                "E-F07")
   expect_false(v$valid)

   b <- base
   b$reinsurance$AAD <- 0
   v <- sicr_validate(b)
   expect_false(pruefe_zeile(v, "eingabe_reinsurance_aad_aal")$passed)
   expect_match(pruefe_zeile(v, "eingabe_reinsurance_aad_aal")$message,
                "AAD")

   b <- base
   b$threshold <- NULL
   v <- sicr_validate(b)
   expect_false(v$valid)
   expect_false(pruefe_zeile(v, "parameter_pflichtfelder")$passed)
   expect_false(pruefe_zeile(v, "parameter_threshold")$passed)

   b <- base
   b$unerwartet <- 1
   v <- sicr_validate(b)
   expect_false(v$valid)
   expect_false(pruefe_zeile(v, "parameter_unbekannte_felder")$passed)
})

test_that("Validierung: Standardlauf, Reconciliation und Writer", {
   base <- baue_validierungs_base()
   base$threshold <- 600000
   tmp <- tempfile("validierung-")
   on.exit(unlink(tmp, recursive = TRUE), add = TRUE)
   rep <- sicr_standard_report(
      base,
      n = 1L, n_boot = 1L, n_scenario = 1L,
      seed = 42L, process_seed = 42L, scenario_seed = 42L,
      scenarios = list(),
      output_dir = file.path(tmp, "out"), prefix = "val", suffix = "mini"
   )
   expect_s3_class(rep$validation, "sicr_validation_report")
   expect_true(rep$validation$valid)
   expect_false(rep$validation$all_passed)
   expect_equal(rep$validation$n_warnings, 1L)
   expect_true(rep$metadata$validation_valid)
   expect_false(rep$metadata$validation_all_passed)
   expect_equal(rep$metadata$validation_n_checks,
                rep$validation$n_checks)
   expect_equal(rep$metadata$validation_n_warnings, 1L)
   expect_match(rep$metadata$validation_note, "keine Eingaben korrigiert")
   expect_true(all(c("reconciliation_process_realisations",
                     "reconciliation_process_ceded",
                     "reconciliation_parameter_realisations",
                     "reconciliation_parameter_ceded",
                     "reconciliation_process_mean",
                     "reconciliation_parameter_bootstrap",
                     "reconciliation_scenario_ensemble") %in%
                      rep$validation$checks$check))
   recon <- rep$validation$checks[
      rep$validation$checks$area == "reconciliation", , drop = FALSE
   ]
   expect_true(all(recon$passed))
   expect_true(rep$validation$metadata$report_included)
   val_path <- file.path(tmp, "out", "val_validation_mini.csv")
   expect_true(file.exists(val_path))
   gelesen <- read.csv(val_path, stringsAsFactors = FALSE)
   expect_equal(nrow(gelesen), nrow(rep$validation$checks))
   expect_equal(names(gelesen), names(rep$validation$checks))

   kopie <- rep
   kaputt <- rep
   kaputt$process_realisations$net[1] <- kaputt$process_realisations$net[1] + 1
   v <- sicr_validate(base, report = kaputt)
   zeile <- pruefe_zeile(v, "reconciliation_process_realisations")
   expect_false(zeile$passed)
   expect_match(zeile$message, "verletzt")
   expect_false(v$valid)
   expect_identical(rep, kopie)

   kaputt <- rep
   kaputt$process_realisations$ceded_xl[1] <-
      kaputt$process_realisations$ceded_xl[1] + 1
   v <- sicr_validate(base, report = kaputt)
   expect_false(pruefe_zeile(v, "reconciliation_process_ceded")$passed)

   kaputt <- rep
   kaputt$parameter_realisations$net[1] <-
      kaputt$parameter_realisations$net[1] + 1
   expect_false(pruefe_zeile(sicr_validate(base, report = kaputt),
                             "reconciliation_parameter_realisations")$passed)

   kaputt <- rep
   kaputt$parameter_realisations$ceded_xl[1] <-
      kaputt$parameter_realisations$ceded_xl[1] + 1
   expect_false(pruefe_zeile(sicr_validate(base, report = kaputt),
                             "reconciliation_parameter_ceded")$passed)

   kaputt <- rep
   idx <- which(kaputt$risk_measures$view == "net" &
                   kaputt$risk_measures$measure == "mean")[1]
   kaputt$risk_measures$value[idx] <- kaputt$risk_measures$value[idx] + 1
   v <- sicr_validate(base, report = kaputt)
   expect_false(pruefe_zeile(v, "reconciliation_process_mean")$passed)

   kaputt <- rep
   kaputt$parameter_bootstrap$net_mean[1] <-
      kaputt$parameter_bootstrap$net_mean[1] + 1
   v <- sicr_validate(base, report = kaputt)
   expect_false(pruefe_zeile(v, "reconciliation_parameter_bootstrap")$passed)

   kaputt <- rep
   kaputt$scenario_ensemble$net_mean[1] <-
      kaputt$scenario_ensemble$net_mean[1] + 1
   v <- sicr_validate(base, report = kaputt)
   expect_false(pruefe_zeile(v, "reconciliation_scenario_ensemble")$passed)

   kaputt <- rep
   kaputt$process_realisations <- NULL
   v <- sicr_validate(base, report = kaputt)
   expect_false(pruefe_zeile(v, "reconciliation_process_realisations")$passed)
   expect_match(pruefe_zeile(v, "reconciliation_process_realisations")$message,
                "fehlen")

   kaputt <- rep
   kaputt$process_realisations$net[1] <- kaputt$process_realisations$net[1] + 1
   streng <- sicr_validate(base, report = kaputt, tolerance = 1e-8)
   locker <- sicr_validate(base, report = kaputt, tolerance = 1e-5)
   expect_false(pruefe_zeile(streng, "reconciliation_process_realisations")$passed)
   expect_true(pruefe_zeile(locker, "reconciliation_process_realisations")$passed)

   v <- sicr_validate(base, report = list())
   expect_false(v$valid)
   expect_true(all(!v$checks$passed[v$checks$area == "reconciliation"]))

   schreib <- sicr_validation_write(rep$validation,
                                    output_dir = file.path(tmp, "solo"),
                                    prefix = "v", suffix = "x")
   expect_equal(names(schreib), c("checks", "metadata"))
   expect_true(all(file.exists(schreib)))
   meta <- read.csv(schreib[["metadata"]], stringsAsFactors = FALSE)
   expect_true("valid" %in% meta$key)
   expect_equal(meta$value[meta$key == "valid"], "TRUE")

   expect_error(sicr_validation_write(list(), tmp), "validation")
   expect_error(sicr_validation_write(rep$validation, ""), "output_dir")
   expect_error(sicr_validation_write(rep$validation, tmp, prefix = ""),
                "prefix")

   ohne <- rep
   ohne$validation <- NULL
   expect_error(sicr_standard_write(ohne, tmp), "validation")

   b <- base
   b$exposure <- b$exposure[c(2, 1, 3:nrow(b$exposure)), ]
   expect_error(sicr_standard_report(b, n = 1L, n_boot = 1L,
                                     n_scenario = 1L, scenarios = list()),
                "Eingabevalidierung fehlgeschlagen")
})
