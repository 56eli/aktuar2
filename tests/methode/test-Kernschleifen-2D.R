library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Geschwindigkeit.R"))
source(file.path(root, "methode", "Simulation.R"))

kern2d_args <- function(base) {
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

kern2d_ohne_ibnr_sim <- function(base) {
   case <- sicr_scenario_build(base)
   vorbereitet <- sicr::prepare_ibnr(
      case$large_claims_list, base$first_orig_year, base$last_orig_year,
      base$exposure, base$years_for_ibnr_pools
   )
   leer <- vorbereitet[[1]][0, , drop = FALSE]
   pools <- vorbereitet[[2]]
   sim <- sicr::sicr
   env <- new.env(parent = asNamespace("sicr"))
   env$prepare_ibnr <- function(...) list(leer, pools)
   environment(sim) <- env
   sim
}

test_that("Kernschleifen: 2D-Matrizen sind fuer Export, IBNR und Renten bitgleich zu sicr(n = 1)", {
   seed <- 20261226L
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      for (fall in c("alle", "ohne_ibnr", "ohne_renten",
                     "ohne_renten_ibnr")) {
         argumente <- kern2d_args(base)
         sim <- NULL
         if (fall %in% c("ohne_renten", "ohne_renten_ibnr")) {
            argumente$age_shift <- NULL
         }
         if (fall %in% c("ohne_ibnr", "ohne_renten_ibnr")) {
            sim <- kern2d_ohne_ibnr_sim(base)
         }
         for (det in c(FALSE, TRUE)) {
            info <- paste(datensatz, fall, "detailed_export", det)
            if (is.null(sim)) {
               direkt <- do.call(sicr::sicr, c(argumente, list(
                  n = 1L, seed = seed, detailed_export = det
               )))
               set.seed(4711)
               batched <- do.call(sicr_batch, c(argumente, list(
                  seeds = seed, detailed_export = det
               )))[[1L]]
               rng_batched <- .Random.seed
               set.seed(4711)
               invisible(do.call(sicr::sicr, c(argumente, list(
                  n = 1L, seed = seed, detailed_export = det
               ))))
               rng_direkt <- .Random.seed
            } else {
               direkt <- do.call(sim, c(argumente, list(
                  n = 1L, seed = seed, detailed_export = det
               )))
               set.seed(4711)
               batched <- do.call(sicr_batch, c(argumente, list(
                  seeds = seed, detailed_export = det, sim_fun = sim
               )))[[1L]]
               rng_batched <- .Random.seed
               set.seed(4711)
               invisible(do.call(sim, c(argumente, list(
                  n = 1L, seed = seed, detailed_export = det
               ))))
               rng_direkt <- .Random.seed
            }
            expect_identical(batched, direkt, info = info)
            expect_identical(rng_batched, rng_direkt,
                             info = paste(info, "RNG"))
            expect_identical(dim(batched)[3L],
                             if (det) 15L else 7L,
                             info = paste(info, "Ebenen"))
         }
      }
   }
})

test_that("Kernschleifen: sample_ibnr-Scan mit Leading-Maske bleibt RNG-exakt", {
   base <- sicr_benchmark_base("minimal")
   case <- sicr_scenario_build(base)
   vorbereitet <- sicr::prepare_ibnr(
      case$large_claims_list, base$first_orig_year, base$last_orig_year,
      base$exposure, base$years_for_ibnr_pools
   )
   ibnr_list <- vorbereitet[[1]][rep(1L, 4L), , drop = FALSE]
   rownames(ibnr_list) <- NULL
   ibnr_list$Origin_year <- base$last_orig_year - c(0L, 1L, 4L, 9L)
   frame <- new.env(parent = asNamespace("sicr"))
   frame$ibnr_list <- ibnr_list
   frame$ibnr_pools <- vorbereitet[[2]]
   frame$large_claims_list <- case$large_claims_list
   frame$history <- case$history
   frame$indices <- case$indices
   frame$reinsurance <- base$reinsurance
   frame$first_orig_year <- base$first_orig_year
   frame$last_orig_year <- base$last_orig_year
   frame$hist_dev_years_count <- ncol(case$history)
   frame$dev_years_count <- ncol(case$history) + 250L
   frame$include_reinsurance <- TRUE
   frame$xl_cashflow <- sicr::xl_cashflow
   set.seed(20261227)
   gross <- matrix(round(rnorm(nrow(case$large_claims_list) * 250L) * 50),
                   nrow = nrow(case$large_claims_list))
   gross[seq(1L, length(gross), by = 7L)] <- 0
   fn <- .sicr_kern_make_sample_ibnr(frame)
   set.seed(20261228)
   vor_cache <- fn(gross)
   rng_vor_cache <- .Random.seed
   set.seed(20261228)
   frisch <- .sicr_kern_make_sample_ibnr(frame)(gross)
   rng_frisch <- .Random.seed
   expect_identical(vor_cache, frisch)
   expect_identical(rng_vor_cache, rng_frisch)
   set.seed(20261229)
   zwischen <- fn(gross)
   rng_zwischen <- .Random.seed
   set.seed(20261229)
   frisch_2 <- .sicr_kern_make_sample_ibnr(frame)(gross)
   rng_frisch_2 <- .Random.seed
   expect_identical(zwischen, frisch_2)
   expect_identical(rng_zwischen, rng_frisch_2)
})
