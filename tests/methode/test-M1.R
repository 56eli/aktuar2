library(testthat)
library(sicr)

source(file.path(Sys.getenv("AKTUAR_ROOT", "../.."), "methode", "M1.R"))

baue_minimal_beispiel <- function() {
   first_orig_year <- 1989L
   last_orig_year <- 2023L
   reserve_classes <- c(1, 200001, 400001, 700001, 1400001)
   indices <- add_transition_factor(
      expand_historic_indices(historic_indices_xmpl,
                              first_orig_year = first_orig_year,
                              last_orig_year = last_orig_year,
                              index_gross_future = 0.03,
                              index_re_future = 0.02),
      index_year = 2022L)
   extended <- prepare_data(claims_data = minimal_claims_data_xmpl,
                            indices = indices,
                            threshold = 400000,
                            first_orig_year = first_orig_year,
                            last_orig_year = last_orig_year,
                            expected_year_of_growing_large = 3,
                            reserve_classes = reserve_classes,
                            pool_of_annuities = minimal_pool_of_annuities_xmpl)
   pools <- generate_pools(extended_claims_data = extended,
                           reserve_classes = reserve_classes,
                           years_for_pools = 2014:2023,
                           start_of_tail = 17,
                           end_of_tail = 50,
                           lower_outlier_limit = -Inf,
                           upper_outlier_limit = Inf,
                           pool_of_annuities = minimal_pool_of_annuities_xmpl)
   list(
      large_claims_list = generate_claims_list(extended, first_orig_year,
                                               last_orig_year),
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      pools = pools,
      indices = indices,
      history = generate_history_per_claim(extended, "Cl_payment_cal",
                                           first_orig_year, last_orig_year),
      reinsurance = reinsurance_xmpl,
      exposure = exposure_xmpl,
      years_for_ibnr_pools = 2014:2023
   )
}

test_that("M1: sicr_realisations() entspricht sicr(n = 1) je Realisation", {
   b <- baue_minimal_beispiel()
   r <- do.call(sicr_realisations, c(b, list(n = 2L, seed = 77L,
                                             progress = FALSE)))

   direkt <- sicr(n = 1L, large_claims_list = b$large_claims_list,
                  first_orig_year = b$first_orig_year,
                  last_orig_year = b$last_orig_year,
                  pools = b$pools, indices = b$indices,
                  history = b$history, reinsurance = b$reinsurance,
                  exposure = b$exposure,
                  years_for_ibnr_pools = b$years_for_ibnr_pools,
                  seed = 77L, progress = FALSE, summary = FALSE)

   expect_equal(r$n, 2L)
   expect_equal(r$seed_range, c(77L, 78L))
   expect_equal(nrow(r$totals), 2L)
   expect_equal(r$totals$gross[1], sum(direkt[, , "Gross_sum"]))
   expect_equal(r$totals$ceded[1], sum(direkt[, , "Reinsurance_sum"]))
   expect_true(all(r$totals$ceded > 0))
   expect_equal(r$totals$net, r$totals$gross - r$totals$ceded)
   expect_equal(r$totals$ceded_xl[1], sum(direkt[, , "Reinsurance_xl"]))
   expect_equal(r$totals$ceded_quota[1],
                sum(direkt[, , "Reinsurance_quota_share"]))

   # Bestandteile summieren sich zur Gesamtsumme
   expect_equal(unname(rowSums(r$by_origin_year$gross)), r$totals$gross)
   expect_equal(unname(rowSums(r$by_origin_year$ceded)), r$totals$ceded)
   expect_equal(unname(rowSums(r$by_origin_year$net)), r$totals$net)
   expect_equal(unname(rowSums(r$by_calendar_year$gross)), r$totals$gross)
   expect_equal(unname(rowSums(r$by_calendar_year$ceded)), r$totals$ceded)
   expect_equal(unname(rowSums(r$by_calendar_year$net)), r$totals$net)

   # Anfalljahre: Labels und Werte inklusive IBNR-Zeilen
   ibnr_list <- attr(direkt, "ibnr_list")
   expect_true(NROW(ibnr_list) > 0L)
   row_origins <- c(as.integer(b$large_claims_list$Origin_year),
                    as.integer(ibnr_list$Origin_year))
   expect_equal(length(row_origins), NROW(direkt))
   expect_equal(colnames(r$by_origin_year$gross),
                as.character(sort(unique(row_origins))))
   erwartet_gross <- tapply(rowSums(direkt[, , "Gross_sum"]), row_origins, sum)
   erwartet_ceded <- tapply(rowSums(direkt[, , "Reinsurance_sum"]),
                            row_origins, sum)
   expect_equal(unname(r$by_origin_year$gross[1, names(erwartet_gross)]),
                unname(as.numeric(erwartet_gross)))
   expect_equal(unname(r$by_origin_year$ceded[1, names(erwartet_ceded)]),
                unname(as.numeric(erwartet_ceded)))

   # Kalendersummen der ersten Realisation stimmen mit sicr()-Matrix ueberein
   expect_equal(unname(colSums(direkt[, , "Gross_sum"])),
                unname(r$by_calendar_year$gross[1, ]))
   expect_equal(unname(colSums(direkt[, , "Reinsurance_sum"])),
                unname(r$by_calendar_year$ceded[1, ]))

   # Gleicher Seed liefert dasselbe Ergebnis
   r2 <- do.call(sicr_realisations, c(b, list(n = 2L, seed = 77L,
                                              progress = FALSE)))
   expect_equal(r$totals, r2$totals)
   expect_equal(r$by_origin_year, r2$by_origin_year)
   expect_equal(r$by_calendar_year, r2$by_calendar_year)

   expect_error(do.call(sicr_realisations, c(b, list(n = 0L))), "positive")
   expect_error(do.call(sicr_realisations, c(b, list(n = 1.5))), "positive")
})

test_that("M1: risk_measures() berechnet Quantile, TVaR und Unterdeckung", {
   x <- c(10, 20, 30, 40, 50)
   rm <- risk_measures(x, probs = c(0.5, 0.9), reference = 35,
                       n_boot = 50L, seed = 3L)

   expect_s3_class(rm, "data.frame")
   expect_equal(rm$value[rm$measure == "mean"], 30)
   expect_equal(rm$value[rm$measure == "VaR" & rm$level == 0.5], 30)
   expect_equal(rm$value[rm$measure == "VaR" & rm$level == 0.9], 46)
   expect_equal(rm$value[rm$measure == "TVaR" & rm$level == 0.5], 40)
   expect_equal(rm$value[rm$measure == "TVaR" & rm$level == 0.9], 50)
   expect_equal(rm$value[rm$measure == "underfunding_probability"], 0.4)
   expect_true(all(rm$mc_se >= 0, na.rm = TRUE))
   expect_equal(attr(rm, "reference"), 35)
   expect_equal(attr(rm, "n"), 5L)

   # Bootstrap-Seed ist reproduzierbar und wirkt nur innerhalb des Aufrufs
   set.seed(999)
   vorher <- .Random.seed
   rm2 <- risk_measures(x, probs = c(0.5, 0.9), reference = 35,
                        n_boot = 50L, seed = 3L)
   expect_equal(rm$mc_se, rm2$mc_se)
   expect_equal(.Random.seed, vorher)

   # Ohne Bootstrap ist der MC-Fehler der Quantile nicht geschaetzt
   rm0 <- risk_measures(x, probs = 0.5, n_boot = 0L)
   expect_true(is.na(rm0$mc_se[rm0$measure == "VaR"]))
   expect_true(is.na(rm0$mc_se[rm0$measure == "TVaR"]))

   expect_error(risk_measures(numeric(0)), "endlichen")
   expect_error(risk_measures(c(1, NA)), "endlichen")
   expect_error(risk_measures(x, probs = 1), "Bereich")
   expect_error(risk_measures(x, reference = NA_real_), "reference")
   expect_error(risk_measures(x, n_boot = -1), "n_boot")
})

test_that("M1: sicr_risk_report() weist brutto, zediert und netto aus", {
   b <- baue_minimal_beispiel()
   r <- do.call(sicr_realisations, c(b, list(n = 3L, seed = 5L,
                                             progress = FALSE)))
   rep <- sicr_risk_report(r, views = c("gross", "net"),
                           probs = c(0.5, 0.9), n_boot = 20L, seed = 1L)

   expect_true(all(c("gross", "net") %in% rep$view))
   expect_false("ceded" %in% rep$view)
   expect_equal(nrow(rep), 2L * 6L)
   expect_true(all(is.finite(rep$value)))
   expect_error(sicr_risk_report(list(), views = "gross"),
                "sicr_realisations")
})
