# End-to-End-Validierung mit synthetischer Wahrheit.
#
# Die Validierung erzeugt einen kleinen synthetischen Bestand aus einem
# bekannten Daten erzeugenden Prozess (unabhaengige Gamma-Zahlungen je
# Abwicklungsjahr, bekannte erwartete Zahlungsmittel, Quote-Rueckversicherung
# ohne XL). Die zukuenftigen Zahlungen nach dem Bewertungsjahr werden aus der
# Eingabe ausgeblendet und bilden die bekannte Wahrheit. Wiederholte
# synthetische Datensaetze werden durch die vorhandene Kette
# (Datenaufbereitung, Pools, sicr_realisations()/M1, Quote-RV) geschickt und
# gegen die Wahrheit auf Bias, Intervallueberdeckung und SBC-Rang geprueft.
#
# Die Datenaufbereitung, Pools und M1/M1b/M2 bleiben unveraendert; die Huelle
# normalisiert vor dem Standardlauf nur die Zeilenreihenfolge der Eingabetabellen
# (stabile Schluessel), weil sicr 1.1.1 an mehreren Stellen positionsabhaengig
# zuordnet (B-F01, C-F03, D-F03/E-F02) und bootstrap_claims() die Einheiten in
# Eingabereihenfolge zieht. Es werden keine Defaults oder Methoden geaendert.
# Die Permutationspruefung vergleicht die Ergebnisse vor/nach Zeilenmischung,
# die Failure-Injection prueft erwartete Fehler bei verletzten Eingaben.

if (!exists("sicr_standard_report", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "Standard.R"))
}
if (!exists("sicr_scenario_build", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M2.R"))
}

.e2e_int_scalar <- function(x, name, min = NULL) {
   if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x) ||
       x != floor(x)) {
      stop(name, " muss eine ganze Zahl sein.", call. = FALSE)
   }
   if (!is.null(min) && x < min) {
      stop(name, " muss mindestens ", min, " sein.", call. = FALSE)
   }
   as.integer(x)
}

.e2e_num_scalar <- function(x, name, positive = FALSE) {
   if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x)) {
      stop(name, " muss eine endliche Zahl sein.", call. = FALSE)
   }
   if (positive && x <= 0) {
      stop(name, " muss positiv sein.", call. = FALSE)
   }
   as.numeric(x)
}

.e2e_restore_seed <- function(had_seed, old_seed) {
   if (had_seed) {
      assign(".Random.seed", old_seed, envir = .GlobalEnv)
   } else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
      rm(".Random.seed", envir = .GlobalEnv)
   }
}

.e2e_sort_rows <- function(df, keys) {
   if (!is.data.frame(df) || nrow(df) < 2L || !all(keys %in% names(df))) {
      return(df)
   }
   ord <- do.call(order, c(lapply(keys, function(k) df[[k]]),
                           list(na.last = TRUE)))
   out <- df[ord, , drop = FALSE]
   rownames(out) <- NULL
   out
}

# Kanonische Zeilenreihenfolge der Eingabetabellen. Bei fehlenden Spalten bleibt
# die Tabelle unveraendert, damit die vorhandenen Eingabepruefungen den Fehler
# melden koennen.
sicr_e2e_normalize_base <- function(base) {
   if (!is.list(base) || length(base) == 0L) {
      stop("base muss eine benannte Liste sein.", call. = FALSE)
   }
   out <- base
   sort_keys <- list(
      claims_data = c("Origin_year", "Claim_id", "Calendar_year"),
      historic_indices = c("Calendar_year"),
      exposure = c("Origin_year"),
      reinsurance = c("Origin_year"),
      pool_of_annuities = c("Claim_id", "Annuity_id", "Entering_year",
                            "Calendar_year"),
      active_annuities = c("Claim_id", "Annuity_id", "Calendar_year"),
      age_shift = c("Gender", "Birth_year"),
      mortality = c("Gender", "Age")
   )
   for (nm in names(sort_keys)) {
      if (!is.null(out[[nm]])) {
         out[[nm]] <- .e2e_sort_rows(out[[nm]], sort_keys[[nm]])
      }
   }
   out
}

.e2e_empty_annuities <- function() {
   data.frame(
      Claim_id = character(0),
      Annuity_id = character(0),
      Origin_year = integer(0),
      Calendar_year = integer(0),
      Entering_year = integer(0),
      Annuity_start = integer(0),
      Annuity_end = integer(0),
      Birth_year = integer(0),
      Gender = character(0),
      Annual_payment = numeric(0),
      Dynamic = numeric(0),
      stringsAsFactors = FALSE
   )
}

# Synthetischer Bestand mit bekanntem DGP:
#   * je Anfalljahr n_per_year Schaeden, jeder mit duration Zahlungsjahren;
#   * Zahlung in Abwicklungsjahr j ~ Gamma(shape, rate = shape / means[j]);
#   * die Reserve nach Jahr j ist die deterministische erwartete Restzahlung;
#   * alle Schaeden werden durch die hohe Reserve in Abwicklungsjahr 1 gross;
#   * Quote-Rueckversicherung (quota_share) ohne XL (sehr hohe Prioritaet);
#   * historic_indices ohne Inflation (Transition_factor = 1);
#   * zusaetzliche alte Jahrgaenge vor first_orig_year fuellen nur die Pools
#     (sie sind nicht in large_claims_list und kosten keine Simulation).
# Rueckgegeben werden base, zukuenftige Wahrheit (truth), erwartete
# Zukunftssumme und die Rueckversicherungs-/Gesamtsichten der Wahrheit.
sicr_e2e_simulate <- function(seed = 1L,
                              n_per_year = 3L,
                              history_years = 5L,
                              history_per_year = 20L,
                              first_orig_year = 2021L,
                              last_orig_year = 2024L,
                              duration = 4L,
                              means = c(300, 200, 120, 60),
                              shape = 4,
                              threshold = 200,
                              quota_share = 0.2) {
   seed <- .e2e_int_scalar(seed, "seed")
   n_per_year <- .e2e_int_scalar(n_per_year, "n_per_year", min = 1L)
   history_years <- .e2e_int_scalar(history_years, "history_years", min = 0L)
   history_per_year <- .e2e_int_scalar(history_per_year,
                                       "history_per_year", min = 0L)
   first_orig_year <- .e2e_int_scalar(first_orig_year, "first_orig_year")
   last_orig_year <- .e2e_int_scalar(last_orig_year, "last_orig_year")
   if (last_orig_year < first_orig_year) {
      stop("last_orig_year muss mindestens first_orig_year sein.",
           call. = FALSE)
   }
   duration <- .e2e_int_scalar(duration, "duration", min = 3L)
   if (!is.numeric(means) || length(means) != duration ||
       any(!is.finite(means)) || any(means <= 0)) {
      stop("means muss duration positive endliche Werte enthalten.",
           call. = FALSE)
   }
   means <- as.numeric(means)
   shape <- .e2e_num_scalar(shape, "shape", positive = TRUE)
   threshold <- .e2e_num_scalar(threshold, "threshold", positive = TRUE)
   if (threshold >= sum(means[-1L])) {
      stop(paste(
         "threshold muss kleiner als die erwartete Restsumme ab",
         "Abwicklungsjahr 2 sein."
      ), call. = FALSE)
   }
   if (!is.null(quota_share)) {
      if (!is.numeric(quota_share) || length(quota_share) != 1L ||
          is.na(quota_share) || !is.finite(quota_share) ||
          quota_share < 0 || quota_share > 1) {
         stop("quota_share muss NULL oder in [0, 1] liegen.", call. = FALSE)
      }
      quota_share <- as.numeric(quota_share)
   }

   had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   old_seed <- if (had_seed) {
      get(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   } else {
      NULL
   }
   on.exit(.e2e_restore_seed(had_seed, old_seed), add = TRUE)
   set.seed(seed)

   origins <- first_orig_year:last_orig_year
   history_origins <- if (history_years > 0L) {
      (first_orig_year - history_years):(first_orig_year - 1L)
   } else {
      integer(0)
   }
   history_start <- if (length(history_origins)) {
      min(history_origins)
   } else {
      first_orig_year
   }
   reserve_by_dev <- rev(cumsum(rev(means))) - means
   rows <- list()
   truth_rows <- list()
   k <- 0L
   expected_future_total <- 0
   for (oy in c(history_origins, origins)) {
      ist_historie <- oy < first_orig_year
      n_claims <- if (ist_historie) history_per_year else n_per_year
      if (n_claims < 1L) next
      for (i in seq_len(n_claims)) {
         k <- k + 1L
         id <- sprintf("SYN%05d", k)
         pays <- as.numeric(stats::rgamma(duration, shape = shape,
                                          rate = shape / means))
         for (j in seq_len(duration)) {
            cy <- oy + j - 1L
            if (cy > last_orig_year) {
               if (!ist_historie) {
                  truth_rows[[length(truth_rows) + 1L]] <- data.frame(
                     Claim_id = id,
                     Origin_year = as.integer(oy),
                     Calendar_year = as.integer(cy),
                     payment = as.numeric(pays[j]),
                     stringsAsFactors = FALSE
                  )
                  expected_future_total <- expected_future_total + means[j]
               }
            } else {
               rows[[length(rows) + 1L]] <- data.frame(
                  Claim_id = id,
                  Origin_year = as.integer(oy),
                  Calendar_year = as.integer(cy),
                  Cl_payment_cal = as.numeric(pays[j]),
                  Cl_reserve = as.numeric(reserve_by_dev[j]),
                  An_payment_cal = 0,
                  An_reserve = 0,
                  stringsAsFactors = FALSE
               )
            }
         }
      }
   }
   claims_data <- do.call(rbind, rows)
   rownames(claims_data) <- NULL
   truth <- do.call(rbind, truth_rows)
   if (is.null(truth)) {
      truth <- data.frame(
         Claim_id = character(0),
         Origin_year = integer(0),
         Calendar_year = integer(0),
         payment = numeric(0),
         stringsAsFactors = FALSE
      )
   }
   rownames(truth) <- NULL
   total_truth <- sum(truth$payment)
   truth_ceded <- if (is.null(quota_share)) 0 else quota_share * total_truth
   truth_net <- total_truth - truth_ceded
   truth_views <- data.frame(
      view = c("gross", "ceded", "net"),
      truth = c(total_truth, truth_ceded, truth_net),
      stringsAsFactors = FALSE
   )

   exposure <- data.frame(
      Origin_year = as.integer(origins),
      Exposure = rep(1000, length(origins)),
      stringsAsFactors = FALSE
   )
   index_start <- max(1L, history_start - 5L)
   historic_indices <- data.frame(
      Calendar_year = as.integer(index_start:last_orig_year),
      Index_gross = rep(0, length(index_start:last_orig_year)),
      Index_re = rep(0, length(index_start:last_orig_year)),
      stringsAsFactors = FALSE
   )
   reserve_classes <- c(1, max(reserve_by_dev) * 2 + 1)
   reinsurance <- NULL
   if (!is.null(quota_share)) {
      reinsurance <- data.frame(
         Origin_year = as.integer(origins),
         Priority = rep(1e12, length(origins)),
         Limit = rep(1e12, length(origins)),
         Base_year = rep(as.integer(first_orig_year - 1L), length(origins)),
         Margin_type = rep("none", length(origins)),
         Margin = rep(0, length(origins)),
         Quota_share = rep(quota_share, length(origins)),
         stringsAsFactors = FALSE
      )
   }
   base <- list(
      claims_data = claims_data,
      historic_indices = historic_indices,
      first_orig_year = as.integer(first_orig_year),
      last_orig_year = as.integer(last_orig_year),
      threshold = threshold,
      expected_year_of_growing_large = 1L,
      reserve_classes = reserve_classes,
      pool_of_annuities = .e2e_empty_annuities(),
      index_year = as.integer(last_orig_year),
      index_gross_future = 0,
      index_re_future = 0,
      years_for_pools = as.integer(history_start:last_orig_year),
      years_for_ibnr_pools = as.integer(origins),
      start_of_tail = as.integer(duration),
      end_of_tail = as.integer(duration),
      lower_outlier_limit = -Inf,
      upper_outlier_limit = Inf,
      exposure = exposure,
      active_annuities = NULL,
      age_shift = NULL,
      mortality = NULL,
      reinsurance = reinsurance
   )

   out <- list(
      base = base,
      truth = truth,
      truth_views = truth_views,
      total_truth = total_truth,
      expected_future_total = expected_future_total,
      parameters = list(
         seed = seed,
         n_per_year = n_per_year,
         history_years = history_years,
         history_per_year = history_per_year,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year,
         duration = duration,
         means = means,
         shape = shape,
         threshold = threshold,
         quota_share = quota_share
      )
   )
   class(out) <- c("sicr_e2e_simulate", "list")
   out
}

# Normalisierter Standardlauf (M1/M1b/M2) fuer die End-to-End-Validierung.
sicr_e2e_report <- function(base, ...) {
   sicr_standard_report(sicr_e2e_normalize_base(base), ...)
}

# Prozesskette (Datenaufbereitung, Pools, M1-Prozessrealisationen, RV) auf
# normalisierter Basis; entspricht dem Prozess-Teil des Standardlaufs und wird
# fuer die wiederholten Kalibrierungslaeufe verwendet.
sicr_e2e_process <- function(base, n = 1L, seed = 12345L) {
   n <- .e2e_int_scalar(n, "n", min = 1L)
   seed <- .e2e_int_scalar(seed, "seed")
   had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   old_seed <- if (had_seed) {
      get(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   } else {
      NULL
   }
   on.exit(.e2e_restore_seed(had_seed, old_seed), add = TRUE)
   b <- sicr_e2e_normalize_base(base)
   case <- sicr_scenario_build(b)
   sicr_realisations(
      n = n,
      large_claims_list = case$large_claims_list,
      first_orig_year = b$first_orig_year,
      last_orig_year = b$last_orig_year,
      pools = case$pools,
      indices = case$indices,
      history = case$history,
      exposure = b$exposure,
      years_for_ibnr_pools = b$years_for_ibnr_pools,
      active_annuities = b$active_annuities,
      age_shift = b$age_shift,
      mortality = b$mortality,
      reinsurance = b$reinsurance,
      seed = seed,
      progress = FALSE
   )
}

.e2e_report_signature <- function(report) {
   scen <- report$scenario_ensemble
   if (!is.null(attr(scen, "elapsed_seconds"))) {
      attr(scen, "elapsed_seconds") <- NULL
   }
   list(
      risk_measures = report$risk_measures,
      process_realisations = report$process_realisations,
      parameter_bootstrap = report$parameter_bootstrap,
      parameter_summary = report$parameter_summary,
      parameter_realisations = report$parameter_realisations,
      scenario_ensemble = scen,
      scenario_tornado = report$scenario_tornado,
      diagnostics = report$diagnostics,
      metadata = report$metadata
   )
}

.e2e_permutable_tables <- function(base) {
   kandidaten <- c("claims_data", "historic_indices", "exposure",
                   "reinsurance", "pool_of_annuities", "active_annuities",
                   "age_shift", "mortality")
   kandidaten[vapply(kandidaten, function(nm) {
      x <- base[[nm]]
      is.data.frame(x) && nrow(x) >= 2L
   }, logical(1L))]
}

# Vergleicht den normalisierten Standardlauf mit zeilenweise gemischten
# Eingabetabellen (einzeln und gemeinsam). Alle Ergebnisse muessen gleich sein.
sicr_e2e_permutation_check <- function(base,
                                       n = 1L,
                                       n_boot = 1L,
                                       n_scenario = 1L,
                                       seed = 12345L,
                                       scenarios = list(),
                                       thin_below = 5L,
                                       permutations = 1L,
                                       perm_seed = 20261215L) {
   n <- .e2e_int_scalar(n, "n", min = 1L)
   n_boot <- .e2e_int_scalar(n_boot, "n_boot", min = 1L)
   n_scenario <- .e2e_int_scalar(n_scenario, "n_scenario", min = 1L)
   seed <- .e2e_int_scalar(seed, "seed")
   permutations <- .e2e_int_scalar(permutations, "permutations", min = 1L)
   perm_seed <- .e2e_int_scalar(perm_seed, "perm_seed")
   if (!is.list(base)) stop("base muss eine benannte Liste sein.",
                            call. = FALSE)

   had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   old_seed <- if (had_seed) {
      get(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   } else {
      NULL
   }
   on.exit(.e2e_restore_seed(had_seed, old_seed), add = TRUE)

   lauf <- function(b) {
      sicr_e2e_report(
         b, n = n, n_boot = n_boot, n_scenario = n_scenario,
         seed = seed, process_seed = seed, scenario_seed = seed,
         scenarios = scenarios, thin_below = thin_below
      )
   }
   basis <- lauf(base)
   basis_sig <- .e2e_report_signature(basis)
   tabellen <- .e2e_permutable_tables(base)
   faelle <- vector("list", length(tabellen) * permutations + permutations)
   pos <- 0L
   for (p in seq_len(permutations)) {
      for (nm in tabellen) {
         pos <- pos + 1L
         set.seed(perm_seed + p * 100L + pos)
         b <- base
         b[[nm]] <- b[[nm]][sample.int(nrow(b[[nm]])), , drop = FALSE]
         r <- lauf(b)
         gleich <- isTRUE(all.equal(.e2e_report_signature(r), basis_sig,
                                    tolerance = 1e-12, check.attributes = TRUE))
         faelle[[pos]] <- data.frame(
            permutation = as.integer(p),
            permuted_input = nm,
            n_rows = nrow(b[[nm]]),
            equal = gleich,
            stringsAsFactors = FALSE
         )
      }
      pos <- pos + 1L
      set.seed(perm_seed + p * 100L + pos)
      b <- base
      for (nm in tabellen) {
         b[[nm]] <- b[[nm]][sample.int(nrow(b[[nm]])), , drop = FALSE]
      }
      r <- lauf(b)
      gleich <- isTRUE(all.equal(.e2e_report_signature(r), basis_sig,
                                 tolerance = 1e-12, check.attributes = TRUE))
      faelle[[pos]] <- data.frame(
         permutation = as.integer(p),
         permuted_input = "all",
         n_rows = sum(vapply(tabellen, function(nm) nrow(b[[nm]]),
                             integer(1L))),
         equal = gleich,
         stringsAsFactors = FALSE
      )
   }
   check <- do.call(rbind, faelle)
   rownames(check) <- NULL
   list(
      check = check,
      all_equal = all(check$equal),
      metadata = list(
         n = n, n_boot = n_boot, n_scenario = n_scenario, seed = seed,
         permutations = permutations, perm_seed = perm_seed,
         tables = tabellen
      )
   )
}

sicr_e2e_failure_cases <- function() {
   list(
      list(
         name = "claims_missing_column",
         expected = "claims_data",
         mutate = function(b) {
            b$claims_data$Cl_payment_cal <- NULL
            b
         }
      ),
      list(
         name = "claims_duplicate_key",
         expected = "claims_data",
         mutate = function(b) {
            b$claims_data <- rbind(b$claims_data, b$claims_data[1L, ,
                                                                drop = FALSE])
            b
         }
      ),
      list(
         name = "claims_calendar_before_origin",
         expected = "claims_data",
         mutate = function(b) {
            b$claims_data$Calendar_year[1L] <- b$claims_data$Origin_year[1L] - 1L
            b
         }
      ),
      list(
         name = "claims_empty",
         expected = "claims_data",
         mutate = function(b) {
            b$claims_data <- b$claims_data[0L, , drop = FALSE]
            b
         }
      ),
      list(
         name = "exposure_missing_year",
         expected = "exposure",
         mutate = function(b) {
            b$exposure <- b$exposure[-nrow(b$exposure), , drop = FALSE]
            b
         }
      ),
      list(
         name = "historic_indices_missing_year",
         expected = "historic_indices",
         mutate = function(b) {
            keep <- b$historic_indices$Calendar_year != b$last_orig_year
            b$historic_indices <- b$historic_indices[keep, , drop = FALSE]
            b
         }
      ),
      list(
         name = "historic_indices_duplicate_year",
         expected = "historic_indices",
         mutate = function(b) {
            b$historic_indices <- rbind(
               b$historic_indices,
               b$historic_indices[nrow(b$historic_indices), , drop = FALSE]
            )
            b
         }
      ),
      list(
         name = "reinsurance_missing_year",
         expected = "reinsurance",
         mutate = function(b) {
            b$reinsurance <- b$reinsurance[-nrow(b$reinsurance), ,
                                           drop = FALSE]
            b
         }
      ),
      list(
         name = "pool_of_annuities_missing_column",
         expected = "pool_of_annuities",
         mutate = function(b) {
            b$pool_of_annuities$Annual_payment <- NULL
            b
         }
      ),
      list(
         name = "invalid_unit",
         expected = "unit",
         mutate = function(b) b,
         args = list(unit = "year")
      ),
      list(
         name = "invalid_threshold",
         expected = "threshold",
         mutate = function(b) {
            b$threshold <- NA_real_
            b
         }
      )
   )
}

# Injiziert veraenderte Eingaben und prueft, dass der Standardlauf mit der
# erwarteten Meldung abbricht (keine stillen Korrekturen).
sicr_e2e_failure_check <- function(base,
                                   n = 1L,
                                   n_boot = 1L,
                                   n_scenario = 1L,
                                   seed = 12345L,
                                   scenarios = list(),
                                   thin_below = 5L,
                                   cases = sicr_e2e_failure_cases()) {
   n <- .e2e_int_scalar(n, "n", min = 1L)
   n_boot <- .e2e_int_scalar(n_boot, "n_boot", min = 1L)
   n_scenario <- .e2e_int_scalar(n_scenario, "n_scenario", min = 1L)
   seed <- .e2e_int_scalar(seed, "seed")
   if (!is.list(base)) stop("base muss eine benannte Liste sein.",
                            call. = FALSE)
   if (!is.list(cases) || length(cases) == 0L) {
      stop("cases muss eine nichtleere Liste sein.", call. = FALSE)
   }

   faelle <- cases
   zeilen <- lapply(faelle, function(fall) {
      b <- fall$mutate(base)
      args <- c(
         list(
            base = b, n = n, n_boot = n_boot, n_scenario = n_scenario,
            seed = seed, process_seed = seed, scenario_seed = seed,
            scenarios = scenarios, thin_below = thin_below
         ),
         if (is.null(fall$args)) list() else fall$args
      )
      meldung <- NA_character_
      invisible(utils::capture.output({
         meldung <- tryCatch({
            do.call(sicr_e2e_report, args)
            NA_character_
         }, error = function(e) conditionMessage(e))
      }))
      caught <- !is.na(meldung)
      matched <- caught && grepl(fall$expected, meldung, fixed = TRUE)
      data.frame(
         case = fall$name,
         expected = fall$expected,
         caught = caught,
         matched = matched,
         message = if (caught) meldung else "",
         stringsAsFactors = FALSE
      )
   })
   check <- do.call(rbind, zeilen)
   rownames(check) <- NULL
   list(
      check = check,
      all_matched = all(check$matched),
      metadata = list(
         n = n, n_boot = n_boot, n_scenario = n_scenario, seed = seed,
         cases = length(faelle)
      )
   )
}

.e2e_bias_summary <- function(replicates, views, mc_z) {
   do.call(rbind, lapply(views, function(v) {
      d <- replicates$diff[replicates$view == v]
      b <- mean(d)
      se <- if (length(d) > 1L) stats::sd(d) / sqrt(length(d)) else NA_real_
      z <- if (is.finite(se) && se > 0) b / se else NA_real_
      data.frame(
         view = v,
         bias = b,
         mc_se = se,
         z = z,
         within_mc = is.na(z) || abs(z) <= mc_z,
         stringsAsFactors = FALSE
      )
   }))
}

.e2e_coverage_summary <- function(coverage_detail, views, levels, mc_z) {
   R <- length(unique(coverage_detail$replicate))
   do.call(rbind, lapply(views, function(v) {
      do.call(rbind, lapply(levels, function(lev) {
         d <- coverage_detail[coverage_detail$view == v &
                                 coverage_detail$level == lev, , drop = FALSE]
         cov <- mean(d$covered)
         se <- sqrt(lev * (1 - lev) / R)
         z <- if (se > 0) (cov - lev) / se else NA_real_
         data.frame(
            view = v,
            level = lev,
            coverage = cov,
            mc_se = se,
            z = z,
            within_mc = is.na(z) || abs(z) <= mc_z,
            stringsAsFactors = FALSE
         )
      }))
   }))
}

.e2e_sbc_summary <- function(replicates, views, mc_z) {
   R <- length(unique(replicates$replicate))
   se <- sqrt(1 / (12 * R))
   do.call(rbind, lapply(views, function(v) {
      rk <- replicates$rank[replicates$view == v]
      mr <- mean(rk)
      z <- if (se > 0) (mr - 0.5) / se else NA_real_
      data.frame(
         view = v,
         mean_rank = mr,
         mc_se = se,
         z = z,
         within_mc = is.na(z) || abs(z) <= mc_z,
         stringsAsFactors = FALSE
      )
   }))
}

# Wiederholte synthetische Datensaetze: Bias, zentrale Intervallueberdeckung
# (type 7 wie risk_measures()) und SBC-Mittelrang der bekannten Wahrheit.
# Der Standardlauf wird fuer die Prozesskette (inkl. Quote-RV) verwendet; die
# Monte-Carlo-Streuung wird ueber die R Wiederholungen gemessen (z <= mc_z).
sicr_e2e_calibration <- function(R = 16L,
                                 n = 200L,
                                 seed = 1L,
                                 process_seed = 1000L,
                                 n_per_year = 3L,
                                 history_years = 5L,
                                 history_per_year = 20L,
                                 first_orig_year = 2021L,
                                 last_orig_year = 2024L,
                                 duration = 4L,
                                 means = c(300, 200, 120, 60),
                                 shape = 4,
                                 threshold = 200,
                                 quota_share = 0.2,
                                 levels = c(0.5, 0.9, 0.95),
                                 mc_z = 2) {
   R <- .e2e_int_scalar(R, "R", min = 1L)
   n <- .e2e_int_scalar(n, "n", min = 1L)
   seed <- .e2e_int_scalar(seed, "seed")
   process_seed <- .e2e_int_scalar(process_seed, "process_seed")
   mc_z <- .e2e_num_scalar(mc_z, "mc_z", positive = TRUE)
   if (!is.numeric(levels) || length(levels) < 1L ||
       any(!is.finite(levels)) || any(levels <= 0 | levels >= 1)) {
      stop("levels muss Werte in (0, 1) enthalten.", call. = FALSE)
   }
   levels <- as.numeric(levels)
   views <- c("gross", "ceded", "net")

   had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   old_seed <- if (had_seed) {
      get(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   } else {
      NULL
   }
   on.exit(.e2e_restore_seed(had_seed, old_seed), add = TRUE)

   start_time <- Sys.time()
   rep_list <- list()
   cov_list <- list()
   rp <- 0L
   cp <- 0L
   for (r in seq_len(R)) {
      sim <- sicr_e2e_simulate(
         seed = seed + r - 1L,
         n_per_year = n_per_year,
         history_years = history_years,
         history_per_year = history_per_year,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year,
         duration = duration,
         means = means,
         shape = shape,
         threshold = threshold,
         quota_share = quota_share
      )
      proc <- sicr_e2e_process(sim$base, n = n,
                               seed = process_seed + r - 1L)
      for (v in views) {
         y <- proc$totals[[v]]
         tv <- sim$truth_views$truth[sim$truth_views$view == v]
         rp <- rp + 1L
         rep_list[[rp]] <- data.frame(
            replicate = as.integer(r),
            dataset_seed = as.integer(seed + r - 1L),
            process_seed = as.integer(process_seed + r - 1L),
            view = v,
            truth = tv,
            predicted_mean = mean(y),
            predicted_sd = if (length(y) > 1L) stats::sd(y) else NA_real_,
            diff = mean(y) - tv,
            rank = (sum(y < tv) + 0.5 * sum(y == tv)) / length(y),
            stringsAsFactors = FALSE
         )
         for (lev in levels) {
            q <- as.numeric(stats::quantile(
               y, probs = c((1 - lev) / 2, 1 - (1 - lev) / 2),
               names = FALSE, type = 7
            ))
            cp <- cp + 1L
            cov_list[[cp]] <- data.frame(
               replicate = as.integer(r),
               view = v,
               level = lev,
               covered = tv >= q[1L] && tv <= q[2L],
               stringsAsFactors = FALSE
            )
         }
      }
   }
   replicates <- do.call(rbind, rep_list)
   rownames(replicates) <- NULL
   coverage_detail <- do.call(rbind, cov_list)
   rownames(coverage_detail) <- NULL
   bias <- .e2e_bias_summary(replicates, views, mc_z)
   coverage <- .e2e_coverage_summary(coverage_detail, views, levels, mc_z)
   sbc <- .e2e_sbc_summary(replicates, views, mc_z)
   all_within_mc <- all(bias$within_mc) && all(coverage$within_mc) &&
      all(sbc$within_mc)
   list(
      bias = bias,
      coverage = coverage,
      sbc = sbc,
      replicates = replicates,
      coverage_detail = coverage_detail,
      metadata = list(
         R = R, n = n, seed = seed, process_seed = process_seed,
         n_per_year = n_per_year, history_years = history_years,
         history_per_year = history_per_year,
         first_orig_year = first_orig_year, last_orig_year = last_orig_year,
         duration = duration, means = means, shape = shape,
         threshold = threshold, quota_share = quota_share,
         levels = levels, mc_z = mc_z, all_within_mc = all_within_mc
      ),
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                              units = "secs"))
   )
}
