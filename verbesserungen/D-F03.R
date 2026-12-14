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
.d_f03_finde <- function(datei) {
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
.d_f03_pfad <- .d_f03_finde("D-F02.R")
sys.source(.d_f03_pfad, envir = environment())
rm(.d_f03_pfad, .d_f03_finde)
