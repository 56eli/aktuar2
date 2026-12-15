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
                     "scenario_tornado", "diagnostics", "backtest",
                     "validation", "metadata", "elapsed_seconds",
                     "elapsed_components") %in%
                      names(rep)))
   expect_s3_class(rep$validation, "sicr_validation_report")
   expect_true(rep$validation$valid)
   expect_true(rep$validation$all_passed)
   expect_true(rep$metadata$validation_valid)
   expect_true(rep$metadata$validation_all_passed)
   expect_equal(rep$metadata$validation_n_checks,
                rep$validation$n_checks)
   expect_equal(rep$metadata$validation_n_errors, 0L)
   expect_equal(rep$metadata$validation_n_warnings, 0L)
   expect_match(rep$metadata$validation_note, "keine Eingaben korrigiert")
   expect_true(all(rep$validation$checks$passed[
      rep$validation$checks$area == "reconciliation"
   ]))
   expect_false(any(c("total", "combined") %in% names(rep)))
   expect_null(rep$backtest)
   expect_false("backtest_present" %in% names(rep$metadata))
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
                 "pool_parameters", "validation", "metadata")
   erwartet <- sort(file.path(file.path(tmp, "nested"),
                              paste0("lauf_", tabellen, "_minimal.csv")))
   expect_equal(sort(unname(rep$written_files)), erwartet)
   expect_true(all(file.exists(erwartet)))
   expect_equal(names(rep$written_files),
                c("risk_measures", "process_realisations",
                  "parameter_bootstrap", "parameter_summary",
                  "parameter_realisations", "scenario_ensemble",
                  "scenario_tornado", "pool_occupancy", "pool_composition",
                  "pool_parameters", "validation", "metadata"))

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
   expect_equal(meta$value[meta$key == "validation_valid"], "TRUE")
   expect_equal(meta$value[meta$key == "validation_all_passed"], "TRUE")
   val_gelesen <- read.csv(file.path(tmp, "nested",
                                     "lauf_validation_minimal.csv"),
                           stringsAsFactors = FALSE, check.names = FALSE)
   expect_equal(nrow(val_gelesen), nrow(rep$validation$checks))
   expect_equal(names(val_gelesen), names(rep$validation$checks))
   expect_true(all(val_gelesen$passed))

   tmp2 <- tempfile("standard2-")
   on.exit(unlink(tmp2, recursive = TRUE), add = TRUE)
   dateien <- sicr_standard_write(rep, output_dir = tmp2, prefix = "x")
   expect_equal(length(dateien), length(tabellen))
   expect_true(file.exists(file.path(tmp2, "x_risk_measures.csv")))
   expect_true(file.exists(file.path(tmp2, "x_pool_parameters.csv")))
   expect_true(file.exists(file.path(tmp2, "x_validation.csv")))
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

   # Die alten Positionsargumente bis suffix bleiben unveraendert nutzbar;
   # backtest ist als letztes Argument angehaengt.
   tmp <- tempfile("standard-pos-")
   on.exit(unlink(tmp, recursive = TRUE), add = TRUE)
   rep_pos <- sicr_standard_report(
      base, 1L, 1L, 1L, 42L, 42L, 42L, 0.95,
      c(0.5, 0.9), list(), 200L, FALSE, "claim", 4L,
      tmp, "pos", "suf"
   )
   expect_null(rep_pos$backtest)
   expect_true(file.exists(file.path(tmp, "pos_risk_measures_suf.csv")))
})


test_that("Standard: M3/M5-Backtest und Zeitreihe werden integriert und geschrieben", {
   base <- baue_standard_base()
   jahre <- 2020:2022
   paid <- matrix(0, 3L, 3L,
                  dimnames = list(as.character(jahre), as.character(jahre)))
   reserved <- paid
   paid["2020", ] <- c(100, 50, 25)
   reserved["2020", ] <- c(300, 200, 100)
   paid["2021", ] <- c(0, 80, 40)
   reserved["2021", ] <- c(0, 240, 120)
   paid["2022", ] <- c(0, 0, 60)
   reserved["2022", ] <- c(0, 0, 180)
   paid <- list(claims = paid, annuities = paid)
   reserved <- list(claims = reserved, annuities = reserved)
   specs <- list(
      v2021 = list(valuation_year = 2021L,
                   base_overrides = list(index_year = 2021L),
                   package_version = "1.1.1"),
      v2022 = list(valuation_year = 2022L,
                   base_overrides = list(index_year = 2022L),
                   package_version = "1.1.1")
   )
   backtest <- list(
      specs = specs,
      scenarios = list(
         tail_fast = list(tail_form = "power", tail_shape = 2)
      ),
      n = 1L,
      seed = 99L,
      views = "claims",
      groups = "reserve_class",
      paid = paid,
      reserved = reserved,
      benchmarks = c(claims = 0.10, annuities = 0.10),
      drift_tolerance = 0.05
   )

   set.seed(999)
   vorher <- .Random.seed
   rep <- sicr_standard_report(
      base,
      n = 1L,
      n_boot = 1L,
      n_scenario = 1L,
      seed = 42L,
      scenarios = list(),
      backtest = backtest
   )
   expect_equal(.Random.seed, vorher)

   bt <- rep$backtest
   expect_true(is.list(bt))
   expect_true(all(c("coverage", "coverage_detail", "ultimate",
                     "ultimate_series", "ultimate_summary", "runs",
                     "specs", "note", "elapsed_seconds") %in%
                      names(bt)))
   expect_equal(bt$n, 1L)
   expect_equal(bt$seed, 99L)
   expect_equal(bt$seed_range, c(99L, 99L))
   expect_equal(bt$drift_tolerance, 0.05)
   expect_equal(bt$elapsed_seconds >= 0, TRUE)
   expect_true(rep$elapsed_components[["backtest"]] >= 0)

   cov <- bt$coverage
   expect_equal(nrow(cov), 4L)
   expect_equal(unique(cov$version_set), c("v2021", "v2022"))
   expect_equal(unique(cov$scenario), c("baseline", "tail_fast"))
   expect_equal(unique(cov$view), "claims")
   expect_true(all(c("prev_version_set", "drift_coverage_50",
                     "drift_coverage_90", "drift_coverage_95",
                     "drift_pit_mean", "drift_crps_mean", "drift_crps_rel",
                     "drift_hint", "drift_detail") %in% names(cov)))
   expect_true(all(is.na(cov$prev_version_set[cov$version_set == "v2021"])))
   expect_true(all(is.na(cov$drift_hint[cov$version_set == "v2021"])))
   for (sc in c("baseline", "tail_fast")) {
      jetzt <- cov[cov$version_set == "v2022" & cov$scenario == sc, ,
                   drop = FALSE]
      vor <- cov[cov$version_set == "v2021" & cov$scenario == sc, ,
                 drop = FALSE]
      expect_equal(jetzt$prev_version_set, "v2021")
      expect_equal(jetzt$drift_crps_mean,
                   jetzt$crps_mean - vor$crps_mean)
      expect_true(is.logical(jetzt$drift_hint))
   }
   expect_match(bt$note, "Signifikanzaussage")
   expect_match(bt$note, "Keine Signifikanzaussage")

   ult <- ultimate_backtest(paid, reserved,
                            benchmarks = c(claims = 0.10, annuities = 0.10))
   expect_equal(bt$ultimate_series, ult$series)
   expect_equal(bt$ultimate_summary, ult$summary)
   expect_equal(bt$ultimate_formula, attr(ult, "formula"))
   expect_equal(bt$ultimate_benchmark_origin,
                attr(ult, "benchmark_origin"))
   expect_equal(nrow(bt$ultimate), 4L)
   expect_equal(bt$ultimate$version_set,
                c("v2021", "v2021", "v2022", "v2022"))
   expect_equal(bt$ultimate$portfolio,
                c("claims", "annuities", "claims", "annuities"))
   expect_true(all(is.na(bt$ultimate$prev_version_set[
      bt$ultimate$version_set == "v2021"
   ])))
   erw_ult <- ult$series$metric[ult$series$valuation_year == 2022L]
   jetzt_ult <- bt$ultimate$metric[bt$ultimate$version_set == "v2022"]
   vor_ult <- bt$ultimate$metric[bt$ultimate$version_set == "v2021"]
   expect_equal(jetzt_ult, erw_ult)
   expect_equal(bt$ultimate$drift_metric[
      bt$ultimate$version_set == "v2022"
   ], jetzt_ult - vor_ult)

   expect_equal(bt$runs$version_set, c("v2021", "v2022"))
   expect_false("elapsed_seconds" %in% names(bt$runs))
   expect_equal(bt$runs$n_scenarios, c(2L, 2L))
   expect_true(all(bt$runs$seed_start == 99L))
   expect_true(all(bt$runs$seed_end == 99L))

   expect_true(isTRUE(rep$metadata$backtest_present))
   expect_equal(rep$metadata$backtest_n, 1L)
   expect_equal(rep$metadata$backtest_seed_start, 99L)
   expect_equal(rep$metadata$backtest_drift_tolerance, 0.05)
   expect_equal(rep$metadata$backtest_levels, c(0.5, 0.9, 0.95))
   expect_equal(rep$metadata$backtest_views, "claims")
   expect_equal(rep$metadata$backtest_groups, "reserve_class")
   expect_equal(rep$metadata$backtest_version_sets, c("v2021", "v2022"))
   expect_true(isTRUE(rep$metadata$backtest_has_ultimate))
   expect_equal(rep$metadata$backtest_note, bt$note)

   tmp <- tempfile("standard-bt-")
   on.exit(unlink(tmp, recursive = TRUE), add = TRUE)
   dateien <- sicr_standard_write(rep, tmp, prefix = "bt", suffix = "minimal")
   tabellen <- c("risk_measures", "process_realisations",
                 "parameter_bootstrap", "parameter_summary",
                 "parameter_realisations", "scenario_ensemble",
                 "scenario_tornado", "pool_occupancy", "pool_composition",
                 "pool_parameters", "validation", "backtest_coverage",
                 "backtest_ultimate", "backtest_ultimate_series",
                 "backtest_ultimate_summary", "backtest_runs", "metadata")
   expect_equal(names(dateien), tabellen)
   erwartet <- file.path(tmp, paste0("bt_", tabellen, "_minimal.csv"))
   expect_equal(unname(dateien), erwartet)
   expect_true(all(file.exists(erwartet)))
   cov_gelesen <- read.csv(erwartet[tabellen == "backtest_coverage"],
                           stringsAsFactors = FALSE, check.names = FALSE)
   expect_equal(nrow(cov_gelesen), nrow(cov))
   expect_equal(names(cov_gelesen), names(cov))
   expect_equal(cov_gelesen$version_set, cov$version_set)
   expect_equal(cov_gelesen$drift_hint, cov$drift_hint)
   runs_gelesen <- read.csv(erwartet[tabellen == "backtest_runs"],
                            stringsAsFactors = FALSE, check.names = FALSE)
   expect_equal(runs_gelesen$version_set, c("v2021", "v2022"))
   expect_false("elapsed_seconds" %in% names(runs_gelesen))
   meta <- read.csv(erwartet[tabellen == "metadata"],
                    stringsAsFactors = FALSE, check.names = FALSE)
   expect_equal(meta$value[meta$key == "backtest_present"], "TRUE")
   expect_equal(meta$value[meta$key == "backtest_drift_tolerance"], "0.05")
   expect_true(grepl("Signifikanzaussage",
                     meta$value[meta$key == "backtest_note"], fixed = TRUE))

   kaputt <- rep
   kaputt$backtest$runs <- NULL
   expect_error(sicr_standard_write(kaputt, tmp), "backtest")
   kaputt2 <- rep
   kaputt2$backtest <- list(coverage = cov)
   expect_error(sicr_standard_write(kaputt2, tmp), "backtest")

   # Ohne Dreiecke bleibt nur die Coverage-Zeitreihe (kein Ultimate).
   tmp2 <- tempfile("standard-bt2-")
   on.exit(unlink(tmp2, recursive = TRUE), add = TRUE)
   rep2 <- sicr_standard_report(
      base,
      n = 1L,
      n_boot = 1L,
      n_scenario = 1L,
      seed = 7L,
      scenarios = list(),
      backtest = list(
         specs = specs[2],
         scenarios = list(),
         n = 1L,
         seed = 7L,
         views = "claims",
         groups = "reserve_class"
      ),
      output_dir = tmp2,
      prefix = "ohne",
      suffix = "ult"
   )
   expect_null(rep2$backtest$ultimate)
   expect_null(rep2$backtest$ultimate_series)
   expect_null(rep2$backtest$ultimate_summary)
   expect_false(isTRUE(rep2$metadata$backtest_has_ultimate))
   expect_equal(unique(rep2$backtest$coverage$scenario), "baseline")
   expect_equal(nrow(rep2$backtest$coverage), 1L)
   expect_equal(names(rep2$written_files),
                setdiff(tabellen, c("backtest_ultimate",
                                    "backtest_ultimate_series",
                                    "backtest_ultimate_summary")))
   expect_false(file.exists(file.path(tmp2,
                                      "ohne_backtest_ultimate_ult.csv")))
   expect_true(file.exists(file.path(tmp2, "ohne_backtest_coverage_ult.csv")))
})

test_that("Standard: Backtest-Konfiguration wird geprueft", {
   base <- baue_standard_base()
   specs <- list(v2022 = list(valuation_year = 2022L,
                              base_overrides = list(index_year = 2022L)))
   expect_error(sicr_standard_report(base, backtest = list()),
                "backtest")
   expect_error(sicr_standard_report(base, backtest = "x"),
                "backtest")
   expect_error(sicr_standard_report(base,
                                     backtest = list(specs = specs,
                                                     foo = 1)),
                "Unbekannte Parameter in backtest")
   expect_error(sicr_standard_report(base,
                                     backtest = list(n = 1L)),
                "specs")
   expect_error(sicr_standard_report(base,
                                     backtest = list(list(specs = specs))),
                "benannt")
   dup <- list(specs = specs)
   names(dup) <- c("specs")
   dup <- c(dup, list(foo = 1))
   names(dup)[2] <- "specs"
   expect_error(sicr_standard_report(base, backtest = dup),
                "eindeutig")
   paid <- matrix(0, 2L, 2L,
                  dimnames = list(c("2021", "2022"), c("2021", "2022")))
   expect_error(sicr_standard_report(
      base, backtest = list(specs = specs, paid = paid)
   ), "gemeinsam")
})
