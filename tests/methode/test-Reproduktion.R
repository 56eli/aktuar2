library(testthat)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
skript <- file.path(root, "gegenpruefung", "skripte", "both_ways_auswerten.R")
roh <- file.path(root, "gegenpruefung", "both_ways_roh.csv")
erwartet <- file.path(root, "gegenpruefung", "both_ways.csv")

test_that("Both-ways-Auswertung: R-Skript reproduziert gegenpruefung/both_ways.csv byte-identisch", {
   expect_true(file.exists(skript))
   expect_true(file.exists(roh))
   expect_true(file.exists(erwartet))

   sandkasten <- tempfile("both_ways_")
   dir.create(file.path(sandkasten, "gegenpruefung"), recursive = TRUE)
   on.exit(unlink(sandkasten, recursive = TRUE), add = TRUE)
   file.copy(roh, file.path(sandkasten, "gegenpruefung", "both_ways_roh.csv"))

   r_bin <- file.path(R.home("bin"), "R")
   ausgabe <- suppressWarnings(system2(
      r_bin,
      c("--vanilla", "--slave",
        shQuote(paste0("--file=", normalizePath(skript)))),
      env = c(paste0("AKTUAR_ROOT=", normalizePath(sandkasten))),
      stdout = TRUE, stderr = TRUE
   ))
   ziel <- file.path(sandkasten, "gegenpruefung", "both_ways.csv")
   expect_true(file.exists(ziel), info = paste(ausgabe, collapse = "\n"))
   expect_identical(readBin(ziel, "raw", file.info(ziel)$size),
                    readBin(erwartet, "raw", file.info(erwartet)$size))

   erg <- utils::read.csv(ziel, stringsAsFactors = FALSE, check.names = FALSE)
   expect_equal(nrow(erg), 30L)
   expect_true(all(erg$failed_original == 0L))
   expect_true(all(erg$failed_patch > 0L))
   expect_true(all(erg$diskriminiert == "ja"))
   expect_true(all(erg$mutation_testet == "ja"))
})

test_that("Both-ways-Auswertung: Reproduktion nutzt R und verweist nicht mehr auf Python", {
   expect_false(file.exists(file.path(root, "gegenpruefung", "skripte",
                                      "both_ways_auswerten.py")))
   skripte <- list.files(c(file.path(root, "gegenpruefung", "skripte"),
                           file.path(root, "nachpruefung", "skripte")),
                         pattern = "\\.py$", full.names = TRUE)
   expect_length(skripte, 0L)

   dokus <- c(
      file.path(root, "README.md"),
      file.path(root, "bericht", "bericht.Rmd"),
      file.path(root, "bericht", "bericht.md"),
      file.path(root, "gegenpruefung", "reproduktion.md"),
      file.path(root, "nachpruefung", "bericht.md"),
      file.path(root, "nachpruefung", "README.md"),
      file.path(root, ".github", "workflows", "r-tests.yml")
   )
   for (d in dokus) {
      expect_true(file.exists(d), info = d)
      text <- paste(readLines(d, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
      expect_false(grepl("python", text, ignore.case = TRUE), info = d)
   }

   repro <- paste(readLines(file.path(root, "gegenpruefung", "reproduktion.md"),
                            warn = FALSE, encoding = "UTF-8"), collapse = "\n")
   expect_true(grepl("Rscript gegenpruefung/skripte/both_ways_auswerten.R", repro,
                     fixed = TRUE))
})
