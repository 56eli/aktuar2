# Korrektur zu D-F06 (in verbesserungen/D-F07.R zusammengeführt).
# D-F06 und D-F07 betreffen dieselbe Funktion
# generate_small_claims_future_annuities_v(); die gemeinsame Fassung enthält
# die Indexierung ab dem Anfalljahr und die klare Fehlermeldung bei nur einem
# Anfall- oder Abwicklungsjahr.
.d_f06_finde <- function(datei) {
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
.d_f06_pfad <- .d_f06_finde("D-F07.R")
sys.source(.d_f06_pfad, envir = environment())
rm(.d_f06_pfad, .d_f06_finde)
