# Korrektur zu E-F03 (in verbesserungen/E-F01.R zusammengeführt).
# E-F01, E-F02 und E-F03 betreffen dieselbe Funktion
# aggregate_large_claims_results_v(); die gemeinsame Fassung verwendet
# seq_len() fuer die bekannten Schaeden und enthaelt die Korrekturen E-F01
# und E-F02.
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
   file.path(dirname(.quelle), "E-F01.R")
} else {
   file.path(Sys.getenv("AKTUAR_ROOT", "."), "verbesserungen", "E-F01.R")
}
if (!file.exists(.pfad)) stop("E-F01.R nicht gefunden: ", .pfad, call. = FALSE)
sys.source(.pfad, envir = environment())
rm(.quelle, .pfad)
