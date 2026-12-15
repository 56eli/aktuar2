library(testthat)
library(sicr)

source(file.path(Sys.getenv("AKTUAR_ROOT", "../.."), "methode", "M3.R"))

test_that("M3: ultimate_backtest() berechnet Ultimate, BE und Kennzahl", {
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

   r <- ultimate_backtest(paid, reserved, benchmarks = 0.10)
   expect_true(is.list(r))
   expect_equal(names(r), c("series", "summary"))
   expect_equal(attr(r, "formula"),
                "(Ultimate_t - Ultimate_{t-1}) / BE_{t-1}")
   expect_match(attr(r, "benchmark_origin"), "KH-Bestände")
   expect_match(attr(r, "benchmark_origin"), "Feuer, Sach")
   expect_match(attr(r, "benchmark_origin"), "S\\. 22, 43, 49")

   s <- r$series
   expect_equal(s$portfolio, rep("portfolio", 4L))
   expect_equal(s$valuation_year, 2020:2023)
   expect_equal(s$paid_to_date, c(100, 230, 355, 465))
   expect_equal(s$best_estimate, c(300, 440, 400, 150))
   expect_equal(s$ultimate, c(400, 670, 755, 615))
   expect_equal(s$ultimate_change, c(NA, 270, 85, -140))
   expect_true(is.na(s$metric[1]))
   expect_equal(s$metric[2:4],
                c(270 / 300, 85 / 440, -140 / 400))
   expect_equal(s$benchmark, rep(0.10, 4L))
   expect_equal(s$benchmark_diff[2:4], s$metric[2:4] - 0.10)
   expect_true(is.na(s$own_history_mean[1]))
   expect_true(is.na(s$own_history_mean[2]))
   expect_equal(s$own_history_mean[3:4],
                c(0.9, mean(c(0.9, 85 / 440))))
   expect_equal(s$own_history_n, c(0L, 0L, 1L, 2L))
   expect_equal(s$own_history_diff[3:4],
                c(85 / 440 - 0.9,
                  -0.35 - mean(c(0.9, 85 / 440))))

   sm <- r$summary
   expect_equal(nrow(sm), 1L)
   expect_equal(sm$n_years, 4L)
   expect_equal(sm$n_metric, 3L)
   expect_equal(sm$mean_metric, mean(c(0.9, 85 / 440, -0.35)))
   expect_equal(sm$median_metric, 85 / 440)
   expect_equal(sm$min_metric, -0.35)
   expect_equal(sm$max_metric, 0.9)
   expect_equal(sm$benchmark, 0.10)
   expect_equal(sm$mean_diff_benchmark,
                mean(c(0.9, 85 / 440, -0.35)) - 0.10)
   expect_equal(sm$n_above_benchmark, 2L)
   expect_equal(sm$n_above_own_history, 0L)

   # Mehrere Bestaende mit benannten Benchmarks
   r2 <- ultimate_backtest(
      list(KH = paid, Feuer = paid * 2),
      list(KH = reserved, Feuer = reserved * 2),
      benchmarks = c(KH = 0.09, Feuer = 0.10)
   )
   expect_equal(r2$summary$portfolio, c("KH", "Feuer"))
   expect_equal(r2$summary$benchmark, c(0.09, 0.10))
   expect_equal(r2$summary$mean_metric,
                rep(sm$mean_metric, 2L))
   expect_equal(nrow(r2$series), 8L)
   expect_equal(unique(r2$series$portfolio), c("KH", "Feuer"))

   # Ohne Benchmark bleiben die Vergleichsspalten NA
   r3 <- ultimate_backtest(paid, reserved)
   expect_true(all(is.na(r3$series$benchmark)))
   expect_true(all(is.na(r3$series$benchmark_diff)))
   expect_true(is.na(r3$summary$n_above_benchmark))
})

test_that("M3: ultimate_history_benchmark() kalibriert je Bestand aus eigener Historie", {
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
   r <- ultimate_backtest(paid, reserved, benchmarks = 0.10,
                          benchmark_origin = "Test-Herkunft")
   werte <- c(0.9, 85 / 440, -0.35)

   kal <- ultimate_history_benchmark(r)
   expect_equal(names(kal),
                c("portfolio", "calibration_from", "calibration_to",
                  "n_metric", "mean_metric", "median_metric", "statistic",
                  "benchmark", "external_benchmark", "origin"))
   expect_equal(kal$portfolio, "portfolio")
   expect_equal(kal$calibration_from, 2021L)
   expect_equal(kal$calibration_to, 2023L)
   expect_equal(kal$n_metric, 3L)
   expect_equal(kal$mean_metric, mean(werte))
   expect_equal(kal$median_metric, stats::median(werte))
   expect_equal(kal$statistic, "mean")
   expect_equal(kal$benchmark, mean(werte))
   expect_equal(kal$external_benchmark, 0.10)
   expect_match(kal$origin, "eigene Historie 2021-2023 \\(n = 3, mean\\)")
   expect_match(attr(kal, "origin"), "Kalibriert aus eigener Historie")
   expect_match(attr(kal, "origin"), "Test-Herkunft")

   kal_med <- ultimate_history_benchmark(r, statistic = "median")
   expect_equal(kal_med$statistic, "median")
   expect_equal(kal_med$benchmark, stats::median(werte))
   expect_equal(kal_med$mean_metric, mean(werte))

   kal_fenster <- ultimate_history_benchmark(r, from = 2022, to = 2023)
   expect_equal(kal_fenster$calibration_from, 2022L)
   expect_equal(kal_fenster$calibration_to, 2023L)
   expect_equal(kal_fenster$n_metric, 2L)
   expect_equal(kal_fenster$benchmark, mean(werte[2:3]))

   kal_ab <- ultimate_history_benchmark(r, from = 2022)
   expect_equal(kal_ab$n_metric, 2L)
   kal_bis <- ultimate_history_benchmark(r, to = 2022)
   expect_equal(kal_bis$n_metric, 2L)
   expect_equal(kal_bis$benchmark, mean(werte[1:2]))

   # Mehrere Bestaende, externe Benchmarks und zu wenige Beobachtungen
   r2 <- ultimate_backtest(
      list(KH = paid, Feuer = paid * 2),
      list(KH = reserved, Feuer = reserved * 2),
      benchmarks = c(KH = 0.09, Feuer = 0.10)
   )
   kal2 <- ultimate_history_benchmark(r2)
   expect_equal(kal2$portfolio, c("KH", "Feuer"))
   expect_equal(kal2$external_benchmark, c(0.09, 0.10))
   expect_equal(kal2$benchmark, rep(mean(werte), 2L))

   expect_error(ultimate_history_benchmark(r, statistic = "minimum"),
                "arg")
   expect_error(ultimate_history_benchmark(r, min_years = 0),
                "min_years")
   expect_error(ultimate_history_benchmark(r, from = 2023.5),
                "from")
   expect_error(ultimate_history_benchmark(r, from = 2023, to = 2022),
                "from darf nicht")
   expect_error(ultimate_history_benchmark(r, from = 2024),
                "Zu wenige Kennzahlen")
   expect_error(ultimate_history_benchmark(list(series = data.frame(x = 1))),
                "backtest muss")

   leer <- data.frame(portfolio = character(0), valuation_year = integer(0),
                      metric = numeric(0), stringsAsFactors = FALSE)
   kal_leer <- ultimate_history_benchmark(list(series = leer))
   expect_equal(nrow(kal_leer), 0L)
   expect_equal(names(kal_leer), names(kal))
   expect_match(attr(kal_leer, "origin"), "Kalibriert aus eigener Historie")
})

test_that("M3: ultimate_history_benchmark() auf den Beispieldreiecken", {
   r <- ultimate_backtest(
      paid = list(claims = all_claims_paid_xmpl,
                  annuities = all_annuities_paid_xmpl),
      reserved = list(claims = all_claims_reserved_xmpl,
                      annuities = all_annuities_reserved_xmpl),
      benchmarks = c(claims = 0.10, annuities = 0.10)
   )
   kal <- ultimate_history_benchmark(r)
   expect_equal(kal$portfolio, c("claims", "annuities"))
   expect_equal(kal$n_metric, c(34L, 29L))
   expect_equal(kal$calibration_from, c(1990L, 1995L))
   expect_equal(kal$calibration_to, c(2023L, 2023L))
   expect_equal(kal$mean_metric[1], 0.36282207169864, tolerance = 1e-10)
   expect_equal(kal$median_metric[1], 0.197315104047747, tolerance = 1e-10)
   expect_equal(kal$mean_metric[2], 0.100846269338242, tolerance = 1e-10)
   expect_equal(kal$median_metric[2], 0.0722430133747512,
                tolerance = 1e-10)
   expect_equal(kal$external_benchmark, c(0.10, 0.10))
   expect_equal(kal$benchmark, kal$mean_metric)
   expect_match(kal$origin[1], "eigene Historie 1990-2023 \\(n = 34, mean\\)")
   expect_match(kal$origin[2], "eigene Historie 1995-2023 \\(n = 29, mean\\)")

   kal_med <- ultimate_history_benchmark(r, statistic = "median")
   expect_equal(kal_med$benchmark, kal$median_metric)
})

test_that("M3: ultimate_backtest() auf den Beispieldreiecken", {
   r <- ultimate_backtest(
      paid = list(claims = all_claims_paid_xmpl,
                  annuities = all_annuities_paid_xmpl),
      reserved = list(claims = all_claims_reserved_xmpl,
                      annuities = all_annuities_reserved_xmpl),
      benchmarks = c(claims = 0.10, annuities = 0.10)
   )
   expect_equal(r$summary$portfolio, c("claims", "annuities"))
   expect_equal(r$summary$first_valuation_year, c(1989L, 1989L))
   expect_equal(r$summary$last_valuation_year, c(2023L, 2023L))
   expect_equal(r$summary$n_metric, c(34L, 29L))
   claims_2023 <- r$series[r$series$portfolio == "claims" &
                              r$series$valuation_year == 2023L, ]
   expect_equal(nrow(claims_2023), 1L)
   expect_equal(claims_2023$metric, 0.1110272563, tolerance = 1e-8)
   expect_equal(claims_2023$best_estimate, 277708596.250694,
                tolerance = 1e-5)
   expect_true(is.na(r$series$metric[r$series$valuation_year == 1989L][1]))
})

test_that("M3: actual_payments_matrix() summiert und fuellt fehlende Zellen", {
   df <- data.frame(
      Claim_id = c("A", "A", "B", "C", "A"),
      Calendar_year = c(2023, 2023, 2023, 2024, 2024),
      Cl_payment_cal = c(10, 5, 20, 30, 40),
      An_payment_cal = c(1, 2, 3, 4, 5),
      stringsAsFactors = FALSE
   )
   m <- actual_payments_matrix(
      df, c("B", "A"), c(2024, 2023),
      columns = c("Cl_payment_cal", "An_payment_cal")
   )
   erwartet <- matrix(c(0, 23, 45, 18), nrow = 2L, byrow = TRUE,
                      dimnames = list(c("B", "A"), c("2024", "2023")))
   expect_equal(m, erwartet)

   nur_cl <- actual_payments_matrix(df, c("A", "B"), 2023L,
                                    columns = "Cl_payment_cal")
   expect_equal(unname(nur_cl[, 1]), c(15, 20))
})

test_that("M3: distribution_coverage() berechnet Ueberdeckung, PIT und CRPS", {
   sim <- array(0, dim = c(2L, 2L, 4L),
                dimnames = list(c("A", "B"), c("2023", "2024"), NULL))
   sim["A", "2023", ] <- c(0, 1, 2, 3)
   sim["A", "2024", ] <- c(10, 12, 14, 16)
   sim["B", "2023", ] <- c(5, 5, 5, 5)
   sim["B", "2024", ] <- c(0, 0, 10, 10)
   attr(sim, "large_claims_list") <- data.frame(
      Claim_id = c("A", "B"),
      Origin_year = c(2020L, 2021L),
      Exit_reserve_class = c(1L, 2L),
      Large_since = c(2020L, 2021L),
      stringsAsFactors = FALSE
   )
   actual <- matrix(c(1.5, 13, 7, 0), nrow = 2L, byrow = TRUE,
                    dimnames = list(c("A", "B"), c("2023", "2024")))

   cov <- distribution_coverage(sim, actual)
   expect_equal(names(cov),
                c("group", "level", "n_cells", "n_claims",
                  "coverage_50", "coverage_90", "coverage_95",
                  "pit_mean", "pit_sd", "crps_mean"))
   expect_equal(attr(cov, "n_realisations"), 4L)
   expect_equal(attr(cov, "n_cells"), 4L)
   expect_equal(attr(cov, "n_claims"), 2L)

   zeile <- function(gruppe, stufe) {
      cov[cov$group == gruppe & cov$level == stufe, , drop = FALSE]
   }

   rc1 <- zeile("reserve_class", "1")
   expect_equal(rc1$n_cells, 2L)
   expect_equal(rc1$n_claims, 1L)
   expect_equal(rc1$coverage_50, 1)
   expect_equal(rc1$coverage_90, 1)
   expect_equal(rc1$coverage_95, 1)
   expect_equal(rc1$pit_mean, 0.5)
   expect_equal(rc1$pit_sd, 0)
   expect_equal(rc1$crps_mean, (0.375 + 0.75) / 2)

   rc2 <- zeile("reserve_class", "2")
   expect_equal(rc2$coverage_50, 0.5)
   expect_equal(rc2$coverage_90, 0.5)
   expect_equal(rc2$coverage_95, 0.5)
   expect_equal(rc2$pit_mean, 0.625)
   expect_equal(rc2$pit_sd, stats::sd(c(1, 0.25)))
   expect_equal(rc2$crps_mean, 2.25)

   oy2020 <- zeile("origin_year", "2020")
   expect_equal(oy2020$coverage_50, 1)
   expect_equal(oy2020$crps_mean, (0.375 + 0.75) / 2)
   oy2021 <- zeile("origin_year", "2021")
   expect_equal(oy2021$coverage_50, 0.5)

   dev3 <- zeile("dev_year", "3")
   expect_equal(dev3$n_cells, 1L)
   expect_equal(dev3$coverage_50, 0)
   expect_equal(dev3$pit_mean, 1)
   expect_true(is.na(dev3$pit_sd))
   expect_equal(dev3$crps_mean, 2)
   dev4 <- zeile("dev_year", "4")
   expect_equal(dev4$n_cells, 2L)
   expect_equal(dev4$n_claims, 2L)
   expect_equal(dev4$coverage_50, 1)
   expect_equal(dev4$pit_mean, 0.375)
   expect_equal(dev4$crps_mean, (0.375 + 2.5) / 2)
   dev5 <- zeile("dev_year", "5")
   expect_equal(dev5$coverage_50, 1)
   expect_equal(dev5$pit_mean, 0.5)

   gesamt <- zeile("overall", "all")
   expect_equal(gesamt$n_cells, 4L)
   expect_equal(gesamt$n_claims, 2L)
   expect_equal(gesamt$coverage_50, 0.75)
   expect_equal(gesamt$coverage_90, 0.75)
   expect_equal(gesamt$coverage_95, 0.75)
   expect_equal(gesamt$pit_mean, 0.5625)
   expect_equal(gesamt$crps_mean, 1.40625)

   # Nur beobachtete Jahre und andere Zeilenreihenfolge in actual
   nur_2023 <- distribution_coverage(
      sim, actual[c("B", "A"), "2023", drop = FALSE],
      levels = c(0.5, 0.95), include_overall = FALSE
   )
   expect_equal(attr(nur_2023, "n_cells"), 2L)
   expect_equal(unique(nur_2023$group), c("reserve_class", "origin_year",
                                          "dev_year"))
   expect_equal(names(nur_2023),
                c("group", "level", "n_cells", "n_claims",
                  "coverage_50", "coverage_95", "pit_mean", "pit_sd",
                  "crps_mean"))
   expect_equal(nur_2023$coverage_50[nur_2023$group == "dev_year" &
                                       nur_2023$level == "4"], 1)
})

test_that("M3: Verteilungsabdeckung im Vignettenbeispiel (Reservierung 2022, Ist 2023)", {
   first_orig_year <- 1989L
   last_orig_year <- 2022L
   reserve_classes <- c(1, 200001, 400001, 700001, 1400001)
   claims_old <- subset(claims_data_xmpl, Calendar_year <= last_orig_year)
   historic_indices_old <- subset(historic_indices_xmpl,
                                  Calendar_year <= last_orig_year)
   indices_old <- add_transition_factor(
      expand_historic_indices(historic_indices_old,
                              first_orig_year = first_orig_year,
                              last_orig_year = last_orig_year,
                              index_gross_future = 0.03,
                              index_re_future = 0.02),
      index_year = 2022L
   )
   ecd <- prepare_data(
      claims_data = claims_old, indices = indices_old, threshold = 400000,
      first_orig_year = first_orig_year, last_orig_year = last_orig_year,
      expected_year_of_growing_large = 3, reserve_classes = reserve_classes,
      pool_of_annuities = pool_of_annuities_xmpl
   )
   pools <- generate_pools(
      extended_claims_data = ecd, reserve_classes = reserve_classes,
      years_for_pools = 2014:2022, start_of_tail = 17, end_of_tail = 50,
      lower_outlier_limit = -Inf, upper_outlier_limit = Inf,
      pool_of_annuities = pool_of_annuities_xmpl
   )
   lcl <- generate_claims_list(ecd, first_orig_year, last_orig_year)
   history <- generate_history_per_claim(ecd, "Cl_payment_cal",
                                         first_orig_year, last_orig_year)
   series <- sicr_series(
      n = 2L, columns = "Claim_payments",
      large_claims_list = lcl,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      pools = pools, indices = indices_old, history = history,
      seed = 12345L, progress = FALSE
   )
   actual <- actual_payments_matrix(
      claims_data_xmpl, lcl$Claim_id, 2023L,
      columns = "Cl_payment_cal"
   )
   cov <- distribution_coverage(series, actual,
                                levels = c(0.5, 0.9, 0.95),
                                groups = c("reserve_class", "origin_year",
                                           "dev_year"))
   expect_equal(attr(cov, "n_cells"), NROW(lcl))
   expect_equal(attr(cov, "n_claims"), NROW(lcl))
   expect_equal(attr(cov, "n_realisations"), 2L)
   expect_equal(attr(cov, "calendar_years"), 2023L)
   expect_true(all(c("reserve_class", "origin_year", "dev_year",
                     "overall") %in% cov$group))
   zeilen_rc <- cov[cov$group == "reserve_class", ]
   expect_equal(sort(as.integer(zeilen_rc$level)),
                sort(unique(lcl$Exit_reserve_class)))
   expect_true(all(zeilen_rc$coverage_50 >= 0 & zeilen_rc$coverage_50 <= 1))
   expect_true(all(cov$pit_mean >= 0 & cov$pit_mean <= 1))
   expect_true(all(cov$crps_mean >= 0))
   expect_equal(sum(actual), 9326314, tolerance = 1)
})

test_that("M3: Eingaben werden geprueft", {
   jahre <- 2020:2021
   paid <- matrix(0, 2, 2, dimnames = list(as.character(jahre),
                                           as.character(jahre)))
   paid[, ] <- 1
   reserved <- paid

   expect_error(ultimate_backtest(paid, reserved[1, , drop = FALSE]),
                "Dimension")
   expect_error(ultimate_backtest(list(a = paid, b = paid),
                                  list(a = reserved, b = reserved),
                                  benchmarks = c(a = 0.09)),
                "Kein Benchmark")
   expect_error(ultimate_backtest(list(a = paid), list(b = reserved)),
                "Bestandsnamen")
   kaputt <- paid
   kaputt[1, 1] <- NA
   expect_error(ultimate_backtest(kaputt, reserved), "endliche Werte")

   unsortiert <- paid[c("2021", "2020"), c("2021", "2020")]
   expect_error(ultimate_backtest(unsortiert, unsortiert), "aufsteigend")

   expect_error(distribution_coverage(paid, paid), "3D-Array")
   expect_error(actual_payments_matrix(
      data.frame(Claim_id = "A", Calendar_year = 2023), "A", 2023L
   ), "Spalten fehlen")

   sim <- array(0, dim = c(1L, 1L, 1L),
                dimnames = list("A", "2023", NULL))
   actual <- matrix(1, 1, 1, dimnames = list("A", "2023"))
   expect_error(distribution_coverage(sim, actual), "large_claims_list")
   attr(sim, "large_claims_list") <- data.frame(
      Claim_id = "A", Origin_year = 2020L,
      Exit_reserve_class = 1L, Large_since = 2020L,
      stringsAsFactors = FALSE
   )
   expect_error(distribution_coverage(sim, actual, levels = 1),
                "levels")
   expect_error(distribution_coverage(sim, actual, groups = "unbekannt"),
                "Teilmenge")
   expect_error(distribution_coverage(
      sim, matrix(1, 1, 1, dimnames = list("B", "2023"))
   ), "genau die Schaeden")
})
