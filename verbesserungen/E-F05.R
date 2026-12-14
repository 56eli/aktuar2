# Korrektur zu E-F05 (in verbesserungen/E-F04.R zusammengeführt).
# E-F04, E-F05 und E-V01 definieren dieselbe Funktion indices_ok_v(); die
# gemeinsame Fassung prüft Struktur, Rückgabetyp und Reihenfolge.
.e_f05_finde <- function(datei) {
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
.e_f05_pfad <- .e_f05_finde("E-F04.R")
sys.source(.e_f05_pfad, envir = environment())
rm(.e_f05_pfad, .e_f05_finde)
