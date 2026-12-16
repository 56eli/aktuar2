library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
source(file.path(root, "methode", "M3.R"))
source(file.path(root, "methode", "M8.R"))

test_that("M8: sicr_m3_cell_residuals() berechnet PIT- und Normal-Score-Residuen", {
   sim <- array(NA_real_, dim = c(2L, 2L, 4L),
                dimnames = list(c("A", "B"), c("2020", "2021"), NULL))
   sim["A", "2020", ] <- c(0, 0, 10, 20)
   sim["A", "2021", ] <- c(0, 0, 0, 0)
   sim["B", "2020", ] <- c(1, 2, 3, 4)
   sim["B", "2021", ] <- c(10, 20, 30, 40)
   actual <- matrix(c(5, 0, 4, 0), nrow = 2L, ncol = 2L, byrow = TRUE,
                    dimnames = list(c("A", "B"), c("2020", "2021")))
   cells <- sicr_m3_cell_residuals(sim, actual)
   expect_true(is.data.frame(cells))
   expect_equal(nrow(cells), 4L)
   expect_equal(names(cells),
                c("claim_id", "calendar_year", "n_sim", "actual", "sim_mean",
                  "sim_sd", "pit", "pit_residual", "normal_score",
                  "informative"))
   expect_equal(cells$claim_id, c("A", "B", "A", "B"))
   expect_equal(cells$calendar_year, c(2020L, 2020L, 2021L, 2021L))
   expect_equal(cells$n_sim, rep(4L, 4L))

   a20 <- cells[cells$claim_id == "A" & cells$calendar_year == 2020L, ]
   expect_equal(a20$actual, 5)
   expect_equal(a20$sim_mean, 7.5)
   expect_equal(a20$sim_sd, stats::sd(c(0, 0, 10, 20)))
   expect_equal(a20$pit, 0.5)
   expect_equal(a20$pit_residual, 0)
   expect_equal(a20$normal_score, 0)
   expect_true(a20$informative)

   a21 <- cells[cells$claim_id == "A" & cells$calendar_year == 2021L, ]
   expect_equal(a21$pit, 0.5)
   expect_equal(a21$sim_sd, 0)
   expect_false(a21$informative)

   b20 <- cells[cells$claim_id == "B" & cells$calendar_year == 2020L, ]
   expect_equal(b20$pit, (3 + 0.5) / 4)
   expect_equal(b20$pit_residual, (3 + 0.5) / 4 - 0.5)
   expect_equal(b20$normal_score, stats::qnorm((3 + 0.5) / 4))
   expect_true(b20$informative)

   b21 <- cells[cells$claim_id == "B" & cells$calendar_year == 2021L, ]
   expect_equal(b21$pit, 0)
   expect_equal(b21$pit_residual, -0.5)
   expect_equal(b21$normal_score, stats::qnorm(1 / 8))
   expect_true(b21$informative)

   # years-Auswahl und Zeilenreihenfolge von actual
   actual_rev <- actual[c("B", "A"), c("2021", "2020"), drop = FALSE]
   cells_sel <- sicr_m3_cell_residuals(sim, actual_rev, years = 2020L)
   expect_equal(nrow(cells_sel), 2L)
   expect_equal(unique(cells_sel$calendar_year), 2020L)
   expect_equal(cells_sel$claim_id, c("A", "B"))
   expect_equal(cells_sel$pit, c(0.5, 0.875))
   expect_equal(attr(cells, "n_sim"), 4L)
   expect_equal(attr(cells, "n_claims"), 2L)
   expect_match(attr(cells, "note"), "Mid-Rank")

   expect_error(sicr_m3_cell_residuals(sim[, , 1], actual), "3D-Array")
   expect_error(sicr_m3_cell_residuals(sim, as.data.frame(actual)),
                "numerische Matrix")
   ohne_namen <- actual
   dimnames(ohne_namen) <- NULL
   expect_error(sicr_m3_cell_residuals(sim, ohne_namen),
                "Zeilen- und Spaltennamen")
   actual_ac <- matrix(c(5, 0, 4, 0), nrow = 2L, ncol = 2L, byrow = TRUE,
                       dimnames = list(c("A", "C"), c("2020", "2021")))
   expect_error(sicr_m3_cell_residuals(sim, actual_ac),
                "genau die Schaeden")
   expect_error(sicr_m3_cell_residuals(sim, actual, years = 2022L),
                "actual vorhanden")
   expect_error(sicr_m3_cell_residuals(sim, actual, years = 2020.5),
                "ganze Kalenderjahre")
   sim_bad <- sim
   sim_bad[1, 1, 1] <- NA_real_
   expect_error(sicr_m3_cell_residuals(sim_bad, actual), "endlich")
})

test_that("M8: sicr_m3_residual_matrix() baut balancierte Panels und filtert informative Schaeden", {
   sim <- array(NA_real_, dim = c(3L, 2L, 4L),
                dimnames = list(c("A", "B", "C"), c("2020", "2021"), NULL))
   sim["A", "2020", ] <- c(0, 0, 0, 0)
   sim["A", "2021", ] <- c(0, 0, 0, 0)
   sim["B", "2020", ] <- c(1, 2, 3, 4)
   sim["B", "2021", ] <- c(10, 20, 30, 40)
   sim["C", "2020", ] <- c(0, 0, 0, 0)
   sim["C", "2021", ] <- c(5, 6, 7, 8)
   actual <- matrix(c(0, 0, 4, 0, 0, 8), nrow = 3L, ncol = 2L, byrow = TRUE,
                    dimnames = list(c("A", "B", "C"), c("2020", "2021")))
   cells <- sicr_m3_cell_residuals(sim, actual)
   expect_equal(sum(cells$informative), 3L)

   mat_pit <- sicr_m3_residual_matrix(cells, residual = "pit_residual")
   expect_true(is.matrix(mat_pit))
   expect_equal(dim(mat_pit), c(3L, 2L))
   expect_equal(rownames(mat_pit), c("A", "B", "C"))
   expect_equal(colnames(mat_pit), c("2020", "2021"))
   expect_equal(unname(mat_pit["A", ]), c(0, 0))
   expect_equal(mat_pit["B", 1], (3 + 0.5) / 4 - 0.5)
   expect_equal(mat_pit["B", 2], -0.5)
   expect_equal(attr(mat_pit, "residual"), "pit_residual")

   mat_normal <- sicr_m3_residual_matrix(cells, "normal_score")
   expect_equal(unname(mat_normal["B", 1]), stats::qnorm(0.875))
   expect_equal(unname(mat_normal["C", 1]), 0)
   expect_equal(unname(mat_normal["C", 2]), stats::qnorm(0.875))

   mat_active <- sicr_m3_residual_matrix(cells, "pit_residual",
                                         active_claims = TRUE)
   expect_equal(rownames(mat_active), c("B", "C"))
   expect_equal(dim(mat_active), c(2L, 2L))
   expect_true(attr(mat_active, "active_claims"))

   expect_error(sicr_m3_residual_matrix(as.list(cells)), "sicr_m3_cell_residuals")
   expect_error(sicr_m3_residual_matrix(cells, residual = "unbekannt"),
                "arg")
   expect_error(sicr_m3_residual_matrix(cells, active_claims = NA),
                "TRUE oder FALSE")
   doppelt <- rbind(cells, cells[1, , drop = FALSE])
   expect_error(sicr_m3_residual_matrix(doppelt), "Doppelte")
   unbalanciert <- cells[-1, , drop = FALSE]
   expect_error(sicr_m3_residual_matrix(unbalanciert),
                "balanciertes Schaden-Kalenderjahr-Panel")
})

test_that("M8: sicr_calendar_year_test() testet gemeinsame Kalenderjahr-Effekte per Permutation", {
   R <- rbind(c(1, 2), c(0, 3), c(2, 1))
   colnames(R) <- c("2020", "2021")
   rownames(R) <- c("A", "B", "C")
   res <- sicr_calendar_year_test(R, n_perm = 99L, seed = 5L)
   expect_s3_class(res, "sicr_calendar_year_test")
   expect_equal(res$statistic, 1.5)
   expect_equal(res$n_units, 3L)
   expect_equal(res$n_years, 2L)
   expect_equal(res$years, c(2020L, 2021L))
   expect_equal(res$n_perm, 99L)
   expect_equal(res$seed, 5L)
   expect_true(res$p_value >= 0.01 && res$p_value <= 1)
   expect_equal(res$year_summary$calendar_year, c(2020L, 2021L))
   expect_equal(res$year_summary$n_units, rep(3L, 2L))
   expect_equal(res$year_summary$mean_residual, c(-0.5, 0.5))
   expect_equal(res$year_summary$contribution, c(0.75, 0.75))
   expect_equal(res$year_summary$share, c(0.5, 0.5))
   expect_equal(res$between_year_sd, stats::sd(c(-0.5, 0.5)))
   expect_equal(res$max_abs_year_mean, 0.5)
   expect_true(res$null_quantile_95 >= 0)
   expect_match(res$note, "Permutationstest")

   # data.frame-Eingabe liefert dasselbe Ergebnis wie die Matrix
   df <- data.frame(
      claim_id = rep(rownames(R), times = 2L),
      calendar_year = rep(as.integer(colnames(R)), each = 3L),
      residual = as.vector(R),
      stringsAsFactors = FALSE
   )
   res_df <- sicr_calendar_year_test(df, n_perm = 99L, seed = 5L)
   expect_equal(res_df$statistic, res$statistic)
   expect_equal(res_df$p_value, res$p_value)
   expect_equal(res_df$year_summary, res$year_summary)
   expect_equal(sicr_calendar_year_test(R, n_perm = 99L, seed = 5L),
                res)

   # Sitzungs-Zufallsseed bleibt unveraendert
   set.seed(77)
   vorher <- .Random.seed
   invisible(sicr_calendar_year_test(R, n_perm = 9L, seed = 1L))
   expect_equal(.Random.seed, vorher)

   # Nullhypothese (year_sd = 0) und starke gemeinsame Wirkung (year_sd = 0.6)
   null_panel <- sicr_m8_synthetic_panel(n_claims = 50L, n_years = 4L,
                                         year_sd = 0, seed = 42L)
   alt_panel <- sicr_m8_synthetic_panel(n_claims = 50L, n_years = 4L,
                                        year_sd = 0.6, seed = 42L)
   null_test <- sicr_calendar_year_test(null_panel, n_perm = 199L, seed = 11L)
   alt_test <- sicr_calendar_year_test(alt_panel, n_perm = 199L, seed = 11L)
   expect_gt(null_test$p_value, 0.05)
   expect_lt(alt_test$p_value, 0.05)
   expect_gt(alt_test$statistic, null_test$statistic)

   expect_error(sicr_calendar_year_test(R, n_perm = 0L), "ganze Zahl")
   expect_error(sicr_calendar_year_test(R, seed = NA_real_), "seed")
   expect_error(sicr_calendar_year_test(R[1, , drop = FALSE]),
                "mindestens zwei Einheiten")
   expect_error(sicr_calendar_year_test(R[, 1, drop = FALSE]),
                "mindestens zwei Einheiten")
   ohne_namen <- R
   colnames(ohne_namen) <- NULL
   expect_error(sicr_calendar_year_test(ohne_namen), "Spaltennamen")
   expect_error(sicr_calendar_year_test(df[-1, , drop = FALSE]),
                "balanciertes Panel")
   dup <- rbind(df, df[1, , drop = FALSE])
   expect_error(sicr_calendar_year_test(dup), "Doppelte")
   expect_error(sicr_calendar_year_test(df[, 1:2, drop = FALSE]),
                "claim_id, calendar_year und residual")
   df_na <- df
   df_na$residual[1] <- NA_real_
   expect_error(sicr_calendar_year_test(df_na), "endlich")
})

test_that("M8: sicr_m8_synthetic_panel() erzeugt reproduzierbare Panels mit bekanntem Effekt", {
   set.seed(123)
   vorher <- .Random.seed
   p1 <- sicr_m8_synthetic_panel(n_claims = 10L, n_years = 3L,
                                 year_sd = 0.2, claim_sd = 0.1,
                                 noise_sd = 0.3, seed = 4L, start_year = 2021L)
   expect_equal(.Random.seed, vorher)
   expect_true(is.matrix(p1))
   expect_equal(dim(p1), c(10L, 3L))
   expect_equal(rownames(p1), paste0("C", 1:10))
   expect_equal(colnames(p1), c("2021", "2022", "2023"))
   expect_equal(attr(p1, "year_sd"), 0.2)
   expect_equal(attr(p1, "claim_sd"), 0.1)
   expect_equal(attr(p1, "noise_sd"), 0.3)
   expect_equal(attr(p1, "seed"), 4L)
   expect_equal(length(attr(p1, "year_effect")), 3L)

   p2 <- sicr_m8_synthetic_panel(n_claims = 10L, n_years = 3L,
                                 year_sd = 0.2, claim_sd = 0.1,
                                 noise_sd = 0.3, seed = 4L, start_year = 2021L)
   expect_identical(p1, p2)
   p3 <- sicr_m8_synthetic_panel(n_claims = 10L, n_years = 3L,
                                 year_sd = 0.2, seed = 5L)
   expect_false(identical(p1, p3))

   p_null <- sicr_m8_synthetic_panel(n_claims = 5L, n_years = 3L,
                                     year_sd = 0, claim_sd = 0, noise_sd = 0,
                                     seed = 1L)
   expect_true(all(p_null == 0))
   expect_equal(attr(p_null, "year_effect"), c(0, 0, 0))

   expect_error(sicr_m8_synthetic_panel(n_claims = 1L), "n_claims")
   expect_error(sicr_m8_synthetic_panel(n_years = 1L), "n_years")
   expect_error(sicr_m8_synthetic_panel(year_sd = -0.1), "year_sd")
   expect_error(sicr_m8_synthetic_panel(noise_sd = -1), "noise_sd")
   expect_error(sicr_m8_synthetic_panel(seed = NA_real_), "seed")
   expect_error(sicr_m8_synthetic_panel(start_year = 0L), "start_year")
})

test_that("M8: sicr_m8_backtest_panel() baut Residualpanel aus ultimate_backtest()", {
   jahre <- 2020:2023
   paid <- matrix(0, 4, 4, dimnames = list(as.character(jahre),
                                           as.character(jahre)))
   reserved <- paid
   paid["2020", ] <- c(100, 50, 25, 10)
   reserved["2020", ] <- c(300, 200, 100, 0)
   paid["2021", ] <- c(0, 80, 40, 20)
   reserved["2021", ] <- c(0, 240, 120, 0)
   paid["2022", ] <- c(0, 0, 60, 30)
   reserved["2022", ] <- c(0, 0, 180, 0)
   paid["2023", ] <- c(0, 0, 0, 50)
   reserved["2023", ] <- c(0, 0, 0, 150)
   bt <- ultimate_backtest(
      list(A = paid, B = paid),
      list(A = reserved, B = reserved),
      benchmarks = c(A = 0.1, B = 0.1)
   )
   mat <- sicr_m8_backtest_panel(bt, residual = "benchmark_diff")
   expect_true(is.matrix(mat))
   expect_equal(rownames(mat), c("A", "B"))
   expect_equal(colnames(mat), as.character(2021:2023))
   expect_equal(attr(mat, "residual"), "benchmark_diff")
   erwartet <- bt$series$benchmark_diff[
      bt$series$portfolio == "A" & bt$series$valuation_year %in% 2021:2023
   ]
   expect_equal(unname(mat["A", ]), erwartet)
   expect_equal(unname(mat["A", ]), unname(mat["B", ]))

   mat_own <- sicr_m8_backtest_panel(bt, residual = "own_history_diff")
   expect_equal(colnames(mat_own), as.character(2022:2023))
   expect_equal(unname(mat_own["A", ]),
                bt$series$own_history_diff[
                   bt$series$portfolio == "A" &
                      bt$series$valuation_year %in% 2022:2023
                ])

   expect_error(sicr_m8_backtest_panel(list(series = data.frame(a = 1))),
                "ultimate_backtest")
   expect_error(sicr_m8_backtest_panel(bt, residual = "unbekannt"), "arg")
   bt_ein <- ultimate_backtest(paid, reserved, benchmarks = 0.1)
   expect_error(sicr_m8_backtest_panel(bt_ein), "mindestens zwei Bestaende")
   bt_ohne <- bt
   bt_ohne$series$benchmark_diff <- NULL
   expect_error(sicr_m8_backtest_panel(bt_ohne), "fehlt")
})

test_that("M8: Evidenzdoku und Verlinkung sind vorhanden", {
   dok <- file.path(root, "methode", "M8_Evidenz.md")
   expect_true(file.exists(dok))
   text <- paste(readLines(dok, warn = FALSE, encoding = "UTF-8"),
                 collapse = "\n")
   for (abschnitt in c("Frage", "Methode", "Ergebnisse", "Grenzen",
                       "Schlussfolgerung zu Issue #25 Punkten 9–11")) {
      expect_true(grepl(abschnitt, text, fixed = TRUE), info = abschnitt)
   }
   for (s in c("sicr_calendar_year_test", "sicr_m3_cell_residuals",
               "ergebnisse/methode_m8_tests_full.csv",
               "analyse/empfehlungen_methode.md",
               "https://github.com/56eli/aktuar2/issues/25")) {
      expect_true(grepl(s, text, fixed = TRUE), info = s)
   }
   quellen <- c(
      file.path(root, "methode", "README.md"),
      file.path(root, "analyse", "empfehlungen_methode.md"),
      file.path(root, "README.md")
   )
   for (q in quellen) {
      expect_true(file.exists(q), info = q)
      qt <- paste(readLines(q, warn = FALSE, encoding = "UTF-8"),
                  collapse = "\n")
      treffer <- regmatches(qt, gregexpr(
         "\\]\\(([^)]*M8_Evidenz\\.md)\\)", qt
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
   links <- regmatches(text, gregexpr("\\]\\([^)]+\\)", text))[[1L]]
   ziele <- sub("^\\]\\(([^)]*)\\)$", "\\1", links)
   ziele <- sub("#.*$", "", ziele)
   ziele <- ziele[nzchar(ziele) & !grepl("^(https?:|mailto:)", ziele)]
   expect_true(length(ziele) >= 3L)
   for (z in ziele) {
      pfad <- if (startsWith(z, "/")) z else {
         file.path(dirname(dok), z)
      }
      expect_true(file.exists(pfad), info = z)
   }
})
