# Verbesserung E-V01 (in verbesserungen/E-F04.R zusammengeführt).
# Die gemeinsame Fassung von indices_ok_v() enthält die Strukturprüfung
# (E-F04), den logischen Rückgabewert (E-F05) und die Prüfung mit
# is.unsorted() statt einer sortierten Kopie (E-V01).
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
