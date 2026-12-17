library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
source(file.path(root, "methode", "Geschwindigkeit.R"))

test_that("Geschwindigkeit: Basis und feste Seed-Parameter sind deterministisch", {
   minimal <- sicr_benchmark_base("minimal")
   voll <- sicr_benchmark_base("full")
   erwartet <- c("claims_data", "historic_indices", "first_orig_year",
                 "last_orig_year", "threshold", "expected_year_of_growing_large",
                 "reserve_classes", "pool_of_annuities", "index_year",
                 "index_gross_future", "index_re_future", "years_for_pools",
                 "years_for_ibnr_pools", "start_of_tail", "end_of_tail",
                 "lower_outlier_limit", "upper_outlier_limit", "exposure",
                 "active_annuities", "age_shift", "mortality", "reinsurance")
   expect_true(all(erwartet %in% names(minimal)))
   expect_true(all(erwartet %in% names(voll)))
   expect_lt(nrow(minimal$claims_data), nrow(voll$claims_data))
   expect_equal(minimal$index_year, 2022L)
   expect_equal(voll$threshold, 400000)

   parameter <- .geschwindigkeit_report_args("minimal", seed = 42L)
   expect_equal(parameter$seed, 42L)
   expect_equal(parameter$argumente$n, 5L)
   expect_equal(parameter$argumente$n_boot, 5L)
   expect_equal(parameter$argumente$n_scenario, 2L)
   expect_equal(parameter$argumente$seed, 42L)
   expect_equal(parameter$argumente$process_seed, 42L)
   expect_equal(parameter$argumente$scenario_seed, 42L)
   expect_equal(parameter$argumente$backtest$seed, 42L)
   expect_equal(parameter$argumente$backtest$n, 5L)
   expect_equal(parameter$argumente$backtest$specs$vy2020$base_overrides$index_year,
                2020L)

   voll_parameter <- .geschwindigkeit_report_args(
      "full", n = 3L, n_boot = 2L, n_scenario = 4L, seed = 7L,
      backtest = FALSE
   )
   expect_equal(voll_parameter$argumente$n, 3L)
   expect_equal(voll_parameter$argumente$n_boot, 2L)
   expect_equal(voll_parameter$argumente$n_scenario, 4L)
   expect_null(voll_parameter$argumente$backtest)
   expect_false(voll_parameter$backtest)

   expect_error(sicr_benchmark_base("unbekannt"), "arg")
   expect_error(.geschwindigkeit_report_args("minimal", n = 0L), "n muss")
   expect_error(.geschwindigkeit_report_args("minimal", seed = -1L), "seed muss")
   expect_error(.geschwindigkeit_report_args("full", n_boot = 1.5), "n_boot muss")
})

test_that("Geschwindigkeit: Profil liefert Funktionszeiten aus Rprof", {
   langsam <- function() {
      x <- 0
      for (i in seq_len(1500000L)) x <- x + sqrt(i)
      x
   }
   profil <- sicr_benchmark_profil_lauf(langsam, interval = 0.01)
   expect_true(is.data.frame(profil))
   expect_equal(names(profil), c("function_name", "total_seconds", "total_pct",
                                 "self_seconds", "self_pct"))
   expect_gt(nrow(profil), 0L)
   expect_true("fn" %in% profil$function_name)
   expect_true(all(profil$total_pct[!is.na(profil$total_pct)] >= 0))
   expect_true(all(profil$self_pct[!is.na(profil$self_pct)] >= 0))
   zeiten <- profil$total_seconds[!is.na(profil$total_seconds)]
   expect_true(all(diff(zeiten) <= 0))

   expect_error(sicr_benchmark_profil_lauf("keine Funktion"), "Funktion")
   expect_error(sicr_benchmark_profil_lauf(langsam, interval = 0.001),
                ">= 0.01")
})

test_that("Geschwindigkeit: Profil ist mit dem Standardlauf gekoppelt", {
   profil <- sicr_benchmark_profil(
      "minimal", n = 1L, n_boot = 1L, n_scenario = 1L, seed = 12345L,
      backtest = FALSE, interval = 0.01
   )
   expect_true(is.data.frame(profil))
   expect_equal(names(profil), c("dataset", "function_name", "total_seconds",
                                 "total_pct", "self_seconds", "self_pct"))
   expect_true(all(profil$dataset == "minimal"))
   expect_gt(nrow(profil), 0L)
   expect_true(any(!is.na(profil$total_seconds) & profil$total_seconds > 0))
   expect_true("sicr_standard_report" %in% profil$function_name ||
                  "do.call" %in% profil$function_name)
})

test_that("Geschwindigkeit: Skript schreibt Komponentenzeiten mit Backtest", {
   sandkasten <- tempfile("geschwindigkeit_")
   dir.create(sandkasten)
   on.exit(unlink(sandkasten, recursive = TRUE), add = TRUE)
   ausgabe <- file.path(sandkasten, "ausgabe")
   alt <- setwd(root)
   on.exit(setwd(alt), add = TRUE)
   alt_warmup <- Sys.getenv("AKTUAR_BENCHMARK_WARMUP", unset = NA_character_)
   Sys.setenv(AKTUAR_BENCHMARK_WARMUP = "nein")
   on.exit({
      if (is.na(alt_warmup)) Sys.unsetenv("AKTUAR_BENCHMARK_WARMUP") else {
         Sys.setenv(AKTUAR_BENCHMARK_WARMUP = alt_warmup)
      }
   }, add = TRUE)
   rscript <- file.path(R.home("bin"), "Rscript")
   log <- suppressWarnings(system2(
      rscript,
      c("skripte/methode_geschwindigkeit.R", "minimal", "1", "1", "1", "1",
        shQuote(ausgabe), "nein"),
      stdout = TRUE, stderr = TRUE
   ))
   status <- attr(log, "status")
   expect_true(is.null(status) || identical(status, 0L),
               info = paste(log, collapse = "\n"))

   komponenten_pfad <- file.path(
      ausgabe, "methode_geschwindigkeit_komponenten_minimal.csv"
   )
   expect_true(file.exists(komponenten_pfad))
   expect_false(file.exists(file.path(
      ausgabe, "methode_geschwindigkeit_profil_minimal.csv"
   )))
   daten <- utils::read.csv(komponenten_pfad, stringsAsFactors = FALSE,
                            check.names = FALSE)
   expect_equal(names(daten), c(
      "dataset", "run", "seed", "n", "n_boot", "n_scenario", "backtest_n",
      "total_seconds", "process_seconds", "bootstrap_seconds",
      "scenarios_seconds", "diagnostics_seconds", "backtest_seconds",
      "r_version", "sicr_version"
   ))
   expect_equal(nrow(daten), 1L)
   expect_equal(daten$dataset, "minimal")
   expect_equal(daten$run, 1L)
   expect_equal(daten$seed, 12345L)
   expect_equal(daten$n, 1L)
   expect_equal(daten$n_boot, 1L)
   expect_equal(daten$n_scenario, 1L)
   expect_equal(daten$backtest_n, 1L)
   for (spalte in c("total_seconds", "process_seconds", "bootstrap_seconds",
                    "scenarios_seconds", "diagnostics_seconds",
                    "backtest_seconds")) {
      expect_true(is.finite(daten[[spalte]]) && daten[[spalte]] >= 0,
                  info = spalte)
   }
   expect_gt(daten$total_seconds, 0)
   expect_gt(daten$backtest_seconds, 0)
   expect_equal(daten$sicr_version, as.character(utils::packageVersion("sicr")))
   expect_true(nzchar(daten$r_version))

   log_bad <- suppressWarnings(system2(
      rscript,
      c("skripte/methode_geschwindigkeit.R", "minimal", "1.5"),
      stdout = TRUE, stderr = TRUE
   ))
   expect_false(is.null(attr(log_bad, "status")))
   expect_true(any(grepl("n muss eine ganze Zahl >= 1 sein", log_bad,
                         fixed = TRUE)),
               info = paste(log_bad, collapse = "\n"))
})
