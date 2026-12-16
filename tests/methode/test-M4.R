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
                  "last_orig_year", "adaptive_target_rel_se",
                  "adaptive_max_pool_size", "adaptive_thresholds"))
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

   seite <- do.call(sicr_pool_stability,
                    c(argumente, list(seed = 3L,
                                      min_pretail_tail_pool_size = 2L)))
   seite_gruppen <- pretail_tail_pool_groups(pools, min_pool_size = 2L)
   argumente_seite <- argumente
   argumente_seite$pools <- seite_gruppen$pools
   direkt3 <- do.call(sicr::sicr, c(argumente_seite, list(seed = 3L)))
   expect_equal(as.vector(seite), as.vector(direkt3))
   expect_equal(dim(seite), dim(direkt3))
   expect_equal(dimnames(seite), dimnames(direkt3))
   expect_equal(attr(seite, "pretail_tail_pool_groups")$pretail,
                seite_gruppen$pretail_summary)
   expect_equal(attr(seite, "pretail_tail_pool_groups")$tail,
                seite_gruppen$tail_summary)
   expect_equal(attr(seite, "pretail_tail_pool_groups")$min_pool_size,
                2L)
   expect_equal(attr(seite, "pretail_tail_grouping")$pretail,
                seite_gruppen$pretail)
   expect_equal(attr(seite, "pretail_tail_grouping")$tail,
                seite_gruppen$tail)
   basis3 <- do.call(sicr::sicr, c(argumente, list(seed = 3L)))
   expect_false(isTRUE(all.equal(sum(seite[, , "Gross_sum"]),
                                 sum(basis3[, , "Gross_sum"]))))

   beide2 <- do.call(sicr_pool_stability,
                     c(argumente, list(seed = 4L, min_pool_size = 2L,
                                       min_pretail_tail_pool_size = 2L)))
   expect_equal(attr(beide2, "ibnr_pool_groups")$pool_n, c(2L, 2L))
   expect_equal(attr(beide2, "pretail_tail_pool_groups")$min_pool_size,
                2L)
   expect_equal(dim(beide2), dim(direkt))

   direkt5 <- do.call(sicr::sicr, c(argumente, list(seed = 5L)))
   adapt <- do.call(sicr_pool_stability,
                    c(argumente, list(seed = 5L,
                                      adaptive_target_rel_se = 0.5,
                                      adaptive_pretail_tail_target_rel_se = 0.5)))
   expect_equal(attr(adapt, "ibnr_adaptive_thresholds")$dev_year, 2:35)
   expect_true(all(attr(adapt, "ibnr_adaptive_thresholds")$threshold >= 2L))
   expect_equal(attr(adapt, "pretail_tail_pool_groups")$adaptive_target_rel_se,
                0.5)
   expect_true(is.data.frame(attr(adapt, "pretail_tail_adaptive_thresholds")$pretail))
   expect_true(is.data.frame(attr(adapt, "pretail_tail_adaptive_thresholds")$tail))
   expect_false(isTRUE(all.equal(sum(adapt[, , "Gross_sum"]),
                                 sum(direkt5[, , "Gross_sum"]))))

   expect_error(do.call(sicr_pool_stability,
                        c(argumente, list(seed = 12345L, group_from = 1L))),
                "group_from")
   expect_error(do.call(sicr_pool_stability,
                        c(argumente, list(seed = 12345L,
                                          min_pretail_tail_pool_size = 0L))),
                "min_pool_size")
   expect_error(do.call(sicr_pool_stability,
                        c(argumente, list(seed = 12345L,
                                          adaptive_max_pool_size = 5L))),
                "adaptive_max_pool_size")

   gemischt_ibnr <- do.call(
      sicr_pool_stability,
      c(argumente, list(seed = 6L, min_pretail_tail_pool_size = 2L,
                        adaptive_target_rel_se = 0.5,
                        adaptive_max_pool_size = 5L))
   )
   expect_equal(attr(gemischt_ibnr, "pretail_tail_pool_groups")$min_pool_size,
                2L)
   expect_null(attr(gemischt_ibnr, "pretail_tail_adaptive_thresholds"))
   expect_true(all(attr(gemischt_ibnr, "ibnr_adaptive_thresholds")$threshold <=
                      5L))

   gemischt_seite <- do.call(
      sicr_pool_stability,
      c(argumente, list(seed = 7L, min_pool_size = 2L,
                        adaptive_pretail_tail_target_rel_se = 0.5,
                        adaptive_max_pool_size = 5L))
   )
   expect_equal(attr(gemischt_seite, "ibnr_pool_groups")$pool_n, c(2L, 2L))
   expect_null(attr(gemischt_seite, "ibnr_adaptive_thresholds"))
   expect_true(all(attr(gemischt_seite,
                        "pretail_tail_adaptive_thresholds")$tail$threshold <=
                      5L))

   eb_point <- do.call(
      sicr_pool_stability,
      c(argumente, list(seed = 8L,
                        eb_pooling = list(uncertainty = FALSE)))
   )
   eb_unc <- do.call(
      sicr_pool_stability,
      c(argumente, list(seed = 8L,
                        eb_pooling = list(uncertainty = TRUE)))
   )
   eb_unc2 <- do.call(
      sicr_pool_stability,
      c(argumente, list(seed = 8L,
                        eb_pooling = list(uncertainty = TRUE)))
   )
   direkt8 <- do.call(sicr::sicr, c(argumente, list(seed = 8L)))
   expect_equal(dim(eb_point), dim(direkt8))
   expect_equal(dimnames(eb_point), dimnames(direkt8))
   expect_equal(dim(eb_unc), dim(direkt8))
   expect_equal(eb_unc, eb_unc2)
   expect_false(isTRUE(all.equal(sum(eb_point[, , "Gross_sum"]),
                                 sum(direkt8[, , "Gross_sum"]))))
   expect_false(isTRUE(all.equal(sum(eb_point[, , "Gross_sum"]),
                                 sum(eb_unc[, , "Gross_sum"]))))
   expect_true(is.data.frame(attr(eb_point, "eb_pooling_cells")))
   expect_true(is.data.frame(attr(eb_point, "eb_pooling_groups")))
   expect_equal(attr(eb_unc, "eb_pooling_metadata")$uncertainty, TRUE)
   expect_equal(attr(eb_point, "eb_pooling_metadata")$uncertainty, FALSE)
   expect_equal(attr(eb_unc, "eb_pooling_metadata")$default_changed, FALSE)
   expect_true(all(c("pretail", "tail", "ibnr") %in%
                      attr(eb_point, "eb_pooling_cells")$pool_type))
   expect_true(all(attr(eb_point, "eb_pooling_cells")$posterior_sd_log >= 0,
                   na.rm = TRUE))
   expect_error(do.call(sicr_pool_stability,
                        c(argumente, list(seed = 1L, eb_pooling = TRUE,
                                          min_pool_size = 2L))),
                "kombinierbar")
   expect_error(do.call(sicr_pool_stability,
                        c(argumente, list(seed = 1L,
                                          eb_pooling = list(unknown = 1)))),
                "Unbekannte")
   expect_error(do.call(sicr_pool_stability,
                        c(argumente, list(seed = 1L, eb_pooling = "x"))),
                "TRUE oder")
   expect_error(do.call(sicr_pool_stability,
                        c(argumente, list(seed = 1L,
                                          eb_pooling = list(
                                             uncertainty = NA)))),
                "TRUE oder FALSE")
})

baue_m4_side_pools <- function() {
   m4_row <- function(payment, exit_class) {
      data.frame(
         Ind_cl_payment_cal = as.numeric(payment),
         Exit_reserve_class = as.numeric(exit_class),
         New_annuity_1 = 0, New_annuity_2 = 0, New_annuity_3 = 0,
         New_annuity_4 = 0, New_annuity_5 = 0,
         Ind_entry_cl_reserve = 0,
         stringsAsFactors = FALSE
      )
   }
   m4_rows <- function(payments, exit_class) {
      do.call(rbind, lapply(payments, m4_row, exit_class = exit_class))
   }
   dummy <- function(exit_class) m4_row(0, exit_class)
   pretail <- list(
      list(m4_rows(c(10, 20), 0), m4_rows(30, 0),
           m4_rows(c(40, 50), 0), dummy(0)),
      list(dummy(1), dummy(1), dummy(1), dummy(1)),
      list(dummy(2), m4_rows(70, 2), dummy(2), dummy(2)),
      list(dummy(3), dummy(3), dummy(3), dummy(3))
   )
   tail <- list(m4_rows(c(100, 200, 300), 0), dummy(1),
                m4_rows(c(400, 500), 2), dummy(3))
   pools <- list(pretail, tail, data.frame())
   attr(pools, "reserve_classes") <- c(10, 20, 30)
   attr(pools, "years_for_pools") <- 2014:2023
   attr(pools, "start_of_tail") <- 6L
   attr(pools, "end_of_tail") <- 10L
   attr(pools, "threshold") <- 100
   attr(pools, "index_year") <- 2022L
   attr(pools, "lower_outlier_limit") <- -Inf
   attr(pools, "upper_outlier_limit") <- Inf
   pools
}

test_that("M4: pretail_tail_pool_groups() buendelt duenne Pretail-/Nachlaufklassen", {
   pools <- baue_m4_side_pools()
   basis <- pretail_tail_pool_groups(pools)
   expect_equal(names(basis),
                c("pretail", "tail", "pretail_summary", "tail_summary",
                  "pools", "min_pool_size", "adaptive_target_rel_se",
                  "adaptive_max_pool_size", "adaptive_thresholds"))
   expect_identical(basis$pools, pools)
   expect_null(basis$min_pool_size)
   expect_equal(nrow(basis$pretail), 16L)
   expect_equal(basis$pretail$group_id, 1:16)
   expect_equal(basis$pretail$n_eff[1:4], c(2L, 1L, 2L, 0L))
   expect_equal(basis$pretail$n_dummy[1:4], c(0L, 0L, 0L, 1L))
   expect_equal(basis$tail$group_id, 1:4)
   expect_equal(basis$tail$n_eff, c(3L, 0L, 2L, 0L))
   expect_equal(basis$tail$n_dummy, c(0L, 1L, 0L, 1L))
   expect_equal(basis$pretail_summary$group_id, 1:16)
   expect_equal(basis$tail_summary$group_id, 1:4)
   expect_equal(basis$pretail_summary$pool_n,
                basis$pretail_summary$n)

   g <- pretail_tail_pool_groups(pools, min_pool_size = 2L)
   expect_equal(g$min_pool_size, 2L)
   expect_equal(g$pretail_summary$group_id, 1:5)
   expect_equal(g$pretail_summary$reserve_class, c(0L, 0L, 1L, 2L, 3L))
   expect_equal(g$pretail_summary$first_dev_year,
                c(2L, 3L, 2L, 2L, 2L))
   expect_equal(g$pretail_summary$last_dev_year,
                c(2L, 5L, 5L, 5L, 5L))
   expect_equal(g$pretail_summary$n_dev_years,
                c(1L, 3L, 4L, 4L, 4L))
   expect_equal(g$pretail_summary$n, c(2L, 4L, 4L, 4L, 4L))
   expect_equal(g$pretail_summary$n_dummy, c(0L, 1L, 4L, 3L, 4L))
   expect_equal(g$pretail_summary$n_eff, c(2L, 3L, 0L, 1L, 0L))
   expect_equal(g$pretail_summary$pool_n, c(2L, 3L, 1L, 1L, 1L))
   expect_equal(g$pretail_summary$has_real,
                c(TRUE, TRUE, FALSE, TRUE, FALSE))

   c0d2 <- g$pretail[g$pretail$reserve_class == 0L &
                        g$pretail$dev_year == 2L, ]
   expect_equal(c0d2$group_id, 1L)
   expect_equal(c0d2$n, 2L)
   expect_equal(c0d2$n_eff, 2L)
   expect_equal(c0d2$group_pool_n, 2L)
   expect_equal(c0d2$group_n_eff, 2L)
   c0d3 <- g$pretail[g$pretail$reserve_class == 0L &
                        g$pretail$dev_year == 3L, ]
   expect_equal(c0d3$group_id, 2L)
   expect_equal(c0d3$group_first_dev_year, 3L)
   expect_equal(c0d3$group_last_dev_year, 5L)
   expect_equal(c0d3$group_pool_n, 3L)
   expect_equal(c0d3$group_n_eff, 3L)
   c0d5 <- g$pretail[g$pretail$reserve_class == 0L &
                        g$pretail$dev_year == 5L, ]
   expect_equal(c0d5$n_dummy, 1L)
   expect_equal(c0d5$n_eff, 0L)
   expect_equal(c0d5$group_id, 2L)
   expect_equal(g$pretail$group_id[g$pretail$reserve_class == 1L], rep(3L, 4L))
   expect_equal(g$pretail$group_id[g$pretail$reserve_class == 2L], rep(4L, 4L))
   expect_equal(g$pretail$group_id[g$pretail$reserve_class == 3L], rep(5L, 4L))

   gp <- g$pools
   expect_equal(attr(gp, "start_of_tail"), 6L)
   expect_equal(attr(gp, "reserve_classes"), c(10, 20, 30))
   expect_equal(gp[[1L]][[1L]][[1L]]$Ind_cl_payment_cal, c(10, 20))
   expect_equal(gp[[1L]][[1L]][[2L]]$Ind_cl_payment_cal, c(30, 40, 50))
   expect_equal(gp[[1L]][[1L]][[3L]]$Ind_cl_payment_cal, c(30, 40, 50))
   expect_equal(gp[[1L]][[1L]][[4L]]$Ind_cl_payment_cal, c(30, 40, 50))
   expect_equal(NROW(gp[[1L]][[2L]][[1L]]), 1L)
   expect_equal(gp[[1L]][[2L]][[1L]]$Ind_cl_payment_cal, 0)
   expect_equal(gp[[1L]][[3L]][[2L]]$Ind_cl_payment_cal, 70)
   expect_equal(gp[[1L]][[3L]][[1L]]$Ind_cl_payment_cal, 70)
   expect_equal(gp[[1L]][[4L]][[1L]]$Ind_cl_payment_cal, 0)

   expect_equal(g$tail_summary$group_id, 1:2)
   expect_equal(g$tail_summary$first_reserve_class, c(0L, 1L))
   expect_equal(g$tail_summary$last_reserve_class, c(0L, 3L))
   expect_equal(g$tail_summary$n_classes, c(1L, 3L))
   expect_equal(g$tail_summary$n, c(3L, 4L))
   expect_equal(g$tail_summary$n_dummy, c(0L, 2L))
   expect_equal(g$tail_summary$n_eff, c(3L, 2L))
   expect_equal(g$tail_summary$pool_n, c(3L, 2L))
   expect_equal(g$tail_summary$has_real, c(TRUE, TRUE))
   expect_equal(g$tail$group_id, c(1L, 2L, 2L, 2L))
   expect_equal(g$tail$group_first_reserve_class, c(0L, 1L, 1L, 1L))
   expect_equal(g$tail$group_last_reserve_class, c(0L, 3L, 3L, 3L))
   expect_equal(g$tail$group_pool_n, c(3L, 2L, 2L, 2L))
   expect_equal(g$tail$group_n_eff, c(3L, 2L, 2L, 2L))
   expect_equal(gp[[2L]][[1L]]$Ind_cl_payment_cal, c(100, 200, 300))
   expect_equal(gp[[2L]][[2L]]$Ind_cl_payment_cal, c(400, 500))
   expect_equal(gp[[2L]][[3L]]$Ind_cl_payment_cal, c(400, 500))
   expect_equal(gp[[2L]][[4L]]$Ind_cl_payment_cal, c(400, 500))
   expect_equal(gp[[2L]][[2L]]$Exit_reserve_class, c(2, 2))

   pools_dummy <- pools
   for (ci in seq_len(4L)) {
      row <- pools[[2L]][[ci]][1L, , drop = FALSE]
      for (nm in names(row)) row[[nm]] <- 0
      row$Exit_reserve_class <- ci - 1L
      pools_dummy[[2L]][[ci]] <- row
   }
   h <- pretail_tail_pool_groups(pools_dummy, min_pool_size = 2L)
   expect_equal(h$tail_summary$n_classes, 4L)
   expect_equal(h$tail_summary$n_eff, 0L)
   expect_equal(h$tail_summary$pool_n, 1L)
   expect_equal(h$tail_summary$has_real, FALSE)
   expect_equal(vapply(h$pools[[2L]], function(df) df$Exit_reserve_class[1L],
                       numeric(1)), 0:3)
   expect_true(all(vapply(h$pools[[2L]], NROW, integer(1)) == 1L))

   expect_error(pretail_tail_pool_groups(list()),
                "generate_pools")
   expect_error(pretail_tail_pool_groups(pools, min_pool_size = 0L),
                "min_pool_size")
   expect_error(pretail_tail_pool_groups(pools, min_pool_size = 1.5),
                "min_pool_size")
   expect_error(pretail_tail_pool_groups(pools, min_pool_size = NA),
                "min_pool_size")
})

test_that("M4: estimate_year_of_growing_large() schaetzt aus vollen Jahrgaengen", {
   df <- data.frame(
      Claim_id = c("A", "A", "B", "C", "D", "E", "F", "G", "H", "I", "J",
                   "K"),
      Origin_year = c(2012, 2012, 2012, 2012, 2012, 2012, 2012, 2013, 2013,
                      2011, 2010, 2012),
      Dev_year_of_growing_large = c(1, 1, 1, 1, 1, 2, 2, 9, 9, 5, 5, NA),
      stringsAsFactors = FALSE
   )
   med <- estimate_year_of_growing_large(df, 2012L, method = "median")
   expect_equal(names(med),
                c("estimate", "method", "n_claims", "mean", "median", "mode",
                  "min", "max", "distribution"))
   expect_equal(med$estimate, 2L)
   expect_equal(med$method, "median")
   expect_equal(med$n_claims, 8L)
   expect_equal(med$mean, 26 / 8)
   expect_equal(med$median, 1.5)
   expect_equal(med$mode, 1L)
   expect_equal(med$min, 1L)
   expect_equal(med$max, 9L)
   expect_equal(med$distribution$dev_year, c(1L, 2L, 9L))
   expect_equal(med$distribution$n, c(4L, 2L, 2L))
   expect_equal(med$distribution$share, c(0.5, 0.25, 0.25))

   expect_equal(estimate_year_of_growing_large(df, 2012L, "mean")$estimate,
                3L)
   expect_equal(estimate_year_of_growing_large(df, 2012L, "mode")$estimate,
                1L)

   expect_error(estimate_year_of_growing_large(list(), 2012L),
                "data.frame")
   expect_error(estimate_year_of_growing_large(df[, "Origin_year", drop = FALSE],
                                               2012L),
                "fehlt")
   expect_error(estimate_year_of_growing_large(df, 2012L, method = "foo"),
                "arg")
   expect_error(estimate_year_of_growing_large(df, "2012"),
                "ganze Zahl")
   expect_error(estimate_year_of_growing_large(df[df$Origin_year < 2012L, ],
                                               2012L),
                "voller Historie")
})

test_that("M4: prepare_data_growing_large() nutzt die Schaetzung fuer gekuerzte Historien", {
   args <- list(
      claims_data = minimal_claims_data_xmpl,
      indices = add_transition_factor(
         expand_historic_indices(historic_indices_xmpl,
                                 first_orig_year = 1989L,
                                 last_orig_year = 2023L,
                                 index_gross_future = 0.03,
                                 index_re_future = 0.02),
         index_year = 2022L
      ),
      threshold = 400000,
      first_orig_year = 1989L,
      last_orig_year = 2023L,
      reserve_classes = c(1, 200001, 400001, 700001, 1400001),
      pool_of_annuities = minimal_pool_of_annuities_xmpl
   )
   basis <- do.call(sicr::prepare_data,
                    c(args, list(expected_year_of_growing_large = 3L)))
   est_data <- do.call(prepare_data_growing_large,
                       c(args, list(method = "median")))
   info <- attr(est_data, "growing_large_estimate")
   expect_equal(info$estimate, 2L)
   expect_equal(info$n_claims, 15L)
   expect_equal(info$mean, 4.26666666666667, tolerance = 1e-6)
   expect_equal(info$median, 2)
   expect_equal(info$mode, 1L)
   expect_equal(info$distribution$dev_year, c(1L, 2L, 4L, 5L, 8L, 26L))
   expect_equal(info$distribution$n, c(5L, 4L, 3L, 1L, 1L, 1L))
   expect_equal(attr(est_data, "expected_year_of_growing_large"), 2L)

   spalten <- c("Claim_id", "Origin_year", "Calendar_year", "Large_since",
                "Dev_year_of_growing_large", "Dev_year_since_large")
   expect_equal(est_data[est_data$Origin_year >= 1989L, spalten],
                basis[basis$Origin_year >= 1989L, spalten])
   kurz <- est_data$Origin_year < 1989L
   expect_true(all(est_data$Large_since[kurz] ==
                      est_data$Origin_year[kurz] + 1L))
   expect_true(all(est_data$Dev_year_of_growing_large[kurz] == 2L))
   expect_equal(sum(est_data$Dev_year_of_growing_large[kurz] !=
                       basis$Dev_year_of_growing_large[kurz]), sum(kurz))

   mean_data <- do.call(prepare_data_growing_large,
                        c(args, list(method = "mean")))
   expect_equal(attr(mean_data, "growing_large_estimate")$estimate, 4L)
   mode_data <- do.call(prepare_data_growing_large,
                        c(args, list(method = "mode")))
   expect_equal(attr(mode_data, "growing_large_estimate")$estimate, 1L)

   pools_args <- list(
      reserve_classes = args$reserve_classes,
      years_for_pools = 2014:2023,
      start_of_tail = 17,
      end_of_tail = 50,
      lower_outlier_limit = -Inf,
      upper_outlier_limit = Inf,
      pool_of_annuities = args$pool_of_annuities
   )
   pools_basis <- do.call(
      sicr::generate_pools,
      c(list(extended_claims_data = basis), pools_args)
   )
   pools_est <- do.call(
      sicr::generate_pools,
      c(list(extended_claims_data = est_data), pools_args)
   )
   expect_equal(attr(pools_est, "threshold"), attr(pools_basis, "threshold"))
   expect_equal(pools_basis[[1L]], pools_est[[1L]])
   expect_false(identical(pools_basis[[2L]], pools_est[[2L]]))
   expect_error(do.call(prepare_data_growing_large,
                        c(args, list(method = "foo"))),
                "arg")
})

test_that("M4: adaptive_pool_threshold() und adaptive Poolschwellen sind optional", {
   expect_equal(adaptive_pool_threshold(c(1, 10), target_rel_se = 0.5,
                                        min_pool_size = 1L), 6L)
   expect_equal(adaptive_pool_threshold(c(1, 10), target_rel_se = 0.5,
                                        min_pool_size = 1L,
                                        max_pool_size = 3L), 3L)
   expect_equal(adaptive_pool_threshold(c(5, 5, 5), target_rel_se = 0.5), 2L)
   expect_equal(adaptive_pool_threshold(numeric(0), target_rel_se = 0.5,
                                        min_pool_size = 3L), 3L)
   expect_equal(adaptive_pool_threshold(c(1), target_rel_se = 0.5,
                                        min_pool_size = 1L), 1L)
   expect_equal(adaptive_pool_threshold(c(0, 0), target_rel_se = 0.5,
                                        min_pool_size = 1L), 1L)
   expect_error(adaptive_pool_threshold("a"), "numerisch")
   expect_error(adaptive_pool_threshold(c(1, NA)), "endliche")
   expect_error(adaptive_pool_threshold(c(1, 2), target_rel_se = 0),
                "groesser als 0")
   expect_error(adaptive_pool_threshold(c(1, 2), min_pool_size = 0L),
                "mindestens 1")
   expect_error(adaptive_pool_threshold(c(1, 2), min_pool_size = 3L,
                                        max_pool_size = 2L),
                "max_pool_size")

   lcl <- data.frame(
      Claim_id = paste0("C", 1:6),
      Origin_year = rep(2018L, 6L),
      Large_since = c(2019L, 2019L, 2020L, 2021L, 2022L, 2023L),
      Dev_year_of_growing_large = c(2L, 2L, 3L, 4L, 5L, 6L),
      Cl_reserve = c(1, 10, 100, 100, 100, 100),
      stringsAsFactors = FALSE
   )
   exp <- data.frame(Origin_year = 2018:2023, Exposure = rep(1, 6))
   ad <- ibnr_pool_groups(lcl, 2018L, 2023L, exposure = exp,
                          years_for_ibnr_pools = 2019:2023,
                          adaptive_target_rel_se = 0.5)
   expect_equal(ad$adaptive_target_rel_se, 0.5)
   expect_null(ad$adaptive_max_pool_size)
   expect_equal(ad$adaptive_thresholds$dev_year, 2:6)
   expect_equal(ad$adaptive_thresholds$threshold, c(6L, 2L, 2L, 2L, 2L))
   expect_equal(ad$groups$adaptive_required, c(6L, 2L, 2L, 2L, 2L))
   expect_equal(ad$groups$group_id, rep(1L, 5L))
   expect_equal(ad$summary$adaptive_required_max, 6L)
   expect_equal(ad$summary$pool_n, 6L)

   capped <- ibnr_pool_groups(lcl, 2018L, 2023L, exposure = exp,
                              years_for_ibnr_pools = 2019:2023,
                              adaptive_target_rel_se = 0.5,
                              adaptive_max_pool_size = 3L)
   expect_equal(capped$adaptive_thresholds$threshold, c(3L, 2L, 2L, 2L, 2L))
   expect_equal(capped$groups$group_id, c(1L, 1L, 2L, 2L, 2L))
   expect_true(any(capped$groups$group_id != ad$groups$group_id))

   basis <- ibnr_pool_groups(lcl, 2018L, 2023L, exposure = exp,
                             years_for_ibnr_pools = 2019:2023,
                             min_pool_size = 2L)
   expect_null(basis$adaptive_thresholds)
   expect_false("adaptive_required" %in% names(basis$groups))
   expect_equal(basis$groups$group_id, c(1L, 2L, 2L, 3L, 3L))

   expect_error(ibnr_pool_groups(lcl, 2018L, 2023L, exposure = exp,
                                 years_for_ibnr_pools = 2019:2023,
                                 adaptive_target_rel_se = 0),
                "groesser als 0")
   expect_error(ibnr_pool_groups(lcl, 2018L, 2023L, exposure = exp,
                                 years_for_ibnr_pools = 2019:2023,
                                 adaptive_max_pool_size = 3L),
                "erfordert adaptive_target_rel_se")
   lcl_ohne <- lcl
   lcl_ohne$Cl_reserve <- NULL
   expect_error(ibnr_pool_groups(lcl_ohne, 2018L, 2023L, exposure = exp,
                                 years_for_ibnr_pools = 2019:2023,
                                 adaptive_target_rel_se = 0.5),
                "Cl_reserve")

   # Hierarchisches/empirisches-Bayes-Pooling (Punkt 8, optionale M4-Erweiterung)
   side <- baue_m4_side_pools()
   fit <- eb_pool_shrinkage(pools = side)
   expect_s3_class(fit, "m4_eb_pool_fit")
   expect_equal(nrow(fit$cells), 16L + 4L)
   expect_true(all(c("pool_type", "group_id", "reserve_class", "dev_year",
                     "n_rows", "n_real", "n_positive", "observed_mean_log",
                     "within_var", "se_log", "shrinkage_weight",
                     "eb_mean_log", "posterior_sd_log", "ci_low_log",
                     "ci_high_log", "scale_factor") %in% names(fit$cells)))
   expect_true(all(c("pool_type", "group_id", "n_cells", "n_informative",
                     "mu_log", "between_sd_log", "within_sd_log",
                     "mu_sd_log", "method") %in% names(fit$groups)))
   expect_equal(unique(fit$groups$method), "DerSimonian-Laird")
   expect_false(fit$metadata$default_changed)
   tail_fit <- fit$cells[fit$cells$pool_type == "tail", , drop = FALSE]
   expect_true(all(tail_fit$shrinkage_weight >= 0 &
                      tail_fit$shrinkage_weight <= 1))
   expect_true(all(tail_fit$posterior_sd_log > 0))
   inf <- tail_fit[tail_fit$n_positive > 0, , drop = FALSE]
   expect_true(all(inf$ci_low_log < inf$eb_mean_log &
                      inf$eb_mean_log < inf$ci_high_log))
   # Leere Nachlaufklassen leihen sich Zeilen aus der Gruppe und werden auf
   # das EB-Niveau skaliert; die Punkt-Pools bleiben gegenueber side unveraendert.
   expect_gt(nrow(fit$pools[[2L]][[2L]]), 1L)
   expect_gt(sum(fit$pools[[2L]][[2L]]$Ind_cl_payment_cal), 0)
   expect_equal(side[[2L]][[2L]]$Ind_cl_payment_cal, 0)
   expect_equal(attr(fit$pools, "reserve_classes"),
                attr(side, "reserve_classes"))
   expect_true(is.numeric(fit$pools[[1L]][[1L]][[1L]]$Ind_cl_payment_cal))
   # Punkt-Pooling schrumpft, macht die Klassen aber nicht identisch wie die
   # harte M4-Buendelung.
   hard <- pretail_tail_pool_groups(side, min_pool_size = 3L)
   expect_false(isTRUE(all.equal(
      fit$pools[[2L]][[1L]]$Ind_cl_payment_cal,
      fit$pools[[2L]][[3L]]$Ind_cl_payment_cal
   )))
   expect_false(isTRUE(all.equal(fit$pools, side)))
   expect_true(is.list(hard$pools))
   expect_error(eb_pool_shrinkage(), "pools oder large_claims_list")
   expect_error(eb_pool_shrinkage(pools = list()), "generate_pools")
   expect_error(eb_pool_shrinkage(pools = side, large_claims_list = list()),
                "data.frame")
   expect_error(eb_pool_shrinkage(large_claims_list = baue_m4_lcl()),
                "first_orig_year")

   # IBNR-Zweig mit kleinem synthetischen Bestand: Mixtur-Pools, Skalen-
   # tabelle und ausgewiesene Posterior-Unsicherheit.
   lcl <- data.frame(
      Claim_id = paste0("C", 1:6),
      Origin_year = c(2018L, 2018L, 2018L, 2018L, 2018L, 2018L),
      Large_since = c(2019L, 2019L, 2020L, 2021L, 2022L, 2023L),
      Dev_year_of_growing_large = c(2L, 2L, 3L, 4L, 5L, 6L),
      Cl_reserve = c(10, 30, 100, 120, 80, 90),
      stringsAsFactors = FALSE
   )
   exp_lcl <- data.frame(Origin_year = 2018:2023, Exposure = rep(1, 6))
   fit_i <- eb_pool_shrinkage(large_claims_list = lcl, first_orig_year = 2018L,
                              last_orig_year = 2023L, exposure = exp_lcl,
                              years_for_ibnr_pools = 2019:2023)
   expect_equal(length(fit_i$ibnr_pools), 5L)
   expect_true(is.data.frame(fit_i$ibnr_scale))
   expect_equal(fit_i$ibnr_scale$dev_year, 2:6)
   expect_true(all(fit_i$ibnr_scale$scale_factor > 0))
   # Bei innerem Schrumpfungsgewicht mischt jeder IBNR-Pool eigene und
   # geliehene Schäden (20 Einträge); ohne Donor-Leihe blieben nur `own`.
   expect_equal(fit_i$ibnr_scale$n_mix, rep(20L, 5L))
   expect_true(all(fit_i$ibnr_scale$shrinkage_weight > 0 &
                      fit_i$ibnr_scale$shrinkage_weight < 1))
   expect_equal(fit_i$ibnr_scale$donor_n, rep(6L, 5L))
   expect_equal(vapply(fit_i$ibnr_pools, length, integer(1)), rep(20L, 5L))
   expect_true(all(1:6 %in% fit_i$ibnr_pools[[1L]]))
   expect_null(fit_i$pools)
   ib_fit <- fit_i$cells[fit_i$cells$pool_type == "ibnr", , drop = FALSE]
   expect_equal(nrow(ib_fit), 5L)
   expect_true(all(ib_fit$n_positive[ib_fit$n_real > 0] > 0))
   expect_true(all(is.finite(ib_fit$posterior_sd_log)))

   pools <- baue_m4_side_pools()
   pools[[2L]][[1L]]$Ind_cl_payment_cal <- c(1, 1000, 2)
   fix <- pretail_tail_pool_groups(pools, min_pool_size = 2L)
   ada <- pretail_tail_pool_groups(pools, adaptive_target_rel_se = 0.5)
   expect_equal(ada$adaptive_target_rel_se, 0.5)
   expect_equal(ada$tail$adaptive_required[1L], 12L)
   expect_true(ada$tail$group_id[1L] == ada$tail$group_id[2L])
   expect_true(fix$tail$group_id[1L] != fix$tail$group_id[2L])
   expect_equal(nrow(ada$tail), 4L)
   expect_equal(nrow(ada$pretail), 16L)
   expect_true(all(ada$pretail$adaptive_required >= 2L))
   cap <- pretail_tail_pool_groups(pools, adaptive_target_rel_se = 0.5,
                                   adaptive_max_pool_size = 4L)
   expect_true(all(cap$pretail$adaptive_required <= 4L))
   expect_true(all(cap$tail$adaptive_required <= 4L))
   expect_error(pretail_tail_pool_groups(pools,
                                         adaptive_max_pool_size = 4L),
                "erfordert adaptive_target_rel_se")
   expect_error(pretail_tail_pool_groups(pools,
                                         adaptive_target_rel_se = -1),
                "groesser als 0")
})

test_that("M4: sicr_pool_threshold_calibration() validiert Varianten mit M3", {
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
   varianten <- list(
      fixed_min_pool_size_5 = list(min_pool_size = 5L,
                                   min_pretail_tail_pool_size = 5L),
      adaptive = list(adaptive_target_rel_se = 0.5,
                      adaptive_pretail_tail_target_rel_se = 0.5),
      mixed_adaptive_ibnr_cap = list(
         min_pretail_tail_pool_size = 5L,
         adaptive_target_rel_se = 0.5,
         adaptive_max_pool_size = 10L
      ),
      mixed_adaptive_side_cap = list(
         min_pool_size = 5L,
         adaptive_pretail_tail_target_rel_se = 0.5,
         adaptive_max_pool_size = 10L
      ),
      eb = list(eb_pooling = list(uncertainty = FALSE))
   )
   set.seed(999)
   vorher <- .Random.seed
   res <- sicr_pool_threshold_calibration(
      base, variants = varianten, n = 1L, seed = 12345L,
      valuation_year = 2022L, views = c("claims", "gross")
   )
   expect_equal(.Random.seed, vorher)
   expect_true(is.list(res))
   expect_equal(res$valuation_year, 2022L)
   expect_equal(res$backtest_year, 2023L)
   expect_equal(res$n, 1L)
   expect_equal(res$seed_range, c(12345L, 12345L))
   expect_equal(names(res$variants),
                c("baseline", "fixed_min_pool_size_5", "adaptive",
                  "mixed_adaptive_ibnr_cap", "mixed_adaptive_side_cap",
                  "eb"))
   cov <- res$coverage
   expect_equal(unique(cov$variant),
                c("baseline", "fixed_min_pool_size_5", "adaptive",
                  "mixed_adaptive_ibnr_cap", "mixed_adaptive_side_cap",
                  "eb"))
   expect_true(all(c("scope", "view", "coverage_50", "coverage_90",
                     "coverage_95", "pit_mean", "crps_mean",
                     "delta_crps_mean") %in% names(cov)))
   expect_equal(sort(unique(cov$scope)), "known_claims")
   expect_equal(unique(cov$view), c("claims", "gross"))
   expect_equal(nrow(cov), 12L)
   basis <- cov[cov$variant == "baseline", , drop = FALSE]
   expect_true(all(basis$delta_crps_mean == 0))
   expect_equal(res$ranking$variant,
                res$ranking$variant[order(res$ranking$rank)])
   expect_true(all(c("coverage_error", "pit_error", "score", "mean_crps",
                     "rank") %in% names(res$ranking)))
   expect_true(res$recommended_variant %in% names(res$variants))
   expect_equal(nrow(res$pool_summary), 6L)
   expect_true(all(c("ibnr_groups", "pretail_groups", "tail_groups",
                     "side_adaptive_threshold_max", "eb_pooling",
                     "eb_cells", "eb_ibnr_between_sd_log") %in%
                      names(res$pool_summary)))
   expect_true(res$pool_summary$eb_pooling[res$pool_summary$variant == "eb"])
   expect_true(is.data.frame(res$pool_groups$eb$eb$cells))
   expect_true(is.data.frame(res$pool_groups$eb$eb$groups))
   expect_true(is.data.frame(res$pool_groups$eb$eb$ibnr_scale))
   expect_equal(names(res$pool_groups), names(res$variants))
   mixed <- res$pool_groups$mixed_adaptive_ibnr_cap
   expect_equal(mixed$side$min_pool_size, 5L)
   expect_null(mixed$side$adaptive_thresholds)
   expect_true(all(mixed$ibnr$adaptive_thresholds$threshold <= 10L))
   mixed_side <- res$pool_groups$mixed_adaptive_side_cap
   expect_null(mixed_side$ibnr$adaptive_thresholds)
   expect_true(all(mixed_side$side$adaptive_thresholds$pretail$threshold <=
                      10L))
   expect_true(all(mixed_side$side$adaptive_thresholds$tail$threshold <=
                      10L))
   expect_true(is.data.frame(res$coverage_detail$baseline$known_claims$claims))
   expect_match(res$note, "Defaults")

   expect_error(sicr_pool_threshold_calibration(
      base, variants = list(baseline = list())
   ), "reserviert")
   expect_error(sicr_pool_threshold_calibration(
      base, variants = list(x = list(unbekannt = 1))
   ), "Unbekannte")
   expect_error(sicr_pool_threshold_calibration(
      base, variants = list(x = list(eb_pooling = TRUE, min_pool_size = 2L))
   ), "kombinierbar")
   expect_error(sicr_pool_threshold_calibration(
      base, variants = list(x = list(eb_pooling = list(foo = 1)))
   ), "Unbekannte")
   expect_error(sicr_pool_threshold_calibration(
      base, variants = varianten, views = "foo", n = 1L
   ), "views")
   expect_error(sicr_pool_threshold_calibration(
      base, variants = varianten, valuation_year = 2023L, n = 1L
   ), "last_orig_year")
   expect_error(sicr_pool_threshold_calibration(
      base, variants = varianten, n = 0L
   ), "mindestens 1")
})

test_that("M4: Kalibrierung prueft IBNR-Zellen im vollen Beispiel", {
   base <- list(
      claims_data = claims_data_xmpl,
      historic_indices = historic_indices_xmpl,
      first_orig_year = 1989L,
      last_orig_year = 2023L,
      threshold = 400000,
      expected_year_of_growing_large = 3,
      reserve_classes = c(1, 200001, 400001, 700001, 1400001),
      pool_of_annuities = pool_of_annuities_xmpl,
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
      active_annuities = active_annuities_xmpl,
      age_shift = age_shift_xmpl,
      mortality = mortality_xmpl,
      reinsurance = reinsurance_xmpl
   )
   res <- sicr_pool_threshold_calibration(
      base,
      variants = list(adaptive = list(adaptive_target_rel_se = 0.5,
                                      adaptive_pretail_tail_target_rel_se = 0.5)),
      n = 1L, seed = 12345L, valuation_year = 2022L, views = "gross"
   )
   expect_equal(sort(unique(res$coverage$scope)), c("ibnr", "known_claims"))
   expect_true(is.data.frame(res$cohort_cells))
   expect_gt(nrow(res$cohort_cells), 0L)
   ibnr <- res$coverage[res$coverage$scope == "ibnr", , drop = FALSE]
   expect_equal(nrow(ibnr), 2L)
   expect_equal(unique(ibnr$n_cells), nrow(res$cohort_cells))
   expect_equal(unique(ibnr$view), "gross")
   expect_true(is.data.frame(res$coverage_detail$baseline$ibnr$gross))
   expect_true(all(c("ibnr_groups", "ibnr_adaptive_threshold_max") %in%
                      names(res$pool_summary)))
   expect_gt(res$pool_summary$ibnr_adaptive_threshold_max[
      res$pool_summary$variant == "adaptive"
   ], 0)
})
