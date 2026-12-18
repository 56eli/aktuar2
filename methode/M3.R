# Empfehlung M3: Backtesting auf gleicher Preisbasis, Ultimate und
# Verteilungsabdeckung.
#
# ultimate_backtest() berechnet aus vorhandenen Kalenderjahr-Dreiecken
# (Zahlungen inkrementell, Reserven am Ende des Spaltenjahres) je
# Bewertungsstichtag
#   Ultimate_t = kumulierte Zahlungen bis t + Best Estimate (Reserve) t
# und daraus die Kennzahl (Ultimate_t - Ultimate_{t-1}) / BE_{t-1} je Bestand,
# verglichen mit einer Benchmark und mit der eigenen Historie.
# distribution_coverage() wertet Verteilungsabdeckung aus sicr_series()-Ergebnissen
# aus: zellweise Intervallueberdeckung (z.B. 50/90/95 %), PIT (Mid-Rank bei Ties)
# und CRPS je Reserveklasse, Anfalljahr und Abwicklungsjahr.
# actual_payments_matrix() baut die tatsaechlichen Zahlungen je Schaden und
# Kalenderjahr auf derselben nominalen Preisbasis aus den Schadendaten.

# Issue #63, Schritt 11: lokaler sicr_series()-Wrapper mit Setup-Sharing aus
# Simulation.R bereitstellen (maskiert sicr::sicr_series nur im Methoden-Layer,
# Paket-Fallback bleibt erhalten).
if (!exists(".sicr_series_function", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "Simulation.R"))
}

.m3_benchmark_origin <- paste(
   "Benchmark 9 % (KH-Bestände) bzw. 10 % (Feuer, Sach) nach DAV-Ergebnisbericht",
   "S. 22, 43, 49; dokumentiert in analyse/F_plots_backtesting.md (F-H01)."
)

.m3_triangle_list <- function(x, arg) {
   if (is.matrix(x)) {
      return(stats::setNames(list(x), "portfolio"))
   }
   if (is.list(x) && length(x) > 0L &&
       all(vapply(x, is.matrix, logical(1)))) {
      nm <- names(x)
      if (is.null(nm) || any(!nzchar(nm))) {
         stop(arg, " muss eine Matrix oder eine benannte Liste von Matrizen sein.",
              call. = FALSE)
      }
      if (anyDuplicated(nm)) {
         stop("Namen in ", arg, " muessen eindeutig sein.", call. = FALSE)
      }
      return(x)
   }
   stop(arg, " muss eine Matrix oder eine benannte Liste von Matrizen sein.",
        call. = FALSE)
}

.m3_validate_triangle <- function(paid, reserved, name) {
   if (!is.matrix(paid) || !is.numeric(paid) ||
       !is.matrix(reserved) || !is.numeric(reserved)) {
      stop("Dreiecke fuer '", name, "' muessen numerische Matrizen sein.",
           call. = FALSE)
   }
   if (nrow(paid) < 1L || ncol(paid) < 2L) {
      stop("Dreieck fuer '", name,
           "' braucht mindestens eine Zeile und zwei Spalten.", call. = FALSE)
   }
   if (!identical(dim(paid), dim(reserved))) {
      stop("Zahlungs- und Reserve-Dreieck fuer '", name,
           "' muessen dieselbe Dimension haben.", call. = FALSE)
   }
   rn <- rownames(paid)
   cn <- colnames(paid)
   if (is.null(rn) || is.null(cn) || is.null(rownames(reserved)) ||
       is.null(colnames(reserved))) {
      stop("Dreieck fuer '", name, "' braucht Jahresbeschriftungen.", call. = FALSE)
   }
   if (!identical(rownames(reserved), rn) ||
       !identical(colnames(reserved), cn)) {
      stop("Zahlungs- und Reserve-Dreieck fuer '", name,
           "' muessen dieselben Jahresbeschriftungen haben.", call. = FALSE)
   }
   ry <- suppressWarnings(as.integer(rn))
   cy <- suppressWarnings(as.integer(cn))
   if (anyNA(ry) || anyNA(cy)) {
      stop("Zeilen und Spalten in '", name,
           "' muessen ganze Kalenderjahre sein.", call. = FALSE)
   }
   if (anyDuplicated(ry) || anyDuplicated(cy)) {
      stop("Kalenderjahre in '", name, "' muessen eindeutig sein.", call. = FALSE)
   }
   if (is.unsorted(ry, strictly = TRUE) ||
       is.unsorted(cy, strictly = TRUE)) {
      stop("Kalenderjahre in '", name,
           "' muessen aufsteigend sortiert sein.", call. = FALSE)
   }
   if (length(cy) >= 2L && any(diff(cy) != 1L)) {
      stop("Spaltenjahre in '", name,
           "' muessen lueckenlos aufsteigen.", call. = FALSE)
   }
   if (any(!is.finite(paid)) || any(!is.finite(reserved))) {
      stop("Dreieck fuer '", name, "' muss nur endliche Werte enthalten.",
           call. = FALSE)
   }
   list(row_years = ry, col_years = cy)
}

.m3_ultimate_one <- function(paid, reserved, benchmark, portfolio) {
   info <- .m3_validate_triangle(paid, reserved, portfolio)
   ry <- info$row_years
   cy <- info$col_years

   paid_cum <- paid
   if (ncol(paid_cum) > 1L) {
      for (j in 2:ncol(paid_cum)) {
         paid_cum[, j] <- paid_cum[, j - 1L] + paid[, j]
      }
   }

   n_years <- length(cy)
   paid_to_date <- best_estimate <- ultimate <- numeric(n_years)
   for (j in seq_len(n_years)) {
      t <- cy[j]
      idx <- which(ry <= t)
      if (length(idx)) {
         paid_to_date[j] <- sum(paid_cum[idx, j])
         best_estimate[j] <- sum(reserved[idx, j])
      }
      ultimate[j] <- paid_to_date[j] + best_estimate[j]
   }

   ultimate_change <- c(NA_real_, diff(ultimate))
   prev_be <- c(NA_real_, best_estimate[-n_years])
   metric <- rep(NA_real_, n_years)
   ok <- !is.na(prev_be) & prev_be != 0
   metric[ok] <- ultimate_change[ok] / prev_be[ok]
   benchmark_diff <- metric - benchmark

   own_history_mean <- rep(NA_real_, n_years)
   own_history_n <- integer(n_years)
   own_history_diff <- rep(NA_real_, n_years)
   for (k in seq_len(n_years)) {
      if (k > 1L) {
         prior <- metric[seq_len(k - 1L)]
         prior <- prior[is.finite(prior)]
         if (length(prior)) {
            own_history_mean[k] <- mean(prior)
            own_history_n[k] <- length(prior)
            if (is.finite(metric[k])) {
               own_history_diff[k] <- metric[k] - own_history_mean[k]
            }
         }
      }
   }

   series <- data.frame(
      portfolio = rep(portfolio, n_years),
      valuation_year = as.integer(cy),
      paid_to_date = paid_to_date,
      best_estimate = best_estimate,
      ultimate = ultimate,
      ultimate_change = ultimate_change,
      metric = metric,
      benchmark = rep(benchmark, n_years),
      benchmark_diff = benchmark_diff,
      own_history_mean = own_history_mean,
      own_history_n = own_history_n,
      own_history_diff = own_history_diff,
      stringsAsFactors = FALSE
   )

   fin <- metric[is.finite(metric)]
   bench_fin <- is.finite(benchmark)
   own_fin <- own_history_diff[is.finite(own_history_diff)]
   summary <- data.frame(
      portfolio = portfolio,
      first_valuation_year = min(cy),
      last_valuation_year = max(cy),
      n_years = n_years,
      n_metric = length(fin),
      mean_metric = if (length(fin)) mean(fin) else NA_real_,
      median_metric = if (length(fin)) stats::median(fin) else NA_real_,
      min_metric = if (length(fin)) min(fin) else NA_real_,
      max_metric = if (length(fin)) max(fin) else NA_real_,
      benchmark = benchmark,
      mean_diff_benchmark = if (length(fin) && bench_fin) {
         mean(fin) - benchmark
      } else {
         NA_real_
      },
      n_above_benchmark = if (length(fin) && bench_fin) {
         as.integer(sum(fin > benchmark))
      } else {
         NA_integer_
      },
      n_above_own_history = as.integer(sum(own_fin > 0)),
      stringsAsFactors = FALSE
   )

   list(series = series, summary = summary)
}

.m3_resolve_benchmarks <- function(benchmarks, port_names) {
   n <- length(port_names)
   if (is.null(benchmarks)) return(rep(NA_real_, n))
   if (!is.numeric(benchmarks)) {
      stop("benchmarks muss ein numerischer Wert oder benannter Vektor sein.",
           call. = FALSE)
   }
   if (any(!is.na(benchmarks) & !is.finite(benchmarks))) {
      stop("benchmarks muss endliche Werte oder NA enthalten.", call. = FALSE)
   }
   if (length(benchmarks) == 1L && is.null(names(benchmarks))) {
      return(rep(as.numeric(benchmarks), n))
   }
   nm <- names(benchmarks)
   if (is.null(nm) || any(!nzchar(nm))) {
      stop("benchmarks muss ein Skalar oder ein benannter numerischer Vektor sein.",
           call. = FALSE)
   }
   if (anyDuplicated(nm)) {
      stop("Namen in benchmarks muessen eindeutig sein.", call. = FALSE)
   }
   out <- stats::setNames(rep(NA_real_, n), port_names)
   if (length(benchmarks) == 1L && !(nm %in% port_names)) {
      out[] <- as.numeric(benchmarks)
      return(out)
   }
   fehlt <- setdiff(port_names, nm)
   if (length(fehlt)) {
      stop("Kein Benchmark fuer: ", paste(fehlt, collapse = ", "), call. = FALSE)
   }
   out[port_names] <- as.numeric(benchmarks[port_names])
   out
}

ultimate_backtest <- function(paid, reserved, benchmarks = NULL,
                              benchmark_origin = .m3_benchmark_origin) {
   paid_list <- .m3_triangle_list(paid, "paid")
   reserved_list <- .m3_triangle_list(reserved, "reserved")
   port_names <- names(paid_list)
   if (!identical(port_names, names(reserved_list))) {
      stop("paid und reserved muessen dieselben Bestandsnamen haben.",
           call. = FALSE)
   }
   bench <- .m3_resolve_benchmarks(benchmarks, port_names)

   results <- lapply(seq_along(port_names), function(i) {
      .m3_ultimate_one(paid_list[[i]], reserved_list[[i]],
                       unname(bench[[i]]), port_names[[i]])
   })
   series <- do.call(rbind, lapply(results, `[[`, "series"))
   summary <- do.call(rbind, lapply(results, `[[`, "summary"))
   rownames(series) <- rownames(summary) <- NULL

   out <- list(series = series, summary = summary)
   attr(out, "formula") <- "(Ultimate_t - Ultimate_{t-1}) / BE_{t-1}"
   attr(out, "benchmark_origin") <- benchmark_origin
   attr(out, "price_basis") <- paste(
      "uebergebene Dreiecke (nominal, Zahlungen und Reserven auf gleicher",
      "Preisbasis)"
   )
   out
}

# Kalibriert je Bestand eine Benchmark aus der eigenen Ultimate-Historie
# (Mittelwert oder Median der endlichen Kennzahlen im gewaehlten Fenster).
# Die Kalibrierung ist eine retrospektive Einordnung des Gesamtbestands; fuer
# die rollierende Jahresbewertung ohne Look-ahead dient die Spalte
# own_history_mean aus ultimate_backtest() (nur Vorjahre).
ultimate_history_benchmark <- function(backtest,
                                       statistic = c("mean", "median"),
                                       from = NULL,
                                       to = NULL,
                                       min_years = 1L) {
   if (!is.list(backtest) || !is.data.frame(backtest$series) ||
       !all(c("portfolio", "valuation_year", "metric") %in%
            names(backtest$series))) {
      stop("backtest muss die Ausgabe von ultimate_backtest() mit series sein.",
           call. = FALSE)
   }
   statistic <- match.arg(statistic)
   if (!is.numeric(min_years) || length(min_years) != 1L ||
       is.na(min_years) || !is.finite(min_years) ||
       min_years != floor(min_years) || min_years < 1) {
      stop("min_years muss eine positive ganze Zahl sein.", call. = FALSE)
   }
   min_years <- as.integer(min_years)
   jahr_pruefen <- function(x, arg) {
      if (is.null(x)) return(NULL)
      if (!is.numeric(x) || length(x) != 1L || is.na(x) ||
          !is.finite(x) || x != floor(x)) {
         stop(arg, " muss NULL oder ein ganzes Kalenderjahr sein.",
              call. = FALSE)
      }
      as.integer(x)
   }
   from <- jahr_pruefen(from, "from")
   to <- jahr_pruefen(to, "to")
   if (!is.null(from) && !is.null(to) && from > to) {
      stop("from darf nicht nach to liegen.", call. = FALSE)
   }

   series <- backtest$series
   portfolio <- as.character(series$portfolio)
   jahre <- suppressWarnings(as.integer(as.character(series$valuation_year)))
   if (anyNA(jahre)) {
      stop("valuation_year in backtest$series muss ganze Jahre enthalten.",
           call. = FALSE)
   }
   if (!is.numeric(series$metric)) {
      stop("metric in backtest$series muss numerisch sein.", call. = FALSE)
   }
   if (any(!is.finite(series$metric) & !is.na(series$metric))) {
      stop("metric in backtest$series darf nur endliche Werte oder NA enthalten.",
           call. = FALSE)
   }

   ext <- rep(NA_real_, length(unique(portfolio)))
   if (!is.null(backtest$summary) && is.data.frame(backtest$summary) &&
       all(c("portfolio", "benchmark") %in% names(backtest$summary))) {
      ext <- backtest$summary$benchmark[
         match(unique(portfolio), as.character(backtest$summary$portfolio))
      ]
   }
   ext <- stats::setNames(ext, unique(portfolio))

   ext_origin <- attr(backtest, "benchmark_origin")
   if (!is.character(ext_origin) || length(ext_origin) < 1L ||
       any(!nzchar(ext_origin))) {
      ext_origin <- .m3_benchmark_origin
   }
   ext_origin <- paste(ext_origin, collapse = " ")

   ports <- unique(portfolio)
   rows <- lapply(ports, function(p) {
      keep <- portfolio == p & is.finite(series$metric)
      if (!is.null(from)) keep <- keep & jahre >= from
      if (!is.null(to)) keep <- keep & jahre <= to
      n <- as.integer(sum(keep))
      if (n < min_years) {
         stop("Zu wenige Kennzahlen fuer Bestand '", p, "': ", n,
              " (min_years = ", min_years, ").", call. = FALSE)
      }
      werte <- series$metric[keep]
      jahre_keep <- jahre[keep]
      mittel <- mean(werte)
      med <- stats::median(werte)
      data.frame(
         portfolio = p,
         calibration_from = min(jahre_keep),
         calibration_to = max(jahre_keep),
         n_metric = n,
         mean_metric = mittel,
         median_metric = med,
         statistic = statistic,
         benchmark = if (statistic == "mean") mittel else med,
         external_benchmark = unname(ext[[p]]),
         origin = paste0("eigene Historie ", min(jahre_keep), "-",
                         max(jahre_keep), " (n = ", n, ", ", statistic, ")"),
         stringsAsFactors = FALSE
      )
   })
   if (length(rows)) {
      out <- do.call(rbind, rows)
      rownames(out) <- NULL
   } else {
      out <- data.frame(
         portfolio = character(0),
         calibration_from = integer(0),
         calibration_to = integer(0),
         n_metric = integer(0),
         mean_metric = numeric(0),
         median_metric = numeric(0),
         statistic = character(0),
         benchmark = numeric(0),
         external_benchmark = numeric(0),
         origin = character(0),
         stringsAsFactors = FALSE
      )
   }
   attr(out, "origin") <- paste(
      "Kalibriert aus eigener Historie je Bestand (Ultimate-Kennzahl",
      paste0("(", if (is.null(from)) "ab Beginn" else from, " bis ",
             if (is.null(to)) "Ende" else to, ", Statistik '", statistic,
             "', min_years = ", min_years, ")"),
      "; externe Benchmark-Herkunft:", ext_origin
   )
   out
}

actual_payments_matrix <- function(claims_data, claim_ids, calendar_years,
                                   columns = "Cl_payment_cal") {
   if (!is.data.frame(claims_data)) {
      stop("claims_data muss ein data.frame sein.", call. = FALSE)
   }
   if (!all(c("Claim_id", "Calendar_year") %in% names(claims_data))) {
      stop("claims_data braucht Claim_id und Calendar_year.", call. = FALSE)
   }
   if (!is.character(columns) || length(columns) < 1L || any(!nzchar(columns))) {
      stop("columns muss mindestens eine Spalte nennen.", call. = FALSE)
   }
   fehlt <- setdiff(columns, names(claims_data))
   if (length(fehlt)) {
      stop("Spalten fehlen in claims_data: ", paste(fehlt, collapse = ", "),
           call. = FALSE)
   }
   for (sp in columns) {
      if (!is.numeric(claims_data[[sp]])) {
         stop("Spalte ", sp, " muss numerisch sein.", call. = FALSE)
      }
   }
   claim_ids <- as.character(claim_ids)
   if (length(claim_ids) < 1L || anyNA(claim_ids) || anyDuplicated(claim_ids)) {
      stop("claim_ids muessen eindeutige, nicht-leere Schaeden sein.",
           call. = FALSE)
   }
   if (!is.numeric(calendar_years) || length(calendar_years) < 1L ||
       anyNA(calendar_years) || any(!is.finite(calendar_years)) ||
       any(calendar_years != floor(calendar_years))) {
      stop("calendar_years muessen ganze Kalenderjahre sein.", call. = FALSE)
   }
   calendar_years <- as.integer(calendar_years)
   if (anyDuplicated(calendar_years)) {
      stop("calendar_years muessen eindeutig sein.", call. = FALSE)
   }
   jahre_daten <- suppressWarnings(as.integer(as.character(claims_data$Calendar_year)))
   if (anyNA(jahre_daten)) {
      stop("Calendar_year in claims_data enthaelt keine ganzen Jahre.",
           call. = FALSE)
   }

   mat <- matrix(0, nrow = length(claim_ids), ncol = length(calendar_years),
                 dimnames = list(claim_ids, as.character(calendar_years)))
   idx <- which(as.character(claims_data$Claim_id) %in% claim_ids &
                   jahre_daten %in% calendar_years)
   if (length(idx)) {
      werte <- rowSums(as.matrix(claims_data[idx, columns, drop = FALSE]))
      if (any(!is.finite(werte))) {
         stop("Zahlungen in claims_data muessen endlich sein.", call. = FALSE)
      }
      ci <- match(as.character(claims_data$Claim_id[idx]), claim_ids)
      yi <- match(jahre_daten[idx], calendar_years)
      schluessel <- paste(ci, yi, sep = "_")
      summen <- rowsum(werte, schluessel, reorder = FALSE)
      teile <- do.call(rbind, strsplit(rownames(summen), "_", fixed = TRUE))
      mat[cbind(as.integer(teile[, 1L]), as.integer(teile[, 2L]))] <-
         summen[, 1L]
   }
   mat
}

.m3_pct_label <- function(p) {
   paste0("coverage_",
          gsub("\\.", "_", format(100 * p, trim = TRUE, scientific = FALSE,
                                  drop0trailing = TRUE)))
}


distribution_coverage <- function(sim,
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

   # Zellen x Realisationen; Zeilen folgen claim_idx/year_idx (i variiert
   # zuerst, dann j), Spalten sind die Realisationen.
   sim_mat <- matrix(as.numeric(sim_use), nrow = n_cells, ncol = n_sim)
   y <- as.numeric(actual)

   # Jede Zelle aufsteigend sortieren (stabile Reihenfolge der Realisationen
   # ist fuer Quantile, PIT und CRPS nicht noetig, nur der sortierte Wert).
   zeilen_id <- rep(seq_len(n_cells), times = n_sim)
   ordnung <- order(zeilen_id, as.vector(sim_mat))
   xs <- matrix(as.vector(sim_mat)[ordnung], nrow = n_cells, ncol = n_sim,
                byrow = TRUE)

   # Quantile Typ 7 matrixweise ueber alle Zellen und Wahrscheinlichkeiten.
   h <- (n_sim - 1) * probs + 1
   q_lo <- floor(h)
   q_hi <- ceiling(h)
   q_unten <- xs[, q_lo, drop = FALSE]
   q_oben <- xs[, q_hi, drop = FALSE]
   q_all <- q_unten + rep(h - q_lo, each = n_cells) * (q_oben - q_unten)
   cov_mat <- (y >= q_all[, lo_idx, drop = FALSE]) &
      (y <= q_all[, hi_idx, drop = FALSE])
   colnames(cov_mat) <- cov_labels

   # PIT als Mid-Rank und CRPS je Zelle, ohne Schleife ueber die Zellen.
   lt <- rowSums(sim_mat < y)
   eq <- rowSums(sim_mat == y)
   pit <- (lt + 0.5 * eq) / n_sim
   term1 <- rowMeans(abs(xs - y))
   gewichte <- 2 * seq_len(n_sim) - n_sim - 1
   term2 <- rowSums(xs * rep(gewichte, each = n_cells)) / (n_sim^2)
   crps <- term1 - term2

   # Issue #63, Schritt 13: Gruppenspalten direkt als Vektoren statt ueber
   # einen data.frame; die Intervall-Abdeckung ist 0/1 und wird je Gruppe per
   # rowsum exakt summiert, waehrend PIT/CRPS weiterhin die bitgleichen
   # mean()/sd()-Aufrufe je Gruppe verwenden.
   calendar_year_cell <- calendar_years_use[year_idx]
   werte_gruppen <- list()
   if ("reserve_class" %in% groups) {
      werte_gruppen$reserve_class <- meta$Exit_reserve_class[claim_idx]
   }
   if ("origin_year" %in% groups) {
      werte_gruppen$origin_year <- meta$Origin_year[claim_idx]
   }
   if ("dev_year" %in% groups) {
      werte_gruppen$dev_year <- calendar_year_cell -
         as.integer(meta$Large_since[claim_idx]) + 1L
   }

   zeilen_fuer_gruppe <- function(group_name, level_werte, indizes, gid) {
      nlev <- length(indizes)
      counts <- lengths(indizes)
      summen <- rowsum(cov_mat * 1, gid, reorder = TRUE)
      coverage_spalten <- lapply(seq_along(cov_labels), function(l) {
         as.numeric(summen[, l] / counts)
      })
      names(coverage_spalten) <- cov_labels
      spalten <- c(
         list(
            group = rep(group_name, nlev),
            level = as.character(level_werte),
            n_cells = as.integer(counts),
            n_claims = vapply(indizes, function(idx) {
               length(unique(claim_idx[idx]))
            }, integer(1))
         ),
         coverage_spalten,
         list(
            pit_mean = vapply(indizes, function(idx) mean(pit[idx]),
                              numeric(1)),
            pit_sd = vapply(indizes, function(idx) {
               if (length(idx) > 1L) stats::sd(pit[idx]) else NA_real_
            }, numeric(1)),
            crps_mean = vapply(indizes, function(idx) mean(crps[idx]),
                               numeric(1))
         )
      )
      structure(spalten, class = "data.frame",
                row.names = .set_row_names(nlev))
   }

   rows <- list()
   for (g in groups) {
      werte <- werte_gruppen[[g]]
      stufen <- sort(unique(werte))
      gid <- match(werte, stufen)
      indizes <- split(seq_len(n_cells), gid)
      names(indizes) <- NULL
      rows[[length(rows) + 1L]] <- zeilen_fuer_gruppe(
         g, stufen, indizes, gid
      )
   }
   if (include_overall) {
      rows[[length(rows) + 1L]] <- zeilen_fuer_gruppe(
         "overall", "all", list(seq_len(n_cells)), rep(1L, n_cells)
      )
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
