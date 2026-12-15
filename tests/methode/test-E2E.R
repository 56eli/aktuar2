library(testthat)
library(sicr)

source(file.path(Sys.getenv("AKTUAR_ROOT", "../.."), "methode", "E2E.R"))

baue_e2e_simulation <- function(seed = 11L) {
   sicr_e2e_simulate(
      seed = seed,
      n_per_year = 2L,
      history_years = 1L,
      history_per_year = 3L,
      first_orig_year = 2021L,
      last_orig_year = 2024L,
      duration = 4L,
      means = c(300, 200, 120, 60),
      shape = 4,
      threshold = 200,
      quota_share = 0.2
   )
}

test_that("E2E: synthetischer DGP liefert bekannte Wahrheit und konsistente Basis", {
   set.seed(999)
   vorher <- .Random.seed
   sim <- baue_e2e_simulation()
   expect_equal(.Random.seed, vorher)
   expect_s3_class(sim, "sicr_e2e_simulate")
   expect_gt(nrow(sim$truth), 0L)
   expect_equal(sim$total_truth, sum(sim$truth$payment))
   expect_equal(sim$truth_views$truth[sim$truth_views$view == "gross"],
                sim$total_truth)
   expect_equal(sim$truth_views$truth[sim$truth_views$view == "ceded"],
                0.2 * sim$total_truth)
   expect_equal(sim$truth_views$truth[sim$truth_views$view == "net"],
                0.8 * sim$total_truth)
   expect_true(all(sim$truth$Calendar_year > 2024L))
   expect_false(any(sim$base$claims_data$Calendar_year > 2024L))
   expect_true(all(sim$truth$Claim_id %in% sim$base$claims_data$Claim_id))
   expect_gt(sim$expected_future_total, 0)
   expect_equal(sim, baue_e2e_simulation())

   expect_error(sicr_e2e_simulate(duration = 2L), "duration")
   expect_error(sicr_e2e_simulate(means = c(300, 200)), "means")
   expect_error(sicr_e2e_simulate(threshold = 1000), "threshold")
   expect_error(sicr_e2e_simulate(n_per_year = 0L), "n_per_year")
   expect_error(sicr_e2e_simulate(quota_share = 1.5), "quota_share")
   expect_error(sicr_e2e_simulate(seed = NA_real_), "seed")
})

test_that("E2E: Normalisierung und Permutationspruefung machen Ergebnisse reihenfolgeunabhaengig", {
   sim <- baue_e2e_simulation()
   shuffled <- sim$base
   set.seed(7L)
   for (nm in c("claims_data", "historic_indices", "exposure",
                "reinsurance")) {
      shuffled[[nm]] <- shuffled[[nm]][sample.int(nrow(shuffled[[nm]])), ,
                                       drop = FALSE]
   }
   expect_equal(sicr_e2e_normalize_base(sim$base),
                sicr_e2e_normalize_base(shuffled))
   expect_error(sicr_e2e_normalize_base(list()), "base")

   set.seed(99L)
   vorher <- .Random.seed
   perm <- sicr_e2e_permutation_check(
      sim$base, n = 1L, n_boot = 1L, n_scenario = 1L, seed = 42L,
      scenarios = list(), thin_below = 5L, permutations = 1L
   )
   expect_equal(.Random.seed, vorher)
   expect_true(perm$all_equal)
   expect_true(all(perm$check$equal))
   expect_true(all(c("claims_data", "historic_indices", "exposure",
                     "reinsurance", "all") %in%
                      perm$check$permuted_input))
   expect_error(sicr_e2e_permutation_check(sim$base, n = 0L), "n")
})

test_that("E2E: Failure-Injection schlaegt erwartet fehl", {
   sim <- baue_e2e_simulation()
   fail <- sicr_e2e_failure_check(
      sim$base, n = 1L, n_boot = 1L, n_scenario = 1L, seed = 42L,
      scenarios = list(), thin_below = 5L
   )
   expect_true(fail$all_matched)
   expect_true(all(fail$check$caught))
   expect_true(all(fail$check$matched))
   expect_equal(nrow(fail$check), 11L)
   expect_true(all(c("claims_data", "exposure", "historic_indices",
                     "reinsurance", "pool_of_annuities") %in%
                      fail$check$expected))
   expect_true(any(fail$check$message ==
                      paste("Eingabevalidierung fehlgeschlagen:",
                            "eingabe_claims_data (eingabe):",
                            "Column Cl_payment_cal is missing.")))
   erwartet <- mapply(function(msg, exp) grepl(exp, msg, fixed = TRUE),
                      fail$check$message, fail$check$expected,
                      USE.NAMES = FALSE)
   expect_equal(fail$check$matched, erwartet)
   falsch <- sicr_e2e_failure_cases()
   falsch[[1L]]$expected <- "nicht_da"
   bad <- sicr_e2e_failure_check(
      sim$base, n = 1L, n_boot = 1L, n_scenario = 1L, seed = 42L,
      scenarios = list(), thin_below = 5L, cases = falsch
   )
   expect_false(bad$all_matched)
   expect_false(bad$check$matched[[1L]])
   expect_error(sicr_e2e_failure_check(sim$base, n = 0L), "n")
   expect_error(sicr_e2e_failure_check(sim$base, cases = list()), "cases")
})

test_that("E2E: Kalibrierung liefert Bias-, Abdeckungs- und SBC-Kennzahlen", {
   args <- list(
      R = 2L, n = 5L, seed = 11L, process_seed = 100L,
      n_per_year = 2L, history_years = 1L, history_per_year = 3L,
      first_orig_year = 2021L, last_orig_year = 2024L,
      duration = 4L, means = c(300, 200, 120, 60), shape = 4,
      threshold = 200, quota_share = 0.2, levels = c(0.5, 0.95),
      mc_z = 2
   )
   set.seed(77L)
   vorher <- .Random.seed
   cal <- do.call(sicr_e2e_calibration, args)
   expect_equal(.Random.seed, vorher)
   expect_equal(nrow(cal$replicates), 6L)
   expect_equal(sort(unique(cal$replicates$view)),
                c("ceded", "gross", "net"))
   expect_equal(nrow(cal$bias), 3L)
   expect_equal(nrow(cal$coverage), 6L)
   expect_equal(nrow(cal$sbc), 3L)
   expect_true(all(cal$coverage$coverage >= 0 &
                      cal$coverage$coverage <= 1))
   expect_true(all(cal$sbc$mean_rank >= 0 & cal$sbc$mean_rank <= 1))
   expect_true(is.logical(cal$metadata$all_within_mc))

   g <- cal$replicates[cal$replicates$view == "gross", , drop = FALSE]
   expect_equal(cal$bias$bias[cal$bias$view == "gross"], mean(g$diff))
   expect_equal(cal$bias$mc_se[cal$bias$view == "gross"],
                stats::sd(g$diff) / sqrt(nrow(g)))
   detail <- cal$coverage_detail[cal$coverage_detail$view == "gross" &
                                    cal$coverage_detail$level == 0.95, ,
                                 drop = FALSE]
   expect_equal(cal$coverage$coverage[cal$coverage$view == "gross" &
                                         cal$coverage$level == 0.95],
                mean(detail$covered))
   expect_equal(cal$sbc$mean_rank[cal$sbc$view == "gross"],
                mean(g$rank))

   cal2 <- do.call(sicr_e2e_calibration, args)
   expect_equal(cal$bias, cal2$bias)
   expect_equal(cal$coverage, cal2$coverage)
   expect_equal(cal$sbc, cal2$sbc)
   expect_equal(cal$replicates, cal2$replicates)
   expect_equal(cal$coverage_detail, cal2$coverage_detail)

   sim <- baue_e2e_simulation()
   set.seed(123L)
   vorher <- .Random.seed
   proc <- sicr_e2e_process(sim$base, n = 2L, seed = 42L)
   expect_equal(.Random.seed, vorher)
   rep <- sicr_e2e_report(
      sim$base, n = 2L, n_boot = 1L, n_scenario = 1L, seed = 42L,
      process_seed = 42L, scenario_seed = 42L, scenarios = list(),
      thin_below = 5L
   )
   expect_equal(proc$totals, rep$process_realisations)
   expect_true(isTRUE(rep$metadata$components_separate))
   expect_false(any(c("total", "combined") %in% names(rep)))
   expect_error(sicr_e2e_calibration(R = 0L), "R")
   expect_error(sicr_e2e_calibration(levels = 1), "levels")
})
