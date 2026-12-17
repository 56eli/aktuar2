# Standardlauf: M1 (Verteilung, Risikomaße, getrennte Unsicherheitskomponenten)
# und M2 (Pool-/Parameterdiagnostik) in einer duennen Orchestrierungsfunktion;
# optional M3/M5-Backtesting und Zeitreihe ueber Bewertungsstichtage/Versionssaetze.
#
# sicr_standard_report() ruft unveraendert sicr_uncertainty_report() (M1/M1b)
# und pool_diagnostics() (M2) auf und fuehrt die maschinenlesbaren Tabellen in
# einer benannten Liste zusammen. Die Unsicherheitskomponenten bleiben getrennt
# ausgewiesen (kein total/combined), und die Defaults von sicr sowie der Huelle
# bleiben unveraendert. Mit backtest = list(specs = ...) wird zusaetzlich
# sicr_tail_scenario_timeseries() (M5/M3: Coverage, Ultimate-Backtesting,
# Drift-Hinweis) samt optionaler Ultimate-Historie aus ultimate_backtest() (M3)
# maschinenlesbar in den Bericht und die CSV-Ausgabe aufgenommen; ohne
# Konfiguration ist report$backtest NULL, die bestehenden Felder und Tabellen
# bleiben unveraendert. Der Block report$validation enthaelt den
# maschinenlesbaren Eingabe-/Annahme- und Reconciliation-Bericht aus
# sicr_validate() (Validierung.R); Fehler mit Schwere 'error' brechen den
# Standardlauf vor der Simulation ab, Warnungen bleiben im Bericht sichtbar.
# sicr_standard_write() schreibt die Tabellen als CSV (inkl. validation).

if (!exists("sicr_uncertainty_report", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M1b.R"))
}
if (!exists("pool_diagnostics", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M2.R"))
}
if (!exists("sicr_tail_scenario_timeseries", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M5.R"))
}
if (!exists("ultimate_backtest", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M3.R"))
}
if (!exists("sicr_validate", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "Validierung.R"))
}

.standard_check_text <- function(x, name, allow_null = FALSE) {
   if (allow_null && is.null(x)) return(invisible(NULL))
   if (!is.character(x) || length(x) != 1L || is.na(x) || !nzchar(x)) {
      stop(name, " muss ein nichtleerer Text sein.", call. = FALSE)
   }
   invisible(NULL)
}

.standard_backtest_fields <- c("specs", "scenarios", "n", "seed", "levels",
                              "views", "groups", "paid", "reserved",
                              "benchmarks", "include_baseline",
                              "drift_tolerance")

.standard_backtest_check <- function(backtest) {
   if (!is.list(backtest) || !length(backtest)) {
      stop("backtest muss eine benannte Liste mit specs sein.", call. = FALSE)
   }
   if (is.null(names(backtest)) || any(!nzchar(names(backtest)))) {
      stop("backtest muss benannt sein.", call. = FALSE)
   }
   if (anyDuplicated(names(backtest))) {
      stop("Namen in backtest muessen eindeutig sein.", call. = FALSE)
   }
   unbekannt <- setdiff(names(backtest), .standard_backtest_fields)
   if (length(unbekannt)) {
      stop("Unbekannte Parameter in backtest: ",
           paste(unbekannt, collapse = ", "), call. = FALSE)
   }
   if (is.null(backtest[["specs"]])) {
      stop("backtest braucht specs.", call. = FALSE)
   }
   if (xor(is.null(backtest[["paid"]]), is.null(backtest[["reserved"]]))) {
      stop("paid und reserved muessen gemeinsam gesetzt oder NULL sein.",
           call. = FALSE)
   }
   invisible(NULL)
}

.standard_backtest_report <- function(base, backtest, n_scenario, seed,
                                      progress, cache = NULL) {
   .standard_backtest_check(backtest)
   bt_n <- if (!is.null(backtest[["n"]])) backtest[["n"]] else n_scenario
   bt_seed <- if (!is.null(backtest[["seed"]])) backtest[["seed"]] else seed
   bt_levels <- if (!is.null(backtest[["levels"]])) {
      backtest[["levels"]]
   } else {
      c(0.5, 0.9, 0.95)
   }
   bt_views <- if (!is.null(backtest[["views"]])) {
      backtest[["views"]]
   } else {
      c("claims", "annuities", "gross", "rv")
   }
   bt_groups <- if (!is.null(backtest[["groups"]])) {
      backtest[["groups"]]
   } else {
      c("reserve_class", "origin_year", "dev_year")
   }
   bt_include_baseline <- if (!is.null(backtest[["include_baseline"]])) {
      backtest[["include_baseline"]]
   } else {
      TRUE
   }
   bt_tolerance <- if (!is.null(backtest[["drift_tolerance"]])) {
      backtest[["drift_tolerance"]]
   } else {
      0.05
   }

   t0 <- Sys.time()
   ts <- sicr_tail_scenario_timeseries(
      base,
      specs = backtest[["specs"]],
      scenarios = backtest[["scenarios"]],
      n = bt_n,
      seed = bt_seed,
      levels = bt_levels,
      views = bt_views,
      groups = bt_groups,
      paid = backtest[["paid"]],
      reserved = backtest[["reserved"]],
      benchmarks = backtest[["benchmarks"]],
      include_baseline = bt_include_baseline,
      drift_tolerance = bt_tolerance,
      progress = progress,
      cache = cache
   )
   ult <- NULL
   if (!is.null(backtest[["paid"]]) && !is.null(backtest[["reserved"]])) {
      ult <- ultimate_backtest(
         backtest[["paid"]], backtest[["reserved"]],
         benchmarks = backtest[["benchmarks"]]
      )
   }
   runs <- ts$runs[, setdiff(names(ts$runs), "elapsed_seconds"), drop = FALSE]
   rownames(runs) <- NULL
   seconds <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
   note <- attr(ts$coverage, "note")
   list(
      coverage = ts$coverage,
      coverage_detail = ts$coverage_detail,
      ultimate = ts$ultimate,
      ultimate_series = if (!is.null(ult)) ult$series else NULL,
      ultimate_summary = if (!is.null(ult)) ult$summary else NULL,
      ultimate_formula = if (!is.null(ult)) attr(ult, "formula") else NULL,
      ultimate_benchmark_origin = if (!is.null(ult)) {
         attr(ult, "benchmark_origin")
      } else {
         NULL
      },
      runs = runs,
      specs = ts$specs,
      n = ts$n,
      seed = ts$seed,
      seed_range = ts$seed_range,
      levels = ts$levels,
      views = ts$views,
      groups = ts$groups,
      drift_tolerance = ts$drift_tolerance,
      note = note,
      elapsed_seconds = seconds
   )
}

sicr_standard_report <- function(base,
                                 n = 10L,
                                 n_boot = 10L,
                                 n_scenario = n,
                                 seed = 12345L,
                                 process_seed = seed,
                                 scenario_seed = seed,
                                 level = 0.95,
                                 probs = c(0.5, 0.9, 0.95, 0.99, 0.995),
                                 scenarios = NULL,
                                 n_boot_mc = 200L,
                                 progress = FALSE,
                                 unit = "claim",
                                 thin_below = 5L,
                                 output_dir = NULL,
                                 prefix = "standard",
                                 suffix = NULL,
                                 backtest = NULL,
                                 cache = NULL) {
   if (!is.list(base) || length(base) == 0L) {
      stop("base muss eine benannte Liste sein.", call. = FALSE)
   }
   .standard_check_text(prefix, "prefix")
   .standard_check_text(suffix, "suffix", allow_null = TRUE)
   if (!is.null(output_dir)) {
      .standard_check_text(output_dir, "output_dir")
   }
   if (!is.null(backtest)) {
      .standard_backtest_check(backtest)
   }
   if (is.null(cache)) cache <- sicr_case_cache_new()
   else .m2_case_cache_check(cache)

   # Eingabe- und Annahmepruefung vor jedem Datenaufbau/Simulationsschritt:
   # Fehler brechen ab, Warnungen bleiben im spaeteren Bericht sichtbar. Die
   # Eingaben werden dabei nicht veraendert.
   validation_pre <- sicr_validate(base)
   if (validation_pre$n_errors > 0L) {
      fehler <- validation_pre$checks[
         !validation_pre$checks$passed &
            validation_pre$checks$severity == "error", , drop = FALSE
      ]
      stop("Eingabevalidierung fehlgeschlagen: ",
           paste0(fehler$check, " (", fehler$area, "): ", fehler$message,
                  collapse = " ; "),
           call. = FALSE)
   }

   start_time <- Sys.time()

   # Die Pools fuer die M2-Diagnose werden aus demselben base gebaut wie im
   # Standardlauf; die Simulation selbst laeuft unveraendert ueber M1b.
   t0 <- Sys.time()
   case <- sicr_scenario_build(base, cache = cache)
   diag <- pool_diagnostics(
      case$pools,
      large_claims_list = case$large_claims_list,
      first_orig_year = base$first_orig_year,
      last_orig_year = base$last_orig_year,
      exposure = base$exposure,
      years_for_ibnr_pools = base$years_for_ibnr_pools,
      thin_below = thin_below
   )
   diagnostics_seconds <- as.numeric(difftime(Sys.time(), t0, units = "secs"))

   unc <- sicr_uncertainty_report(
      base,
      n = n,
      n_boot = n_boot,
      n_scenario = n_scenario,
      seed = seed,
      process_seed = process_seed,
      scenario_seed = scenario_seed,
      level = level,
      probs = probs,
      scenarios = scenarios,
      n_boot_mc = n_boot_mc,
      progress = progress,
      unit = unit,
      cache = cache
   )

   metadata <- c(unc$metadata, list(
      thin_below = diag$thin_below,
      diagnostics_separate = TRUE,
      diagnostics_note = paste(
         "pool_diagnostics bleibt ohne neue Simulation aus denselben Pools",
         "wie der Standardlauf."
      )
   ))

   elapsed_components <- c(unc$elapsed_components,
                           diagnostics = diagnostics_seconds)
   backtest_report <- NULL
   if (!is.null(backtest)) {
      backtest_report <- .standard_backtest_report(
         base, backtest, n_scenario = n_scenario, seed = seed,
         progress = progress, cache = cache
      )
      elapsed_components <- c(
         elapsed_components,
         backtest = backtest_report$elapsed_seconds
      )
      metadata <- c(metadata, list(
         backtest_present = TRUE,
         backtest_n = backtest_report$n,
         backtest_seed = backtest_report$seed,
         backtest_seed_start = backtest_report$seed_range[1L],
         backtest_seed_end = backtest_report$seed_range[2L],
         backtest_drift_tolerance = backtest_report$drift_tolerance,
         backtest_levels = backtest_report$levels,
         backtest_views = backtest_report$views,
         backtest_groups = backtest_report$groups,
         backtest_version_sets = vapply(
            backtest_report$specs, `[[`, character(1L), "label"
         ),
         backtest_has_ultimate = !is.null(backtest_report$ultimate_series),
         backtest_note = backtest_report$note
      ))
   }

   report <- list(
      risk_measures = unc$process,
      process = unc$process,
      process_realisations = unc$process_realisations,
      parameter_bootstrap = unc$parameter_bootstrap,
      parameter_summary = unc$parameter_summary,
      parameter_realisations = unc$parameter_realisations,
      scenario_ensemble = unc$scenario_ensemble,
      scenario_tornado = unc$scenario_tornado,
      diagnostics = list(
         occupancy = diag$occupancy,
         composition = diag$composition,
         parameters = diag$parameters,
         thin_below = diag$thin_below
      ),
      backtest = backtest_report,
      metadata = metadata,
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                              units = "secs")),
      elapsed_components = elapsed_components
   )
   validation <- sicr_validate(base, report = report)
   report$validation <- validation
   report$metadata <- c(report$metadata, list(
      validation_valid = validation$valid,
      validation_all_passed = validation$all_passed,
      validation_n_checks = validation$n_checks,
      validation_n_errors = validation$n_errors,
      validation_n_warnings = validation$n_warnings,
      validation_note = validation$metadata$note
   ))
   report$elapsed_seconds <- as.numeric(difftime(Sys.time(), start_time,
                                                  units = "secs"))
   class(report) <- c("sicr_standard_report", "list")

   if (!is.null(output_dir)) {
      report$written_files <- sicr_standard_write(
         report, output_dir = output_dir, prefix = prefix, suffix = suffix
      )
   }
   report
}

sicr_standard_write <- function(report,
                                output_dir = "ergebnisse",
                                prefix = "standard",
                                suffix = NULL) {
   if (!is.list(report) || is.null(report$risk_measures) ||
       is.null(report$diagnostics)) {
      stop("report muss die Ausgabe von sicr_standard_report() sein.",
           call. = FALSE)
   }
   if (!is.list(report$validation) || is.null(report$validation$checks) ||
       !is.data.frame(report$validation$checks)) {
      stop("report$validation fehlt oder ist ungueltig.", call. = FALSE)
   }
   .standard_check_text(output_dir, "output_dir")
   .standard_check_text(prefix, "prefix")
   .standard_check_text(suffix, "suffix", allow_null = TRUE)
   required <- c("process_realisations", "parameter_bootstrap",
                 "parameter_summary", "parameter_realisations",
                 "scenario_ensemble", "scenario_tornado", "metadata")
   fehlt <- required[vapply(required, function(nm) is.null(report[[nm]]),
                            logical(1L))]
   if (length(fehlt)) {
      stop("report fehlt: ", paste(fehlt, collapse = ", "), call. = FALSE)
   }
   diag_required <- c("occupancy", "composition", "parameters")
   diag_fehlt <- diag_required[vapply(diag_required, function(nm) {
      is.null(report$diagnostics[[nm]])
   }, logical(1L))]
   if (length(diag_fehlt)) {
      stop("report$diagnostics fehlt: ", paste(diag_fehlt, collapse = ", "),
           call. = FALSE)
   }
   if (!is.null(report$backtest)) {
      if (!is.list(report$backtest) ||
          is.null(report$backtest$coverage) ||
          is.null(report$backtest$runs)) {
         stop("report$backtest braucht coverage und runs.", call. = FALSE)
      }
   }
   if (!dir.exists(output_dir)) {
      dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
   }

   tabellen <- list(
      risk_measures = report$risk_measures,
      process_realisations = report$process_realisations,
      parameter_bootstrap = report$parameter_bootstrap,
      parameter_summary = report$parameter_summary,
      parameter_realisations = report$parameter_realisations,
      scenario_ensemble = report$scenario_ensemble,
      scenario_tornado = report$scenario_tornado,
      pool_occupancy = report$diagnostics$occupancy,
      pool_composition = report$diagnostics$composition,
      pool_parameters = report$diagnostics$parameters,
      validation = report$validation$checks
   )
   if (!is.null(report$backtest)) {
      tabellen$backtest_coverage <- report$backtest$coverage
      if (!is.null(report$backtest$ultimate)) {
         tabellen$backtest_ultimate <- report$backtest$ultimate
      }
      if (!is.null(report$backtest$ultimate_series)) {
         tabellen$backtest_ultimate_series <- report$backtest$ultimate_series
      }
      if (!is.null(report$backtest$ultimate_summary)) {
         tabellen$backtest_ultimate_summary <-
            report$backtest$ultimate_summary
      }
      tabellen$backtest_runs <- report$backtest$runs
   }
   pfad <- function(nm) {
      teile <- c(prefix, nm, suffix)
      file.path(output_dir, paste0(paste(teile, collapse = "_"), ".csv"))
   }
   dateien <- vapply(names(tabellen), function(nm) {
      p <- pfad(nm)
      utils::write.csv(tabellen[[nm]], p, row.names = FALSE)
      p
   }, character(1L))

   meta <- report$metadata
   meta_df <- data.frame(
      key = names(meta),
      value = vapply(meta, function(x) {
         if (length(x) == 0L) return("")
         paste(as.character(x), collapse = ";")
      }, character(1L)),
      stringsAsFactors = FALSE
   )
   meta_path <- pfad("metadata")
   utils::write.csv(meta_df, meta_path, row.names = FALSE)

   invisible(c(dateien, metadata = meta_path))
}
