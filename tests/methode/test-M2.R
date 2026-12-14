library(testthat)
library(sicr)

source(file.path(Sys.getenv("AKTUAR_ROOT", "../.."), "methode", "M2.R"))

baue_m2_base <- function() {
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

baue_synthetische_pools <- function() {
   null_zeile <- function(rc) {
      data.frame(
         Ind_cl_payment_cal = 0,
         Exit_reserve_class = rc,
         New_annuity_1 = 0, New_annuity_2 = 0, New_annuity_3 = 0,
         New_annuity_4 = 0, New_annuity_5 = 0,
         Ind_entry_cl_reserve = 0
      )
   }
   echte_zeilen <- function(rc, payments, exit_classes, ann1 = 0,
                            ann2 = 0, ann3 = 0, ann4 = 0, ann5 = 0,
                            entry_reserve = 0) {
      data.frame(
         Ind_cl_payment_cal = payments,
         Exit_reserve_class = exit_classes,
         New_annuity_1 = ann1, New_annuity_2 = ann2, New_annuity_3 = ann3,
         New_annuity_4 = ann4, New_annuity_5 = ann5,
         Ind_entry_cl_reserve = entry_reserve
      )
   }
   pretail <- list(
      list(
         null_zeile(0),
         echte_zeilen(0, payments = c(100, 0), exit_classes = c(1, 0),
                      ann1 = c(1, 0), ann2 = c(0, 0), ann3 = c(0, 0),
                      ann4 = c(0, 0), ann5 = c(0, 0),
                      entry_reserve = c(50, 50))
      ),
      list(
         echte_zeilen(1, payments = 300, exit_classes = 2,
                      entry_reserve = 150),
         null_zeile(1)
      ),
      list(null_zeile(2), null_zeile(2))
   )
   tail <- list(
      echte_zeilen(0, payments = c(10, 20), exit_classes = c(0, 0)),
      null_zeile(1),
      null_zeile(2)
   )
   pool_of_annuities <- data.frame(
      Claim_id = c("C1", "C2"), Annuity_id = c("1", "1"),
      Origin_year = c(2000L, 2005L), Calendar_year = c(2010L, 2015L),
      Entering_year = c(2010L, 2015L), Annuity_start = c(2010L, 2015L),
      Annuity_end = c(0L, 0L), Birth_year = c(1950L, 1970L),
      Gender = c("m", "w"), Annual_payment = c(1000, 2000),
      Dynamic = c(0, 0.02), stringsAsFactors = FALSE
   )
   pools <- list(pretail, tail, pool_of_annuities)
   attr(pools, "reserve_classes") <- c(10, 20)
   attr(pools, "years_for_pools") <- 2014:2016
   attr(pools, "start_of_tail") <- 4
   attr(pools, "end_of_tail") <- 10
   attr(pools, "lower_outlier_limit") <- -Inf
   attr(pools, "upper_outlier_limit") <- Inf
   attr(pools, "threshold") <- 5
   attr(pools, "index_year") <- 2020L
   pools
}

test_that("M2: pool_diagnostics() kennzeichnet Dummy-, leere und duenne Zellen", {
   pools <- baue_synthetische_pools()
   lcl <- data.frame(
      Claim_id = paste0("C", 1:4),
      Origin_year = c(2018L, 2019L, 2020L, 2021L),
      Dev_year_of_growing_large = c(1, 2, 3, 2),
      Large_since = c(2018L, 2020L, 2022L, 2022L),
      Cl_reserve = c(100, 200, 300, 400),
      stringsAsFactors = FALSE
   )
   exp <- data.frame(Origin_year = 2018:2022, Exposure = rep(1, 5))
   d <- pool_diagnostics(pools, large_claims_list = lcl,
                         first_orig_year = 2018L, last_orig_year = 2022L,
                         exposure = exp, years_for_ibnr_pools = 2018:2022,
                         thin_below = 3L)
   occ <- d$occupancy
   zelle <- function(typ, rc, dev) {
      rc_treffer <- if (is.na(rc)) is.na(occ$reserve_class) else occ$reserve_class == rc
      occ[occ$pool_type == typ & rc_treffer & occ$dev_year == dev, , drop = FALSE]
   }

   expect_equal(nrow(occ), 6L + 3L + 4L)
   expect_equal(unique(occ$pool_type), c("pretail", "tail", "ibnr"))
   expect_true(all(c("pool_type", "reserve_class", "dev_year", "n",
                     "n_dummy", "n_eff", "empty", "thin",
                     "expected_claims", "share_positive_payment",
                     "mean_payment", "new_annuity_links",
                     "new_annuity_rate", "annuity_mean_age",
                     "annuity_share_male") %in% names(occ)))

   dummy <- zelle("pretail", 0, 2)
   expect_equal(dummy$n, 1L)
   expect_equal(dummy$n_dummy, 1L)
   expect_equal(dummy$n_eff, 0L)
   expect_true(dummy$empty)
   expect_false(dummy$thin)
   expect_true(is.na(dummy$share_positive_payment))

   echt <- zelle("pretail", 0, 3)
   expect_equal(echt$n, 2L)
   expect_equal(echt$n_dummy, 0L)
   expect_equal(echt$n_eff, 2L)
   expect_false(echt$empty)
   expect_true(echt$thin)
   expect_equal(echt$share_positive_payment, 0.5)
   expect_equal(echt$mean_payment, 50)
   expect_equal(echt$new_annuity_links, 1L)
   expect_equal(echt$new_annuity_rate, 0.5)
   expect_equal(echt$annuity_mean_age, 60)
   expect_equal(echt$annuity_share_male, 1)

   expect_equal(zelle("pretail", 1, 2)$n_eff, 1L)
   expect_true(zelle("pretail", 1, 2)$thin)
   expect_true(zelle("tail", 1, 4)$empty)
   expect_equal(zelle("tail", 0, 4)$n_eff, 2L)

   ibnr2 <- zelle("ibnr", NA_integer_, 2)
   expect_equal(ibnr2$n, 2L)
   expect_equal(ibnr2$n_dummy, 0L)
   expect_equal(ibnr2$n_eff, 2L)
   expect_false(ibnr2$empty)
   expect_true(ibnr2$thin)
   expect_equal(zelle("ibnr", NA_integer_, 3)$n, 1L)
   expect_true(zelle("ibnr", NA_integer_, 4)$empty)
   expect_equal(sum(occ$expected_claims, na.rm = TRUE),
                NROW(sicr::prepare_ibnr(lcl, 2018L, 2022L, exp,
                                        2018:2022)[[1L]]))

   comp <- d$composition
   cwert <- function(component, metric) {
      comp$value[comp$component == component & comp$metric == metric]
   }
   expect_equal(cwert("pretail", "n_dummy_rows"), 4)
   expect_equal(cwert("tail", "n_dummy_rows"), 2)
   expect_equal(cwert("pretail", "new_annuity_links"), 1)
   expect_equal(cwert("annuities", "n_pool_of_annuities"), 2)
   expect_equal(cwert("annuities", "mean_age_at_entering"), 52.5)
   expect_equal(cwert("annuities", "share_male"), 0.5)
   expect_equal(cwert("annuities", "share_female"), 0.5)
   expect_equal(cwert("annuities", "share_dynamic"), 0.5)
   expect_equal(cwert("payment_types", "new_annuity_slots"), 5)
   expect_equal(cwert("large_claims", "n"), 4)

   par <- d$parameters
   pwert <- function(name) par$value[par$parameter == name]
   expect_equal(pwert("reserve_classes"), "10;20")
   expect_equal(pwert("n_reserve_classes"), "3")
   expect_equal(pwert("M"), "3")
   expect_equal(pwert("end_of_tail_T"), "10")
   expect_equal(pwert("threshold_G"), "5")
   expect_equal(pwert("history_first"), "2014")
   expect_equal(pwert("history_last"), "2016")
   expect_equal(pwert("n_pretail_cells"), "6")
   expect_equal(pwert("n_tail_cells"), "3")
   expect_equal(pwert("ibnr_history_years"), "5")
   expect_equal(pwert("n_large_claims"), "4")

   expect_error(pool_diagnostics(list()), "generate_pools")
   expect_error(pool_diagnostics(pools, large_claims_list = lcl),
                "first_orig_year")
   expect_error(pool_diagnostics(pools, thin_below = 0), "thin_below")
})

test_that("M2: pool_diagnostics() passt zu den Pools und IBNR-Daten des Beispiels", {
   base <- baue_m2_base()
   case <- sicr_scenario_build(base)
   d <- pool_diagnostics(case$pools, large_claims_list = case$large_claims_list,
                         first_orig_year = base$first_orig_year,
                         last_orig_year = base$last_orig_year,
                         exposure = base$exposure,
                         years_for_ibnr_pools = base$years_for_ibnr_pools)
   occ <- d$occupancy

   expect_equal(sum(occ$pool_type == "pretail"), 90L)
   expect_equal(sum(occ$pool_type == "tail"), 6L)
   expect_equal(sum(occ$pool_type == "ibnr"), 34L)
   expect_equal(occ$n[occ$pool_type != "ibnr"],
                c(unlist(lapply(case$pools[[1L]], function(cl) {
                   sapply(cl, NROW)
                })), sapply(case$pools[[2L]], NROW)))
   expect_true(all(occ$n_eff == occ$n - occ$n_dummy))
   expect_true(all(occ$empty == (occ$n_eff == 0L)))
   expect_true(all(occ$n_dummy %in% c(0L, 1L)))
   expect_true(any(occ$n_dummy == 1L))
   expect_true(any(occ$thin))
   expect_true(any(occ$empty))
   expect_equal(occ$dev_year[occ$pool_type == "pretail"],
                rep(2:16, times = 6))
   expect_true(all(occ$dev_year[occ$pool_type == "tail"] == 17))
   ibnr_expected <- occ[occ$pool_type == "ibnr" & occ$dev_year == 26, ]
   expect_equal(ibnr_expected$n, 1L)
   expect_equal(ibnr_expected$expected_claims, 1L)
   expect_true(all(c("pretail", "tail", "annuities", "payment_types",
                     "large_claims", "ibnr") %in% d$composition$component))
   ibnr_comp <- d$composition[d$composition$component == "ibnr", ]
   expect_equal(ibnr_comp$value[ibnr_comp$metric == "n_expected_claims"], 1)
   expect_equal(d$parameters$value[d$parameters$parameter == "history_years"],
                "10")
})

test_that("M2: sicr_scenario_run() koppelt Realisationen ueber den Seed", {
   base <- baue_m2_base()
   set.seed(999)
   vorher <- .Random.seed
   run <- sicr_scenario_run(base, list(), n = 2L, seed = 77L)
   expect_equal(.Random.seed, vorher)
   expect_equal(run$n, 2L)
   expect_equal(run$seed_range, c(77L, 78L))
   expect_equal(run$realisations$seed, c(77L, 78L))
   expect_equal(nrow(run$realisations), 2L)
   expect_equal(run$realisations$net,
                run$realisations$gross - run$realisations$ceded)
   expect_equal(run$metrics$gross_mean, mean(run$realisations$gross))
   expect_equal(run$metrics$gross_sd, sd(run$realisations$gross))
   expect_equal(run$metrics$gross_var,
                unname(quantile(run$realisations$gross, 0.95, type = 7)))

   case <- sicr_scenario_build(base)
   direkt <- sicr(n = 1L,
                  large_claims_list = case$large_claims_list,
                  first_orig_year = base$first_orig_year,
                  last_orig_year = base$last_orig_year,
                  pools = case$pools, indices = case$indices,
                  history = case$history, exposure = base$exposure,
                  years_for_ibnr_pools = base$years_for_ibnr_pools,
                  active_annuities = base$active_annuities,
                  age_shift = base$age_shift, mortality = base$mortality,
                  reinsurance = base$reinsurance, seed = 77L,
                  progress = FALSE, summary = FALSE)
   expect_equal(run$realisations$gross[1], sum(direkt[, , "Gross_sum"]))

   run2 <- sicr_scenario_run(base, list(), n = 2L, seed = 77L)
   expect_equal(run$realisations, run2$realisations)
   expect_equal(run$metrics, run2$metrics)

   expect_error(sicr_scenario_run(base, n = 0L), "mindestens")
   expect_error(sicr_scenario_run(base, seed = NA_real_), "seed")
   expect_error(sicr_scenario_run(base, list(unbekannt = 1)), "Unbekannte")
   expect_error(sicr_scenario_build(list()), "config fehlt")
   kaputt <- base
   kaputt$start_of_tail <- 2
   expect_error(sicr_scenario_build(kaputt), "start_of_tail")
})

test_that("M2: sicr_scenarios(), sicr_tornado() und sicr_scenario_grid()", {
   base <- baue_m2_base()
   grid <- sicr_scenario_grid(base)
   expect_equal(names(grid),
                c("G_low", "G_high", "M_low", "M_high", "T_low", "T_high",
                  "reserve_classes_low", "reserve_classes_high",
                  "history_low", "history_high", "index_low", "index_high",
                  "outlier_tight", "outlier_loose"))
   expect_equal(grid$G_low$threshold, 0.8 * base$threshold)
   expect_equal(grid$G_high$threshold, 1.2 * base$threshold)
   expect_equal(grid$M_low$start_of_tail, 15L)
   expect_equal(grid$M_high$start_of_tail, 19L)
   expect_equal(grid$T_low$end_of_tail, 40L)
   expect_equal(grid$T_high$end_of_tail, 60L)
   expect_equal(grid$reserve_classes_low$reserve_classes,
                c(1, 200001, 400001, 700001, 1400001) * c(1, 0.8, 0.8, 0.8, 0.8))
   expect_equal(grid$history_low$years_for_pools, 2019:2023)
   expect_equal(grid$history_high$years_for_pools, 2009:2023)
   expect_equal(grid$history_low$years_for_ibnr_pools, 2019:2023)
   expect_equal(grid$index_low$index_gross_future, 0.01)
   expect_equal(grid$index_low$index_re_future, 0)
   expect_equal(grid$index_high$index_gross_future, 0.05)
   expect_equal(grid$index_high$index_re_future, 0.04)
   expect_equal(grid$outlier_tight$upper_outlier_limit, 400000)
   expect_equal(grid$outlier_loose$upper_outlier_limit, 2000000)

   set.seed(999)
   vorher <- .Random.seed
   res <- sicr_scenarios(
      base,
      list(M_low = list(start_of_tail = 15L),
           G_high = list(threshold = 500000)),
      n = 2L, seed = 11L
   )
   expect_equal(.Random.seed, vorher)
   expect_equal(res$scenario, c("baseline", "M_low", "G_high"))
   expect_equal(attr(res, "seed_range"), c(11L, 12L))
   expect_equal(attr(res, "n"), 2L)
   expect_true(all(is.finite(as.matrix(res[, setdiff(names(res), "scenario")]))))
   real <- attr(res, "realisations")
   expect_equal(names(real), c("baseline", "M_low", "G_high"))
   expect_equal(real$baseline$seed, c(11L, 12L))
   expect_equal(real$M_low$seed, c(11L, 12L))
   expect_equal(attr(res, "overrides")$G_high$threshold, 500000)
   expect_false(isTRUE(all.equal(real$G_high$gross, real$baseline$gross)))

   run_override <- sicr_scenario_run(base, list(threshold = 500000),
                                     n = 1L, seed = 11L)
   run_base1 <- sicr_scenario_run(base, list(), n = 1L, seed = 11L)
   expect_equal(run_override$config$threshold, 500000)
   expect_false(isTRUE(all.equal(run_override$realisations$gross,
                                 run_base1$realisations$gross)))

   tor <- sicr_tornado(res, metric = "gross_mean")
   expect_equal(nrow(tor), 2L)
   expect_false("baseline" %in% tor$scenario)
   expect_equal(tor$value, res$gross_mean[match(tor$scenario, res$scenario)])
   expect_equal(tor$delta,
                tor$value - res$gross_mean[res$scenario == "baseline"])
   expect_equal(tor$delta_pct,
                100 * tor$delta / abs(res$gross_mean[res$scenario == "baseline"]))
   expect_true(all(tor$delta_pct != 0))
   expect_equal(abs(tor$delta), sort(abs(tor$delta), decreasing = TRUE))
   expect_equal(attr(tor, "baseline_value"),
                res$gross_mean[res$scenario == "baseline"])

   expect_error(sicr_tornado(res, metric = "fehlt"), "metric")
   expect_error(sicr_tornado(res[res$scenario != "baseline", ],
                             metric = "gross_mean"), "Baseline")
   expect_error(sicr_scenarios(base, list(baseline = list())), "reserviert")
})
