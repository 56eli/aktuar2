library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Simulation.R"))
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "Geschwindigkeit.R"))

m14_serialize <- function(x) serialize(x, NULL, version = 2L)

m14_claims_ok_ergebnis <- function(fun, claims_data, last_orig_year) {
   ausgabe <- utils::capture.output(
      wert <- tryCatch(
         fun(claims_data, last_orig_year),
         error = function(e) paste0("ERROR: ", conditionMessage(e))
      )
   )
   list(value = wert, output = ausgabe)
}

test_that("M14: claims_data_ok-Schnellpfad entspricht Paket inklusive Meldungen", {
   base <- sicr_benchmark_base("minimal")
   gueltig <- base$claims_data
   last <- base$last_orig_year
   faelle <- list(
      gueltig = gueltig,
      zusatzspalte = transform(gueltig, Extra = seq_len(nrow(gueltig))),
      null = NULL,
      kein_df = 1:3,
      leer = gueltig[0, , drop = FALSE],
      spalte_fehlt = gueltig[, setdiff(names(gueltig), "Claim_id"),
                             drop = FALSE],
      doppelt = rbind(gueltig, gueltig[1L, , drop = FALSE]),
      typ_falsch = transform(gueltig, Origin_year = as.character(Origin_year)),
      zahl_typ_falsch = transform(
         gueltig, Cl_payment_cal = as.character(Cl_payment_cal)
      ),
      origin_na = local({
         x <- gueltig
         x$Origin_year[1L] <- NA_integer_
         x
      }),
      reserve_na = local({
         x <- gueltig
         x$Cl_reserve[1L] <- NA_real_
         x
      }),
      origin_zukunft = local({
         x <- gueltig
         x$Origin_year[1L] <- last + 1L
         x
      }),
      cal_vor_origin = local({
         x <- gueltig
         x$Calendar_year[1L] <- x$Origin_year[1L] - 1L
         x
      }),
      cal_zukunft = local({
         x <- gueltig
         x$Calendar_year[1L] <- last + 1L
         x
      }),
      doppelte_namen = local({
         x <- gueltig
         names(x)[names(x) == "Calendar_year"] <- "Claim_id"
         x
      }),
      klasse = structure(gueltig, class = c("data.table", "data.frame"))
   )
   for (nm in names(faelle)) {
      erwartet <- m14_claims_ok_ergebnis(
         sicr::claims_data_ok, faelle[[nm]], last
      )
      schnell <- m14_claims_ok_ergebnis(
         .sicr_claims_data_ok_fast, faelle[[nm]], last
      )
      expect_identical(schnell, erwartet, info = nm)
      expect_identical(
         schnell, m14_claims_ok_ergebnis(
            function(d, y) {
               .sicr_memo_reset("claims_data_ok")
               sicr_memo_claims_data_ok(d, y)
            },
            faelle[[nm]], last
         ),
         info = paste(nm, "Memo-Wrapper")
      )
   }
   voll <- sicr_benchmark_base("full")
   expect_identical(
      .sicr_claims_data_ok_fast(voll$claims_data, voll$last_orig_year),
      sicr::claims_data_ok(voll$claims_data, voll$last_orig_year)
   )
})

test_that("M14: prepare_data-Schnellpfade behandeln Nullwerte und Faktoren exakt", {
   base <- sicr_benchmark_base("minimal")
   indices <- sicr::add_transition_factor(
      sicr::expand_historic_indices(
         base$historic_indices,
         first_orig_year = base$first_orig_year,
         last_orig_year = base$last_orig_year,
         index_gross_future = base$index_gross_future,
         index_re_future = base$index_re_future
      ),
      index_year = base$index_year
   )
   # Null- und negative Nullwerte in den indizierten Spalten muessen exakt
   # den Paket-ifelse-Zweig treffen (positive Null, keine NaN durch 0/0).
   ac <- sicr::add_columns(
      sicr::add_missing_years(
         sicr::reduce_data(base$claims_data, indices, base$threshold),
         base$last_orig_year
      )
   )
   ac$Cl_payment_cal[1L] <- 0
   ac$An_payment_cal[1L] <- -0
   ac$Cl_reserve[1L] <- -0
   ac$An_reserve[1L] <- 0
   ac$Cl_payment_cal[2L] <- -0
   ac$Cl_reserve[2L] <- 0
   expect_identical(
      sicr_add_indexed_columns(ac, indices),
      sicr::add_indexed_columns(ac, indices)
   )
   expect_identical(
      m14_serialize(sicr_add_indexed_columns(ac, indices)),
      m14_serialize(sicr::add_indexed_columns(ac, indices))
   )
   # Faktor 0 mit Nullzahlung: ifelse liefert 0, direkte Division wuerde NaN
   # erzeugen; der Schnellpfad muss auf den Paket-Ifelse-Zweig fallen.
   zero_indices <- indices
   jahr <- zero_indices$Calendar_year[which(
      zero_indices$Calendar_year == ac$Calendar_year[1L]
   )[1L]]
   zero_indices$Transition_factor[zero_indices$Calendar_year == jahr] <- 0
   expect_identical(
      sicr_add_indexed_columns(ac, zero_indices),
      sicr::add_indexed_columns(ac, zero_indices)
   )
   expect_identical(
      m14_serialize(sicr_add_indexed_columns(ac, zero_indices)),
      m14_serialize(sicr::add_indexed_columns(ac, zero_indices))
   )
   # Mehrere Origin_years je Claim_id: nicht zusammenhaengende Gruppen in
   # reduce_data/add_columns/add_indexed_columns bleiben bitgleich. Die
   # Zahlungen von "a" liegen in zwei getrennten Runs (5 und 6), sodass nur
   # die zusammenhaengende Claim_id-Gruppierung die Schwelle 8 ueberschreitet.
   multi <- data.frame(
      Claim_id = c("a", "a", "b"),
      Origin_year = c(2020L, 2021L, 2020L),
      Calendar_year = c(2020, 2022, 2021),
      Cl_payment_cal = c(5, 6, 1),
      Cl_reserve = c(0, 0, 0),
      An_payment_cal = c(0, 0, 0),
      An_reserve = c(0, 0, 0),
      stringsAsFactors = FALSE
   )
   idx1 <- data.frame(
      Calendar_year = 2000:2025,
      Index_gross = 0,
      Index_re = 0,
      Transition_factor = 1,
      stringsAsFactors = FALSE
   )
   attr(idx1, "index_year") <- 2022L
   ref_multi <- sicr::reduce_data(multi, idx1, 8)
   expect_identical(sicr_reduce_data(multi, idx1, 8), ref_multi)
   expect_true(any(ref_multi$Claim_id == "a"))
   expect_false(any(ref_multi$Claim_id == "b"))
   ac_multi <- sicr_add_columns(multi)
   expect_identical(ac_multi, sicr::add_columns(multi))
   expect_identical(
      sicr_add_indexed_columns(ac_multi, idx1),
      sicr::add_indexed_columns(ac_multi, idx1)
   )
   # Alle Reserven NA und keine Zeile mit Calendar_year == Origin_year:
   # Paket-ifelse() erzeugt logische NA-Spalten; die Entry-Lags muessen deren
   # Typ (logisches NA) erhalten statt numerisches NA_real_ zu erzwingen.
   entry_idx <- data.frame(
      Calendar_year = 2020:2025,
      Index_gross = 0,
      Index_re = 0,
      Transition_factor = 1,
      stringsAsFactors = FALSE
   )
   attr(entry_idx, "index_year") <- 2022L
   entry_na <- data.frame(
      Claim_id = "a",
      Origin_year = 2020L,
      Calendar_year = 2021,
      Cl_payment_cal = 1,
      Cl_reserve = NA_real_,
      An_payment_cal = 1,
      An_reserve = NA_real_,
      stringsAsFactors = FALSE
   )
   entry_na2 <- rbind(
      entry_na,
      data.frame(
         Claim_id = "b",
         Origin_year = 2020L,
         Calendar_year = 2020,
         Cl_payment_cal = 1,
         Cl_reserve = NA_real_,
         An_payment_cal = 1,
         An_reserve = NA_real_,
         stringsAsFactors = FALSE
      )
   )
   for (entry_d in list(entry_na, entry_na2)) {
      ref_entry_na <- sicr::add_indexed_columns(entry_d, entry_idx)
      expect_identical(
         sicr_add_indexed_columns(entry_d, entry_idx),
         ref_entry_na
      )
      expect_identical(
         m14_serialize(sicr_add_indexed_columns(entry_d, entry_idx)),
         m14_serialize(ref_entry_na)
      )
   }
   # Verschachtelte Cumsum-Funktion: nichtfallende und nicht zusammenhaengende
   # Gruppen muessen identisch zu split()/cumsum() kumulieren.
   x <- c(1, 2, 3, 4, 5)
   for (g in list(1:5, c(1L, 1L, 2L, 2L, 3L), c(2L, 1L, 2L, 1L, 3L))) {
      erwartet <- x
      for (rows in split(seq_along(x), g)) erwartet[rows] <- cumsum(x[rows])
      expect_identical(.sicr_grouped_cumsum(x, g), erwartet)
   }
})

test_that("M14: Case-Cache-Schluessel cachet exakt per identical()", {
   .m2_case_key_reset()
   on.exit(.m2_case_key_reset(), add = TRUE)
   x <- list(
      claims = data.frame(
         Claim_id = c("A", "B", "A"),
         Origin_year = c(2000L, 2000L, 2001L),
         Cl_payment_cal = c(10.5, 0, -0),
         stringsAsFactors = FALSE
      ),
      threshold = 400000,
      reserve_classes = c(1, 2)
   )
   k1 <- .m2_case_key(x)
   expect_identical(k1, serialize(x, NULL, version = 2L))
   expect_length(.m2_case_key_cache$entries, 1L)
   k2 <- .m2_case_key(x)
   expect_identical(k2, k1)
   expect_length(.m2_case_key_cache$entries, 1L)

   x_skalar <- x
   x_skalar$threshold <- 400001
   k3 <- .m2_case_key(x_skalar)
   expect_false(identical(k3, k1))
   expect_identical(k3, serialize(x_skalar, NULL, version = 2L))
   expect_length(.m2_case_key_cache$entries, 2L)

   x_tief <- x
   x_tief$claims$Cl_payment_cal[1L] <- 11
   k4 <- .m2_case_key(x_tief)
   expect_false(identical(k4, k1))
   expect_identical(k4, serialize(x_tief, NULL, version = 2L))
   expect_true(identical(.m2_case_key(x), k1))
   expect_true(identical(.m2_case_key(x_skalar), k3))

   for (i in seq_len(12L)) {
      .m2_case_key(list(wert = i, text = paste0("e", i)))
   }
   expect_length(.m2_case_key_cache$entries, .m2_case_key_limit)
   expect_equal(.m2_case_key_limit, 8L)
   # Nach dem Verdraengen wird derselbe Schluessel neu berechnet und bleibt
   # bytegleich.
   expect_identical(
      .m2_case_key(list(wert = 12, text = "e12")),
      serialize(list(wert = 12, text = "e12"), NULL, version = 2L)
   )
   .m2_case_key_reset()
   expect_length(.m2_case_key_cache$entries, 0L)
})
