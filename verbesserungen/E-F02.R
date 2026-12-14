# Korrektur zu E-F02 (in verbesserungen/E-F01.R zusammengeführt).
# E-F01, E-F02 und E-F03 betreffen dieselbe Funktion
# aggregate_large_claims_results_v(); die gemeinsame Fassung ordnet die
# RV-Daten per match() zu und wendet die Korrekturen E-F01 und E-F03 mit an.

.e_f02_ofile <- tryCatch(sys.frame(1)$ofile, error = function(e) NULL)
.e_f02_pfad <- if (!is.null(.e_f02_ofile)) {
   file.path(dirname(normalizePath(.e_f02_ofile)), "E-F01.R")
} else {
   file.path(Sys.getenv("AKTUAR_ROOT", "."), "verbesserungen", "E-F01.R")
}
if (!file.exists(.e_f02_pfad)) {
   stop("E-F01.R nicht gefunden: ", .e_f02_pfad, call. = FALSE)
}
sys.source(.e_f02_pfad, envir = environment())
rm(.e_f02_ofile, .e_f02_pfad)
