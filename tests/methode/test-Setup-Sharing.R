library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Simulation.R"))
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M5.R"))
source(file.path(root, "methode", "Geschwindigkeit.R"))

setup_indices <- function(base) {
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

setup_extended <- function(base) {
   sicr_prepare_data(
      base$claims_data, setup_indices(base), base$threshold,
      base$first_orig_year, base$last_orig_year,
      base$expected_year_of_growing_large, base$reserve_classes,
      base$pool_of_annuities
   )
}

fange_ausgabe <- function(expr) {
   warns <- character(0)
   fehler <- NULL
   wert <- tryCatch(
      withCallingHandlers(
         expr,
         warning = function(w) {
            warns <<- c(warns, conditionMessage(w))
            invokeRestart("muffleWarning")
         }
      ),
      error = function(e) {
         fehler <<- conditionMessage(e)
         NULL
      }
   )
   list(wert = wert, warns = warns, fehler = fehler)
}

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

test_that("Setup-Sharing: generate_annuity_probabilities entspricht Paket", {
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      for (nm in c("pool_of_annuities", "active_annuities")) {
         ann <- base[[nm]]
         expect_identical(
            sicr_generate_annuity_probabilities(
               ann, base$mortality, base$age_shift
            ),
            sicr::generate_annuity_probabilities(
               ann, base$mortality, base$age_shift
            ),
            info = paste(datensatz, nm)
         )
      }
   }

   base <- sicr_benchmark_base("minimal")
   # Grenzwarnungen in Zeilenreihenfolge (obere Grenze vor unterer Grenze).
   ann <- base$pool_of_annuities
   ann$Birth_year[1L] <- max(base$age_shift$Birth_year) + 5
   ann$Birth_year[2L] <- min(base$age_shift$Birth_year) - 5
   pkg <- fange_ausgabe(
      sicr::generate_annuity_probabilities(ann, base$mortality,
                                            base$age_shift)
   )
   schnell <- fange_ausgabe(
      sicr_generate_annuity_probabilities(ann, base$mortality,
                                          base$age_shift)
   )
   expect_identical(schnell, pkg)
   expect_length(schnell$warns, 2L)
   expect_true(grepl("greater than every Birth_year", schnell$warns[1L]))
   expect_true(grepl("smaller than every Birth_year", schnell$warns[2L]))

   # min_age-Erweiterung: Warnungen und Ergebnisse exakt wie im Paket.
   mortality_kurz <- base$mortality[base$mortality$Age >= 0, ]
   pkg_ext <- fange_ausgabe(
      sicr::generate_annuity_probabilities(ann, mortality_kurz,
                                            base$age_shift)
   )
   schnell_ext <- fange_ausgabe(
      sicr_generate_annuity_probabilities(ann, mortality_kurz,
                                          base$age_shift)
   )
   expect_identical(schnell_ext, pkg_ext)
   expect_true(any(grepl("The minimal age shift in age_shift for gender m",
                         schnell_ext$warns)))
   expect_true(any(grepl("The minimal age shift in age_shift for gender f",
                         schnell_ext$warns)))

   # Rueckfallfaelle muessen dieselben Ergebnisse, Warnungen oder Fehler
   # liefern wie die Paketfunktion.
   faelle <- list(
      na_calendar = local({
         x <- ann
         x$Calendar_year[1L] <- NA_real_
         list(annuities = x, mortality = base$mortality,
              age_shift = base$age_shift)
      }),
      unbekanntes_geschlecht = local({
         x <- ann
         x$Gender[1L] <- "x"
         list(annuities = x, mortality = base$mortality,
              age_shift = base$age_shift)
      }),
      nicht_ganzzahlig = local({
         x <- ann
         x$Calendar_year[1L] <- x$Calendar_year[1L] + 0.5
         list(annuities = x, mortality = base$mortality,
              age_shift = base$age_shift)
      }),
      doppelte_alter = local({
         m <- base$mortality
         m <- rbind(m, m[1L, , drop = FALSE])
         list(annuities = ann, mortality = m, age_shift = base$age_shift)
      }),
      doppelte_shift = local({
         s <- base$age_shift
         s <- rbind(s, s[1L, , drop = FALSE])
         list(annuities = ann, mortality = base$mortality, age_shift = s)
      }),
      leer = list(annuities = ann[0, , drop = FALSE],
                  mortality = base$mortality, age_shift = base$age_shift)
   )
   for (nm in names(faelle)) {
      args <- faelle[[nm]]
      pkg_fall <- fange_ausgabe(
         sicr::generate_annuity_probabilities(args$annuities,
                                               args$mortality,
                                               args$age_shift)
      )
      schnell_fall <- fange_ausgabe(
         sicr_generate_annuity_probabilities(args$annuities,
                                             args$mortality,
                                             args$age_shift)
      )
      expect_identical(schnell_fall, pkg_fall, info = nm)
   }

   # Der schnelle Pfad wird fuer regulaere Eingaben tatsaechlich genutzt.
   cnt <- new.env(parent = emptyenv())
   cnt$pkg <- 0L
   assign(".SETUP_TEST_CNT", cnt, envir = .GlobalEnv)
   on.exit(rm(".SETUP_TEST_CNT", envir = .GlobalEnv), add = TRUE)
   trace("generate_annuity_probabilities", where = asNamespace("sicr"),
         tracer = quote(.SETUP_TEST_CNT$pkg <- .SETUP_TEST_CNT$pkg + 1L),
         print = FALSE)
   on.exit(untrace("generate_annuity_probabilities",
                   where = asNamespace("sicr")), add = TRUE)
   erwartet <- sicr::generate_annuity_probabilities(
      base$pool_of_annuities, base$mortality, base$age_shift
   )
   vorher <- cnt$pkg
   expect_identical(
      sicr_generate_annuity_probabilities(
         base$pool_of_annuities, base$mortality, base$age_shift
      ),
      erwartet
   )
   expect_equal(cnt$pkg, vorher)
   fall <- faelle$na_calendar
   pkg_fall <- fange_ausgabe(sicr::generate_annuity_probabilities(
      fall$annuities, fall$mortality, fall$age_shift
   ))
   vor_fall <- cnt$pkg
   schnell_fall <- fange_ausgabe(sicr_generate_annuity_probabilities(
      fall$annuities, fall$mortality, fall$age_shift
   ))
   expect_identical(schnell_fall, pkg_fall)
   expect_equal(cnt$pkg, vor_fall + 1L)
})

test_that("Setup-Sharing: generate_history_per_claim entspricht Paket", {
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      ext <- setup_extended(base)
      for (col in c("Cl_payment_cal", "Cl_reserve",
                    "An_payment_cal", "An_reserve")) {
         expect_identical(
            sicr_generate_history_per_claim(
               ext, col, base$first_orig_year, base$last_orig_year
            ),
            sicr::generate_history_per_claim(
               ext, col, base$first_orig_year, base$last_orig_year
            ),
            info = paste(datensatz, col)
         )
      }
   }

   # Doppelte Schaden-/Jahreskombinationen, unsortierte Zeilen, mehrere
   # Origin_years und fehlende Jahre decken beide Pfade ab.
   x <- data.frame(
      Claim_id = c("b", "a", "b", "a", "a"),
      Origin_year = c(2020L, 2020L, 2020L, 2020L, 2021L),
      Calendar_year = c(2021, 2020, 2020, 2020, 2021),
      Cl_payment_cal = c(1.25, 2.5, 3.75, 4.125, 0.5),
      stringsAsFactors = FALSE
   )
   expect_identical(
      sicr_generate_history_per_claim(x, "Cl_payment_cal", 2020L, 2021L),
      sicr::generate_history_per_claim(x, "Cl_payment_cal", 2020L, 2021L)
   )
   y <- x
   y$Cl_payment_cal[2L] <- NA_real_
   # Fehlendes Kalenderjahr (merge-Pfad) und NA-Behandlung.
   expect_identical(
      sicr_generate_history_per_claim(y, "Cl_payment_cal", 2020L, 2022L),
      sicr::generate_history_per_claim(y, "Cl_payment_cal", 2020L, 2022L)
   )
   z <- x
   z$Zusatz <- seq_len(nrow(z))
   expect_identical(
      sicr_generate_history_per_claim(z, "Cl_payment_cal", 2020L, 2021L),
      sicr::generate_history_per_claim(z, "Cl_payment_cal", 2020L, 2021L)
   )
   einer <- x[1L, , drop = FALSE]
   expect_identical(
      sicr_generate_history_per_claim(einer, "Cl_payment_cal", 2020L, 2021L),
      sicr::generate_history_per_claim(einer, "Cl_payment_cal", 2020L, 2021L)
   )
   leer <- x[0, , drop = FALSE]
   expect_identical(
      sicr_generate_history_per_claim(leer, "Cl_payment_cal", 2020L, 2021L),
      sicr::generate_history_per_claim(leer, "Cl_payment_cal", 2020L, 2021L)
   )

   # Fast-Pfad nutzt xtabs nicht erneut, solange die Daten regulaer sind.
   base <- sicr_benchmark_base("minimal")
   ext <- setup_extended(base)
   cnt <- new.env(parent = emptyenv())
   cnt$pkg <- 0L
   assign(".SETUP_TEST_CNT_HIST", cnt, envir = .GlobalEnv)
   on.exit(rm(".SETUP_TEST_CNT_HIST", envir = .GlobalEnv), add = TRUE)
   trace("generate_history_per_claim", where = asNamespace("sicr"),
         tracer = quote(.SETUP_TEST_CNT_HIST$pkg <-
                            .SETUP_TEST_CNT_HIST$pkg + 1L),
         print = FALSE)
   on.exit(untrace("generate_history_per_claim",
                   where = asNamespace("sicr")), add = TRUE)
   erwartet <- sicr::generate_history_per_claim(
      ext, "Cl_payment_cal", base$first_orig_year, base$last_orig_year
   )
   vorher <- cnt$pkg
   ergebnis <- sicr_generate_history_per_claim(
      ext, "Cl_payment_cal", base$first_orig_year, base$last_orig_year
   )
   expect_identical(ergebnis, erwartet)
   expect_equal(cnt$pkg, vorher)
   pkg_y <- sicr::generate_history_per_claim(
      y, "Cl_payment_cal", 2020L, 2022L
   )
   vor_y <- cnt$pkg
   expect_identical(
      sicr_generate_history_per_claim(
         y, "Cl_payment_cal", 2020L, 2022L
      ),
      pkg_y
   )
   expect_equal(cnt$pkg, vor_y + 1L)

   # Die Fallvorbereitung bindet den schnellen Wrapper ein.
   ziel <- environment(sicr_scenario_build)
   alt <- get("sicr_generate_history_per_claim", envir = ziel,
              inherits = TRUE)
   zaehler <- 0L
   assign("sicr_generate_history_per_claim", function(...) {
      zaehler <<- zaehler + 1L
      alt(...)
   }, envir = ziel)
   on.exit(assign("sicr_generate_history_per_claim", alt, envir = ziel),
           add = TRUE)
   invisible(sicr_scenario_build(base))
   expect_gt(zaehler, 0L)
})

test_that("Setup-Sharing: Memo teilt Annuitaeten- und XL-Setup ueber wirksame Felder", {
   base <- sicr_benchmark_base("minimal")
   case <- sicr_scenario_build(base)
   ann <- case$pools[[3L]]
   aktiv <- base$active_annuities
   .sicr_memo_reset()

   p1 <- sicr_memo_generate_annuity_payments(
      annuities = ann, last_orig_year = base$last_orig_year,
      indices = case$indices, future_annuities = TRUE
   )
   p2 <- sicr_memo_generate_annuity_payments(
      annuities = ann, last_orig_year = base$last_orig_year,
      indices = case$indices, future_annuities = TRUE
   )
   expect_identical(p2, p1)
   expect_identical(p1, sicr_generate_annuity_payments(
      annuities = ann, last_orig_year = base$last_orig_year,
      indices = case$indices, future_annuities = TRUE
   ))
   st <- .sicr_memo_stats("generate_annuity_payments")
   expect_equal(unname(st[c("hits", "misses")]), c(1L, 1L))
   # Andere wirksame Argumente invalidieren; age_shift/mortality sind nicht
   # Teil des Schluessels, weil sie die Zahlungen nicht beeinflussen.
   p3 <- sicr_memo_generate_annuity_payments(
      annuities = aktiv, last_orig_year = base$last_orig_year
   )
   expect_false(identical(p3, p1))
   expect_equal(.sicr_memo_stats("generate_annuity_payments")[["misses"]], 2L)
   expect_identical(
      p3,
      sicr_memo_generate_annuity_payments(
         annuities = aktiv, last_orig_year = base$last_orig_year
      )
   )
   expect_equal(.sicr_memo_stats("generate_annuity_payments")[["hits"]], 2L)

   pr1 <- sicr_memo_generate_annuity_probabilities(
      ann, base$mortality, base$age_shift
   )
   pr2 <- sicr_memo_generate_annuity_probabilities(
      ann, base$mortality, base$age_shift
   )
   expect_identical(pr2, pr1)
   st_pr <- .sicr_memo_stats("generate_annuity_probabilities")
   expect_equal(unname(st_pr[c("hits", "misses")]), c(1L, 1L))
   gestresst <- stress_mortality(base$mortality, base$age_shift,
                                 mortality_factor = 0.8)
   pr3 <- sicr_memo_generate_annuity_probabilities(
      ann, gestresst$mortality, base$age_shift
   )
   expect_false(identical(pr3, pr1))
   expect_equal(
      .sicr_memo_stats("generate_annuity_probabilities")[["misses"]], 2L
   )

   xl_args <- list(
      claims_list = case$large_claims_list,
      reinsurance = base$reinsurance,
      indices = case$indices,
      first_orig_year = base$first_orig_year,
      last_orig_year = base$last_orig_year
   )
   x1 <- do.call(sicr_memo_generate_xl_indices_per_claim, xl_args)
   x2 <- do.call(sicr_memo_generate_xl_indices_per_claim, xl_args)
   expect_identical(x2, x1)
   expect_identical(x1, do.call(sicr::generate_xl_indices_per_claim, xl_args))
   st_xl <- .sicr_memo_stats("generate_xl_indices_per_claim")
   expect_equal(unname(st_xl[c("hits", "misses")]), c(1L, 1L))
   xl_anders <- xl_args
   xl_anders$claims_list <- xl_args$claims_list[-1L, , drop = FALSE]
   x3 <- do.call(sicr_memo_generate_xl_indices_per_claim, xl_anders)
   expect_false(identical(x3, x1))
   expect_equal(
      .sicr_memo_stats("generate_xl_indices_per_claim")[["misses"]], 2L
   )
})

test_that("Setup-Sharing: Szenario-/Backtest-Aufrufe teilen Setup ueber den Cache", {
   base <- sicr_benchmark_base("minimal")
   .sicr_memo_reset()
   cc <- sicr_case_cache_new()
   r1 <- sicr_tail_scenario_run(base, list(), n = 1L, seed = 77L,
                                cache = cc)
   st1 <- .sicr_memo_stats()
   expect_true(all(c("generate_annuity_payments",
                     "generate_annuity_probabilities",
                     "generate_xl_indices_per_claim") %in% names(st1)))
   r2 <- sicr_tail_scenario_run(base, list(tail_form = "power",
                                           tail_shape = 2),
                                n = 1L, seed = 77L, cache = cc)
   st2 <- .sicr_memo_stats()
   # Der Tail-Wechsel teilt Vorbereitung, Annuitaeten- und XL-Setup.
   for (scope in c("generate_annuity_payments",
                   "generate_annuity_probabilities",
                   "generate_xl_indices_per_claim")) {
      expect_true(st2[[scope]][["hits"]] > st1[[scope]][["hits"]],
                  label = scope)
   }
   frisch <- sicr_tail_scenario_run(base, list(tail_form = "power",
                                               tail_shape = 2),
                                    n = 1L, seed = 77L)
   expect_identical(ohne_zeiten(r2), ohne_zeiten(frisch))

   # Nicht wirksame Felder fuer Annuititaeten-/XL-Setup (exposure) aendern
   # nur prepare_ibnr, nicht die geteilten uebrigen Setup-Schluessel.
   vor_exp <- .sicr_memo_stats()
   invisible(sicr_tail_scenario_run(base, list(exposure = NULL), n = 1L,
                                    seed = 77L, cache = cc))
   nach_exp <- .sicr_memo_stats()
   for (scope in c("generate_annuity_payments",
                   "generate_annuity_probabilities",
                   "generate_xl_indices_per_claim")) {
      if (is.null(vor_exp[[scope]])) vor_exp[[scope]] <-
         c(hits = 0L, misses = 0L, entries = 0L)
      expect_equal(nach_exp[[scope]][["misses"]],
                   vor_exp[[scope]][["misses"]])
   }
   expect_true(nach_exp[["prepare_ibnr"]][["misses"]] >
                  vor_exp[["prepare_ibnr"]][["misses"]])

   # age_shift/mortality invalidieren nur die Wahrscheinlichkeiten.
   gen <- generation_table(base$mortality, base$age_shift,
                           cohort_trend = -0.05)
   vor_gen <- .sicr_memo_stats()
   invisible(sicr_tail_scenario_run(
      base,
      list(age_shift = gen$age_shift, mortality = gen$mortality),
      n = 1L, seed = 77L, cache = cc
   ))
   nach_gen <- .sicr_memo_stats()
   expect_true(
      nach_gen[["generate_annuity_probabilities"]][["misses"]] >
         vor_gen[["generate_annuity_probabilities"]][["misses"]]
   )
   for (scope in c("generate_annuity_payments",
                   "generate_xl_indices_per_claim")) {
      expect_equal(nach_gen[[scope]][["misses"]],
                   vor_gen[[scope]][["misses"]])
   }
})

test_that("Setup-Sharing: Standard-sicr_batch wird wiederverwendet und bleibt bitgleich", {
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
   if (exists("standard_function", envir = .sicr_batch_cache,
              inherits = FALSE)) {
      rm("standard_function", envir = .sicr_batch_cache)
   }
   seeds <- c(31L, 32L)
   .sicr_memo_reset()
   batched <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds)))
   expect_true(exists("standard_function", envir = .sicr_batch_cache,
                      inherits = FALSE))
   fun1 <- get("standard_function", envir = .sicr_batch_cache,
               inherits = FALSE)
   direkt <- lapply(seeds, function(s) {
      do.call(sicr::sicr, c(gemeinsam, list(n = 1L, seed = s)))
   })
   expect_identical(batched, direkt)
   st <- .sicr_memo_stats()
   expect_true(all(c("generate_annuity_payments",
                     "generate_annuity_probabilities",
                     "generate_xl_indices_per_claim") %in% names(st)))

   .sicr_memo_reset()
   batched2 <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds)))
   expect_identical(batched2, batched)
   fun2 <- get("standard_function", envir = .sicr_batch_cache,
               inherits = FALSE)
   expect_identical(fun2, fun1)
   batched3 <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds)))
   expect_identical(batched3, batched)
   st2 <- .sicr_memo_stats()
   for (scope in c("generate_annuity_payments",
                   "generate_annuity_probabilities",
                   "generate_xl_indices_per_claim")) {
      expect_true(st2[[scope]][["hits"]] > 0L, label = scope)
   }

   # Eigene Hooks im Elternscope werden nicht durch die Memo-Wrapper ersetzt.
   parent <- new.env(parent = asNamespace("sicr"))
   parent$generate_annuity_payments <- function(...) stop("eigener Hook")
   parent$generate_annuity_probabilities <- function(...) stop("eigener Hook")
   parent$generate_xl_indices_per_claim <- function(...) stop("eigener Hook")
   kern <- .sicr_kern_env(parent)
   expect_identical(get("generate_annuity_payments", envir = kern),
                    parent$generate_annuity_payments)
   expect_identical(get("generate_annuity_probabilities", envir = kern),
                    parent$generate_annuity_probabilities)
   expect_identical(get("generate_xl_indices_per_claim", envir = kern),
                    parent$generate_xl_indices_per_claim)
})
