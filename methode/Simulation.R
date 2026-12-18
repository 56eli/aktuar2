# Gebatchte Simulation (Issue #55, Schritt 2).
#
# sicr 1.1.1 baut in sicr() die statischen Simulationsobjekte je Aufruf neu
# auf (Validierung, pools2matrix(), prepare_ibnr(), Annuitätenzahlungen/-wahr-
# scheinlichkeiten, XL-Indizes). Die Methoden-Huellen riefen sicr() bisher je
# Realisation mit n = 1 und den gekoppelten Seeds seed - 1 + i auf, wodurch
# dieses Setup n-mal lief. sicr_batch() ruft eine lokale Kopie der
# installierten sicr()-Funktion einmal auf, führt deren Setup einmal aus und
# setzt vor jeder Realisation exakt set.seed(seed - 1 + i). Die lokale Kopie
# wird nur im Methoden-Layer per AST gebaut; Paket-Namespace und Quelltext von
# sicr 1.1.1 bleiben unverändert (wie bei den vorhandenen M4-/M5-Huellen).
#
# Rückgabe ist eine Liste mit einem vollständigen sicr()-Ergebnisarray je
# Realisation (inklusive Attribut ibnr_list), das bitgleich zu einem einzelnen
# sicr::sicr(n = 1, seed = seeds[i], ...) ist. Für die wenigen Huellen, bei
# denen sich die Pools (M4-EB) oder die vorbereiteten IBNR-Listen (M6)
# zwischen den Realisationen ändern, aktualisiert der innere Lauf nur diese
# realisationsspezifischen Setup-Objekte; alles übrige Setup bleibt geteilt.
# Defaults, paperkonforme Methodik und RNG-Zustand nach dem letzten Lauf
# bleiben unverändert.

.sicr_batch_cache <- new.env(parent = emptyenv())
.sicr_batch_cache$templates <- list()
.sicr_batch_cache$template_stats <- c(hits = 0L, misses = 0L, entries = 0L)
.sicr_batch_template_limit <- 32L

.sicr_batch_cache_stats <- function() {
   stats <- .sicr_batch_cache$template_stats
   if (is.null(stats)) stats <- c(hits = 0L, misses = 0L, entries = 0L)
   stats
}

.sicr_batch_cache_reset <- function() {
   .sicr_batch_cache$templates <- list()
   .sicr_batch_cache$template_stats <- c(hits = 0L, misses = 0L, entries = 0L)
   if (exists("standard_function", envir = .sicr_batch_cache,
              inherits = FALSE)) {
      rm("standard_function", envir = .sicr_batch_cache)
   }
   if (exists("standard_context_function", envir = .sicr_batch_cache,
              inherits = FALSE)) {
      rm("standard_context_function", envir = .sicr_batch_cache)
   }
   if (exists("series_function", envir = .sicr_batch_cache,
              inherits = FALSE)) {
      rm("series_function", envir = .sicr_batch_cache)
   }
   invisible(NULL)
}

# Klasse der Historie-Matrix aus sicr::generate_history_per_claim(): das Paket
# subsettet ein xtabs/table-Objekt mit drop = FALSE; welche Klasse [.table
# dabei behaelt, haengt von der R-Version ab (R 4.4 liefert "table", R 4.6
# c("xtabs", "table")). Einmal an der tatsaechlichen Dispatch-Ausgabe
# bestimmen, damit der Schnellpfad in jeder R-Version identisch bleibt.
.sicr_history_class <- local({
   probe <- structure(
      matrix(0, nrow = 2L, ncol = 2L,
             dimnames = list(Claim_id = c("a", "b"),
                             Calendar_year = c("1", "2"))),
      class = c("xtabs", "table")
   )
   class(probe[seq_len(2L), , drop = FALSE])
})

# Memoisierung reiner Validierungs- und Setup-Helfer (Issue #63, Schritt 1).
#
# Validierungspruefungen und reine Setup-Helfer laufen in Szenario-/Backtest-
# Aufrufen fuer exakt dieselben Eingaben wiederholt. Der Cache haelt je Scope
# eine Liste aus Schluessel (die tatsaechlichen Argumente) und Ergebnis und
# vergleicht per identical(); damit ist die Gleichheit exakt und ohne
# Hash-Kollisionsrisiko. Ergebnisse mit Warnung werden nicht gespeichert und
# erneut berechnet, damit Warnungen unveraendert wiederholt werden; Fehler
# werden nie gespeichert. Validierungspruefungen speichern nur erfolgreiche
# TRUE-Ergebnisse, ungueltige Eingaben laufen daher weiter durch die
# Paketpruefung und melden sich mit identischer Ausgabe. Je Scope werden
# hoechstens 64 Eintraege gehalten (aeltester weicht), damit der Cache in
# langen Sitzungen begrenzt bleibt. Ein Reset ist ueber .sicr_memo_reset()
# moeglich; .sicr_memo_stats() liefert Diagnosezaehler.

.sicr_memo_cache <- new.env(parent = emptyenv())
.sicr_memo_cache$entries <- list()
.sicr_memo_cache$stats <- list()

.sicr_memo_stats <- function(scope = NULL) {
   if (is.null(scope)) return(.sicr_memo_cache$stats)
   stats <- .sicr_memo_cache$stats[[scope]]
   if (is.null(stats)) stats <- c(hits = 0L, misses = 0L, entries = 0L)
   stats
}

.sicr_memo_reset <- function(scope = NULL) {
   if (is.null(scope)) {
      .sicr_memo_cache$entries <- list()
      .sicr_memo_cache$stats <- list()
   } else {
      .sicr_memo_cache$entries[[scope]] <- NULL
      .sicr_memo_cache$stats[[scope]] <- NULL
   }
   invisible(NULL)
}

.sicr_memo_get <- function(scope, key, compute, only_true = FALSE,
                           cache_if = NULL, max_entries = 64L) {
   entries <- .sicr_memo_cache$entries[[scope]]
   stats <- .sicr_memo_cache$stats[[scope]]
   if (is.null(stats)) stats <- c(hits = 0L, misses = 0L, entries = 0L)
   if (!is.null(entries)) {
      for (i in seq_along(entries)) {
         if (identical(entries[[i]]$key, key)) {
            stats[["hits"]] <- stats[["hits"]] + 1L
            .sicr_memo_cache$stats[[scope]] <- stats
            return(entries[[i]]$value)
         }
      }
   }
   stats[["misses"]] <- stats[["misses"]] + 1L
   .sicr_memo_cache$stats[[scope]] <- stats
   warned <- FALSE
   value <- withCallingHandlers(
      compute(),
      warning = function(w) {
         warned <<- TRUE
      }
   )
   ok <- if (only_true) isTRUE(value) else TRUE
   if (!is.null(cache_if)) ok <- ok && isTRUE(cache_if(value))
   if (!warned && ok) {
      if (length(entries) >= max_entries) {
         entries <- entries[-1L]
      }
      entries[[length(entries) + 1L]] <- list(key = key, value = value)
      .sicr_memo_cache$entries[[scope]] <- entries
      stats[["entries"]] <- length(entries)
      .sicr_memo_cache$stats[[scope]] <- stats
   }
   value
}

# Schneller exakter Pfad fuer sicr::claims_data_ok() bei regulaeren gueltigen
# Eingaben: Struktur, Typen, Jahresbedingungen und Dubletten werden direkt
# geprueft; jede Abweichung laeuft unveraendert durch die Paketfunktion, damit
# Ausgaben, Warnungen und Rueckgaben auch bei ungueltigen Daten bitgleich
# bleiben. Die Dublettenpruefung bildet das exakte Paar (Claim_id,
# Calendar_year) ueber den ersten Auftretensindex der Claim_id und den
# Kalenderjahr-Span als praezisen Double-Schluessel (nur bei <= 2^52).
.sicr_claims_data_ok_fast <- function(claims_data, last_orig_year) {
   fallback <- function() sicr::claims_data_ok(claims_data, last_orig_year)
   if (is.null(claims_data) || !is.data.frame(claims_data) ||
       !identical(class(claims_data), "data.frame")) return(fallback())
   n <- NROW(claims_data)
   if (n < 1L) return(fallback())
   nm <- names(claims_data)
   if (is.null(nm) || anyDuplicated(nm)) return(fallback())
   erwartet <- c("Claim_id", "Origin_year", "Calendar_year",
                 "Cl_payment_cal", "Cl_reserve", "An_payment_cal",
                 "An_reserve")
   if (!all(erwartet %in% nm)) return(fallback())
   id <- claims_data$Claim_id
   oy <- claims_data$Origin_year
   cy <- claims_data$Calendar_year
   if (!is.character(id) || anyNA(id)) return(fallback())
   if (!is.numeric(oy) || anyNA(oy) || !all(is.finite(oy)) ||
       any(oy != floor(oy)) ||
       max(abs(oy)) > .Machine$integer.max) {
      return(fallback())
   }
   if (!is.numeric(cy) || anyNA(cy) || !all(is.finite(cy)) ||
       any(cy != floor(cy)) ||
       max(abs(cy)) > .Machine$integer.max) {
      return(fallback())
   }
   for (nm in c("Cl_payment_cal", "Cl_reserve", "An_payment_cal",
                "An_reserve")) {
      v <- claims_data[[nm]]
      if (!is.numeric(v) || anyNA(v)) return(fallback())
   }
   if (!is.numeric(last_orig_year) || length(last_orig_year) != 1L ||
       is.na(last_orig_year) || !is.finite(last_orig_year)) {
      return(fallback())
   }
   if (any(oy > last_orig_year) || any(cy < oy) ||
       any(cy > last_orig_year)) {
      return(fallback())
   }
   cy_lo <- min(cy)
   cy_span <- as.numeric(max(cy) - cy_lo) + 1
   if (as.numeric(n) * cy_span > 2^52) return(fallback())
   ids_code <- match(id, id)
   key <- (ids_code - 1) * cy_span + (cy - cy_lo)
   if (anyDuplicated(key)) return(fallback())
   TRUE
}

sicr_memo_claims_data_ok <- function(claims_data, last_orig_year) {
   .sicr_memo_get(
      "claims_data_ok", list(claims_data, last_orig_year),
      function() .sicr_claims_data_ok_fast(claims_data, last_orig_year),
      only_true = TRUE
   )
}

sicr_memo_historic_indices_ok <- function(historic_indices, first_orig_year,
                                          last_orig_year) {
   .sicr_memo_get(
      "historic_indices_ok",
      list(historic_indices, first_orig_year, last_orig_year),
      function() {
         sicr::historic_indices_ok(historic_indices, first_orig_year,
                                   last_orig_year)
      },
      only_true = TRUE
   )
}

sicr_memo_exposure_ok <- function(exposure, first_orig_year,
                                  last_orig_year) {
   .sicr_memo_get(
      "exposure_ok", list(exposure, first_orig_year, last_orig_year),
      function() {
         sicr::exposure_ok(exposure, first_orig_year, last_orig_year)
      },
      only_true = TRUE
   )
}

sicr_memo_pool_of_annuities_ok <- function(pool_of_annuities) {
   .sicr_memo_get(
      "pool_of_annuities_ok", list(pool_of_annuities),
      function() sicr::pool_of_annuities_ok(pool_of_annuities),
      only_true = TRUE
   )
}

sicr_memo_active_annuities_ok <- function(active_annuities,
                                          last_orig_year) {
   .sicr_memo_get(
      "active_annuities_ok", list(active_annuities, last_orig_year),
      function() sicr::active_annuities_ok(active_annuities, last_orig_year),
      only_true = TRUE
   )
}

sicr_memo_age_shift_ok <- function(age_shift) {
   .sicr_memo_get(
      "age_shift_ok", list(age_shift),
      function() sicr::age_shift_ok(age_shift),
      only_true = TRUE
   )
}

sicr_memo_mortality_ok <- function(mortality) {
   .sicr_memo_get(
      "mortality_ok", list(mortality),
      function() sicr::mortality_ok(mortality),
      only_true = TRUE
   )
}

sicr_memo_indices_ok <- function(indices, first_orig_year, last_orig_year) {
   .sicr_memo_get(
      "indices_ok", list(indices, first_orig_year, last_orig_year),
      function() {
         sicr::indices_ok(indices, first_orig_year, last_orig_year)
      },
      only_true = TRUE
   )
}

sicr_memo_reinsurance_ok <- function(reinsurance, indices,
                                     first_orig_year, last_orig_year) {
   .sicr_memo_get(
      "reinsurance_ok",
      list(reinsurance, indices, first_orig_year, last_orig_year),
      function() {
         sicr::reinsurance_ok(reinsurance, indices, first_orig_year,
                              last_orig_year)
      },
      only_true = TRUE
   )
}

sicr_memo_pools2matrix <- function(pools) {
   # pools2matrix() liest nur pools[[1..3]]; aeussere Attribute wie
   # threshold/start_of_tail aendern das Ergebnis nicht und gehoeren daher
   # nicht in den Schluessel (im Standardlauf sonst ein falscher Cache-Miss).
   key <- if (is.list(pools) && length(pools) >= 3L) {
      list(pools[[1L]], pools[[2L]], pools[[3L]])
   } else {
      list(pools)
   }
   .sicr_memo_get(
      "pools2matrix", key,
      function() sicr_pools2matrix(pools)
   )
}

sicr_memo_generate_annuity_probabilities <- function(annuities, mortality,
                                                     age_shift) {
   .sicr_memo_get(
      "generate_annuity_probabilities",
      list(annuities, mortality, age_shift),
      function() {
         sicr_generate_annuity_probabilities(
            annuities = annuities, mortality = mortality,
            age_shift = age_shift
         )
      }
   )
}

sicr_memo_generate_annuity_payments <- function(annuities, last_orig_year,
                                                indices = NULL,
                                                future_annuities = FALSE) {
   .sicr_memo_get(
      "generate_annuity_payments",
      list(annuities, last_orig_year, indices, future_annuities),
      function() {
         sicr_generate_annuity_payments(
            annuities = annuities, last_orig_year = last_orig_year,
            indices = indices, future_annuities = future_annuities
         )
      }
   )
}

sicr_memo_generate_xl_indices_per_claim <- function(claims_list, reinsurance,
                                                    indices,
                                                    first_orig_year,
                                                    last_orig_year) {
   .sicr_memo_get(
      "generate_xl_indices_per_claim",
      list(claims_list, reinsurance, indices, first_orig_year,
           last_orig_year),
      function() {
         sicr_generate_xl_indices_per_claim(
            claims_list = claims_list, reinsurance = reinsurance,
            indices = indices, first_orig_year = first_orig_year,
            last_orig_year = last_orig_year
         )
      },
      max_entries = 16L
   )
}

# Leichte Paket-Helfer (Issue #63, Schritt 9): pools2matrix() wird in Base R
# nachgebaut, weil die Paketfunktion je Poolblock as.matrix() aufruft. Im
# Standardlauf gab es trotz Memoisierung (PR #64) 36 Aufrufe / 27 Fehlschlaege
# auf minimal bzw. 34 Aufrufe / 25 Fehlschlaege auf full; ein Fehlschlag kam
# von aeusseren Pool-Attributen (threshold/start_of_tail), die die Funktion
# nicht liest. Die Ausgabe (Laengenvektor, 7-spaltige Matrix mit identischer
# Zeilen-/Spaltenbelegung, drittes Poolelement) ist bitgleich; ungewoehnliche
# Eingaben (leere Bloecke, fehlende Klassen, nichtnumerische/klassierte erste
# sieben Spalten, abweichende Laengen) fallen auf sicr::pools2matrix() zurueck.

sicr_pools2matrix <- function(pools) {
   fallback <- function() {
      get("pools2matrix", envir = asNamespace("sicr"),
          inherits = FALSE)(pools)
   }
   if (!is.list(pools) || length(pools) < 3L) return(fallback())
   p1 <- pools[[1L]]
   p2 <- pools[[2L]]
   if (!is.list(p1) || !length(p1) || !is.list(p2) ||
       length(p2) != length(p1)) {
      return(fallback())
   }
   nrc <- length(p1)
   L <- length(p1[[1L]])
   if (L < 1L || any(lengths(p1) != L)) return(fallback())
   n_slots <- nrc * L + nrc
   lengths_vector <- numeric(n_slots)
   blocks <- vector("list", n_slots)
   slot <- 0L
   for (r in seq_len(nrc)) {
      cls <- p1[[r]]
      if (!is.list(cls)) return(fallback())
      for (j in seq_len(L)) {
         df <- cls[[j]]
         if (!is.data.frame(df) || ncol(df) < 7L ||
             !identical(class(df), "data.frame")) {
            return(fallback())
         }
         slot <- slot + 1L
         lengths_vector[slot] <- NROW(df)
         blocks[[slot]] <- unclass(df)[1:7]
      }
   }
   for (r in seq_len(nrc)) {
      df <- p2[[r]]
      if (!is.data.frame(df) || ncol(df) < 7L ||
          !identical(class(df), "data.frame")) {
         return(fallback())
      }
      slot <- slot + 1L
      lengths_vector[slot] <- NROW(df)
      blocks[[slot]] <- unclass(df)[1:7]
   }
   if (any(lengths_vector < 1L)) return(fallback())
   cols <- unlist(blocks, recursive = FALSE, use.names = FALSE)
   plain_numeric <- function(x) {
      (is.double(x) || is.integer(x) || is.logical(x)) &&
         is.null(oldClass(x)) && is.null(dim(x))
   }
   if (!all(vapply(cols, plain_numeric, logical(1L)))) {
      return(fallback())
   }
   max_len <- max(lengths_vector)
   nr <- max_len * n_slots
   if (!is.finite(nr) || nr > .Machine$integer.max) return(fallback())
   sample_matrix <- matrix(0, nrow = as.integer(nr), ncol = 7L)
   starts <- (seq_len(n_slots) - 1L) * max_len
   for (i in seq_len(n_slots)) {
      n <- lengths_vector[i]
      vals <- unlist(blocks[[i]], use.names = FALSE)
      dim(vals) <- c(n, 7L)
      rows <- starts[i] + seq_len(n)
      sample_matrix[rows, ] <- vals
   }
   list(lengths_vector, sample_matrix, pools[[3L]])
}

# Setup-Sharing (Issue #63, Schritt 5): generate_annuity_probabilities() und
# generate_history_per_claim() werden im Methoden-Layer lokal nachgebaut.
# Die Vektorform nutzt match() auf (Gender, Birth_year) fuer f_age_shift()
# und baut je Geschlecht jede benoetigte Ueberlebensreihe einmal aus der
# Mortalitaetstabelle auf; Grenzwarnungen, Texte, min_age-Erweiterung und
# die Reihenfolge der Warnungen entsprechen sicr 1.1.1. Die Historie summiert
# ueber exakte Integer-Codes (Claim_id x Calendar_year) zu einer
# xtabs/table-Matrix mit identischen Dimensionen, Dimnames, Werten und
# Attributen (Klasse wie [.table sie in der laufenden R-Version liefert).
# Bei ungewoehnlichen Eingaben (NA/Inf, fehlende Jahre,
# unbekannte Geschlechter, nicht-ganzzahlige Alter, doppelte Schluessel,
# leere Daten) greifen beide auf die Paketfunktion zurueck.

sicr_generate_annuity_probabilities <- function(annuities, mortality,
                                                age_shift) {
   fast <- is.data.frame(annuities) && is.data.frame(mortality) &&
      is.data.frame(age_shift) &&
      identical(names(mortality), c("Gender", "Age", "Probability")) &&
      identical(names(age_shift), c("Gender", "Birth_year", "Age_shift")) &&
      all(c("Gender", "Birth_year", "Calendar_year") %in% names(annuities)) &&
      NROW(annuities) > 0L &&
      is.character(mortality$Gender) && is.character(age_shift$Gender) &&
      is.character(annuities$Gender) &&
      is.numeric(mortality$Age) && !anyNA(mortality$Age) &&
      all(is.finite(mortality$Age)) &&
      all(mortality$Age == floor(mortality$Age)) &&
      is.numeric(mortality$Probability) &&
      !anyNA(mortality$Probability) &&
      all(is.finite(mortality$Probability)) &&
      is.numeric(age_shift$Birth_year) && !anyNA(age_shift$Birth_year) &&
      all(is.finite(age_shift$Birth_year)) &&
      all(age_shift$Birth_year == floor(age_shift$Birth_year)) &&
      is.numeric(age_shift$Age_shift) && !anyNA(age_shift$Age_shift) &&
      all(is.finite(age_shift$Age_shift)) &&
      is.numeric(annuities$Birth_year) && !anyNA(annuities$Birth_year) &&
      all(is.finite(annuities$Birth_year)) &&
      all(annuities$Birth_year == floor(annuities$Birth_year)) &&
      is.numeric(annuities$Calendar_year) &&
      !anyNA(annuities$Calendar_year) &&
      all(is.finite(annuities$Calendar_year)) &&
      all(annuities$Calendar_year == floor(annuities$Calendar_year)) &&
      !anyNA(annuities$Gender) &&
      all(annuities$Gender %in% c("m", "f", "w")) &&
      all(mortality$Gender %in% c("m", "f")) &&
      all(age_shift$Gender %in% c("m", "f")) &&
      all(c("m", "f") %in% mortality$Gender) &&
      all(c("m", "f") %in% age_shift$Gender) &&
      !anyDuplicated(paste(mortality$Gender, mortality$Age, sep = "\r")) &&
      !anyDuplicated(paste(age_shift$Gender, age_shift$Birth_year,
                           sep = "\r"))
   if (!fast) {
      return(sicr::generate_annuity_probabilities(
         annuities = annuities, mortality = mortality,
         age_shift = age_shift
      ))
   }
   gender <- ifelse(annuities$Gender == "w", "f", annuities$Gender)
   birth <- annuities$Birth_year
   clamp <- birth
   low <- high <- rep(FALSE, length(birth))
   shift <- integer(length(birth))
   for (g in c("m", "f")) {
      rows_g <- age_shift$Gender == g
      min_birth <- min(age_shift$Birth_year[rows_g])
      max_birth <- max(age_shift$Birth_year[rows_g])
      sel <- gender == g
      low[sel] <- birth[sel] < min_birth
      high[sel] <- birth[sel] > max_birth
      clamp[sel] <- pmin(pmax(birth[sel], min_birth), max_birth)
      if (any(sel)) {
         pos <- match(clamp[sel], age_shift$Birth_year[rows_g])
         if (anyNA(pos)) {
            return(sicr::generate_annuity_probabilities(
               annuities = annuities, mortality = mortality,
               age_shift = age_shift
            ))
         }
         shift[sel] <- as.integer(age_shift$Age_shift[rows_g][pos])
      }
   }
   age <- annuities$Calendar_year - annuities$Birth_year + shift
   if (anyNA(age) || any(!is.finite(age)) ||
       any(age < 0 | age > 121) || any(age != floor(age))) {
      return(sicr::generate_annuity_probabilities(
         annuities = annuities, mortality = mortality,
         age_shift = age_shift
      ))
   }
   sorted_mortality <- TRUE
   for (g in c("m", "f")) {
      if (is.unsorted(mortality$Age[mortality$Gender == g])) {
         sorted_mortality <- FALSE
      }
   }
   for (g in c("m", "f")) {
      min_age <- min(mortality$Age[mortality$Gender == g])
      min_age_shift <- min(age_shift$Age_shift[age_shift$Gender == g])
      if (min_age > min_age_shift) {
         mortality <- rbind(mortality, data.frame(
            Gender = g, Age = min_age_shift:(min_age - 1),
            Probability = mortality$Probability[
               mortality$Gender == g & mortality$Age == min_age
            ]
         ))
         sorted_mortality <- FALSE
         warning(paste0(
            "The minimal age shift in age_shift for gender ", g, " is ",
            min_age_shift, " but the minimal age with a probability in the ",
            "dataframe 'mortality' is ", min_age, ". This probability will ",
            "be used for ages lower than ", min_age, "."
         ))
      }
   }
   if (!sorted_mortality) {
      mortality <- mortality[order(mortality$Gender, mortality$Age), ]
   }
   if (any(low | high)) {
      for (i in seq_along(birth)) {
         if (low[[i]]) {
            warning(paste(
               "birth_year is smaller than every Birth_year in age_shift",
               "and is set to the minimum Birth_year"
            ))
         } else if (high[[i]]) {
            warning(paste(
               "birth_year is greater than every Birth_year in age_shift",
               "and is set to the maximum Birth_year"
            ))
         }
      }
   }
   out <- matrix(0, nrow = length(gender), ncol = 130L)
   for (g in c("m", "f")) {
      gsel <- gender == g
      if (!any(gsel)) next
      ma <- mortality$Gender == g
      ages_g <- mortality$Age[ma]
      probs_g <- mortality$Probability[ma]
      for (s in unique(age[gsel])) {
         sp <- c(1, cumprod(1 - probs_g[ages_g %in% (s:121)]))
         length(sp) <- 130L
         sp[is.na(sp)] <- 0
         rows <- which(gsel & age == s)
         out[rows, ] <- rep(1 - sp, each = length(rows))
      }
   }
   out
}

sicr_generate_history_per_claim <- function(data, column, first_orig_year,
                                            last_orig_year) {
   fast <- is.data.frame(data) &&
      identical(class(data), "data.frame") &&
      all(c("class", "names", "row.names") %in%
             names(attributes(data))) &&
      is.character(column) && length(column) == 1L && !is.na(column) &&
      column %in% names(data) &&
      all(c("Claim_id", "Origin_year", "Calendar_year") %in% names(data)) &&
      is.character(data$Claim_id) && !anyNA(data$Claim_id) &&
      is.numeric(data$Origin_year) && !anyNA(data$Origin_year) &&
      is.numeric(data$Calendar_year) && !anyNA(data$Calendar_year) &&
      all(is.finite(data$Calendar_year)) &&
      all(data$Calendar_year == floor(data$Calendar_year)) &&
      is.double(data[[column]]) && !anyNA(data[[column]]) &&
      is.numeric(first_orig_year) && length(first_orig_year) == 1L &&
      !is.na(first_orig_year) && is.finite(first_orig_year) &&
      first_orig_year == floor(first_orig_year) &&
      is.numeric(last_orig_year) && length(last_orig_year) == 1L &&
      !is.na(last_orig_year) && is.finite(last_orig_year) &&
      last_orig_year == floor(last_orig_year) &&
      first_orig_year <= last_orig_year
   if (!fast) {
      return(sicr::generate_history_per_claim(
         data, column, first_orig_year, last_orig_year
      ))
   }
   cal_years <- seq(as.integer(first_orig_year), as.integer(last_orig_year))
   d <- data[data$Origin_year >= first_orig_year, , drop = FALSE]
   if (NROW(d) < 2L || !all(cal_years %in% d$Calendar_year) ||
       !all(d$Calendar_year %in% cal_years)) {
      return(sicr::generate_history_per_claim(
         data, column, first_orig_year, last_orig_year
      ))
   }
   claims_ids <- unique(d$Claim_id)
   nr <- length(claims_ids)
   nc <- length(cal_years)
   row_code <- match(d$Claim_id, claims_ids)
   col_code <- match(d$Calendar_year, cal_years)
   # Spaltenweise lineare Indizes wie matrix()[key] und rowsum().
   key <- (col_code - 1L) * nr + row_code
   mat <- matrix(0, nrow = nr, ncol = nc)
   if (!anyDuplicated(key)) {
      mat[key] <- d[[column]]
   } else {
      sums <- rowsum(d[[column]], key, reorder = FALSE)
      first <- which(!duplicated(key))
      mat[key[first]] <- sums[, 1L]
   }
   dimnames(mat) <- list(
      Claim_id = claims_ids,
      Calendar_year = as.character(cal_years)
   )
   class(mat) <- .sicr_history_class
   mat
}

# Gezielte prepare_data()/generate_pools()-Hotspots (Issue #63, Schritt 3).
#
# add_missing_years() und generate_pools() verbringen im Methoden-Layer
# messbare Zeit mit wiederholten Data-Frame-/`%in%`-Operationen. Die lokalen
# Entsprechungen ersetzen nur diese Hotspots durch Integer-Schluessel und
# Vektorzugriffe; Ausgabe, Spalten, Typen, Reihenfolge und Attribute bleiben
# identisch. Bei ungewoehnlichen Eingaben (fremde Spalten/Typen/Attribute,
# doppelte Schluessel, nicht-stetige Jahre, ungueltige Grenzen) greifen sie
# unveraendert auf die Paketfunktion aus sicr 1.1.1 zurueck, sodass auch
# Fehlermeldungen und Sonderfaelle erhalten bleiben.

sicr_add_missing_years <- function(claims_data, last_orig_year) {
   if (NROW(claims_data) < 1) {
      return(claims_data)
   }
   erwartet <- c("Claim_id", "Origin_year", "Calendar_year",
                 "Cl_payment_cal", "Cl_reserve", "An_payment_cal",
                 "An_reserve")
   fast <- is.data.frame(claims_data) &&
      identical(class(claims_data), "data.frame") &&
      identical(names(claims_data), erwartet) &&
      identical(sort(names(attributes(claims_data))),
                c("class", "names", "row.names")) &&
      !is.null(.sicr_prep_order(
         "add_missing_years", .sicr_prep_core_order(claims_data)
      )) &&
      is.character(claims_data$Claim_id) &&
      !anyNA(claims_data$Claim_id) &&
      is.integer(claims_data$Origin_year) &&
      !anyNA(claims_data$Origin_year) &&
      is.double(claims_data$Calendar_year) &&
      !anyNA(claims_data$Calendar_year) &&
      all(is.finite(claims_data$Calendar_year)) &&
      all(claims_data$Calendar_year == floor(claims_data$Calendar_year)) &&
      is.double(claims_data$Cl_payment_cal) &&
      is.double(claims_data$Cl_reserve) &&
      is.double(claims_data$An_payment_cal) &&
      is.double(claims_data$An_reserve) &&
      is.numeric(last_orig_year) && length(last_orig_year) == 1L &&
      !is.na(last_orig_year) && is.finite(last_orig_year) &&
      last_orig_year == floor(last_orig_year) &&
      all(claims_data$Origin_year <= last_orig_year)
   if (!fast) {
      return(sicr::add_missing_years(claims_data, last_orig_year))
   }
   last_int <- as.integer(last_orig_year)
   raw_ids <- claims_data$Claim_id
   n_rows <- length(raw_ids)
   # Erster Auftretensindex je Claim_id; dieselbe Gruppierung wie
   # unique()/match(), aber ohne getrennten unique()-Durchlauf.
   id_code <- match(raw_ids, raw_ids)
   n_ids <- if (n_rows > 0L) max(id_code) else 0L
   origin <- claims_data$Origin_year
   min_origin <- min(origin)
   origin_span <- as.numeric(max(c(origin, last_int)) - min_origin) + 1
   if (as.numeric(n_ids) * origin_span > 2^52) {
      return(sicr::add_missing_years(claims_data, last_orig_year))
   }
   # distinct (Claim_id, Origin_year) in Reihenfolge des ersten Auftretens
   pair_key <- (id_code - 1) * origin_span + (origin - min_origin)
   keep <- which(!duplicated(pair_key))
   claim_ids <- raw_ids[id_code[keep]]
   claim_origins <- origin[keep]
   lens <- as.integer(last_int - claim_origins + 1L)
   if (any(lens < 0L)) {
      return(sicr::add_missing_years(claims_data, last_orig_year))
   }
   rep_idx <- rep(seq_along(claim_ids), lens)
   out_origin <- claim_origins[rep_idx]
   out_cal <- as.numeric(out_origin + sequence(lens) - 1L)
   out_id_code <- id_code[keep][rep_idx]
   right_cal <- claims_data$Calendar_year
   min_year <- min(c(out_origin, right_cal, claim_origins))
   year_span <- as.numeric(
      max(c(out_cal, right_cal, as.numeric(last_int))) - min_year
   ) + 1
   if (as.numeric(n_ids) * year_span * year_span > 2^52) {
      return(sicr::add_missing_years(claims_data, last_orig_year))
   }
   right_origin <- claims_data$Origin_year
   right_key <- ((id_code - 1) * year_span +
                    (right_origin - min_year)) * year_span +
      (right_cal - min_year)
   if (anyDuplicated(right_key)) {
      return(sicr::add_missing_years(claims_data, last_orig_year))
   }
   left_key <- ((out_id_code - 1) * year_span +
                   (out_origin - min_year)) * year_span +
      (out_cal - min_year)
   idx <- match(left_key, right_key)
   cl_payment <- claims_data$Cl_payment_cal[idx]
   cl_payment[is.na(cl_payment)] <- 0
   cl_reserve <- claims_data$Cl_reserve[idx]
   cl_reserve[is.na(cl_reserve)] <- 0
   an_payment <- claims_data$An_payment_cal[idx]
   an_payment[is.na(an_payment)] <- 0
   an_reserve <- claims_data$An_reserve[idx]
   an_reserve[is.na(an_reserve)] <- 0
   out <- data.frame(
      Claim_id = claim_ids[rep_idx],
      Origin_year = out_origin,
      Calendar_year = out_cal,
      Cl_payment_cal = cl_payment,
      Cl_reserve = cl_reserve,
      An_payment_cal = an_payment,
      An_reserve = an_reserve,
      stringsAsFactors = FALSE
   )
   .sicr_prep_finish(
      out, verb = "add_missing_years",
      input_ord = .sicr_prep_core_order(claims_data)
   )
}

sicr_generate_pools <- function(extended_claims_data, reserve_classes,
                                years_for_pools, start_of_tail, end_of_tail,
                                lower_outlier_limit = -Inf,
                                upper_outlier_limit = Inf,
                                pool_of_annuities, tail_factor = NULL) {
   cols_pre <- c("Ind_cl_payment_cal", "Exit_reserve_class",
                 paste0("New_annuity_", 1:5), "Ind_entry_cl_reserve")
   need <- c("Dev_year_since_large", "Entry_reserve_class",
             "Calendar_year", cols_pre)
   custom_tail <- !is.null(tail_factor)
   fast <- is.data.frame(extended_claims_data) &&
      identical(class(extended_claims_data), "data.frame") &&
      all(need %in% names(extended_claims_data)) &&
      all(vapply(extended_claims_data[need], function(col) {
         is.atomic(col) && is.null(dim(col)) && is.null(attributes(col))
      }, logical(1L))) &&
      is.numeric(extended_claims_data$Dev_year_since_large) &&
      is.numeric(extended_claims_data$Entry_reserve_class) &&
      is.atomic(extended_claims_data$Calendar_year) &&
      !anyNA(extended_claims_data$Dev_year_since_large) &&
      !anyNA(extended_claims_data$Entry_reserve_class) &&
      is.numeric(reserve_classes) &&
      is.numeric(start_of_tail) && length(start_of_tail) == 1L &&
      !is.na(start_of_tail) && is.finite(start_of_tail) &&
      start_of_tail == floor(start_of_tail) &&
      is.numeric(end_of_tail) && length(end_of_tail) == 1L &&
      !is.na(end_of_tail) && is.finite(end_of_tail) &&
      end_of_tail == floor(end_of_tail) &&
      start_of_tail >= 3 && end_of_tail >= start_of_tail &&
      is.atomic(years_for_pools) &&
      (!custom_tail || is.function(tail_factor))
   if (!fast) {
      if (!custom_tail) {
         return(sicr::generate_pools(
            extended_claims_data = extended_claims_data,
            reserve_classes = reserve_classes,
            years_for_pools = years_for_pools,
            start_of_tail = start_of_tail,
            end_of_tail = end_of_tail,
            lower_outlier_limit = lower_outlier_limit,
            upper_outlier_limit = upper_outlier_limit,
            pool_of_annuities = pool_of_annuities
         ))
      }
      # Wie im Paket loest generate_pools tail_factor aus seiner Umgebung auf;
      # fuer nichtlineare Varianten bleibt der Paketpfad der exakte Rueckfall.
      gp <- sicr::generate_pools
      env <- new.env(parent = asNamespace("sicr"))
      env$tail_factor <- tail_factor
      environment(gp) <- env
      return(gp(
         extended_claims_data = extended_claims_data,
         reserve_classes = reserve_classes,
         years_for_pools = years_for_pools,
         start_of_tail = start_of_tail,
         end_of_tail = end_of_tail,
         lower_outlier_limit = lower_outlier_limit,
         upper_outlier_limit = upper_outlier_limit,
         pool_of_annuities = pool_of_annuities
      ))
   }
   rc_vals <- 0:length(reserve_classes)
   pre_devs <- 2:(start_of_tail - 1)
   year_ok <- extended_claims_data$Calendar_year %in% years_for_pools
   entry <- extended_claims_data$Entry_reserve_class
   dev <- extended_claims_data$Dev_year_since_large
   # Pretail-Zellen ueber praezise Integer-Schluessel statt `%in%` je Zelle.
   # Spalten werden einmal als Vektoren extrahiert und je Zelle ohne
   # data.frame-Subsetting zusammengesetzt; leere Zellen teilen eine je
   # Reserveklasse vorgebaute Vorlage.
   rc_pos <- match(entry, rc_vals)
   dev_pos <- match(dev, pre_devs)
   ok_pre <- !is.na(rc_pos) & !is.na(dev_pos) & year_ok
   n_pre_dev <- length(pre_devs)
   gid <- ifelse(ok_pre, (rc_pos - 1L) * n_pre_dev + dev_pos, NA_integer_)
   groups <- split(seq_len(nrow(extended_claims_data))[!is.na(gid)],
                   gid[!is.na(gid)])
   pre_vec <- lapply(cols_pre, function(nm) extended_claims_data[[nm]])
   names(pre_vec) <- cols_pre
   compact_rn <- .row_names_info(extended_claims_data) < 0L
   rn_all <- if (compact_rn) NULL else
      attr(extended_claims_data, "row.names")
   rn_empty <- if (compact_rn) integer(0L) else rn_all[0L]
   zell_rn <- function(idx) if (compact_rn) idx else rn_all[idx]
   clamp <- function(x) {
      pmax(lower_outlier_limit, pmin(upper_outlier_limit, x))
   }
   make_cell <- function(vals, rn) {
      structure(vals, names = cols_pre, row.names = rn,
                class = "data.frame")
   }
   empty_pre <- lapply(rc_vals, function(reserve_class) {
      cell <- structure(lapply(pre_vec, function(v) v[0]),
                        names = cols_pre, row.names = rn_empty,
                        class = "data.frame")
      cell[1, ] <- c(0, reserve_class, 0, 0, 0, 0, 0, 0)
      cell$Ind_cl_payment_cal <- clamp(cell$Ind_cl_payment_cal)
      cell
   })
   names(empty_pre) <- as.character(rc_vals)
   pretail_pools <- vector("list", length(rc_vals))
   for (ri in seq_along(rc_vals)) {
      reserve_class <- rc_vals[[ri]]
      class_pool <- vector("list", n_pre_dev)
      for (di in seq_len(n_pre_dev)) {
         key <- as.character((ri - 1L) * n_pre_dev + di)
         idx <- groups[[key]]
         if (is.null(idx) || length(idx) == 0L) {
            class_pool[[di]] <- empty_pre[[as.character(reserve_class)]]
         } else {
            vals <- lapply(pre_vec, function(v) v[idx])
            vals$Ind_cl_payment_cal <- clamp(vals$Ind_cl_payment_cal)
            class_pool[[di]] <- make_cell(vals, zell_rn(idx))
         }
      }
      pretail_pools[[ri]] <- class_pool
   }
   # Tail-Zellen: einmalige Maske je Reserveklasse, dieselben Spaltenvektoren
   # wie Pretail; die Dev-Spalte wird nur zur Faktorberechnung gefuehrt.
   tail_base <- year_ok &
      dev >= start_of_tail & dev <= end_of_tail
   tail_fun <- if (custom_tail) {
      tail_factor
   } else {
      get("tail_factor", envir = asNamespace("sicr"), inherits = FALSE)
   }
   empty_tail <- lapply(rc_vals, function(reserve_class) {
      cell <- structure(lapply(pre_vec, function(v) v[0]),
                        names = cols_pre, row.names = rn_empty,
                        class = "data.frame")
      cell[1, ] <- c(0, reserve_class, 0, 0, 0, 0, 0, 0)
      tf <- tail_fun(0, start_of_tail, end_of_tail)
      cell$Ind_cl_payment_cal <- clamp(cell$Ind_cl_payment_cal / tf)
      cell
   })
   names(empty_tail) <- as.character(rc_vals)
   tail_pools <- vector("list", length(rc_vals))
   for (ri in seq_along(rc_vals)) {
      reserve_class <- rc_vals[[ri]]
      idx <- which(tail_base & entry == reserve_class)
      if (!length(idx)) {
         tail_pools[[ri]] <- empty_tail[[as.character(reserve_class)]]
      } else {
         vals <- lapply(pre_vec, function(v) v[idx])
         vals$Ind_cl_payment_cal <- clamp(
            vals$Ind_cl_payment_cal /
               tail_fun(dev[idx], start_of_tail, end_of_tail)
         )
         tail_pools[[ri]] <- make_cell(vals, zell_rn(idx))
      }
   }
   pools <- list(pretail_pools, tail_pools, pool_of_annuities)
   attr(pools, "reserve_classes") <- reserve_classes
   attr(pools, "years_for_pools") <- years_for_pools
   attr(pools, "start_of_tail") <- start_of_tail
   attr(pools, "end_of_tail") <- end_of_tail
   attr(pools, "lower_outlier_limit") <- lower_outlier_limit
   attr(pools, "upper_outlier_limit") <- upper_outlier_limit
   attr(pools, "threshold") <- attr(extended_claims_data, "threshold")
   attr(pools, "index_year") <- attr(extended_claims_data, "index_year")
   pools
}

# Vollstaendige Base-R-Neufassung der uebrigen prepare_data()-Schritte
# (Issue #63, Schritt 8). Die Paketfunktionen reduce_data(),
# add_columns(), add_indexed_columns(), filter_large_claims(),
# add_classes() und attach_future_annuities() verbringen im Standardlauf
# messbare Zeit mit dplyr-Overhead (arrange/mutate/group_by/summarise/
# left_join). Die lokalen Entsprechungen bilden dieselben Operationen mit
# Base-R-Sortierung (radix, C-Locale wie dplyr::arrange()), vektorisierten
# Gruppensummen und exakten Integer-Schluesseln nach. Spalten, Typen,
# Reihenfolge, Attribute (inklusive Attributreihenfolge und kompakter
# Zeilennamen) sowie Warnungen bleiben identisch. Bei ungewoehnlichen
# Eingaben (fremde Spalten/Typen/Attribute, fehlende oder zusaetzliche
# Spalten, leere Daten, ungueltige Schluessel/Grenzen) greifen die Wrapper
# unveraendert auf die Paketfunktionen aus sicr 1.1.1 zurueck, sodass auch
# Fehlermeldungen und Sonderfaelle erhalten bleiben.

.sicr_prep_attrs_ok <- function(x, allowed_extra = character()) {
   at <- names(attributes(x))
   core <- at[at %in% c("names", "row.names", "class")]
   extra <- at[!at %in% c("names", "row.names", "class")]
   is.data.frame(x) &&
      identical(class(x), "data.frame") &&
      length(core) == 3L &&
      identical(at, c(core, extra)) &&
      all(extra %in% allowed_extra) &&
      length(at) == length(unique(at))
}

.sicr_prep_auto_rownames <- function(x) {
   n <- NROW(x)
   n < 1L || .row_names_info(x) < 0L
}

.sicr_prep_preserve_extras <- function(x) {
   ex <- setdiff(names(attributes(x)),
                 c("names", "row.names", "class"))
   out <- vector("list", length(ex))
   names(out) <- ex
   for (i in seq_along(ex)) out[[i]] <- attr(x, ex[[i]], exact = TRUE)
   out
}

# Die Reihenfolge von names/row.names/class in dplyr-Ergebnissen haengt von
# dplyr/vctrs ab und ist nicht bei allen Paketverben gleich: vctrs 0.7.3
# liefert ueberall names,row.names,class; 0.7.4 liefert bei einfachen
# data.frame-Ergebnissen row.names,names,class, bei mutate/select auf Tibbles
# weiterhin names,row.names,class; dplyr 1.1.4/vctrs 0.6.5 erhaelt bei
# reduce_data/filter_large_claims/add_classes/attach_future_annuities die
# Eingabereihenfolge, waehrend add_missing_years names,class,row.names und
# add_columns/add_indexed_columns names,row.names,class normalisieren.
# Deshalb wird die Reihenfolge einmal je Paketverb und Eingabereihenfolge an
# einer leichten, gueltigen 1-Zeilen-Probe des tatsaechlichen Paketverbs
# gemessen und gecacht; bei fehlgeschlagener Probe greifen die Wrapper auf die
# Paketfunktion zurueck.
.sicr_prep_orders <- new.env(parent = emptyenv())

.sicr_prep_core_order <- function(x) {
   at <- names(attributes(x))
   at[at %in% c("names", "row.names", "class")]
}

.sicr_prep_reorder_core <- function(x, ord) {
   at <- attributes(x)
   ex <- at[!names(at) %in% c("names", "row.names", "class")]
   attributes(x) <- c(at[ord], ex)
   x
}

.sicr_prep_probe_frame <- function(cols) {
   x <- as.data.frame(cols, stringsAsFactors = FALSE)
   attributes(x)$row.names <- c(NA_integer_, -as.integer(NROW(x)))
   x
}

.sicr_prep_probe_inputs <- function(in_ord) {
   claims <- .sicr_prep_probe_frame(list(
      Claim_id = "c1",
      Origin_year = 2000L,
      Calendar_year = 2000L,
      Cl_payment_cal = 1,
      Cl_reserve = 1,
      An_payment_cal = 0,
      An_reserve = 0
   ))
   extended <- claims
   extended$Ind_incurred <- 10
   extended$Ind_entry_cl_reserve <- 2
   extended$Ind_cl_reserve <- 3
   indices <- .sicr_prep_probe_frame(list(
      Calendar_year = 2000L,
      Transition_factor = 1
   ))
   attr(indices, "index_year") <- 2000L
   pool <- .sicr_prep_probe_frame(list(
      Claim_id = "c1",
      Entering_year = 2000L
   ))
   list(
      claims = .sicr_prep_reorder_core(claims, in_ord),
      extended = .sicr_prep_reorder_core(extended, in_ord),
      indices = indices,
      pool = pool
   )
}

.sicr_prep_probe_core_order <- function(verb, in_ord) {
   if (identical(verb, "attach_pool_of_annuities")) {
      inp <- .sicr_prep_probe_inputs(c("names", "row.names", "class"))
      inp$pool <- .sicr_prep_reorder_core(inp$pool, in_ord)
      out <- sicr::attach_future_annuities(inp$extended, inp$pool)
      return(.sicr_prep_core_order(
         attr(out, "pool_of_annuities", exact = TRUE)
      ))
   }
   inp <- .sicr_prep_probe_inputs(in_ord)
   out <- switch(
      verb,
      reduce_data = sicr::reduce_data(inp$claims, inp$indices, 0),
      add_missing_years = sicr::add_missing_years(inp$claims, 2000L),
      add_columns = sicr::add_columns(inp$claims),
      add_indexed_columns = sicr::add_indexed_columns(
         inp$claims, inp$indices
      ),
      filter_large_claims = sicr::filter_large_claims(
         inp$extended, 0, 2000L, 1
      ),
      add_classes = sicr::add_classes(inp$extended, c(0)),
      attach_future_annuities = sicr::attach_future_annuities(
         inp$extended, inp$pool
      ),
      stop("Unbekannte prepare_data-Operation: ", verb, call. = FALSE)
   )
   .sicr_prep_core_order(out)
}

.sicr_prep_order <- function(verb, input_ord = NULL) {
   if (is.null(input_ord)) input_ord <- c("names", "row.names", "class")
   if (!is.character(input_ord) || length(input_ord) != 3L ||
       anyDuplicated(input_ord) ||
       !setequal(input_ord, c("names", "row.names", "class"))) {
      return(NULL)
   }
   key <- paste0(verb, "|", paste(input_ord, collapse = ","))
   if (exists(key, envir = .sicr_prep_orders, inherits = FALSE)) {
      return(get(key, envir = .sicr_prep_orders, inherits = FALSE))
   }
   ord <- tryCatch(
      .sicr_prep_probe_core_order(verb, input_ord),
      error = function(e) NULL
   )
   if (!is.character(ord) || length(ord) != 3L ||
       anyDuplicated(ord) ||
       !setequal(ord, c("names", "row.names", "class"))) {
      return(NULL)
   }
   assign(key, ord, envir = .sicr_prep_orders)
   ord
}

.sicr_prep_finish <- function(x, extras = list(), verb = NULL,
                              input_ord = NULL) {
   n <- NROW(x)
   ord <- if (is.null(verb)) {
      c("names", "row.names", "class")
   } else {
      o <- .sicr_prep_order(verb, input_ord)
      if (is.null(o)) {
         stop("Attribute-Reihenfolge fuer ", verb,
              " konnte nicht bestimmt werden", call. = FALSE)
      }
      o
   }
   # c() kopiert den names-Vektor in eine frische STRSXP ohne Growable-Flags,
   # die nach mehreren Spaltenzuweisungen sonst die Serialisierung veraendern.
   core <- list(
      names = c(names(x)),
      row.names = if (n == 0L) integer(0) else c(NA_integer_, -as.integer(n)),
      class = "data.frame"
   )
   at <- c(core[ord], extras)
   attributes(x) <- at
   x
}

.sicr_grouped_cumsum <- function(x, group) {
   n <- length(x)
   if (n == 0L) return(x)
   if (n == 1L) {
      out <- x
      out[1L] <- cumsum(x[1L])
      return(out)
   }
   out <- x
   if (!is.unsorted(group)) {
      # Nichtfallende Gruppenwerte sind zwangslaeufig zusammenhaengend.
      transitions <- which(group[-1L] != group[-n])
      if (length(transitions)) {
         starts <- c(1L, transitions + 1L)
         ends <- c(transitions, n)
         for (k in seq_along(starts)) {
            rows <- starts[k]:ends[k]
            out[rows] <- cumsum(x[rows])
         }
      } else {
         out[] <- cumsum(x)
      }
   } else {
      # Gruppen, die nach der Sortierung nicht zusammenhaengend sind (z. B.
      # mehrere Origin_years je Claim_id), exakt ueber die Gruppe kumulieren.
      for (rows in split(seq_len(n), group)) {
         out[rows] <- cumsum(x[rows])
      }
   }
   out
}

.sicr_grouped_cumsum2 <- function(x, y, group) {
   n <- length(x)
   if (n == 0L) return(list(x, y))
   if (n == 1L) {
      outx <- x
      outy <- y
      outx[1L] <- cumsum(x[1L])
      outy[1L] <- cumsum(y[1L])
      return(list(outx, outy))
   }
   outx <- x
   outy <- y
   if (!is.unsorted(group)) {
      transitions <- which(group[-1L] != group[-n])
      if (length(transitions)) {
         starts <- c(1L, transitions + 1L)
         ends <- c(transitions, n)
         for (k in seq_along(starts)) {
            rows <- starts[k]:ends[k]
            outx[rows] <- cumsum(x[rows])
            outy[rows] <- cumsum(y[rows])
         }
      } else {
         outx[] <- cumsum(x)
         outy[] <- cumsum(y)
      }
   } else {
      for (rows in split(seq_len(n), group)) {
         outx[rows] <- cumsum(x[rows])
         outy[rows] <- cumsum(y[rows])
      }
   }
   list(outx, outy)
}

sicr_reduce_data <- function(claims_data, indices, threshold) {
   if (NROW(claims_data) < 1) return(claims_data)
   erwartet <- c("Claim_id", "Origin_year", "Calendar_year",
                 "Cl_payment_cal", "Cl_reserve", "An_payment_cal",
                 "An_reserve")
   fast <- is.data.frame(claims_data) &&
      identical(class(claims_data), "data.frame") &&
      .sicr_prep_attrs_ok(claims_data) &&
      .sicr_prep_auto_rownames(claims_data) &&
      !is.null(.sicr_prep_order(
         "reduce_data", .sicr_prep_core_order(claims_data)
      )) &&
      identical(names(claims_data), erwartet) &&
      is.character(claims_data$Claim_id) &&
      !anyNA(claims_data$Claim_id) &&
      is.numeric(claims_data$Origin_year) &&
      !anyNA(claims_data$Origin_year) &&
      all(is.finite(claims_data$Origin_year)) &&
      is.numeric(claims_data$Calendar_year) &&
      !anyNA(claims_data$Calendar_year) &&
      all(is.finite(claims_data$Calendar_year)) &&
      is.double(claims_data$Cl_payment_cal) &&
      is.double(claims_data$Cl_reserve) &&
      is.double(claims_data$An_payment_cal) &&
      is.double(claims_data$An_reserve) &&
      is.data.frame(indices) &&
      all(c("Calendar_year", "Transition_factor") %in% names(indices)) &&
      is.numeric(indices$Calendar_year) &&
      is.numeric(indices$Transition_factor) &&
      !anyNA(indices$Calendar_year) &&
      !anyNA(indices$Transition_factor) &&
      is.numeric(threshold) && length(threshold) == 1L && !is.na(threshold)
   if (!fast) return(sicr::reduce_data(claims_data, indices, threshold))
   mi <- match(unique(claims_data$Calendar_year), indices$Calendar_year)
   if (anyNA(mi)) return(sicr::reduce_data(claims_data, indices, threshold))
   minimal_threshold <- min(indices$Transition_factor[mi]) * threshold
   if (is.na(minimal_threshold)) {
      return(sicr::reduce_data(claims_data, indices, threshold))
   }
   ord <- order(claims_data$Origin_year, claims_data$Claim_id,
                claims_data$Calendar_year, method = "radix")
   n <- length(ord)
   ids <- claims_data$Claim_id[ord]
   if (n == 1L) {
      grp <- 1L
   } else {
      same <- ids[-1L] == ids[-n]
      grp <- cumsum(c(TRUE, !same))
      starts <- c(1L, which(!same) + 1L)
      # Bei mehreren Origin_years je Claim_id sind gleiche Claim_ids in der
      # Sortierung nicht zusammenhaengend; dann exakt ueber Claim_id gruppieren.
      if (anyDuplicated(ids[starts])) {
         grp <- match(ids, unique(ids))
      }
   }
   pay <- claims_data$Cl_payment_cal[ord] +
      claims_data$An_payment_cal[ord]
   cum_payments <- .sicr_grouped_cumsum(pay, grp)
   cum_incurred <- cum_payments +
      pmax(0, claims_data$Cl_reserve[ord] +
              claims_data$An_reserve[ord])
   qualifies <- which(cum_incurred > minimal_threshold)
   large_ids <- unique(ids[qualifies])
   keep <- !is.na(match(claims_data$Claim_id, large_ids))
   out <- claims_data[keep, , drop = FALSE]
   .sicr_prep_finish(
      out, verb = "reduce_data",
      input_ord = .sicr_prep_core_order(claims_data)
   )
}

sicr_add_columns <- function(extended_claims_data) {
   n0 <- NROW(extended_claims_data)
   erwartet <- c("Claim_id", "Origin_year", "Calendar_year",
                 "Cl_payment_cal", "Cl_reserve", "An_payment_cal",
                 "An_reserve")
   neue <- c("Development_year", "Payment_cal", "Reserve",
             "Cl_payment_cum", "An_payment_cum", "Payment_cum",
             "Cl_incurred", "An_incurred", "Incurred",
             "Entry_cl_reserve", "Entry_an_reserve", "Entry_reserve")
   fast <- n0 >= 1L && is.data.frame(extended_claims_data) &&
      identical(class(extended_claims_data), "data.frame") &&
      .sicr_prep_attrs_ok(extended_claims_data) &&
      .sicr_prep_auto_rownames(extended_claims_data) &&
      !is.null(.sicr_prep_order(
         "add_columns", .sicr_prep_core_order(extended_claims_data)
      )) &&
      !anyDuplicated(names(extended_claims_data)) &&
      all(erwartet %in% names(extended_claims_data)) &&
      !any(neue %in% names(extended_claims_data)) &&
      is.character(extended_claims_data$Claim_id) &&
      !anyNA(extended_claims_data$Claim_id) &&
      is.numeric(extended_claims_data$Origin_year) &&
      !anyNA(extended_claims_data$Origin_year) &&
      is.numeric(extended_claims_data$Calendar_year) &&
      !anyNA(extended_claims_data$Calendar_year) &&
      is.double(extended_claims_data$Cl_payment_cal) &&
      is.double(extended_claims_data$Cl_reserve) &&
      is.double(extended_claims_data$An_payment_cal) &&
      is.double(extended_claims_data$An_reserve)
   if (!fast) return(sicr::add_columns(extended_claims_data))
   ord <- order(extended_claims_data$Origin_year,
                extended_claims_data$Claim_id,
                extended_claims_data$Calendar_year, method = "radix")
   n0 <- NROW(extended_claims_data)
   if (identical(ord, seq_len(n0))) {
      d <- extended_claims_data
   } else {
      d <- extended_claims_data[ord, , drop = FALSE]
   }
   n <- NROW(d)
   same_group <- c(FALSE,
                   d$Origin_year[-1L] == d$Origin_year[-n] &
                      d$Claim_id[-1L] == d$Claim_id[-n])
   grp <- cumsum(c(TRUE, !same_group[-1L]))
   # Kumulierte Zahlungen je (Origin_year, Claim_id) exakt in derselben
   # Reihenfolge wie zuvor, aber ohne Data-Frame-Zugriff in der Schleife.
   cums <- .sicr_grouped_cumsum2(d$Cl_payment_cal, d$An_payment_cal, grp)
   cl_cum <- cums[[1L]]
   an_cum <- cums[[2L]]
   d$Development_year <- d$Calendar_year - d$Origin_year + 1
   d$Payment_cal <- d$Cl_payment_cal + d$An_payment_cal
   d$Reserve <- d$Cl_reserve + d$An_reserve
   d$Cl_payment_cum <- cl_cum
   d$An_payment_cum <- an_cum
   d$Payment_cum <- cl_cum + an_cum
   d$Cl_incurred <- cl_cum + d$Cl_reserve
   d$An_incurred <- an_cum + d$An_reserve
   d$Incurred <- d$Payment_cum + d$Reserve
   first_year <- which(d$Calendar_year == d$Origin_year)
   lag_idx <- c(NA_integer_, seq_len(n - 1L))
   entry_cl <- d$Cl_reserve[lag_idx]
   entry_an <- d$An_reserve[lag_idx]
   if (length(first_year)) {
      entry_cl[first_year] <- 0
      entry_an[first_year] <- 0
   }
   d$Entry_cl_reserve <- entry_cl
   d$Entry_an_reserve <- entry_an
   d$Entry_reserve <- d$Entry_cl_reserve + d$Entry_an_reserve
   .sicr_prep_finish(
      d, verb = "add_columns",
      input_ord = .sicr_prep_core_order(extended_claims_data)
   )
}

sicr_add_indexed_columns <- function(extended_claims_data, indices) {
   erwartet <- c("Claim_id", "Origin_year", "Calendar_year",
                 "Cl_payment_cal", "Cl_reserve", "An_payment_cal",
                 "An_reserve")
   neue <- c("index_factors", "Ind_cl_payment_cal", "Ind_an_payment_cal",
             "Ind_payment_cal", "Ind_cl_reserve", "Ind_an_reserve",
             "Ind_entry_cl_reserve", "Ind_entry_an_reserve",
             "Ind_entry_reserve", "Ind_reserve",
             "Ind_cl_payment_cum", "Ind_an_payment_cum", "Ind_payment_cum",
             "Ind_cl_incurred", "Ind_an_incurred", "Ind_incurred")
   fast <- NROW(extended_claims_data) >= 1L &&
      is.data.frame(extended_claims_data) &&
      identical(class(extended_claims_data), "data.frame") &&
      .sicr_prep_attrs_ok(extended_claims_data) &&
      .sicr_prep_auto_rownames(extended_claims_data) &&
      !is.null(.sicr_prep_order(
         "add_indexed_columns",
         .sicr_prep_core_order(extended_claims_data)
      )) &&
      !anyDuplicated(names(extended_claims_data)) &&
      all(erwartet %in% names(extended_claims_data)) &&
      !any(neue %in% names(extended_claims_data)) &&
      is.character(extended_claims_data$Claim_id) &&
      !anyNA(extended_claims_data$Claim_id) &&
      is.numeric(extended_claims_data$Origin_year) &&
      !anyNA(extended_claims_data$Origin_year) &&
      is.numeric(extended_claims_data$Calendar_year) &&
      !anyNA(extended_claims_data$Calendar_year) &&
      is.double(extended_claims_data$Cl_payment_cal) &&
      is.double(extended_claims_data$Cl_reserve) &&
      is.double(extended_claims_data$An_payment_cal) &&
      is.double(extended_claims_data$An_reserve) &&
      is.data.frame(indices) &&
      all(c("Calendar_year", "Transition_factor") %in% names(indices)) &&
      is.numeric(indices$Calendar_year) &&
      is.numeric(indices$Transition_factor) &&
      !anyNA(indices$Calendar_year)
   if (!fast) {
      return(sicr::add_indexed_columns(extended_claims_data, indices))
   }
   ord <- order(extended_claims_data$Origin_year,
                extended_claims_data$Claim_id,
                extended_claims_data$Calendar_year, method = "radix")
   n0 <- NROW(extended_claims_data)
   if (identical(ord, seq_len(n0))) {
      d <- extended_claims_data
   } else {
      d <- extended_claims_data[ord, , drop = FALSE]
   }
   n <- NROW(d)
   index_factors <- indices$Transition_factor[
      match(d$Calendar_year, indices$Calendar_year)
   ]
   zero_ok <- all(is.finite(d$Cl_payment_cal)) &&
      all(is.finite(d$An_payment_cal)) &&
      all(is.finite(d$Cl_reserve)) &&
      all(is.finite(d$An_reserve)) &&
      all(is.finite(index_factors)) &&
      all(index_factors != 0)
   if (zero_ok) {
      ind_cl_payment <- d$Cl_payment_cal / index_factors
      ind_cl_payment[which(d$Cl_payment_cal == 0)] <- 0
      ind_an_payment <- d$An_payment_cal / index_factors
      ind_an_payment[which(d$An_payment_cal == 0)] <- 0
      ind_cl_reserve <- d$Cl_reserve / index_factors
      ind_cl_reserve[which(d$Cl_reserve == 0)] <- 0
      ind_an_reserve <- d$An_reserve / index_factors
      ind_an_reserve[which(d$An_reserve == 0)] <- 0
   } else {
      ind_cl_payment <- ifelse(
         d$Cl_payment_cal == 0, 0, d$Cl_payment_cal / index_factors
      )
      ind_an_payment <- ifelse(
         d$An_payment_cal == 0, 0, d$An_payment_cal / index_factors
      )
      ind_cl_reserve <- ifelse(
         d$Cl_reserve == 0, 0, d$Cl_reserve / index_factors
      )
      ind_an_reserve <- ifelse(
         d$An_reserve == 0, 0, d$An_reserve / index_factors
      )
   }
   first_year <- which(d$Calendar_year == d$Origin_year)
   # Lag ueber Indexierung bilden statt c(NA_real_, ...): bei einem logischen
   # ind_*_reserve (z. B. alle Reserven NA) bleibt so der Quelltyp wie im
   # Paket-ifelse() erhalten (logisches NA statt numerischem NA_real_).
   lag_idx <- c(NA_integer_, seq_len(n - 1L))
   entry_cl <- ind_cl_reserve[lag_idx]
   entry_an <- ind_an_reserve[lag_idx]
   if (length(first_year)) {
      entry_cl[first_year] <- 0
      entry_an[first_year] <- 0
   }
   d$Ind_cl_payment_cal <- ind_cl_payment
   d$Ind_an_payment_cal <- ind_an_payment
   d$Ind_payment_cal <- ind_cl_payment + ind_an_payment
   d$Ind_cl_reserve <- ind_cl_reserve
   d$Ind_an_reserve <- ind_an_reserve
   d$Ind_entry_cl_reserve <- entry_cl
   d$Ind_entry_an_reserve <- entry_an
   d$Ind_entry_reserve <- d$Ind_entry_cl_reserve + d$Ind_entry_an_reserve
   d$Ind_reserve <- ind_cl_reserve + ind_an_reserve
   grp <- match(d$Claim_id, d$Claim_id)
   cums <- .sicr_grouped_cumsum2(ind_cl_payment, ind_an_payment, grp)
   ind_cl_cum <- cums[[1L]]
   ind_an_cum <- cums[[2L]]
   d$Ind_cl_payment_cum <- ind_cl_cum
   d$Ind_an_payment_cum <- ind_an_cum
   d$Ind_payment_cum <- ind_cl_cum + ind_an_cum
   d$Ind_cl_incurred <- ind_cl_cum + ind_cl_reserve
   d$Ind_an_incurred <- ind_an_cum + ind_an_reserve
   d$Ind_incurred <- d$Ind_cl_incurred + d$Ind_an_incurred
   extras <- list()
   index_year <- attr(indices, "index_year", exact = TRUE)
   if (!is.null(index_year)) extras$index_year <- index_year
   .sicr_prep_finish(
      d, extras, verb = "add_indexed_columns",
      input_ord = .sicr_prep_core_order(extended_claims_data)
   )
}

sicr_filter_large_claims <- function(extended_claims_data, threshold,
                                      first_orig_year,
                                      expected_year_of_growing_large = 3) {
   fast <- NROW(extended_claims_data) >= 1L &&
      is.data.frame(extended_claims_data) &&
      identical(class(extended_claims_data), "data.frame") &&
      .sicr_prep_attrs_ok(extended_claims_data,
                          allowed_extra = "index_year") &&
      .sicr_prep_auto_rownames(extended_claims_data) &&
      !is.null(.sicr_prep_order(
         "filter_large_claims",
         .sicr_prep_core_order(extended_claims_data)
      )) &&
      !anyDuplicated(names(extended_claims_data)) &&
      all(c("Claim_id", "Origin_year", "Calendar_year",
            "Ind_incurred") %in% names(extended_claims_data)) &&
      !any(c("Large_since", "Dev_year_of_growing_large",
             "Dev_year_since_large") %in%
          names(extended_claims_data)) &&
      is.character(extended_claims_data$Claim_id) &&
      !anyNA(extended_claims_data$Claim_id) &&
      is.numeric(extended_claims_data$Origin_year) &&
      !anyNA(extended_claims_data$Origin_year) &&
      is.numeric(extended_claims_data$Calendar_year) &&
      !anyNA(extended_claims_data$Calendar_year) &&
      is.numeric(extended_claims_data$Ind_incurred) &&
      is.numeric(threshold) && length(threshold) == 1L &&
      !is.na(threshold) &&
      is.numeric(first_orig_year) && length(first_orig_year) == 1L &&
      !is.na(first_orig_year) &&
      is.numeric(expected_year_of_growing_large) &&
      length(expected_year_of_growing_large) == 1L &&
      !is.na(expected_year_of_growing_large)
   if (!fast) {
      return(sicr::filter_large_claims(
         extended_claims_data, threshold, first_orig_year,
         expected_year_of_growing_large
      ))
   }
   qual <- which(extended_claims_data$Ind_incurred > threshold)
   if (!length(qual)) {
      return(sicr::filter_large_claims(
         extended_claims_data, threshold, first_orig_year,
         expected_year_of_growing_large
      ))
   }
   qual_ids <- extended_claims_data$Claim_id[qual]
   qual_years <- extended_claims_data$Calendar_year[qual]
   large_ids <- unique(qual_ids)
   g <- match(qual_ids, large_ids)
   sp <- split(qual_years, factor(g, levels = seq_along(large_ids)))
   mins <- unname(vapply(sp, min, qual_years[1L]))
   row_g <- match(extended_claims_data$Claim_id, large_ids)
   keep <- !is.na(row_g)
   if (!any(keep)) {
      return(sicr::filter_large_claims(
         extended_claims_data, threshold, first_orig_year,
         expected_year_of_growing_large
      ))
   }
   d <- extended_claims_data[keep, , drop = FALSE]
   ls_val <- mins[row_g[keep]]
   d$Large_since <- ifelse(
      d$Origin_year < first_orig_year,
      d$Origin_year + expected_year_of_growing_large - 1,
      ls_val
   )
   d$Dev_year_of_growing_large <- d$Large_since - d$Origin_year + 1
   d$Dev_year_since_large <- d$Calendar_year - d$Large_since + 1
   ord <- order(d$Origin_year, d$Claim_id, d$Calendar_year,
                method = "radix")
   if (!identical(ord, seq_len(NROW(d)))) {
      d <- d[ord, , drop = FALSE]
   }
   extras <- .sicr_prep_preserve_extras(extended_claims_data)
   extras$threshold <- threshold
   .sicr_prep_finish(
      d, extras, verb = "filter_large_claims",
      input_ord = .sicr_prep_core_order(extended_claims_data)
   )
}

sicr_add_classes <- function(extended_claims_data, reserve_classes) {
   fast <- NROW(extended_claims_data) >= 1L &&
      is.data.frame(extended_claims_data) &&
      identical(class(extended_claims_data), "data.frame") &&
      .sicr_prep_attrs_ok(extended_claims_data,
                          allowed_extra = c("index_year", "threshold")) &&
      .sicr_prep_auto_rownames(extended_claims_data) &&
      !is.null(.sicr_prep_order(
         "add_classes", .sicr_prep_core_order(extended_claims_data)
      )) &&
      !anyDuplicated(names(extended_claims_data)) &&
      all(c("Ind_entry_cl_reserve", "Ind_cl_reserve") %in%
          names(extended_claims_data)) &&
      !any(c("Entry_reserve_class", "Exit_reserve_class") %in%
          names(extended_claims_data)) &&
      is.numeric(extended_claims_data$Ind_entry_cl_reserve) &&
      is.numeric(extended_claims_data$Ind_cl_reserve) &&
      is.numeric(reserve_classes) &&
      !anyNA(reserve_classes) &&
      !is.unsorted(reserve_classes)
   if (!fast) {
      return(sicr::add_classes(extended_claims_data, reserve_classes))
   }
   d <- extended_claims_data
   d$Entry_reserve_class <- findInterval(d$Ind_entry_cl_reserve,
                                         reserve_classes)
   d$Exit_reserve_class <- findInterval(d$Ind_cl_reserve, reserve_classes)
   extras <- .sicr_prep_preserve_extras(extended_claims_data)
   extras$reserve_classes <- reserve_classes
   .sicr_prep_finish(
      d, extras, verb = "add_classes",
      input_ord = .sicr_prep_core_order(extended_claims_data)
   )
}

sicr_attach_future_annuities <- function(extended_claims_data,
                                         pool_of_annuities = NULL) {
   if (NROW(extended_claims_data) < 1L) {
      return(sicr::attach_future_annuities(
         extended_claims_data, pool_of_annuities
      ))
   }
   if (is.null(pool_of_annuities) || NROW(pool_of_annuities) < 1L) {
      return(sicr::attach_future_annuities(
         extended_claims_data, pool_of_annuities
      ))
   }
   fast <- is.data.frame(extended_claims_data) &&
      identical(class(extended_claims_data), "data.frame") &&
      .sicr_prep_attrs_ok(
         extended_claims_data,
         allowed_extra = c("index_year", "threshold", "reserve_classes")
      ) &&
      .sicr_prep_auto_rownames(extended_claims_data) &&
      !is.null(.sicr_prep_order(
         "attach_future_annuities",
         .sicr_prep_core_order(extended_claims_data)
      )) &&
      !anyDuplicated(names(extended_claims_data)) &&
      all(c("Claim_id", "Calendar_year") %in%
          names(extended_claims_data)) &&
      !any(grepl("^New_annuity_", names(extended_claims_data))) &&
      is.character(extended_claims_data$Claim_id) &&
      !anyNA(extended_claims_data$Claim_id) &&
      is.numeric(extended_claims_data$Calendar_year) &&
      !anyNA(extended_claims_data$Calendar_year) &&
      is.data.frame(pool_of_annuities) &&
      identical(class(pool_of_annuities), "data.frame") &&
      .sicr_prep_attrs_ok(pool_of_annuities) &&
      .sicr_prep_auto_rownames(pool_of_annuities) &&
      !is.null(.sicr_prep_order(
         "attach_pool_of_annuities",
         .sicr_prep_core_order(pool_of_annuities)
      )) &&
      !anyDuplicated(names(pool_of_annuities)) &&
      all(c("Claim_id", "Entering_year") %in%
          names(pool_of_annuities)) &&
      !any(grepl("^New_annuity_", names(pool_of_annuities))) &&
      !("new_annuity_number" %in% names(pool_of_annuities)) &&
      is.character(pool_of_annuities$Claim_id) &&
      !anyNA(pool_of_annuities$Claim_id) &&
      is.numeric(pool_of_annuities$Entering_year) &&
      !anyNA(pool_of_annuities$Entering_year)
   if (!fast) {
      return(sicr::attach_future_annuities(
         extended_claims_data, pool_of_annuities
      ))
   }
   pool <- pool_of_annuities
   np <- NROW(pool)
   ids <- pool$Claim_id
   years <- pool$Entering_year
   idu <- unique(ids)
   yru <- unique(years)
   if (as.numeric(length(idu)) * as.numeric(length(yru)) > 2^52) {
      return(sicr::attach_future_annuities(
         extended_claims_data, pool_of_annuities
      ))
   }
   key <- as.numeric(match(ids, idu) - 1L) * length(yru) +
      match(years, yru)
   first_key <- !duplicated(key)
   n_groups <- sum(first_key)
   grp <- match(key, key[first_key])
   rows_by_g <- split(seq_len(np),
                      factor(grp, levels = seq_len(n_groups)))
   seqnum <- integer(np)
   for (g in seq_len(n_groups)) {
      rows <- rows_by_g[[g]]
      seqnum[rows] <- seq_along(rows)
   }
   if (max(seqnum) > 5L) {
      warning(paste0(
         "pool_of_annuities contains claims with more than five new ",
         "annuities in one calendar year.\n",
         "              Only the first five of them are used, see details ",
         "of attach_future_annuities function."
      ))
   }
   first_idx <- which(first_key)
   ord_g <- order(ids[first_idx], years[first_idx], method = "radix")
   out_first <- first_idx[ord_g]
   out_ids <- ids[out_first]
   out_years <- years[out_first]
   out_grp <- grp[out_first]
   pos <- match(grp, out_grp)
   new_cols <- vector("list", 5L)
   for (i in 1:5) {
      vals <- integer(n_groups)
      rows_i <- which(seqnum == i)
      if (length(rows_i)) {
         vals[pos[rows_i]] <- as.integer(rows_i)
      }
      new_cols[[i]] <- vals
   }
   pool_out <- data.frame(
      Claim_id = out_ids,
      Entering_year = out_years,
      New_annuity_1 = new_cols[[1L]],
      New_annuity_2 = new_cols[[2L]],
      New_annuity_3 = new_cols[[3L]],
      New_annuity_4 = new_cols[[4L]],
      New_annuity_5 = new_cols[[5L]],
      stringsAsFactors = FALSE,
      check.names = FALSE
   )
   pool_out <- .sicr_prep_finish(
      pool_out, verb = "attach_pool_of_annuities",
      input_ord = .sicr_prep_core_order(pool_of_annuities)
   )
   ext <- extended_claims_data
   out_claims <- unique(out_ids)
   out_year_levels <- unique(out_years)
   yr_span <- length(out_year_levels)
   if (as.numeric(length(out_claims)) * as.numeric(yr_span) > 2^52) {
      return(sicr::attach_future_annuities(
         extended_claims_data, pool_of_annuities
      ))
   }
   out_key <- as.numeric(match(out_ids, out_claims) - 1L) * yr_span +
      match(out_years, out_year_levels)
   ext_key <- as.numeric(match(ext$Claim_id, out_claims) - 1L) * yr_span +
      match(ext$Calendar_year, out_year_levels)
   m <- match(ext_key, out_key)
   for (i in 1:5) {
      col <- as.numeric(pool_out[[paste0("New_annuity_", i)]][m])
      col[is.na(col)] <- 0
      ext[[paste0("New_annuity_", i)]] <- col
   }
   extras <- .sicr_prep_preserve_extras(extended_claims_data)
   extras$pool_of_annuities <- pool_out
   .sicr_prep_finish(
      ext, extras, verb = "attach_future_annuities",
      input_ord = .sicr_prep_core_order(extended_claims_data)
   )
}

# Lokale prepare_data()-Kopie mit memoisierten Eingabepruefungen,
# schnellem add_missing_years() und Base-R-Fassungen der uebrigen
# prepare_data()-Schritte; Verhalten und Rueckgabe entsprechen
# sicr::prepare_data() (gleicher Funktionskoerper, nur
# claims_data_ok/indices_ok/pool_of_annuities_ok aufgeloest ueber die
# memoisierten Wrapper und die uebrigen Schritte ueber die lokalen Wrapper).
.sicr_prepare_data_clone <- function() {
   if (exists("prepare_data_impl", envir = .sicr_memo_cache,
              inherits = FALSE)) {
      return(get("prepare_data_impl", envir = .sicr_memo_cache,
                 inherits = FALSE))
   }
   fn <- sicr::prepare_data
   env <- new.env(parent = environment(fn))
   env$claims_data_ok <- sicr_memo_claims_data_ok
   env$indices_ok <- sicr_memo_indices_ok
   env$pool_of_annuities_ok <- sicr_memo_pool_of_annuities_ok
   env$reduce_data <- sicr_reduce_data
   env$add_missing_years <- sicr_add_missing_years
   env$add_columns <- sicr_add_columns
   env$add_indexed_columns <- sicr_add_indexed_columns
   env$filter_large_claims <- sicr_filter_large_claims
   env$add_classes <- sicr_add_classes
   env$attach_future_annuities <- sicr_attach_future_annuities
   environment(fn) <- env
   assign("prepare_data_impl", fn, envir = .sicr_memo_cache)
   fn
}

sicr_prepare_data <- function(claims_data, indices, threshold,
                              first_orig_year, last_orig_year,
                              expected_year_of_growing_large = 3,
                              reserve_classes, pool_of_annuities = NULL) {
   .sicr_prepare_data_clone()(
      claims_data = claims_data,
      indices = indices,
      threshold = threshold,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      expected_year_of_growing_large = expected_year_of_growing_large,
      reserve_classes = reserve_classes,
      pool_of_annuities = pool_of_annuities
   )
}

# Effizienzpfade im Methoden-Layer (Issue #55, Schritt 6: C-V02/D-V01).
#
# Die Paketfunktionen sicr::ibnr_transform2dataframe() und
# sicr::generate_annuity_payments() werden fuer die Methode lokal nachgebaut,
# ohne Paket-Namespace oder Quelltext von sicr 1.1.1 zu veraendern. Die
# Nachbauten liefern fuer gueltige Eingaben identische Ergebnisse (gleiche
# Spalten, Typen, Reihenfolge, Namen und Attribute) und sind nur auf den
# Hotspot-Pfaden schneller: C-V02 ersetzt die dplyr/tidyr-Kette durch
# expand.grid()/rep() in base-R, D-V01 baut die Rentenzahlungsmatrix ohne
# Zeilenschleife auf. Fuer ungewoehnliche oder ungueltige Eingaben (fehlende
# Spalten, NA/Werte ausserhalb des gueltigen Bereichs, negative cut_first)
# greifen die Nachbauten auf die Paketfunktion zurueck.

.sicr_ibnr_orders <- new.env(parent = emptyenv())

# Die Attributreihenfolge von sicr::ibnr_transform2dataframe() haengt von der
# Laufzeit (R/vctrs) ab: R 4.6/vctrs 0.7.3 und vctrs 0.6.5 liefern
# names,row.names,class, vctrs 0.7.4 auf R 4.3 dagegen row.names,names,class.
# Sie wird einmal an einer gueltigen 1-Zeilen-Probe des Paketverbs gemessen
# und gecacht; schlaegt die Probe fehl, greift der Paket-Fallback.
.sicr_ibnr_df_attr_order <- function() {
   key <- "transform2dataframe"
   if (exists(key, envir = .sicr_ibnr_orders, inherits = FALSE)) {
      return(get(key, envir = .sicr_ibnr_orders, inherits = FALSE))
   }
   probe <- matrix(1, nrow = 1L, ncol = 1L,
                   dimnames = list("2000", "1"))
   out <- tryCatch(
      sicr::ibnr_transform2dataframe(probe),
      error = function(e) NULL
   )
   ord <- if (is.data.frame(out)) names(attributes(out)) else NULL
   if (is.null(ord) || length(ord) != 3L || anyDuplicated(ord) ||
       !setequal(ord, c("names", "row.names", "class"))) {
      return(NULL)
   }
   assign(key, ord, envir = .sicr_ibnr_orders)
   ord
}

sicr_ibnr_transform2dataframe <- function(expected_rounded_ibnr_numbers) {
   if (!is.matrix(expected_rounded_ibnr_numbers) ||
       !is.numeric(expected_rounded_ibnr_numbers) ||
       is.null(rownames(expected_rounded_ibnr_numbers)) ||
       is.null(colnames(expected_rounded_ibnr_numbers)) ||
       anyNA(expected_rounded_ibnr_numbers) ||
       any(!is.finite(expected_rounded_ibnr_numbers)) ||
       any(expected_rounded_ibnr_numbers < 0) ||
       any(expected_rounded_ibnr_numbers >
           .Machine$integer.max) ||
       any(expected_rounded_ibnr_numbers !=
           floor(expected_rounded_ibnr_numbers))) {
      return(sicr::ibnr_transform2dataframe(expected_rounded_ibnr_numbers))
   }
   origin_years <- suppressWarnings(as.integer(rownames(
      expected_rounded_ibnr_numbers
   )))
   dev_years <- suppressWarnings(as.integer(colnames(
      expected_rounded_ibnr_numbers
   )))
   if (anyNA(origin_years) || anyNA(dev_years)) {
      return(sicr::ibnr_transform2dataframe(expected_rounded_ibnr_numbers))
   }
   last_orig_year <- max(origin_years)

   # Reihenfolge wie as.vector(matrix): Origin_year laeuft am schnellsten.
   grid <- expand.grid(
      Origin_year = origin_years,
      Dev_year_of_growing_large = dev_years,
      KEEP.OUT.ATTRS = FALSE,
      stringsAsFactors = FALSE
   )
   numbers <- as.vector(expected_rounded_ibnr_numbers)
   grid <- grid[rep(seq_len(NROW(grid)), numbers), , drop = FALSE]
   grid$Dev_year_since_large <- last_orig_year - grid$Origin_year -
      grid$Dev_year_of_growing_large + 2
   grid <- grid[order(-grid$Origin_year,
                      grid$Dev_year_of_growing_large), , drop = FALSE]
   rownames(grid) <- NULL
   ord <- .sicr_ibnr_df_attr_order()
   if (is.null(ord)) {
      return(sicr::ibnr_transform2dataframe(expected_rounded_ibnr_numbers))
   }
   grid <- .sicr_prep_reorder_core(grid, ord)
   rownames(grid) <- NULL
   grid
}

# Leichte IBNR-Helfer aus aktuar3 PR #7 (Issue #63, Schritt 9):
# get_additive_ibnr_model(), round_expected_ibnr_numbers() und
# generate_ibnr_pools() sind fuer regulaere Daten lokal nachgebaut und liefern
# bitgleiche Ergebnisse inklusive Spalten-/Listentypen; bei NA/Inf,
# nichtganzzahligen oder ausserhalb des Entwicklungsjahres liegenden Werten,
# ungewoehnlichen Jahren oder fehlenden Spalten greifen die Wrapper auf die
# unveraenderten Paketfunktionen zurueck. Die bestehende Rundungsreihenfolge
# (nur Nichtnull-Eintraege je Zeile, gleicher kumulierter Rest) bleibt exakt.

sicr_get_additive_ibnr_model <- function(large_claims_list,
                                         first_orig_year,
                                         last_orig_year,
                                         exposure,
                                         years_for_ibnr_pools) {
   fallback <- function() {
      sicr::get_additive_ibnr_model(
         large_claims_list = large_claims_list,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year,
         exposure = exposure,
         years_for_ibnr_pools = years_for_ibnr_pools
      )
   }
   if (!is.data.frame(large_claims_list) || !is.data.frame(exposure) ||
       !all(c("Large_since", "Dev_year_of_growing_large") %in%
            names(large_claims_list)) ||
       !all(c("Origin_year", "Exposure") %in% names(exposure)) ||
       !is.numeric(exposure$Exposure) ||
       !is.numeric(first_orig_year) || length(first_orig_year) != 1L ||
       is.na(first_orig_year) || !is.finite(first_orig_year) ||
       first_orig_year != floor(first_orig_year) ||
       !is.numeric(last_orig_year) || length(last_orig_year) != 1L ||
       is.na(last_orig_year) || !is.finite(last_orig_year) ||
       last_orig_year != floor(last_orig_year) ||
       last_orig_year < first_orig_year) {
      return(fallback())
   }
   orig_years <- first_orig_year:last_orig_year
   max_dev_year <- max(1, NROW(orig_years) - 1)
   dev_years <- 1:max_dev_year
   vexposure <- exposure$Exposure[match(orig_years, exposure$Origin_year)]
   mask <- large_claims_list$Large_since %in% years_for_ibnr_pools
   dev_values <- large_claims_list$Dev_year_of_growing_large[mask]
   if (!is.numeric(dev_values) || anyNA(dev_values) ||
       any(!is.finite(dev_values)) ||
       any(dev_values != floor(dev_values)) ||
       any(dev_values < 1 | dev_values > max_dev_year)) {
      return(fallback())
   }
   ibnr_numbers <- tabulate(as.integer(dev_values), nbins = max_dev_year)
   sum_of_exposures <- integer(max_dev_year)
   sum_of_exposures[dev_years] <- unlist(lapply(dev_years, function(dev_year) {
      sum(vexposure[(orig_years + dev_year - 1) %in% years_for_ibnr_pools])
   }))
   additive_factors <- ibnr_numbers / sum_of_exposures
   data.frame(Dev_year = dev_years,
              Ibnr_numbers = ibnr_numbers,
              Sum_of_exposures = sum_of_exposures,
              Factor = additive_factors)
}

sicr_round_expected_ibnr_numbers <- function(expected_ibnr_numbers) {
   if (!is.matrix(expected_ibnr_numbers) ||
       !is.numeric(expected_ibnr_numbers) ||
       nrow(expected_ibnr_numbers) < 1L ||
       ncol(expected_ibnr_numbers) < 1L ||
       anyNA(expected_ibnr_numbers) ||
       any(!is.finite(expected_ibnr_numbers))) {
      return(sicr::round_expected_ibnr_numbers(expected_ibnr_numbers))
   }
   rounded_expected_ibnr_numbers <- expected_ibnr_numbers
   for (i in seq_len(nrow(rounded_expected_ibnr_numbers))) {
      row_values <- expected_ibnr_numbers[i, ]
      remainders <- 0
      for (j in which(row_values != 0)) {
         total <- row_values[j] + remainders
         rounded_value <- round(total, 0)
         rounded_expected_ibnr_numbers[i, j] <- rounded_value
         remainders <- total - rounded_value
      }
   }
   rounded_expected_ibnr_numbers
}

sicr_generate_ibnr_pools <- function(large_claims_list,
                                     first_orig_year,
                                     last_orig_year,
                                     years_for_ibnr_pools) {
   fallback <- function() {
      sicr::generate_ibnr_pools(
         large_claims_list = large_claims_list,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year,
         years_for_ibnr_pools = years_for_ibnr_pools
      )
   }
   if (!is.data.frame(large_claims_list) ||
       !all(c("Large_since", "Dev_year_of_growing_large") %in%
            names(large_claims_list)) ||
       !is.numeric(first_orig_year) || length(first_orig_year) != 1L ||
       is.na(first_orig_year) || !is.finite(first_orig_year) ||
       first_orig_year != floor(first_orig_year) ||
       !is.numeric(last_orig_year) || length(last_orig_year) != 1L ||
       is.na(last_orig_year) || !is.finite(last_orig_year) ||
       last_orig_year != floor(last_orig_year)) {
      return(fallback())
   }
   if (last_orig_year <= first_orig_year) return(list())
   number_of_dev_years <- last_orig_year - first_orig_year
   dev_values <- large_claims_list$Dev_year_of_growing_large
   if (!is.numeric(dev_values)) return(fallback())
   target_levels <- seq_len(number_of_dev_years) + 1L
   selected <- which(
      large_claims_list$Large_since %in% years_for_ibnr_pools &
         dev_values %in% target_levels
   )
   groups <- factor(dev_values[selected], levels = target_levels)
   grouped_pools <- unname(split(selected, groups))
   ibnr_pools <- list()
   for (dev_year in seq_len(number_of_dev_years)) {
      ibnr_pools[[dev_year]] <- grouped_pools[[dev_year]]
   }
   ibnr_pools
}

# Vektorisierte generate_xl_indices_per_claim() aus aktuar3 PR #8 (Issue #63,
# Schritt 9): je Base_year/Indexklausel wird die cumprod-Reihe einmal gebildet
# und je eindeutiger Kombination aus Typ/Base_year/Margin eine Zeile in die
# Matrix geschrieben; Reihenfolge, Dimnames, NA-Faelle, Fehlermeldungen und
# Warnungen entsprechen sicr 1.1.1. Bei doppelten/fehlenden Reinsurance-Zeilen,
# Faktoren, ungewoehnlichen Typen, nichtnumerischen Indizes oder nicht
# abgedeckten Jahren greift der Wrapper auf sicr::generate_xl_indices_per_claim()
# als exakte Referenz zurueck.

sicr_generate_xl_indices_per_claim <- function(claims_list,
                                               reinsurance,
                                               indices,
                                               first_orig_year,
                                               last_orig_year) {
   orig_reinsurance <- reinsurance
   fallback <- function() {
      sicr::generate_xl_indices_per_claim(
         claims_list = claims_list,
         reinsurance = orig_reinsurance,
         indices = indices,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year
      )
   }
   if (!is.data.frame(claims_list) || !is.data.frame(reinsurance) ||
       !is.data.frame(indices) ||
       !all(c("Origin_year", "Claim_id") %in% names(claims_list)) ||
       !all(c("Origin_year", "Base_year", "Margin_type", "Margin") %in%
            names(reinsurance)) ||
       !all(c("Calendar_year", "Index_re") %in% names(indices)) ||
       !is.numeric(first_orig_year) || length(first_orig_year) != 1L ||
       is.na(first_orig_year) || !is.finite(first_orig_year) ||
       first_orig_year != floor(first_orig_year) ||
       !is.numeric(last_orig_year) || length(last_orig_year) != 1L ||
       is.na(last_orig_year) || !is.finite(last_orig_year) ||
       last_orig_year != floor(last_orig_year)) {
      return(fallback())
   }
   number_of_rows <- last_orig_year - first_orig_year + 1
   number_of_calendar_years <- NROW(indices)
   if (number_of_rows < 1L || number_of_calendar_years < 1L) {
      return(fallback())
   }
   if (!is.numeric(reinsurance$Origin_year) ||
       anyNA(reinsurance$Origin_year)) {
      return(fallback())
   }
   reinsurance <- reinsurance[reinsurance$Origin_year <= last_orig_year, ]
   origin_years <- first_orig_year + seq_len(number_of_rows) - 1L
   matched <- match(reinsurance$Origin_year, origin_years)
   relevant <- which(!is.na(matched))
   if (anyDuplicated(matched[relevant])) return(fallback())
   row_matches <- match(origin_years, reinsurance$Origin_year)
   if (anyNA(row_matches)) return(fallback())

   base_year <- reinsurance$Base_year[row_matches]
   margin_type_raw <- reinsurance$Margin_type[row_matches]
   margin_raw <- reinsurance$Margin[row_matches]
   if (!is.numeric(base_year) || anyNA(base_year) ||
       any(!is.finite(base_year)) || any(base_year != floor(base_year)) ||
       any(base_year < 0) ||
       !is.character(margin_type_raw) || anyNA(margin_type_raw) ||
       !is.numeric(margin_raw) || anyNA(margin_raw) ||
       any(!is.finite(margin_raw))) {
      return(fallback())
   }
   if (!all(margin_type_raw %in% c("FIC", "APK", "SIC", "none"))) {
      return(fallback())
   }
   calendar_years <- indices$Calendar_year
   index_re <- indices$Index_re
   if (!is.numeric(calendar_years) || anyNA(calendar_years) ||
       any(!is.finite(calendar_years)) ||
       !is.numeric(index_re) || anyNA(index_re) ||
       any(!is.finite(index_re))) {
      return(fallback())
   }

   effective_type <- margin_type_raw
   effective_margin <- margin_raw
   fic_rows <- margin_type_raw == "FIC"
   effective_type[fic_rows] <- "APK"
   effective_margin[fic_rows] <- 0

   flat <- base_year == 0 | effective_type == "none"
   nonflat_rows <- which(!flat)
   unique_years <- unique(base_year[nonflat_rows])
   cum_indices_by_year <- vector("list", length(unique_years))
   if (length(unique_years) > 0L) {
      for (i in seq_along(unique_years)) {
         current_year <- unique_years[i]
         year_positions <- which(calendar_years == current_year)
         if (length(year_positions) != 1L) return(fallback())
         start_position <- year_positions[1L]
         prefix_length <- current_year - calendar_years[1L]
         if (!is.finite(prefix_length) || prefix_length < 0 ||
             prefix_length != floor(prefix_length) ||
             prefix_length != start_position - 1L) {
            return(fallback())
         }
         cum_indices_by_year[[i]] <-
            cumprod((1 + index_re)[start_position:NROW(indices)])
      }
   }

   xl_indices_matrix <- matrix(1,
                               nrow = number_of_rows,
                               ncol = number_of_calendar_years)
   if (length(nonflat_rows) > 0L) {
      combo_key <- paste(
         effective_type[nonflat_rows],
         base_year[nonflat_rows],
         sprintf("%a", effective_margin[nonflat_rows]),
         sep = "\r"
      )
      is_new <- !duplicated(combo_key)
      combo_starts <- which(is_new)
      combo_id <- match(combo_key, combo_key[combo_starts])
      for (k in seq_along(combo_starts)) {
         probe_row <- nonflat_rows[combo_starts[k]]
         current_year <- base_year[probe_row]
         cum_indices <-
            cum_indices_by_year[[match(current_year, unique_years)]]
         margin <- effective_margin[probe_row]
         prefix <- rep(1, current_year - calendar_years[1L])
         if (effective_type[probe_row] == "APK") {
            pattern <- c(prefix,
                         ifelse(cum_indices >= (1 + margin),
                                cum_indices,
                                1))
         } else {
            pattern <- c(prefix,
                         ifelse(cum_indices >= (1 + margin),
                                cum_indices / (1 + margin),
                                1))
         }
         target_rows <- nonflat_rows[combo_id == k]
         xl_indices_matrix[target_rows, ] <-
            matrix(pattern,
                   nrow = length(target_rows),
                   ncol = number_of_calendar_years,
                   byrow = TRUE)
      }
   }

   rownames(xl_indices_matrix) <- first_orig_year:last_orig_year
   colnames(xl_indices_matrix) <- indices$Calendar_year
   xl_indices_per_claim <- xl_indices_matrix[c(as.character(claims_list$Origin_year)),
                                             colnames(xl_indices_matrix) >= first_orig_year,
                                             drop = FALSE]
   rownames(xl_indices_per_claim) <- claims_list$Claim_id
   xl_indices_per_claim
}

sicr_prepare_ibnr <- function(large_claims_list,
                              first_orig_year,
                              last_orig_year,
                              exposure = NULL,
                              years_for_ibnr_pools = NULL) {
   if (is.null(exposure)) {
      exposure <- data.frame(
         Origin_year = first_orig_year:last_orig_year,
         Exposure = 1
      )
   }
   if (is.null(years_for_ibnr_pools)) {
      years_for_ibnr_pools <- first_orig_year:last_orig_year
   }
   .sicr_memo_get(
      "prepare_ibnr",
      list(large_claims_list, first_orig_year, last_orig_year, exposure,
           years_for_ibnr_pools),
      function() {
         additive_model <- sicr_get_additive_ibnr_model(
            large_claims_list, first_orig_year, last_orig_year, exposure,
            years_for_ibnr_pools
         )
         expected <- sicr::get_expected_ibnr_numbers(additive_model, exposure)
         rounded <- sicr_round_expected_ibnr_numbers(expected)
         df <- sicr_ibnr_transform2dataframe(rounded)
         pools <- sicr_generate_ibnr_pools(
            large_claims_list, first_orig_year, last_orig_year,
            years_for_ibnr_pools
         )
         list(df, pools)
      }
   )
}

sicr_generate_annuity_payments <- function(annuities,
                                           last_orig_year,
                                           indices = NULL,
                                           future_annuities = FALSE) {
   if (NROW(annuities) < 1) {
      return(NULL)
   }
   required <- c("Annuity_start", "Entering_year", "Annuity_end",
                 "Calendar_year", "Annual_payment", "Dynamic")
   if (!is.data.frame(annuities) || !all(required %in% names(annuities))) {
      return(sicr::generate_annuity_payments(
         annuities = annuities, last_orig_year = last_orig_year,
         indices = indices, future_annuities = future_annuities
      ))
   }
   leading_zeros <- pmax(0, annuities$Annuity_start -
      annuities$Entering_year)
   lasting <- ifelse(annuities$Annuity_end == 0, 130,
                     annuities$Annuity_end - annuities$Annuity_start)
   cut_first <- annuities$Calendar_year - annuities$Entering_year + 1
   if (future_annuities) {
      cut_first <- cut_first - 1
   }
   if (any(!is.finite(leading_zeros)) || any(!is.finite(lasting)) ||
       any(!is.finite(cut_first)) || any(cut_first < 0) ||
       any(lasting < 0) ||
       any(!is.finite(annuities$Annual_payment)) ||
       any(!is.finite(annuities$Dynamic))) {
      return(sicr::generate_annuity_payments(
         annuities = annuities, last_orig_year = last_orig_year,
         indices = indices, future_annuities = future_annuities
      ))
   }
   if (any(annuities$Calendar_year != last_orig_year)) {
      indexed_payment_per_year <- sicr::apply_index(
         payments = annuities$Annual_payment,
         original_cal_years = annuities$Calendar_year,
         new_cal_years = last_orig_year,
         indices = indices
      )
   } else {
      indexed_payment_per_year <- annuities$Annual_payment
   }
   exponents <- outer(cut_first - leading_zeros, 0:129, "+")
   valid <- exponents >= 0 & exponents <= lasting
   # pmax(..., 0) verhindert 0^negative_Exponent fuer ungueltige Zellen.
   powers <- (1 + annuities$Dynamic)^pmax(exponents, 0)
   valid * indexed_payment_per_year * powers
}

# Kernschleifen-Optimierungen (Issue #55, Schritt 5; Issue #63, Schritt 4).
#
# Die Paketfunktionen sicr::xl_cashflow() und sicr:::get_matrix_info() sowie
# die inneren Helfer sample_ibnr()/sample_next_year() werden fuer die lokale
# sicr()-Kopie nur im Methoden-Layer beschleunigt; Paket-Namespace und
# Quelltext von sicr 1.1.1 bleiben unveraendert. Die Optimierungen veraendern
# weder RNG-Reihenfolge noch Rechenreihenfolge: xl_cashflow() arbeitet nur auf
# den Zeilen mit nichtverschwindenden Zukunftszahlungen und schneidet
# abschliessende Nullspalten ab (beide lassen das Ergebnis exakt null),
# get_matrix_info() nutzt vorberechnete, exakt gleiche Lookup-Tabellen, und
# sample_ibnr() ersetzt Vectorize() durch direkte Matrixzuweisung bei
# unveraenderter Zufallsziehung.
#
# Schritt 4 schaerft diese Helfer weiter: xl_cashflow() findet aktive Zeilen
# und die letzte relevante Zukunftsspalte in einem Durchgang ueber die
# Nichtnull-Indizes, fuehrt die zeilenweisen Kumulationen ohne die
# Kopierschleife von sicr:::inc2cum() aus (gleiche cumsum()-Reihenfolge) und
# transformiert nur die Spalten, aus denen die Zukunftswerte per Differenz
# entstehen. sample_next_year() verwendet schnelle Bereichspruefungen,
# Integer-Zeilentabellen und einen gecachten Standard-Tail-Faktor je
# Entwicklungsjahr (benutzerdefinierte tail_factor-Overrides bleiben auf dem
# bisherigen dynamischen Pfad). sample_ibnr() cached die von ibnr_list
# abgeleiteten Metadaten (mit Invalidierung, da M6 die IBNR-Liste je
# Realisation wechselt), nutzt eine direkte Kalenderjahr-Faktortabelle bei
# regulaeren indices und vektorisiert das Nullsetzen der fuehrenden Spalten.
#
# Schritt 6 (Issue #63, aktuar3-Audit P1.6/P1.3/P1.2): die lokale
# sicr_batch()-Kopie fuehrt die Realisation ueber 2D-Matrizen statt ueber
# 12-Ebenen-Zustands-/Ausgabearrays, bildet die Bruttosumme direkt als
# lokale 2D-Matrix und akkumuliert Metadaten nur bei detailed_export; die
# Ausgabe wird weiterhin nur in den zurueckgegebenen Ebenen (7/15)
# allokiert. sample_ibnr() verwendet lineare Nichtnull-Indizes und gecachte
# Leading-Zero-/Spaltenmasken mit unveraenderter Zufallsziehungsreihenfolge;
# der Transition-Faktor des Jahresblocks wird einmal vorab berechnet.

.sicr_kern_inc2cum_fast <- function(m) {
   nr <- nrow(m)
   nc <- ncol(m)
   out <- matrix(0, nrow = nr, ncol = nc)
   if (is.integer(m) || is.logical(m)) {
      storage.mode(out) <- "integer"
   } else if (is.complex(m)) {
      storage.mode(out) <- "complex"
   }
   if (!is.null(dimnames(m))) dimnames(out) <- dimnames(m)
   for (i in seq_len(nr)) {
      out[i, ] <- cumsum(m[i, ])
   }
   out
}

# XL-Umbau (Issue #63, Schritt 7, nach aktuar3 PR #6): Die XL-Rechnung trennt
# die ueber die Realisationen eines Aufrufs konstante Historie von den
# Zukunftszahlungen. .xl_prepare_state() bereitet Index-/XL-Historie,
# Prioritaet/Limit/Quotenfaktor und den Anschluss am Historienende einmal je
# Aufruf vor; .xl_cashflow_internal() laesst Zeilen mit verschwindenden
# Zukunftszahlungen und abschliessende Nullspalten aus, kuerzt die Zukunft auf
# die letzte nichtverschwindende Spalte und reproduziert fuer "future",
# "history" und "total" exakt Werte und Dimnames (inklusive NULL-Spaltennamen)
# der Paketimplementierung. Randfaelle (NA/nicht-finite Werte, ungueltige oder
# nicht-positive Indizes, fehlender Origin-Jahres-Match, leere History,
# ungueltiges output, abweichende Formen) laufen ueber
# .xl_cashflow_reference() mit unveraenderter Paket-Semantik. .xl_cashflow_reference() ist die unveraenderte
# Referenzrechnung; sie bleibt auch der Rueckfall fuer eigene inc2cum/cum2inc-
# Hooks. Paket-Namespace und Quelltext von sicr 1.1.1 bleiben unberuehrt.

.xl_cashflow_reference <- function(future_payments,
                                   claims_list,
                                   history,
                                   reinsurance,
                                   xl_indices_per_claim,
                                   output,
                                   inc2cum_fun = NULL,
                                   cum2inc_fun = NULL) {
   if (is.null(inc2cum_fun)) {
      inc2cum_fun <- get("inc2cum", envir = asNamespace("sicr"),
                         inherits = FALSE)
   }
   if (is.null(cum2inc_fun)) {
      cum2inc_fun <- get("cum2inc", envir = asNamespace("sicr"),
                         inherits = FALSE)
   }
   # Expand history by sampled future payments
   expanded_history <- cbind(history, future_payments)

   # cumulate expanded_history and minimize to 0, because a negative sum would lead to an error
   cum_gross_cashflow <- pmax(inc2cum_fun(expanded_history), 0)

   # same operation on indexed expanded history
   indexed_cum_gross_cashflow <- pmax(
      inc2cum_fun(expanded_history / xl_indices_per_claim), 0
   )

   # further operations are only applied to elements > 0
   idx <- which(cum_gross_cashflow > 0)

   # Calculate adjustment factor for priority and retention
   adj_factor <- rep(1, nrow(expanded_history) * ncol(expanded_history))
   adj_factor[idx] <- cum_gross_cashflow[idx] / indexed_cum_gross_cashflow[idx]

   # look up row index of the origin years in dataframe reinsurance
   origin_years <- match(claims_list$Origin_year, reinsurance$Origin_year)

   # Calculate indexed priority and limit
   ind_prio <- reinsurance$Priority[origin_years] * adj_factor
   ind_limit <- reinsurance$Limit[origin_years] * adj_factor

   # apply quota share to get basis for xl
   cum_gross_cashflow_after_quota <- cum_gross_cashflow *
      (1 - reinsurance$Quota_share[origin_years])

   # Calculate xl
   xl <- cum2inc_fun(pmax(pmin(cum_gross_cashflow_after_quota - ind_prio,
                               ind_limit),
                          0))

   if (!output %in% c("future", "history", "total")) {
      output == "future"
      warning("Parameter 'output' not valid and set to 'future'")
   }

   if (output == "future") {
      # Reduce output to future calendar years
      return(xl[, (ncol(history) + 1):ncol(expanded_history), drop = FALSE])
   }

   if (output == "history") {
      # Reduce output to expired calendar years
      return(xl[, 1:ncol(history), drop = FALSE])
   } else {
      return(xl)
   }
}


.xl_prepare_state <- function(history,
                              claims_list,
                              reinsurance,
                              xl_indices_per_claim,
                              need_history = TRUE) {
   if (!is.matrix(history) || !is.double(history) ||
       nrow(history) < 1L || ncol(history) < 1L) {
      return(NULL)
   }
   if (!is.matrix(xl_indices_per_claim) || !is.double(xl_indices_per_claim) ||
       ncol(xl_indices_per_claim) < ncol(history) ||
       nrow(xl_indices_per_claim) != nrow(history)) {
      return(NULL)
   }
   hist_lo <- min(history)
   hist_hi <- max(history)
   if (!is.finite(hist_lo) || !is.finite(hist_hi)) {
      return(NULL)
   }
   if (!is.list(claims_list) || is.null(claims_list$Origin_year) ||
       length(claims_list$Origin_year) != nrow(history)) {
      return(NULL)
   }
   if (is.null(reinsurance) || !is.list(reinsurance) ||
       is.null(reinsurance$Origin_year) || is.null(reinsurance$Priority) ||
       is.null(reinsurance$Limit) || is.null(reinsurance$Quota_share)) {
      return(NULL)
   }
   idx_lo <- min(xl_indices_per_claim)
   idx_hi <- max(xl_indices_per_claim)
   if (!is.finite(idx_lo) || !is.finite(idx_hi) || idx_lo <= 0) {
      return(NULL)
   }

   origin_years <- match(claims_list$Origin_year, reinsurance$Origin_year)
   if (anyNA(origin_years)) {
      return(NULL)
   }
   priority <- reinsurance$Priority[origin_years]
   limit <- reinsurance$Limit[origin_years]
   quota_share <- reinsurance$Quota_share[origin_years]
   if (!is.numeric(priority) || !is.numeric(limit) ||
       !is.numeric(quota_share) ||
       !all(is.finite(priority)) || !all(is.finite(limit)) ||
       !all(is.finite(quota_share))) {
      return(NULL)
   }

   xl_indices_history <- xl_indices_per_claim[, seq_len(ncol(history)),
                                              drop = FALSE]
   indexed_history <- history / xl_indices_history
   quota_factor <- 1 - quota_share
   state <- list(indexed_history = indexed_history,
                 priority = priority,
                 limit = limit,
                 quota_factor = quota_factor,
                 history = history,
                 claims_list = claims_list,
                 reinsurance = reinsurance,
                 xl_indices_per_claim = xl_indices_per_claim)
   if (!isTRUE(need_history)) {
      # Konservativer Schnellpfad-Schutz gegen Ueberlauf/0*Inf in der
      # Historienrechnung; extreme Eingaben fallen auf die Referenz zurueck.
      if (max(hist_hi, -hist_lo) > 1e100 || idx_hi > 1e100 ||
          idx_lo < 1e-100 || max(abs(priority)) > 1e100 ||
          max(abs(limit)) > 1e100 || max(abs(quota_share)) > 1e100) {
         return(NULL)
      }
      # Bei nichtpositiver Prioritaet oder Limit kann die Historienrechnung
      # ueber 0 * Inf ein NaN liefern, das auch inaktive Zeilen (Nullzukunft)
      # im Referenzpfad als NaN fortsetzt. Diese Zeilen nicht vektoriell
      # pruefen, sondern nur die betroffene Teilmenge exakt nachrechnen.
      check_rows <- which(priority <= 0 | limit <= 0)
      if (length(check_rows) > 0L) {
         check_history <- history[check_rows, , drop = FALSE]
         check_indexed <- indexed_history[check_rows, , drop = FALSE]
         cum_gross_check <- pmax(.sicr_kern_inc2cum_fast(check_history), 0)
         cum_indexed_check <- pmax(.sicr_kern_inc2cum_fast(check_indexed), 0)
         idx_check <- which(cum_gross_check > 0)
         adj_check <- rep(1, length(cum_gross_check))
         adj_check[idx_check] <-
            cum_gross_check[idx_check] / cum_indexed_check[idx_check]
         y_check <- pmax(pmin(
            cum_gross_check * quota_factor[check_rows] -
               priority[check_rows] * adj_check,
            limit[check_rows] * adj_check
         ), 0)
         if (!all(is.finite(y_check))) {
            return(NULL)
         }
      }
      state$xl_history <- NULL
      state$y_history_end <- NULL
      return(state)
   }

   cum_gross_history <- pmax(.sicr_kern_inc2cum_fast(history), 0)
   cum_indexed_history <- pmax(.sicr_kern_inc2cum_fast(indexed_history), 0)
   idx_history <- which(cum_gross_history > 0)
   adj_history <- rep(1, nrow(history) * ncol(history))
   adj_history[idx_history] <-
      cum_gross_history[idx_history] / cum_indexed_history[idx_history]
   ind_prio <- priority * adj_history
   ind_limit <- limit * adj_history
   cum_after_quota <- cum_gross_history * quota_factor
   y_history <- pmax(pmin(cum_after_quota - ind_prio, ind_limit), 0)
   if (!all(is.finite(y_history))) {
      return(NULL)
   }
   # Bei einer einzelnen Historienjahresspalte ist die erste Spalte von
   # cum2inc() bereits die kumulierte Spalte; sicr::cum2inc() erwartet fuer
   # seine Spaltendifferenz mindestens zwei Spalten und wuerde hier sonst je
   # nach R-Version Zeilen verlieren oder an Dimnames scheitern.
   if (ncol(history) == 1L) {
      state$xl_history <- y_history
   } else {
      state$xl_history <- sicr::cum2inc(y_history)
   }
   state$y_history_end <- y_history[, ncol(history)]
   state
}

.xl_set_dimnames <- function(x, row_names, col_names) {
   if (is.null(row_names) && is.null(col_names)) {
      dimnames(x) <- NULL
   } else {
      dimnames(x) <- list(row_names, col_names)
   }
   x
}


.xl_cashflow_internal <- function(future_payments,
                                  claims_list,
                                  history,
                                  reinsurance,
                                  xl_indices_per_claim,
                                  output,
                                  xl_state = NULL) {
   if (!output %in% c("future", "history", "total")) {
      return(.xl_cashflow_reference(
         future_payments = future_payments,
         claims_list = claims_list,
         history = history,
         reinsurance = reinsurance,
         xl_indices_per_claim = xl_indices_per_claim,
         output = output
      ))
   }

   if (!is.null(xl_state) &&
       !(identical(xl_state$history, history) &&
         identical(xl_state$claims_list, claims_list) &&
         identical(xl_state$reinsurance, reinsurance) &&
         identical(xl_state$xl_indices_per_claim, xl_indices_per_claim))) {
      # Geteilter Zustand passt nicht zu den aktuellen Eingaben (z. B. eigener
      # sim_fun-Loop); dann konservativ nicht verwenden.
      xl_state <- NULL
   }
   need_history <- !identical(output, "future")
   if (is.null(xl_state)) {
      xl_state <- .xl_prepare_state(
         history = history,
         claims_list = claims_list,
         reinsurance = reinsurance,
         xl_indices_per_claim = xl_indices_per_claim,
         need_history = need_history
      )
   } else if (need_history && is.null(xl_state$xl_history)) {
      xl_state <- .xl_prepare_state(
         history = history,
         claims_list = claims_list,
         reinsurance = reinsurance,
         xl_indices_per_claim = xl_indices_per_claim,
         need_history = TRUE
      )
   }

   n <- nrow(history)
   historical_columns <- ncol(history)
   future_columns <- NCOL(future_payments)
   fast_path <- !is.null(xl_state) &&
      is.matrix(future_payments) &&
      is.double(future_payments) &&
      nrow(future_payments) == n &&
      future_columns >= 1L &&
      is.matrix(xl_indices_per_claim) &&
      is.double(xl_indices_per_claim) &&
      ncol(xl_indices_per_claim) == historical_columns + future_columns &&
      !anyNA(future_payments)

   if (!fast_path) {
      return(.xl_cashflow_reference(
         future_payments = future_payments,
         claims_list = claims_list,
         history = history,
         reinsurance = reinsurance,
         xl_indices_per_claim = xl_indices_per_claim,
         output = output
      ))
   }

   history_colnames <- colnames(history)
   future_colnames <- colnames(future_payments)
   if (is.null(history_colnames) && is.null(future_colnames)) {
      output_colnames <- NULL
   } else {
      if (is.null(history_colnames)) {
         history_colnames <- rep("", historical_columns)
      }
      if (is.null(future_colnames)) {
         future_colnames <- rep("", future_columns)
      }
      output_colnames <- c(history_colnames, future_colnames)
   }
   output_rownames <- rownames(history)
   if (is.null(output_rownames)) {
      output_rownames <- rownames(future_payments)
   }
   if (n == 1L && is.null(output_rownames) && !is.null(output_colnames)) {
      # cum2inc() legt bei einer einzeiligen Matrix ohne Zeilennamen den
      # ersten Spaltennamen als Zeilennamen an; fuer exakte Gleichheit mit
      # der Paketausgabe hier nachbilden.
      output_rownames <- output_colnames[[1L]]
   }

   if (output == "history") {
      result <- xl_state$xl_history
      history_output_colnames <-
         if (is.null(output_colnames)) NULL else
            output_colnames[seq_len(historical_columns)]
      return(.xl_set_dimnames(result, output_rownames,
                              history_output_colnames))
   }

   nonzero_cells <- which(future_payments != 0)
   if (length(nonzero_cells) == 0L) {
      active_rows <- integer(0)
      last_used_column <- 0L
   } else {
      last_used_column <- ((max(nonzero_cells) - 1L) %/% n) + 1L
      active_rows <- sort(unique(((nonzero_cells - 1L) %% n) + 1L))
   }

   xl_future <- matrix(0, nrow = n, ncol = future_columns)
   if (length(active_rows) == 0L) {
      # All rows have zero future payments, so the future part is zero.
   } else {
      active_count <- length(active_rows)
      used_future <- seq_len(last_used_column)
      active_history <- history[active_rows, , drop = FALSE]
      active_future <- future_payments[active_rows, used_future, drop = FALSE]
      active_indices_future <-
         xl_indices_per_claim[active_rows,
                              historical_columns + used_future,
                              drop = FALSE]
      active_indexed_history <-
         xl_state$indexed_history[active_rows, , drop = FALSE]

      expanded_active <- cbind(active_history, active_future)
      indexed_active <- cbind(active_indexed_history,
                              active_future / active_indices_future)
      need_columns <- historical_columns + seq.int(0L, last_used_column)
      cum_gross <- pmax(
         .sicr_kern_inc2cum_fast(expanded_active)[
            , need_columns, drop = FALSE
         ],
         0
      )
      cum_indexed <- pmax(
         .sicr_kern_inc2cum_fast(indexed_active)[
            , need_columns, drop = FALSE
         ],
         0
      )

      idx <- which(cum_gross > 0)
      adj_factor <- rep(1, active_count * (last_used_column + 1L))
      adj_factor[idx] <-
         cum_gross[idx] / cum_indexed[idx]
      active_priority <- xl_state$priority[active_rows]
      active_limit <- xl_state$limit[active_rows]
      active_quota_factor <- xl_state$quota_factor[active_rows]
      ind_prio <- active_priority * adj_factor
      ind_limit <- active_limit * adj_factor
      cum_after_quota <- cum_gross * active_quota_factor
      y_cum <- pmax(pmin(cum_after_quota - ind_prio, ind_limit), 0)

      if (!all(is.finite(y_cum))) {
         return(.xl_cashflow_reference(
            future_payments = future_payments,
            claims_list = claims_list,
            history = history,
            reinsurance = reinsurance,
            xl_indices_per_claim = xl_indices_per_claim,
            output = output
         ))
      }

      xl_future_active <- y_cum[, -1L, drop = FALSE] -
         y_cum[, -ncol(y_cum), drop = FALSE]
      if (active_count == 1L) {
         xl_future[active_rows, used_future] <-
            as.numeric(xl_future_active)
      } else {
         xl_future[active_rows, used_future] <- xl_future_active
      }
   }

   if (output == "future") {
      future_output_colnames <-
         if (is.null(output_colnames)) NULL else
            output_colnames[historical_columns + seq_len(future_columns)]
      return(.xl_set_dimnames(xl_future, output_rownames,
                              future_output_colnames))
   }

   total <- matrix(0, nrow = n,
                   ncol = historical_columns + future_columns)
   total[, seq_len(historical_columns)] <- xl_state$xl_history
   total[, historical_columns + seq_len(future_columns)] <- xl_future
   return(.xl_set_dimnames(total, output_rownames, output_colnames))
}

.sicr_kern_make_xl_cashflow <- function(orig_xl, parent) {
   inc2cum <- get("inc2cum", envir = parent, inherits = TRUE)
   cum2inc <- get("cum2inc", envir = parent, inherits = TRUE)
   ns_inc2cum <- get("inc2cum", envir = asNamespace("sicr"),
                     inherits = FALSE)
   ns_cum2inc <- get("cum2inc", envir = asNamespace("sicr"),
                     inherits = FALSE)
   use_fast_inc2cum <- identical(inc2cum, ns_inc2cum) &&
      identical(cum2inc, ns_cum2inc)
   gen_xl_idx <- get("generate_xl_indices_per_claim", envir = parent,
                     inherits = TRUE)
   state <- new.env(parent = emptyenv())

   resolve_indices <- function(claims_list, history, reinsurance, indices,
                               xl_indices_per_claim) {
      if (!is.null(xl_indices_per_claim)) {
         return(xl_indices_per_claim)
      }
      if (is.null(indices) || is.null(colnames(history))) {
         return(NULL)
      }
      first_orig_year <- min(as.integer(colnames(history)))
      last_orig_year <- max(as.integer(colnames(history)))
      if (is.na(first_orig_year) || is.na(last_orig_year)) {
         return(NULL)
      }
      if (!exists("xl_base", envir = state, inherits = FALSE) ||
          !identical(state$first_orig_year, first_orig_year) ||
          !identical(state$last_orig_year, last_orig_year) ||
          !identical(state$reinsurance, reinsurance) ||
          !identical(state$indices, indices)) {
         synthetisch <- data.frame(
            Origin_year = first_orig_year:last_orig_year,
            Claim_id = as.character(first_orig_year:last_orig_year)
         )
         state$xl_base <- gen_xl_idx(
            claims_list = synthetisch, reinsurance = reinsurance,
            indices = indices, first_orig_year = first_orig_year,
            last_orig_year = last_orig_year
         )
         state$first_orig_year <- first_orig_year
         state$last_orig_year <- last_orig_year
         state$reinsurance <- reinsurance
         state$indices <- indices
      }
      row_idx <- match(as.character(claims_list$Origin_year),
                       rownames(state$xl_base))
      if (anyNA(row_idx)) {
         return(NULL)
      }
      xl_idx <- state$xl_base[row_idx, , drop = FALSE]
      rownames(xl_idx) <- claims_list$Claim_id
      xl_idx
   }

   function(future_payments, claims_list, history, reinsurance,
            indices = NULL, xl_indices_per_claim = NULL,
            output = "future", .xl_state = NULL) {
      xl_idx <- resolve_indices(claims_list, history, reinsurance, indices,
                                xl_indices_per_claim)
      if (is.null(xl_idx)) {
         return(orig_xl(
            future_payments = future_payments,
            claims_list = claims_list, history = history,
            reinsurance = reinsurance, indices = indices,
            xl_indices_per_claim = xl_indices_per_claim,
            output = output
         ))
      }
      if (!use_fast_inc2cum) {
         # Eigene inc2cum/cum2inc-Hooks im Elternscope bleiben wirksam; die
         # Referenzrechnung ruft sie in der bisherigen Reihenfolge auf.
         return(.xl_cashflow_reference(
            future_payments = future_payments,
            claims_list = claims_list, history = history,
            reinsurance = reinsurance,
            xl_indices_per_claim = xl_idx, output = output,
            inc2cum_fun = inc2cum, cum2inc_fun = cum2inc
         ))
      }
      .xl_cashflow_internal(
         future_payments = future_payments,
         claims_list = claims_list, history = history,
         reinsurance = reinsurance,
         xl_indices_per_claim = xl_idx, output = output,
         xl_state = .xl_state
      )
   }
}

.sicr_kern_matrix_info_lookup <- function(start_of_tail,
                                           number_of_reserve_classes,
                                           lengths_vector, orig_gmi) {
   grid_dv <- rep(2:start_of_tail, times = number_of_reserve_classes)
   grid_rc <- rep(0:(number_of_reserve_classes - 1L),
                  each = start_of_tail - 1L)
   list(
      start = orig_gmi(
         dev_year = grid_dv, reserve_class = grid_rc,
         start_of_tail = start_of_tail,
         number_of_reserve_classes = number_of_reserve_classes,
         lengths_vector = lengths_vector, output = "start"
      ),
      sample_size = orig_gmi(
         dev_year = grid_dv, reserve_class = grid_rc,
         start_of_tail = start_of_tail,
         number_of_reserve_classes = number_of_reserve_classes,
         lengths_vector = lengths_vector, output = "sample_size"
      )
   )
}

# Gemeinsame Cache-Vorbereitung fuer sample_next_year() und die geschaerfte
# Jahresschleife der lokalen sicr_batch()-Kopie (Issue #63, Schritt 12):
# Lookup-Tabellen und Tailfaktor-Tabelle werden nur bei tatsaechlicher
# Aenderung der wirksamen Eingaben neu berechnet. Die Pruefung verwendet
# weiterhin exaktes identical() auf den bisherigen Cache-Feldern; zusaetzlich
# wird valid_default (Standard-Tailfaktor und gueltige Skalare) gecacht.
.sicr_kern_sny_prepare <- function(cache, lengths_vector, st, nres, end,
                                   tf_fun, orig_gmi, default_tf) {
   if (!exists("lengths", envir = cache, inherits = FALSE) ||
       !identical(cache$lengths, lengths_vector) ||
       !identical(cache$start, st) ||
       !identical(cache$nres, nres) ||
       !identical(cache$end, end) ||
       !identical(cache$tail_fun, tf_fun) ||
       !identical(cache$orig_gmi, orig_gmi)) {
      st_finite <- is.numeric(st) && length(st) == 1L && !is.na(st) &&
         is.finite(st)
      end_finite <- is.numeric(end) && length(end) == 1L &&
         !is.na(end) && is.finite(end)
      scalars_ok <- st_finite && end_finite && end >= st
      lookup_ok <- st_finite && st == floor(st) && st >= 2 &&
         is.numeric(nres) && length(nres) == 1L && !is.na(nres) &&
         is.finite(nres) && nres == floor(nres) && nres >= 1L &&
         is.numeric(lengths_vector) && !anyNA(lengths_vector) &&
         all(is.finite(lengths_vector)) &&
         all(lengths_vector == floor(lengths_vector)) &&
         length(lengths_vector) >= nres * (st - 1) &&
         nres * (st - 1) <= 1000000
      if (lookup_ok) {
         lookup <- .sicr_kern_matrix_info_lookup(
            st, nres, lengths_vector, orig_gmi
         )
         start_lookup <- lookup$start
         size_lookup <- lookup$sample_size
      } else {
         start_lookup <- NULL
         size_lookup <- NULL
      }
      cache$lengths <- lengths_vector
      cache$start <- st
      cache$nres <- nres
      cache$end <- end
      cache$tail_fun <- tf_fun
      cache$orig_gmi <- orig_gmi
      cache$lookup_ok <- lookup_ok
      cache$start_lookup <- start_lookup
      cache$size_lookup <- size_lookup
      cache$tf_table <- NULL
      if (lookup_ok && identical(tf_fun, default_tf) && scalars_ok) {
         n_tab <- suppressWarnings(as.integer(max(end, st) + 1L))
         if (length(n_tab) == 1L && !is.na(n_tab) && n_tab >= 1L &&
             n_tab <= 100000L) {
            tf_table <- tryCatch(
               tf_fun(dev_year = as.numeric(seq_len(n_tab)),
                      start_of_tail = st, end_of_tail = end),
               error = function(e) NULL
            )
            if (is.numeric(tf_table) && is.null(dim(tf_table)) &&
                length(tf_table) == n_tab) {
               cache$tf_table <- tf_table
            }
         }
      }
      cache$scalars_ok <- scalars_ok
      cache$valid_default <- identical(tf_fun, default_tf) &&
         scalars_ok && lookup_ok
   }
   cache
}

.sicr_kern_sny_prepare_frame <- function(frame, cache, orig_gmi = NULL,
                                         default_tf = NULL) {
   lengths_vector <- get("pools_as_matrix", envir = frame, inherits = TRUE)[[1]]
   st <- get("start_of_tail", envir = frame, inherits = TRUE)
   nres <- get("number_of_reserve_classes", envir = frame, inherits = TRUE)
   end <- get("end_of_tail", envir = frame, inherits = TRUE)
   tf_fun <- get("tail_factor", envir = frame, inherits = TRUE)
   if (is.null(orig_gmi)) {
      orig_gmi <- get("get_matrix_info", envir = frame, inherits = TRUE)
   }
   if (is.null(default_tf)) {
      default_tf <- get("tail_factor", envir = asNamespace("sicr"),
                        inherits = FALSE)
   }
   .sicr_kern_sny_prepare(cache, lengths_vector, st, nres, end, tf_fun,
                          orig_gmi, default_tf)
}

.sicr_kern_make_sample_next_year <- function(frame) {
   fn_env <- new.env(parent = frame)
   cache <- new.env(parent = emptyenv())
   fn_env$cache <- cache
   orig_gmi <- get("get_matrix_info", envir = frame, inherits = TRUE)
   fn_env$orig_gmi <- orig_gmi
   default_tf <- get("tail_factor", envir = asNamespace("sicr"),
                     inherits = FALSE)
   fn_env$default_tf <- default_tf
   fn <- function(classes_vector_before, dev_year_vector_before) {
      lengths_vector <- pools_as_matrix[[1]]
      st <- start_of_tail
      nres <- number_of_reserve_classes
      end <- end_of_tail
      dv <- dev_year_vector_before + 1
      tf_fun <- tail_factor
      if (!exists("lengths", envir = cache, inherits = FALSE) ||
          !identical(cache$lengths, lengths_vector) ||
          !identical(cache$start, st) ||
          !identical(cache$nres, nres) ||
          !identical(cache$end, end) ||
          !identical(cache$tail_fun, tf_fun)) {
         st_finite <- is.numeric(st) && length(st) == 1L && !is.na(st) &&
            is.finite(st)
         end_finite <- is.numeric(end) && length(end) == 1L &&
            !is.na(end) && is.finite(end)
         scalars_ok <- st_finite && end_finite && end >= st
         lookup_ok <- st_finite && st == floor(st) && st >= 2 &&
            is.numeric(nres) && length(nres) == 1L && !is.na(nres) &&
            is.finite(nres) && nres == floor(nres) && nres >= 1L &&
            is.numeric(lengths_vector) && !anyNA(lengths_vector) &&
            all(is.finite(lengths_vector)) &&
            all(lengths_vector == floor(lengths_vector)) &&
            length(lengths_vector) >= nres * (st - 1) &&
            nres * (st - 1) <= 1000000
         if (lookup_ok) {
            lookup <- .sicr_kern_matrix_info_lookup(
               st, nres, lengths_vector, orig_gmi
            )
            start_lookup <- lookup$start
            size_lookup <- lookup$sample_size
         } else {
            start_lookup <- NULL
            size_lookup <- NULL
         }
         cache$lengths <- lengths_vector
         cache$start <- st
         cache$nres <- nres
         cache$end <- end
         cache$tail_fun <- tf_fun
         cache$orig_gmi <- orig_gmi
         cache$lookup_ok <- lookup_ok
         cache$start_lookup <- start_lookup
         cache$size_lookup <- size_lookup
         cache$tf_table <- NULL
         if (lookup_ok && identical(tf_fun, default_tf) && scalars_ok) {
            n_tab <- suppressWarnings(as.integer(max(end, st) + 1L))
            if (length(n_tab) == 1L && !is.na(n_tab) && n_tab >= 1L &&
                n_tab <= 100000L) {
               tf_table <- tryCatch(
                  tf_fun(dev_year = as.numeric(seq_len(n_tab)),
                         start_of_tail = st, end_of_tail = end),
                  error = function(e) NULL
               )
               if (is.numeric(tf_table) && is.null(dim(tf_table)) &&
                   length(tf_table) == n_tab) {
                  cache$tf_table <- tf_table
               }
            }
         }
         cache$scalars_ok <- scalars_ok
         cache$valid_default <- identical(tf_fun, default_tf) &&
            scalars_ok && lookup_ok
      }
      slow <- !isTRUE(cache$lookup_ok)
      if (length(dv) == 0L) {
         slow <- TRUE
      } else if (!is.numeric(dv) || !is.numeric(classes_vector_before) ||
                 anyNA(dv) || anyNA(classes_vector_before) ||
                 min(dv) < 2L || min(classes_vector_before) < 0L ||
                 max(classes_vector_before) > nres - 1L) {
         slow <- TRUE
      } else {
         werte <- c(dv, classes_vector_before)
         if (any(werte != floor(werte))) slow <- TRUE
      }
      if (slow) {
         start_of_pool_in_matrix <- orig_gmi(
            dev_year = dv, reserve_class = classes_vector_before,
            start_of_tail = st, number_of_reserve_classes = nres,
            lengths_vector = lengths_vector, output = "start"
         )
         sample_sizes <- orig_gmi(
            dev_year = dv, reserve_class = classes_vector_before,
            start_of_tail = st, number_of_reserve_classes = nres,
            lengths_vector = lengths_vector, output = "sample_size"
         )
      } else {
         di <- dv
         ueber <- di > (st - 1L)
         if (any(ueber)) di[ueber] <- st
         idx <- (di - 2) + classes_vector_before * (st - 1L) + 1
         start_of_pool_in_matrix <- cache$start_lookup[idx]
         sample_sizes <- cache$size_lookup[idx]
      }
      random_row <- floor(runif(claims_count, 1, sample_sizes + 1))
      if (slow || !isTRUE(cache$valid_default)) {
         result <- matrix(0, nrow = claims_count, ncol = 8)
         active_claims <- which(dv <= end)
         result[active_claims, 1:7] <-
            pools_as_matrix[[2]][start_of_pool_in_matrix[active_claims] -
               1 + random_row[active_claims], ]
         result[, 1] <- result[, 1] *
            tf_fun(dev_year = dv, start_of_tail = st, end_of_tail = end)
         result[active_claims, 8] <- random_row[active_claims]
         return(result)
      }
      result <- matrix(0, nrow = claims_count, ncol = 8)
      active_claims <- which(dv <= end)
      if (length(active_claims)) {
         rows <- start_of_pool_in_matrix[active_claims] - 1 +
            random_row[active_claims]
         selected <- pools_as_matrix[[2]][rows, , drop = FALSE]
         ad <- dv[active_claims]
         if (!is.null(cache$tf_table) && all(ad == floor(ad))) {
            tf <- cache$tf_table[ad]
         } else {
            tf <- tf_fun(dev_year = ad, start_of_tail = st, end_of_tail = end)
         }
         selected[, 1] <- selected[, 1] * tf
         result[active_claims, 1:7] <- selected
         result[active_claims, 8] <- random_row[active_claims]
      }
      result
   }
   environment(fn) <- fn_env
   fn
}

.sicr_kern_make_sample_ibnr <- function(frame) {
   force(frame)
   fn_env <- new.env(parent = frame)
   cache <- new.env(parent = emptyenv())
   fn_env$cache <- cache
   fn <- function(gross_result_known_claims) {
      if (!exists("meta_ready", envir = cache, inherits = FALSE) ||
          !identical(cache$ibnr_list, ibnr_list) ||
          !identical(cache$first_orig_year, first_orig_year) ||
          !identical(cache$last_orig_year, last_orig_year) ||
          !identical(cache$hist_dev_years_count, hist_dev_years_count) ||
          !identical(cache$dev_years_count, dev_years_count)) {
         dev_years <- ibnr_list$Dev_year_of_growing_large
         cache$ibnr_list <- ibnr_list
         cache$first_orig_year <- first_orig_year
         cache$last_orig_year <- last_orig_year
         cache$hist_dev_years_count <- hist_dev_years_count
         cache$dev_years_count <- dev_years_count
         cache$n_ibnr <- NROW(ibnr_list)
         cache$orig_year_ibnr <- ibnr_list$Origin_year
         cache$leading_zeros <- ibnr_list$Origin_year - first_orig_year +
            dev_years - 1
         cache$future_cols <- (dev_years_count - 249L):dev_years_count
         cache$future_contig <- identical(
            cache$future_cols,
            seq.int(hist_dev_years_count + 1L, dev_years_count)
         )
         n_future <- length(cache$future_cols)
         leading_zeros <- cache$leading_zeros
         cache$leading_zeros_ok <- is.numeric(leading_zeros) &&
            length(leading_zeros) == cache$n_ibnr &&
            !anyNA(leading_zeros) && all(leading_zeros >= 1) &&
            all(leading_zeros == floor(leading_zeros)) &&
            all(leading_zeros <= dev_years_count)
         cache$lzf_mask <- NULL
         if (isTRUE(cache$leading_zeros_ok)) {
            lzf <- pmin(pmax(leading_zeros - hist_dev_years_count, 0),
                        n_future)
            if (any(lzf > 0)) {
               rr <- rep(seq_len(cache$n_ibnr), times = lzf)
               cc <- sequence(lzf)
               cache$lzf_mask <- cbind(rr, cc)
            }
         }
         cache$history_cols <- seq(hist_dev_years_count)
         cache$row_names <- paste0("IBNR", 1:cache$n_ibnr)
         cache$col_names <- first_orig_year:(last_orig_year + 250)
         cache$claims_ready <- FALSE
         cache$meta_ready <- TRUE
      }
      if (!exists("factor_ready", envir = cache, inherits = FALSE) ||
          !identical(cache$indices, indices)) {
         cache$factor_lookup <- FALSE
         ind <- indices
         cy <- ind$Calendar_year
         if (is.numeric(cy) && length(cy) > 0L && !anyNA(cy) &&
             !anyDuplicated(cy) && all(is.finite(cy)) &&
             all(cy == floor(cy))) {
            rng <- range(cy)
            if (length(cy) == rng[2] - rng[1] + 1L) {
               cache$factor_offset <- as.numeric(rng[1])
               cache$factors <- ind$Transition_factor[order(cy)]
               cache$factor_lookup <- TRUE
            }
         }
         cache$indices <- indices
         cache$factor_ready <- TRUE
      }
      ibnr_indices <- sapply(ibnr_list$Dev_year_of_growing_large,
                             function(year) {
         sample_1(ibnr_pools[[year - 1]], 1)
      })
      shift <- cache$orig_year_ibnr -
         large_claims_list$Origin_year[ibnr_indices]
      ungueltig <- length(shift) != NROW(ibnr_list) || anyNA(shift) ||
         any(shift < 0) || any(shift != floor(shift))
      if (ungueltig) {
         non_vec_history <- function(shift, index) {
            return(c(rep(0, shift), history[index, ],
                     gross_result_known_claims[index, ])[seq(dev_years_count)])
         }
         vec_history <- Vectorize(non_vec_history,
                                  vectorize.args = c("shift", "index"))
         ibnr_payments <- t(vec_history(shift = shift,
                                        index = ibnr_indices))
      } else {
         n_ibnr <- length(shift)
         ibnr_payments <- matrix(0, nrow = n_ibnr,
                                 ncol = dev_years_count)
         for (i in seq_len(n_ibnr)) {
            s <- shift[[i]]
            idx <- ibnr_indices[[i]]
            if (s < dev_years_count) {
               h_end <- min(dev_years_count,
                            s + hist_dev_years_count)
               if (s + 1L <= h_end) {
                  ibnr_payments[i, (s + 1L):h_end] <-
                     history[idx, seq_len(h_end - s)]
               }
               g_start <- s + hist_dev_years_count + 1L
               if (g_start <= dev_years_count) {
                  ibnr_payments[i, g_start:dev_years_count] <-
                     gross_result_known_claims[idx,
                        seq_len(dev_years_count - g_start + 1L)]
               }
            }
         }
      }
      rownames(ibnr_payments) <- cache$row_names
      colnames(ibnr_payments) <- cache$col_names
      nonzero_lin <- which(ibnr_payments != 0)
      if (length(nonzero_lin) > 0L) {
         ip_nrow <- nrow(ibnr_payments)
         nonzero_col <- (nonzero_lin - 1L) %/% ip_nrow + 1L
         nonzero_row <- (nonzero_lin - 1L) %% ip_nrow + 1L
         new_cal_years <- first_orig_year - 1 + nonzero_col
         original_cal_years <- new_cal_years - shift[nonzero_row]
         use_direct <- isTRUE(cache$factor_lookup) && !ungueltig &&
            is.numeric(first_orig_year) && length(first_orig_year) == 1L &&
            is.finite(first_orig_year) &&
            first_orig_year == floor(first_orig_year)
         if (use_direct) {
            offset <- cache$factor_offset
            factors <- cache$factors
            nf <- length(factors)
            idx_new <- new_cal_years - offset + 1
            idx_old <- original_cal_years - offset + 1
            if (anyNA(idx_new) || anyNA(idx_old) ||
                any(idx_new < 1 | idx_new > nf |
                    idx_old < 1 | idx_old > nf)) {
               stop(paste("Each year of original_cal_years and new_cal_years",
                          "must appear in indices"), call. = FALSE)
            }
            index_ratio <- factors[idx_new] / factors[idx_old]
         } else {
            cal_years <- indices$Calendar_year
            new_match <- match(new_cal_years, cal_years)
            original_match <- match(original_cal_years, cal_years)
            if (anyNA(new_match) || anyNA(original_match)) {
               stop(paste("Each year of original_cal_years and new_cal_years",
                          "must appear in indices"), call. = FALSE)
            }
            factors <- indices$Transition_factor
            index_ratio <- factors[new_match] / factors[original_match]
         }
         ibnr_payments[nonzero_lin] <-
            ibnr_payments[nonzero_lin] * index_ratio
      }
      leading_zeros <- cache$leading_zeros
      future_spalten <- cache$future_cols
      fut_pay <- ibnr_payments[, future_spalten, drop = FALSE]
      if (isTRUE(cache$future_contig) && isTRUE(cache$leading_zeros_ok)) {
         ibnr_large_claim_payments <- fut_pay
         if (!is.null(cache$lzf_mask)) {
            ibnr_large_claim_payments[cache$lzf_mask] <- 0
         }
      } else {
         ibnr_large_claim_payments <- ibnr_payments
         for (current_row in seq(nrow(ibnr_large_claim_payments))) {
            ibnr_large_claim_payments[current_row,
               seq(leading_zeros[current_row])] <- 0
         }
         ibnr_large_claim_payments <-
            ibnr_large_claim_payments[, future_spalten, drop = FALSE]
      }
      if (include_reinsurance) {
         if (!isTRUE(cache$claims_ready)) {
            cache$claims_list <- data.frame(
               Origin_year = cache$orig_year_ibnr,
               Claim_id = cache$row_names
            )
            cache$claims_ready <- TRUE
         }
         ibnr_reinsurance <- xl_cashflow(
            future_payments = fut_pay,
            claims_list = cache$claims_list,
            history = ibnr_payments[, cache$history_cols, drop = FALSE],
            reinsurance = reinsurance, indices = indices
         )
      } else {
         ibnr_reinsurance <- matrix(0, nrow(ibnr_list), 250)
      }
      return(list(
         ibnr_large_claim_payments = ibnr_large_claim_payments,
         ibnr_reinsurance = ibnr_reinsurance
      ))
   }
   environment(fn) <- fn_env
   fn
}

.sicr_kern_patch_prefix <- function(prefix) {
   ersetze <- function(name, fabrik) {
      treffer <- vapply(prefix, function(e) {
         is.call(e) && identical(e[[1L]], as.name("<-")) &&
            identical(e[[2L]], as.name(name)) &&
            is.call(e[[3L]]) &&
            identical(e[[3L]][[1L]], as.name("function"))
      }, logical(1L))
      if (sum(treffer) == 1L) {
         idx <- which(treffer)
         prefix[[idx]] <<- call(
            "<-", as.name(name),
            as.call(list(as.name(fabrik), quote(environment())))
         )
      }
   }
   ersetze("sample_next_year", ".sicr_kern_make_sample_next_year")
   ersetze("sample_ibnr", ".sicr_kern_make_sample_ibnr")
   prefix
}

.sicr_kern_env <- function(parent) {
   env <- new.env(parent = parent)
   orig_xl <- get("xl_cashflow", envir = parent, inherits = TRUE)
   env$xl_cashflow <- .sicr_kern_make_xl_cashflow(orig_xl, parent)
   env$.xl_prepare_state <- .xl_prepare_state
   env$.sicr_kern_make_sample_ibnr <- .sicr_kern_make_sample_ibnr
   env$.sicr_kern_make_sample_next_year <-
      .sicr_kern_make_sample_next_year
   # Schritt 6 nur setzen, wenn der Aufrufer (z. B. M4/M6) prepare_ibnr
   # nicht bereits durch eine fachliche Variante ersetzt hat.
   if (identical(get("prepare_ibnr", envir = parent, inherits = TRUE),
                 sicr::prepare_ibnr)) {
      env$prepare_ibnr <- sicr_prepare_ibnr
   }
   if (identical(
      get("generate_annuity_payments", envir = parent, inherits = TRUE),
      sicr::generate_annuity_payments
   )) {
      env$generate_annuity_payments <-
         sicr_memo_generate_annuity_payments
   }
   # Issue #63, Schritt 1/5: wiederholte Setup-/Validierungshelfer in der
   # lokalen sicr()-Kopie nur bei unveraenderten Paketfunktionen ersetzen.
   if (identical(
      get("generate_annuity_probabilities", envir = parent, inherits = TRUE),
      sicr::generate_annuity_probabilities
   )) {
      env$generate_annuity_probabilities <-
         sicr_memo_generate_annuity_probabilities
   }
   if (identical(
      get("generate_xl_indices_per_claim", envir = parent, inherits = TRUE),
      sicr::generate_xl_indices_per_claim
   )) {
      env$generate_xl_indices_per_claim <-
         sicr_memo_generate_xl_indices_per_claim
   }
   orig_pools2matrix <- get("pools2matrix", envir = asNamespace("sicr"),
                            inherits = FALSE)
   if (identical(get("pools2matrix", envir = parent, inherits = TRUE),
                 orig_pools2matrix)) {
      env$pools2matrix <- sicr_memo_pools2matrix
   }
   memo_pruefer <- list(
      active_annuities_ok = sicr_memo_active_annuities_ok,
      pool_of_annuities_ok = sicr_memo_pool_of_annuities_ok,
      mortality_ok = sicr_memo_mortality_ok,
      age_shift_ok = sicr_memo_age_shift_ok,
      exposure_ok = sicr_memo_exposure_ok,
      indices_ok = sicr_memo_indices_ok,
      reinsurance_ok = sicr_memo_reinsurance_ok
   )
   for (nm in names(memo_pruefer)) {
      orig <- get(nm, envir = asNamespace("sicr"), inherits = FALSE)
      if (identical(get(nm, envir = parent, inherits = TRUE), orig)) {
         env[[nm]] <- memo_pruefer[[nm]]
      }
   }
   env$.sicr_kern_future_annuities <- .sicr_kern_future_annuities
   env$.sicr_default_tail_factor <- get("tail_factor",
                                        envir = asNamespace("sicr"),
                                        inherits = FALSE)
   env
}


.sicr_kern_future_annuities <- function(known_claims_idx,
                                          known_claims_future,
                                          future_annuities_payments,
                                          future_annuities_probabilities,
                                          last_orig_year, indices,
                                          large_claims_list,
                                          start_of_tail, end_of_tail,
                                          roll_out_fun, apply_index_fun,
                                          tail_factor_fun,
                                          default_tail_factor) {
   # Issue #63, Schritt 4/6: Future-Renten nur im Tail scannen (2D-Matrix
   # statt 12-Ebenen-Array), Index-Ratio je benoetigter Spalte und
   # Tailfaktor-Nenner einmal vorberechnen; die roll_out_annuity()-Ziehungen
   # bleiben einzeln in exakt derselben RNG-Reihenfolge wie beim 3D-Scan.
   # known_claims_idx ist 2D mit Spaltenbloecken (Layer 1..5) x
   # seq_len(end_of_tail); die lineare which()-Reihenfolge (Zeile, Spalte)
   # entspricht damit exakt der frueheren 3D-Reihenfolge (Zeile, Jahr, Layer).
   n_tail <- length(seq_len(end_of_tail))
   pos_rows <- integer(0)
   pos_cols <- integer(0)
   pos_values <- numeric(0)
   if (n_tail > 0L) {
      nz <- which(known_claims_idx > 0)
      if (length(nz)) {
         nr <- nrow(known_claims_idx)
         pos_rows <- (nz - 1L) %% nr + 1L
         mat_cols <- (nz - 1L) %/% nr + 1L
         pos_cols <- (mat_cols - 1L) %% n_tail + 1L
         pos_values <- known_claims_idx[nz]
      }
   }
   if (length(pos_rows) > 0L) {
      use_fast <- identical(tail_factor_fun, default_tail_factor) &&
         is.numeric(last_orig_year) && length(last_orig_year) == 1L &&
         !is.na(last_orig_year) && is.finite(last_orig_year) &&
         is.numeric(start_of_tail) && length(start_of_tail) == 1L &&
         !is.na(start_of_tail) && is.finite(start_of_tail) &&
         is.numeric(end_of_tail) && length(end_of_tail) == 1L &&
         !is.na(end_of_tail) && is.finite(end_of_tail)
      if (use_fast) {
         cal_years <- indices$Calendar_year
         orig_match <- match(last_orig_year, cal_years)
         needed_cols <- sort(unique(pos_cols))
         new_match <- match(last_orig_year + needed_cols, cal_years)
         if (!anyNA(orig_match) && !anyNA(new_match)) {
            factors <- indices$Transition_factor
            ratio <- rep(NA_real_, max(needed_cols))
            ratio[needed_cols] <- factors[new_match] / factors[orig_match]
            denom <- end_of_tail - start_of_tail + 1
            for (i in seq_along(pos_rows)) {
               current_row <- pos_rows[i]
               current_column <- pos_cols[i]
               index <- pos_values[i]
               dev_year <- large_claims_list$Dev_year_since_large[
                  current_row
               ] + current_column
               tf <- pmin(1, 1 - pmin(1,
                  (dev_year - start_of_tail) / denom))
               known_claims_future[
                  current_row,
                  current_column:(current_column + 129)
               ] <- known_claims_future[
                  current_row,
                  current_column:(current_column + 129)
               ] + roll_out_fun(
                  future_annuities_payments[index, ],
                  future_annuities_probabilities[index, ]
               ) * ratio[current_column] * tf
            }
            return(known_claims_future)
         }
      }
      for (i in seq_along(pos_rows)) {
         current_row <- pos_rows[i]
         current_column <- pos_cols[i]
         index <- pos_values[i]
         known_claims_future[
            current_row,
            current_column:(current_column + 129)
         ] <- known_claims_future[
            current_row,
            current_column:(current_column + 129)
         ] + apply_index_fun(
            roll_out_fun(
               future_annuities_payments[index, ],
               future_annuities_probabilities[index, ]
            ),
            last_orig_year,
            last_orig_year + current_column,
            indices
         ) * tail_factor_fun(
            dev_year = large_claims_list$Dev_year_since_large[
               current_row
            ] + current_column,
            start_of_tail,
            end_of_tail
         )
      }
   }
   known_claims_future
}

.sicr_batch_patch_prefix_arrays <- function(prefix) {
   # Issue #63, Schritt 6: die beiden 12-Ebenen-Arrays (Summe und
   # Startzustand) werden durch 2D-Matrizen in der Realisationsschleife
   # ersetzt; ihre Allokationen aus dem Paket-Praefix entfallen.
   norm <- function(x) gsub("[[:space:]]", "", paste(deparse(x), collapse = ""))
   aus <- list()
   for (i in seq_along(prefix)) {
      e <- prefix[[i]]
      n <- norm(e)
      if (identical(n,
                    "known_claims_array<-array(data=0,dim=c(claims_count,250,12))") ||
          identical(n, "start_array<-array(0,dim=c(claims_count,250,12))") ||
          identical(n,
                    "start_array[,1,1]<-large_claims_list$Exit_reserve_class") ||
          identical(n,
                    "start_array[,1,2]<-large_claims_list$Dev_year_since_large") ||
          identical(n,
                    "reinsurance_xl_array<-array(data=0,dim=c(claims_count,250))")) {
         next
      }
      aus[[length(aus) + 1L]] <- e
   }
   aus
}

.sicr_batch_patch_prefix_xl <- function(prefix) {
   # Issue #63, Schritt 7: den konstanten XL-Zustand (Historie, Indizes,
   # Prioritaet/Limit/Quote) einmal je sicr_batch()-Aufruf vorbereiten; die
   # Realisationen teilen ihn, die Zukunftsrechnung bleibt je Seed exakt.
   c(prefix, list(quote({
      .sicr_kern_xl_state <- NULL
      if (exists("include_reinsurance", inherits = FALSE) &&
          isTRUE(include_reinsurance) &&
          exists("xl_indices_per_claim", inherits = FALSE) &&
          exists("large_claims_list", inherits = FALSE) &&
          exists("history", inherits = FALSE) &&
          exists("reinsurance", inherits = FALSE) &&
          exists(".xl_prepare_state", inherits = TRUE)) {
         .sicr_kern_xl_state <- .xl_prepare_state(
            history, large_claims_list, reinsurance, xl_indices_per_claim,
            need_history = FALSE
         )
      }
      .sicr_kern_year_cache <- new.env(parent = emptyenv())
   })))
}

.sicr_batch_year_loop_code <- function() {
   # Issue #63, Schritt 12: die Jahresschleife der lokalen sicr_batch()-Kopie
   # fuehrt die Lookup-Tabellen einmal je Realisation statt je Jahr und
   # schreibt die Poolziehungen direkt in die 2D-Matrizen, ohne fuer jedes
   # Jahr eine 8-Spalten-Ergebnismatrix zu allokieren und zu streuen.
   # Ziehungsreihenfolge (ein floor(runif(claims_count, 1, sample_sizes + 1))
   # je Jahr), aktive Zeilen, Uebergaenge, Tailfaktor und Uebergabefaktoren
   # bleiben exakt wie in sample_next_year(); Randfaelle, NA/ungueltige Werte
   # und eigene tail_factor-Hooks laufen ueber den vorhandenen
   # sample_next_year()-Worker.
   quote({
      .sicr_kern_sny_prepare_frame(environment(), .sicr_kern_year_cache)
      .sicr_kern_sny_lookup_start <- .sicr_kern_year_cache$start_lookup
      .sicr_kern_sny_lookup_size <- .sicr_kern_year_cache$size_lookup
      .sicr_kern_sny_tf_table <- .sicr_kern_year_cache$tf_table
      .sicr_kern_sny_valid <- .sicr_kern_year_cache$valid_default
      .sicr_kern_sny_scalars <- .sicr_kern_year_cache$scalars_ok
      .sicr_kern_sny_lookup_ok <- .sicr_kern_year_cache$lookup_ok
      .sicr_kern_sny_pool <- pools_as_matrix[[2L]]
      .sicr_kern_sny_res_cur <- large_claims_list$Exit_reserve_class
      .sicr_kern_sny_dev_cur <- large_claims_list$Dev_year_since_large
      .sicr_kern_sny_next_res <- numeric(claims_count)
      .sicr_kern_sny_pay <- numeric(claims_count)
      for (year in seq(end_of_tail)) {
         .sicr_kern_sny_dv <- .sicr_kern_sny_dev_cur + 1
         .sicr_kern_sny_slow <- !isTRUE(.sicr_kern_sny_scalars) ||
            !isTRUE(.sicr_kern_sny_lookup_ok) ||
            !is.numeric(.sicr_kern_sny_dv) ||
            !is.numeric(.sicr_kern_sny_res_cur) ||
            length(.sicr_kern_sny_dv) == 0L ||
            anyNA(.sicr_kern_sny_dv) || anyNA(.sicr_kern_sny_res_cur) ||
            any(.sicr_kern_sny_dv != floor(.sicr_kern_sny_dv)) ||
            any(.sicr_kern_sny_res_cur !=
                   floor(.sicr_kern_sny_res_cur)) ||
            min(.sicr_kern_sny_dv) < 2L ||
            min(.sicr_kern_sny_res_cur) < 0L ||
            max(.sicr_kern_sny_res_cur) >
               number_of_reserve_classes - 1L
         if (.sicr_kern_sny_slow) {
            known_claims_one_year <- sample_next_year(
               classes_vector_before = .sicr_kern_sny_res_cur,
               dev_year_vector_before = .sicr_kern_sny_dev_cur)
            known_claims_payment[, year] <- known_claims_one_year[, 1L]
            known_claims_idx[, known_claims_tail_n * 0:4 + year] <-
               known_claims_one_year[, 3:7, drop = FALSE]
            if (detailed_export) {
               known_claims_random[, year] <- known_claims_one_year[, 8L]
               known_claims_dev[, year + 1] <-
                  .sicr_kern_sny_dev_cur + 1
               known_claims_reserve[, year + 1] <-
                  known_claims_one_year[, 2]
            }
            known_claims_payment[, year] <-
               known_claims_payment[, year] *
                  known_claims_transition_factors[year]
            .sicr_kern_sny_res_cur <- known_claims_one_year[, 2]
            .sicr_kern_sny_dev_cur <- .sicr_kern_sny_dev_cur + 1
         } else {
            .sicr_kern_sny_di <- .sicr_kern_sny_dv
            .sicr_kern_sny_ueber <-
               .sicr_kern_sny_di > (start_of_tail - 1L)
            if (any(.sicr_kern_sny_ueber)) {
               .sicr_kern_sny_di[.sicr_kern_sny_ueber] <- start_of_tail
            }
            .sicr_kern_sny_idx <- (.sicr_kern_sny_di - 2) +
               .sicr_kern_sny_res_cur * (start_of_tail - 1L) + 1
            .sicr_kern_sny_start <-
               .sicr_kern_sny_lookup_start[.sicr_kern_sny_idx]
            .sicr_kern_sny_sizes <-
               .sicr_kern_sny_lookup_size[.sicr_kern_sny_idx]
            .sicr_kern_sny_rr <-
               floor(runif(claims_count, 1, .sicr_kern_sny_sizes + 1))
            .sicr_kern_sny_active <-
               which(.sicr_kern_sny_dv <= end_of_tail)
            .sicr_kern_sny_trans <- known_claims_transition_factors[year]
            .sicr_kern_sny_next_res[] <- 0
            if (isTRUE(.sicr_kern_sny_valid)) {
               if (length(.sicr_kern_sny_active)) {
                  .sicr_kern_sny_rows <-
                     .sicr_kern_sny_start[.sicr_kern_sny_active] - 1 +
                     .sicr_kern_sny_rr[.sicr_kern_sny_active]
                  .sicr_kern_sny_sel <- .sicr_kern_sny_pool[
                     .sicr_kern_sny_rows, , drop = FALSE]
                  .sicr_kern_sny_ad <-
                     .sicr_kern_sny_dv[.sicr_kern_sny_active]
                  if (!is.null(.sicr_kern_sny_tf_table) &&
                      all(.sicr_kern_sny_ad ==
                             floor(.sicr_kern_sny_ad))) {
                     .sicr_kern_sny_tf <-
                        .sicr_kern_sny_tf_table[.sicr_kern_sny_ad]
                  } else {
                     .sicr_kern_sny_tf <- tail_factor(
                        dev_year = .sicr_kern_sny_ad,
                        start_of_tail = start_of_tail,
                        end_of_tail = end_of_tail)
                  }
                  .sicr_kern_sny_vals <-
                     .sicr_kern_sny_sel[, 1L] * .sicr_kern_sny_tf
                  if (is.finite(.sicr_kern_sny_trans)) {
                     known_claims_payment[
                        .sicr_kern_sny_active, year] <-
                        .sicr_kern_sny_vals * .sicr_kern_sny_trans
                  } else {
                     known_claims_payment[
                        .sicr_kern_sny_active, year] <-
                        .sicr_kern_sny_vals
                     known_claims_payment[, year] <-
                        known_claims_payment[, year] *
                           .sicr_kern_sny_trans
                  }
                  .sicr_kern_sny_next_res[
                     .sicr_kern_sny_active] <-
                     .sicr_kern_sny_sel[, 2L]
                  if (detailed_export) {
                     known_claims_reserve[, year + 1L] <-
                        .sicr_kern_sny_next_res
                  }
                  known_claims_idx[.sicr_kern_sny_active,
                     known_claims_tail_n * 0:4 + year] <-
                     .sicr_kern_sny_sel[, 3:7, drop = FALSE]
                  if (detailed_export) {
                     known_claims_random[.sicr_kern_sny_active, year] <-
                        .sicr_kern_sny_rr[.sicr_kern_sny_active]
                  }
               } else {
                  if (!is.finite(.sicr_kern_sny_trans)) {
                     known_claims_payment[, year] <-
                        known_claims_payment[, year] *
                           .sicr_kern_sny_trans
                  }
                  if (detailed_export) {
                     known_claims_reserve[, year + 1L] <-
                        .sicr_kern_sny_next_res
                  }
               }
            } else {
               # Eigener tail_factor-Hook: wie im Paket wird der Faktor auf
               # alle Zeilen (auch inaktive, dort 0 * tf) angewendet; die
               # Ziehungsreihenfolge bleibt unveraendert.
               .sicr_kern_sny_pay[] <- 0
               if (length(.sicr_kern_sny_active)) {
                  .sicr_kern_sny_rows <-
                     .sicr_kern_sny_start[.sicr_kern_sny_active] - 1 +
                     .sicr_kern_sny_rr[.sicr_kern_sny_active]
                  .sicr_kern_sny_sel <- .sicr_kern_sny_pool[
                     .sicr_kern_sny_rows, , drop = FALSE]
                  .sicr_kern_sny_pay[.sicr_kern_sny_active] <-
                     .sicr_kern_sny_sel[, 1L]
                  .sicr_kern_sny_next_res[
                     .sicr_kern_sny_active] <-
                     .sicr_kern_sny_sel[, 2L]
                  known_claims_idx[.sicr_kern_sny_active,
                     known_claims_tail_n * 0:4 + year] <-
                     .sicr_kern_sny_sel[, 3:7, drop = FALSE]
                  if (detailed_export) {
                     known_claims_random[.sicr_kern_sny_active, year] <-
                        .sicr_kern_sny_rr[.sicr_kern_sny_active]
                  }
               }
               .sicr_kern_sny_pay <- .sicr_kern_sny_pay * tail_factor(
                  dev_year = .sicr_kern_sny_dv,
                  start_of_tail = start_of_tail,
                  end_of_tail = end_of_tail)
               known_claims_payment[, year] <-
                  .sicr_kern_sny_pay * .sicr_kern_sny_trans
               if (detailed_export) {
                  known_claims_reserve[, year + 1L] <-
                     .sicr_kern_sny_next_res
               }
            }
            if (detailed_export) {
               known_claims_dev[, year + 1L] <- .sicr_kern_sny_dv
            }
            .sicr_kern_sny_res_cur <- .sicr_kern_sny_next_res
            .sicr_kern_sny_dev_cur <- .sicr_kern_sny_dv
         }
      }
   })
}

.sicr_batch_patch_suffix <- function(suffix) {
   # Issue #63, Schritt 4/6: neue Future-Renten entstehen nur in den Jahren
   # 1:end_of_tail; der Scan ueber alle 250 Jahre und die ungenutzte Kopie
   # der Randindex-Spalte entfallen. Schritt 6 fuehrt die Realisation ueber
   # 2D-Matrizen (Zahlungen, Renten, Brutto; Metadaten nur bei
   # detailed_export) statt ueber 12-/15-Ebenen-Arrays und bildet die
   # Bruttosumme einmal direkt als 2D-Matrix.
   norm <- function(x) gsub("[[:space:]]", "", paste(deparse(x), collapse = ""))
   ast_has_name <- function(e, nm) {
      if (is.name(e)) return(identical(as.character(e), nm))
      if (!is.call(e)) return(FALSE)
      for (j in seq_along(e)) {
         if (!is.null(e[[j]]) && ast_has_name(e[[j]], nm)) return(TRUE)
      }
      FALSE
   }
   besuche <- function(e) {
      if (!is.call(e)) return(e)
      op <- e[[1L]]
      if (identical(op, as.name("{"))) {
         elems <- as.list(e)
         neu <- list(elems[[1L]])
         for (i in seq_along(elems)[-1L]) {
            r <- besuche(elems[[i]])
            if (!is.null(r)) neu[[length(neu) + 1L]] <- r
         }
         return(as.call(neu))
      }
      if (identical(op, as.name("if"))) {
         if (identical(
            e,
            quote(if (!detailed_export) output <- output[, , 1:7, drop = FALSE])
         )) {
            return(NULL)
         }
         if (length(e) >= 3L &&
             identical(e[[2L]], as.name("include_future_annuities")) &&
             ast_has_name(e[[3L]], "future_annuities_indices")) {
            tail_sym <- if (ast_has_name(e[[3L]], "annuity_tail_factor")) {
               as.name("annuity_tail_factor")
            } else {
               as.name("tail_factor")
            }
            return(substitute(
               if (include_future_annuities)
                  known_claims_future <-
                     .sicr_kern_future_annuities(
                        known_claims_idx, known_claims_future,
                        future_annuities_payments,
                        future_annuities_probabilities,
                        last_orig_year, indices, large_claims_list,
                        start_of_tail, end_of_tail,
                        roll_out_annuity, apply_index, TSYM,
                        .sicr_default_tail_factor
                     ),
               list(TSYM = tail_sym)
            ))
         }
         res <- e
         if (length(e) >= 3L) res[[3L]] <- besuche(e[[3L]])
         if (length(e) >= 4L) res[[4L]] <- besuche(e[[4L]])
         return(res)
      }
      if (identical(op, as.name("for"))) {
         ne <- norm(e)
         if (identical(e[[2L]], as.name("year")) &&
             identical(e[[3L]], quote(seq(end_of_tail))) &&
             grepl("known_claims_one_year<-sample_next_year(",
                   ne, fixed = TRUE) &&
             grepl("known_claims_realisation[,year,3:9]<-known_claims_one_year[,c(1,3:8)]",
                   ne, fixed = TRUE)) {
            return(.sicr_batch_year_loop_code())
         }
         res <- e
         res[[4L]] <- besuche(e[[4L]])
         return(res)
      }
      if (identical(op, as.name("<-"))) {
         n <- norm(e)
         if (identical(
            n,
            paste0("output[1:claims_count,,c(1,3:5,8:15)]<-",
                   "known_claims_array[,,c(12,3,10:11,1:2,4:9)]")
         )) {
            return(quote(if (detailed_export) {
               output[1:claims_count, , 1] <- known_claims_gross_sum
               output[1:claims_count, , 3] <- known_claims_payment_sum
               output[1:claims_count, , 4] <- known_claims_active_sum
               output[1:claims_count, , 5] <- known_claims_future_sum
               output[1:claims_count, , 8] <- known_claims_reserve_sum
               output[1:claims_count, , 9] <- known_claims_dev_sum
               if (known_claims_tail_n > 0L) {
                  tail_cols <- seq_len(known_claims_tail_n)
                  output[1:claims_count, tail_cols, 10] <-
                     known_claims_idx_sum[, tail_cols, drop = FALSE]
                  output[1:claims_count, tail_cols, 11] <-
                     known_claims_idx_sum[, known_claims_tail_n + tail_cols,
                                          drop = FALSE]
                  output[1:claims_count, tail_cols, 12] <-
                     known_claims_idx_sum[, 2L * known_claims_tail_n + tail_cols,
                                          drop = FALSE]
                  output[1:claims_count, tail_cols, 13] <-
                     known_claims_idx_sum[, 3L * known_claims_tail_n + tail_cols,
                                          drop = FALSE]
                  output[1:claims_count, tail_cols, 14] <-
                     known_claims_idx_sum[, 4L * known_claims_tail_n + tail_cols,
                                          drop = FALSE]
                  output[1:claims_count, tail_cols, 15] <-
                     known_claims_random_sum
               }
            } else {
               output[1:claims_count, , 1] <- known_claims_gross_sum
               output[1:claims_count, , 3] <- known_claims_payment_sum
               output[1:claims_count, , 4] <- known_claims_active_sum
               output[1:claims_count, , 5] <- known_claims_future_sum
            }))
         }
         if (identical(n, "known_claims_realisation<-start_array")) {
            return(quote({
               known_claims_payment <- matrix(0, nrow = claims_count,
                                              ncol = 250)
               known_claims_active <- matrix(0, nrow = claims_count,
                                             ncol = 250)
               known_claims_future <- matrix(0, nrow = claims_count,
                                             ncol = 250)
               if (detailed_export) {
                  known_claims_reserve <- matrix(0, nrow = claims_count,
                                                 ncol = 250)
                  known_claims_reserve[, 1L] <-
                     large_claims_list$Exit_reserve_class
                  known_claims_dev <- matrix(0, nrow = claims_count,
                                             ncol = 250)
                  known_claims_dev[, 1L] <-
                     large_claims_list$Dev_year_since_large
               }
               known_claims_idx <- matrix(0, nrow = claims_count,
                                          ncol = 5L * known_claims_tail_n)
               if (detailed_export) {
                  known_claims_random <- matrix(0, nrow = claims_count,
                                                ncol = known_claims_tail_n)
               }
            }))
         }
         if (identical(
            n,
            paste0("known_claims_one_year<-sample_next_year(",
                   "classes_vector_before=known_claims_realisation[,year,1],",
                   "dev_year_vector_before=known_claims_realisation[,year,2])")
         )) {
            return(quote(
               known_claims_one_year <- sample_next_year(
                  classes_vector_before = known_claims_reserve[, year],
                  dev_year_vector_before = known_claims_dev[, year]
               )
            ))
         }
         if (identical(
            n,
            "known_claims_realisation[,year,3:9]<-known_claims_one_year[,c(1,3:8)]"
         )) {
            return(quote({
               known_claims_payment[, year] <- known_claims_one_year[, 1L]
               known_claims_idx[
                  , known_claims_tail_n * 0:4 + year
               ] <- known_claims_one_year[, 3:7, drop = FALSE]
               if (detailed_export) {
                  known_claims_random[, year] <- known_claims_one_year[, 8L]
               }
            }))
         }
         if (identical(
            n,
            "known_claims_realisation[,year+1,2]<-known_claims_realisation[,year,2]+1"
         )) {
            return(quote(
               known_claims_dev[, year + 1] <- known_claims_dev[, year] + 1
            ))
         }
         if (identical(
            n,
            "known_claims_realisation[,year+1,1]<-known_claims_one_year[,2]"
         )) {
            return(quote(
               known_claims_reserve[, year + 1] <- known_claims_one_year[, 2]
            ))
         }
         if (identical(
            n,
            paste0("known_claims_realisation[,year,3]<-",
                   "known_claims_realisation[,year,3]*",
                   "tail(indices$Transition_factor,250)[year]")
         )) {
            return(quote(
               known_claims_payment[, year] <- known_claims_payment[, year] *
                  known_claims_transition_factors[year]
            ))
         }
         if (startsWith(
            n,
            "known_claims_realisation[,1:130,10]<-roll_out_active_annuities("
         )) {
            e[[2L]] <- quote(known_claims_active[, 1:130])
            return(e)
         }
         if (identical(
            n,
            paste0("known_claims_realisation[,,12]<-",
                   "known_claims_realisation[,,3]+",
                   "known_claims_realisation[,,10]+",
                   "known_claims_realisation[,,11]")
         )) {
            return(quote(
               known_claims_gross <- known_claims_payment +
                  known_claims_active + known_claims_future
            ))
         }
         if (identical(
            n,
            "known_claims_array<-known_claims_array+known_claims_realisation"
         )) {
            return(quote({
               if (realisation == 1L) {
                  known_claims_gross_sum <- known_claims_gross
                  known_claims_payment_sum <- known_claims_payment
                  if (include_active_annuities) {
                     known_claims_active_sum <- known_claims_active
                  } else {
                     known_claims_active_sum <- matrix(0, nrow = claims_count,
                                                      ncol = 250)
                  }
                  if (include_future_annuities) {
                     known_claims_future_sum <- known_claims_future
                  } else {
                     known_claims_future_sum <- matrix(0, nrow = claims_count,
                                                      ncol = 250)
                  }
                  if (detailed_export) {
                     known_claims_reserve_sum <- known_claims_reserve
                     known_claims_dev_sum <- known_claims_dev
                     known_claims_idx_sum <- known_claims_idx
                     known_claims_random_sum <- known_claims_random
                  }
               } else {
                  known_claims_gross_sum <- known_claims_gross_sum +
                     known_claims_gross
                  known_claims_payment_sum <- known_claims_payment_sum +
                     known_claims_payment
                  if (include_active_annuities) {
                     known_claims_active_sum <- known_claims_active_sum +
                        known_claims_active
                  }
                  if (include_future_annuities) {
                     known_claims_future_sum <- known_claims_future_sum +
                        known_claims_future
                  }
                  if (detailed_export) {
                     known_claims_reserve_sum <- known_claims_reserve_sum +
                        known_claims_reserve
                     known_claims_dev_sum <- known_claims_dev_sum +
                        known_claims_dev
                     known_claims_idx_sum <- known_claims_idx_sum +
                        known_claims_idx
                     known_claims_random_sum <- known_claims_random_sum +
                        known_claims_random
                  }
               }
            }))
         }
         if (identical(n, "known_claims_array<-known_claims_array/n")) {
            return(quote(
               if (n != 1L) {
                  known_claims_gross_sum <- known_claims_gross_sum / n
                  known_claims_payment_sum <- known_claims_payment_sum / n
                  if (include_active_annuities) {
                     known_claims_active_sum <- known_claims_active_sum / n
                  }
                  if (include_future_annuities) {
                     known_claims_future_sum <- known_claims_future_sum / n
                  }
                  if (detailed_export) {
                     known_claims_reserve_sum <- known_claims_reserve_sum / n
                     known_claims_dev_sum <- known_claims_dev_sum / n
                     known_claims_idx_sum <- known_claims_idx_sum / n
                     known_claims_random_sum <- known_claims_random_sum / n
                  }
               }
            ))
         }
         if (identical(
            n,
            "reinsurance_xl_array<-reinsurance_xl_array+reinsurance_xl_realisation"
         )) {
            return(quote(reinsurance_xl_array <- reinsurance_xl_realisation))
         }
         if (identical(n, "ibnr_array<-ibnr_array+ibnr_realisation[[1]]")) {
            return(quote(ibnr_array <- ibnr_realisation[[1]]))
         }
         if (identical(
            n,
            "ibnr_reinsurance_xl_array<-ibnr_reinsurance_xl_array+ibnr_realisation[[2]]"
         )) {
            return(quote(
               ibnr_reinsurance_xl_array <- ibnr_realisation[[2]]
            ))
         }
         if (identical(n, "reinsurance_xl_array<-reinsurance_xl_array/n") ||
             identical(n, "ibnr_array<-ibnr_array/n") ||
             identical(
                n,
                "ibnr_reinsurance_xl_array<-ibnr_reinsurance_xl_array/n")) {
            return(quote(invisible(NULL)))
         }
         if (identical(n,
                       "output[1:claims_count,,6]<-reinsurance_xl_array")) {
            return(quote(
               if (include_reinsurance) {
                  output[1:claims_count, , 6] <- reinsurance_xl_array
               }
            ))
         }
         if (!is.symbol(e[[2L]])) return(e)
         nm <- as.character(e[[2L]])
         if (identical(nm, "output") &&
             is.call(e[[3L]]) &&
             identical(e[[3L]][[1L]], as.name("array"))) {
            rhs <- as.list(e[[3L]])
            rn <- names(rhs)
            if ("dim" %in% rn && "dimnames" %in% rn) {
               dim_call <- as.list(rhs[["dim"]])
               dn_call <- as.list(rhs[["dimnames"]])
               if (length(dim_call) == 4L &&
                   identical(deparse(dim_call[[4L]]), "15") &&
                   length(dn_call) == 4L &&
                   is.call(dn_call[[4L]]) &&
                   identical(dn_call[[4L]][[1L]], as.name("c")) &&
                   length(as.list(dn_call[[4L]])) == 16L) {
                  dn_names <- as.list(dn_call[[4L]])
                  dim_call[[4L]] <- quote(if (detailed_export) 15L else 7L)
                  dn_call[[4L]] <- call(
                     "if", quote(detailed_export), dn_call[[4L]],
                     as.call(c(as.name("c"), dn_names[2:8]))
                  )
                  rhs[["dim"]] <- as.call(dim_call)
                  rhs[["dimnames"]] <- as.call(dn_call)
                  e[[3L]] <- as.call(rhs)
               }
            }
            return(e)
         }
      }
      e
   }
   rbind_pattern <- quote(rbind(known_claims_realisation[, , 12]))
   array_pattern <- quote(known_claims_realisation[, , 12])
   ersetze <- function(e) {
      if (!is.call(e)) return(e)
      if (identical(e, rbind_pattern) || identical(e, array_pattern)) {
         return(as.name("known_claims_gross"))
      }
      for (j in seq_along(e)[-1L]) {
         if (is.call(e[[j]])) e[[j]] <- ersetze(e[[j]])
      }
      e
   }
   aus <- besuche(suffix)
   aus <- ersetze(aus)
   setze_xl_state <- function(e) {
      if (!is.call(e)) return(e)
      if (identical(e[[1L]], as.name("xl_cashflow"))) {
         args <- as.list(e)
         nms <- names(args)
         if (is.null(nms)) nms <- rep("", length(args))
         if (!(".xl_state" %in% nms)) {
            args[[length(args) + 1L]] <- quote(.sicr_kern_xl_state)
            names(args) <- c(nms, ".xl_state")
            return(as.call(args))
         }
         return(e)
      }
      for (j in seq_along(e)[-1L]) {
         if (is.call(e[[j]])) e[[j]] <- setze_xl_state(e[[j]])
      }
      e
   }
   aus <- setze_xl_state(aus)
   text <- paste(deparse(aus), collapse = "")
   if (grepl("known_claims_realisation", text, fixed = TRUE) ||
       grepl("known_claims_array", text, fixed = TRUE) ||
       grepl("start_array", text, fixed = TRUE)) {
      stop("sicr()-Quelltext enthaelt unerwartete 3D-Array-Zugriffe.",
           call. = FALSE)
   }
   aus
}

# Gemeinsamer sicr()-Setup-Kontext (Issue #63, Schritt 15).
#
# Die Szenario-/Stichtags-/Backtest-Schleifen rufen sicr_batch() je Variante
# mit denselben wirksamen Eingaben oder nur einzeln geaenderten Feldern auf.
# Der Kontext haelt die deterministischen Setup-Bausteine des sicr()-Prefix
# (Validierung, Pools-Matrix, IBNR, Annuitaeten, XL-Indizes/-Zustand,
# wirksame Flags) je exaktem wirksamen Feld-Schluessel bereit. Ein Treffer
# liefert die gespeicherten Bindings ohne erneute Validierungs-/Memo-Aufrufe;
# geaenderte Felder bilden einen neuen Schluessel und bauen nur die
# betroffenen Bausteine neu. Sobald ein Baustein warnt oder einen Fehler
# wirft, laeuft der unveraenderte bisherige sicr_batch()-Pfad, damit
# Warnungs-/Fehlerreihenfolge und conditionCall exakt gleich bleiben.
.sicr_setup_context_limit <- 8L

.sicr_setup_context_new <- function() {
   ctx <- new.env(parent = emptyenv())
   ctx$components <- list()
   ctx$stats <- new.env(parent = emptyenv())
   ctx$stats$hits <- 0L
   ctx$stats$misses <- 0L
   ctx$stats$by_component <- new.env(parent = emptyenv())
   ctx
}

.sicr_setup_context_stats <- function(ctx) {
   if (!is.environment(ctx) || !is.list(ctx$components) ||
       !is.environment(ctx$stats)) {
      stop("context muss aus .sicr_setup_context_new() stammen.",
           call. = FALSE)
   }
   nms <- sort(ls(ctx$stats$by_component, all.names = TRUE))
   by <- stats::setNames(lapply(nms, function(nm) {
      st <- get(nm, envir = ctx$stats$by_component, inherits = FALSE)
      entries <- ctx$components[[nm]]
      c(hits = st$hits, misses = st$misses,
        entries = if (is.null(entries)) 0L else length(entries))
   }), nms)
   list(total = c(hits = ctx$stats$hits, misses = ctx$stats$misses),
        components = by)
}

.sicr_context_stat_add <- function(ctx, name, field) {
   if (!exists(name, envir = ctx$stats$by_component, inherits = FALSE)) {
      st <- new.env(parent = emptyenv())
      st$hits <- 0L
      st$misses <- 0L
      assign(name, st, envir = ctx$stats$by_component)
   }
   st <- get(name, envir = ctx$stats$by_component, inherits = FALSE)
   st[[field]] <- st[[field]] + 1L
   invisible(NULL)
}

.sicr_context_component_get <- function(ctx, name, key, compute,
                                        max_entries = .sicr_setup_context_limit) {
   entries <- ctx$components[[name]]
   if (!is.null(entries)) {
      for (i in seq_along(entries)) {
         if (identical(entries[[i]]$key, key, num.eq = FALSE,
                       single.NA = FALSE, attrib.as.set = FALSE)) {
            ctx$stats$hits <- ctx$stats$hits + 1L
            .sicr_context_stat_add(ctx, name, "hits")
            return(list(ok = TRUE, value = entries[[i]]$value))
         }
      }
   }
   ctx$stats$misses <- ctx$stats$misses + 1L
   .sicr_context_stat_add(ctx, name, "misses")
   warned <- FALSE
   failed <- FALSE
   value <- tryCatch(
      withCallingHandlers(
         compute(),
         warning = function(w) {
            warned <<- TRUE
            invokeRestart("muffleWarning")
         }
      ),
      error = function(e) {
         failed <<- TRUE
         NULL
      }
   )
   if (failed || warned) return(list(ok = FALSE))
   if (is.null(entries)) entries <- list()
   if (length(entries) >= max_entries) entries <- entries[-1L]
   entries[[length(entries) + 1L]] <- list(key = key, value = value)
   ctx$components[[name]] <- entries
   list(ok = TRUE, value = value)
}

.sicr_setup_context_plan <- function(ctx, args) {
   if (!is.environment(ctx) || !is.list(ctx$components) ||
       !is.environment(ctx$stats)) {
      return(list(ok = FALSE))
   }
   hole <- function(nm) args[[nm]]
   large_claims_list <- hole("large_claims_list")
   first_orig_year <- hole("first_orig_year")
   last_orig_year <- hole("last_orig_year")
   pools <- hole("pools")
   indices <- hole("indices")
   history <- hole("history")
   exposure <- hole("exposure")
   years_for_ibnr_pools <- hole("years_for_ibnr_pools")
   active_annuities <- hole("active_annuities")
   age_shift <- hole("age_shift")
   mortality <- hole("mortality")
   reinsurance <- hole("reinsurance")
   pool_of_annuities <- pools[[3L]]

   include_active_annuities <- !any(is.null(active_annuities),
                                    is.null(age_shift),
                                    is.null(mortality))
   include_future_annuities <- !any(is.null(pool_of_annuities),
                                    is.null(age_shift),
                                    is.null(mortality))
   include_reinsurance <- !any(is.null(reinsurance), is.null(history))
   pools_index_year <- attr(pools, "index_year")
   pools_reserve_classes <- attr(pools, "reserve_classes")
   lcl_index_year <- attr(large_claims_list, "index_year")
   lcl_reserve_classes <- attr(large_claims_list, "reserve_classes")

   val_key <- list(
      active_annuities = active_annuities,
      last_orig_year = last_orig_year,
      pool_of_annuities = pool_of_annuities,
      mortality = mortality,
      age_shift = age_shift,
      exposure = exposure,
      first_orig_year = first_orig_year,
      indices = indices,
      reinsurance = reinsurance,
      pools_attrs = list(pools_index_year, pools_reserve_classes),
      lcl_attrs = list(lcl_index_year, lcl_reserve_classes)
   )
   val_res <- .sicr_context_component_get(
      ctx, "validation", val_key,
      function() {
         if (!isTRUE(sicr_memo_active_annuities_ok(
            active_annuities, last_orig_year))) {
            stop("sicr_context_fallback")
         }
         if (!isTRUE(sicr_memo_pool_of_annuities_ok(pool_of_annuities))) {
            stop("sicr_context_fallback")
         }
         if (!isTRUE(sicr_memo_mortality_ok(mortality))) {
            stop("sicr_context_fallback")
         }
         if (!isTRUE(sicr_memo_age_shift_ok(age_shift))) {
            stop("sicr_context_fallback")
         }
         if (!isTRUE(sicr_memo_exposure_ok(exposure, first_orig_year,
                                           last_orig_year))) {
            stop("sicr_context_fallback")
         }
         if (!isTRUE(sicr_memo_indices_ok(indices, first_orig_year,
                                          last_orig_year))) {
            stop("sicr_context_fallback")
         }
         if (!isTRUE(sicr_memo_reinsurance_ok(reinsurance, indices,
                                              first_orig_year,
                                              last_orig_year))) {
            stop("sicr_context_fallback")
         }
         if (!all(pools_index_year == lcl_index_year,
                  pools_reserve_classes == lcl_reserve_classes)) {
            warning(paste0(
               "One of the attributes index_year or reserve_classes ",
               "doesn't match between pools and large_claims_list.\n",
               "              Maybe the pools were generated with different ",
               "parameters.\n",
               "              This may lead to wrong results."
            ))
         }
         list(ok = TRUE)
      }
   )
   if (!isTRUE(val_res$ok)) return(list(ok = FALSE))

   pools_res <- .sicr_context_component_get(
      ctx, "pools_info", list(pools = pools),
      function() {
         list(
            start_of_tail = attr(pools, "start_of_tail"),
            end_of_tail = attr(pools, "end_of_tail"),
            number_of_reserve_classes =
               length(attr(pools, "reserve_classes")) + 1,
            pools_as_matrix = sicr_memo_pools2matrix(pools)
         )
      },
      max_entries = 1L
   )
   if (!isTRUE(pools_res$ok)) return(list(ok = FALSE))
   pools_info <- pools_res$value

   hist_res <- .sicr_context_component_get(
      ctx, "history_matrix", list(history = history),
      function() rbind(history)
   )
   if (!isTRUE(hist_res$ok)) return(list(ok = FALSE))
   history_matrix <- hist_res$value
   hist_dev_years_count <- NCOL(history)

   ibnr_res <- .sicr_context_component_get(
      ctx, "prepare_ibnr",
      list(
         large_claims_list = large_claims_list,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year,
         exposure = exposure,
         years_for_ibnr_pools = years_for_ibnr_pools
      ),
      function() {
         sicr_prepare_ibnr(
            large_claims_list = large_claims_list,
            first_orig_year = first_orig_year,
            last_orig_year = last_orig_year,
            exposure = exposure,
            years_for_ibnr_pools = years_for_ibnr_pools
         )
      }
   )
   if (!isTRUE(ibnr_res$ok)) return(list(ok = FALSE))
   ibnr <- ibnr_res$value
   ibnr_list <- ibnr[[1L]]
   ibnr_pools <- ibnr[[2L]]
   include_ibnr <- NROW(ibnr_list) != 0L
   ibnr_count <- if (include_ibnr) NROW(ibnr_list) else 0

   ann_res <- .sicr_context_component_get(
      ctx, "annuities",
      list(
         active_annuities = active_annuities,
         pool_of_annuities = pool_of_annuities,
         large_claims_list = large_claims_list,
         last_orig_year = last_orig_year,
         age_shift = age_shift,
         mortality = mortality,
         indices = indices
      ),
      function() {
         active_sub <- active_annuities
         active_payments <- NULL
         active_probabilities <- NULL
         inc_active <- include_active_annuities
         if (inc_active) {
            active_sub <- active_annuities[
               active_annuities$Claim_id %in% large_claims_list$Claim_id,
            ]
            if (NROW(active_sub) == 0L) {
               inc_active <- FALSE
            } else {
               active_payments <- sicr_memo_generate_annuity_payments(
                  annuities = active_sub, last_orig_year = last_orig_year
               )
               active_probabilities <-
                  sicr_memo_generate_annuity_probabilities(
                     annuities = active_sub, mortality = mortality,
                     age_shift = age_shift
                  )
            }
         }
         future_payments <- NULL
         future_probabilities <- NULL
         if (include_future_annuities) {
            future_payments <- sicr_memo_generate_annuity_payments(
               annuities = pool_of_annuities,
               last_orig_year = last_orig_year,
               indices = indices, future_annuities = TRUE
            )
            future_probabilities <- sicr_memo_generate_annuity_probabilities(
               annuities = pool_of_annuities, mortality = mortality,
               age_shift = age_shift
            )
         }
         list(
            include_active_annuities = inc_active,
            active_annuities = active_sub,
            active_annuities_payments = active_payments,
            active_annuities_probabilities = active_probabilities,
            future_annuities_payments = future_payments,
            future_annuities_probabilities = future_probabilities
         )
      }
   )
   if (!isTRUE(ann_res$ok)) return(list(ok = FALSE))
   ann <- ann_res$value

   xl_res <- tryCatch(
      .sicr_context_component_get(
         ctx, "xl",
         list(
            large_claims_list = large_claims_list,
            history = history_matrix,
            indices = indices,
            reinsurance = reinsurance,
            first_orig_year = first_orig_year,
            last_orig_year = last_orig_year
         ),
         function() {
            if (!include_reinsurance) {
               return(list(include_reinsurance = FALSE,
                           xl_indices_per_claim = NULL,
                           xl_state = NULL))
            }
            xl_indices <- sicr_memo_generate_xl_indices_per_claim(
               claims_list = large_claims_list, reinsurance = reinsurance,
               indices = indices, first_orig_year = first_orig_year,
               last_orig_year = last_orig_year
            )
            state <- .xl_prepare_state(
               history_matrix, large_claims_list, reinsurance, xl_indices,
               need_history = FALSE
            )
            list(include_reinsurance = TRUE,
                 xl_indices_per_claim = xl_indices,
                 xl_state = state)
         }
      ),
      error = function(e) list(ok = FALSE)
   )
   if (!isTRUE(xl_res$ok)) return(list(ok = FALSE))
   xl <- xl_res$value

   include_active_annuities <- isTRUE(ann$include_active_annuities)
   include_future_annuities <- isTRUE(include_future_annuities)
   bindings <- list(
      claims_count = NROW(large_claims_list),
      ibnr_count = ibnr_count,
      hist_dev_years_count = hist_dev_years_count,
      dev_years_count = hist_dev_years_count + 250,
      history = history_matrix,
      start_of_tail = pools_info$start_of_tail,
      end_of_tail = pools_info$end_of_tail,
      number_of_reserve_classes = pools_info$number_of_reserve_classes,
      pools_as_matrix = pools_info$pools_as_matrix,
      pool_of_annuities = pool_of_annuities,
      ibnr_list = ibnr_list,
      ibnr_pools = ibnr_pools,
      include_active_annuities = include_active_annuities,
      include_future_annuities = include_future_annuities,
      include_ibnr = include_ibnr,
      include_reinsurance = include_reinsurance,
      active_annuities = ann$active_annuities,
      active_annuities_payments = ann$active_annuities_payments,
      active_annuities_probabilities = ann$active_annuities_probabilities,
      future_annuities_payments = ann$future_annuities_payments,
      future_annuities_probabilities = ann$future_annuities_probabilities,
      xl_indices_per_claim = xl$xl_indices_per_claim,
      .sicr_kern_xl_state = xl$xl_state
   )
   list(ok = TRUE, bindings = bindings)
}

.sicr_context_sim_prefix <- function(sim_fun) {
   b <- body(sim_fun)
   if (!is.call(b) || !identical(b[[1L]], as.name("{"))) return(NULL)
   exprs <- as.list(b)[-1L]
   ist_realisationsschleife <- function(e) {
      is.call(e) && identical(e[[1L]], as.name("for")) &&
         identical(e[[2L]], as.name("realisation")) &&
         identical(deparse(e[[3L]]), "seq(n)")
   }
   treffer <- vapply(exprs, ist_realisationsschleife, logical(1L))
   if (sum(treffer) != 1L) return(NULL)
   loop_idx <- which(treffer)
   if (loop_idx <= 1L) return(list())
   exprs[seq_len(loop_idx - 1L)]
}

.sicr_context_supported_sim <- function(sim_fun) {
   if (!is.function(sim_fun)) return(FALSE)
   if (identical(sim_fun, sicr::sicr)) return(TRUE)
   env <- environment(sim_fun)
   if (!is.environment(env)) return(FALSE)
   ns <- asNamespace("sicr")
   if (!identical(parent.env(env), ns)) return(FALSE)
   if (!identical(formals(sim_fun), formals(sicr::sicr))) return(FALSE)
   if (!all(ls(env, all.names = TRUE) %in%
               c("tail_factor", "annuity_tail_factor"))) return(FALSE)
   # Die Kontext-Huelle ersetzt den gesamten Prefix vor der Realisations-
   # schleife durch die Kontext-Bindings; nur ein exakt zum Paket identischer
   # Prefix darf diesen Weg nehmen. Eigene Hooks mit geaendertem Prefix laufen
   # unveraendert ueber den bisherigen sicr_batch()-Pfad. Der M5-Patch aendert
   # nur die Schleife selbst und bleibt im erhaltenen Suffix.
   identical(.sicr_context_sim_prefix(sim_fun),
             .sicr_context_sim_prefix(sicr::sicr))
}

.sicr_batch_build <- function(sim_fun) {
   if (!is.function(sim_fun)) {
      stop("sim_fun muss eine Funktion sein.", call. = FALSE)
   }
   b <- body(sim_fun)
   if (!is.call(b) || !identical(b[[1L]], as.name("{"))) {
      stop("sim_fun hat keinen nachvollziehbaren Funktionskörper.",
           call. = FALSE)
   }
   exprs <- as.list(b)[-1L]
   ist_realisationsschleife <- function(e) {
      is.call(e) && identical(e[[1L]], as.name("for")) &&
         identical(e[[2L]], as.name("realisation")) &&
         identical(deparse(e[[3L]]), "seq(n)")
   }
   treffer <- vapply(exprs, ist_realisationsschleife, logical(1L))
   if (sum(treffer) != 1L) {
      stop("sicr()-Quelltext passt nicht zur erwarteten Realisationsschleife (",
           sum(treffer), " Treffer).", call. = FALSE)
   }
   loop_idx <- which(treffer)
   prefix <- exprs[seq_len(loop_idx - 1L)]
   prefix <- .sicr_kern_patch_prefix(prefix)
   prefix <- .sicr_batch_patch_prefix_arrays(prefix)
   prefix <- .sicr_batch_patch_prefix_xl(prefix)
   suffix <- exprs[loop_idx:length(exprs)]
   letzte <- suffix[[length(suffix)]]
   if (!is.call(letzte) || !identical(letzte[[1L]], as.name("return")) ||
       !identical(letzte[[2L]], as.name("output"))) {
      stop("sicr()-Quelltext endet nicht mit return(output).", call. = FALSE)
   }
   suffix <- suffix[-length(suffix)]
   enthaelt_return <- function(e) {
      if (!is.call(e)) return(FALSE)
      if (identical(e[[1L]], as.name("return"))) return(TRUE)
      for (j in seq_along(e)[-1L]) {
         if (!is.null(e[[j]]) && enthaelt_return(e[[j]])) return(TRUE)
      }
      FALSE
   }
   if (any(vapply(suffix, enthaelt_return, logical(1L)))) {
      stop("sicr()-Quelltext enthält ein unerwartetes return() in der Schleife.",
           call. = FALSE)
   }
   init <- as.list(quote({
      seed <- seeds[[.sicr_batch_i]]
      if (!is.null(pools_list)) {
         pools <- pools_list[[.sicr_batch_i]]
         pools_as_matrix <- pools2matrix(pools)
         pool_of_annuities <- pools[[3L]]
         start_of_tail <- attr(pools, "start_of_tail")
         end_of_tail <- attr(pools, "end_of_tail")
         number_of_reserve_classes <- length(attr(pools, "reserve_classes")) + 1
         if (!pool_of_annuities_ok(pool_of_annuities)) {
            stop("Dataframe pool_of_annuities is not valid.")
         }
         include_future_annuities <- !any(is.null(pool_of_annuities),
                                          is.null(age_shift),
                                          is.null(mortality))
         if (include_future_annuities &&
             !identical(pool_of_annuities, .sicr_batch_annuity_pool)) {
            future_annuities_payments <- generate_annuity_payments(
               annuities = pool_of_annuities,
               last_orig_year = last_orig_year,
               indices = indices,
               future_annuities = TRUE
            )
            future_annuities_probabilities <- generate_annuity_probabilities(
               annuities = pool_of_annuities, age_shift = age_shift,
               mortality = mortality
            )
            .sicr_batch_annuity_pool <- pool_of_annuities
         }
      }
      if (!is.null(ibnr_prepared_list)) {
         ibnr_i <- ibnr_prepared_list[[.sicr_batch_i]]
         ibnr_list <- ibnr_i[[1L]]
         ibnr_pools <- ibnr_i[[2L]]
         include_ibnr <- NROW(ibnr_list) != 0L
         ibnr_count <- if (include_ibnr) NROW(ibnr_list) else 0L
      }
      if (.sicr_batch_progress) {
         cat(sprintf("\r%d of %d (%d%%)", .sicr_batch_i, length(seeds),
                     as.integer(100 * .sicr_batch_i / length(seeds))))
         utils::flush.console()
      }
      known_claims_tail_n <- length(seq_len(end_of_tail))
      known_claims_transition_factors <- tail(indices$Transition_factor, 250)
      gross_results <- c()
      reinsurance_results <- c()
      n <- 1L
      progress <- FALSE
      set.seed(seed)
   }))[-1L]
   schleife <- as.call(list(
      as.name("for"), as.name(".sicr_batch_i"), quote(seq_along(seeds)),
      as.call(c(as.name("{"),
                init,
                suffix,
                list(quote(.sicr_batch_outputs[[.sicr_batch_i]] <- output))))
   ))
   neuer_koerper <- as.call(c(
      as.name("{"),
      prefix,
      list(
         quote(.sicr_batch_progress <- isTRUE(progress)),
         quote(progress <- FALSE),
         quote(.sicr_batch_annuity_pool <- pool_of_annuities),
         quote(.sicr_batch_outputs <- vector("list", length(seeds))),
         schleife,
         quote(.sicr_batch_outputs)
      )
   ))
   formale <- as.list(formals(sim_fun))
   formale$seeds <- NULL
   formale$pools_list <- NULL
   formale$ibnr_prepared_list <- NULL
   formale <- as.pairlist(c(
      formale,
      as.list(alist(seeds = NULL, pools_list = NULL,
                    ibnr_prepared_list = NULL))
   ))
   neuer_koerper <- .sicr_batch_patch_suffix(neuer_koerper)
   # Kontext-Huelle: derselbe gepatchte Realisations-/Ausgabeteil, aber das
   # Setup kommt aus dem gemeinsamen Kontextobjekt statt aus dem Prefix.
   ctx_prelude <- list(
      quote(list2env(.sicr_ctx_bindings, envir = environment())),
      quote(sample_next_year <-
               .sicr_kern_make_sample_next_year(environment())),
      quote(sample_ibnr <- .sicr_kern_make_sample_ibnr(environment())),
      quote(.sicr_kern_year_cache <- new.env(parent = emptyenv()))
   )
   ctx_koerper <- as.call(c(
      as.name("{"),
      ctx_prelude,
      list(
         quote(.sicr_batch_progress <- isTRUE(progress)),
         quote(progress <- FALSE),
         quote(.sicr_batch_annuity_pool <- pool_of_annuities),
         quote(.sicr_batch_outputs <- vector("list", length(seeds))),
         schleife,
         quote(.sicr_batch_outputs)
      )
   ))
   ctx_koerper <- .sicr_batch_patch_suffix(ctx_koerper)
   ctx_formale <- as.pairlist(c(
      as.list(formale),
      as.list(alist(.sicr_ctx_bindings = NULL))
   ))
   list(formals = formale, body = neuer_koerper,
        context_formals = ctx_formale, context_body = ctx_koerper)
}

.sicr_batch_template <- function(sim_fun) {
   # Issue #63, Schritt 10: die gepatchte Huelle haengt nur von exaktem Body
   # und exakten Formals ab (nicht von der Umgebung; Tail-/Hook-Closures
   # werden erst per .sicr_kern_env(environment(sim_fun)) je Aufruf gebunden).
   # Der Cache ist auf .sicr_batch_template_limit Eintraege begrenzt und ueber
   # .sicr_batch_cache_reset() leerbar; Fehler aus .sicr_batch_build werden
   # nicht gespeichert.
   if (!is.function(sim_fun)) {
      stop("sim_fun muss eine Funktion sein.", call. = FALSE)
   }
   key_body <- body(sim_fun)
   key_formals <- formals(sim_fun)
   entries <- .sicr_batch_cache$templates
   stats <- .sicr_batch_cache$template_stats
   if (is.null(entries)) entries <- list()
   if (is.null(stats)) stats <- c(hits = 0L, misses = 0L, entries = 0L)
   if (length(entries)) {
      for (i in seq_along(entries)) {
         if (identical(entries[[i]]$body, key_body) &&
             identical(entries[[i]]$formals, key_formals)) {
            stats[["hits"]] <- stats[["hits"]] + 1L
            .sicr_batch_cache$template_stats <- stats
            return(entries[[i]]$template)
         }
      }
   }
   stats[["misses"]] <- stats[["misses"]] + 1L
   .sicr_batch_cache$template_stats <- stats
   template <- .sicr_batch_build(sim_fun)
   if (length(entries) >= .sicr_batch_template_limit) {
      entries <- entries[-1L]
   }
   entries[[length(entries) + 1L]] <- list(
      body = key_body, formals = key_formals, template = template
   )
   .sicr_batch_cache$templates <- entries
   stats[["entries"]] <- length(entries)
   .sicr_batch_cache$template_stats <- stats
   template
}

.sicr_batch_function <- function(sim_fun) {
   # Setup-Sharing (Issue #63, Schritt 5/10): die unveraenderte Standardfunktion
   # sicr::sicr wird ueber Szenario-/Backtest-Aufrufe hinweg einmal als
   # gebatchte Funktion aufgebaut und wiederverwendet; jede Ausfuehrung haelt
   # ihren eigenen Rahmen, nur die unveraenderliche Huelle wird geteilt. Fuer
   # eigene sim_fun/Hooks werden nur Body/Formals-Template gecacht; die
   # zusammengesetzte Funktion und ihre Kern-Umgebung entstehen je Aufruf neu,
   # damit unterschiedliche tail_factor-/annuity_tail_factor-Closures oder
   # Custom-Hooks mit gleichem Body sich nicht vermischen.
   if (identical(sim_fun, sicr::sicr)) {
      if (!exists("standard_function", envir = .sicr_batch_cache,
                 inherits = FALSE)) {
         tpl <- .sicr_batch_template(sim_fun)
         fun <- sim_fun
         formals(fun) <- tpl$formals
         body(fun) <- tpl$body
         environment(fun) <- .sicr_kern_env(environment(sim_fun))
         assign("standard_function", fun, envir = .sicr_batch_cache)
      }
      return(get("standard_function", envir = .sicr_batch_cache,
                 inherits = FALSE))
   }
   tpl <- .sicr_batch_template(sim_fun)
   fun <- sim_fun
   formals(fun) <- tpl$formals
   body(fun) <- tpl$body
   environment(fun) <- .sicr_kern_env(environment(sim_fun))
   fun
}

.sicr_batch_context_function <- function(sim_fun) {
   if (identical(sim_fun, sicr::sicr)) {
      if (!exists("standard_context_function", envir = .sicr_batch_cache,
                 inherits = FALSE)) {
         tpl <- .sicr_batch_template(sim_fun)
         fun <- sim_fun
         formals(fun) <- tpl$context_formals
         body(fun) <- tpl$context_body
         environment(fun) <- .sicr_kern_env(environment(sim_fun))
         assign("standard_context_function", fun, envir = .sicr_batch_cache)
      }
      return(get("standard_context_function", envir = .sicr_batch_cache,
                 inherits = FALSE))
   }
   tpl <- .sicr_batch_template(sim_fun)
   fun <- sim_fun
   formals(fun) <- tpl$context_formals
   body(fun) <- tpl$context_body
   environment(fun) <- .sicr_kern_env(environment(sim_fun))
   fun
}

sicr_batch <- function(seeds,
                       ...,
                       sim_fun = NULL,
                       pools_list = NULL,
                       ibnr_prepared_list = NULL,
                       context = NULL) {
   if (is.null(sim_fun)) sim_fun <- sicr::sicr
   if (!is.function(sim_fun)) {
      stop("sim_fun muss eine Funktion sein.", call. = FALSE)
   }
   if (!is.numeric(seeds) || length(seeds) < 1L || anyNA(seeds) ||
       any(!is.finite(seeds))) {
      stop("seeds muss mindestens einen endlichen numerischen Seed enthalten.",
           call. = FALSE)
   }
   if (!is.null(pools_list) &&
       (!is.list(pools_list) || length(pools_list) != length(seeds))) {
      stop("pools_list muss eine Liste mit einem Eintrag je Seed sein.",
           call. = FALSE)
   }
   if (!is.null(ibnr_prepared_list) &&
       (!is.list(ibnr_prepared_list) ||
        length(ibnr_prepared_list) != length(seeds))) {
      stop("ibnr_prepared_list muss eine Liste mit einem Eintrag je Seed sein.",
           call. = FALSE)
   }
   if (!is.null(context) && !is.environment(context)) {
      stop("context muss NULL oder ein Setup-Kontext sein.", call. = FALSE)
   }
   argumente <- list(...)
   argumente$n <- length(seeds)
   argumente$seed <- seeds[[1L]]
   argumente$seeds <- seeds
   argumente$pools_list <- pools_list
   argumente$ibnr_prepared_list <- ibnr_prepared_list
   pflicht <- c("large_claims_list", "first_orig_year", "last_orig_year",
                "pools", "indices", "history")
   if (!is.null(context) && is.environment(context) &&
       is.null(pools_list) && is.null(ibnr_prepared_list) &&
       identical(argumente$summary, FALSE) &&
       identical(argumente$progress, FALSE) &&
       all(pflicht %in% names(argumente)) &&
       .sicr_context_supported_sim(sim_fun)) {
      plan <- tryCatch(
         .sicr_setup_context_plan(context, argumente),
         error = function(e) list(ok = FALSE)
      )
      if (isTRUE(plan$ok)) {
         fun <- .sicr_batch_context_function(sim_fun)
         argumente$.sicr_ctx_bindings <- plan$bindings
         return(do.call(fun, argumente))
      }
   }
   fun <- .sicr_batch_function(sim_fun)
   do.call(fun, argumente)
}

# Setup-Sharing fuer sicr_series() (Issue #63, Schritt 11).
#
# Das Paket-sicr_series() ruft sicr(n = 1, seed = seed - 1 + realisation)
# je Realisation auf und wiederholt damit das komplette sicr()-Setup. Der
# lokale Wrapper nutzt dieselbe AST-gepatchte sicr()-Huelle wie sicr_batch()
# und fuehrt das Setup einmal aus; je Realisation setzt der innere Lauf
# weiterhin exakt set.seed(seed - 1 + realisation). Reduktion auf columns,
# drop_ibnr_claims, rowSums(dims = 2), simplify2array, Attribute und Dimnames
# entsprechen Zeile fuer Zeile dem Paket. Setup-Warnungen werden je Aufruf
# gesammelt und vor jeder Realisation mit unveraenderter Bedingung und
# unveraendertem conditionCall wiederholt; Fehler in der Validierung tragen
# wie im Paket den conditionCall des sicr(n = 1, ...)-Aufrufs. Bei
# progress != FALSE, ungewoehnlichen n/seed-Werten, fehlenden Argumenten oder
# wenn die erwartete sicr()-Struktur nicht gebaut werden kann, ruft der
# Wrapper unveraendert sicr::sicr_series() auf. Paket-Namespace, Defaults und
# Ergebnis-CSVs bleiben unberuehrt.

.sicr_series_condition_call <- quote(
   sicr(n = 1,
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
        seed = seed - 1 + realisation,
        progress = FALSE,
        summary = FALSE,
        detailed_export = TRUE)
)

.sicr_series_patch_prefix <- function(prefix) {
   patch <- function(e) {
      if (!is.call(e)) return(e)
      if (identical(e[[1L]], as.name("<-")) && length(e) >= 3L &&
          is.call(e[[3L]]) && identical(e[[3L]][[1L]], as.name("function"))) {
         return(e)
      }
      if (identical(e[[1L]], as.name("stop")) && length(e) == 2L &&
          is.character(e[[2L]])) {
         return(call("stop", call("simpleError", e[[2L]],
                                  call = as.name("series_condition_call"))))
      }
      if (identical(e[[1L]], as.name("warning")) && length(e) == 2L &&
          is.character(e[[2L]])) {
         return(call("warning", call("simpleWarning", e[[2L]],
                                     call = as.name("series_condition_call"))))
      }
      if (length(e) > 1L) {
         for (j in seq.int(2L, length(e))) {
            if (!is.null(e[[j]]) && is.call(e[[j]])) {
               e[[j]] <- patch(e[[j]])
            }
         }
      }
      e
   }
   lapply(prefix, patch)
}

.sicr_series_function <- function() {
   if (exists("series_function", envir = .sicr_batch_cache,
              inherits = FALSE)) {
      return(get("series_function", envir = .sicr_batch_cache,
                 inherits = FALSE))
   }
   if (!identical(as.character(utils::packageVersion("sicr")), "1.1.1")) {
      stop("sicr-Version ist nicht 1.1.1; Paket-Fallback verwenden.",
           call. = FALSE)
   }
   tpl <- .sicr_batch_template(sicr::sicr)
   b <- tpl$body
   if (!is.call(b) || !identical(b[[1L]], as.name("{"))) {
      stop("sicr_batch()-Huelle hat keinen nachvollziehbaren Koerper.",
           call. = FALSE)
   }
   teile <- as.list(b)[-1L]
   ist_marker <- function(e) {
      is.call(e) && identical(e[[1L]], as.name("<-")) &&
         identical(e[[2L]], as.name(".sicr_batch_progress"))
   }
   marker <- vapply(teile, ist_marker, logical(1L))
   if (sum(marker) != 1L) {
      stop("sicr_batch()-Huelle enthaelt keinen eindeutigen Setup-Marker.",
           call. = FALSE)
   }
   mi <- which(marker)
   if (mi < 2L) {
      stop("sicr_batch()-Huelle enthaelt kein Setup vor dem Marker.",
           call. = FALSE)
   }
   prefix <- .sicr_series_patch_prefix(teile[seq_len(mi - 1L)])
   rest <- teile[mi:length(teile)]
   condition_assignment <- call(
      "<-", as.name("series_condition_call"),
      call("quote", .sicr_series_condition_call)
   )
   setup_init <- quote(.sicr_series_setup_warnings <- list())
   handler <- quote(function(w) {
      .sicr_series_setup_warnings[[length(.sicr_series_setup_warnings) + 1L]] <<- w
      invokeRestart("muffleWarning")
   })
   prefix_call <- as.call(c(as.name("{"), prefix, list(quote(NULL))))
   capture_inner <- as.call(list(
      as.name("withCallingHandlers"), prefix_call, handler
   ))
   names(capture_inner) <- c("", "", "warning")
   error_handler <- quote(function(e) {
      for (.sicr_series_w in .sicr_series_setup_warnings) {
         warning(.sicr_series_w)
      }
      stop(e)
   })
   capture_expr <- as.call(list(
      as.name("tryCatch"), capture_inner,
      error = error_handler
   ))
   loop_idx <- which(vapply(rest, function(e) {
      is.call(e) && identical(e[[1L]], as.name("for"))
   }, logical(1L)))
   if (length(loop_idx) != 1L) {
      stop("sicr_batch()-Huelle enthaelt keine eindeutige Realisationsschleife.",
           call. = FALSE)
   }
   li <- loop_idx
   loop <- rest[[li]]
   loop_body <- loop[[4L]]
   if (!is.call(loop_body) || !identical(loop_body[[1L]], as.name("{"))) {
      stop("sicr_batch()-Schleife hat keinen nachvollziehbaren Koerper.",
           call. = FALSE)
   }
   replay <- quote(for (.sicr_series_w in .sicr_series_setup_warnings) {
      warning(.sicr_series_w)
   })
   loop[[4L]] <- as.call(c(
      as.name("{"), list(replay), as.list(loop_body)[-1L]
   ))
   rest[[li]] <- loop
   neuer_koerper <- as.call(c(
      as.name("{"),
      list(condition_assignment, setup_init, capture_expr),
      rest
   ))
   fun <- sicr::sicr
   formals(fun) <- tpl$formals
   body(fun) <- neuer_koerper
   kern <- .sicr_kern_env(environment(sicr::sicr))
   # Warnungsbedingungen aus generate_annuity_probabilities() behalten den
   # exakten Paket-conditionCall (inklusive Vectorize-Closure und
   # aufrufender Annuitätenvariable); deshalb im Serien-Setup die
   # Paketfunktion statt des warnungsfreien Schnellpfads verwenden.
   kern$generate_annuity_probabilities <- get(
      "generate_annuity_probabilities", envir = asNamespace("sicr"),
      inherits = FALSE
   )
   environment(fun) <- kern
   assign("series_function", fun, envir = .sicr_batch_cache)
   fun
}

.sicr_series_package_call <- function(original_call, caller) {
   if (is.symbol(original_call[[1L]])) {
      fallback_env <- new.env(parent = caller)
      assign(as.character(original_call[[1L]]), sicr::sicr_series,
             envir = fallback_env)
      return(eval(original_call, fallback_env))
   }
   original_call[[1L]] <- sicr::sicr_series
   eval(original_call, caller)
}

sicr_series <- function(n,
                        columns = c("Claim_payments"),
                        drop_ibnr_claims = TRUE,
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
   original_call <- sys.call()
   caller <- parent.frame()
   valid_column_names <- c("Gross_sum", "Reinsurance_sum",
                           "Claim_payments",
                           "Active_annuities_payments",
                           "Future_annuities_payments",
                           "Reinsurance_xl", "Reinsurance_quota_share",
                           "Reserve_class", "Dev_year",
                           "Future_annuities_index1",
                           "Future_annuities_index2",
                           "Future_annuities_index3",
                           "Future_annuities_index4",
                           "Future_annuities_index5",
                           "Random_sampling_index")
   columns_ok <- tryCatch(
      all(columns %in% valid_column_names),
      error = function(e) NA
   )
   if (is.na(columns_ok) || !columns_ok) {
      return(.sicr_series_package_call(original_call, caller))
   }
   if (missing(n) || missing(large_claims_list) ||
       missing(first_orig_year) || missing(last_orig_year) ||
       missing(pools) || missing(indices) || missing(history)) {
      return(.sicr_series_package_call(original_call, caller))
   }
   supported <- tryCatch(
      identical(progress, FALSE) &&
         is.numeric(n) && length(n) == 1L && !is.na(n) &&
         is.finite(n) && n == floor(n) && n >= 1L &&
         is.numeric(seed) && length(seed) == 1L && !is.na(seed) &&
         is.finite(seed) && seed == floor(seed) && seed >= 0 &&
         seed <= .Machine$integer.max - (n - 1),
      error = function(e) FALSE
   )
   if (!supported) {
      return(.sicr_series_package_call(original_call, caller))
   }
   # Die lokalen, aus R-Quelltext geladenen Helfer wuerden in einer frischen
   # R-Sitzung beim ersten Aufruf von JIT (Stufe 3) byte-compiliert; das
   # kostet rund 1,5 s und uebertrifft den Setup-Gewinn. JIT wird daher nur
   # fuer den lokalen Lauf kurz abgeschaltet und anschliessend exakt
   # wiederhergestellt; Paketfunktionen sind bereits byte-compiliert.
   alte_jit <- compiler::enableJIT(0L)
   on.exit(compiler::enableJIT(alte_jit), add = TRUE)
   fun <- tryCatch(.sicr_series_function(), error = function(e) NULL)
   if (is.null(fun)) {
      return(.sicr_series_package_call(original_call, caller))
   }
   seeds <- seed:(seed + n - 1)
   argumente <- list(
      n = length(seeds),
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
      seed = seeds[[1L]],
      progress = FALSE,
      summary = FALSE,
      detailed_export = TRUE,
      seeds = seeds
   )
   sim_results <- do.call(fun, argumente)
   A_list <- list()
   for (realisation in seq_len(n)) {
      sim_result <- sim_results[[realisation]]
      max_index <- ifelse(drop_ibnr_claims, NROW(large_claims_list),
                          NROW(sim_result))
      sim_result <- sim_result[1:max_index, , columns, drop = FALSE]
      sim_result <- rowSums(sim_result, dims = 2)
      A_list[[realisation]] <- sim_result
   }
   result <- simplify2array(A_list)
   attr(result, "last_orig_year") <- last_orig_year
   attr(result, "columns") <- columns
   attr(result, "large_claims_list") <- large_claims_list
   dimnames(result)[[3]] <- seed:(seed + n - 1)
   result
}
