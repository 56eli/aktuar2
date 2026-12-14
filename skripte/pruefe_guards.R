# Prueft die beiden Render-Waechter gegen absichtlich fehlerhafte Eingaben.
# Aufruf aus der Repo-Wurzel: Rscript skripte/pruefe_guards.R
root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "skripte", "guards.R"))
source(file.path(root, "skripte", "grafiken.R"))

erwarte_fehler <- function(ausdruck, muster) {
   meldung <- tryCatch({
      force(ausdruck)
      NULL
   }, error = function(e) conditionMessage(e))
   if (is.null(meldung)) {
      stop("Wächter hat nicht angeschlagen: ", muster, call. = FALSE)
   }
   if (!grepl(muster, meldung, fixed = TRUE)) {
      stop("Falsche Wächter-Meldung (", muster, "): ", meldung, call. = FALSE)
   }
   invisible(TRUE)
}

# 1) Zuordnung Befund -> Methodenschritt
fehler <- daten_fehler(root)
gueltig <- utils::read.csv(file.path(root, "daten", "befunde_methodenschritt.csv"),
                           stringsAsFactors = FALSE, check.names = FALSE)
gueltig$schwere <- fehler$schwere[match(gueltig$ID, fehler$id)]
pruefe_methodenschritt(gueltig, fehler)
falscher_schritt <- gueltig
falscher_schritt$Schritt[1] <- "D.12"
erwarte_fehler(pruefe_methodenschritt(falscher_schritt, fehler),
               "Ungültiger Schritt")
erwarte_fehler(pruefe_methodenschritt(gueltig[-1, , drop = FALSE], fehler),
               "deckt nicht genau")
erwarte_fehler(pruefe_methodenschritt(rbind(gueltig, gueltig[1, , drop = FALSE]), fehler),
               "deckt nicht genau")
ohne_schwere <- gueltig
ohne_schwere$schwere[1] <- NA
erwarte_fehler(pruefe_methodenschritt(ohne_schwere, fehler), "Schwere fehlt")

# 2) Artefakt ohne externe Ressourcen/MathJax
pruefe_artefakt_html('<html><body><img src="data:image/png;base64,AAAA"></body></html>')
html_pfad <- file.path(root, "artefakt", "sicr_methode.html")
if (file.exists(html_pfad)) {
   html <- paste(readLines(html_pfad, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
   pruefe_artefakt_html(html)
}
erwarte_fehler(pruefe_artefakt_html('<script src="https://example.com/x.js"></script>'),
               "externe Ressourcen")
erwarte_fehler(pruefe_artefakt_html('<link href="//example.com/x.css" rel="stylesheet">'),
               "externe Ressourcen")
erwarte_fehler(pruefe_artefakt_html('<style>@import "x.css";</style>'),
               "externe Ressourcen")
erwarte_fehler(pruefe_artefakt_html('<style>body{background:url(https://example.com/a.png)}</style>'),
               "externe Ressourcen")
erwarte_fehler(pruefe_artefakt_html('<script src="MathJax.js"></script>'),
               "externe Ressourcen")

cat("Wächterprüfungen ok\n")
