library(testthat)
library(sicr)

source(file.path(Sys.getenv("AKTUAR_ROOT", "../.."), "methode", "M6.R"))

baue_m6_fixture <- function(ueberdispersiert = FALSE) {
   first_orig_year <- 2015L
   last_orig_year <- 2024L
   years <- 2018:2024
   exposure <- data.frame(Origin_year = first_orig_year:last_orig_year,
                          Exposure = rep(1000, 10))
   dev_zahlen <- c(`2` = 14L, `3` = 7L, `4` = 7L)
   zeilen <- list()
   id <- 0L
   for (d in 2:4) {
      origins <- (first_orig_year:last_orig_year)[
         ((first_orig_year:last_orig_year) + d - 1L) %in% years
      ]
      total <- dev_zahlen[[as.character(d)]]
      if (ueberdispersiert) {
         obs <- c(total, rep(0L, length(origins) - 1L))
      } else {
         obs <- rep(total %/% length(origins), length(origins))
         rest <- total %% length(origins)
         if (rest > 0L) obs[seq_len(rest)] <- obs[seq_len(rest)] + 1L
      }
      for (j in seq_along(origins)) {
         for (k in seq_len(obs[j])) {
            id <- id + 1L
            zeilen[[length(zeilen) + 1L]] <- data.frame(
               Claim_id = paste0("C", id),
               Origin_year = as.integer(origins[j]),
               Large_since = as.integer(origins[j] + d - 1L),
               Dev_year_of_growing_large = as.integer(d),
               Cl_reserve = 100,
               stringsAsFactors = FALSE
            )
         }
      }
   }
   list(lcl = do.call(rbind, zeilen), exposure = exposure,
        first_orig_year = first_orig_year, last_orig_year = last_orig_year,
        years_for_ibnr_pools = years)
}

test_that("M6: ibnr_count_model() baut Zaehlmodell und prueft Ueberdispersion", {
   fx <- baue_m6_fixture(FALSE)
   m <- ibnr_count_model(fx$lcl, fx$first_orig_year, fx$last_orig_year,
                         exposure = fx$exposure,
                         years_for_ibnr_pools = fx$years_for_ibnr_pools)
   expect_s3_class(m, "m6_ibnr_count_model")
   expect_equal(names(m),
                c("additive_model", "expected", "deterministic",
                  "deterministic_claims", "exposure", "first_orig_year",
                  "last_orig_year", "years_for_ibnr_pools", "overdispersion",
                  "bootstrap", "alpha_method", "cell_pooling",
                  "cell_pool_width", "method_requested", "method",
                  "method_reason", "alpha", "size", "expected_total",
                  "deterministic_total", "rounding_difference"))
   expect_equal(m$bootstrap$n_cells, 21L)
   expect_equal(m$bootstrap$n_dev_years, 3L)
   expect_equal(m$bootstrap$ratio_mean, 1)
   expect_equal(m$bootstrap$ratio_sd, 0)
   expect_length(m$bootstrap$ratios, 21L)
   expect_length(m$bootstrap$weights, 21L)
   expect_equal(m$bootstrap$weights, m$bootstrap$cells$Expected)
   expect_equal(m$bootstrap$missing_dev_years, integer(0))
   add <- sicr::get_additive_ibnr_model(fx$lcl, fx$first_orig_year,
                                        fx$last_orig_year, fx$exposure,
                                        fx$years_for_ibnr_pools)
   expect_equal(m$expected, sicr::get_expected_ibnr_numbers(add, fx$exposure))
   expect_equal(m$deterministic,
                sicr::round_expected_ibnr_numbers(m$expected))
   expect_equal(m$deterministic_claims,
                sicr::ibnr_transform2dataframe(m$deterministic))
   expect_equal(m$expected_total, 7)
   expect_equal(m$deterministic_total, 7)
   expect_equal(m$rounding_difference, 0)
   expect_equal(m$overdispersion$n_cells_positive, 21L)
   expect_equal(m$overdispersion$df, 18L)
   expect_equal(m$overdispersion$dispersion, 0)
   expect_equal(m$overdispersion$p_value, 1)
   expect_false(m$overdispersion$overdispersed)
   expect_equal(m$overdispersion$alpha, 0)
   expect_equal(m$method, "poisson")
   expect_equal(m$method_requested, "auto")

   # Reihenfolge der Exposure darf das Ergebnis nicht aendern (C-F03).
   shuffled <- fx$exposure[rev(seq_len(nrow(fx$exposure))), , drop = FALSE]
   ms <- ibnr_count_model(fx$lcl, fx$first_orig_year, fx$last_orig_year,
                          exposure = shuffled,
                          years_for_ibnr_pools = fx$years_for_ibnr_pools)
   expect_equal(ms$expected, m$expected)
   expect_equal(ms$deterministic, m$deterministic)

   mdet <- ibnr_count_model(fx$lcl, fx$first_orig_year, fx$last_orig_year,
                            exposure = fx$exposure,
                            years_for_ibnr_pools = fx$years_for_ibnr_pools,
                            method = "deterministic")
   expect_equal(mdet$method, "deterministic")
   expect_equal(mdet$deterministic_claims,
                sicr::ibnr_transform2dataframe(mdet$deterministic))

   fxo <- baue_m6_fixture(TRUE)
   mo <- ibnr_count_model(fxo$lcl, fxo$first_orig_year, fxo$last_orig_year,
                          exposure = fxo$exposure,
                          years_for_ibnr_pools = fxo$years_for_ibnr_pools)
   expect_true(mo$overdispersion$overdispersed)
   expect_gt(mo$overdispersion$dispersion, 1)
   expect_lt(mo$overdispersion$p_value, 0.05)
   expect_gt(mo$overdispersion$alpha, 0)
   expect_equal(mo$overdispersion$size, 1 / mo$overdispersion$alpha)
   expect_equal(mo$method, "negbin")
   expect_equal(mo$method_reason, "signifikante Ueberdispersion")
   mo_p <- ibnr_count_model(fxo$lcl, fxo$first_orig_year,
                            fxo$last_orig_year, exposure = fxo$exposure,
                            years_for_ibnr_pools = fxo$years_for_ibnr_pools,
                            method = "poisson")
   expect_equal(mo_p$method, "poisson")

   expect_error(ibnr_count_model(list(), 2015L, 2024L), "data.frame")
   expect_error(ibnr_count_model(fx$lcl[, c("Claim_id", "Origin_year")],
                                 2015L, 2024L), "fehlt")
   expect_error(ibnr_count_model(fx$lcl, 2024L, 2015L), "last_orig_year")
   expect_error(ibnr_count_model(fx$lcl, 2015L, 2024L,
                                 method = "foo"), "arg")
   expect_error(ibnr_count_model(fx$lcl, 2015L, 2024L,
                                 exposure = fx$exposure[-1, ]), "Anfalljahr")
   dup <- rbind(fx$exposure, fx$exposure[1, ])
   expect_error(ibnr_count_model(fx$lcl, 2015L, 2024L,
                                 exposure = dup), "doppelte")
   falsch <- fx$exposure
   falsch$Exposure[1] <- -1
   expect_error(ibnr_count_model(fx$lcl, 2015L, 2024L,
                                 exposure = falsch), "nichtnegativ")
   expect_error(ibnr_count_model(fx$lcl, 2015L, 2024L,
                                 dispersion_alpha = 1), "dispersion_alpha")
   expect_error(ibnr_count_model(fx$lcl, 2015L, 2024L,
                                 method = "negbin"), "alpha")

   # Zu wenige historische Zellen: "auto" schrumpft auf deterministisch.
   knapp <- data.frame(
      Claim_id = "K1", Origin_year = 2023L, Large_since = 2024L,
      Dev_year_of_growing_large = 2L, Cl_reserve = 100,
      stringsAsFactors = FALSE
   )
   exp_knapp <- data.frame(Origin_year = 2020:2024,
                           Exposure = rep(1000, 5))
   mk <- ibnr_count_model(knapp, 2020L, 2024L, exposure = exp_knapp,
                          years_for_ibnr_pools = 2024L)
   expect_equal(mk$overdispersion$df, 0L)
   expect_true(is.na(mk$overdispersion$dispersion))
   expect_equal(mk$method, "deterministic")
})

test_that("M6: draw_ibnr_counts() zieht reproduzierbar und mittelwertstabil", {
   fx <- baue_m6_fixture(FALSE)
   m <- ibnr_count_model(fx$lcl, fx$first_orig_year, fx$last_orig_year,
                         exposure = fx$exposure,
                         years_for_ibnr_pools = fx$years_for_ibnr_pools)
   d1 <- draw_ibnr_counts(m, n = 5L, seed = 42L, method = "poisson")
   expect_equal(dim(d1), c(nrow(m$expected), ncol(m$expected), 5L))
   expect_equal(dimnames(d1)[[1]], rownames(m$expected))
   expect_equal(dimnames(d1)[[2]], colnames(m$expected))
   expect_equal(attr(d1, "method"), "poisson")
   expect_equal(attr(d1, "seed_range"), c(42L, 46L))
   for (i in seq_len(5L)) {
      expect_true(all(d1[, , i][m$expected == 0] == 0))
   }
   expect_equal(d1, draw_ibnr_counts(m, n = 5L, seed = 42L,
                                     method = "poisson"))
   expect_false(isTRUE(all.equal(
      unname(d1[, , 1]),
      unname(draw_ibnr_counts(m, n = 1L, seed = 43L,
                              method = "poisson")[, , 1])
   )))

   dd <- draw_ibnr_counts(m, n = 3L, seed = 1L, method = "deterministic")
   for (i in seq_len(3L)) expect_equal(dd[, , i], m$deterministic)

   set.seed(99)
   vorher <- .Random.seed
   invisible(draw_ibnr_counts(m, n = 2L, seed = 7L, method = "poisson"))
   expect_identical(.Random.seed, vorher)

   dp <- draw_ibnr_counts(m, n = 5000L, seed = 123L, method = "poisson")
   totals <- apply(dp, 3L, sum)
   expect_lt(abs(mean(totals) - m$deterministic_total), 0.25)
   expect_lt(abs(mean(totals) - m$expected_total), 0.25)

   fxo <- baue_m6_fixture(TRUE)
   mo <- ibnr_count_model(fxo$lcl, fxo$first_orig_year, fxo$last_orig_year,
                          exposure = fxo$exposure,
                          years_for_ibnr_pools = fxo$years_for_ibnr_pools)
   dn <- draw_ibnr_counts(mo, n = 2000L, seed = 123L, method = "negbin")
   dpo <- draw_ibnr_counts(mo, n = 2000L, seed = 123L, method = "poisson")
   expect_gt(stats::var(apply(dn, 3L, sum)),
             stats::var(apply(dpo, 3L, sum)))
   expect_lt(abs(mean(apply(dn, 3L, sum)) - mo$expected_total), 1)
   expect_equal(draw_ibnr_counts(mo, n = 5L, seed = 9L),
                draw_ibnr_counts(mo, n = 5L, seed = 9L, method = "negbin"))

   expect_error(draw_ibnr_counts(list()), "ibnr_count_model")
   expect_error(draw_ibnr_counts(m, n = 0L), "n")
   expect_error(draw_ibnr_counts(m, seed = NA_real_), "seed")
   expect_error(draw_ibnr_counts(m, method = "foo"), "method")
   expect_error(draw_ibnr_counts(m, method = "negbin"), "alpha")
})

test_that("M6: alpha-MLE und Zellbuendelung sind optionale Varianten", {
   fx <- baue_m6_fixture(FALSE)
   m <- ibnr_count_model(fx$lcl, fx$first_orig_year, fx$last_orig_year,
                         exposure = fx$exposure,
                         years_for_ibnr_pools = fx$years_for_ibnr_pools)
   expect_equal(m$overdispersion$alpha_method, "moments")
   expect_equal(m$overdispersion$cell_pooling, "none")
   expect_equal(m$cell_pool_width, 1L)
   expect_equal(m$overdispersion$cell_pool_width, 1L)
   expect_equal(m$overdispersion$n_estimation_cells, 21L)
   raw <- m$overdispersion$estimation_cells
   expect_equal(raw, m$overdispersion$cells[
      m$overdispersion$cells$Expected > 0, , drop = FALSE
   ])
   expect_equal(m$overdispersion$alpha_moments, 0)
   expect_equal(m$overdispersion$alpha_mle, 0)
   expect_equal(m$overdispersion$loglik_mle,
                m$overdispersion$loglik_poisson)

   fxo <- baue_m6_fixture(TRUE)
   mom <- ibnr_count_model(fxo$lcl, fxo$first_orig_year, fxo$last_orig_year,
                           exposure = fxo$exposure,
                           years_for_ibnr_pools = fxo$years_for_ibnr_pools)
   mle <- ibnr_count_model(fxo$lcl, fxo$first_orig_year, fxo$last_orig_year,
                           exposure = fxo$exposure,
                           years_for_ibnr_pools = fxo$years_for_ibnr_pools,
                           alpha_method = "mle")
   expect_equal(mle$alpha_method, "mle")
   expect_equal(mle$overdispersion$alpha_method, "mle")
   expect_equal(mle$overdispersion$alpha,
                mle$overdispersion$alpha_mle)
   expect_equal(mle$overdispersion$alpha_raw,
                mle$overdispersion$alpha_mle)
   expect_gt(mle$overdispersion$alpha, 0)
   expect_equal(mle$overdispersion$size,
                1 / mle$overdispersion$alpha)
   expect_equal(mle$overdispersion$alpha_moments,
                mom$overdispersion$alpha)
   loglik <- function(alpha, y, mu) {
      sum(stats::dnbinom(y, size = 1 / alpha, mu = mu, log = TRUE))
   }
   est <- mom$overdispersion$estimation_cells
   expect_gte(loglik(mle$overdispersion$alpha, est$Observed, est$Expected),
              loglik(mom$overdispersion$alpha, est$Observed, est$Expected))
   expect_equal(mle$overdispersion$loglik_mle,
                loglik(mle$overdispersion$alpha, est$Observed,
                       est$Expected))
   expect_equal(mle$method, "negbin")
   expect_gt(stats::var(apply(draw_ibnr_counts(mle, n = 500L, seed = 7L),
                              3L, sum)),
             stats::var(apply(draw_ibnr_counts(mom, n = 500L, seed = 7L),
                              3L, sum)))

   poolfx <- ibnr_count_model(
      fxo$lcl, fxo$first_orig_year, fxo$last_orig_year,
      exposure = fxo$exposure,
      years_for_ibnr_pools = fxo$years_for_ibnr_pools,
      cell_pooling = "origin_cohort", cell_pool_width = 2L
   )
   expect_equal(poolfx$cell_pooling, "origin_cohort")
   expect_equal(poolfx$cell_pool_width, 2L)
   p <- poolfx$overdispersion
   expect_equal(p$cell_pooling, "origin_cohort")
   expect_equal(p$n_cells_positive, nrow(est))
   expect_lt(p$n_estimation_cells, nrow(est))
   expect_equal(p$n_estimation_cells, 12L)
   expect_equal(p$df, 9L)
   expect_true(all(p$estimation_cells$n_orig_cells <= 2L))
   expect_true(all(p$estimation_cells$Origin_year_end >=
                      p$estimation_cells$Origin_year))
   for (d in unique(est$Dev_year)) {
      erwartet <- est[est$Dev_year == d, ]
      gepoolt <- p$estimation_cells[p$estimation_cells$Dev_year == d, ]
      expect_equal(sum(gepoolt$Observed), sum(erwartet$Observed))
      expect_equal(sum(gepoolt$Expected), sum(erwartet$Expected))
   }
   expect_gt(p$dispersion, 0)
   expect_equal(poolfx$method, "negbin")

   # Sehr breite Buendelung fasst je Abwicklungsjahr alles zusammen:
   # df = 0, "auto" faellt auf deterministisch zurueck.
   grob <- ibnr_count_model(
      fxo$lcl, fxo$first_orig_year, fxo$last_orig_year,
      exposure = fxo$exposure,
      years_for_ibnr_pools = fxo$years_for_ibnr_pools,
      cell_pooling = "origin_cohort", cell_pool_width = 20L
   )
   expect_equal(grob$overdispersion$n_estimation_cells, 3L)
   expect_equal(grob$overdispersion$df, 0L)
   expect_true(is.na(grob$overdispersion$dispersion))
   expect_equal(grob$method, "deterministic")

   expect_error(ibnr_count_model(fx$lcl, fx$first_orig_year,
                                 fx$last_orig_year, alpha_method = "foo"),
                "arg")
   expect_error(ibnr_count_model(fx$lcl, fx$first_orig_year,
                                 fx$last_orig_year, cell_pooling = "foo"),
                "arg")
   expect_error(ibnr_count_model(fx$lcl, fx$first_orig_year,
                                 fx$last_orig_year, cell_pool_width = 0L),
                "cell_pool_width")
   expect_error(ibnr_count_model(fx$lcl, fx$first_orig_year,
                                 fx$last_orig_year, cell_pool_width = 1.5),
                "ganze Zahl")
})

test_that("M6: nichtparametrischer Bootstrap der Faktoren/Residuen als Alternative", {
   fx <- baue_m6_fixture(FALSE)
   m <- ibnr_count_model(fx$lcl, fx$first_orig_year, fx$last_orig_year,
                         exposure = fx$exposure,
                         years_for_ibnr_pools = fx$years_for_ibnr_pools,
                         method = "bootstrap")
   expect_equal(m$method, "bootstrap")
   expect_equal(m$method_reason, "explizit gewaehlt")
   expect_equal(m$bootstrap$n_cells, 21L)
   expect_equal(m$bootstrap$n_dev_years, 3L)
   expect_equal(m$bootstrap$ratio_mean, 1)
   expect_equal(m$bootstrap$ratio_sd, 0)
   expect_length(m$bootstrap$ratios, 21L)
   expect_length(m$bootstrap$weights, 21L)
   expect_equal(m$bootstrap$weights, m$bootstrap$cells$Expected)
   # Ohne Streuung der O/E-Verhaeltnisse schrumpft der Bootstrap auf die
   # Erwartung.
   db <- draw_ibnr_counts(m, n = 5L, seed = 42L)
   expect_equal(attr(db, "method"), "bootstrap")
   expect_equal(attr(db, "seed_range"), c(42L, 46L))
   for (i in seq_len(5L)) expect_equal(sum(db[, , i]), 7L)

   fxo <- baue_m6_fixture(TRUE)
   mo <- ibnr_count_model(fxo$lcl, fxo$first_orig_year, fxo$last_orig_year,
                          exposure = fxo$exposure,
                          years_for_ibnr_pools = fxo$years_for_ibnr_pools,
                          method = "bootstrap")
   expect_equal(mo$method, "bootstrap")
   expect_equal(mo$bootstrap$ratio_mean, 1)
   expect_gt(mo$bootstrap$ratio_sd, 0)
   for (d in unique(mo$bootstrap$cells$Dev_year)) {
      idx <- mo$bootstrap$cells$Dev_year == d
      expect_equal(
         sum(mo$bootstrap$weights[idx] * mo$bootstrap$ratios[idx]) /
            sum(mo$bootstrap$weights[idx]),
         1
      )
   }
   # Bei ungleicher Exposure unterscheidet sich das ungewichtete mittlere
   # O/E-Verhaeltnis von 1; die Expected-Gewichtung bleibt mittelwertstabil.
   fxa <- fxo
   fxa$exposure$Exposure <- seq(500, 1400, length.out = 10)
   ma <- ibnr_count_model(fxa$lcl, fxa$first_orig_year, fxa$last_orig_year,
                          exposure = fxa$exposure,
                          years_for_ibnr_pools = fxa$years_for_ibnr_pools,
                          method = "bootstrap")
   expect_equal(ma$bootstrap$ratio_mean, 1)
   expect_false(isTRUE(all.equal(mean(ma$bootstrap$ratios), 1)))
   da <- draw_ibnr_counts(ma, n = 5000L, seed = 123L)
   expect_lt(abs(mean(apply(da, 3L, sum)) - ma$expected_total), 0.5)

   d <- draw_ibnr_counts(mo, n = 5000L, seed = 123L)
   expect_equal(dim(d), c(nrow(mo$expected), ncol(mo$expected), 5000L))
   expect_equal(dimnames(d)[[1]], rownames(mo$expected))
   expect_equal(dimnames(d)[[2]], colnames(mo$expected))
   expect_true(all(d == floor(d)))
   expect_true(all(d >= 0L))
   expect_true(all(d[mo$expected == 0] == 0L))
   tot <- apply(d, 3L, sum)
   expect_lt(abs(mean(tot) - mo$expected_total), 0.5)
   expect_gt(stats::sd(tot), 5)
   expect_true(any(tot == 0L))
   expect_gt(max(tot), mo$expected_total)
   dpo <- draw_ibnr_counts(mo, n = 5000L, seed = 123L, method = "poisson")
   expect_gt(stats::var(tot), stats::var(apply(dpo, 3L, sum)))

   d2 <- draw_ibnr_counts(mo, n = 5L, seed = 9L)
   expect_equal(d2, draw_ibnr_counts(mo, n = 5L, seed = 9L,
                                     method = "bootstrap"))
   expect_gt(stats::sd(apply(d2, 3L, sum)), 0)
   set.seed(99)
   vorher <- .Random.seed
   invisible(draw_ibnr_counts(mo, n = 2L, seed = 7L))
   expect_identical(.Random.seed, vorher)

   # Auch aus einem Poisson-Modell heraus ist der Bootstrap waehlbar.
   mp <- ibnr_count_model(fxo$lcl, fxo$first_orig_year, fxo$last_orig_year,
                          exposure = fxo$exposure,
                          years_for_ibnr_pools = fxo$years_for_ibnr_pools,
                          method = "poisson")
   expect_equal(draw_ibnr_counts(mp, n = 2L, seed = 5L,
                                 method = "bootstrap"),
                draw_ibnr_counts(mo, n = 2L, seed = 5L,
                                 method = "bootstrap"))
   expect_error(draw_ibnr_counts(mo, n = 0L), "n")
   expect_error(draw_ibnr_counts(mo, seed = NA_real_), "seed")
   expect_error(draw_ibnr_counts(mo, method = "foo"), "method")

   # Ohne historische Zellen mit positiver Erwartung ist der Bootstrap
   # nicht schaetzbar.
   leer <- fx$lcl[0, , drop = FALSE]
   m0 <- ibnr_count_model(leer, fx$first_orig_year, fx$last_orig_year,
                          exposure = fx$exposure,
                          years_for_ibnr_pools = fx$years_for_ibnr_pools)
   expect_equal(m0$bootstrap$n_cells, 0L)
   expect_error(ibnr_count_model(leer, fx$first_orig_year,
                                 fx$last_orig_year,
                                 exposure = fx$exposure,
                                 years_for_ibnr_pools =
                                    fx$years_for_ibnr_pools,
                                 method = "bootstrap"),
                "bootstrap benoetigt")
   expect_error(draw_ibnr_counts(m0, method = "bootstrap"),
                "bootstrap benoetigt")
   # Ein Ziel-Abwicklungsjahr ohne positive historische Zelle wird nicht
   # stillschweigend mit der Erwartung aufgefuellt.
   mbad <- mo
   mbad$bootstrap$missing_dev_years <- 4L
   expect_error(draw_ibnr_counts(mbad, method = "bootstrap"),
                "fehlen historische Zellen")
   expect_error(.m6_check_bootstrap(list(n_cells = 1L,
                                         missing_dev_years = c(2L, 3L))),
                "2, 3")
})

baue_m6_base <- function() {
   list(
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
}

test_that("M6: sicr_count_layer_run() koppelt Seeds und entspricht sicr()", {
   base <- baue_m6_base()
   det <- sicr_count_layer_run(base, n = 2L, seed = 12345L,
                               count_method = "deterministic",
                               count_seed = 54321L)
   expect_equal(det$method, "deterministic")
   expect_equal(attr(det$counts, "method"), "deterministic")
   case <- sicr_scenario_build(base)
   lauf_direkt <- function(s) {
      sicr::sicr(
         n = 1L,
         large_claims_list = case$large_claims_list,
         first_orig_year = base$first_orig_year,
         last_orig_year = base$last_orig_year,
         pools = case$pools,
         indices = case$indices,
         history = case$history,
         exposure = base$exposure,
         years_for_ibnr_pools = base$years_for_ibnr_pools,
         active_annuities = base$active_annuities,
         age_shift = base$age_shift,
         mortality = base$mortality,
         reinsurance = base$reinsurance,
         seed = s,
         progress = FALSE,
         summary = FALSE
      )
   }
   direkt <- lauf_direkt(12345L)
   expect_equal(det$realisations$gross[1L],
                sum(direkt[, , "Gross_sum"]))
   expect_equal(det$realisations$ceded[1L],
                sum(direkt[, , "Reinsurance_sum"]))
   expect_equal(det$realisations$net[1L],
                sum(direkt[, , "Gross_sum"]) -
                   sum(direkt[, , "Reinsurance_sum"]))
   # Jede Realisation nutzt ihren eigenen Seed seed + i - 1.
   direkt2 <- lauf_direkt(12346L)
   expect_equal(det$realisations$gross[2L],
                sum(direkt2[, , "Gross_sum"]))
   expect_false(identical(det$realisations$gross[1L],
                          det$realisations$gross[2L]))
   expect_equal(det$seed_range, c(12345L, 12346L))
   expect_equal(det$realisations$seed, c(12345L, 12346L))
   prep <- sicr::prepare_ibnr(case$large_claims_list,
                              base$first_orig_year, base$last_orig_year,
                              exposure = base$exposure,
                              years_for_ibnr_pools =
                                 base$years_for_ibnr_pools)
   expect_equal(det$realisations$n_ibnr_claims,
                rep(NROW(prep[[1L]]), 2L))
   expect_equal(det$count_model$deterministic_claims, prep[[1L]])
   expect_true(all(c("gross_var", "gross_tvar", "ceded_var", "ceded_tvar",
                     "rv_share_var", "rv_share_tvar", "net_var", "net_tvar",
                     "ibnr_count_mean", "ibnr_count_var") %in%
                      names(det$metrics)))

   pois <- sicr_count_layer_run(base, n = 2L, seed = 12345L,
                                count_method = "poisson",
                                count_seed = 54321L)
   expect_equal(pois$method, "poisson")
   expect_equal(pois$realisations$seed, c(12345L, 12346L))
   expect_equal(pois$seed_range, c(12345L, 12346L))
   # Bekannte Schaeden und Rentenpfade bleiben bei gleichem Seed gekoppelt.
   expect_equal(pois$realisations$claim_payments,
                det$realisations$claim_payments)
   expect_equal(pois$realisations$active_annuities,
                det$realisations$active_annuities)
   expect_equal(pois$realisations$future_annuities,
                det$realisations$future_annuities)
   expect_equal(pois$realisations$known_gross,
                det$realisations$known_gross)
   expect_equal(pois$realisations$n_ibnr_claims,
                as.integer(apply(pois$counts, 3L, sum)))
   expect_false(identical(pois$counts, det$counts))
   expect_true(is.finite(pois$metrics$gross_tvar))
   expect_true(is.finite(pois$metrics$ceded_tvar))
   expect_true(is.finite(pois$metrics$rv_share_tvar))

   set.seed(77)
   vorher <- .Random.seed
   invisible(sicr_count_layer_run(base, n = 1L, seed = 12345L,
                                  count_method = "deterministic"))
   expect_identical(.Random.seed, vorher)

   variante <- sicr_count_layer_run(
      base, n = 1L, seed = 12345L, count_method = "poisson",
      count_seed = 54321L, alpha_method = "mle",
      cell_pooling = "origin_cohort", cell_pool_width = 2L
   )
   expect_equal(variante$alpha_method, "mle")
   expect_equal(variante$cell_pooling, "origin_cohort")
   expect_equal(variante$cell_pool_width, 2L)
   expect_equal(variante$count_model$overdispersion$alpha_method, "mle")
   expect_equal(variante$count_model$cell_pooling, "origin_cohort")
   expect_equal(variante$metrics$alpha_method, "mle")
   expect_equal(variante$metrics$cell_pooling, "origin_cohort")
   expect_equal(variante$metrics$cell_pool_width, 2L)

   boot <- sicr_count_layer_run(base, n = 2L, seed = 12345L,
                                count_method = "bootstrap",
                                count_seed = 54321L)
   expect_equal(boot$method, "bootstrap")
   expect_equal(attr(boot$counts, "method"), "bootstrap")
   expect_equal(boot$realisations$seed, c(12345L, 12346L))
   expect_equal(boot$realisations$claim_payments,
                det$realisations$claim_payments)
   expect_equal(boot$realisations$active_annuities,
                det$realisations$active_annuities)
   expect_equal(boot$realisations$future_annuities,
                det$realisations$future_annuities)
   expect_equal(boot$realisations$known_gross,
                det$realisations$known_gross)
   expect_equal(boot$realisations$n_ibnr_claims,
                as.integer(apply(boot$counts, 3L, sum)))
   expect_true(all(boot$counts == floor(boot$counts)))
   expect_true(all(boot$counts >= 0L))
   expect_true(is.finite(boot$metrics$gross_tvar))
   expect_true(is.finite(boot$metrics$ibnr_count_mean))
   expect_equal(boot$metrics$method, "bootstrap")
   expect_equal(boot$metrics$bootstrap_n_cells,
                boot$count_model$bootstrap$n_cells)
   expect_equal(boot$metrics$bootstrap_ratio_mean,
                boot$count_model$bootstrap$ratio_mean)
   expect_equal(boot$metrics$bootstrap_ratio_sd,
                boot$count_model$bootstrap$ratio_sd)

   expect_error(sicr_count_layer_run(base, n = 0L), "n")
   expect_error(sicr_count_layer_run(base, count_method = "foo"), "arg")
   expect_error(sicr_count_layer_run(base, alpha_method = "foo"), "arg")
   expect_error(sicr_count_layer_run(base, cell_pooling = "foo"), "arg")
   expect_error(sicr_count_layer_run(base, n = 1L, cell_pool_width = 0L),
                "cell_pool_width")
   expect_error(sicr_count_layer_run(base, overrides = list(foo = 1)),
                "Unbekannte")
})

test_that("M6: Kalibrierung speist Zaehlschicht in M3-Abdeckung ein", {
   base <- baue_m6_base()
   base$claims_data <- claims_data_xmpl
   base$pool_of_annuities <- pool_of_annuities_xmpl
   base$active_annuities <- active_annuities_xmpl

   # Direkte Kohortenausgabe aus sicr_count_layer_run() nur auf Wunsch.
   ohne <- sicr_count_layer_run(base, n = 1L, seed = 12345L,
                                count_method = "deterministic")
   expect_false("ibnr_cohorts" %in% names(ohne))
   mit <- sicr_count_layer_run(base, n = 1L, seed = 12345L,
                               count_method = "deterministic",
                               collect_year = 2024L)
   ic <- mit$ibnr_cohorts
   expect_equal(ic$year, 2024L)
   expect_true(all(c("cell_id", "Origin_year",
                     "Dev_year_of_growing_large", "Large_since",
                     "expected", "deterministic") %in% names(ic$cells)))
   expect_equal(dim(ic$series$count), c(nrow(ic$cells), 1L, 1L))
   expect_equal(dim(ic$series$gross), dim(ic$series$count))
   expect_equal(sum(ic$series$gross[, 1L, 1L]), 1075117, tolerance = 1)
   expect_equal(sum(ic$series$ceded[, 1L, 1L]), 215023.5, tolerance = 1)
   expect_equal(sum(ic$series$count[, 1L, 1L]), sum(ic$cells$deterministic))
   expect_error(sicr_count_layer_run(base, n = 1L,
                                     count_method = "deterministic",
                                     collect_year = 2023L),
                "Simulationszeitraum")

   set.seed(999)
   vorher <- .Random.seed
   res <- sicr_count_layer_calibration(
      base, valuation_year = 2022L, n = 2L, seed = 12345L,
      count_seed = 112345L
   )
   expect_identical(.Random.seed, vorher)

   expect_equal(res$valuation_year, 2022L)
   expect_equal(res$backtest_year, 2023L)
   expect_equal(res$n, 2L)
   expect_equal(res$seed_range, c(12345L, 12346L))
   expect_equal(res$count_seed, 112345L)
   expect_equal(res$methods, c("deterministic", "poisson", "bootstrap"))
   expect_equal(res$views, c("count", "gross"))
   expect_equal(res$auto_method, "poisson")
   expect_equal(res$count_model$overdispersion$alpha, 0)
   expect_match(res$note, "Keine Default-Aenderung")

   zellen <- res$cells
   expect_equal(sum(zellen$active), 15L)
   expect_equal(sum(zellen$actual_claims), 7)
   expect_equal(sum(zellen$actual_gross), 513877.3, tolerance = 1)
   expect_true(all(zellen$active ==
                      (zellen$expected > 0 | zellen$actual_claims > 0)))
   expect_equal(sum(zellen$deterministic[zellen$active]), 10)

   cov <- res$coverage
   expect_equal(names(cov),
                c("count_method", "view", "n_cells", "n_claims",
                  "coverage_50", "coverage_90", "coverage_95",
                  "pit_mean", "pit_sd", "crps_mean", "actual_total",
                  "sim_mean_total"))
   expect_equal(nrow(cov), 6L)
   expect_equal(unique(cov$count_method),
                c("deterministic", "poisson", "bootstrap"))
   expect_equal(unique(cov$view), c("count", "gross"))
   expect_true(all(cov$n_cells == 15L))
   expect_true(all(cov$n_claims == 15L))
   expect_true(all(cov$coverage_50 >= 0 & cov$coverage_50 <= 1))
   expect_true(all(cov$coverage_90 >= 0 & cov$coverage_90 <= 1))
   expect_true(all(cov$coverage_95 >= 0 & cov$coverage_95 <= 1))
   expect_true(all(cov$pit_mean >= 0 & cov$pit_mean <= 1))
   expect_true(all(cov$crps_mean >= 0))
   expect_true(all(cov$actual_total[cov$view == "count"] == 7))
   expect_true(all(cov$actual_total[cov$view == "gross"] ==
                      sum(res$actual$gross)))
   det_count <- cov[cov$count_method == "deterministic" &
                       cov$view == "count", , drop = FALSE]
   expect_equal(det_count$sim_mean_total, 10)
   expect_equal(det_count$actual_total, 7)

   det <- res$coverage_detail$deterministic$count
   expect_true(all(c("origin_year", "dev_year", "overall") %in% det$group))
   expect_equal(attr(det, "n_cells"), 15L)
   expect_equal(attr(det, "n_realisations"), 2L)
   expect_equal(attr(det, "levels"), c(0.5, 0.9, 0.95))

   # Die Zaehlschicht verändert die Abdeckung gegenueber deterministisch;
   # Poisson und Bootstrap liefern eigene Vergleichswerte.
   pois_count <- cov[cov$count_method == "poisson" &
                        cov$view == "count", , drop = FALSE]
   boot_gross <- cov[cov$count_method == "bootstrap" &
                        cov$view == "gross", , drop = FALSE]
   pois_gross <- cov[cov$count_method == "poisson" &
                        cov$view == "gross", , drop = FALSE]
   expect_false(isTRUE(all.equal(pois_count$coverage_50,
                                 det_count$coverage_50)))
   expect_false(isTRUE(all.equal(boot_gross$crps_mean,
                                 pois_gross$crps_mean)))

   expect_error(sicr_count_layer_calibration(base, methods = "foo"),
                "methods")
   expect_error(sicr_count_layer_calibration(base, views = "foo"),
                "views")
   expect_error(sicr_count_layer_calibration(base,
                                             groups = "reserve_class"),
                "groups")
   expect_error(sicr_count_layer_calibration(base, n = 0L), "n")
   expect_error(sicr_count_layer_calibration(base, valuation_year = 2023L),
                "last_orig_year")
   expect_error(sicr_count_layer_calibration(base, n = 1L,
                                             methods = "negbin"),
                "alpha")
})

test_that("M6: Kalibrierung nutzt negbin bei Ueberdispersion", {
   base <- baue_m6_base()
   base$claims_data <- claims_data_xmpl
   base$pool_of_annuities <- pool_of_annuities_xmpl
   base$active_annuities <- active_annuities_xmpl
   base_nb <- base
   base_nb$exposure$Exposure <- base_nb$exposure$Exposure *
      10^((seq_len(nrow(base_nb$exposure)) %% 5) - 2)

   res <- sicr_count_layer_calibration(
      base_nb, valuation_year = 2022L, n = 2L, seed = 123L,
      methods = c("poisson", "negbin")
   )
   expect_equal(res$methods, c("poisson", "negbin"))
   expect_equal(res$auto_method, "negbin")
   expect_true(res$count_model$overdispersion$overdispersed)
   expect_gt(res$count_model$overdispersion$alpha, 0)
   expect_equal(nrow(res$coverage), 4L)
   expect_equal(unique(res$coverage$count_method), c("poisson", "negbin"))
   expect_equal(sum(res$cells$active), 15L)
   expect_equal(sum(res$cells$actual_claims), 7)
   pois <- res$coverage[res$coverage$count_method == "poisson" &
                           res$coverage$view == "count", , drop = FALSE]
   nb <- res$coverage[res$coverage$count_method == "negbin" &
                         res$coverage$view == "count", , drop = FALSE]
   expect_false(isTRUE(all.equal(pois$crps_mean, nb$crps_mean)))

   # Default-Methoden nehmen negbin nur bei vorhandener Ueberdispersion auf.
   klein <- baue_m6_base()
   klein_nb <- klein
   klein_nb$exposure$Exposure <- klein_nb$exposure$Exposure *
      10^((seq_len(nrow(klein_nb$exposure)) %% 5) - 2)
   res_def <- sicr_count_layer_calibration(klein_nb, valuation_year = 2022L,
                                           n = 1L, seed = 123L)
   expect_equal(res_def$methods,
                c("deterministic", "poisson", "negbin", "bootstrap"))
   expect_equal(res_def$auto_method, "negbin")
   expect_true("negbin" %in% res_def$coverage$count_method)
})

test_that("M6: Kalibrierungsdiagnose vergleicht Varianten mit M3-Abdeckung", {
   base <- baue_m6_base()
   base$claims_data <- claims_data_xmpl
   base$pool_of_annuities <- pool_of_annuities_xmpl
   base$active_annuities <- active_annuities_xmpl
   varianten <- list(
      baseline = list(alpha_method = "moments", cell_pooling = "none",
                      cell_pool_width = 1L, dispersion_alpha = 0.05),
      mle = list(alpha_method = "mle", cell_pooling = "none",
                 cell_pool_width = 1L, dispersion_alpha = 0.05),
      pooled = list(alpha_method = "moments",
                    cell_pooling = "origin_cohort",
                    cell_pool_width = 2L, dispersion_alpha = 0.10)
   )
   set.seed(999)
   vorher <- .Random.seed
   res <- sicr_count_calibration_diagnostic(
      base, valuation_year = 2022L, n = 1L, seed = 12345L,
      count_seed = 112345L, variants = varianten,
      data_origin = "example", portfolio_label = "Testbestand"
   )
   expect_identical(.Random.seed, vorher)
   expect_equal(res$data_origin, "example")
   expect_equal(res$portfolio_label, "Testbestand")
   expect_equal(res$valuation_year, 2022L)
   expect_equal(res$backtest_year, 2023L)
   expect_equal(res$seed_range, c(12345L, 12345L))
   expect_equal(res$count_seed, 112345L)
   expect_equal(res$metadata$data_origin, "example")
   expect_equal(res$metadata$portfolio_label, "Testbestand")
   expect_equal(res$metadata$default_changed, FALSE)
   expect_equal(res$metadata$calibration_status, "illustrativ")
   expect_equal(res$metadata$n_variants, 3L)
   expect_equal(res$metadata$variants, names(varianten))
   expect_equal(names(res$coverage_detail), names(varianten))

   expect_equal(res$ranking$variant, c("baseline", "mle", "pooled"))
   expect_equal(res$ranking$rank, 1:3)
   expect_true(all(c("coverage_error", "pit_error", "score", "mean_crps",
                     "delta_score_vs_baseline", "improves_baseline") %in%
                      names(res$ranking)))
   expect_true(all(is.finite(res$ranking$score)))
   expect_equal(
      res$ranking$delta_score_vs_baseline[
         res$ranking$variant == "baseline"
      ],
      0
   )
   expect_true(all(c("variant", "count_method", "view", "score", "rank",
                     "delta_score_vs_baseline_method") %in%
                      names(res$ranking_method)))
   expect_equal(unique(res$coverage$variant), names(varianten))
   expect_true(all(c("deterministic", "poisson", "bootstrap") %in%
                      unique(res$coverage$count_method)))
   expect_true(all(c("count", "gross") %in% unique(res$coverage$view)))
   expect_true(all(c("coverage_50", "coverage_90", "coverage_95",
                     "pit_mean", "crps_mean") %in% names(res$coverage)))
   expect_equal(unique(res$models$cell_pool_width[
      res$models$variant == "pooled"
   ]), 2L)
   expect_equal(unique(res$models$cell_pooling[
      res$models$variant == "pooled"
   ]), "origin_cohort")
   expect_equal(unique(res$models$dispersion_alpha[
      res$models$variant == "pooled"
   ]), 0.10)
   expect_equal(unique(res$models$alpha_method[
      res$models$variant == "mle"
   ]), "mle")
   expect_true(all(res$models$n_estimation_cells[
      res$models$variant == "pooled"
   ] < res$models$n_estimation_cells[
      res$models$variant == "baseline"
   ]))

   expect_equal(res$topic_evidence$topic,
                c("overdispersion_check", "cell_pooling", "alpha_estimator",
                  "count_layer_method"))
   expect_equal(res$topic_evidence$n_variants[
      res$topic_evidence$topic == "cell_pooling"
   ], 1L)
   expect_equal(res$topic_evidence$best_variant[
      res$topic_evidence$topic == "alpha_estimator"
   ], "mle")
   expect_equal(res$topic_evidence$best_variant[
      res$topic_evidence$topic == "overdispersion_check"
   ], "pooled")
   expect_true(res$topic_evidence$best_method[
      res$topic_evidence$topic == "count_layer_method"
   ] %in% c("deterministic", "poisson", "bootstrap"))
   expect_equal(nrow(res$recommendation), 4L)
   expect_true(all(res$recommendation$default_change == FALSE))
   expect_true(all(res$recommendation$decision_status ==
                      "owner_decision_required"))
   expect_true(all(res$recommendation$calibration_status == "illustrativ"))
   expect_equal(nrow(res$decision_template), 12L)
   expect_equal(res$decision_template$option, rep(c("A", "B", "C"), 4L))
   expect_true(all(res$decision_template$recommended[
      res$decision_template$option == "A"
   ]))
   expect_false(any(res$decision_template$default_change[
      res$decision_template$option != "C"
   ]))
   expect_true(all(res$decision_template$default_change[
      res$decision_template$option == "C"
   ]))
   expect_true(all(res$decision_template$requires_real_validation[
      res$decision_template$option != "A"
   ]))
   expect_true(all(res$decision_template$status ==
                      "owner_decision_required"))
   expect_length(res$limitations, 3L)
   expect_match(res$limitations[1L], "illustrativ")
   expect_match(res$limitations[2L], "synthetischen")
   expect_match(res$limitations[3L], "Bootstrap")
   expect_equal(length(res$calibrations), 3L)

   res_real <- sicr_count_calibration_diagnostic(
      base, valuation_year = 2022L, n = 1L, seed = 12345L,
      count_seed = 112345L, variants = varianten["baseline"],
      data_origin = "real", portfolio_label = "Test-Real"
   )
   expect_equal(res_real$metadata$calibration_status,
                "diagnose_realbestand")
   expect_match(res_real$limitations[1L], "Realbestand")

   expect_error(sicr_count_calibration_diagnostic(base, n = 1L),
                "data_origin")
   expect_error(sicr_count_calibration_diagnostic(base, n = 1L,
                                                  data_origin = "foo"),
                "data_origin")
   expect_error(sicr_count_calibration_diagnostic(base, n = 1L,
                                                  data_origin = "example",
                                                  portfolio_label = ""),
                "portfolio_label")
   expect_error(sicr_count_calibration_diagnostic(base, n = 1L,
                                                  data_origin = "example",
                                                  variants = list()),
                "variants")
   expect_error(sicr_count_calibration_diagnostic(
      base, n = 1L, data_origin = "example", variants = list(a = 1)
   ), "Liste")
   expect_error(sicr_count_calibration_diagnostic(
      base, n = 1L, data_origin = "example",
      variants = list(a = list(foo = 1))
   ), "Unbekannte")
   expect_error(sicr_count_calibration_diagnostic(
      base, n = 1L, data_origin = "example",
      variants = list(a = list(alpha_method = "foo"))
   ), "alpha_method")
   expect_error(sicr_count_calibration_diagnostic(
      base, n = 1L, data_origin = "example",
      variants = list(a = list(cell_pooling = "foo"))
   ), "cell_pooling")
   expect_error(sicr_count_calibration_diagnostic(
      base, n = 1L, data_origin = "example",
      variants = list(a = list(cell_pool_width = 0L))
   ), "cell_pool_width")
   expect_error(sicr_count_calibration_diagnostic(
      base, n = 1L, data_origin = "example",
      variants = list(a = list(dispersion_alpha = 1))
   ), "dispersion_alpha")
   expect_error(sicr_count_calibration_diagnostic(
      base, n = 1L, data_origin = "example",
      variants = list(list(alpha_method = "moments"))
   ), "Namen")
})

test_that("M6: synthetische Kalibrierung prueft Groesse, Power, alpha und M3", {
   set.seed(999)
   vorher <- .Random.seed
   syn <- sicr_m6_synthetic_calibration(
      alpha_values = c(0, 0.2), n_sim = 20L, n_orig = 5L, n_dev = 3L,
      dispersion_levels = c(0.05, 0.20), cell_pool_widths = c(1L, 2L),
      alpha_methods = c("moments", "mle"), n_predict = 30L, seed = 12345L
   )
   expect_identical(.Random.seed, vorher)
   expect_equal(syn$metadata$data_origin, "synthetic")
   expect_equal(syn$metadata$default_changed, FALSE)
   expect_equal(syn$metadata$calibration_status, "illustrativ")
   expect_equal(syn$metadata$n_sim, 20L)
   expect_equal(syn$metadata$n_cells, 15L)
   expect_equal(syn$metadata$n_predict, 30L)
   expect_equal(syn$metadata$seed, 12345L)
   expect_match(syn$metadata$note, "Keine Kalibrierung auf Realbestaenden")

   od <- syn$overdispersion
   expect_equal(nrow(od), 8L)
   expect_true(all(c("alpha_true", "truth", "cell_pooling",
                     "cell_pool_width", "dispersion_level", "type",
                     "n_sim", "n_estimation_cells", "dispersion_mean",
                     "dispersion_sd", "p_value_mean", "n_rejected",
                     "rejection_rate") %in% names(od)))
   expect_equal(unique(od$truth), c("poisson", "nb2"))
   expect_equal(unique(od$type), c("size", "power"))
   expect_true(all(od$rejection_rate >= 0 & od$rejection_rate <= 1))
   expect_true(all(od$n_sim == 20L))
   expect_equal(od$n_estimation_cells[od$cell_pool_width == 1L][1L], 15L)
   expect_lt(od$n_estimation_cells[od$cell_pool_width == 2L][1L], 15L)
   size05 <- od[od$alpha_true == 0 & od$dispersion_level == 0.05, ]
   power05 <- od[od$alpha_true == 0.2 & od$dispersion_level == 0.05, ]
   expect_true(all(size05$rejection_rate <= 0.30))
   expect_true(all(power05$rejection_rate >= 0.80))
   expect_true(all(power05$rejection_rate > size05$rejection_rate))
   size20 <- od[od$alpha_true == 0 & od$dispersion_level == 0.20, ]
   expect_true(all(size20$rejection_rate <= 0.60))
   expect_true(all(size20$rejection_rate >= size05$rejection_rate))

   al <- syn$alpha_estimates
   expect_equal(nrow(al), 8L)
   expect_true(all(c("alpha_raw_mean", "alpha_raw_bias", "alpha_raw_rmse",
                     "alpha_mean", "alpha_sd", "alpha_bias", "alpha_rmse",
                     "zero_share") %in% names(al)))
   expect_true(all(al$alpha_mean >= 0))
   expect_true(all(al$alpha_rmse >= 0))
   expect_true(all(al$zero_share >= 0 & al$zero_share <= 1))
   a0 <- al[al$alpha_true == 0, ]
   expect_true(all(a0$alpha_mean < 0.05))
   a2 <- al[al$alpha_true == 0.2, ]
   expect_true(all(a2$alpha_mean > 0))
   expect_true(all(a2$alpha_rmse < 0.5))
   mom <- a2[a2$cell_pool_width == 1L & a2$alpha_method == "moments", ]
   mle <- a2[a2$cell_pool_width == 1L & a2$alpha_method == "mle", ]
   expect_equal(mom$alpha_method, "moments")
   expect_equal(mle$alpha_method, "mle")
   expect_true(is.finite(mom$alpha_bias) && is.finite(mle$alpha_bias))
   expect_false(isTRUE(all.equal(mom$alpha_bias, mle$alpha_bias)))
   expect_lt(mle$alpha_rmse, mom$alpha_rmse)
   expect_true(all(a2$alpha_rmse[a2$cell_pool_width == 2L] >
                      mom$alpha_rmse))

   m3 <- syn$m3_coverage
   expect_equal(nrow(m3), 10L)
   expect_true(all(c("alpha_true", "model", "alpha_method", "cell_pooling",
                     "cell_pool_width", "n_sim", "n_cells_per_sim",
                     "n_predict", "alpha_hat_mean", "coverage_50",
                     "coverage_90", "coverage_95", "pit_mean", "pit_sd",
                     "crps_mean") %in% names(m3)))
   expect_true(all(m3$coverage_50 >= 0 & m3$coverage_50 <= 1))
   expect_true(all(m3$coverage_95 >= 0 & m3$coverage_95 <= 1))
   expect_true(all(m3$pit_mean >= 0 & m3$pit_mean <= 1))
   expect_true(all(m3$crps_mean >= 0))
   expect_equal(sum(m3$model == "poisson"), 2L)
   expect_equal(sum(m3$model == "negbin"), 8L)
   nb_truth <- m3[m3$alpha_true == 0.2, ]
   pois_cov <- nb_truth$coverage_95[nb_truth$model == "poisson"]
   nb_base <- nb_truth$coverage_95[
      nb_truth$model == "negbin" & nb_truth$alpha_method == "moments" &
         nb_truth$cell_pool_width == 1L
   ]
   nb_base_crps <- nb_truth$crps_mean[
      nb_truth$model == "negbin" & nb_truth$alpha_method == "moments" &
         nb_truth$cell_pool_width == 1L
   ]
   expect_lt(pois_cov, nb_base)
   expect_gt(nb_truth$crps_mean[nb_truth$model == "poisson"],
             nb_base_crps)
   expect_lt(
      nb_truth$alpha_hat_mean[
         nb_truth$model == "negbin" &
            nb_truth$alpha_method == "moments" &
            nb_truth$cell_pool_width == 2L
      ],
      nb_truth$alpha_hat_mean[
         nb_truth$model == "negbin" &
            nb_truth$alpha_method == "moments" &
            nb_truth$cell_pool_width == 1L
      ]
   )

   syn2 <- sicr_m6_synthetic_calibration(
      alpha_values = c(0, 0.2), n_sim = 20L, n_orig = 5L, n_dev = 3L,
      dispersion_levels = c(0.05, 0.20), cell_pool_widths = c(1L, 2L),
      alpha_methods = c("moments", "mle"), n_predict = 30L, seed = 12345L
   )
   expect_equal(syn2$overdispersion, syn$overdispersion)
   expect_equal(syn2$alpha_estimates, syn$alpha_estimates)
   expect_equal(syn2$m3_coverage, syn$m3_coverage)

   zellen <- data.frame(Origin_year = rep(1:4, 2L),
                        Dev_year = rep(1:2, each = 4L),
                        Observed = c(1, 0, 1, 0, 2, 1, 0, 1),
                        Expected = rep(1, 8L))
   expect_error(.m6_dispersion_stats(zellen, cell_pooling = "foo"), "arg")
   expect_error(.m6_dispersion_stats(zellen, cell_pool_width = 0L),
                "cell_pool_width")
   expect_error(sicr_m6_synthetic_calibration(alpha_values = -1),
                "alpha_values")
   expect_error(sicr_m6_synthetic_calibration(
      alpha_values = c(0, 0)
   ), "Duplikate")
   expect_error(sicr_m6_synthetic_calibration(n_sim = 0L), "n_sim")
   expect_error(sicr_m6_synthetic_calibration(n_orig = 1L), "n_orig")
   expect_error(sicr_m6_synthetic_calibration(n_dev = 1L), "n_dev")
   expect_error(sicr_m6_synthetic_calibration(exposure = 0), "exposure")
   expect_error(sicr_m6_synthetic_calibration(factors = 1), "factors")
   expect_error(sicr_m6_synthetic_calibration(factors = c(1, 0, 1, 1)),
                "factors")
   expect_error(sicr_m6_synthetic_calibration(
      dispersion_levels = 1
   ), "dispersion_levels")
   expect_error(sicr_m6_synthetic_calibration(
      dispersion_levels = c(0.05, 0.05)
   ), "Duplikate")
   expect_error(sicr_m6_synthetic_calibration(cell_pool_widths = 0L),
                "cell_pool_widths")
   expect_error(sicr_m6_synthetic_calibration(cell_pool_widths = 1.5),
                "cell_pool_widths")
   expect_error(sicr_m6_synthetic_calibration(
      cell_pool_widths = c(1L, 1L)
   ), "Duplikate")
   expect_error(sicr_m6_synthetic_calibration(alpha_methods = "foo"),
                "alpha_methods")
   expect_error(sicr_m6_synthetic_calibration(levels = 1), "levels")
   expect_error(sicr_m6_synthetic_calibration(n_predict = 0L), "n_predict")
   expect_error(sicr_m6_synthetic_calibration(seed = NA_real_), "seed")
})
