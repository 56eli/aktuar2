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
.d_f03_ofile <- tryCatch(sys.frame(1)$ofile, error = function(e) NULL)
.d_f03_pfad <- if (!is.null(.d_f03_ofile)) {
   file.path(dirname(normalizePath(.d_f03_ofile)), "D-F02.R")
} else {
   file.path(Sys.getenv("AKTUAR_ROOT", "."), "verbesserungen", "D-F02.R")
}
if (!file.exists(.d_f03_pfad)) {
   stop("D-F02.R nicht gefunden: ", .d_f03_pfad, call. = FALSE)
}
source(.d_f03_pfad, local = TRUE)
rm(.d_f03_ofile, .d_f03_pfad)
