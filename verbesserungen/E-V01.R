# Verbesserung E-V01 (in verbesserungen/E-F04.R zusammengeführt).
# Die gemeinsame Fassung von indices_ok_v() enthält die Strukturprüfung
# (E-F04), den logischen Rückgabewert (E-F05) und die Prüfung mit
# is.unsorted() statt einer sortierten Kopie (E-V01).

.e_v01_ofile <- tryCatch(sys.frame(1)$ofile, error = function(e) NULL)
.e_v01_pfad <- if (!is.null(.e_v01_ofile)) {
   file.path(dirname(normalizePath(.e_v01_ofile)), "E-F04.R")
} else {
   file.path(Sys.getenv("AKTUAR_ROOT", "."), "verbesserungen", "E-F04.R")
}
if (!file.exists(.e_v01_pfad)) {
   stop("E-F04.R nicht gefunden: ", .e_v01_pfad, call. = FALSE)
}
sys.source(.e_v01_pfad, envir = environment())
rm(.e_v01_ofile, .e_v01_pfad)
