library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Simulation.R"))
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M5.R"))
source(file.path(root, "methode", "Geschwindigkeit.R"))

hotspot_indices <- function(base) {
   sicr::add_transition_factor(
      sicr::expand_historic_indices(
         base$historic_indices,
         first_orig_year = base$first_orig_year,
         last_orig_year = base$last_orig_year,
         index_gross_future = base$index_gross_future,
         index_re_future = base$index_re_future
      ),
      index_year = base$index_year
   )
}

test_that("Hotspots: sicr_add_missing_years entspricht sicr::add_missing_years", {
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      red <- sicr::reduce_data(base$claims_data, hotspot_indices(base),
                               base$threshold)
      expect_identical(
         sicr_add_missing_years(red, base$last_orig_year),
         sicr::add_missing_years(red, base$last_orig_year),
         info = datensatz
      )
   }

   # Unsortierte Eingabe, fehlende Jahre und NA-Zahlungen werden wie in der
   # Paketfunktion behandelt (inklusive erster Auftretensreihenfolge).
   x <- data.frame(
      Claim_id = c("b", "a", "b", "a"),
      Origin_year = c(2020L, 2020L, 2020L, 2020L),
      Calendar_year = c(2020, 2021, 2020, 2020),
      Cl_payment_cal = c(NA_real_, 1, 2, 3),
      Cl_reserve = c(4, NA_real_, 6, 7),
      An_payment_cal = c(0, 0, NA_real_, 9),
      An_reserve = c(1, 2, 3, 4),
      stringsAsFactors = FALSE
   )
   # dplyr-/tibble-Attributreihenfolge wie im dplyr-Pipeline-Ergebnis, damit
   # die Fast-Pfad-Pruefungen und die Reihenfolge tatsaechlich durchlaufen.
   attributes(x) <- attributes(x)[c("names", "row.names", "class")]
   expect_identical(names(attributes(x)),
                    c("names", "row.names", "class"))
   expect_identical(
      sicr_add_missing_years(x, 2022L),
      sicr::add_missing_years(x, 2022L)
   )
   expect_identical(
      sicr_add_missing_years(x[0, , drop = FALSE], 2022L),
      sicr::add_missing_years(x[0, , drop = FALSE], 2022L)
   )
   # Rueckfall auf die Paketfunktion bei Zusatzspalte und doppelten Schluesseln.
   x_extra <- x
   x_extra$Zusatz <- seq_len(nrow(x))
   expect_identical(
      sicr_add_missing_years(x_extra, 2022L),
      sicr::add_missing_years(x_extra, 2022L)
   )
   x_dup <- rbind(x, x[1L, , drop = FALSE])
   expect_identical(
      sicr_add_missing_years(x_dup, 2022L),
      sicr::add_missing_years(x_dup, 2022L)
   )
   # Mehr als ein Origin_year je Claim_id: der Join-Schluessel muss auch
   # Origin_year enthalten, sonst greift die fruehere Origin auf eine
   # Zahlung der spaeteren Origin zu.
   multi_origin <- data.frame(
      Claim_id = c("a", "a"),
      Origin_year = c(2020L, 2021L),
      Calendar_year = c(2020, 2022),
      Cl_payment_cal = c(0, 2),
      Cl_reserve = c(0, 0),
      An_payment_cal = c(0, 0),
      An_reserve = c(0, 0),
      stringsAsFactors = FALSE
   )
   attributes(multi_origin) <-
      attributes(multi_origin)[c("names", "row.names", "class")]
   expect_identical(
      sicr_add_missing_years(multi_origin, 2022L),
      sicr::add_missing_years(multi_origin, 2022L)
   )
   expect_null(sicr_add_missing_years(NULL, 2022L))
   expect_error(sicr_add_missing_years(1:3, 2022L))
})

test_that("Hotspots: sicr_generate_pools entspricht sicr::generate_pools", {
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      indices <- hotspot_indices(base)
      extended <- sicr_prepare_data(
         base$claims_data, indices, base$threshold,
         base$first_orig_year, base$last_orig_year,
         base$expected_year_of_growing_large, base$reserve_classes,
         base$pool_of_annuities
      )
      args <- list(
         extended_claims_data = extended,
         reserve_classes = base$reserve_classes,
         years_for_pools = base$years_for_pools,
         start_of_tail = base$start_of_tail,
         end_of_tail = base$end_of_tail,
         lower_outlier_limit = base$lower_outlier_limit,
         upper_outlier_limit = base$upper_outlier_limit,
         pool_of_annuities = base$pool_of_annuities
      )
      expect_identical(
         do.call(sicr_generate_pools, args),
         do.call(sicr::generate_pools, args),
         info = datensatz
      )
   }

   base <- sicr_benchmark_base("minimal")
   indices <- hotspot_indices(base)
   extended <- sicr_prepare_data(
      base$claims_data, indices, base$threshold,
      base$first_orig_year, base$last_orig_year,
      base$expected_year_of_growing_large, base$reserve_classes,
      base$pool_of_annuities
   )
   varianten <- list(
      outlier = list(lower_outlier_limit = -1,
                     upper_outlier_limit = 100000),
      jahre = list(years_for_pools = c(2014L, 2016L, 2021L)),
      leer = list(years_for_pools = 1900L),
      kurzer_tail = list(start_of_tail = 3L, end_of_tail = 4L),
      fallback_tail = list(start_of_tail = 2L, end_of_tail = 4L)
   )
   for (nm in names(varianten)) {
      args <- list(
         extended_claims_data = extended,
         reserve_classes = base$reserve_classes,
         years_for_pools = base$years_for_pools,
         start_of_tail = base$start_of_tail,
         end_of_tail = base$end_of_tail,
         lower_outlier_limit = base$lower_outlier_limit,
         upper_outlier_limit = base$upper_outlier_limit,
         pool_of_annuities = base$pool_of_annuities
      )
      args[names(varianten[[nm]])] <- varianten[[nm]]
      expect_identical(
         do.call(sicr_generate_pools, args),
         do.call(sicr::generate_pools, args),
         info = nm
      )
   }
   # Leerer Datensatz: Dummy-Zellen und Attribute wie in der Paketfunktion.
   args_leer <- list(
      extended_claims_data = extended[0, , drop = FALSE],
      reserve_classes = base$reserve_classes,
      years_for_pools = base$years_for_pools,
      start_of_tail = base$start_of_tail,
      end_of_tail = base$end_of_tail,
      lower_outlier_limit = base$lower_outlier_limit,
      upper_outlier_limit = base$upper_outlier_limit,
      pool_of_annuities = base$pool_of_annuities
   )
   expect_identical(
      do.call(sicr_generate_pools, args_leer),
      do.call(sicr::generate_pools, args_leer)
   )
   expect_error(sicr_generate_pools(
      extended_claims_data = extended[, setdiff(
         names(extended), "Ind_cl_payment_cal"
      ), drop = FALSE],
      reserve_classes = base$reserve_classes,
      years_for_pools = base$years_for_pools,
      start_of_tail = base$start_of_tail,
      end_of_tail = base$end_of_tail,
      lower_outlier_limit = base$lower_outlier_limit,
      upper_outlier_limit = base$upper_outlier_limit,
      pool_of_annuities = base$pool_of_annuities
   ))
})

test_that("Hotspots: Fast-Pfade sind eingebunden und bitgleich", {
   klon <- .sicr_prepare_data_clone()
   expect_identical(environment(klon)$add_missing_years,
                    sicr_add_missing_years)

   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      indices <- hotspot_indices(base)
      args <- list(
         claims_data = base$claims_data,
         indices = indices,
         threshold = base$threshold,
         first_orig_year = base$first_orig_year,
         last_orig_year = base$last_orig_year,
         expected_year_of_growing_large =
            base$expected_year_of_growing_large,
         reserve_classes = base$reserve_classes,
         pool_of_annuities = base$pool_of_annuities
      )
      expect_identical(
         do.call(sicr_prepare_data, args),
         do.call(sicr::prepare_data, args),
         info = datensatz
      )
   }

   # sicr_scenario_build() ruft den schnellen Pools-Wrapper auf.
   base <- sicr_benchmark_base("minimal")
   ziel <- environment(sicr_scenario_build)
   alt <- get("sicr_generate_pools", envir = ziel, inherits = TRUE)
   zaehler <- 0L
   assign("sicr_generate_pools", function(...) {
      zaehler <<- zaehler + 1L
      alt(...)
   }, envir = ziel)
   on.exit(assign("sicr_generate_pools", alt, envir = ziel), add = TRUE)
   fall <- sicr_scenario_build(base)
   expect_gt(zaehler, 0L)

   indices <- hotspot_indices(base)
   extended <- sicr::prepare_data(
      base$claims_data, indices, base$threshold,
      base$first_orig_year, base$last_orig_year,
      base$expected_year_of_growing_large, base$reserve_classes,
      base$pool_of_annuities
   )
   pools_ref <- sicr::generate_pools(
      extended_claims_data = extended,
      reserve_classes = base$reserve_classes,
      years_for_pools = base$years_for_pools,
      start_of_tail = as.integer(base$start_of_tail),
      end_of_tail = as.integer(base$end_of_tail),
      lower_outlier_limit = base$lower_outlier_limit,
      upper_outlier_limit = base$upper_outlier_limit,
      pool_of_annuities = base$pool_of_annuities
   )
   expect_identical(fall$pools, pools_ref)
   expect_identical(fall$extended, extended)
})
