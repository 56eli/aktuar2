library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M3.R"))
source(file.path(root, "methode", "M4.R"))
source(file.path(root, "methode", "M5.R"))
source(file.path(root, "methode", "M6.R"))
source(file.path(root, "methode", "Validierung.R"))
source(file.path(root, "methode", "Realdaten_Kalibrierung.R"))

test_that("Realdaten-Kalibrierung: Proxy-Helfer kennzeichnen FR/Proxy-only", {
   label <- sicr_proxy_portfolio_label()
   expect_match(label, "freclaimset3fire9207", fixed = TRUE)
   expect_match(label, "FR/Proxy-only", fixed = TRUE)
   expect_match(label, "Renten/RV deaktiviert", fixed = TRUE)

   base <- sicr_proxy_base(
      claims_data = minimal_claims_data_xmpl,
      historic_indices = historic_indices_xmpl,
      exposure = exposure_xmpl,
      valuation_year = 2022L,
      index_year = 2022L,
      first_orig_year = 1989L,
      last_orig_year = 2023L,
      years_for_pools = 2014:2023,
      years_for_ibnr_pools = 2014:2023
   )
   expect_equal(base$first_orig_year, 1989L)
   expect_equal(base$last_orig_year, 2023L)
   expect_equal(base$index_year, 2022L)
   expect_null(base$pool_of_annuities)
   expect_null(base$active_annuities)
   expect_null(base$age_shift)
   expect_null(base$mortality)
   expect_null(base$reinsurance)

   validierung <- sicr_validate(base)
   expect_true(validierung$valid)
   expect_equal(validierung$n_errors, 0L)
   expect_true(all(validierung$checks$passed))
   expect_true(validierung$checks$passed[
      validierung$checks$check == "parameter_pflichtfelder"
   ])
   expect_true(validierung$checks$passed[
      validierung$checks$check == "eingabe_pool_of_annuities"
   ])

   jahr <- sicr_proxy_year_base(base, 2022L)
   expect_equal(jahr$last_orig_year, 2022L)
   expect_true(all(jahr$claims_data$Calendar_year <= 2022L))
   expect_true(all(jahr$historic_indices$Calendar_year <= 2022L))
   expect_true(all(jahr$exposure$Origin_year <= 2022L))
   expect_true(all(jahr$years_for_pools <= 2022L))
   expect_true(all(jahr$years_for_ibnr_pools <= 2022L))
   expect_null(jahr$pool_of_annuities)
   expect_null(jahr$reinsurance)

   scen <- sicr_proxy_m5_scenarios(17L, 50L)
   expect_equal(names(scen),
                c("M_low", "M_high", "T_low", "T_high", "tail_fast",
                  "tail_slow", "tail_exponential"))
   expect_false(any(c("annuity_tail_separate", "age_shift_longevity",
                      "age_shift_adverse", "generation_longevity",
                      "generation_adverse", "mortality_longevity",
                      "mortality_adverse") %in% names(scen)))
   expect_equal(scen$M_low$start_of_tail, 15L)
   expect_equal(scen$M_high$start_of_tail, 19L)
   expect_equal(scen$T_low$end_of_tail, 40L)
   expect_equal(scen$T_high$end_of_tail, 60L)

   df <- data.frame(
      Origin_year = c(2000L, 2000L, 2001L),
      Calendar_year = c(2000L, 2001L, 2001L),
      Cl_payment_cal = c(10, 5, 7),
      Cl_reserve = c(2, 1, 3),
      stringsAsFactors = FALSE
   )
   tri <- sicr_proxy_ultimate_triangles(df, 2000L, 2001L)
   erwartet_paid <- matrix(c(10, 5, 0, 7), nrow = 2L, byrow = TRUE,
                           dimnames = list(c("2000", "2001"),
                                           c("2000", "2001")))
   erwartet_res <- matrix(c(2, 1, 0, 3), nrow = 2L, byrow = TRUE,
                          dimnames = list(c("2000", "2001"),
                                          c("2000", "2001")))
   expect_equal(tri$paid$claims, erwartet_paid)
   expect_equal(tri$reserved$claims, erwartet_res)
   expect_error(sicr_proxy_base(minimal_claims_data_xmpl,
                                historic_indices_xmpl, exposure_xmpl,
                                valuation_year = 2023L, index_year = 2023L,
                                first_orig_year = 1989L,
                                last_orig_year = 2023L),
                "valuation_year")
})

test_that("Realdaten-Kalibrierung: M2-M6 akzeptieren NULL-Renten/RV", {
   claims <- minimal_claims_data_xmpl
   claims$An_payment_cal <- 0
   claims$An_reserve <- 0
   base <- sicr_proxy_base(
      claims_data = claims,
      historic_indices = historic_indices_xmpl,
      exposure = exposure_xmpl,
      valuation_year = 2022L,
      index_year = 2022L,
      first_orig_year = 1989L,
      last_orig_year = 2023L,
      years_for_pools = 2014:2023,
      years_for_ibnr_pools = 2014:2023
   )
   case <- sicr_scenario_build(base)
   expect_true(is.list(case))
   expect_null(case$config$pool_of_annuities)
   expect_null(case$config$active_annuities)
   expect_null(case$config$reinsurance)
   expect_true(NROW(case$large_claims_list) > 0L)

   m4 <- sicr_pool_threshold_calibration(
      base,
      variants = list(adaptive = list(
         adaptive_target_rel_se = 0.5,
         adaptive_pretail_tail_target_rel_se = 0.5
      )),
      n = 1L, seed = 123L, valuation_year = 2022L, views = "claims"
   )
   expect_true(is.data.frame(m4$coverage))
   expect_true(nrow(m4$coverage) > 0L)
   expect_true(all(m4$coverage$view == "claims"))
   expect_true(all(is.finite(m4$coverage$coverage_50)))

   m5 <- sicr_tail_calibration_diagnostic(
      base,
      scenarios = sicr_proxy_m5_scenarios(base$start_of_tail,
                                          base$end_of_tail),
      n = 1L, seed = 123L, valuation_year = 2022L, horizons = 1L,
      views = "claims", data_origin = "real",
      portfolio_label = sicr_proxy_portfolio_label()
   )
   expect_equal(m5$metadata$data_origin, "real")
   expect_equal(m5$portfolio_label, sicr_proxy_portfolio_label())
   expect_equal(unique(m5$coverage$view), "claims")
   expect_true(all(c("baseline", "M_low", "tail_fast") %in%
                      unique(m5$coverage$scenario)))
   expect_equal(m5$metadata$default_changed, FALSE)

   m6 <- sicr_count_calibration_diagnostic(
      base,
      valuation_year = 2022L, n = 1L, seed = 123L,
      count_seed = 100123L,
      variants = list(
         baseline = list(alpha_method = "moments", cell_pooling = "none",
                         cell_pool_width = 1L, dispersion_alpha = 0.05),
         pooling = list(alpha_method = "moments",
                        cell_pooling = "origin_cohort",
                        cell_pool_width = 2L, dispersion_alpha = 0.05)
      ),
      data_origin = "real",
      portfolio_label = sicr_proxy_portfolio_label()
   )
   expect_equal(m6$metadata$data_origin, "real")
   expect_equal(m6$portfolio_label, sicr_proxy_portfolio_label())
   expect_equal(nrow(m6$ranking), 2L)
   expect_true(all(is.finite(m6$ranking$score)))
   expect_equal(m6$metadata$default_changed, FALSE)
   expect_true(all(c("count", "gross") %in% unique(m6$coverage$view)))
})

test_that("Realdaten-Kalibrierung: versionierte Proxy-Ergebnisse sind gekennzeichnet", {
   prefix <- file.path(root, "ergebnisse",
                       "methode_kalibrierung_casdatasets_fire")
   dateien <- c(
      "m3_ultimate.csv", "m3_ultimate_summary.csv",
      "m3_benchmark_calibration.csv", "m3_coverage.csv",
      "m4_coverage.csv", "m4_ranking.csv", "m4_pool_summary.csv",
      "m5_coverage.csv", "m5_ranking.csv", "m5_topics.csv",
      "m5_recommendation.csv",
      "m6_coverage.csv", "m6_ranking.csv", "m6_ranking_method.csv",
      "m6_models.csv", "m6_topics.csv", "m6_recommendation.csv",
      "metadata.csv"
   )
   for (d in dateien) {
      pfad <- paste0(prefix, "_", d)
      expect_true(file.exists(pfad), info = d)
      if (!file.exists(pfad)) next
      df <- utils::read.csv(pfad, stringsAsFactors = FALSE,
                            check.names = FALSE)
      expect_true(nrow(df) >= 1L, info = d)
      expect_true(all(df$data_origin == "real"), info = d)
      expect_true(all(grepl("FR/Proxy-only", df$portfolio_label,
                            fixed = TRUE)), info = d)
      expect_true(all(grepl("freclaimset3fire9207", df$portfolio_label,
                            fixed = TRUE)), info = d)
      expect_true(all(df$proxy_only %in% TRUE), info = d)
      expect_false(any(grepl("FRF3F-", unlist(df), fixed = TRUE)),
                   info = d)
      expect_lt(file.info(pfad)$size, 200000)
   }

   meta <- utils::read.csv(paste0(prefix, "_metadata.csv"),
                           stringsAsFactors = FALSE, check.names = FALSE)
   expect_equal(nrow(meta), 1L)
   expect_equal(meta$data_origin, "real")
   expect_equal(meta$proxy_only, TRUE)
   expect_equal(meta$annuities_enabled, FALSE)
   expect_equal(meta$reinsurance_enabled, FALSE)
   expect_equal(meta$mortality_enabled, FALSE)
   expect_equal(meta$age_shift_enabled, FALSE)
   expect_equal(meta$source_claims_sha256,
                "46356aa465bbc54b3c712ee8c97e77f5d74b121546407a73f628a5b8519884df")
   expect_equal(meta$source_indices_sha256,
                "7127796f8517862dfc341c9bb2aa9e94a68398be0f1f789ee73a1e0955621ea0")
   expect_equal(meta$source_exposure_sha256,
                "766c7b20c547ea183db8a2addbad0d9c16688d7f1a8188c0f530bcdcf081cf0c")
   expect_equal(meta$source_claims_rows, 105579L)
   expect_equal(meta$source_claims_claims, 58056L)
   expect_equal(meta$first_orig_year, 1992L)
   expect_equal(meta$last_orig_year, 2007L)
   expect_equal(meta$valuation_year, 2006L)
   expect_equal(meta$backtest_year, 2007L)
   expect_equal(meta$index_year, 2006L)
   expect_equal(meta$n, 2L)
   expect_equal(meta$seed, 42L)
   expect_equal(meta$count_seed, 100042L)
   expect_equal(meta$default_changed, FALSE)
   expect_equal(meta$calibration_status,
                "public_realdata_proxy_only_fr")
   expect_match(meta$limitations, "Proxy", fixed = TRUE)
   expect_match(meta$limitations, "keine deutsche Realkalibrierung",
                fixed = TRUE)
})

test_that("Realdaten-Kalibrierung: Doku nennt Hashes, Proxy-Grenzen und Tabellen", {
   lies <- function(pfad) {
      paste(readLines(pfad, warn = FALSE, encoding = "UTF-8"),
            collapse = "\n")
   }
   realdaten <- lies(file.path(root, "methode", "Realdaten.md"))
   methode <- lies(file.path(root, "methode", "README.md"))
   for (text in list(realdaten, methode)) {
      expect_match(text, "FR/Proxy-only", fixed = TRUE)
      expect_match(text, "freclaimset3fire9207", fixed = TRUE)
      expect_match(text, "46356aa465bbc54b3c712ee8c97e77f5d74b121546407a73f628a5b8519884df",
                   fixed = TRUE)
      expect_match(text, "methode_kalibrierung_casdatasets_fire",
                   fixed = TRUE)
      expect_match(text, "skripte/methode_kalibrierung_casdatasets.R",
                   fixed = TRUE)
   }
   expect_match(realdaten, "Renten/RV", fixed = TRUE)
   expect_false(grepl("Realdaten-Kalibrierung zurückgestellt", methode,
                      fixed = TRUE))
})
