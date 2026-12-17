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

# Skalare Referenz: bisherige Zellen-Schleife aus methode/M3.R vor
# Issue #55, Schritt 4; dient nur dem Gleichheitstest der vektorisierten
# Implementierung.
.m3_quantile7_sorted_skalar <- function(xs, p) {
   n <- length(xs)
   h <- (n - 1) * p + 1
   lo <- floor(h)
   hi <- ceiling(h)
   xs[lo] + (h - lo) * (xs[hi] - xs[lo])
}

distribution_coverage_skalar <- function(sim,
                                  actual,
                                  levels = c(0.5, 0.9, 0.95),
                                  groups = c("reserve_class", "origin_year",
                                             "dev_year"),
                                  include_overall = TRUE) {
   if (!is.array(sim) || length(dim(sim)) != 3L) {
      stop("sim muss ein 3D-Array (Schaeden x Kalenderjahre x Realisationen)",
           " aus sicr_series() sein.", call. = FALSE)
   }
   if (any(dim(sim) < 1L)) {
      stop("sim darf keine leere Dimension haben.", call. = FALSE)
   }
   if (!is.numeric(sim)) {
      stop("sim muss numerisch sein.", call. = FALSE)
   }
   if (any(!is.finite(sim))) {
      stop("sim darf nur endliche Werte enthalten.", call. = FALSE)
   }
   dn <- dimnames(sim)
   if (is.null(dn) || is.null(dn[[1L]]) || is.null(dn[[2L]])) {
      stop("sim braucht Schaeden- und Kalenderjahr-Dimnames.", call. = FALSE)
   }
   claim_ids <- as.character(dn[[1L]])
   if (anyNA(claim_ids) || anyDuplicated(claim_ids)) {
      stop("Schadensnamen in sim muessen eindeutig sein.", call. = FALSE)
   }
   calendar_years <- suppressWarnings(as.integer(dn[[2L]]))
   if (anyNA(calendar_years) || anyDuplicated(calendar_years)) {
      stop("Kalenderjahre in sim muessen eindeutig und ganzzahlig sein.",
           call. = FALSE)
   }

   if (!is.numeric(levels) || length(levels) < 1L || any(!is.finite(levels)) ||
       any(levels <= 0 | levels >= 1)) {
      stop("levels muss Werte strikt zwischen 0 und 1 enthalten.", call. = FALSE)
   }
   levels <- as.numeric(levels)
   cov_labels <- vapply(levels, .m3_pct_label, character(1))
   if (anyDuplicated(cov_labels)) {
      stop("levels ergeben doppelte Spaltennamen.", call. = FALSE)
   }

   if (!is.logical(include_overall) || length(include_overall) != 1L ||
       is.na(include_overall)) {
      stop("include_overall muss TRUE oder FALSE sein.", call. = FALSE)
   }
   if (!is.character(groups) || length(groups) < 1L || anyDuplicated(groups)) {
      stop("groups muss eine nicht-leere Liste eindeutiger Gruppen sein.",
           call. = FALSE)
   }
   erlaubt <- c("reserve_class", "origin_year", "dev_year")
   if (!all(groups %in% erlaubt)) {
      stop("groups muss Teilmenge von ", paste(erlaubt, collapse = ", "),
           " sein.", call. = FALSE)
   }

   if (!is.matrix(actual) || !is.numeric(actual)) {
      stop("actual muss eine numerische Matrix (Schaeden x Kalenderjahre) sein.",
           call. = FALSE)
   }
   if (is.null(rownames(actual)) || is.null(colnames(actual))) {
      stop("actual braucht Zeilen- und Spaltennamen.", call. = FALSE)
   }
   if (any(!is.finite(actual))) {
      stop("actual darf nur endliche Werte enthalten.", call. = FALSE)
   }
   rn <- as.character(rownames(actual))
   cn <- as.character(colnames(actual))
   if (anyDuplicated(rn) || anyDuplicated(cn)) {
      stop("Zeilen- und Spaltennamen von actual muessen eindeutig sein.",
           call. = FALSE)
   }
   if (!setequal(rn, claim_ids)) {
      stop("actual muss genau die Schaeden aus sim enthalten (Zeilen).",
           call. = FALSE)
   }
   if (!all(cn %in% as.character(dn[[2L]]))) {
      stop("actual enthaelt Kalenderjahre ausserhalb von sim.", call. = FALSE)
   }
   actual <- actual[match(claim_ids, rn), , drop = FALSE]
   col_keep <- match(cn, as.character(dn[[2L]]))
   calendar_years_use <- calendar_years[col_keep]
   sim_use <- sim[, col_keep, , drop = FALSE]

   lcl <- attr(sim, "large_claims_list")
   if (!is.data.frame(lcl) || !("Claim_id" %in% names(lcl))) {
      stop("sim braucht das Attribut large_claims_list aus sicr_series().",
           call. = FALSE)
   }
   lcl_ids <- as.character(lcl$Claim_id)
   if (anyDuplicated(lcl_ids)) {
      stop("large_claims_list enthaelt doppelte Claim_id.", call. = FALSE)
   }
   pos <- match(claim_ids, lcl_ids)
   if (anyNA(pos)) {
      stop("large_claims_list muss Metadaten fuer alle Schaeden in sim",
           " enthalten (drop_ibnr_claims = TRUE verwenden).", call. = FALSE)
   }
   meta <- lcl[pos, , drop = FALSE]

   spalten <- c(reserve_class = "Exit_reserve_class",
                origin_year = "Origin_year",
                dev_year = "Large_since")
   for (g in groups) {
      sp <- spalten[[g]]
      if (!(sp %in% names(meta))) {
         stop("Metadatum ", sp, " fehlt fuer Gruppe ", g, ".", call. = FALSE)
      }
      if (anyNA(meta[[sp]])) {
         stop("Metadatum ", sp, " enthaelt NA.", call. = FALSE)
      }
   }

   n_claims <- dim(sim_use)[1L]
   n_years <- dim(sim_use)[2L]
   n_sim <- dim(sim_use)[3L]
   n_cells <- n_claims * n_years
   claim_idx <- rep(seq_len(n_claims), times = n_years)
   year_idx <- rep(seq_len(n_years), each = n_claims)

   probs <- sort(unique(c((1 - levels) / 2, 1 - (1 - levels) / 2)))
   lo_idx <- match((1 - levels) / 2, probs)
   hi_idx <- match(1 - (1 - levels) / 2, probs)

   pit <- numeric(n_cells)
   crps <- numeric(n_cells)
   cov_mat <- matrix(FALSE, nrow = n_cells, ncol = length(levels),
                     dimnames = list(NULL, cov_labels))
   for (k in seq_len(n_cells)) {
      i <- claim_idx[k]
      j <- year_idx[k]
      xs <- sort(as.numeric(sim_use[i, j, ]))
      y <- actual[i, j]
      q <- .m3_quantile7_sorted_skalar(xs, probs)
      cov_mat[k, ] <- y >= q[lo_idx] & y <= q[hi_idx]
      lt <- sum(xs < y)
      eq <- sum(xs == y)
      pit[k] <- (lt + 0.5 * eq) / n_sim
      term1 <- mean(abs(xs - y))
      idx <- seq_len(n_sim)
      term2 <- sum((2 * idx - n_sim - 1) * xs) / (n_sim^2)
      crps[k] <- term1 - term2
   }

   cell_df <- data.frame(
      claim_id = claim_ids[claim_idx],
      calendar_year = calendar_years_use[year_idx],
      pit = pit,
      crps = crps,
      stringsAsFactors = FALSE
   )
   for (l in seq_along(levels)) {
      cell_df[[cov_labels[l]]] <- cov_mat[, l]
   }
   if ("reserve_class" %in% groups) {
      cell_df$reserve_class <- meta$Exit_reserve_class[claim_idx]
   }
   if ("origin_year" %in% groups) {
      cell_df$origin_year <- meta$Origin_year[claim_idx]
   }
   if ("dev_year" %in% groups) {
      cell_df$dev_year <- cell_df$calendar_year -
         as.integer(meta$Large_since[claim_idx]) + 1L
   }

   baue_zeile <- function(sub, group_name, level_value) {
      z <- data.frame(
         group = group_name,
         level = as.character(level_value),
         n_cells = nrow(sub),
         n_claims = length(unique(sub$claim_id)),
         stringsAsFactors = FALSE
      )
      for (cl in cov_labels) z[[cl]] <- mean(sub[[cl]])
      z$pit_mean <- mean(sub$pit)
      z$pit_sd <- if (nrow(sub) > 1L) stats::sd(sub$pit) else NA_real_
      z$crps_mean <- mean(sub$crps)
      z
   }

   rows <- list()
   for (g in groups) {
      werte <- cell_df[[g]]
      for (lvl in sort(unique(werte))) {
         rows[[length(rows) + 1L]] <- baue_zeile(
            cell_df[werte == lvl, , drop = FALSE], g, lvl
         )
      }
   }
   if (include_overall) {
      rows[[length(rows) + 1L]] <- baue_zeile(cell_df, "overall", "all")
   }
   out <- do.call(rbind, rows)
   rownames(out) <- NULL

   attr(out, "levels") <- levels
   attr(out, "n_realisations") <- n_sim
   attr(out, "calendar_years") <- as.integer(calendar_years_use)
   attr(out, "n_claims") <- n_claims
   attr(out, "n_cells") <- n_cells
   attr(out, "hinweis") <- paste(
      "PIT als Mid-Rank (0,5 * Anteil exakter Ties); Intervallgrenzen",
      "einschliesslich; sim und actual auf derselben Preisbasis (nominal)."
   )
   out
}

test_that("M3: distribution_coverage() vektorisierte Fassung entspricht der skalaren Referenz", {
   baue_fall <- function(n_claims, n_years, n_sim, seed, ties = FALSE,
                         ganzzahlig = FALSE, jahre = NULL) {
      set.seed(seed)
      werte <- matrix(stats::rnorm(n_claims * n_years * n_sim),
                      n_claims, n_years * n_sim)
      if (ties) werte <- round(werte, 1)
      if (ganzzahlig) {
         werte <- round(werte * 10)
         storage.mode(werte) <- "integer"
      }
      jahr_labels <- if (is.null(jahre)) as.character(2020 + seq_len(n_years)) else jahre
      sim <- array(
         werte,
         dim = c(n_claims, n_years, n_sim),
         dimnames = list(paste0("C", seq_len(n_claims)), jahr_labels, NULL)
      )
      attr(sim, "large_claims_list") <- data.frame(
         Claim_id = paste0("C", seq_len(n_claims)),
         Origin_year = 2010L + (seq_len(n_claims) %% 4L),
         Exit_reserve_class = 1L + (seq_len(n_claims) %% 3L),
         Large_since = 2015L + (seq_len(n_claims) %% 3L),
         stringsAsFactors = FALSE
      )
      actual <- matrix(
         stats::rnorm(n_claims * n_years), n_claims, n_years,
         dimnames = list(paste0("C", seq_len(n_claims)), jahr_labels)
      )
      if (ties) actual <- round(actual, 1)
      if (ganzzahlig) {
         actual <- round(actual * 10)
         storage.mode(actual) <- "integer"
      }
      list(sim = sim, actual = actual)
   }

   faelle <- list(
      baue_fall(2L, 2L, 4L, 1L),
      baue_fall(3L, 4L, 7L, 2L),
      baue_fall(1L, 1L, 1L, 3L),
      baue_fall(5L, 3L, 10L, 4L, ties = TRUE),
      baue_fall(4L, 2L, 6L, 5L, ganzzahlig = TRUE),
      baue_fall(7L, 1L, 25L, 6L, ties = TRUE),
      baue_fall(2L, 5L, 8L, 7L,
                jahre = c("2024", "2023", "2022", "2021", "2020"))
   )
   for (fall in faelle) {
      fall_varianten <- list(fall)
      if (ncol(fall$actual) > 1L) {
         fall_varianten[[2L]] <- list(
            sim = fall$sim,
            actual = fall$actual[rev(rownames(fall$actual)),
                                 rev(colnames(fall$actual)), drop = FALSE]
         )
      } else {
         fall_varianten[[2L]] <- list(
            sim = fall$sim,
            actual = fall$actual[rev(rownames(fall$actual)), , drop = FALSE]
         )
      }
      for (variante in fall_varianten) {
         for (lev in list(c(0.5, 0.9, 0.95), 0.8,
                          c(0.1, 0.5, 0.9), c(0.25, 0.75, 0.99))) {
            for (gr in list(c("reserve_class", "origin_year", "dev_year"),
                            "reserve_class",
                            c("dev_year", "origin_year"))) {
               for (ov in c(TRUE, FALSE)) {
                  erwartet <- distribution_coverage_skalar(
                     variante$sim, variante$actual, levels = lev,
                     groups = gr, include_overall = ov
                  )
                  erhalten <- distribution_coverage(
                     variante$sim, variante$actual, levels = lev,
                     groups = gr, include_overall = ov
                  )
                  expect_identical(erhalten, erwartet)
               }
            }
         }
      }
   }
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
