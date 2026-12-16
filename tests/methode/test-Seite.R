library(testthat)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
lies <- function(pfad) {
   paste(readLines(pfad, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
}
seite <- file.path(root, "docs")

test_that("Methodenseite: Dateien vorhanden und selbstenthalten", {
   dateien <- c("index.html", "methode.js", "app.js", "style.css", "README.md", ".nojekyll")
   for (d in dateien) {
      expect_true(file.exists(file.path(seite, d)), info = d)
   }
   html <- lies(file.path(seite, "index.html"))
   css <- lies(file.path(seite, "style.css"))
   js <- paste(lies(file.path(seite, "methode.js")),
               lies(file.path(seite, "app.js")), sep = "\n")

   # Keine externen Skripte, Stile, Schriften, Bilder oder Frames.
   expect_false(grepl("(?i)<script[^>]*\\bsrc\\s*=\\s*[\"']?(https?:)?//", html, perl = TRUE))
   expect_false(grepl("(?i)<link[^>]*\\bhref\\s*=\\s*[\"']?(https?:)?//", html, perl = TRUE))
   expect_false(grepl("(?i)@import", html, perl = TRUE))
   expect_false(grepl("(?i)@import", css, perl = TRUE))
   expect_false(grepl("(?i)url\\(\\s*[\"']?(https?:)?//", css, perl = TRUE))
   expect_false(grepl("(?i)<(iframe|object|embed|video|audio)\\b", html, perl = TRUE))
   expect_false(grepl("(?i)<script[^>]*mathjax", html, perl = TRUE))

   # Ressourcen-Tags zeigen nur auf lokale, vorhandene Dateien unter docs/.
   script_tags <- regmatches(html, gregexpr("(?is)<script[^>]*>", html, perl = TRUE))[[1L]]
   srcs <- sub("^.*\\bsrc\\s*=\\s*[\"']([^\"']+)[\"'].*$", "\\1", script_tags, ignore.case = TRUE)
   srcs <- unique(srcs[grepl("\\bsrc\\s*=", script_tags, ignore.case = TRUE)])
   expect_setequal(srcs, c("methode.js", "app.js"))
   for (s in srcs) expect_true(file.exists(file.path(seite, s)), info = s)

   link_tags <- regmatches(html, gregexpr("(?is)<link[^>]*>", html, perl = TRUE))[[1L]]
   hrefs <- sub("^.*\\bhref\\s*=\\s*[\"']([^\"']+)[\"'].*$", "\\1", link_tags, ignore.case = TRUE)
   expect_true("style.css" %in% hrefs)
   for (h in hrefs) {
      expect_false(grepl("^(https?:)?//", h), info = h)
      expect_true(file.exists(file.path(seite, h)), info = h)
   }

   # Keine Netzwerk-APIs in den clientseitigen Skripten.
   for (muster in c("fetch\\s*\\(", "XMLHttpRequest", "WebSocket", "EventSource",
                    "sendBeacon", "importScripts", "https?://")) {
      expect_false(grepl(muster, js, perl = TRUE), info = muster)
   }
})

test_that("Methodenseite: Abgrenzung, Annahmen, Quellen und Bedienelemente", {
   html <- lies(file.path(seite, "index.html"))
   for (begriff in c("vereinfachte", "illustrative", "kein Ersatz für",
                     "sicr", "1:1-Umsetzung", "keine Realbestände",
                     "M1", "M5", "M6", "Typ 7", "TVaR", "VaR",
                     "Unterdeckungswahrscheinlichkeit", "Quantile",
                     "https://github.com/56eli/aktuar2/blob/main/README.md",
                     "https://github.com/56eli/aktuar2/blob/main/methode/README.md",
                     "https://github.com/56eli/aktuar2/blob/main/analyse/empfehlungen_methode.md",
                     "https://github.com/56eli/aktuar2/blob/main/bericht/bericht.md",
                     "https://github.com/56eli/aktuar2/blob/main/docs/README.md",
                     "https://tanjaki.duckdns.org/sicr/",
                     "freclaimset3fire9207", "Methodendiagnose",
                     "Login-Bremse", "Realdaten-Uploads")) {
      expect_true(grepl(begriff, html, fixed = TRUE), info = begriff)
   }
   for (feld in c("jahre", "schaedenProJahr", "mittlereSchadenhoehe",
                  "schadenCv", "grossschadenSchwelle", "abwicklungsFaktor",
                  "startOfTail", "endOfTail", "tailFaktor", "indexierung",
                  "rentenAnteil", "sterblichkeit", "quote", "xlPrioritaet",
                  "xlLimit", "simulationen", "seed", "niveau",
                  "schadenzahlStochastisch")) {
      expect_true(grepl(paste0("id=\"", feld, "\""), html, fixed = TRUE), info = feld)
   }
   for (preset in c("basis", "xlStress", "langlebigkeit", "duenn")) {
      expect_true(grepl(paste0("data-preset=\"", preset, "\""), html, fixed = TRUE),
                  info = preset)
      expect_true(grepl(paste0(preset, ":"), lies(file.path(seite, "methode.js")),
                        fixed = TRUE), info = preset)
   }
   # Das Formular ist ohne externes Framework bedienbar und hat einen Fehlerbereich.
   expect_true(grepl("id=\"modell-formular\"", html, fixed = TRUE))
   expect_true(grepl("id=\"fehler\"", html, fixed = TRUE))
   expect_true(grepl("role=\"alert\"", html, fixed = TRUE))
})

test_that("Methodenseite: dokumentierte Rechenbeispiele und Reproduktion", {
   doku <- lies(file.path(seite, "README.md"))
   node_test <- file.path(root, "tests", "site", "methode.test.cjs")
   expect_true(file.exists(node_test))
   for (begriff in c("Abgrenzung zu sicr", "vereinfachte", "illustrative",
                     "kein Ersatz", "Rechenbeispiele",
                     "node --test tests/site/methode.test.cjs",
                     "Rscript skripte/einzeltest.R tests/methode/test-Seite.R",
                     "basis", "xlStress", "langlebigkeit", "duenn",
                     "3.227.096", "646.127", "2.580.970",
                     "3.221.051", "3.728.793", "3.862.666",
                     "4.215.661", "3.545.840", "300.502",
                     "https://tanjaki.duckdns.org/sicr/",
                     "freclaimset3fire9207", "Methodendiagnose",
                     "CSV-Exporten", "Login-Bremse", "Realdaten-Uploads",
                     "methode/Realdaten.md")) {
      expect_true(grepl(begriff, doku, fixed = TRUE), info = begriff)
   }
   test_text <- lies(node_test)
   for (begriff in c("node:test", "Dokumentierte Preset-Rechenbeispiele",
                     "3227096", "646127", "2580970",
                     "3728793", "3862666", "419613", "785820")) {
      expect_true(grepl(begriff, test_text, fixed = TRUE), info = begriff)
   }
})

test_that("Methodenseite: README und Methodendoku verweisen auf die Seite", {
   readme <- lies(file.path(root, "README.md"))
   methode <- lies(file.path(root, "methode", "README.md"))
   for (text in list(readme, methode)) {
      expect_true(grepl("docs/index.html", text, fixed = TRUE))
      expect_true(grepl("https://56eli.github.io/aktuar2/", text, fixed = TRUE) &&
                     !grepl("nach Aktivierung von GitHub Pages", text, fixed = TRUE))
      expect_true(grepl("GitHub Pages", text, fixed = TRUE))
   }
   expect_true(grepl("kein Ersatz", readme, fixed = TRUE))
   expect_false(grepl("noch nicht Teil dieses Repositories", readme, fixed = TRUE))
   expect_true(file.exists(file.path(root, "docs", "index.html")))
   expect_true(grepl("docs/index.html", readme, fixed = TRUE))
})
