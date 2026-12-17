# Eingabe- und Annahme-Pruefung sowie Reconciliation.
#
# Duenne Validierungsschicht auf unveraendertem sicr 1.1.1. sicr_validate()
# prueft die Eingaben und Annahmen eines Standardlaufs (Jahreszuordnung,
# Exposure-Vollstaendigkeit, G gegen RV-Prioritaet, M/T-Konsistenz und die
# bestehenden sicr-Eingabepruefungen) und liefert einen maschinenlesbaren
# Bericht. Optional wird ein Bericht aus sicr_standard_report() uebergeben;
# dann prueft dieselbe Funktion zusaetzlich die Reconciliation
# Brutto = Zediert + Netto und Zediert = XL + Quote auf den Realisationen und
# Mittelwerten. Es werden keine Eingaben korrigiert und keine Defaults
# geaendert; Fehler werden nur gemeldet, nicht still behoben.
#
# Issue #63, Schritt 1: Erfolgreiche Basispruefungen und bestandene
# Einzelpruefungen werden je exakter Eingabe memoisiert (gemeinsamer Cache in
# Simulation.R); ungueltige Eingaben laufen immer erneut durch die Pruefung
# und melden sich unveraendert.

if (!exists(".sicr_memo_get", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "Simulation.R"))
}

.v_check_row <- function(check, area, severity, passed, observed = "",
                         expected = "", message = "") {
   if (!is.logical(passed) || length(passed) != 1L || is.na(passed)) {
      passed <- FALSE
   }
   fmt <- function(x) {
      if (length(x) == 0L) return("")
      paste(as.character(x), collapse = ";")
   }
   data.frame(
      check = as.character(check),
      area = as.character(area),
      severity = as.character(severity),
      passed = as.logical(passed),
      observed = fmt(observed),
      expected = fmt(expected),
      message = fmt(message),
      stringsAsFactors = FALSE
   )
}

.v_fmt_num <- function(x) {
   if (length(x) != 1L || is.na(x)) return("NA")
   format(x, scientific = FALSE, trim = TRUE, digits = 12)
}

.v_is_int_scalar <- function(x) {
   is.numeric(x) && length(x) == 1L && !is.na(x) && is.finite(x) &&
      x == floor(x)
}

.v_is_num_scalar <- function(x) {
   is.numeric(x) && length(x) == 1L && !is.na(x) && is.finite(x)
}

.v_is_int_vector <- function(x) {
   is.numeric(x) && length(x) >= 1L && all(!is.na(x)) &&
      all(is.finite(x)) && all(x == floor(x))
}

.v_default <- function(x, y) {
   if (is.null(x)) y else x
}

.v_run_ok <- function(expr) {
   out <- character(0)
   ok <- tryCatch({
      out <- utils::capture.output({
         value <- force(expr)
      })
      isTRUE(value)
   }, error = function(e) {
      out <<- c(out, conditionMessage(e))
      FALSE
   })
   list(ok = ok, output = trimws(paste(out[nzchar(trimws(out))],
                                       collapse = " | ")))
}

.v_join_messages <- function(...) {
   x <- c(...)
   x <- x[nzchar(x)]
   paste(unique(x), collapse = " | ")
}

.v_chr <- function(x, default = "") {
   if (length(x) == 0L || is.null(x)) return(default)
   if (length(x) > 1L) return(paste(as.character(x), collapse = ";"))
   if (is.na(x)) return(default)
   as.character(x)
}

.v_base_checks <- function(base) {
   rows <- list()
   add <- function(...) {
      rows[[length(rows) + 1L]] <<- .v_check_row(...)
   }

   if (!is.list(base) || length(base) == 0L) {
      add("base_struktur", "parameter", "error", FALSE,
          observed = class(base)[1L], expected = "benannte Liste",
          message = "base muss eine benannte Liste sein.")
      return(rows)
   }

   required <- c("claims_data", "historic_indices", "first_orig_year",
                 "last_orig_year", "threshold", "reserve_classes",
                 "index_year", "years_for_pools",
                 "start_of_tail", "end_of_tail")
   fehlt <- required[vapply(required, function(nm) is.null(base[[nm]]),
                            logical(1L))]
   add("parameter_pflichtfelder", "parameter", "error", length(fehlt) == 0L,
       observed = if (length(fehlt)) paste(fehlt, collapse = ",") else "vollstaendig",
       expected = paste(required, collapse = ","),
       message = if (length(fehlt)) {
          paste("base fehlt:", paste(fehlt, collapse = ", "))
       } else "")

   allowed <- c("claims_data", "historic_indices", "first_orig_year",
                "last_orig_year", "threshold", "reserve_classes",
                "pool_of_annuities", "index_year", "years_for_pools",
                "start_of_tail", "end_of_tail",
                "expected_year_of_growing_large", "index_gross_future",
                "index_re_future", "lower_outlier_limit",
                "upper_outlier_limit", "years_for_ibnr_pools", "exposure",
                "active_annuities", "age_shift", "mortality", "reinsurance",
                "history_column")
   unbekannt <- setdiff(names(base), allowed)
   add("parameter_unbekannte_felder", "parameter", "error",
       length(unbekannt) == 0L,
       observed = if (length(unbekannt)) paste(unbekannt, collapse = ",") else "keine",
       expected = "nur bekannte Konfigurationsfelder",
       message = if (length(unbekannt)) {
          paste("Unbekannte Parameter in base:",
                paste(unbekannt, collapse = ", "))
       } else "")

   first <- base$first_orig_year
   last <- base$last_orig_year
   first_ok <- .v_is_int_scalar(first)
   last_ok <- .v_is_int_scalar(last)
   add("parameter_first_orig_year", "parameter", "error", first_ok,
       observed = .v_chr(first), expected = "ganze Zahl",
       message = if (!first_ok) "first_orig_year muss eine ganze Zahl sein." else "")
   add("parameter_last_orig_year", "parameter", "error", last_ok,
       observed = .v_chr(last), expected = "ganze Zahl",
       message = if (!last_ok) "last_orig_year muss eine ganze Zahl sein." else "")
   jahre_ok <- first_ok && last_ok && as.integer(first) <= as.integer(last)
   add("parameter_jahresbereich", "parameter", "error", jahre_ok,
       observed = paste(.v_chr(first), .v_chr(last), sep = ".."),
       expected = "first_orig_year <= last_orig_year",
       message = if (!jahre_ok) {
          "first_orig_year muss hoechstens last_orig_year sein."
       } else "")
   first_i <- if (first_ok) as.integer(first) else NA_integer_
   last_i <- if (last_ok) as.integer(last) else NA_integer_

   threshold <- base$threshold
   threshold_ok <- .v_is_num_scalar(threshold) && threshold > 0
   add("parameter_threshold", "parameter", "error", threshold_ok,
       observed = .v_chr(threshold), expected = "endliche positive Zahl (G)",
       message = if (!threshold_ok) {
          "threshold (G) muss eine endliche positive Zahl sein."
       } else "")

   rc <- base$reserve_classes
   rc_ok <- is.numeric(rc) && length(rc) >= 1L && all(!is.na(rc)) &&
      all(is.finite(rc)) && all(rc >= 0) &&
      (length(rc) == 1L || all(diff(rc) > 0))
   add("parameter_reserveklassen", "parameter", "error", rc_ok,
       observed = if (is.null(rc)) "NULL" else paste(rc, collapse = ";"),
       expected = "streng aufsteigende, nichtnegative endliche Grenzen",
       message = if (!rc_ok) {
          "reserve_classes muss streng aufsteigende, nichtnegative Grenzen enthalten."
       } else "")

   expected_year <- .v_default(base$expected_year_of_growing_large, 3L)
   expected_ok <- .v_is_int_scalar(expected_year) && expected_year >= 1
   add("parameter_expected_year", "parameter", "error", expected_ok,
       observed = .v_chr(expected_year), expected = "ganze Zahl >= 1",
       message = if (!expected_ok) {
          "expected_year_of_growing_large muss eine ganze Zahl >= 1 sein."
       } else "")

   igf <- .v_default(base$index_gross_future, 0)
   irf <- .v_default(base$index_re_future, 0)
   future_ok <- .v_is_num_scalar(igf) && .v_is_num_scalar(irf) &&
      igf > -1 && irf > -1
   add("parameter_index_future", "parameter", "error", future_ok,
       observed = paste(.v_chr(igf), .v_chr(irf), sep = ";"),
       expected = "endliche Zahlen > -1",
       message = if (!future_ok) {
          "index_gross_future und index_re_future muessen endliche Zahlen > -1 sein."
       } else "")

   lower <- .v_default(base$lower_outlier_limit, -Inf)
   upper <- .v_default(base$upper_outlier_limit, Inf)
   outlier_ok <- is.numeric(lower) && length(lower) == 1L && !is.na(lower) &&
      is.numeric(upper) && length(upper) == 1L && !is.na(upper) &&
      lower <= upper
   add("parameter_outlier_limits", "parameter", "error", outlier_ok,
       observed = paste(.v_chr(lower), .v_chr(upper), sep = ";"),
       expected = "Zahlen ohne NA, lower <= upper",
       message = if (!outlier_ok) {
          "lower_outlier_limit muss <= upper_outlier_limit sein."
       } else "")

   years_pools <- base$years_for_pools
   yp_ok <- !is.null(years_pools) && .v_is_int_vector(years_pools)
   add("parameter_years_for_pools", "parameter", "error", yp_ok,
       observed = if (is.null(years_pools)) "NULL" else .v_chr(years_pools),
       expected = "nichtleerer Vektor ganzer Kalenderjahre",
       message = if (!yp_ok) {
          "years_for_pools muss ein nichtleerer Vektor ganzer Jahre sein."
       } else "")
   years_ibnr <- base$years_for_ibnr_pools
   yi_ok <- is.null(years_ibnr) || .v_is_int_vector(years_ibnr)
   add("parameter_years_for_ibnr_pools", "parameter", "error", yi_ok,
       observed = if (is.null(years_ibnr)) "NULL" else .v_chr(years_ibnr),
       expected = "NULL oder Vektor ganzer Kalenderjahre",
       message = if (!yi_ok) {
          "years_for_ibnr_pools muss NULL oder ein Vektor ganzer Jahre sein."
       } else "")

   # --- M/T-Konsistenz -----------------------------------------------------
   start_tail <- base$start_of_tail
   end_tail <- base$end_of_tail
   start_ok <- .v_is_int_scalar(start_tail)
   end_ok <- .v_is_int_scalar(end_tail)
   mt_typgroesse <- start_ok && end_ok
   add("mt_parameter", "m_t", "error", mt_typgroesse,
       observed = paste("start_of_tail=", .v_chr(start_tail),
                        ", end_of_tail=", .v_chr(end_tail), sep = ""),
       expected = "ganze Zahlen fuer start_of_tail (= M + 1) und end_of_tail (= T)",
       message = if (!mt_typgroesse) {
          "start_of_tail und end_of_tail muessen ganze Zahlen sein."
       } else "")
   mt_ordnung <- mt_typgroesse && start_tail >= 3 &&
      end_tail >= start_tail
   add("mt_reihenfolge", "m_t", "error", mt_ordnung,
       observed = if (mt_typgroesse) {
          sprintf("M=%d, start_of_tail=%d, T=%d",
                  as.integer(start_tail) - 1L, as.integer(start_tail),
                  as.integer(end_tail))
       } else "ungueltig",
       expected = "3 <= start_of_tail <= end_of_tail (M = start_of_tail - 1)",
       message = if (!mt_ordnung) {
          "M/T inkonsistent: start_of_tail muss >= 3 und <= end_of_tail sein."
       } else "")
   mt_horizont <- mt_typgroesse && end_tail <= 250
   add("mt_horizont", "m_t", "error", mt_horizont,
       observed = .v_chr(end_tail), expected = "T <= 250",
       message = if (!mt_horizont) {
          "end_of_tail ueberschreitet den sicr-Zukunftshorizont von 250 Jahren."
       } else "")

   future_annuities_active <- !is.null(base$pool_of_annuities) &&
      is.data.frame(base$pool_of_annuities) &&
      nrow(base$pool_of_annuities) > 0L &&
      !is.null(base$age_shift) && !is.null(base$mortality)
   mt_annuity_ok <- !(future_annuities_active && mt_typgroesse &&
                         end_tail > 121)
   add("mt_annuitaeten_horizont", "m_t", "warning", mt_annuity_ok,
       observed = .v_chr(end_tail),
       expected = "T <= 121 bei aktiver kuenftiger Rentenprognose",
       message = if (!mt_annuity_ok) {
          paste("Bei aktiver kuenftiger Rentenprognose schreibt sicr neue",
                "Renten bis Abwicklungsjahr T + 129; T > 121 kann den",
                "250-Jahres-Horizont ueberschreiten.")
       } else "")

   # --- Jahreszuordnung ----------------------------------------------------
   claims <- base$claims_data
   claims_ok <- is.data.frame(claims) &&
      all(c("Claim_id", "Origin_year", "Calendar_year") %in% names(claims))
   if (!claims_ok) {
      add("jahreszuordnung_claims_data", "jahreszuordnung", "error", FALSE,
          observed = if (is.data.frame(claims)) {
             paste(names(claims), collapse = ",")
          } else class(claims)[1L],
          expected = "claims_data mit Claim_id, Origin_year, Calendar_year",
          message = "Jahreszuordnung claims_data nicht pruefbar: Spalten fehlen.")
   } else {
      ids <- as.character(claims$Claim_id)
      oy <- claims$Origin_year
      cy <- claims$Calendar_year
      typ_ok <- .v_is_int_vector(oy) && .v_is_int_vector(cy) &&
         !anyNA(ids) && all(nzchar(ids)) && nrow(claims) >= 1L
      ein_origin <- typ_ok && !any(vapply(split(oy, ids), function(z) {
         length(unique(z)) != 1L
      }, logical(1L)))
      eindeutig <- !anyDuplicated(claims[, c("Claim_id", "Calendar_year"),
                                        drop = FALSE])
      werte_ok <- typ_ok && all(cy >= oy) && all(oy <= last_i) &&
         all(cy <= last_i)
      chronologie <- typ_ok && !any(vapply(split(cy, ids), function(z) {
         length(z) > 1L && is.unsorted(z, strictly = FALSE)
      }, logical(1L)))
      passed <- typ_ok && ein_origin && eindeutig && werte_ok &&
         chronologie
      meldung <- .v_join_messages(
         if (!typ_ok) "Origin_year/Calendar_year muessen ganze Jahre ohne NA sein." else "",
         if (!ein_origin) "Jede Claim_id braucht genau ein Origin_year." else "",
         if (!eindeutig) "Claim_id und Calendar_year muessen eindeutig sein." else "",
         if (!werte_ok) "Es gilt Origin_year <= Calendar_year <= last_orig_year." else "",
         if (!chronologie) "Die Kalenderjahre je Claim_id muessen aufsteigend sein." else ""
      )
      add("jahreszuordnung_claims_data", "jahreszuordnung", "error", passed,
          observed = sprintf("n=%d, eindeutige Claim_ids=%d",
                             nrow(claims), length(unique(ids))),
          expected = paste("ein Origin_year je Claim_id, eindeutige Jahre,",
                           "Origin <= Kalender <= last, chronologisch"),
          message = meldung)
   }

   hist <- base$historic_indices
   hist_ok <- is.data.frame(hist) && "Calendar_year" %in% names(hist) &&
      .v_is_int_vector(hist$Calendar_year)
   hist_years <- if (hist_ok) hist$Calendar_year else integer(0)
   hist_ordnung <- hist_ok && !is.unsorted(hist_years, strictly = TRUE)
   hist_luecken <- hist_ok && length(hist_years) >= 2L &&
      any(diff(hist_years) != 1L)
   hist_bereich <- hist_ok && first_ok && last_ok &&
      min(hist_years) <= first_i && max(hist_years) == last_i
   hist_passed <- hist_ok && hist_ordnung && !hist_luecken && hist_bereich
   hist_msg <- .v_join_messages(
      if (!hist_ok) "historic_indices braucht ganzzahlige Calendar_year-Werte." else "",
      if (hist_ok && !hist_ordnung) {
         "historic_indices$Calendar_year ist nicht streng aufsteigend sortiert."
      } else "",
      if (hist_luecken) "historic_indices$Calendar_year hat Luecken." else "",
      if (hist_ok && first_ok && last_ok && !hist_bereich) {
         "historic_indices muss spaetestens bei first_orig_year beginnen und in last_orig_year enden."
      } else ""
   )
   add("jahreszuordnung_historic_indices", "jahreszuordnung", "error",
       hist_passed,
       observed = if (hist_ok) {
          sprintf("n=%d, Bereich=%d..%d", length(hist_years),
                  min(hist_years), max(hist_years))
       } else "ungueltig",
       expected = sprintf("lueckenlos aufsteigend von <= %s bis %s",
                          .v_chr(first_i), .v_chr(last_i)),
       message = hist_msg)

   exposure <- base$exposure
   if (is.null(exposure)) {
      add("jahreszuordnung_exposure", "jahreszuordnung", "info", TRUE,
          observed = "NULL", expected = "NULL oder aufsteigende Jahrgaenge",
          message = "exposure = NULL: Jahreszuordnung nicht anwendbar.")
   } else {
      exp_struktur <- is.data.frame(exposure) &&
         "Origin_year" %in% names(exposure) &&
         .v_is_int_vector(exposure$Origin_year)
      if (!exp_struktur) {
         add("jahreszuordnung_exposure", "jahreszuordnung", "error", FALSE,
             observed = if (is.data.frame(exposure)) {
                paste(names(exposure), collapse = ",")
             } else class(exposure)[1L],
             expected = "data.frame mit ganzzahligem Origin_year",
             message = "exposure$Origin_year fehlt oder ist nicht ganzzahlig.")
      } else {
         exp_sorted <- !is.unsorted(exposure$Origin_year, strictly = TRUE)
         exp_expected_ok <- first_ok && last_ok
         exp_bereich <- exp_expected_ok &&
            identical(sort(as.integer(exposure$Origin_year)),
                      seq.int(first_i, last_i))
         exp_msg <- .v_join_messages(
            if (!exp_sorted) {
               "exposure ist nicht streng aufsteigend nach Origin_year sortiert."
            } else "",
            if (exp_expected_ok && !exp_bereich) {
               "exposure muss genau die Jahre first_orig_year..last_orig_year enthalten."
            } else ""
         )
         add("jahreszuordnung_exposure", "jahreszuordnung", "error",
             exp_sorted && (!exp_expected_ok || exp_bereich),
             observed = sprintf("n=%d, Bereich=%d..%d", nrow(exposure),
                                min(exposure$Origin_year),
                                max(exposure$Origin_year)),
             expected = sprintf("streng aufsteigend, genau %s..%s",
                                .v_chr(first_i), .v_chr(last_i)),
             message = exp_msg)
      }
   }

   reins <- base$reinsurance
   if (is.null(reins)) {
      add("jahreszuordnung_reinsurance", "jahreszuordnung", "info", TRUE,
          observed = "NULL", expected = "NULL oder aufsteigende Jahrgaenge",
          message = "reinsurance = NULL: Jahreszuordnung nicht anwendbar.")
   } else if (!is.data.frame(reins) || !("Origin_year" %in% names(reins)) ||
              !.v_is_int_vector(reins$Origin_year)) {
      add("jahreszuordnung_reinsurance", "jahreszuordnung", "error", FALSE,
          observed = if (is.data.frame(reins)) {
             paste(names(reins), collapse = ",")
          } else class(reins)[1L],
          expected = "data.frame mit ganzzahligem Origin_year",
          message = "reinsurance$Origin_year fehlt oder ist nicht ganzzahlig.")
   } else {
      re_sorted <- !is.unsorted(reins$Origin_year, strictly = TRUE)
      re_bereich <- first_ok && last_ok &&
         identical(sort(as.integer(reins$Origin_year)),
                   seq.int(first_i, last_i))
      re_msg <- .v_join_messages(
         if (!re_sorted) {
            "reinsurance ist nicht streng aufsteigend nach Origin_year sortiert."
         } else "",
         if (first_ok && last_ok && !re_bereich) {
            "reinsurance muss genau die Jahre first_orig_year..last_orig_year enthalten."
         } else ""
      )
      add("jahreszuordnung_reinsurance", "jahreszuordnung", "error",
          re_sorted && re_bereich,
          observed = sprintf("n=%d, Bereich=%d..%d", nrow(reins),
                             min(reins$Origin_year), max(reins$Origin_year)),
          expected = sprintf("streng aufsteigend, genau %s..%s",
                             .v_chr(first_i), .v_chr(last_i)),
          message = re_msg)
   }

   index_year <- base$index_year
   iy_scalar <- .v_is_int_scalar(index_year)
   if (hist_ok && length(hist_years) && iy_scalar) {
      iy_min <- min(hist_years)
      iy_max <- max(hist_years) + 250L
      iy_ok <- as.integer(index_year) >= iy_min &&
         as.integer(index_year) <= iy_max
      iy_obs <- sprintf("%d (Bereich %d..%d)", as.integer(index_year),
                        iy_min, iy_max)
   } else {
      iy_ok <- FALSE
      iy_obs <- .v_chr(index_year)
   }
   add("jahreszuordnung_index_year", "jahreszuordnung", "error", iy_ok,
       observed = iy_obs,
       expected = "ganzes Jahr im erweiterten Indexbereich min(hist)..max(hist)+250",
       message = if (!iy_ok) {
          "index_year muss ein ganzes Jahr im erweiterten Indexbereich sein."
       } else "")

   # --- Exposure-Vollstaendigkeit -----------------------------------------
   if (is.null(exposure)) {
      add("exposure_vollstaendig", "exposure", "info", TRUE,
          observed = "NULL", expected = "first_orig_year..last_orig_year oder NULL",
          message = paste("exposure = NULL: sicr nimmt eine konstante Exposure = 1 an;",
                          "der Default bleibt unveraendert."))
      add("exposure_werte", "exposure", "info", TRUE,
          observed = "NULL", expected = "endlich und positiv",
          message = "exposure = NULL: Wertepruefung nicht anwendbar.")
   } else if (!is.data.frame(exposure) ||
              !all(c("Origin_year", "Exposure") %in% names(exposure))) {
      add("exposure_vollstaendig", "exposure", "error", FALSE,
          observed = if (is.data.frame(exposure)) {
             paste(names(exposure), collapse = ",")
          } else class(exposure)[1L],
          expected = "data.frame mit Origin_year und Exposure",
          message = "exposure braucht die Spalten Origin_year und Exposure.")
      add("exposure_werte", "exposure", "error", FALSE,
          observed = "nicht pruefbar", expected = "endlich und positiv",
          message = "exposure-Werte nicht pruefbar: Spalten fehlen.")
   } else {
      exp_years <- exposure$Origin_year
      exp_jahre_ok <- .v_is_int_vector(exp_years)
      exp_erwartet <- if (first_ok && last_ok) seq.int(first_i, last_i) else integer(0)
      exp_dub <- if (exp_jahre_ok) anyDuplicated(exp_years) else 0L
      exp_fehlt <- if (exp_jahre_ok && length(exp_erwartet)) {
         setdiff(exp_erwartet, exp_years)
      } else integer(0)
      exp_extra <- if (exp_jahre_ok) {
         setdiff(exp_years, exp_erwartet)
      } else integer(0)
      exp_werte <- exposure$Exposure
      exp_werte_ok <- is.numeric(exp_werte) &&
         all(!is.na(exp_werte)) && all(is.finite(exp_werte)) &&
         all(exp_werte > 0)
      exp_ok <- is.data.frame(exposure) && exp_jahre_ok &&
         exp_dub == 0L && length(exp_fehlt) == 0L &&
         length(exp_extra) == 0L && length(exp_erwartet) > 0L
      exp_msg <- .v_join_messages(
         if (!exp_jahre_ok) "exposure$Origin_year muss ganze Jahre ohne NA enthalten." else "",
         if (exp_dub > 0L) paste("exposure hat doppelte Origin_year-Eintraege:",
                                 paste(unique(exp_years[duplicated(exp_years)]),
                                       collapse = ",")) else "",
         if (length(exp_fehlt)) paste("exposure fehlen Jahre:",
                                      paste(exp_fehlt, collapse = ",")) else "",
         if (length(exp_extra)) paste("exposure enthaelt zusaetzliche Jahre:",
                                      paste(exp_extra, collapse = ",")) else ""
      )
      add("exposure_vollstaendig", "exposure", "error", exp_ok,
          observed = if (exp_jahre_ok) {
             sprintf("n=%d, Bereich=%d..%d", nrow(exposure),
                     min(exp_years), max(exp_years))
          } else "ungueltig",
          expected = sprintf("genau %s..%s ohne Dubletten",
                             .v_chr(first_i), .v_chr(last_i)),
          message = exp_msg)
      add("exposure_werte", "exposure", "error", exp_werte_ok,
          observed = if (is.numeric(exp_werte) && length(exp_werte)) {
             sprintf("min=%s, max=%s", .v_fmt_num(min(exp_werte, na.rm = TRUE)),
                     .v_fmt_num(max(exp_werte, na.rm = TRUE)))
          } else "ungueltig",
          expected = "endlich und > 0",
          message = if (!exp_werte_ok) {
             "exposure$Exposure muss endliche positive Werte enthalten."
          } else "")
   }

   # --- G gegen RV-Prioritaet ---------------------------------------------
   if (is.null(reins)) {
      add("g_vs_rv_prioritaet", "g_vs_rv", "warning", TRUE,
          observed = "keine Rueckversicherung",
          expected = "G < minimale Prioritaet aktiver XL-Jahre",
          message = "reinsurance = NULL: keine RV-Prioritaet zu pruefen.")
   } else if (!is.data.frame(reins) ||
              !all(c("Priority", "Limit") %in% names(reins))) {
      add("g_vs_rv_prioritaet", "g_vs_rv", "error", FALSE,
          observed = if (is.data.frame(reins)) {
             paste(names(reins), collapse = ",")
          } else class(reins)[1L],
          expected = "reinsurance mit Priority und Limit",
          message = "G gegen RV-Prioritaet nicht pruefbar: Priority oder Limit fehlt.")
   } else if (!is.numeric(reins$Priority) || !is.numeric(reins$Limit)) {
      add("g_vs_rv_prioritaet", "g_vs_rv", "error", FALSE,
          observed = "nicht numerisch", expected = "reinsurance mit Priority und Limit",
          message = "G gegen RV-Prioritaet nicht pruefbar: Priority/Limit nicht numerisch.")
   } else {
      werte_ok <- all(!is.na(reins$Priority)) && all(is.finite(reins$Priority)) &&
         all(!is.na(reins$Limit)) && all(is.finite(reins$Limit)) &&
         all(reins$Priority >= 0) && all(reins$Limit >= 0)
      add("reinsurance_werte", "g_vs_rv", "error", werte_ok,
          observed = sprintf("Priority min=%s, Limit min=%s",
                             .v_fmt_num(min(reins$Priority)),
                             .v_fmt_num(min(reins$Limit))),
          expected = "Priority und Limit endlich und >= 0",
          message = if (!werte_ok) {
             "reinsurance$Priority und reinsurance$Limit muessen endlich und >= 0 sein."
          } else "")
      if (!werte_ok) {
         add("g_vs_rv_prioritaet", "g_vs_rv", "error", FALSE,
             observed = "ungueltige Priority/Limit-Werte",
             expected = "G < minimale Prioritaet aktiver XL-Jahre",
             message = "G gegen RV-Prioritaet nicht pruefbar: Priority/Limit ungueltig.")
      } else {
         aktiv <- reins$Limit > 0
         if (!any(aktiv)) {
            add("g_vs_rv_prioritaet", "g_vs_rv", "warning", TRUE,
                observed = "keine aktive XL-Stufe (Limit = 0)",
                expected = "G < minimale Prioritaet aktiver XL-Jahre",
                message = "Keine aktive XL-Prioritaet vorhanden.")
         } else {
            prios <- reins$Priority[aktiv]
            yrs <- reins$Origin_year[aktiv]
            min_prio <- min(prios)
            min_year <- if (length(yrs)) yrs[which(prios == min_prio)[1L]] else NA
            g_ok <- .v_is_num_scalar(threshold) && threshold < min_prio
            add("g_vs_rv_prioritaet", "g_vs_rv", "warning", g_ok,
                observed = sprintf("G=%s, min. Prioritaet=%s (Origin_year %s)",
                                   .v_chr(threshold), .v_fmt_num(min_prio),
                                   .v_chr(min_year)),
                expected = "G < minimale Prioritaet aktiver XL-Jahre",
                message = if (!g_ok) {
                   paste("G liegt nicht unter der minimalen RV-Prioritaet",
                         "(Paper D.2.2); keine stille Korrektur, bitte G oder",
                         "RV-Prioritaet pruefen.")
                } else "")
         }
      }
   }

   # --- bestehende sicr-Eingabepruefungen --------------------------------
   run_existing <- function(check, area, expr, fail_message = "") {
      res <- .v_run_ok(expr)
      add(check, area, "error", res$ok,
          observed = if (res$ok) "TRUE" else "FALSE",
          expected = "TRUE",
          message = if (res$ok) "" else {
             .v_join_messages(fail_message, res$output)
          })
      invisible(res$ok)
   }

   have_years <- first_ok && last_ok
   run_existing(
      "eingabe_claims_data", "eingabe",
      if (have_years) sicr_memo_claims_data_ok(claims, last_i) else stop("Jahresbereich ungueltig.")
   )
   run_existing(
      "eingabe_historic_indices", "eingabe",
      if (have_years) {
         sicr_memo_historic_indices_ok(hist, first_i, last_i)
      } else stop("Jahresbereich ungueltig.")
   )
   run_existing(
      "eingabe_exposure", "eingabe",
      if (have_years) sicr_memo_exposure_ok(exposure, first_i, last_i) else stop("Jahresbereich ungueltig.")
   )
   run_existing(
      "eingabe_pool_of_annuities", "eingabe",
      sicr_memo_pool_of_annuities_ok(base$pool_of_annuities)
   )
   run_existing(
      "eingabe_active_annuities", "eingabe",
      if (have_years) {
         sicr_memo_active_annuities_ok(base$active_annuities, last_i)
      } else stop("Jahresbereich ungueltig.")
   )
   run_existing(
      "eingabe_age_shift", "eingabe",
      sicr_memo_age_shift_ok(base$age_shift)
   )
   run_existing(
      "eingabe_mortality", "eingabe",
      sicr_memo_mortality_ok(base$mortality)
   )

   idx_build <- list(ok = FALSE, idx = NULL, output = "nicht gebaut")
   if (have_years && is.data.frame(hist)) {
      idx_build <- tryCatch({
         out <- character(0)
         idx <- NULL
         out <- utils::capture.output({
            expanded <- sicr::expand_historic_indices(
               hist,
               first_orig_year = first_i,
               last_orig_year = last_i,
               index_gross_future = .v_default(base$index_gross_future, 0),
               index_re_future = .v_default(base$index_re_future, 0)
            )
            idx <- sicr::add_transition_factor(expanded,
                                               index_year = base$index_year)
         })
         list(ok = TRUE, idx = idx,
              output = trimws(paste(out[nzchar(trimws(out))], collapse = " | ")))
      }, error = function(e) {
         list(ok = FALSE, idx = NULL, output = conditionMessage(e))
      })
   }
   if (!idx_build$ok) {
      add("eingabe_indices", "eingabe", "error", FALSE,
          observed = "Fehler beim Erweitern/Indexieren", expected = "TRUE",
          message = .v_join_messages(
             "indices (erweitert) nicht pruefbar/ungueltig.",
             idx_build$output
          ))
   } else {
      run_existing(
         "eingabe_indices", "eingabe",
         sicr_memo_indices_ok(idx_build$idx, first_i, last_i)
      )
   }

   if (is.null(reins)) {
      add("eingabe_reinsurance", "eingabe", "info", TRUE,
          observed = "NULL", expected = "NULL oder gueltige RV-Tabelle",
          message = "reinsurance = NULL: bestehende Eingabepruefung nicht anwendbar.")
      add("eingabe_reinsurance_limit", "eingabe", "info", TRUE,
          observed = "NULL", expected = "Spalte Limit bei RV-Daten",
          message = "reinsurance = NULL: nicht anwendbar.")
      add("eingabe_reinsurance_aad_aal", "eingabe", "info", TRUE,
          observed = "NULL", expected = "keine AAD/AAL-Spalten",
          message = "reinsurance = NULL: nicht anwendbar.")
   } else {
      if (idx_build$ok && have_years) {
         run_existing(
            "eingabe_reinsurance", "eingabe",
            sicr_memo_reinsurance_ok(reins, idx_build$idx, first_i, last_i)
         )
      } else {
         add("eingabe_reinsurance", "eingabe", "error", FALSE,
             observed = "nicht pruefbar", expected = "TRUE",
             message = "reinsurance nicht pruefbar: indices oder Jahresbereich ungueltig.")
      }
      has_limit <- is.data.frame(reins) && "Limit" %in% names(reins)
      add("eingabe_reinsurance_limit", "eingabe", "error", has_limit,
          observed = if (is.data.frame(reins)) {
             paste(names(reins), collapse = ",")
          } else class(reins)[1L],
          expected = "reinsurance enthaelt die Spalte Limit",
          message = if (!has_limit) {
             "reinsurance$Limit fehlt (E-F07); sicr 1.1.1 verlangt die Spalte nicht."
          } else "")
      aad_aal <- if (is.data.frame(reins)) {
         grep("^(AAD|AAL)([_. -]|$)|aggregate.*(deduct|limit)|annual.*(deduct|limit)",
              names(reins), ignore.case = TRUE, value = TRUE)
      } else character(0)
      add("eingabe_reinsurance_aad_aal", "eingabe", "error",
          length(aad_aal) == 0L,
          observed = if (length(aad_aal)) paste(aad_aal, collapse = ",") else "keine",
          expected = "keine AAD/AAL-Spalten (in sicr 1.1.1 nicht implementiert)",
          message = if (length(aad_aal)) {
             paste("AAD/AAL-Spalten werden von sicr 1.1.1 nicht angewendet:",
                   paste(aad_aal, collapse = ", "))
          } else "")
   }

   rows
}

.v_reconcile_identity <- function(df, lhs, rhs, check, label, tolerance,
                                   expected_text) {
   if (!is.data.frame(df) || !all(c(lhs, rhs) %in% names(df))) {
      return(.v_check_row(
         check, "reconciliation", "error", FALSE,
         observed = if (is.data.frame(df)) {
            paste(names(df), collapse = ",")
         } else {
            .v_chr(class(df)[1L], "NULL")
         },
         expected = expected_text,
         message = sprintf("%s: Tabelle oder Spalten fehlen (%s = %s).",
                           label, lhs, paste(rhs, collapse = " + "))
      ))
   }
   if (nrow(df) == 0L) {
      return(.v_check_row(
         check, "reconciliation", "error", FALSE,
         observed = "0 Zeilen", expected = expected_text,
         message = sprintf("%s: Tabelle ist leer.", label)
      ))
   }
   vals <- lapply(c(lhs, rhs), function(nm) as.numeric(df[[nm]]))
   names(vals) <- c(lhs, rhs)
   if (any(vapply(vals, function(x) any(!is.finite(x)), logical(1L)))) {
      return(.v_check_row(
         check, "reconciliation", "error", FALSE,
         observed = "nicht endliche Werte", expected = expected_text,
         message = sprintf("%s: nicht endliche Werte in %s.", label,
                           paste(c(lhs, rhs), collapse = "/"))
      ))
   }
   lhs_v <- vals[[lhs]]
   rhs_sum <- Reduce(`+`, vals[rhs])
   err <- lhs_v - rhs_sum
   scale <- pmax(1, abs(lhs_v), abs(rhs_sum))
   max_abs <- max(abs(err))
   max_rel <- max(abs(err) / scale)
   passed <- all(abs(err) <= tolerance * scale)
   .v_check_row(
      check, "reconciliation", "error", passed,
      observed = sprintf("n=%d, max_abs_fehler=%s, max_rel_fehler=%s",
                         nrow(df), .v_fmt_num(max_abs), .v_fmt_num(max_rel)),
      expected = sprintf("%s (Toleranz %s relativ)", expected_text,
                         .v_fmt_num(tolerance)),
      message = if (!passed) {
         sprintf("%s verletzt: %s = %s (max. Abweichung %s).",
                 label, lhs, paste(rhs, collapse = " + "),
                 .v_fmt_num(max_abs))
      } else ""
   )
}

.v_reconcile_mean <- function(df, check, label, tolerance, expected_text) {
   cols <- c("gross_mean", "ceded_mean", "net_mean")
   if (!is.data.frame(df) || !all(cols %in% names(df))) {
      return(.v_check_row(
         check, "reconciliation", "error", FALSE,
         observed = if (is.data.frame(df)) {
            paste(names(df), collapse = ",")
         } else .v_chr(class(df)[1L], "NULL"),
         expected = expected_text,
         message = sprintf("%s: Tabelle oder Mittelwertspalten fehlen.", label)
      ))
   }
   if (nrow(df) == 0L) {
      return(.v_check_row(
         check, "reconciliation", "error", FALSE,
         observed = "0 Zeilen", expected = expected_text,
         message = sprintf("%s: Tabelle ist leer.", label)
      ))
   }
   vals <- lapply(cols, function(nm) as.numeric(df[[nm]]))
   if (any(vapply(vals, function(x) any(!is.finite(x)), logical(1L)))) {
      return(.v_check_row(
         check, "reconciliation", "error", FALSE,
         observed = "nicht endliche Werte", expected = expected_text,
         message = sprintf("%s: nicht endliche Mittelwerte.", label)
      ))
   }
   err <- vals[[1L]] - (vals[[2L]] + vals[[3L]])
   scale <- pmax(1, abs(vals[[1L]]), abs(vals[[2L]] + vals[[3L]]))
   passed <- all(abs(err) <= tolerance * scale)
   .v_check_row(
      check, "reconciliation", "error", passed,
      observed = sprintf("n=%d, max_abs_fehler=%s, max_rel_fehler=%s",
                         nrow(df), .v_fmt_num(max(abs(err))),
                         .v_fmt_num(max(abs(err) / scale))),
      expected = sprintf("%s (Toleranz %s relativ)", expected_text,
                         .v_fmt_num(tolerance)),
      message = if (!passed) {
         sprintf("%s verletzt: max. Abweichung %s.", label,
                 .v_fmt_num(max(abs(err))))
      } else ""
   )
}

.v_reconcile_risk_means <- function(report, tolerance) {
   check <- "reconciliation_process_mean"
   rm <- if (!is.null(report$risk_measures)) {
      report$risk_measures
   } else {
      report$process
   }
   expected_text <- "Brutto-Mittel = Zediert-Mittel + Netto-Mittel"
   if (!is.data.frame(rm) ||
       !all(c("view", "measure", "value") %in% names(rm))) {
      return(.v_check_row(
         check, "reconciliation", "error", FALSE,
         observed = if (is.data.frame(rm)) paste(names(rm), collapse = ",") else "NULL",
         expected = expected_text,
         message = "process_mean: risk_measures/process fehlt oder hat falsche Spalten."
      ))
   }
   means <- rm[rm$measure == "mean", , drop = FALSE]
   if (!all(c("gross", "ceded", "net") %in% means$view)) {
      return(.v_check_row(
         check, "reconciliation", "error", FALSE,
         observed = paste(unique(means$view), collapse = ","),
         expected = expected_text,
         message = "process_mean: Sichten gross/ceded/net fehlen."
      ))
   }
   get_v <- function(v) {
      as.numeric(means$value[means$view == v][1L])
   }
   g <- get_v("gross")
   c_v <- get_v("ceded")
   n <- get_v("net")
   err <- g - (c_v + n)
   scale <- max(1, abs(g), abs(c_v + n))
   passed <- is.finite(err) && abs(err) <= tolerance * scale
   .v_check_row(
      check, "reconciliation", "error", passed,
      observed = sprintf("gross=%s, ceded=%s, net=%s, rel_fehler=%s",
                         .v_fmt_num(g), .v_fmt_num(c_v), .v_fmt_num(n),
                         .v_fmt_num(abs(err) / scale)),
      expected = sprintf("%s (Toleranz %s relativ)", expected_text,
                         .v_fmt_num(tolerance)),
      message = if (!passed) {
         sprintf("process_mean verletzt: Abweichung %s.", .v_fmt_num(abs(err)))
      } else ""
   )
}

.v_reconcile_checks <- function(report, tolerance) {
   if (!is.list(report)) {
      return(list(.v_check_row(
         "reconciliation_report", "reconciliation", "error", FALSE,
         observed = class(report)[1L], expected = "sicr_standard_report",
         message = "report muss eine benannte Liste sein."
      )))
   }
   list(
      .v_reconcile_identity(
         report$process_realisations, "gross", c("ceded", "net"),
         "reconciliation_process_realisations", "process_realisations",
         tolerance, "Brutto = Zediert + Netto"
      ),
      .v_reconcile_identity(
         report$process_realisations, "ceded", c("ceded_xl", "ceded_quota"),
         "reconciliation_process_ceded", "process_realisations (RV-Bestandteile)",
         tolerance, "Zediert = XL + Quote"
      ),
      .v_reconcile_identity(
         report$parameter_realisations, "gross", c("ceded", "net"),
         "reconciliation_parameter_realisations", "parameter_realisations",
         tolerance, "Brutto = Zediert + Netto"
      ),
      .v_reconcile_identity(
         report$parameter_realisations, "ceded", c("ceded_xl", "ceded_quota"),
         "reconciliation_parameter_ceded",
         "parameter_realisations (RV-Bestandteile)",
         tolerance, "Zediert = XL + Quote"
      ),
      .v_reconcile_risk_means(report, tolerance),
      .v_reconcile_mean(
         report$parameter_bootstrap,
         "reconciliation_parameter_bootstrap", "parameter_bootstrap",
         tolerance, "Brutto-Mittel = Zediert-Mittel + Netto-Mittel"
      ),
      .v_reconcile_mean(
         report$scenario_ensemble,
         "reconciliation_scenario_ensemble", "scenario_ensemble",
         tolerance, "Brutto-Mittel = Zediert-Mittel + Netto-Mittel"
      )
   )
}

.v_base_checks_memo <- function(base) {
   .sicr_memo_get(
      "validate_base", list(base),
      function() .v_base_checks(base),
      cache_if = function(rows) {
         !any(vapply(rows, function(row) {
            !isTRUE(row$passed) && identical(row$severity, "error")
         }, logical(1L)))
      }
   )
}

sicr_validate <- function(base, report = NULL, tolerance = 1e-8) {
   if (!is.numeric(tolerance) || length(tolerance) != 1L ||
       is.na(tolerance) || !is.finite(tolerance) || tolerance < 0) {
      stop("tolerance muss eine nichtnegative endliche Zahl sein.",
           call. = FALSE)
   }
   rows <- .v_base_checks_memo(base)
   if (!is.null(report)) {
      rows <- c(rows, .v_reconcile_checks(report, tolerance))
   }
   checks <- do.call(rbind, rows)
   rownames(checks) <- NULL
   n_errors <- sum(!checks$passed & checks$severity == "error")
   n_warnings <- sum(!checks$passed & checks$severity == "warning")
   base_meta <- if (is.list(base)) base else list()
   reins <- base_meta$reinsurance
   min_prio <- NA_real_
   if (is.data.frame(reins) && all(c("Priority", "Limit") %in% names(reins)) &&
       is.numeric(reins$Priority) && is.numeric(reins$Limit)) {
      aktiv <- !is.na(reins$Limit) & is.finite(reins$Limit) & reins$Limit > 0
      if (any(aktiv)) min_prio <- min(reins$Priority[aktiv], na.rm = TRUE)
   }
   start_tail <- base_meta$start_of_tail
   end_tail <- base_meta$end_of_tail
   M <- if (.v_is_int_scalar(start_tail)) as.integer(start_tail) - 1L else NA_integer_
   T_end <- if (.v_is_int_scalar(end_tail)) as.integer(end_tail) else NA_integer_
   out <- list(
      checks = checks,
      valid = n_errors == 0L,
      ok = n_errors == 0L,
      all_passed = all(checks$passed),
      n_checks = nrow(checks),
      n_errors = n_errors,
      n_warnings = n_warnings,
      metadata = list(
         first_orig_year = if (.v_is_int_scalar(base_meta$first_orig_year)) {
            as.integer(base_meta$first_orig_year)
         } else NA_integer_,
         last_orig_year = if (.v_is_int_scalar(base_meta$last_orig_year)) {
            as.integer(base_meta$last_orig_year)
         } else NA_integer_,
         threshold = if (.v_is_num_scalar(base_meta$threshold)) {
            as.numeric(base_meta$threshold)
         } else NA_real_,
         min_rv_priority = min_prio,
         M = M,
         T = T_end,
         report_included = !is.null(report),
         tolerance = tolerance,
         note = paste(
            "Reconciliation prueft Brutto = Zediert + Netto und",
            "Zediert = XL + Quote auf Realisationen und Mittelwerten;",
            "VaR/TVaR/Quantile sind nicht additiv und werden nicht addiert.",
            "Es werden keine Eingaben korrigiert und keine Defaults geaendert."
         )
      )
   )
   class(out) <- c("sicr_validation_report", "list")
   out
}

sicr_validation_write <- function(validation,
                                  output_dir = "ergebnisse",
                                  prefix = "validierung",
                                  suffix = NULL) {
   if (!is.list(validation) || is.null(validation$checks) ||
       !is.data.frame(validation$checks)) {
      stop("validation muss die Ausgabe von sicr_validate() sein.",
           call. = FALSE)
   }
   if (!is.character(output_dir) || length(output_dir) != 1L ||
       is.na(output_dir) || !nzchar(output_dir)) {
      stop("output_dir muss ein nichtleerer Text sein.", call. = FALSE)
   }
   if (!is.character(prefix) || length(prefix) != 1L ||
       is.na(prefix) || !nzchar(prefix)) {
      stop("prefix muss ein nichtleerer Text sein.", call. = FALSE)
   }
   if (!is.null(suffix) &&
       (!is.character(suffix) || length(suffix) != 1L || is.na(suffix) ||
           !nzchar(suffix))) {
      stop("suffix muss NULL oder ein nichtleerer Text sein.", call. = FALSE)
   }
   if (!dir.exists(output_dir)) {
      dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
   }
   teil <- function(nm) {
      file.path(output_dir, paste0(paste(c(prefix, nm, suffix),
                                        collapse = "_"), ".csv"))
   }
   checks_path <- teil("checks")
   utils::write.csv(validation$checks, checks_path, row.names = FALSE)
   meta <- c(
      valid = validation$valid,
      all_passed = validation$all_passed,
      n_checks = validation$n_checks,
      n_errors = validation$n_errors,
      n_warnings = validation$n_warnings,
      validation$metadata
   )
   meta_df <- data.frame(
      key = names(meta),
      value = vapply(meta, function(x) {
         if (length(x) == 0L) return("")
         paste(as.character(x), collapse = ";")
      }, character(1L)),
      stringsAsFactors = FALSE
   )
   meta_path <- teil("metadata")
   utils::write.csv(meta_df, meta_path, row.names = FALSE)
   invisible(c(checks = checks_path, metadata = meta_path))
}
