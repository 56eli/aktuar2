# Korrektur zu D-F03
#
# compute_small_claims() wendet die Quota-Share-Quote positionsabhaengig an:
# `reinsurance$Quota_share[reinsurance$Origin_year %in% first:last]`.
# Die Reihenfolge/Vollstaendigkeit des Datensatzes wird nicht geprueft. Bei
# unsortierten, unvollstaendigen oder zusaetzliche Jahre enthaltenden
# RV-Daten wird die Quote dadurch dem falschen Anfalljahr zugeordnet; bei
# abweichender Laenge wird sie sogar spaltenweise durch die Matrix recycelt.
#
# Die Korrektur erzeugt einen nach Anfalljahren vollstaendigen und sortierten
# Datensatz und uebergibt diesen an die Originalfunktion. Sie ist identisch mit
# der Korrektur zu D-F02 und wird dort definiert, damit es nur eine Umsetzung
# von compute_small_claims_v() gibt.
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
   file.path(dirname(.quelle), "D-F02.R")
} else {
   file.path(Sys.getenv("AKTUAR_ROOT", "."), "verbesserungen", "D-F02.R")
}
if (!file.exists(.pfad)) stop("D-F02.R nicht gefunden: ", .pfad, call. = FALSE)
sys.source(.pfad, envir = environment())
rm(.quelle, .pfad)
