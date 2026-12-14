# Korrektur zu D-F06 (in verbesserungen/D-F07.R zusammengeführt).
# D-F06 und D-F07 betreffen dieselbe Funktion
# generate_small_claims_future_annuities_v(); die gemeinsame Fassung enthält
# die Indexierung ab dem Anfalljahr und die klare Fehlermeldung bei nur einem
# Anfall- oder Abwicklungsjahr.

.d_f06_ofile <- tryCatch(sys.frame(1)$ofile, error = function(e) NULL)
.d_f06_pfad <- if (!is.null(.d_f06_ofile)) {
   file.path(dirname(normalizePath(.d_f06_ofile)), "D-F07.R")
} else {
   file.path(Sys.getenv("AKTUAR_ROOT", "."), "verbesserungen", "D-F07.R")
}
if (!file.exists(.d_f06_pfad)) {
   stop("D-F07.R nicht gefunden: ", .d_f06_pfad, call. = FALSE)
}
sys.source(.d_f06_pfad, envir = environment())
rm(.d_f06_ofile, .d_f06_pfad)
