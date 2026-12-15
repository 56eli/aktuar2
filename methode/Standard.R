# Standardlauf: M1 (Verteilung, Risikomaße, getrennte Unsicherheitskomponenten)
# und M2 (Pool-/Parameterdiagnostik) in einer duennen Orchestrierungsfunktion.
#
# sicr_standard_report() ruft unveraendert sicr_uncertainty_report() (M1/M1b)
# und pool_diagnostics() (M2) auf und fuehrt die maschinenlesbaren Tabellen in
# einer benannten Liste zusammen. Die Unsicherheitskomponenten bleiben getrennt
# ausgewiesen (kein total/combined), und die Defaults von sicr sowie der Huelle
# bleiben unveraendert. sicr_standard_write() schreibt die Tabellen als CSV.

if (!exists("sicr_uncertainty_report", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M1b.R"))
}
if (!exists("pool_diagnostics", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M2.R"))
}

.standard_check_text <- function(x, name, allow_null = FALSE) {
   if (allow_null && is.null(x)) return(invisible(NULL))
   if (!is.character(x) || length(x) != 1L || is.na(x) || !nzchar(x)) {
      stop(name, " muss ein nichtleerer Text sein.", call. = FALSE)
   }
   invisible(NULL)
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
                                 suffix = NULL) {
   if (!is.list(base) || length(base) == 0L) {
      stop("base muss eine benannte Liste sein.", call. = FALSE)
   }
   .standard_check_text(prefix, "prefix")
   .standard_check_text(suffix, "suffix", allow_null = TRUE)
   if (!is.null(output_dir)) {
      .standard_check_text(output_dir, "output_dir")
   }

   start_time <- Sys.time()

   # Die Pools fuer die M2-Diagnose werden aus demselben base gebaut wie im
   # Standardlauf; die Simulation selbst laeuft unveraendert ueber M1b.
   t0 <- Sys.time()
   case <- sicr_scenario_build(base)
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
      unit = unit
   )

   metadata <- c(unc$metadata, list(
      thin_below = diag$thin_below,
      diagnostics_separate = TRUE,
      diagnostics_note = paste(
         "pool_diagnostics bleibt ohne neue Simulation aus denselben Pools",
         "wie der Standardlauf."
      )
   ))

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
      metadata = metadata,
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                              units = "secs")),
      elapsed_components = c(unc$elapsed_components,
                             diagnostics = diagnostics_seconds)
   )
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
      pool_parameters = report$diagnostics$parameters
   )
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
