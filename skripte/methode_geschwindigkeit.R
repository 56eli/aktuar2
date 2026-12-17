#!/usr/bin/env Rscript
# Reproduzierbare Geschwindigkeitsmessung fuer den Standardlauf auf den
# Beispieldaten minimal/full (Issue #55, Schritt 1).
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_geschwindigkeit.R [minimal|full|beide] [n] [n_boot]
#     [n_scenario] [wiederholungen] [ausgabe] [profil]
# Ohne Angabe werden beide Datensaetze mit den dokumentierten Standardwerten
# gemessen (minimal: 5/5/2, full: 2/3/2), Seed 12345, eine Wiederholung,
# Ausgabe nach ergebnisse/ und mit Funktionsprofil (profil = ja|nein).
# Vor der ersten Messung je Datensatz laeuft ein Aufwaermlauf mit derselben
# Konfiguration (nicht gemessen), damit die JIT-Kompilierung nicht die
# Komponentenzeiten verfaelscht. AKTUAR_BENCHMARK_WARMUP=nein ueberspringt ihn.
# Schreibt je Datensatz:
#   ergebnisse/methode_geschwindigkeit_komponenten_<datensatz>.csv
#   ergebnisse/methode_geschwindigkeit_profil_<datensatz>.csv
# und veraendert keine Ergebnis-CSVs des Standardlaufs.
suppressPackageStartupMessages(library(sicr))
args <- commandArgs(trailingOnly = TRUE)
datensatz_arg <- if (length(args) >= 1L) args[[1L]] else "beide"
if (!datensatz_arg %in% c("minimal", "full", "beide")) {
   stop("datensatz muss 'minimal', 'full' oder 'beide' sein.", call. = FALSE)
}
lies_int <- function(position, name, minimum = 1L) {
   if (length(args) < position) return(NULL)
   text <- args[[position]]
   if (!grepl("^[0-9]+$", text)) {
      stop(name, " muss eine ganze Zahl >= ", minimum, " sein.", call. = FALSE)
   }
   wert <- suppressWarnings(as.integer(text))
   if (is.na(wert) || wert < minimum) {
      stop(name, " muss eine ganze Zahl >= ", minimum, " sein.", call. = FALSE)
   }
   wert
}
n_arg <- lies_int(2L, "n")
n_boot_arg <- lies_int(3L, "n_boot")
n_scenario_arg <- lies_int(4L, "n_scenario")
wiederholungen <- if (length(args) >= 5L) {
   lies_int(5L, "wiederholungen")
} else {
   1L
}
ausgabe <- if (length(args) >= 6L) args[[6L]] else "ergebnisse"
profil_arg <- if (length(args) >= 7L) args[[7L]] else "ja"
if (!profil_arg %in% c("ja", "nein")) {
   stop("profil muss 'ja' oder 'nein' sein.", call. = FALSE)
}
if (!nzchar(ausgabe)) {
   stop("ausgabe muss ein nichtleerer Pfad sein.", call. = FALSE)
}
warmup_arg <- Sys.getenv("AKTUAR_BENCHMARK_WARMUP", "ja")
if (!warmup_arg %in% c("ja", "nein")) {
   stop("AKTUAR_BENCHMARK_WARMUP muss 'ja' oder 'nein' sein.", call. = FALSE)
}

seed <- 12345L
root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Geschwindigkeit.R"))
dir.create(ausgabe, recursive = TRUE, showWarnings = FALSE)

datensaetze <- if (datensatz_arg == "beide") {
   c("minimal", "full")
} else {
   datensatz_arg
}
r_version <- paste(R.version$major, R.version$minor, sep = ".")
sicr_version <- as.character(utils::packageVersion("sicr"))

for (datensatz in datensaetze) {
   if (warmup_arg == "ja") {
      invisible(sicr_benchmark_lauf(
         datensatz,
         n = n_arg,
         n_boot = n_boot_arg,
         n_scenario = n_scenario_arg,
         seed = seed
      ))
   }
   laeufe <- vector("list", wiederholungen)
   for (i in seq_len(wiederholungen)) {
      res <- sicr_benchmark_lauf(
         datensatz,
         n = n_arg,
         n_boot = n_boot_arg,
         n_scenario = n_scenario_arg,
         seed = seed
      )
      zeile <- res$komponenten
      zeile$run <- as.integer(i)
      laeufe[[i]] <- zeile
   }
   komponenten <- do.call(rbind, laeufe)
   komponenten <- komponenten[, c(
      "dataset", "run", "seed", "n", "n_boot", "n_scenario", "backtest_n",
      "total_seconds", "process_seconds", "bootstrap_seconds",
      "scenarios_seconds", "diagnostics_seconds", "backtest_seconds"
   ), drop = FALSE]
   komponenten$r_version <- r_version
   komponenten$sicr_version <- sicr_version
   komponenten_pfad <- file.path(
      ausgabe,
      paste0("methode_geschwindigkeit_komponenten_", datensatz, ".csv")
   )
   utils::write.csv(komponenten, komponenten_pfad, row.names = FALSE)

   cat(sprintf(
      "Datensatz %s (R %s, sicr %s, Seed %d, n = %d, n_boot = %d x n, Szenarien n = %d, backtest n = %d, Wiederholungen %d):\n",
      datensatz, r_version, sicr_version, seed,
      komponenten$n[1L], komponenten$n_boot[1L],
      komponenten$n_scenario[1L], komponenten$backtest_n[1L],
      wiederholungen
   ))
   print(komponenten[, c(
      "run", "total_seconds", "process_seconds", "bootstrap_seconds",
      "scenarios_seconds", "diagnostics_seconds", "backtest_seconds"
   ), drop = FALSE], row.names = FALSE)

   if (profil_arg == "ja") {
      profil <- sicr_benchmark_profil(
         datensatz,
         n = n_arg,
         n_boot = n_boot_arg,
         n_scenario = n_scenario_arg,
         seed = seed,
         interval = 0.01
      )
      profil$r_version <- r_version
      profil$sicr_version <- sicr_version
      profil_pfad <- file.path(
         ausgabe,
         paste0("methode_geschwindigkeit_profil_", datensatz, ".csv")
      )
      utils::write.csv(profil, profil_pfad, row.names = FALSE)
      cat(sprintf("Funktionsprofil %s (Rprof, Intervall 0.01 s), Top 10 nach Gesamtzeit:\n",
                  datensatz))
      print(utils::head(profil[, c(
         "function_name", "total_seconds", "total_pct",
         "self_seconds", "self_pct"
      ), drop = FALSE], 10L), row.names = FALSE)
   }
   cat(sprintf("Geschrieben: %s%s\n", komponenten_pfad,
               if (profil_arg == "ja") paste0(", ", profil_pfad) else ""))
}
