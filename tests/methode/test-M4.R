library(testthat)
library(sicr)

source(file.path(Sys.getenv("AKTUAR_ROOT", "../.."), "methode", "M4.R"))

baue_m4_lcl <- function() {
   data.frame(
      Claim_id = paste0("C", 1:6),
      Origin_year = rep(2018L, 6L),
      Large_since = c(2019L, 2019L, 2020L, 2021L, 2022L, 2023L),
      Dev_year_of_growing_large = c(2L, 2L, 3L, 4L, 5L, 6L),
      Cl_reserve = rep(100, 6L),
      stringsAsFactors = FALSE
   )
}

test_that("M4: ibnr_pool_groups() gruppiert spaete und duenne IBNR-Pools", {
   lcl <- baue_m4_lcl()
   exp <- data.frame(Origin_year = 2018:2023, Exposure = rep(1, 6))
   basis <- sicr::prepare_ibnr(lcl, 2018L, 2023L, exp, 2019:2023)

   d <- ibnr_pool_groups(lcl, 2018L, 2023L, exposure = exp,
                         years_for_ibnr_pools = 2019:2023)
   expect_true(is.list(d))
   expect_equal(names(d),
                c("groups", "summary", "pools", "base_pools", "ibnr_list",
                  "min_pool_size", "group_from", "first_orig_year",
                  "last_orig_year"))
   expect_equal(d$groups$dev_year, 2:6)
   expect_equal(d$groups$pool_n, c(2L, 1L, 1L, 1L, 1L))
   expect_equal(d$groups$group_id, 1:5)
   expect_equal(d$summary$n_dev_years, rep(1L, 5L))
   expect_equal(d$groups$expected_claims,
                vapply(2:6, function(j) {
                   sum(basis[[1L]]$Dev_year_of_growing_large == j)
                }, integer(1)))
   expect_equal(d$pools, basis[[2L]])
   expect_equal(d$ibnr_list, basis[[1L]])

   sp <- ibnr_pool_groups(lcl, 2018L, 2023L, exposure = exp,
                          years_for_ibnr_pools = 2019:2023,
                          group_from = 4L)
   expect_equal(sp$groups$group_id, c(1L, 2L, 3L, 3L, 3L))
   expect_equal(sp$summary$first_dev_year, c(2L, 3L, 4L))
   expect_equal(sp$summary$last_dev_year, c(2L, 3L, 6L))
   expect_equal(sp$summary$n_dev_years, c(1L, 1L, 3L))
   expect_equal(sp$summary$pool_n, c(2L, 1L, 3L))
   expect_equal(sp$groups$group_first_dev_year, c(2L, 3L, 4L, 4L, 4L))
   expect_equal(sp$groups$group_last_dev_year, c(2L, 3L, 6L, 6L, 6L))
   expect_equal(sp$groups$group_pool_n, c(2L, 1L, 3L, 3L, 3L))
   expect_equal(sp$pools[[1L]], c(1L, 2L))
   expect_equal(sp$pools[[2L]], 3L)
   expect_equal(sp$pools[[3L]], 4:6)
   expect_equal(sp$pools[[4L]], 4:6)
   expect_equal(sp$pools[[5L]], 4:6)

   ms <- ibnr_pool_groups(lcl, 2018L, 2023L, exposure = exp,
                          years_for_ibnr_pools = 2019:2023,
                          min_pool_size = 2L)
   expect_equal(ms$groups$group_id, c(1L, 2L, 2L, 3L, 3L))
   expect_equal(ms$summary$pool_n, c(2L, 2L, 2L))
   expect_equal(ms$summary$first_dev_year, c(2L, 3L, 5L))
   expect_equal(ms$summary$last_dev_year, c(2L, 4L, 6L))
   expect_true(all(ms$summary$pool_n >= 2L))

   msg <- ibnr_pool_groups(lcl, 2018L, 2023L, exposure = exp,
                           years_for_ibnr_pools = 2019:2023,
                           min_pool_size = 5L)
   expect_equal(nrow(msg$summary), 1L)
   expect_equal(msg$summary$pool_n, 6L)
   expect_equal(msg$summary$first_dev_year, 2L)
   expect_equal(msg$summary$last_dev_year, 6L)
   expect_equal(msg$pools[[1L]], 1:6)
   expect_equal(msg$pools[[5L]], 1:6)

   beide <- ibnr_pool_groups(lcl, 2018L, 2023L, exposure = exp,
                             years_for_ibnr_pools = 2019:2023,
                             min_pool_size = 2L, group_from = 5L)
   expect_equal(beide$summary$first_dev_year, c(2L, 3L, 5L))
   expect_equal(beide$summary$pool_n, c(2L, 2L, 2L))

   expect_error(ibnr_pool_groups(list(), 2018L, 2023L),
                "data.frame")
   expect_error(ibnr_pool_groups(lcl, 2023L, 2023L),
                "last_orig_year")
   expect_error(ibnr_pool_groups(lcl, 2018L, 2023L, min_pool_size = 0L),
                "min_pool_size")
   expect_error(ibnr_pool_groups(lcl, 2018L, 2023L, group_from = 1L),
                "group_from")
   expect_error(ibnr_pool_groups(lcl, 2018L, 2023L, group_from = 7L),
                "group_from")

   # Ein historischer Schaden mit spaeterem Anfalljahr als der aelteste
   # erwartete Schaden eines Abwicklungsjahres wird fuer dieses Jahr nicht
   # gezogen (negativer Shift in sample_ibnr()).
   lcl_spaet <- rbind(
      lcl,
      data.frame(Claim_id = "C7", Origin_year = 2022L,
                 Large_since = 2023L, Dev_year_of_growing_large = 2L,
                 Cl_reserve = 100, stringsAsFactors = FALSE)
   )
   spaet <- ibnr_pool_groups(lcl_spaet, 2018L, 2023L, exposure = exp,
                             years_for_ibnr_pools = 2019:2023,
                             group_from = 2L)
   expect_equal(spaet$groups$group_pool_n, rep(7L, 5L))
   expect_equal(spaet$groups$min_expected_origin[spaet$groups$dev_year == 5L],
                2021L)
   expect_equal(spaet$groups$sample_n[spaet$groups$dev_year == 5L], 6L)
   expect_equal(spaet$groups$excluded_by_origin[spaet$groups$dev_year == 5L],
                1L)
   expect_equal(sum(spaet$groups$excluded_by_origin), 1L)
   expect_equal(spaet$summary$sample_n_min,
                min(spaet$groups$sample_n))
   expect_equal(spaet$summary$sample_n_max,
                max(spaet$groups$sample_n))
})

test_that("M4: sicr_pool_stability() entspricht sicr() und nutzt gruppierte Pools", {
   base <- list(
      claims_data = minimal_claims_data_xmpl,
      historic_indices = historic_indices_xmpl,
      first_orig_year = 1989L,
      last_orig_year = 2023L,
      threshold = 400000,
      expected_year_of_growing_large = 3,
      reserve_classes = c(1, 200001, 400001, 700001, 1400001),
      pool_of_annuities = minimal_pool_of_annuities_xmpl,
      index_year = 2022L,
      index_gross_future = 0.03,
      index_re_future = 0.02,
      years_for_ibnr_pools = 2014:2023,
      exposure = exposure_xmpl
   )
   indices <- add_transition_factor(
      expand_historic_indices(base$historic_indices,
                              first_orig_year = base$first_orig_year,
                              last_orig_year = base$last_orig_year,
                              index_gross_future = 0.03,
                              index_re_future = 0.02),
      index_year = 2022L
   )
   extended <- prepare_data(
      claims_data = base$claims_data,
      indices = indices,
      threshold = base$threshold,
      first_orig_year = base$first_orig_year,
      last_orig_year = base$last_orig_year,
      expected_year_of_growing_large = 3,
      reserve_classes = base$reserve_classes,
      pool_of_annuities = base$pool_of_annuities
   )
   pools <- generate_pools(
      extended_claims_data = extended,
      reserve_classes = base$reserve_classes,
      years_for_pools = 2014:2023,
      start_of_tail = 17,
      end_of_tail = 50,
      lower_outlier_limit = -Inf,
      upper_outlier_limit = Inf,
      pool_of_annuities = base$pool_of_annuities
   )
   lcl <- generate_claims_list(extended, 1989L, 2023L)
   history <- generate_history_per_claim(extended, "Cl_payment_cal",
                                          1989L, 2023L)
   argumente <- list(
      n = 1L,
      large_claims_list = lcl,
      first_orig_year = 1989L,
      last_orig_year = 2023L,
      pools = pools,
      indices = indices,
      history = history,
      exposure = exposure_xmpl,
      years_for_ibnr_pools = 2014:2023,
      progress = FALSE,
      summary = FALSE
   )

   direkt <- do.call(sicr::sicr, c(argumente, list(seed = 12345L)))
   basis <- do.call(sicr_pool_stability, c(argumente, list(seed = 12345L)))
   expect_equal(basis, direkt)
   expect_null(attr(basis, "ibnr_grouping"))

   direkt1 <- do.call(sicr::sicr, c(argumente, list(seed = 1L)))
   gruppe <- do.call(sicr_pool_stability,
                     c(argumente, list(seed = 1L, group_from = 4L)))
   expect_equal(attr(gruppe, "ibnr_grouping")$group_last_dev_year,
                c(2L, 3L, rep(35L, 32L)))
   expect_equal(attr(gruppe, "ibnr_pool_groups"),
                ibnr_pool_groups(lcl, 1989L, 2023L,
                                 exposure = exposure_xmpl,
                                 years_for_ibnr_pools = 2014:2023,
                                 group_from = 4L)$summary)
   expect_equal(dim(gruppe), dim(direkt))
   expect_equal(dimnames(gruppe), dimnames(direkt))
   expect_false(isTRUE(all.equal(sum(gruppe[, , "Gross_sum"]),
                                 sum(direkt1[, , "Gross_sum"]))))

   direkt2 <- do.call(sicr::sicr, c(argumente, list(seed = 2L)))
   duenn <- do.call(sicr_pool_stability,
                    c(argumente, list(seed = 2L, min_pool_size = 2L)))
   expect_true(all(attr(duenn, "ibnr_pool_groups")$pool_n >= 2L))
   expect_equal(attr(duenn, "ibnr_pool_groups")$pool_n, c(2L, 2L))
   expect_false(isTRUE(all.equal(sum(duenn[, , "Gross_sum"]),
                                 sum(direkt2[, , "Gross_sum"]))))

   expect_error(do.call(sicr_pool_stability,
                        c(argumente, list(seed = 12345L, group_from = 1L))),
                "group_from")
})
