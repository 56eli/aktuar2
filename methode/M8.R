# Empfehlung M8: Evidenzpruefung gemeinsamer Kalenderjahr-Effekte in
# M1-/M3-Residuen.
#
# Die Funktionen dieses Moduls implementieren keine gemeinsamen Schocks und
# keine Block-Bootstrap-Verteilung; sie pruefen reproduzierbar, ob die
# vorhandenen Beispiel-/synthetischen Residuen ueberhaupt eine gemeinsame
# Kalenderjahr-Wirkung ueber Schaeden zeigen (siehe analyse/empfehlungen_methode.md,
# M8, und methode/M8_Evidenz.md). Defaults und Methoden bleiben unveraendert.
#
# * sicr_m3_cell_residuals() liefert je Schaden und Kalenderjahr die
#   PIT-Residuen (Mid-Rank) und standardisierten Residuen aus sicr_series()-
#   Simulationen gegen die tatsaechlichen Zahlungen (M3-Preisbasis).
# * sicr_calendar_year_test() testet, ob die ueber Schaeden gemittelten
#   Residuen je Kalenderjahr systematisch von null abweichen. Die
#   Nullverteilung entsteht durch Permutation der Kalenderjahre innerhalb
#   jedes Schadens (balanciertes Panel); die Pruefstatistik ist die Summe der
#   quadrierten Kalenderjahr-Mittel nach Zentrierung je Schaden.
# * sicr_m8_synthetic_panel() erzeugt synthetische Panels mit bekannter
#   Kalenderjahr-Streuung zur Groessen-/Power-Kontrolle des Tests.
# * sicr_m8_backtest_panel() baut das Residualpanel aus ultimate_backtest()
#   fuer mehrere Bestaende und gemeinsame Bewertungsjahre.

.m8_restore_seed <- function(had_seed, old_seed) {
   if (had_seed) {
      assign(".Random.seed", old_seed, envir = .GlobalEnv)
   } else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
      rm(".Random.seed", envir = .GlobalEnv)
   }
}

.m8_int_scalar <- function(x, name, min = 0L) {
   if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x) ||
       x != floor(x) || x < min) {
      stop(name, " muss eine ganze Zahl >= ", min, " sein.", call. = FALSE)
   }
   as.integer(x)
}

.m8_num_scalar <- function(x, name, min = -Inf) {
   if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x) ||
       x < min) {
      stop(name, " muss eine endliche Zahl >= ", min, " sein.", call. = FALSE)
   }
   as.numeric(x)
}

# Zellresiduen aus einer sicr_series()-Ausgabe (Schaeden x Kalenderjahre x
# Realisationen) gegen die Ist-Matrix auf derselben nominalen Preisbasis.
# PIT als Mid-Rank wie in distribution_coverage(); pit_residual = PIT - 0.5,
# normal_score = qnorm(PIT) mit Randkappung an 1/(2*n_sim) bzw. 1 - 1/(2*n_sim).
sicr_m3_cell_residuals <- function(sim, actual, years = NULL) {
   if (!is.array(sim) || length(dim(sim)) != 3L) {
      stop("sim muss ein 3D-Array (Schaeden x Kalenderjahre x Realisationen) ",
           "aus sicr_series() sein.", call. = FALSE)
   }
   if (any(dim(sim) < 1L)) {
      stop("sim darf keine leere Dimension haben.", call. = FALSE)
   }
   if (!is.numeric(sim) || any(!is.finite(sim))) {
      stop("sim muss numerisch und endlich sein.", call. = FALSE)
   }
   dn <- dimnames(sim)
   if (is.null(dn) || is.null(dn[[1L]]) || is.null(dn[[2L]])) {
      stop("sim braucht Schaeden- und Kalenderjahr-Dimnames.", call. = FALSE)
   }
   claim_ids <- as.character(dn[[1L]])
   if (anyNA(claim_ids) || anyDuplicated(claim_ids)) {
      stop("Schadensnamen in sim muessen eindeutig sein.", call. = FALSE)
   }
   sim_years <- suppressWarnings(as.integer(dn[[2L]]))
   if (anyNA(sim_years) || anyDuplicated(sim_years)) {
      stop("Kalenderjahre in sim muessen eindeutig und ganzzahlig sein.",
           call. = FALSE)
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
   if (anyDuplicated(rn) || anyDuplicated(colnames(actual))) {
      stop("Zeilen- und Spaltennamen von actual muessen eindeutig sein.",
           call. = FALSE)
   }
   if (!setequal(rn, claim_ids)) {
      stop("actual muss genau die Schaeden aus sim enthalten (Zeilen).",
           call. = FALSE)
   }
   actual <- actual[match(claim_ids, rn), , drop = FALSE]

   if (is.null(years)) {
      herkunft <- colnames(actual)
   } else {
      if (!is.numeric(years) || length(years) < 1L || anyNA(years) ||
          any(!is.finite(years)) || any(years != floor(years))) {
         stop("years muessen ganze Kalenderjahre sein.", call. = FALSE)
      }
      herkunft <- as.character(as.integer(years))
   }
   aktual_jahre <- suppressWarnings(as.integer(colnames(actual)))
   if (anyNA(aktual_jahre)) {
      stop("Spaltennamen von actual muessen ganze Kalenderjahre sein.",
           call. = FALSE)
   }
   if (anyDuplicated(aktual_jahre)) {
      stop("Kalenderjahre in actual muessen eindeutig sein.", call. = FALSE)
   }
   if (!all(herkunft %in% as.character(aktual_jahre))) {
      stop("years muessen in actual vorhanden sein.", call. = FALSE)
   }
   y_idx <- match(herkunft, colnames(actual))
   s_idx <- match(herkunft, as.character(sim_years))
   if (anyNA(s_idx)) {
      stop("years muessen in sim vorhanden sein.", call. = FALSE)
   }
   cal_years <- as.integer(herkunft)
   act <- actual[, y_idx, drop = FALSE]
   sim_use <- sim[, s_idx, , drop = FALSE]

   n_claims <- dim(sim_use)[1L]
   n_years <- dim(sim_use)[2L]
   n_sim <- dim(sim_use)[3L]
   rows <- vector("list", n_claims * n_years)
   k <- 0L
   for (j in seq_len(n_years)) {
      for (i in seq_len(n_claims)) {
         xs <- as.numeric(sim_use[i, j, ])
         y <- as.numeric(act[i, j])
         lt <- sum(xs < y)
         eq <- sum(xs == y)
         pit <- (lt + 0.5 * eq) / n_sim
         k <- k + 1L
         rows[[k]] <- data.frame(
            claim_id = claim_ids[i],
            calendar_year = cal_years[j],
            n_sim = n_sim,
            actual = y,
            sim_mean = mean(xs),
            sim_sd = if (n_sim > 1L) stats::sd(xs) else 0,
            pit = pit,
            pit_residual = pit - 0.5,
            normal_score = stats::qnorm(
               min(max(pit, 1 / (2 * n_sim)), 1 - 1 / (2 * n_sim))
            ),
            informative = y != 0 || any(xs != 0),
            stringsAsFactors = FALSE
         )
      }
   }
   out <- do.call(rbind, rows)
   rownames(out) <- NULL
   out$claim_id <- as.character(out$claim_id)
   out$calendar_year <- as.integer(out$calendar_year)
   out$informative <- as.logical(out$informative)
   attr(out, "n_sim") <- n_sim
   attr(out, "calendar_years") <- cal_years
   attr(out, "n_claims") <- n_claims
   attr(out, "note") <- paste(
      "PIT als Mid-Rank; pit_residual = PIT - 0.5; normal_score = qnorm(PIT)",
      "mit Randkappung; informative = Ist-Wert oder mindestens eine",
      "Simulationszahl ungleich null."
   )
   out
}

# Baut aus sicr_m3_cell_residuals() eine balancierte Matrix (Schaeden x Jahre)
# fuer sicr_calendar_year_test(). Mit active_claims = TRUE werden nur Schaeden
# mit mindestens einer informativen Zelle behalten.
sicr_m3_residual_matrix <- function(cells,
                                    residual = c("pit_residual", "normal_score"),
                                    active_claims = FALSE) {
   if (!is.data.frame(cells) ||
       !all(c("claim_id", "calendar_year", "informative") %in% names(cells))) {
      stop("cells muss die Ausgabe von sicr_m3_cell_residuals() sein.",
           call. = FALSE)
   }
   residual <- match.arg(residual)
   if (!is.logical(active_claims) || length(active_claims) != 1L ||
       is.na(active_claims)) {
      stop("active_claims muss TRUE oder FALSE sein.", call. = FALSE)
   }
   if (!(residual %in% names(cells)) || !is.numeric(cells[[residual]])) {
      stop("Residualspalte fehlt oder ist nicht numerisch: ", residual,
           call. = FALSE)
   }
   claims <- as.character(cells$claim_id)
   jahre <- suppressWarnings(as.integer(as.character(cells$calendar_year)))
   if (anyNA(claims) || anyNA(jahre)) {
      stop("claim_id und calendar_year muessen vollstaendig sein.", call. = FALSE)
   }
   if (active_claims) {
      keep_claim <- unique(claims[cells$informative %in% TRUE])
      cells <- cells[claims %in% keep_claim, , drop = FALSE]
      claims <- as.character(cells$claim_id)
      jahre <- suppressWarnings(as.integer(as.character(cells$calendar_year)))
   }
   if (nrow(cells) == 0L) {
      stop("Keine Zellen fuer das Residualpanel vorhanden.", call. = FALSE)
   }
   if (anyDuplicated(paste(claims, jahre, sep = "_"))) {
      stop("Doppelte (claim_id, calendar_year)-Paare in cells.", call. = FALSE)
   }
   across <- sort(unique(jahre))
   units <- unique(claims)
   if (nrow(cells) != length(across) * length(units)) {
      stop("cells bildet kein balanciertes Schaden-Kalenderjahr-Panel.",
           call. = FALSE)
   }
   mat <- matrix(NA_real_, nrow = length(units), ncol = length(across),
                 dimnames = list(units, as.character(across)))
   mat[cbind(match(claims, units), match(jahre, across))] <-
      as.numeric(cells[[residual]])
   attr(mat, "residual") <- residual
   attr(mat, "active_claims") <- active_claims
   mat
}

# Permutationstest fuer gemeinsame Kalenderjahr-Effekte in einem balancierten
# Residualpanel (Einheiten x Kalenderjahre). Akzeptiert eine numerische Matrix
# (Zeilen = Einheiten, Spalten = Kalenderjahre mit Jahres-Spaltennamen) oder
# einen data.frame mit claim_id, calendar_year und residual.
# Statistik: nach Zentrierung je Einheit ist T = n * sum_t (Mittel_t)^2; die
# Kalenderjahre werden innerhalb jeder Einheit permutiert.
sicr_calendar_year_test <- function(residuals, n_perm = 999L, seed = 12345L) {
   n_perm <- .m8_int_scalar(n_perm, "n_perm", min = 1L)
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
       !is.finite(seed)) {
      stop("seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   seed <- as.integer(seed)

   if (is.matrix(residuals)) {
      mat <- residuals
      if (!is.numeric(mat) || any(!is.finite(mat))) {
         stop("residuals muss numerisch und endlich sein.", call. = FALSE)
      }
      if (nrow(mat) < 2L || ncol(mat) < 2L) {
         stop("residuals braucht mindestens zwei Einheiten und zwei Jahre.",
              call. = FALSE)
      }
      if (is.null(colnames(mat))) {
         stop("residuals braucht Kalenderjahre als Spaltennamen.",
              call. = FALSE)
      }
      jahre <- suppressWarnings(as.integer(colnames(mat)))
      if (anyNA(jahre) || anyDuplicated(jahre)) {
         stop("Spaltennamen von residuals muessen eindeutige ganze Jahre sein.",
              call. = FALSE)
      }
      units <- rownames(mat)
      if (is.null(units)) units <- paste0("unit", seq_len(nrow(mat)))
      if (anyDuplicated(units)) {
         stop("Zeilennamen von residuals muessen eindeutig sein.", call. = FALSE)
      }
   } else if (is.data.frame(residuals)) {
      if (!all(c("claim_id", "calendar_year", "residual") %in%
               names(residuals))) {
         stop("residuals (data.frame) braucht claim_id, calendar_year und residual.",
              call. = FALSE)
      }
      claims <- as.character(residuals$claim_id)
      jahre_raw <- suppressWarnings(as.integer(as.character(
         residuals$calendar_year
      )))
      werte <- residuals$residual
      if (!is.numeric(werte) || any(!is.finite(werte))) {
         stop("residual muss numerisch und endlich sein.", call. = FALSE)
      }
      if (anyNA(claims) || anyNA(jahre_raw) || any(!nzchar(claims))) {
         stop("claim_id und calendar_year muessen vollstaendig sein.",
              call. = FALSE)
      }
      if (anyDuplicated(paste(claims, jahre_raw, sep = "_"))) {
         stop("Doppelte (claim_id, calendar_year)-Paare in residuals.",
              call. = FALSE)
      }
      units <- unique(claims)
      jahre <- sort(unique(jahre_raw))
      if (length(units) < 2L || length(jahre) < 2L) {
         stop("residuals braucht mindestens zwei Einheiten und zwei Jahre.",
              call. = FALSE)
      }
      if (nrow(residuals) != length(units) * length(jahre)) {
         stop("residuals muss ein balanciertes Panel ohne fehlende Jahre sein.",
              call. = FALSE)
      }
      mat <- matrix(NA_real_, nrow = length(units), ncol = length(jahre),
                    dimnames = list(units, as.character(jahre)))
      mat[cbind(match(claims, units), match(jahre_raw, jahre))] <-
         as.numeric(werte)
   } else {
      stop("residuals muss eine Matrix oder ein data.frame sein.", call. = FALSE)
   }

   n_units <- nrow(mat)
   n_years <- ncol(mat)
   zentriert <- mat - rowMeans(mat)
   beobachtet <- sum(colSums(zentriert)^2) / n_units
   jahr_mittel <- colMeans(zentriert)
   jahr_sd <- apply(zentriert, 2L, stats::sd)

   had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   old_seed <- if (had_seed) {
      get(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   } else {
      NULL
   }
   on.exit(.m8_restore_seed(had_seed, old_seed), add = TRUE)
   set.seed(seed)
   perm_stat <- numeric(n_perm)
   if (n_years <= 6L) {
      grid <- as.matrix(expand.grid(rep(list(seq_len(n_years)), n_years)))
      eindeutig <- apply(grid, 1L, function(z) !anyDuplicated(z))
      perms <- grid[eindeutig, , drop = FALSE]
      zeilen <- seq_len(n_units)
      for (b in seq_len(n_perm)) {
         auswahl <- perms[sample.int(nrow(perms), n_units, replace = TRUE),
                          , drop = FALSE]
         spalten_summe <- numeric(n_years)
         for (j in seq_len(n_years)) {
            spalten_summe[j] <- sum(zentriert[cbind(zeilen, auswahl[, j])])
         }
         perm_stat[b] <- sum(spalten_summe^2) / n_units
      }
   } else {
      for (b in seq_len(n_perm)) {
         spalten_summe <- numeric(n_years)
         for (i in seq_len(n_units)) {
            spalten_summe <- spalten_summe + zentriert[i, sample.int(n_years)]
         }
         perm_stat[b] <- sum(spalten_summe^2) / n_units
      }
   }
   p_value <- (1 + sum(perm_stat >= beobachtet)) / (n_perm + 1)

   beitraege <- n_units * jahr_mittel^2
   year_summary <- data.frame(
      calendar_year = as.integer(jahre),
      n_units = rep(n_units, n_years),
      mean_residual = jahr_mittel,
      sd_residual = jahr_sd,
      contribution = beitraege,
      share = if (beobachtet > 0) beitraege / beobachtet else NA_real_,
      stringsAsFactors = FALSE
   )

   out <- list(
      statistic = beobachtet,
      p_value = p_value,
      n_perm = n_perm,
      seed = seed,
      n_units = n_units,
      n_years = n_years,
      years = as.integer(jahre),
      between_year_sd = stats::sd(jahr_mittel),
      max_abs_year_mean = max(abs(jahr_mittel)),
      null_mean = mean(perm_stat),
      null_quantile_95 = as.numeric(stats::quantile(perm_stat, 0.95,
                                                    names = FALSE)),
      year_summary = year_summary,
      note = paste(
         "Permutationstest gemeinsamer Kalenderjahr-Effekte: Statistik",
         "T = n * sum_t (Mittel_t)^2 nach Zentrierung je Einheit;",
         "Kalenderjahre werden innerhalb jeder Einheit permutiert.",
         "Setzt ein balanciertes Panel und unter der Nullhypothese",
         "austauschbare Residuen ueber die Kalenderjahre voraus;",
         "kleine Panels haben geringe Trennschaerfe."
      )
   )
   structure(out, class = c("sicr_calendar_year_test", "list"))
}

# Synthetisches Residualpanel r_it = a_i + b_t + e_it mit
# a_i ~ N(0, claim_sd^2), b_t ~ N(0, year_sd^2), e_it ~ N(0, noise_sd^2).
# year_sd = 0 ist die Nullhypothese; year_sd > 0 erzeugt einen gemeinsamen
# Kalenderjahr-Effekt. Die Sitzungs-Zufallsseed wird wiederhergestellt.
sicr_m8_synthetic_panel <- function(n_claims = 100L,
                                    n_years = 4L,
                                    year_sd = 0,
                                    claim_sd = 0.2,
                                    noise_sd = 0.3,
                                    seed = 12345L,
                                    start_year = 2020L) {
   n_claims <- .m8_int_scalar(n_claims, "n_claims", min = 2L)
   n_years <- .m8_int_scalar(n_years, "n_years", min = 2L)
   year_sd <- .m8_num_scalar(year_sd, "year_sd", min = 0)
   claim_sd <- .m8_num_scalar(claim_sd, "claim_sd", min = 0)
   noise_sd <- .m8_num_scalar(noise_sd, "noise_sd", min = 0)
   start_year <- .m8_int_scalar(start_year, "start_year", min = 1L)
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
       !is.finite(seed)) {
      stop("seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   seed <- as.integer(seed)

   had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   old_seed <- if (had_seed) {
      get(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   } else {
      NULL
   }
   on.exit(.m8_restore_seed(had_seed, old_seed), add = TRUE)
   set.seed(seed)
   a <- stats::rnorm(n_claims, 0, claim_sd)
   b <- stats::rnorm(n_years, 0, year_sd)
   e <- matrix(stats::rnorm(n_claims * n_years, 0, noise_sd),
               nrow = n_claims, ncol = n_years)
   mat <- matrix(a, nrow = n_claims, ncol = n_years) +
      matrix(b, nrow = n_claims, ncol = n_years, byrow = TRUE) + e
   jahre <- start_year + seq_len(n_years) - 1L
   dimnames(mat) <- list(paste0("C", seq_len(n_claims)), as.character(jahre))
   attr(mat, "year_effect") <- b
   attr(mat, "year_sd") <- year_sd
   attr(mat, "claim_sd") <- claim_sd
   attr(mat, "noise_sd") <- noise_sd
   attr(mat, "seed") <- seed
   mat
}

# Residualpanel aus ultimate_backtest() fuer mehrere Bestaende: Zeilen sind
# Bestaende, Spalten gemeinsame Bewertungsjahre mit endlichen Residuen.
# residual = "benchmark_diff" (Kennzahl minus externer Benchmark) oder
# "own_history_diff" (Kennzahl minus eigener laufender Historie).
sicr_m8_backtest_panel <- function(backtest,
                                   residual = c("benchmark_diff",
                                                "own_history_diff")) {
   if (!is.list(backtest) || !is.data.frame(backtest$series) ||
       !all(c("portfolio", "valuation_year", "metric") %in%
            names(backtest$series))) {
      stop("backtest muss die Ausgabe von ultimate_backtest() mit series sein.",
           call. = FALSE)
   }
   residual <- match.arg(residual)
   series <- backtest$series
   if (!(residual %in% names(series))) {
      stop("Spalte ", residual, " fehlt in backtest$series.", call. = FALSE)
   }
   werte <- series[[residual]]
   if (!is.numeric(werte) || any(!is.finite(werte) & !is.na(werte))) {
      stop(residual, " muss numerisch und endlich oder NA sein.", call. = FALSE)
   }
   ports <- unique(as.character(series$portfolio))
   if (length(ports) < 2L) {
      stop("backtest braucht mindestens zwei Bestaende fuer ein Residualpanel.",
           call. = FALSE)
   }
   jahre <- suppressWarnings(as.integer(as.character(series$valuation_year)))
   if (anyNA(jahre)) {
      stop("valuation_year muss ganze Kalenderjahre enthalten.", call. = FALSE)
   }
   ok <- is.finite(werte)
   alle_jahre <- sort(unique(jahre[ok]))
   gemein <- alle_jahre[vapply(alle_jahre, function(j) {
      all(vapply(ports, function(p) {
         any(jahre == j & as.character(series$portfolio) == p & ok)
      }, logical(1)))
   }, logical(1))]
   if (length(gemein) < 2L) {
      stop("Zu wenige gemeinsame Bewertungsjahre mit endlichen Residuen.",
           call. = FALSE)
   }
   mat <- matrix(NA_real_, nrow = length(ports), ncol = length(gemein),
                 dimnames = list(ports, as.character(gemein)))
   for (p in ports) {
      for (j in gemein) {
         idx <- which(as.character(series$portfolio) == p & jahre == j & ok)
         if (length(idx) != 1L) {
            stop("Je Bestand und Bewertungsjahr muss genau ein endliches ",
                 "Residuum vorliegen.", call. = FALSE)
         }
         mat[p, as.character(j)] <- werte[idx]
      }
   }
   attr(mat, "residual") <- residual
   attr(mat, "n_years_available") <- length(alle_jahre)
   mat
}
