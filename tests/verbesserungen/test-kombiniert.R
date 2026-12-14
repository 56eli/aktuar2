library(sicr)
library(testthat)

# Gemeinsame Umgebung mit allen Korrekturen und Verbesserungen
geladene_korrekturen <- function() {
   root <- normalizePath(Sys.getenv("AKTUAR_ROOT", "."), mustWork = TRUE)
   source(file.path(root, "verbesserungen", "laden.R"))
   env <- new.env(parent = globalenv())
   dateien <- lade_korrekturen(envir = env, root = root)
   list(env = env, dateien = dateien)
}

mini_aggregate_inputs <- function() {
   claims_list <- data.frame(Claim_id = c("C1", "C2"),
                             Origin_year = c(2020L, 2021L),
                             stringsAsFactors = FALSE)
   claims_data <- data.frame(
      Claim_id = c("C1", "C2"), Origin_year = c(2020L, 2021L),
      Calendar_year = c(2020L, 2021L), Dev_year_since_large = c(1L, 1L),
      Cl_payment_cal = c(10, 20), Cl_reserve = c(100, 200),
      An_payment_cal = c(0, 0), An_reserve = c(0, 0),
      stringsAsFactors = FALSE)
   history <- matrix(c(10, 0, 0, 20), nrow = 2,
                     dimnames = list(c("C1", "C2"), c("2020", "2021")))
   indices <- data.frame(Calendar_year = 2020:2271,
                         Index_gross = 0, Index_re = 0)
   attr(indices, "index_year") <- 2021
   # absichtlich unsortiert: 2021 vor 2020
   reinsurance <- data.frame(Origin_year = c(2021L, 2020L),
                             Priority = c(0, 0), Limit = c(1e9, 1e9),
                             Base_year = c(0L, 0L),
                             Margin_type = c("none", "none"),
                             Margin = c(0, 0),
                             Quota_share = c(0.5, 0.1),
                             stringsAsFactors = FALSE)
   sim_result <- array(0, dim = c(3L, 250L, 7L),
                       dimnames = list(c("C1", "C2", "IBNR1"),
                                       as.character(2022:2271),
                                       c("Gross_sum", "Reinsurance_sum",
                                         "Claim_payments",
                                         "Active_annuities_payments",
                                         "Future_annuities_payments",
                                         "Reinsurance_xl",
                                         "Reinsurance_quota_share")))
   attr(sim_result, "ibnr_list") <- data.frame(Origin_year = 2021L,
                                               Dev_year_of_growing_large = 1L)
   sim_result[1, 1, 3] <- 100
   sim_result[2, 1, 3] <- 200
   sim_result[3, 1, 1] <- 200
   sim_result[3, 1, 6] <- 200
   list(sim_result = sim_result, large_claims_list = claims_list,
        large_extended_claims_data = claims_data, history = history,
        reinsurance = reinsurance, indices = indices,
        first_orig_year = 2020L, last_orig_year = 2021L)
}

test_that("Korrekturen werden kollisionsfrei geladen", {
   k <- geladene_korrekturen()
   expect_equal(length(k$dateien), length(list.files(
      file.path(normalizePath(Sys.getenv("AKTUAR_ROOT", ".")),
                "verbesserungen"), "^[A-F]-[A-Z][0-9]+\\.R$")))
   for (fn in c("aggregate_large_claims_results_v",
                "generate_small_claims_future_annuities_v",
                "indices_ok_v", "compute_small_claims_v",
                "generate_pools_v")) {
      expect_true(exists(fn, envir = k$env, inherits = FALSE))
   }
})

test_that("Kombiniert: E-F01, E-F02 und E-F03 wirken gemeinsam", {
   k <- geladene_korrekturen()
   agg <- get("aggregate_large_claims_results_v", envir = k$env)
   inputs <- mini_aggregate_inputs()

   result <- do.call(agg, inputs)
   # E-F01: XL-Anteil der IBNR-Zeile ist enthalten
   expect_equal(unname(result$large_ceded_xl_payments["2021", "2022"]), 200)
   # E-F02: Quote folgt dem Anfalljahr, nicht der Zeilenreihenfolge
   expect_equal(unname(result$large_ceded_quota_payments["2020", "2022"]), 10)
   # 2021: bekannter Schaden 200 + IBNR 200 = 400, Quote 0,5 -> 200
   expect_equal(unname(result$large_ceded_quota_payments["2021", "2022"]), 200)

   # Validierung: fehlende und doppelte Anfalljahre werden abgewiesen
   ohne_2020 <- inputs
   ohne_2020$reinsurance <- ohne_2020$reinsurance[
      ohne_2020$reinsurance$Origin_year != 2020L, , drop = FALSE]
   expect_error(do.call(agg, ohne_2020), "one row per origin year")
   doppelt <- inputs
   doppelt$reinsurance <- rbind(doppelt$reinsurance,
                                doppelt$reinsurance[1, , drop = FALSE])
   expect_error(do.call(agg, doppelt), "at most once")

   # E-F03: leere Liste bekannter Grossschaeden
   leere_sim <- array(0, dim = c(1L, 250L, 7L))
   leere_sim[1, 1, 1] <- 50
   attr(leere_sim, "ibnr_list") <- data.frame(Origin_year = 2021L,
                                             Dev_year_of_growing_large = 1L)
   leere_daten <- data.frame(
      Claim_id = "S1", Origin_year = 2020L, Calendar_year = 2020L,
      Dev_year_since_large = 0L, Cl_payment_cal = 999, Cl_reserve = 999,
      An_payment_cal = 999, An_reserve = 999, stringsAsFactors = FALSE)
   leere_indices <- data.frame(Calendar_year = 2020:2271,
                               Index_gross = 0, Index_re = 0)
   attr(leere_indices, "index_year") <- 2021
   result_leer <- agg(sim_result = leere_sim,
                      large_claims_list = data.frame(
                         Claim_id = character(0), Origin_year = integer(0)),
                      large_extended_claims_data = leere_daten,
                      history = NULL, reinsurance = NULL,
                      indices = leere_indices,
                      first_orig_year = 2020L, last_orig_year = 2021L)
   expect_true(all(result_leer$large_claims_payments == 0))
   expect_equal(unname(result_leer$large_ibnr_payments["2021", "2022"]), 50)

   # E-F03 mit aktivem XL: auch ohne bekannte Grossschaeden wird der IBNR-XL-Anteil
   # korrekt aggregiert (leere Historienmatrix).
   leere_sim_xl <- leere_sim
   leere_sim_xl[1, 1, 6] <- 20
   leere_re <- data.frame(Origin_year = c(2021L, 2020L), Priority = 0,
                          Limit = 1e9, Base_year = 0L,
                          Margin_type = "none", Margin = 0,
                          Quota_share = c(0.5, 0.1))
   leere_hist <- matrix(0, nrow = 0, ncol = 2,
                        dimnames = list(character(0), c("2020", "2021")))
   result_leer_xl <- agg(sim_result = leere_sim_xl,
                         large_claims_list = data.frame(
                            Claim_id = character(0), Origin_year = integer(0)),
                         large_extended_claims_data = leere_daten,
                         history = leere_hist, reinsurance = leere_re,
                         indices = leere_indices,
                         first_orig_year = 2020L, last_orig_year = 2021L)
   expect_equal(unname(result_leer_xl$large_ceded_xl_payments["2021", "2022"]), 20)
})

test_that("Kombiniert: D-F06 und D-F07 wirken gemeinsam", {
   k <- geladene_korrekturen()
   future <- get("generate_small_claims_future_annuities_v", envir = k$env)
   small_claims_reserved <- matrix(1000, nrow = 1, ncol = 1,
                                   dimnames = list("2023", "2023"))
   indices <- data.frame(Calendar_year = 2020:2030, Transition_factor = 1)
   attr(indices, "index_year") <- 2023L
   parameters <- list(factors_additive_method = 0.5,
                      mean_small_claims_annuity = c(100, rep(0, 129)))
   expect_error(do.call(future, list(parameters, small_claims_reserved, indices)),
                "mindestens zwei Anfall- und Abwicklungsjahre")

   # D-F07: zwei Indexjahre muessen dasselbe Ergebnis liefern
   reserved2 <- matrix(c(10000, 0, 0, 10000), 2, 2,
                       dimnames = list(c("2020", "2021"),
                                       c("2020", "2021")))
   parameters2 <- list(factors_additive_method = c(0, 1),
                       mean_small_claims_annuity = c(100, rep(0, 129)))
   basis <- data.frame(Calendar_year = 2015:2275,
                       Index_gross = 0.02, Index_re = 0)
   idx_2020 <- add_transition_factor(basis, 2020L)
   idx_2021 <- add_transition_factor(basis, 2021L)
   res_2020 <- future(parameters2, reserved2, idx_2020)
   res_2021 <- future(parameters2, reserved2, idx_2021)
   expect_true(sum(abs(res_2020)) > 0)
   expect_equal(res_2020, res_2021, tolerance = 1e-8)
})

test_that("Kombiniert: E-F04, E-F05 und E-V01 wirken gemeinsam", {
   k <- geladene_korrekturen()
   indices_ok_v <- get("indices_ok_v", envir = k$env)
   expect_identical(indices_ok_v(NULL, 1989, 2023), FALSE)

   indices_bad <- data.frame(Calendar_year = 1989:2273, Index_gross = 0.02)
   attr(indices_bad, "index_year") <- 2022
   expect_false(indices_ok_v(indices_bad, 1989, 2023))

   indices_unsorted <- data.frame(Calendar_year = 1989:2273,
                                  Index_gross = 0.02, Index_re = 0.01)
   attr(indices_unsorted, "index_year") <- 2022
   indices_unsorted <- indices_unsorted[c(2, 1, 3:nrow(indices_unsorted)), ]
   expect_false(indices_ok_v(indices_unsorted, 1989, 2023))
   expect_true(indices_ok_v(indices_xmpl, 1989, 2023))
})

test_that("Validierung: Positionskorrekturen weisen fehlende oder doppelte Jahre ab", {
   k <- geladene_korrekturen()
   ibr <- get("get_expected_ibnr_numbers_v", envir = k$env)
   add_mod <- data.frame(Dev_year = 1:4,
                         Ibnr_numbers = c(10L, 5L, 2L, 1L),
                         Sum_of_exposures = c(400L, 400L, 400L, 400L),
                         Factor = c(0.025, 0.0125, 0.005, 0.0025))
   exposure <- data.frame(Origin_year = 2020:2023,
                          Exposure = c(1000, 1200, 1500, 1900))
   expect_error(ibr(add_mod, exposure[c(1, 3, 4), ]), "without gaps")
   expect_error(ibr(add_mod, rbind(exposure, exposure[1, ])), "at most once")

   small <- get("compute_small_claims_v", envir = k$env)
   dimnames_3 <- list(as.character(2020:2022), as.character(2020:2022))
   paid <- matrix(c(100, 0, 0, 110, 120, 0, 130, 140, 150), 3, 3,
                  dimnames = dimnames_3)
   z <- matrix(0, 3, 3, dimnames = dimnames_3)
   large_results <- list(large_claims_payments = z, large_claims_reserved = z,
                         large_known_annuities_payments = z,
                         large_annuities_reserved = z)
   special_results <- list(special_claims_payments = z,
                           special_claims_reserved = z,
                           special_annuities_payments = z,
                           special_annuities_reserved = z)
   idx <- data.frame(Calendar_year = 2015:2030, Transition_factor = 1)
   attr(idx, "index_year") <- 2022L
   inputs <- list(first_orig_year = 2020L, last_orig_year = 2022L,
                  indices = idx, all_claims_paid = paid,
                  all_claims_reserved = z,
                  large_claims_list = data.frame(Claim_id = character(0),
                                                 Large_since = integer(0)),
                  large_claims_results = large_results,
                  special_claims = data.frame(Claim_id = character(0)),
                  special_claims_results = special_results,
                  reinsurance = data.frame(Origin_year = 2020:2022,
                                           Quota_share = c(0.1, 0.2, 0.3)))
   ohne_2021 <- inputs
   ohne_2021$reinsurance <- inputs$reinsurance[
      inputs$reinsurance$Origin_year != 2021L, , drop = FALSE]
   expect_error(do.call(small, ohne_2021), "one non-missing Quota_share")
   doppelt <- inputs
   doppelt$reinsurance <- rbind(inputs$reinsurance,
                                inputs$reinsurance[1, , drop = FALSE])
   expect_error(do.call(small, doppelt), "at most once")
})

test_that("Validierung: reinsurance_ok_v weist AAD/AAL-Spalten ab", {
   k <- geladene_korrekturen()
   reinsurance_ok_v <- get("reinsurance_ok_v", envir = k$env)
   expect_true(reinsurance_ok_v(reinsurance_xmpl, indices_xmpl, 1989, 2023))
   mit_aad <- reinsurance_xmpl
   mit_aad$AAD <- 0
   expect_false(reinsurance_ok_v(mit_aad, indices_xmpl, 1989, 2023))
   mit_aal <- reinsurance_xmpl
   mit_aal$Annual_aggregate_limit <- 1e9
   expect_false(reinsurance_ok_v(mit_aal, indices_xmpl, 1989, 2023))
   mit_aad_amount <- reinsurance_xmpl
   mit_aad_amount$AAD_amount <- 0
   expect_false(reinsurance_ok_v(mit_aad_amount, indices_xmpl, 1989, 2023))
   mit_aal_amount <- reinsurance_xmpl
   mit_aal_amount$AAL_amount <- 0
   expect_false(reinsurance_ok_v(mit_aal_amount, indices_xmpl, 1989, 2023))
})
