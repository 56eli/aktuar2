# Laedt alle Korrektur- und Verbesserungsdateien aus verbesserungen/ in eine
# Umgebung. Zusammengefuehrte Funktionen (z. B. aggregate_large_claims_results_v,
# indices_ok_v, generate_small_claims_future_annuities_v) bleiben dabei in
# ihrer vollstaendigen Fassung erhalten.
#
# Verwendung aus der Repo-Wurzel:
#   source("verbesserungen/laden.R")
#   lade_korrekturen()
# Optional in eine eigene Umgebung:
#   env <- new.env(parent = globalenv())
#   lade_korrekturen(envir = env)
lade_korrekturen <- function(envir = parent.frame(),
                             root = Sys.getenv("AKTUAR_ROOT", ".")) {
   root <- normalizePath(root, mustWork = TRUE)
   verzeichnis <- file.path(root, "verbesserungen")
   dateien <- sort(list.files(verzeichnis, "^[A-F]-[A-Z][0-9]+\\.R$",
                              full.names = TRUE))
   if (length(dateien) == 0L) {
      stop("Keine Korrekturdateien in ", verzeichnis, call. = FALSE)
   }
   alt <- Sys.getenv("AKTUAR_ROOT", unset = NA_character_)
   Sys.setenv(AKTUAR_ROOT = root)
   on.exit({
      if (is.na(alt)) Sys.unsetenv("AKTUAR_ROOT") else Sys.setenv(AKTUAR_ROOT = alt)
   }, add = TRUE)
   for (datei in dateien) {
      sys.source(datei, envir = envir)
   }
   invisible(dateien)
}
