library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M5.R"))
source(file.path(root, "methode", "Standard.R"))
source(file.path(root, "methode", "Geschwindigkeit.R"))

ohne_zeiten <- function(x) {
   if (is.list(x) && !is.data.frame(x)) {
      for (nm in c("elapsed_seconds", "elapsed_components")) {
         if (nm %in% names(x)) x[[nm]] <- NULL
         if (nm %in% names(attributes(x))) attr(x, nm) <- NULL
      }
      for (i in seq_along(x)) {
         if (!is.null(x[[i]])) x[[i]] <- ohne_zeiten(x[[i]])
      }
   }
   if (!is.null(attributes(x))) {
      for (nm in c("elapsed_seconds", "elapsed_components")) {
         if (nm %in% names(attributes(x))) attr(x, nm) <- NULL
      }
   }
   x
}

mit_frischem_m5_case <- function(ausdruck) {
   ziel <- environment(sicr_tail_scenario_run)
   alt <- get(".m5_build_case", envir = ziel, inherits = TRUE)
   assign(".m5_build_case",
          function(config, tail_form, tail_shape, tail_rate, cache = NULL) {
             alt(config, tail_form, tail_shape, tail_rate)
          },
          envir = ziel)
   on.exit(assign(".m5_build_case", alt, envir = ziel), add = TRUE)
   force(ausdruck)
}

mit_frischen_faellen <- function(ausdruck) {
   ziel <- environment(sicr_standard_report)
   alt_sb <- get("sicr_scenario_build", envir = ziel, inherits = TRUE)
   alt_bc <- get(".m5_build_case", envir = ziel, inherits = TRUE)
   assign("sicr_scenario_build",
          function(config, cache = NULL) alt_sb(config),
          envir = ziel)
   assign(".m5_build_case",
          function(config, tail_form, tail_shape, tail_rate, cache = NULL) {
             alt_bc(config, tail_form, tail_shape, tail_rate)
          },
          envir = ziel)
   on.exit({
      assign("sicr_scenario_build", alt_sb, envir = ziel)
      assign(".m5_build_case", alt_bc, envir = ziel)
   }, add = TRUE)
   force(ausdruck)
}

test_that("Cache: Grundfunktionen, Treffer und explizite Invalidierung", {
   base <- sicr_benchmark_base("minimal")
   cc <- sicr_case_cache_new()
   expect_true(is.environment(cc))
   leer <- sicr_case_cache_stats(cc)
   expect_equal(unname(leer[c("prep_hits", "prep_misses",
                              "pools_hits", "pools_misses",
                              "prep_entries", "pools_entries")]),
                rep(0L, 6L))
   expect_error(sicr_case_cache_reset(list()), "Cache")
   expect_error(sicr_case_cache_stats(list()), "Cache")
   expect_error(sicr_scenario_build(base, cache = list()), "Cache")
   expect_error(.m5_build_case(base, "linear", 1, 1, cache = list()),
                "Cache")
   expect_error(sicr_scenarios(base, list(G_low = list(threshold = 320000)),
                               cache = list()), "Cache")
   expect_error(sicr_tail_scenarios(base, list(), cache = list()), "Cache")
   expect_error(sicr_tail_scenario_calibration(base, cache = list()),
                "Cache")
   expect_error(sicr_tail_scenario_timeseries(
      base, list(a = list(valuation_year = 2022L)), cache = list()
   ), "Cache")

   erst <- .m5_build_case(base, "linear", 1, 1, cache = cc)
   s1 <- sicr_case_cache_stats(cc)
   expect_equal(s1[["prep_misses"]], 1L)
   expect_equal(s1[["pools_misses"]], 1L)
   expect_equal(s1[["prep_entries"]], 1L)
   expect_equal(s1[["pools_entries"]], 1L)

   zweit <- .m5_build_case(base, "linear", 1, 1, cache = cc)
   s2 <- sicr_case_cache_stats(cc)
   expect_identical(zweit, erst)
   expect_equal(s2[["prep_hits"]], 1L)
   expect_equal(s2[["pools_hits"]], 1L)
   expect_equal(s2[["prep_misses"]], 1L)
   expect_equal(s2[["pools_misses"]], 1L)

   # M2 und M5 teilen denselben linearen Schluessel.
   fall_m2 <- sicr_scenario_build(base, cache = cc)
   s3 <- sicr_case_cache_stats(cc)
   expect_equal(s3[["prep_hits"]], 2L)
   expect_equal(s3[["pools_hits"]], 2L)
   expect_equal(s3[["prep_entries"]], 1L)
   expect_equal(s3[["pools_entries"]], 1L)
   expect_identical(fall_m2, sicr_scenario_build(base))

   sicr_case_cache_reset(cc)
   s4 <- sicr_case_cache_stats(cc)
   expect_equal(unname(s4[c("prep_hits", "prep_misses",
                            "pools_hits", "pools_misses",
                            "prep_entries", "pools_entries")]),
                rep(0L, 6L))
   nach_reset <- sicr_scenario_build(base, cache = cc)
   expect_identical(nach_reset, fall_m2)
   s5 <- sicr_case_cache_stats(cc)
   expect_equal(s5[["prep_misses"]], 1L)
   expect_equal(s5[["pools_misses"]], 1L)
})

test_that("Cache: alle wirksamen Eingaben invalidieren, unwirksame teilen", {
   base <- sicr_benchmark_base("minimal")
   cc <- sicr_case_cache_new()
   basis <- .m5_build_case(base, "linear", 1, 1, cache = cc)

   pruefe_neu <- function(name, config, prep_neu = TRUE,
                          form = "linear", shape = 1, rate = 1) {
      vorher <- sicr_case_cache_stats(cc)
      ergebnis <- .m5_build_case(config, form, shape, rate, cache = cc)
      nachher <- sicr_case_cache_stats(cc)
      frisch <- .m5_build_case(config, form, shape, rate)
      expect_identical(ergebnis, frisch, info = name)
      if (prep_neu) {
         expect_equal(nachher[["prep_misses"]] - vorher[["prep_misses"]],
                      1L, info = name)
         expect_equal(nachher[["prep_hits"]] - vorher[["prep_hits"]],
                      0L, info = name)
         expect_equal(nachher[["pools_misses"]] - vorher[["pools_misses"]],
                      1L, info = name)
      } else {
         expect_equal(nachher[["prep_misses"]] - vorher[["prep_misses"]],
                      0L, info = name)
         expect_equal(nachher[["prep_hits"]] - vorher[["prep_hits"]],
                      1L, info = name)
         expect_equal(nachher[["pools_misses"]] - vorher[["pools_misses"]],
                      1L, info = name)
         expect_equal(nachher[["pools_hits"]] - vorher[["pools_hits"]],
                      0L, info = name)
      }
      invisible(ergebnis)
   }

   prep_varianten <- list(
      claims_data = local({
         x <- base
         x$claims_data$Cl_payment_cal[1L] <-
            x$claims_data$Cl_payment_cal[1L] + 1
         x
      }),
      historic_indices = local({
         x <- base
         x$historic_indices$Index_gross[1L] <- 0.5
         x
      }),
      first_orig_year = local({ x <- base; x$first_orig_year <- 1990L; x }),
      threshold = local({ x <- base; x$threshold <- 320000; x }),
      reserve_classes = local({
         x <- base
         x$reserve_classes <- x$reserve_classes * c(1, 0.8, 0.8, 0.8, 0.8)
         x
      }),
      pool_of_annuities = local({
         x <- base
         x$pool_of_annuities$Annual_payment[1L] <-
            x$pool_of_annuities$Annual_payment[1L] + 100
         x
      }),
      expected_year_of_growing_large = local({
         x <- base
         x$expected_year_of_growing_large <- 4L
         x
      }),
      index_year = local({ x <- base; x$index_year <- 2021L; x }),
      index_gross_future = local({
         x <- base
         x$index_gross_future <- 0.04
         x
      }),
      index_re_future = local({
         x <- base
         x$index_re_future <- 0.03
         x
      }),
      history_column = local({
         x <- base
         x$history_column <- "An_payment_cal"
         x
      })
   )
   for (nm in names(prep_varianten)) {
      pruefe_neu(nm, prep_varianten[[nm]], prep_neu = TRUE)
   }

   # last_orig_year isoliert auf einer Basis, deren Indizes bis 2024 reichen.
   cc_jahr <- sicr_case_cache_new()
   b24 <- base
   b24$last_orig_year <- 2024L
   b24$historic_indices <- rbind(
      b24$historic_indices,
      data.frame(Calendar_year = 2024L, Index_gross = 0, Index_re = 0)
   )
   r24 <- .m5_build_case(b24, "linear", 1, 1, cache = cc_jahr)
   b23 <- b24
   b23$last_orig_year <- 2023L
   r23 <- .m5_build_case(b23, "linear", 1, 1, cache = cc_jahr)
   expect_equal(sicr_case_cache_stats(cc_jahr)[["prep_misses"]], 2L)
   expect_identical(r24, .m5_build_case(b24, "linear", 1, 1))
   expect_identical(r23, .m5_build_case(b23, "linear", 1, 1))

   pool_varianten <- list(
      years_for_pools = local({
         x <- base
         x$years_for_pools <- 2015:2023
         x
      }),
      start_of_tail = local({ x <- base; x$start_of_tail <- 18L; x }),
      end_of_tail = local({ x <- base; x$end_of_tail <- 51L; x }),
      lower_outlier_limit = local({
         x <- base
         x$lower_outlier_limit <- 0
         x
      }),
      upper_outlier_limit = local({
         x <- base
         x$upper_outlier_limit <- 1e12
         x
      })
   )
   for (nm in names(pool_varianten)) {
      pruefe_neu(nm, pool_varianten[[nm]], prep_neu = FALSE)
   }
   pruefe_neu("tail_power", base, prep_neu = FALSE,
              form = "power", shape = 2, rate = 1)
   pruefe_neu("tail_exponential", base, prep_neu = FALSE,
              form = "exponential", shape = 1, rate = 1)

   # Lineare Aequivalente teilen den linearen Poolschluessel.
   vorher <- sicr_case_cache_stats(cc)
   lin_power <- .m5_build_case(base, "power", 1, 1, cache = cc)
   lin_exp <- .m5_build_case(base, "exponential", 1, 0, cache = cc)
   nachher <- sicr_case_cache_stats(cc)
   expect_equal(nachher[["prep_misses"]] - vorher[["prep_misses"]], 0L)
   expect_equal(nachher[["pools_misses"]] - vorher[["pools_misses"]], 0L)
   expect_equal(nachher[["prep_hits"]] - vorher[["prep_hits"]], 2L)
   expect_equal(nachher[["pools_hits"]] - vorher[["pools_hits"]], 2L)
   expect_identical(lin_power, basis)
   expect_identical(lin_exp, basis)

   # Nicht wirksame Felder fuer prepare_data()/generate_pools() aendern den
   # Fall nicht und duerfen den Cache treffen.
   unwirksam <- list(
      years_for_ibnr_pools = local({
         x <- base
         x$years_for_ibnr_pools <- 2015:2023
         x
      }),
      exposure = local({ x <- base; x$exposure <- NULL; x }),
      active_annuities = local({
         x <- base
         x$active_annuities <- NULL
         x
      }),
      age_shift = local({ x <- base; x$age_shift <- NULL; x }),
      mortality = local({ x <- base; x$mortality <- NULL; x }),
      reinsurance = local({ x <- base; x$reinsurance <- NULL; x })
   )
   for (nm in names(unwirksam)) {
      vorher <- sicr_case_cache_stats(cc)
      ergebnis <- .m5_build_case(unwirksam[[nm]], "linear", 1, 1,
                                 cache = cc)
      nachher <- sicr_case_cache_stats(cc)
      expect_equal(nachher[["prep_misses"]] - vorher[["prep_misses"]],
                   0L, info = nm)
      expect_equal(nachher[["pools_misses"]] - vorher[["pools_misses"]],
                   0L, info = nm)
      expect_equal(nachher[["prep_hits"]] - vorher[["prep_hits"]],
                   1L, info = nm)
      expect_equal(nachher[["pools_hits"]] - vorher[["pools_hits"]],
                   1L, info = nm)
      for (feld in c("indices", "extended", "pools",
                     "large_claims_list", "history")) {
         expect_identical(ergebnis[[feld]], basis[[feld]],
                          info = paste(nm, feld))
      }
   }
})

test_that("Cache: M5-Kalibrierung und -Szenarien teilen Fälle korrekt", {
   base <- sicr_benchmark_base("minimal")
   low <- stress_mortality(base$mortality, base$age_shift,
                           mortality_factor = 0.8)
   gen <- generation_table(base$mortality, base$age_shift,
                           cohort_trend = -0.05)
   szenarien <- list(
      tail_fast = list(tail_form = "power", tail_shape = 2),
      M_high = list(start_of_tail = 19L),
      annuity_tail_separate = list(annuity_tail = "none"),
      generation_longevity = list(age_shift = gen$age_shift,
                                  mortality = gen$mortality)
   )

   cc <- sicr_case_cache_new()
   ergebnis <- sicr_tail_scenario_calibration(
      base, scenarios = szenarien, n = 1L, seed = 42L,
      valuation_year = 2022L, views = "claims", cache = cc
   )
   s <- sicr_case_cache_stats(cc)
   expect_equal(s[["prep_misses"]], 1L)
   expect_equal(s[["prep_hits"]], 5L)
   expect_equal(s[["pools_misses"]], 3L)
   expect_equal(s[["pools_hits"]], 3L)
   expect_equal(s[["prep_entries"]], 1L)
   expect_equal(s[["pools_entries"]], 3L)
   expect_equal(nrow(ergebnis$coverage), 5L)

   referenz <- mit_frischem_m5_case(sicr_tail_scenario_calibration(
      base, scenarios = szenarien, n = 1L, seed = 42L,
      valuation_year = 2022L, views = "claims"
   ))
   expect_identical(ohne_zeiten(ergebnis), ohne_zeiten(referenz))

   cc2 <- sicr_case_cache_new()
   szenarien2 <- list(
      annuity_tail_separate = list(annuity_tail = "none"),
      mortality_longevity = list(age_shift = low$age_shift,
                                 mortality = low$mortality)
   )
   res2 <- sicr_tail_scenarios(base, szenarien2, n = 1L, seed = 7L,
                               cache = cc2)
   s2 <- sicr_case_cache_stats(cc2)
   expect_equal(s2[["prep_misses"]], 1L)
   expect_equal(s2[["prep_hits"]], 2L)
   expect_equal(s2[["pools_misses"]], 1L)
   expect_equal(s2[["pools_hits"]], 2L)
   expect_equal(res2$scenario,
                c("baseline", "annuity_tail_separate", "mortality_longevity"))

   ref2 <- mit_frischem_m5_case(sicr_tail_scenarios(
      base, szenarien2, n = 1L, seed = 7L
   ))
   expect_identical(ohne_zeiten(res2), ohne_zeiten(ref2))
})

test_that("Cache: M2-Szenarien teilen prepare_data und entsprechen frischen Fällen", {
   base <- sicr_benchmark_base("minimal")
   grid <- sicr_scenario_grid(base)
   szenarien <- grid[c("G_low", "M_low", "T_low", "outlier_tight",
                       "history_low")]
   cc <- sicr_case_cache_new()
   res <- sicr_scenarios(base, szenarien, n = 1L, seed = 77L, cache = cc)
   s <- sicr_case_cache_stats(cc)
   expect_equal(s[["prep_misses"]], 2L)
   expect_equal(s[["prep_hits"]], 4L)
   expect_equal(s[["pools_misses"]], 6L)
   expect_equal(s[["pools_hits"]], 0L)
   expect_equal(res$scenario,
                c("baseline", "G_low", "M_low", "T_low",
                  "outlier_tight", "history_low"))

   for (nm in names(szenarien)) {
      ov <- szenarien[[nm]]
      frisch <- sicr_scenario_run(base, ov, n = 1L, seed = 77L)
      zeile <- res[res$scenario == nm, , drop = FALSE]
      expect_equal(zeile$gross_mean, frisch$metrics$gross_mean, info = nm)
      expect_equal(zeile$gross_tvar, frisch$metrics$gross_tvar, info = nm)
      expect_equal(attr(res, "realisations")[[nm]],
                   frisch$realisations, info = nm)
   }
   frisch_basis <- sicr_scenario_run(base, list(), n = 1L, seed = 77L)
   expect_equal(res$gross_mean[res$scenario == "baseline"],
                frisch_basis$metrics$gross_mean)

   vorher <- sicr_case_cache_stats(cc)
   res_wieder <- sicr_scenarios(base, szenarien, n = 1L, seed = 77L,
                                cache = cc)
   nachher <- sicr_case_cache_stats(cc)
   expect_equal(nachher[["prep_misses"]] - vorher[["prep_misses"]], 0L)
   expect_equal(nachher[["pools_misses"]] - vorher[["pools_misses"]], 0L)
   expect_equal(nachher[["prep_hits"]] - vorher[["prep_hits"]], 6L)
   expect_equal(nachher[["pools_hits"]] - vorher[["pools_hits"]], 6L)
   expect_equal(res_wieder$gross_mean, res$gross_mean)
   expect_equal(res_wieder$gross_tvar, res$gross_tvar)
})

test_that("Cache: Standardlauf nutzt den Cache und entspricht frischen Fällen", {
   # cache ist als letztes Argument angehaengt; backtest bleibt an Position 18
   # und bestehende Positionsaufrufe bis suffix bleiben unveraendert nutzbar.
   expect_identical(tail(names(formals(sicr_standard_report)), 2L),
                    c("backtest", "cache"))
   base <- sicr_benchmark_base("minimal")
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
   backtest <- list(
      specs = list(vy2022 = list(valuation_year = 2022L,
                                 base_overrides = list(index_year = 2022L))),
      scenarios = list(
         tail_fast = list(tail_form = "power", tail_shape = 2),
         annuity_tail_separate = list(annuity_tail = "none")
      ),
      n = 1L, seed = 42L, views = "claims", groups = "reserve_class",
      paid = list(claims = paid, annuities = paid),
      reserved = list(claims = reserved, annuities = reserved),
      benchmarks = c(claims = 0.10, annuities = 0.10),
      drift_tolerance = 0.05
   )
   argumente <- list(
      base = base, n = 1L, n_boot = 1L, n_scenario = 1L,
      seed = 42L, process_seed = 42L, scenario_seed = 42L,
      scenarios = list(G_low = list(threshold = 320000)),
      backtest = backtest
   )
   cc <- sicr_case_cache_new()
   bericht <- do.call(sicr_standard_report,
                      c(argumente, list(cache = cc)))
   s <- sicr_case_cache_stats(cc)
   expect_equal(s[["prep_misses"]], 3L)
   expect_equal(s[["prep_hits"]], 5L)
   expect_equal(s[["pools_misses"]], 4L)
   expect_equal(s[["pools_hits"]], 4L)
   expect_true(is.list(bericht$backtest))

   referenz <- mit_frischen_faellen(
      do.call(sicr_standard_report, argumente)
   )
   expect_identical(ohne_zeiten(bericht), ohne_zeiten(referenz))
})
