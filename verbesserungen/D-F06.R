# Korrektur zu D-F06 (in verbesserungen/D-F07.R zusammengeführt).
# D-F06 und D-F07 betreffen dieselbe Funktion
# generate_small_claims_future_annuities_v(); die gemeinsame Fassung enthält
# die Indexierung ab dem Anfalljahr und die klare Fehlermeldung bei nur einem
# Anfall- oder Abwicklungsjahr.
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
   file.path(dirname(.quelle), "D-F07.R")
} else {
   file.path(Sys.getenv("AKTUAR_ROOT", "."), "verbesserungen", "D-F07.R")
}
if (!file.exists(.pfad)) stop("D-F07.R nicht gefunden: ", .pfad, call. = FALSE)
sys.source(.pfad, envir = environment())
rm(.quelle, .pfad)
