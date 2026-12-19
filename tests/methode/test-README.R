library(testthat)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
readme <- file.path(root, "README.md")
# Die Stufen des früheren README liegen in doku/; geprüft wird README plus doku.
dokus <- file.path(root, "doku", c("METHODE.md", "AUDITS.md", "ERGAENZUNGEN.md",
                                   "ANHANG.md", "GESCHWINDIGKEIT.md"))
lies <- function(pfad) {
   paste(readLines(pfad, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
}
alles <- function() {
   paste(vapply(c(readme, dokus), lies, character(1)), collapse = "\n")
}

markdown_anker <- function(pfad) {
   text <- lies(pfad)
   ids <- regmatches(text, gregexpr("<a[[:space:]]+id=[\"'][^\"']+[\"']", text))[[1L]]
   ids <- sub("^.*id=[\"']([^\"']+)[\"']$", "\\1", ids)
   zeilen <- strsplit(text, "\n", fixed = TRUE)[[1L]]
   ueberschriften <- zeilen[grepl("^#{1,6}[[:space:]]", zeilen)]
   slugs <- vapply(ueberschriften, function(z) {
      z <- sub("^#{1,6}[[:space:]]+", "", z)
      z <- tolower(z)
      z <- gsub("[`*]", "", z)
      z <- gsub("[^\\p{L}\\p{N} _-]", "", z, perl = TRUE)
      z <- gsub(" ", "-", z, fixed = TRUE)
      unname(z)
   }, character(1))
   unique(c(ids, slugs))
}

test_that("README: drei Stufen und Kernverweise sind vorhanden", {
   expect_true(file.exists(readme))
   kurz <- lies(readme)
   for (d in dokus) {
      expect_true(grepl(sprintf("](doku/%s)", basename(d)), kurz, fixed = TRUE),
                  info = d)
   }
   text <- alles()
   stufen <- c("## Stufe 1: Methode",
               "## Stufe 2: Audits und Befunde",
               "## Stufe 3: Ergänzungen seit PR #3")
   for (h in stufen) {
      expect_true(grepl(h, text, fixed = TRUE), info = h)
   }
   positionen <- vapply(stufen, function(h) regexpr(h, text, fixed = TRUE)[1L],
                        integer(1))
   expect_true(all(positionen > 0L) && all(diff(positionen) > 0L))

   for (begriff in c("sicr", "1.1.1", "c0ad2ad", "GPL-3",
                     "12 Verbesserungsvorschläge", "0 kritisch", "8 hoch",
                     "Realdaten_Anforderung.md", "M8_Evidenz.md",
                     "https://tanjaki.duckdns.org/sicr/",
                     "methode/Realdaten.md", "freclaimset3fire9207",
                     "FR/Proxy-only", "methode/Realdaten_Kalibrierung.R",
                     "methode_kalibrierung_casdatasets.R",
                     "Methodendiagnose", "CSV-Exporten", "Login-Bremse",
                     "Realdaten-Uploads")) {
      expect_true(grepl(begriff, text, fixed = TRUE), info = begriff)
   }
   for (ziel in c("methode/M1.R", "methode/M1b.R", "methode/M2.R",
                  "methode/M3.R", "methode/M4.R", "methode/M5.R",
                  "methode/M6.R", "methode/Standard.R",
                  "methode/Validierung.R", "methode/E2E.R")) {
      expect_true(grepl(ziel, text, fixed = TRUE), info = ziel)
   }
})

test_that("README: relative Links und Anker sind auflösbar", {
   paare <- do.call(rbind, lapply(c(readme, dokus), function(datei) {
      ohne_code <- gsub("(?s)```.*?```", "", lies(datei), perl = TRUE)
      treffer <- regmatches(ohne_code,
                            gregexpr("\\[[^]]*\\]\\(([^)]+)\\)", ohne_code))[[1L]]
      ziele <- sub("^\\[[^]]*\\]\\(([^)]+)\\)$", "\\1", treffer)
      ziele <- gsub("^<|>$", "", ziele)
      if (!length(ziele)) return(NULL)
      data.frame(datei = datei, ziel = ziele, stringsAsFactors = FALSE)
   }))
   expect_true(nrow(paare) > 50L)
   paare <- unique(paare[!grepl("^(https?:|mailto:)", paare$ziel), ])
   expect_true(nrow(paare) >= 40L)

   for (i in seq_len(nrow(paare))) {
      ziel <- paare$ziel[i]
      basis <- dirname(paare$datei[i])
      teile <- strsplit(ziel, "#", fixed = TRUE)[[1L]]
      pfad <- teile[1L]
      anker <- if (length(teile) > 1L) paste(teile[-1L], collapse = "#") else ""
      if (nzchar(pfad)) {
         ziel_pfad <- if (startsWith(pfad, "/")) pfad else file.path(basis, pfad)
         expect_true(file.exists(ziel_pfad), info = ziel)
         if (nzchar(anker) && grepl("\\.md$", ziel_pfad)) {
            expect_true(anker %in% markdown_anker(ziel_pfad), info = ziel)
         }
      } else if (nzchar(anker)) {
         expect_true(anker %in% markdown_anker(paare$datei[i]), info = ziel)
      }
   }
})

test_that("README: Änderungsliste nennt jeden PR seit #3", {
   text <- alles()
   start <- regexpr("### Vollständige Änderungsliste seit PR #3", text,
                    fixed = TRUE)[1L]
   ende <- regexpr("### Owner-Entscheidungen und offene Punkte", text,
                   fixed = TRUE)[1L]
   abschnitt <- if (start > 0L && ende > start) {
      substr(text, start, ende - 1L)
   } else {
      ""
   }
   treffer <- regmatches(
      abschnitt,
      gregexpr("https://github\\.com/56eli/aktuar2/pull/[0-9]+", abschnitt)
   )[[1L]]
   nummern <- as.integer(sub("^.*/pull/", "", treffer))
   erwartet <- c(3:11, 13:24, 26:42, 44:50, 52, 53, 54, 56, 57, 59, 60, 61, 62, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78)
   fehlend <- setdiff(erwartet, nummern)
   expect_length(fehlend, 0L)
   for (n in erwartet) {
      expect_true(n %in% nummern, info = paste("PR", n))
   }
})

test_that("README: Kalibrierstatus und Testzahlen sind aktuell", {
   text <- alles()
   for (alt in c("Kalibrierung der `methode/`-Diagnosen zurückgestellt",
                 "163 `test_that`-Blöcke mit 2410 Erwartungen",
                 "163 Blöcke/2410 Erwartungen")) {
      expect_false(grepl(alt, text, fixed = TRUE), info = alt)
   }
   dateien <- c(
      list.files(file.path(root, "befunde"), "^test-.*\\.R$", full.names = TRUE),
      list.files(file.path(root, "tests", "verbesserungen"), "^test-.*\\.R$",
                 full.names = TRUE),
      list.files(file.path(root, "tests", "methode"), "^test-.*\\.R$",
                 full.names = TRUE)
   )
   inhalt <- vapply(dateien, function(f) lies(f), character(1))
   zaehle <- function(muster) {
      sum(vapply(inhalt, function(x) {
         length(regmatches(x, gregexpr(muster, x, perl = TRUE))[[1L]])
      }, integer(1)))
   }
   bloecke <- zaehle("test_that\\(")
   erwartungen <- zaehle("expect_[A-Za-z0-9_]+\\(")
   expect_true(grepl(sprintf("%d `test_that`-Blöcke mit %d Erwartungen",
                             bloecke, erwartungen), text, fixed = TRUE),
               info = sprintf("Blöcke %d, Erwartungen %d", bloecke, erwartungen))
})
