# Geschwindigkeitsmessung fuer den Standardlauf (Issue #55, Schritt 1):
# feste Beispieldaten minimal/full, feste Seeds, Komponentenzeiten aus
# sicr_standard_report() (Prozess, Bootstrap, Szenarien, Diagnose, Backtest)
# und Funktionsprofil ueber Rprof(). Die Messung veraendert keine Defaults,
# schreibt keine Ergebnis-CSVs des Standardlaufs und stellt den Sitzungs-
# Zufallsseed wieder her.

if (!exists("sicr_standard_report", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "Standard.R"))
}

.geschwindigkeit_int <- function(x, name, min = 1L) {
   if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x) ||
       x != round(x) || x < min) {
      stop(name, " muss eine ganze Zahl >= ", min, " sein.", call. = FALSE)
   }
   as.integer(x)
}

.geschwindigkeit_seed <- function(seed) {
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
       !is.finite(seed) || seed != round(seed) || seed < 0 ||
       seed > .Machine$integer.max) {
      stop("seed muss eine nichtnegative ganze Zahl sein.", call. = FALSE)
   }
   as.integer(seed)
}

sicr_benchmark_base <- function(datensatz = c("minimal", "full")) {
   datensatz <- match.arg(datensatz)
   first_orig_year <- 1989L
   last_orig_year <- 2023L
   reserve_classes <- c(1, 200001, 400001, 700001, 1400001)
   if (datensatz == "minimal") {
      claims_data <- minimal_claims_data_xmpl
      pool_annuities <- minimal_pool_of_annuities_xmpl
      active_annuities <- minimal_active_annuities_xmpl
   } else {
      claims_data <- claims_data_xmpl
      pool_annuities <- pool_of_annuities_xmpl
      active_annuities <- active_annuities_xmpl
   }
   list(
      claims_data = claims_data,
      historic_indices = historic_indices_xmpl,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      threshold = 400000,
      expected_year_of_growing_large = 3,
      reserve_classes = reserve_classes,
      pool_of_annuities = pool_annuities,
      index_year = 2022L,
      index_gross_future = 0.03,
      index_re_future = 0.02,
      years_for_pools = 2014:2023,
      years_for_ibnr_pools = 2014:2023,
      start_of_tail = 17,
      end_of_tail = 50,
      lower_outlier_limit = -Inf,
      upper_outlier_limit = Inf,
      exposure = exposure_xmpl,
      active_annuities = active_annuities,
      age_shift = age_shift_xmpl,
      mortality = mortality_xmpl,
      reinsurance = reinsurance_xmpl
   )
}

sicr_benchmark_backtest <- function(base, n, seed = 12345L) {
   n <- .geschwindigkeit_int(n, "n")
   seed <- .geschwindigkeit_seed(seed)
   stichtage <- c(2020L, 2021L, 2022L)
   specs <- stats::setNames(lapply(stichtage, function(vy) {
      list(valuation_year = vy,
           base_overrides = list(index_year = vy))
   }), paste0("vy", stichtage))
   szenarien <- sicr_tail_scenario_grid(base)[
      c("tail_fast", "M_high", "annuity_tail_separate", "generation_longevity")
   ]
   benchmark_demo <- 0.10
   list(
      specs = specs,
      scenarios = szenarien,
      n = n,
      seed = seed,
      paid = list(claims = all_claims_paid_xmpl,
                  annuities = all_annuities_paid_xmpl),
      reserved = list(claims = all_claims_reserved_xmpl,
                      annuities = all_annuities_reserved_xmpl),
      benchmarks = c(claims = benchmark_demo, annuities = benchmark_demo),
      drift_tolerance = 0.05
   )
}

.geschwindigkeit_defaults <- function(datensatz, n = NULL, n_boot = NULL,
                                      n_scenario = NULL) {
   if (datensatz == "minimal") {
      n <- if (is.null(n)) 5L else n
      n_boot <- if (is.null(n_boot)) 5L else n_boot
      n_scenario <- if (is.null(n_scenario)) 2L else n_scenario
   } else {
      n <- if (is.null(n)) 2L else n
      n_boot <- if (is.null(n_boot)) 3L else n_boot
      n_scenario <- if (is.null(n_scenario)) 2L else n_scenario
   }
   list(
      n = .geschwindigkeit_int(n, "n"),
      n_boot = .geschwindigkeit_int(n_boot, "n_boot"),
      n_scenario = .geschwindigkeit_int(n_scenario, "n_scenario")
   )
}

.geschwindigkeit_report_args <- function(datensatz, n = NULL, n_boot = NULL,
                                          n_scenario = NULL, seed = 12345L,
                                          backtest = TRUE) {
   datensatz <- match.arg(datensatz, c("minimal", "full"))
   seed <- .geschwindigkeit_seed(seed)
   parameter <- .geschwindigkeit_defaults(datensatz, n, n_boot, n_scenario)
   base <- sicr_benchmark_base(datensatz)
   argumente <- list(
      base = base,
      n = parameter$n,
      n_boot = parameter$n_boot,
      n_scenario = parameter$n_scenario,
      seed = seed,
      process_seed = seed,
      scenario_seed = seed,
      level = 0.95,
      progress = FALSE,
      unit = "claim",
      thin_below = 5L
   )
   if (isTRUE(backtest)) {
      argumente$backtest <- sicr_benchmark_backtest(base, parameter$n, seed)
   }
   list(argumente = argumente, parameter = parameter, seed = seed,
        backtest = isTRUE(backtest))
}

sicr_benchmark_lauf <- function(datensatz = c("minimal", "full"), n = NULL,
                                n_boot = NULL, n_scenario = NULL,
                                seed = 12345L, backtest = TRUE) {
   datensatz <- match.arg(datensatz)
   vorbereitet <- .geschwindigkeit_report_args(
      datensatz, n, n_boot, n_scenario, seed, backtest
   )
   bericht <- do.call(sicr_standard_report, vorbereitet$argumente)
   ec <- bericht$elapsed_components
   komponenten <- data.frame(
      dataset = datensatz,
      run = 1L,
      seed = vorbereitet$seed,
      n = vorbereitet$parameter$n,
      n_boot = vorbereitet$parameter$n_boot,
      n_scenario = vorbereitet$parameter$n_scenario,
      backtest_n = if (vorbereitet$backtest) {
         vorbereitet$parameter$n
      } else {
         NA_integer_
      },
      total_seconds = unname(bericht$elapsed_seconds),
      process_seconds = unname(ec[["process"]]),
      bootstrap_seconds = unname(ec[["parameter_bootstrap"]]),
      scenarios_seconds = unname(ec[["scenario_ensemble"]]),
      diagnostics_seconds = unname(ec[["diagnostics"]]),
      backtest_seconds = if (vorbereitet$backtest) {
         unname(ec[["backtest"]])
      } else {
         NA_real_
      },
      stringsAsFactors = FALSE
   )
   list(bericht = bericht, komponenten = komponenten)
}

sicr_benchmark_profil_lauf <- function(fn, interval = 0.01) {
   if (!is.function(fn)) {
      stop("fn muss eine Funktion sein.", call. = FALSE)
   }
   if (!is.numeric(interval) || length(interval) != 1L ||
       is.na(interval) || !is.finite(interval) || interval < 0.01) {
      stop("interval muss eine Zahl >= 0.01 Sekunden sein.", call. = FALSE)
   }
   datei <- tempfile("sicr_benchmark_profil_", fileext = ".out")
   on.exit(unlink(datei), add = TRUE)
   Rprof(datei, interval = interval)
   tryCatch(fn(), finally = Rprof(NULL))
   zusammenfassung <- summaryRprof(datei)
   total <- zusammenfassung$by.total
   selbst <- zusammenfassung$by.self
   # R 4.6 liefert die Zeilennamen von summaryRprof teils mit Anfuehrungs-
   # zeichen; fuer stabile Funktionsnamen entfernen.
   ohne_quotes <- function(namen) {
      ifelse(grepl('^".*"$', namen), substr(namen, 2L, nchar(namen) - 1L),
             namen)
   }
   rownames(total) <- ohne_quotes(rownames(total))
   rownames(selbst) <- ohne_quotes(rownames(selbst))
   funktionen <- unique(c(rownames(total), rownames(selbst)))
   hole <- function(tabelle, spalte, zeile) {
      if (zeile %in% rownames(tabelle)) {
         unname(tabelle[zeile, spalte])
      } else {
         NA_real_
      }
   }
   out <- data.frame(
      function_name = funktionen,
      total_seconds = vapply(funktionen, function(f) {
         hole(total, "total.time", f)
      }, numeric(1)),
      total_pct = vapply(funktionen, function(f) {
         hole(total, "total.pct", f)
      }, numeric(1)),
      self_seconds = vapply(funktionen, function(f) {
         hole(selbst, "self.time", f)
      }, numeric(1)),
      self_pct = vapply(funktionen, function(f) {
         hole(selbst, "self.pct", f)
      }, numeric(1)),
      stringsAsFactors = FALSE
   )
   out <- out[order(-out$total_seconds, -out$self_seconds,
                    out$function_name), , drop = FALSE]
   rownames(out) <- NULL
   out
}

sicr_benchmark_profil <- function(datensatz = c("minimal", "full"), n = NULL,
                                  n_boot = NULL, n_scenario = NULL,
                                  seed = 12345L, interval = 0.01,
                                  backtest = TRUE) {
   datensatz <- match.arg(datensatz)
   vorbereitet <- .geschwindigkeit_report_args(
      datensatz, n, n_boot, n_scenario, seed, backtest
   )
   lauf <- function() {
      do.call(sicr_standard_report, vorbereitet$argumente)
   }
   profil <- sicr_benchmark_profil_lauf(lauf, interval = interval)
   cbind(data.frame(dataset = datensatz, stringsAsFactors = FALSE), profil)
}
