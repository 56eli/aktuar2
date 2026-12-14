# Korrektur zu E-F03 (in verbesserungen/E-F01.R zusammengeführt).
# E-F01, E-F02 und E-F03 betreffen dieselbe Funktion
# aggregate_large_claims_results_v(); die gemeinsame Fassung verwendet
# seq_len() fuer die bekannten Schaeden und enthaelt die Korrekturen E-F01
# und E-F02.
.e_f03_pfad <- local({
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
      if (nzchar(pfad) && file.exists(pfad)) {
         return(file.path(dirname(normalizePath(pfad)), "E-F01.R"))
      }
   }
   file.path(Sys.getenv("AKTUAR_ROOT", "."), "verbesserungen", "E-F01.R")
})
if (!file.exists(.e_f03_pfad)) stop("E-F01.R nicht gefunden: ", .e_f03_pfad, call. = FALSE)
sys.source(.e_f03_pfad, envir = environment())
rm(.e_f03_pfad)
