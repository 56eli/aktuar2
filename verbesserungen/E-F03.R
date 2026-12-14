# Korrektur zu E-F03 (in verbesserungen/E-F01.R zusammengeführt).
# E-F01, E-F02 und E-F03 betreffen dieselbe Funktion
# aggregate_large_claims_results_v(); die gemeinsame Fassung verwendet
# seq_len() fuer die bekannten Schaeden und enthaelt die Korrekturen E-F01
# und E-F02.

.e_f03_ofile <- tryCatch(sys.frame(1)$ofile, error = function(e) NULL)
.e_f03_pfad <- if (!is.null(.e_f03_ofile)) {
   file.path(dirname(normalizePath(.e_f03_ofile)), "E-F01.R")
} else {
   file.path(Sys.getenv("AKTUAR_ROOT", "."), "verbesserungen", "E-F01.R")
}
if (!file.exists(.e_f03_pfad)) {
   stop("E-F01.R nicht gefunden: ", .e_f03_pfad, call. = FALSE)
}
sys.source(.e_f03_pfad, envir = environment())
rm(.e_f03_ofile, .e_f03_pfad)
