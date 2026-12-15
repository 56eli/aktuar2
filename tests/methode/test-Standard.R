library(testthat)
library(sicr)

source(file.path(Sys.getenv("AKTUAR_ROOT", "../.."), "methode", "Standard.R"))

baue_standard_base <- function() {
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

test_that("Standard: sicr_standard_report() orchestriert M1/M1b/M2 getrennt", {
   base <- baue_standard_base()
   argumente <- list(
      base = base,
      n = 1L,
      n_boot = 2L,
      n_scenario = 1L,
      seed = 42L,
      process_seed = 42L,
      scenario_seed = 42L,
      scenarios = list(G_low = list(threshold = 320000))
   )
   set.seed(999)
   vorher <- .Random.seed
   rep <- do.call(sicr_standard_report, c(argumente, list(thin_below = 7L)))
   expect_equal(.Random.seed, vorher)

   expect_true(inherits(rep, "sicr_standard_report"))
   expect_true(all(c("risk_measures", "process", "process_realisations",
                     "parameter_bootstrap", "parameter_summary",
                     "parameter_realisations", "scenario_ensemble",
                     "scenario_tornado", "diagnostics", "metadata",
                     "elapsed_seconds", "elapsed_components") %in%
                      names(rep)))
   expect_false(any(c("total", "combined") %in% names(rep)))
   expect_true(isTRUE(rep$metadata$components_separate))
   expect_equal(rep$metadata$unit, "claim")
   expect_equal(rep$metadata$thin_below, 7L)
   expect_true(isTRUE(rep$metadata$diagnostics_separate))
   expect_equal(rep$risk_measures, rep$process)
   expect_true(all(rep$risk_measures$component ==
                      "process_fixed_parameters"))
   expect_equal(sort(unique(rep$risk_measures$view)),
                c("ceded", "gross", "net"))
   expect_true(all(c("mean", "VaR", "TVaR",
                     "underfunding_probability") %in%
                      rep$risk_measures$measure))
   expect_true(all(is.finite(rep$risk_measures$value)))

   unc <- do.call(sicr_uncertainty_report, argumente)
   expect_equal(rep$risk_measures, unc$process)
   expect_equal(rep$process_realisations, unc$process_realisations)
   expect_equal(rep$parameter_bootstrap, unc$parameter_bootstrap)
   expect_equal(rep$parameter_summary, unc$parameter_summary)
   expect_equal(rep$parameter_realisations, unc$parameter_realisations)
   expect_equal(lapply(rep$scenario_ensemble, identity),
                lapply(unc$scenario_ensemble, identity))
   expect_equal(attr(rep$scenario_ensemble, "seed_range"), c(42L, 42L))
   expect_equal(rep$scenario_tornado, unc$scenario_tornado)
   expect_true(all(c("process", "parameter_bootstrap",
                     "scenario_ensemble", "diagnostics") %in%
                      names(rep$elapsed_components)))

   fall <- sicr_scenario_build(base)
   diag <- pool_diagnostics(
      fall$pools,
      large_claims_list = fall$large_claims_list,
      first_orig_year = base$first_orig_year,
      last_orig_year = base$last_orig_year,
      exposure = base$exposure,
      years_for_ibnr_pools = base$years_for_ibnr_pools,
      thin_below = 7L
   )
   expect_equal(rep$diagnostics$occupancy, diag$occupancy)
   expect_equal(rep$diagnostics$composition, diag$composition)
   expect_equal(rep$diagnostics$parameters, diag$parameters)
   expect_equal(rep$diagnostics$thin_below, 7L)
   expect_equal(sum(rep$diagnostics$occupancy$thin),
                sum(rep$diagnostics$occupancy$n_eff > 0L &
                       rep$diagnostics$occupancy$n_eff < 7L))

   # Baseline im Szenario-Ensemble bleibt mit der Prozessverteilung gekoppelt.
   gross_mean <- rep$risk_measures$value[
      rep$risk_measures$view == "gross" &
         rep$risk_measures$measure == "mean"
   ]
   expect_equal(rep$scenario_ensemble$gross_mean[
      rep$scenario_ensemble$scenario == "baseline"
   ], gross_mean)
   expect_true("diagnostics" %in% names(rep$elapsed_components))
   expect_true(all(rep$elapsed_components >= 0))
})

test_that("Standard: sicr_standard_write() schreibt und liest Tabellen", {
   base <- baue_standard_base()
   tmp <- tempfile("standard-")
   on.exit(unlink(tmp, recursive = TRUE), add = TRUE)
   rep <- sicr_standard_report(
      base,
      n = 1L,
      n_boot = 1L,
      n_scenario = 1L,
      seed = 7L,
      scenarios = list(G_low = list(threshold = 320000)),
      thin_below = 6L,
      output_dir = file.path(tmp, "nested"),
      prefix = "lauf",
      suffix = "minimal"
   )
   tabellen <- c("risk_measures", "process_realisations",
                 "parameter_bootstrap", "parameter_summary",
                 "parameter_realisations", "scenario_ensemble",
                 "scenario_tornado", "pool_occupancy", "pool_composition",
                 "pool_parameters", "metadata")
   erwartet <- sort(file.path(file.path(tmp, "nested"),
                              paste0("lauf_", tabellen, "_minimal.csv")))
   expect_equal(sort(unname(rep$written_files)), erwartet)
   expect_true(all(file.exists(erwartet)))
   expect_equal(names(rep$written_files),
                c("risk_measures", "process_realisations",
                  "parameter_bootstrap", "parameter_summary",
                  "parameter_realisations", "scenario_ensemble",
                  "scenario_tornado", "pool_occupancy", "pool_composition",
                  "pool_parameters", "metadata"))

   gelesen <- read.csv(file.path(tmp, "nested",
                                 "lauf_risk_measures_minimal.csv"),
                       stringsAsFactors = FALSE, check.names = FALSE)
   expect_equal(gelesen, rep$risk_measures)
   occ <- read.csv(file.path(tmp, "nested",
                             "lauf_pool_occupancy_minimal.csv"),
                   stringsAsFactors = FALSE, check.names = FALSE)
   expect_equal(names(occ), names(rep$diagnostics$occupancy))
   expect_equal(nrow(occ), nrow(rep$diagnostics$occupancy))
   expect_equal(occ$n, rep$diagnostics$occupancy$n)
   expect_equal(occ$dev_year, rep$diagnostics$occupancy$dev_year)
   expect_equal(unname(unlist(lapply(occ, as.character))),
                unname(unlist(lapply(rep$diagnostics$occupancy,
                                     as.character))))
   meta <- read.csv(file.path(tmp, "nested",
                              "lauf_metadata_minimal.csv"),
                    stringsAsFactors = FALSE, check.names = FALSE)
   expect_equal(meta$value[meta$key == "components_separate"], "TRUE")
   expect_equal(meta$value[meta$key == "thin_below"], "6")
   expect_equal(meta$value[meta$key == "unit"], "claim")

   tmp2 <- tempfile("standard2-")
   on.exit(unlink(tmp2, recursive = TRUE), add = TRUE)
   dateien <- sicr_standard_write(rep, output_dir = tmp2, prefix = "x")
   expect_equal(length(dateien), length(tabellen))
   expect_true(file.exists(file.path(tmp2, "x_risk_measures.csv")))
   expect_true(file.exists(file.path(tmp2, "x_pool_parameters.csv")))
   expect_true(file.exists(file.path(tmp2, "x_metadata.csv")))

   expect_error(sicr_standard_write(list(), tmp2), "report")
   expect_error(sicr_standard_write(rep, tmp2, prefix = ""), "prefix")
   expect_error(sicr_standard_write(rep, tmp2, suffix = ""), "suffix")
   expect_error(sicr_standard_write(rep, ""), "output_dir")
   kaputt <- rep
   kaputt$diagnostics$occupancy <- NULL
   expect_error(sicr_standard_write(kaputt, tmp2), "diagnostics")
   kaputt2 <- rep
   kaputt2$scenario_tornado <- NULL
   expect_error(sicr_standard_write(kaputt2, tmp2), "scenario_tornado")
})

test_that("Standard: Optionen werden durchgereicht und Eingaben geprueft", {
   base <- baue_standard_base()
   rep <- sicr_standard_report(
      base,
      n = 1L,
      n_boot = 1L,
      n_scenario = 1L,
      seed = 42L,
      process_seed = 42L,
      scenario_seed = 42L,
      scenarios = list(G_low = list(threshold = 320000)),
      unit = "calendar_year",
      thin_below = 4L
   )
   expect_equal(rep$metadata$unit, "calendar_year")
   expect_equal(rep$metadata$thin_below, 4L)
   expect_equal(rep$scenario_ensemble$scenario, c("baseline", "G_low"))
   boot_cal <- bootstrap_claims(base$claims_data, base$pool_of_annuities,
                                base$active_annuities, seed = 42L,
                                unit = "calendar_year")
   expect_equal(rep$parameter_bootstrap$n_distinct_source_claims,
                boot_cal$n_distinct_source_claims)

   expect_error(sicr_standard_report(list()), "base")
   expect_error(sicr_standard_report(base, n = 1L, n_boot = 1L,
                                     n_scenario = 1L, output_dir = ""),
                "output_dir")
   expect_error(sicr_standard_report(base, thin_below = 0, n = 1L,
                                     n_boot = 1L, n_scenario = 1L),
                "thin_below")
   expect_error(sicr_standard_report(base, n = 0L, n_boot = 1L,
                                     n_scenario = 1L),
                "mindestens")
})
