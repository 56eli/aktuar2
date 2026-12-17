# Empfehlung M1 (erster Schritt): Verteilung und Risikomaße ausweisen.
#
# Die Simulation wird Realisation fuer Realisation ausgewertet. Dafuer ruft
# sicr_realisations() sicr_batch() mit den gekoppelten Seeds seed - 1 + i auf:
# das sicr()-Setup laeuft einmal je Aufruf, je Realisation gilt exakt ein
# einzelner sicr(n = 1, seed = seed - 1 + i)-Lauf (wie sicr_series()); die
# Summen je Realisation werden gesammelt:
#   * brutto, zediert, netto sowie die RV-Bestandteile XL und Quote,
#   * nach Anfalljahr (einschliesslich IBNR-Zeilen),
#   * nach Kalenderjahr.
# risk_measures() berechnet daraus Quantile/VaR, TVaR, die mittlere Unterdeckungs-
# wahrscheinlichkeit und den Monte-Carlo-Fehler (Bootstrap) der Risikomaße.
# sicr_risk_report() wendet risk_measures() auf brutto, zediert und netto an.

if (!exists("sicr_batch", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "Simulation.R"))
}

sicr_realisations <- function(n,
                              large_claims_list,
                              first_orig_year,
                              last_orig_year,
                              pools,
                              indices,
                              history,
                              exposure = NULL,
                              years_for_ibnr_pools = NULL,
                              active_annuities = NULL,
                              age_shift = NULL,
                              mortality = NULL,
                              reinsurance = NULL,
                              seed = 12345,
                              progress = TRUE) {
   if (!is.numeric(n) || length(n) != 1L || is.na(n) || !is.finite(n) ||
       n < 1 || n != floor(n)) {
      stop("n muss eine positive ganze Zahl sein.", call. = FALSE)
   }
   n <- as.integer(n)
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) || !is.finite(seed)) {
      stop("seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   seed <- as.integer(seed)

   extrahiere_matrix <- function(sim, name) {
      d <- dim(sim)
      if (d[1L] == 0L) {
         matrix(0, nrow = 0L, ncol = d[2L])
      } else {
         m <- matrix(sim[, , name], nrow = d[1L], ncol = d[2L])
         colnames(m) <- dimnames(sim)[[2L]]
         m
      }
   }

   summen_je_anfalljahr <- function(m, row_origins) {
      if (NROW(m) == 0L) {
         return(stats::setNames(numeric(0), character(0)))
      }
      tapply(rowSums(m), row_origins, sum)
   }

   totals <- vector("list", n)
   by_origin <- vector("list", n)
   by_calendar <- vector("list", n)
   start_time <- Sys.time()

   sims <- sicr_batch(
      seeds = seed - 1L + seq_len(n),
      large_claims_list = large_claims_list,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      pools = pools,
      indices = indices,
      history = history,
      exposure = exposure,
      years_for_ibnr_pools = years_for_ibnr_pools,
      active_annuities = active_annuities,
      age_shift = age_shift,
      mortality = mortality,
      reinsurance = reinsurance,
      progress = FALSE,
      summary = FALSE
   )

   for (i in seq_len(n)) {
      if (progress) {
         cat(sprintf("\r%d of %d (%d%%)", i, n, as.integer(100 * i / n)))
         utils::flush.console()
      }

      sim <- sims[[i]]
      gross_mat <- extrahiere_matrix(sim, "Gross_sum")
      ceded_mat <- extrahiere_matrix(sim, "Reinsurance_sum")
      xl_mat <- extrahiere_matrix(sim, "Reinsurance_xl")
      quota_mat <- extrahiere_matrix(sim, "Reinsurance_quota_share")

      gross <- sum(gross_mat)
      ceded <- sum(ceded_mat)
      totals[[i]] <- data.frame(
         realisation = i,
         gross = gross,
         ceded = ceded,
         net = gross - ceded,
         ceded_xl = sum(xl_mat),
         ceded_quota = sum(quota_mat),
         stringsAsFactors = FALSE
      )

      ibnr_list <- attr(sim, "ibnr_list")
      ibnr_years <- if (!is.null(ibnr_list) && NROW(ibnr_list) > 0L) {
         as.integer(ibnr_list$Origin_year)
      } else {
         integer(0)
      }
      row_origins <- c(as.integer(large_claims_list$Origin_year), ibnr_years)
      if (length(row_origins) != NROW(gross_mat)) {
         stop("Anfalljahre der Ergebniszeilen passen nicht zur sicr()-Ausgabe.",
              call. = FALSE)
      }

      by_origin[[i]] <- list(
         gross = summen_je_anfalljahr(gross_mat, row_origins),
         ceded = summen_je_anfalljahr(ceded_mat, row_origins)
      )
      by_calendar[[i]] <- list(
         gross = colSums(gross_mat),
         ceded = colSums(ceded_mat)
      )
   }
   if (progress) cat("\n")

   totals <- do.call(rbind, totals)

   origin_levels <- sort(unique(unlist(lapply(by_origin, function(z) names(z$gross)),
                                         use.names = FALSE)))
   if (is.null(origin_levels)) origin_levels <- character(0)
   matrix_je_anfalljahr <- function(feld) {
      m <- matrix(0, nrow = n, ncol = length(origin_levels),
                  dimnames = list(NULL, origin_levels))
      for (i in seq_len(n)) {
         v <- by_origin[[i]][[feld]]
         if (length(v)) m[i, names(v)] <- as.numeric(v)
      }
      m
   }
   origin_gross <- matrix_je_anfalljahr("gross")
   origin_ceded <- matrix_je_anfalljahr("ceded")

   kalender_gross <- do.call(rbind, lapply(by_calendar, `[[`, "gross"))
   kalender_ceded <- do.call(rbind, lapply(by_calendar, `[[`, "ceded"))
   rownames(kalender_gross) <- rownames(kalender_ceded) <- NULL
   if (is.null(colnames(kalender_gross)) && NCOL(kalender_gross) > 0L) {
      colnames(kalender_gross) <- colnames(kalender_ceded) <-
         as.character(as.integer(last_orig_year) + seq_len(NCOL(kalender_gross)))
   }

   list(
      totals = totals,
      by_origin_year = list(
         gross = origin_gross,
         ceded = origin_ceded,
         net = origin_gross - origin_ceded
      ),
      by_calendar_year = list(
         gross = kalender_gross,
         ceded = kalender_ceded,
         net = kalender_gross - kalender_ceded
      ),
      n = n,
      seed = seed,
      seed_range = c(seed, seed + n - 1L),
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time, units = "secs"))
   )
}

risk_measures <- function(x,
                          probs = c(0.5, 0.75, 0.9, 0.95, 0.99, 0.995, 0.999),
                          reference = NULL,
                          n_boot = 200L,
                          seed = 12345L) {
   if (!is.numeric(x) || length(x) < 1L || any(!is.finite(x))) {
      stop("x muss mindestens einen endlichen numerischen Wert enthalten.",
           call. = FALSE)
   }
   x <- as.numeric(x)
   n <- length(x)

   if (!is.numeric(probs) || length(probs) < 1L || any(!is.finite(probs)) ||
       any(probs < 0 | probs >= 1)) {
      stop("probs muss Werte im Bereich [0, 1) enthalten.", call. = FALSE)
   }
   probs <- as.numeric(probs)

   if (is.null(reference)) reference <- mean(x)
   if (!is.numeric(reference) || length(reference) != 1L ||
       !is.finite(reference)) {
      stop("reference muss ein endlicher numerischer Wert sein.", call. = FALSE)
   }
   reference <- as.numeric(reference)

   if (!is.numeric(n_boot) || length(n_boot) != 1L || is.na(n_boot) ||
       !is.finite(n_boot) || n_boot < 0 || n_boot != floor(n_boot)) {
      stop("n_boot muss eine nichtnegative ganze Zahl sein.", call. = FALSE)
   }
   n_boot <- as.integer(n_boot)
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
       !is.finite(seed)) {
      stop("seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   seed <- as.integer(seed)

   quantile_vec <- function(v, p) {
      as.numeric(stats::quantile(v, probs = p, names = FALSE, type = 7))
   }
   tvar_vec <- function(v, q) {
      vapply(seq_along(q), function(j) {
         tail_v <- v[v >= q[j]]
         if (length(tail_v)) mean(tail_v) else q[j]
      }, numeric(1))
   }

   q <- quantile_vec(x, probs)
   tvar <- tvar_vec(x, q)
   p_under <- mean(x > reference)

   se_q <- se_tvar <- rep(NA_real_, length(probs))
   if (n_boot > 0L) {
      had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
      old_seed <- if (had_seed) get(".Random.seed", envir = .GlobalEnv, inherits = FALSE) else NULL
      on.exit({
         if (had_seed) {
            assign(".Random.seed", old_seed, envir = .GlobalEnv)
         } else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
            rm(".Random.seed", envir = .GlobalEnv)
         }
      }, add = TRUE)
      set.seed(seed)
      boot_q <- matrix(NA_real_, nrow = n_boot, ncol = length(probs))
      boot_t <- matrix(NA_real_, nrow = n_boot, ncol = length(probs))
      for (b in seq_len(n_boot)) {
         xb <- x[sample.int(n, n, replace = TRUE)]
         qb <- quantile_vec(xb, probs)
         boot_q[b, ] <- qb
         boot_t[b, ] <- tvar_vec(xb, qb)
      }
      se_q <- apply(boot_q, 2L, stats::sd)
      se_tvar <- apply(boot_t, 2L, stats::sd)
   }

   out <- data.frame(
      measure = c("mean", rep("VaR", length(probs)), rep("TVaR", length(probs)),
                  "underfunding_probability"),
      level = c(NA_real_, probs, probs, NA_real_),
      value = c(mean(x), q, tvar, p_under),
      mc_se = c(if (n > 1L) stats::sd(x) / sqrt(n) else NA_real_,
                se_q, se_tvar,
                sqrt(p_under * (1 - p_under) / n)),
      stringsAsFactors = FALSE
   )
   attr(out, "n") <- n
   attr(out, "reference") <- reference
   attr(out, "probs") <- probs
   attr(out, "n_boot") <- n_boot
   attr(out, "seed") <- seed
   out
}

sicr_risk_report <- function(realisations,
                             views = c("gross", "ceded", "net"),
                             probs = c(0.5, 0.75, 0.9, 0.95, 0.99, 0.995, 0.999),
                             reference = NULL,
                             n_boot = 200L,
                             seed = 12345L) {
   if (!is.list(realisations) || is.null(realisations$totals) ||
       !is.data.frame(realisations$totals)) {
      stop("realisations muss die Ausgabe von sicr_realisations() sein.",
           call. = FALSE)
   }
   views <- match.arg(views, choices = c("gross", "ceded", "net"),
                      several.ok = TRUE)
   out <- lapply(views, function(v) {
      x <- realisations$totals[[v]]
      ref <- if (is.null(reference)) {
         mean(x)
      } else if (!is.null(names(reference)) && v %in% names(reference)) {
         reference[[v]]
      } else if (length(reference) == 1L) {
         reference[[1L]]
      } else {
         stop("reference muss NULL, ein Wert oder ein benannter Vektor sein.",
              call. = FALSE)
      }
      rm <- risk_measures(x, probs = probs, reference = ref,
                          n_boot = n_boot, seed = seed)
      rm$view <- v
      rm[, c("view", "measure", "level", "value", "mc_se")]
   })
   out <- do.call(rbind, out)
   rownames(out) <- NULL
   out
}
