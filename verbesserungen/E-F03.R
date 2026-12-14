# Korrektur zu E-F03 (in verbesserungen/E-F01.R zusammengeführt).
# E-F01, E-F02 und E-F03 betreffen dieselbe Funktion
# aggregate_large_claims_results_v(); die gemeinsame Fassung verwendet
# seq_len() fuer die bekannten Schaeden und enthaelt die Korrekturen E-F01
# und E-F02.
.e_f03_finde <- function(datei) {
   quelle <- NULL
   for (rahmen in rev(sys.frames())) {
      kandidat <- NULL
      if (exists("ofile", envir = rahmen, inherits = FALSE)) {
         kandidat <- get("ofile", envir = rahmen, inherits = FALSE)
      } else if (exists("exprs", envir = rahmen, inherits = FALSE) &&
                 exists("file", envir = rahmen, inherits = FALSE)) {
         kandidat <- get("file", envir = rahmen, inherits = FALSE)
      } else if (exists("srcfile", envir = rahmen, inherits = FALSE)) {
         kandidat <- get("srcfile", envir = rahmen, inherits = FALSE)
      }
      if (is.character(kandidat) && length(kandidat) == 1L) {
         if (file.exists(kandidat)) {
            quelle <- normalizePath(kandidat)
         } else if (exists("owd", envir = rahmen, inherits = FALSE)) {
            owd <- get("owd", envir = rahmen, inherits = FALSE)
            if (is.character(owd) && length(owd) == 1L &&
                file.exists(file.path(owd, kandidat))) {
               quelle <- normalizePath(file.path(owd, kandidat))
            }
         }
         if (!is.null(quelle)) break
      }
   }
   pfad <- if (!is.null(quelle)) {
      file.path(dirname(quelle), datei)
   } else {
      file.path(Sys.getenv("AKTUAR_ROOT", "."), "verbesserungen", datei)
   }
   if (!file.exists(pfad)) {
      stop(datei, " nicht gefunden: ", pfad, call. = FALSE)
   }
   pfad
}
.e_f03_pfad <- .e_f03_finde("E-F01.R")
sys.source(.e_f03_pfad, envir = environment())
rm(.e_f03_pfad, .e_f03_finde)
