library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Simulation.R"))
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "Geschwindigkeit.R"))

effizienz_rounded_matrix <- function(datensatz) {
   base <- sicr_benchmark_base(datensatz)
   case <- sicr_scenario_build(base)
   add <- sicr::get_additive_ibnr_model(
      case$large_claims_list, base$first_orig_year,
      base$last_orig_year, base$exposure, base$years_for_ibnr_pools
   )
   sicr::round_expected_ibnr_numbers(
      sicr::get_expected_ibnr_numbers(add, base$exposure)
   )
}

test_that("Effizienz: ibnr_transform2dataframe entspricht sicr::ibnr_transform2dataframe", {
   doc <- matrix(c(0, 0, 0, 2,
                   0, 0, 1, 1,
                   0, 0, 0, 0,
                   0, 0, 0, 1), 4,
                 dimnames = list(2020:2023, 2:5))
   expect_identical(sicr_ibnr_transform2dataframe(doc),
                    sicr::ibnr_transform2dataframe(doc))

   leer <- matrix(0, nrow = 3, ncol = 2,
                  dimnames = list(2021:2023, 2:3))
   expect_identical(sicr_ibnr_transform2dataframe(leer),
                    sicr::ibnr_transform2dataframe(leer))

   unsortiert <- matrix(c(0, 2, 0, 1, 0, 0, 1, 0, 1, 0, 0, 2), 4,
                        dimnames = list(c("2022", "2020", "2023", "2021"),
                                        c("10", "2", "5")))
   expect_identical(sicr_ibnr_transform2dataframe(unsortiert),
                    sicr::ibnr_transform2dataframe(unsortiert))

   ganzzahlig <- matrix(as.integer(0:19), 4,
                        dimnames = list(2010:2013, 2:6))
   expect_identical(sicr_ibnr_transform2dataframe(ganzzahlig),
                    sicr::ibnr_transform2dataframe(ganzzahlig))

   for (datensatz in c("minimal", "full")) {
      m <- effizienz_rounded_matrix(datensatz)
      expect_identical(sicr_ibnr_transform2dataframe(m),
                       sicr::ibnr_transform2dataframe(m),
                       info = datensatz)
   }
})

test_that("Effizienz: sicr_prepare_ibnr entspricht sicr::prepare_ibnr", {
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      case <- sicr_scenario_build(base)
      expect_identical(
         sicr_prepare_ibnr(
            case$large_claims_list, base$first_orig_year,
            base$last_orig_year, base$exposure, base$years_for_ibnr_pools
         ),
         sicr::prepare_ibnr(
            case$large_claims_list, base$first_orig_year,
            base$last_orig_year, base$exposure, base$years_for_ibnr_pools
         ),
         info = datensatz
      )
      expect_identical(
         sicr_prepare_ibnr(
            case$large_claims_list, base$first_orig_year,
            base$last_orig_year
         ),
         sicr::prepare_ibnr(
            case$large_claims_list, base$first_orig_year,
            base$last_orig_year
         ),
         info = paste(datensatz, "ohne exposure/years")
      )
   }
})

test_that("Effizienz: generate_annuity_payments entspricht sicr::generate_annuity_payments", {
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      case <- sicr_scenario_build(base)
      expect_identical(
         sicr_generate_annuity_payments(
            annuities = base$active_annuities,
            last_orig_year = base$last_orig_year
         ),
         sicr::generate_annuity_payments(
            annuities = base$active_annuities,
            last_orig_year = base$last_orig_year
         ),
         info = paste(datensatz, "bekannte Renten")
      )
      expect_identical(
         sicr_generate_annuity_payments(
            annuities = base$active_annuities,
            last_orig_year = base$last_orig_year + 2L,
            indices = case$indices
         ),
         sicr::generate_annuity_payments(
            annuities = base$active_annuities,
            last_orig_year = base$last_orig_year + 2L,
            indices = case$indices
         ),
         info = paste(datensatz, "indexierte bekannte Renten")
      )
      expect_identical(
         sicr_generate_annuity_payments(
            annuities = base$pool_of_annuities,
            last_orig_year = base$last_orig_year,
            indices = case$indices,
            future_annuities = TRUE
         ),
         sicr::generate_annuity_payments(
            annuities = base$pool_of_annuities,
            last_orig_year = base$last_orig_year,
            indices = case$indices,
            future_annuities = TRUE
         ),
         info = paste(datensatz, "kuenftige Renten")
      )
   }

   # Synthetische Varianten inklusive future_annuities, Dynamik,
   # Annuity_end = 0 und cut_first < 0 (Rueckfall auf die Paketfunktion).
   ann <- data.frame(
      Claim_id = c("A", "B", "C"),
      Annuity_start = c(2019L, 2027L, 2020L),
      Annuity_end = c(2026L, 2029L, 0L),
      Entering_year = c(2018L, 2026L, 2025L),
      Calendar_year = c(2023L, 2023L, 2023L),
      Annual_payment = c(100, 200, 300),
      Dynamic = c(0.03, 0, 0.01),
      stringsAsFactors = FALSE
   )
   expect_identical(
      sicr_generate_annuity_payments(ann, 2023L),
      sicr::generate_annuity_payments(ann, 2023L)
   )
   expect_identical(
      sicr_generate_annuity_payments(
         ann, 2023L, indices = sicr::indices_xmpl,
         future_annuities = TRUE
      ),
      sicr::generate_annuity_payments(
         ann, 2023L, indices = sicr::indices_xmpl,
         future_annuities = TRUE
      )
   )
   expect_null(
      sicr_generate_annuity_payments(ann[0, , drop = FALSE], 2023L)
   )

   # NA/Inf in Annual_payment oder Dynamic: Rueckfall auf die Paketfunktion
   # auf einem gueltigen Fall (cut_first >= 0), damit nicht schon der
   # negative-cut_first-Zweig greift.
   ann_gueltig <- data.frame(
      Claim_id = c("A", "B", "C"),
      Annuity_start = c(2019L, 2022L, 2021L),
      Annuity_end = c(2026L, 2029L, 0L),
      Entering_year = c(2018L, 2021L, 2020L),
      Calendar_year = c(2023L, 2023L, 2023L),
      Annual_payment = c(100, 200, 300),
      Dynamic = c(0.03, 0, 0.01),
      stringsAsFactors = FALSE
   )
   grenzfaelle <- list(
      na_payment = function(a) { a$Annual_payment[2] <- NA_real_; a },
      na_dynamic = function(a) { a$Dynamic[1] <- NA_real_; a },
      inf_payment = function(a) { a$Annual_payment[1] <- Inf; a },
      inf_dynamic = function(a) { a$Dynamic[2] <- Inf; a }
   )
   for (fall in names(grenzfaelle)) {
      a <- grenzfaelle[[fall]](ann_gueltig)
      expect_identical(
         sicr_generate_annuity_payments(a, 2023L),
         sicr::generate_annuity_payments(a, 2023L),
         info = fall
      )
   }
})

test_that("Effizienz: sicr_batch nutzt die Nachbauten und erhaelt Custom-Hooks", {
   env <- .sicr_kern_env(asNamespace("sicr"))
   expect_identical(env$prepare_ibnr, sicr_prepare_ibnr)
   expect_identical(env$generate_annuity_payments,
                    sicr_memo_generate_annuity_payments)

   custom <- function(...) list(data.frame(), list())
   custom_env <- new.env(parent = asNamespace("sicr"))
   custom_env$prepare_ibnr <- custom
   kern <- .sicr_kern_env(custom_env)
   expect_identical(get("prepare_ibnr", envir = kern, inherits = TRUE),
                    custom)

   base <- sicr_benchmark_base("minimal")
   case <- sicr_scenario_build(base)
   gemeinsam <- list(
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
   sims <- do.call(sicr_batch, c(gemeinsam, list(
      seeds = c(12345L, 12346L), detailed_export = TRUE
   )))
   set.seed(12345L)
   direkt1 <- do.call(sicr::sicr, c(gemeinsam, list(
      n = 1L, seed = 12345L, detailed_export = TRUE
   )))
   seed_nach1 <- .Random.seed
   set.seed(12346L)
   direkt2 <- do.call(sicr::sicr, c(gemeinsam, list(
      n = 1L, seed = 12346L, detailed_export = TRUE
   )))
   seed_nach2 <- .Random.seed
   expect_identical(sims[[1L]], direkt1)
   expect_identical(sims[[2L]], direkt2)
   expect_identical(.Random.seed, seed_nach2)
})
