library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Simulation.R"))
source(file.path(root, "methode", "Geschwindigkeit.R"))
source(file.path(root, "methode", "M4.R"))
source(file.path(root, "methode", "M6.R"))
source(file.path(root, "methode", "E2E.R"))

# Ungebatchte Referenz: genau ein sicr(n = 1, seed = seeds[i])-Aufruf je
# Realisation, wie ihn die Methoden-Huellen vor Schritt 2 ausgefuehrt haben.
referenz_sicr_batch <- function(seeds,
                                ...,
                                sim_fun = NULL,
                                pools_list = NULL,
                                ibnr_prepared_list = NULL,
                                context = NULL) {
   if (is.null(sim_fun)) sim_fun <- sicr::sicr
   argumente <- list(...)
   argumente$context <- NULL
   out <- vector("list", length(seeds))
   for (i in seq_along(seeds)) {
      a <- argumente
      a$n <- 1L
      a$seed <- seeds[[i]]
      if (!is.null(pools_list)) a$pools <- pools_list[[i]]
      fun <- sim_fun
      if (!is.null(ibnr_prepared_list)) {
         env <- new.env(parent = environment(sim_fun))
         env$prepare_ibnr <- local({
            vorbereitet <- ibnr_prepared_list[[i]]
            function(...) vorbereitet
         })
         environment(fun) <- env
      }
      out[[i]] <- do.call(fun, a)
   }
   out
}

mit_referenz <- function(ausdruck) {
   ziel <- environment(sicr_realisations)
   alt <- get("sicr_batch", envir = ziel, inherits = TRUE)
   assign("sicr_batch", referenz_sicr_batch, envir = ziel)
   on.exit(assign("sicr_batch", alt, envir = ziel), add = TRUE)
   force(ausdruck)
}

ohne_zeiten <- function(x) {
   if (is.list(x) && !is.data.frame(x)) {
      for (nm in c("elapsed_seconds", "elapsed_components")) {
         if (nm %in% names(x)) x[[nm]] <- NULL
         if (nm %in% names(attributes(x))) attr(x, nm) <- NULL
      }
      for (i in seq_along(x)) x[[i]] <- ohne_zeiten(x[[i]])
   }
   if (!is.null(attributes(x))) {
      for (nm in c("elapsed_seconds", "elapsed_components")) {
         if (nm %in% names(attributes(x))) attr(x, nm) <- NULL
      }
   }
   x
}

batch_common_args <- function(base) {
   case <- sicr_scenario_build(base)
   list(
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
      progress = FALSE,
      summary = FALSE
   )
}

test_that("Batch: sicr_batch() entspricht sicr(n = 1) je Realisation auf minimal und full", {
   seeds <- c(20261217L, 20261218L)
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      gemeinsam <- batch_common_args(base)
      direkt <- lapply(seeds, function(s) {
         do.call(sicr::sicr, c(gemeinsam, list(n = 1L, seed = s)))
      })
      set.seed(9876)
      direkt_rng <- .Random.seed
      for (s in seeds) {
         do.call(sicr::sicr, c(gemeinsam, list(n = 1L, seed = s)))
      }
      direkt_rng <- .Random.seed

      set.seed(9876)
      batched <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds)))
      expect_identical(batched, direkt, info = datensatz)
      expect_identical(.Random.seed, direkt_rng, info = datensatz)

      detailliert <- do.call(
         sicr_batch,
         c(gemeinsam, list(seeds = seeds, detailed_export = TRUE))
      )
      direkt_detail <- lapply(seeds, function(s) {
         do.call(sicr::sicr,
                 c(gemeinsam, list(n = 1L, seed = s,
                                   detailed_export = TRUE)))
      })
      expect_identical(detailliert, direkt_detail, info = datensatz)
   }

   expect_error(sicr_batch(numeric(0)), "endlichen")
   expect_error(sicr_batch(c(1, NA)), "endlichen")
   expect_error(sicr_batch(c(1L, 2L), pools_list = list()),
                "pools_list")
   expect_error(sicr_batch(c(1L, 2L), ibnr_prepared_list = list()),
                "ibnr_prepared_list")
})

test_that("Batch: Standardlauf entspricht ungebatchter Referenz auf minimal und full", {
   specs <- list(vy2022 = list(valuation_year = 2022L,
                               base_overrides = list(index_year = 2022L)))
   szenarien <- list(
      tail_fast = list(tail_form = "power", tail_shape = 2),
      annuity_tail_separate = list(annuity_tail = "none")
   )
   backtest <- list(
      specs = specs,
      scenarios = szenarien,
      n = 2L,
      seed = 4242L,
      paid = list(claims = all_claims_paid_xmpl,
                  annuities = all_annuities_paid_xmpl),
      reserved = list(claims = all_claims_reserved_xmpl,
                      annuities = all_annuities_reserved_xmpl),
      benchmarks = c(claims = 0.10, annuities = 0.10),
      drift_tolerance = 0.05
   )
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      argumente <- list(
         base = base,
         n = 2L,
         n_boot = 2L,
         n_scenario = 2L,
         seed = 4242L,
         process_seed = 4242L,
         scenario_seed = 4242L,
         level = 0.95,
         progress = FALSE,
         unit = "claim",
         thin_below = 5L,
         scenarios = list(G_low = list(threshold = 320000)),
         backtest = backtest
      )
      referenz <- mit_referenz(do.call(sicr_standard_report, argumente))
      batched <- do.call(sicr_standard_report, argumente)
      expect_equal(ohne_zeiten(batched), ohne_zeiten(referenz),
                   info = datensatz)

      # M1b-Parameterbootstrap koppelt Ziehungs- und Prozessseeds weiterhin.
      expect_equal(batched$parameter_bootstrap$draw_seed, c(4242L, 4243L))
      expect_equal(batched$parameter_realisations$draw_seed,
                   c(4242L, 4242L, 4243L, 4243L))
      expect_equal(batched$parameter_realisations$realisation,
                   c(1L, 2L, 1L, 2L))
      expect_equal(attr(batched$scenario_ensemble, "seed_range"),
                   c(4242L, 4243L))
      expect_equal(batched$backtest$seed_range, c(4242L, 4243L))
   }
})

test_that("Batch: M4-EB, M6-Zaehlschicht und E2E entsprechen ungebatchter Referenz", {
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      gemeinsam <- batch_common_args(base)

      # M4-EB: pools_i und factors_i aendern sich je Realisation, das uebrige
      # sicr()-Setup bleibt geteilt.
      eb_argumente <- c(
         gemeinsam[c("large_claims_list", "first_orig_year",
                     "last_orig_year", "pools", "indices", "history",
                     "exposure", "years_for_ibnr_pools",
                     "active_annuities", "age_shift", "mortality",
                     "reinsurance")],
         list(n = 2L, seed = 777L, progress = FALSE, summary = FALSE,
              eb_pooling = list(uncertainty = TRUE))
      )
      eb_ref <- mit_referenz(do.call(sicr_pool_stability, eb_argumente))
      eb_bat <- do.call(sicr_pool_stability, eb_argumente)
      expect_identical(eb_bat, eb_ref, info = paste("M4", datensatz))

      # M5-Variantenreihe mit nichtlinearem Tail und getrenntem Renten-Nachlauf.
      tail_opts <- .m5_check_tail("power", 2, 1)
      case <- sicr_scenario_build(base)
      m5_ref <- mit_referenz(.m5_variant_series(
         case, base, tail_opts, "none", n = 2L, seed = 31L,
         views = c("claims", "annuities", "gross", "rv"), progress = FALSE
      ))
      m5_bat <- .m5_variant_series(
         case, base, tail_opts, "none", n = 2L, seed = 31L,
         views = c("claims", "annuities", "gross", "rv"), progress = FALSE
      )
      expect_identical(m5_bat, m5_ref, info = paste("M5", datensatz))

      # M6-Zaehlschicht: ibnr_list_i variiert je Realisation (Poisson).
      m6_argumente <- list(
         base = base,
         n = 2L,
         seed = 31L,
         count_method = "poisson",
         count_seed = 43L,
         progress = FALSE
      )
      m6_ref <- mit_referenz(do.call(sicr_count_layer_run, m6_argumente))
      m6_bat <- do.call(sicr_count_layer_run, m6_argumente)
      expect_equal(ohne_zeiten(m6_bat), ohne_zeiten(m6_ref),
                   info = paste("M6", datensatz))
   }

   sim <- sicr_e2e_simulate(seed = 1L)
   proc_ref <- mit_referenz(sicr_e2e_process(sim$base, n = 2L, seed = 42L))
   proc_bat <- sicr_e2e_process(sim$base, n = 2L, seed = 42L)
   expect_equal(ohne_zeiten(proc_bat), ohne_zeiten(proc_ref))
})
