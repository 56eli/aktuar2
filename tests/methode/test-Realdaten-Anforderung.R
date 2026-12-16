library(testthat)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
checkliste <- file.path(root, "methode", "Realdaten_Anforderung.md")
lies <- function(pfad) {
   paste(readLines(pfad, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
}

test_that("Realdaten-Anforderung: Checkliste deckt Schema und Vorgaben ab", {
   expect_true(file.exists(checkliste))
   text <- lies(checkliste)

   abschnitte <- c(
      "Pflichtfelder von `base`",
      "Schadendaten (`claims_data`)",
      "Renten (`pool_of_annuities`, `active_annuities`)",
      "Sterbetafel und Altersverschiebung (`mortality`, `age_shift`)",
      "Exposure, Indizes und Rückversicherung",
      "Gleiche Preisbasis und Indexjahr",
      "Bewertungsstichtage und Mehrstichtagsdaten",
      "Vorgaben zu Statistik und Fenstern",
      "Lizenzen, Datenschutz und Ablage",
      "Abnahme vor dem ersten Reallauf"
   )
   for (a in abschnitte) expect_true(grepl(a, text, fixed = TRUE), info = a)

   spalten <- c(
      "Claim_id", "Origin_year", "Calendar_year", "Cl_payment_cal",
      "Cl_reserve", "An_payment_cal", "An_reserve", "Annuity_id",
      "Entering_year", "Annuity_start", "Annuity_end", "Birth_year",
      "Gender", "Annual_payment", "Dynamic", "Age", "Probability",
      "Age_shift", "Exposure", "Index_gross", "Index_re", "Priority",
      "Limit", "Base_year", "Margin_type", "Margin", "Quota_share"
   )
   for (s in spalten) {
      expect_true(grepl(paste0("`", s, "`"), text, fixed = TRUE), info = s)
   }

   begriffe <- c(
      "data_origin = \"real\"", "portfolio_label", "index_year",
      "ultimate_history_benchmark", "paid", "reserved", "drift_tolerance",
      "GPL-3"
   )
   for (b in begriffe) expect_true(grepl(b, text, fixed = TRUE), info = b)
})

test_that("Realdaten-Anforderung: verlinkt aus Realdaten, methode/README und README", {
   quellen <- c(
      file.path(root, "methode", "Realdaten.md"),
      file.path(root, "methode", "README.md"),
      file.path(root, "README.md")
   )
   for (q in quellen) {
      expect_true(file.exists(q), info = q)
      text <- lies(q)
      treffer <- regmatches(text, gregexpr(
         "\\]\\(([^)]*Realdaten_Anforderung\\.md)\\)", text
      ))[[1L]]
      expect_true(length(treffer) >= 1L, info = q)
      if (length(treffer) >= 1L) {
         ziel <- sub("^.*\\(([^)]*)\\)$", "\\1", treffer[1L])
         ziel <- sub("#.*$", "", ziel)
         pfad <- if (startsWith(ziel, "/")) ziel else {
            file.path(dirname(q), ziel)
         }
         expect_true(file.exists(pfad), info = paste(q, ziel))
      }
   }
})

test_that("Realdaten-Anforderung: relative Markdown-Links existieren", {
   text <- lies(checkliste)
   links <- regmatches(text, gregexpr("\\]\\([^)]+\\)", text))[[1L]]
   ziele <- sub("^\\]\\(([^)]*)\\)$", "\\1", links)
   ziele <- sub("#.*$", "", ziele)
   ziele <- ziele[nzchar(ziele) & !grepl("^(https?:|mailto:)", ziele)]
   expect_true(length(ziele) >= 3L)
   for (z in ziele) {
      pfad <- if (startsWith(z, "/")) z else {
         file.path(dirname(checkliste), z)
      }
      expect_true(file.exists(pfad), info = z)
   }
})
