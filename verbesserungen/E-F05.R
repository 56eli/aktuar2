# Korrektur zu E-F05 (in verbesserungen/E-F04.R zusammengeführt).
# E-F04, E-F05 und E-V01 definieren dieselbe Funktion indices_ok_v(); die
# gemeinsame Fassung prüft Struktur, Rückgabetyp und Reihenfolge.
.quelle <- local({
   for (rahmen in rev(sys.frames())) {
      wert <- NULL
      if (exists("ofile", envir = rahmen, inherits = FALSE)) {
         wert <- get("ofile", envir = rahmen, inherits = FALSE)
      } else if (exists("exprs", envir = rahmen, inherits = FALSE) &&
                 exists("file", envir = rahmen, inherits = FALSE)) {
         wert <- get("file", envir = rahmen, inherits = FALSE)
      } else if (exists("srcfile", envir = rahmen, inherits = FALSE)) {
         wert <- get("srcfile", envir = rahmen, inherits = FALSE)
      }
      if (!is.character(wert) || length(wert) != 1L) next
      pfad <- if (file.exists(wert)) {
         wert
      } else if (exists("owd", envir = rahmen, inherits = FALSE)) {
         owd <- get("owd", envir = rahmen, inherits = FALSE)
         if (is.character(owd) && length(owd) == 1L) file.path(owd, wert) else ""
      } else ""
      if (nzchar(pfad) && file.exists(pfad)) return(normalizePath(pfad))
   }
   NULL
})
.pfad <- if (!is.null(.quelle)) {
   file.path(dirname(.quelle), "E-F04.R")
} else {
   file.path(Sys.getenv("AKTUAR_ROOT", "."), "verbesserungen", "E-F04.R")
}
if (!file.exists(.pfad)) stop("E-F04.R nicht gefunden: ", .pfad, call. = FALSE)
sys.source(.pfad, envir = environment())
rm(.quelle, .pfad)
