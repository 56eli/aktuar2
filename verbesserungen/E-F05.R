# Korrektur zu E-F05 (in verbesserungen/E-F04.R zusammengeführt).
# E-F04, E-F05 und E-V01 definieren dieselbe Funktion indices_ok_v(); die
# gemeinsame Fassung prüft Struktur, Rückgabetyp und Reihenfolge.

.e_f05_ofile <- tryCatch(sys.frame(1)$ofile, error = function(e) NULL)
.e_f05_pfad <- if (!is.null(.e_f05_ofile)) {
   file.path(dirname(normalizePath(.e_f05_ofile)), "E-F04.R")
} else {
   file.path(Sys.getenv("AKTUAR_ROOT", "."), "verbesserungen", "E-F04.R")
}
if (!file.exists(.e_f05_pfad)) {
   stop("E-F04.R nicht gefunden: ", .e_f05_pfad, call. = FALSE)
}
sys.source(.e_f05_pfad, envir = environment())
rm(.e_f05_ofile, .e_f05_pfad)
