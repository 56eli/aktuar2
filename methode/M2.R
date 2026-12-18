# Empfehlung M2: Pool- und Parameterdiagnostik.
#
# pool_diagnostics() baut ohne neue Simulation aus den vorhandenen Pools und
# large_claims_list eine Besetzungstabelle je Reserveklasse und Abwicklungsjahr
# (Pretail, Nachlauf und IBNR) mit Dummy-Kennzeichnung, effektiver
# Stichprobengroesse und duennen Zellen.
# pool_composition() beschreibt die Zusammensetzung der Pools (Zahlungen, neue
# Renten, Alter/Geschlecht soweit vorhanden, grosse Schaeden) und
# pool_parameters() haelt die gewaehlten Parameter und die Datengrundlage fest.
# sicr_scenario_build(), sicr_scenario_run(), sicr_scenarios(),
# sicr_tornado() und sicr_scenario_grid() bilden die Szenario-/Tornado-Huelle
# um sicr(): jede Variante zieht dieselben Realisationsseeds
# (seed, seed + 1, ...), also gekoppelte Zufallszahlen. Case-Caching
# (Issue #55, Schritt 3) teilt prepare_data()/generate_pools() je wirksamer
# Eingabekonfiguration ueber einen Cache aus sicr_case_cache_new(); der
# Schluessel umfasst alle wirksamen Eingaben, sodass geaenderte Eingaben
# automatisch neu bauen. sicr_scenario_run() nutzt sicr_batch(): das
# sicr()-Setup laeuft einmal je Variante, jede Realisation entspricht exakt
# sicr(n = 1, seed = seed - 1 + i).

if (!exists("sicr_batch", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "Simulation.R"))
}

.m2_default <- function(x, y) {
   if (is.null(x)) y else x
}

.m2_config_fields <- function() {
   c("claims_data", "historic_indices", "first_orig_year", "last_orig_year",
     "threshold", "reserve_classes", "pool_of_annuities", "index_year",
     "years_for_pools", "start_of_tail", "end_of_tail",
     "expected_year_of_growing_large", "index_gross_future",
     "index_re_future", "lower_outlier_limit", "upper_outlier_limit",
     "years_for_ibnr_pools", "exposure", "active_annuities", "age_shift",
     "mortality", "reinsurance", "history_column")
}

.m2_int_scalar <- function(x, name, min = NULL) {
   if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x) ||
       x != floor(x)) {
      stop(name, " muss eine ganze Zahl sein.", call. = FALSE)
   }
   if (!is.null(min) && x < min) {
      stop(name, " muss mindestens ", min, " sein.", call. = FALSE)
   }
   as.integer(x)
}

.m2_num_scalar <- function(x, name) {
   if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x)) {
      stop(name, " muss eine endliche Zahl sein.", call. = FALSE)
   }
   as.numeric(x)
}

.m2_merge_config <- function(base, overrides = list()) {
   if (!is.list(base)) stop("base muss eine benannte Liste sein.", call. = FALSE)
   if (!is.list(overrides)) {
      stop("overrides muss eine Liste sein.", call. = FALSE)
   }
   if (length(overrides)) {
      if (is.null(names(overrides)) || any(!nzchar(names(overrides)))) {
         stop("overrides muss benannt sein.", call. = FALSE)
      }
      unbekannt <- setdiff(names(overrides), .m2_config_fields())
      if (length(unbekannt)) {
         stop("Unbekannte Parameter in overrides: ",
              paste(unbekannt, collapse = ", "), call. = FALSE)
      }
   }
   out <- base
   for (nm in names(overrides)) out[[nm]] <- overrides[[nm]]
   out
}

# --- Case-Cache (Issue #55, Schritt 3) --------------------------------------
# prepare_data() und generate_pools() sind deterministisch. Der Cache haelt
# die vorbereiteten Daten (Indizes, extended, bekannte Schaeden, Historie) und
# die Pools je wirksamer Eingabekonfiguration. Schluessel sind unkomprimierte
# serialize()-Bytes aller wirksamen Eingaben; sie werden per identical()
# verglichen (exakte Gleichheit ohne Hash-Kollisionsrisiko, ohne die gzip-
# Kompression je Schluessel). Geaenderte Eingaben erzeugen einen anderen
# Schluessel und bauen automatisch neu. Oeffentliche Huelle-Funktionen legen je
# Top-Level-Aufruf einen frischen Cache an oder nutzen einen uebergebenen,
# sodass keine Zustandsreste zwischen Aufrufen entstehen;
# sicr_case_cache_reset() leert einen Cache explizit.

sicr_case_cache_new <- function() {
   cache <- new.env(parent = emptyenv())
   cache$prep <- list()
   cache$pools <- list()
   cache$stats <- c(prep_hits = 0L, prep_misses = 0L,
                    pools_hits = 0L, pools_misses = 0L)
   cache
}

.m2_case_cache_check <- function(cache) {
   if (!is.environment(cache) ||
       !exists("prep", envir = cache, inherits = FALSE) ||
       !exists("pools", envir = cache, inherits = FALSE) ||
       !exists("stats", envir = cache, inherits = FALSE)) {
      stop("cache muss ein Cache aus sicr_case_cache_new() sein.", call. = FALSE)
   }
   invisible(cache)
}

sicr_case_cache_reset <- function(cache) {
   .m2_case_cache_check(cache)
   cache$prep <- list()
   cache$pools <- list()
   cache$stats[] <- 0L
   invisible(cache)
}

sicr_case_cache_stats <- function(cache) {
   .m2_case_cache_check(cache)
   c(cache$stats,
     prep_entries = length(cache$prep),
     pools_entries = length(cache$pools))
}

# Die Schluessel sind unkomprimierte serialize()-Bytes. In Szenario-/Backtest-
# Schleifen werden dieselben grossen Eingabeblocks (v. a. claims_data) fuer
# jede Variante erneut serialisiert; ein kleiner identitaetsbasierter Cache
# (exakt per identical(), hoechstens 8 Eintraege) liefert dieselben Bytes
# ohne erneute Serialisierung. Geaenderte Eingaben erzeugen weiterhin einen
# neuen Schluessel; die Bytes selbst bleiben unveraendert.
.m2_case_key_cache <- new.env(parent = emptyenv())
.m2_case_key_cache$entries <- list()
.m2_case_key_limit <- 8L

.m2_case_key_reset <- function() {
   .m2_case_key_cache$entries <- list()
   invisible(NULL)
}

# Strikter Identitaetsvergleich fuer wirksame Schluessel (Issue #63,
# Schritt 15): bitweise Zahlen (0/-0), NA-Typen und Attributreihenfolge wie
# bei der byteweisen serialize(..., version = 2L)-Gleichheit, ohne den
# grossen claims_data-Block je Variante erneut zu serialisieren.
.m2_identical_exact <- function(x, y) {
   identical(x, y, num.eq = FALSE, single.NA = FALSE, attrib.as.set = FALSE)
}

# Effektive Eingaben direkt als strukturierter Schluessel fuer den
# Case-Cache (Issue #63, Schritt 15): Listen werden von .m2_identical_exact()
# exakt verglichen, ohne den grossen claims_data-Block je Variante erneut zu
# serialisieren.
.m2_case_effective_key <- function(x) x

.m2_case_key <- function(x) {
   eintraege <- .m2_case_key_cache$entries
   if (is.null(eintraege)) eintraege <- list()
   for (i in seq_along(eintraege)) {
      if (.m2_identical_exact(eintraege[[i]]$input, x)) {
         return(eintraege[[i]]$key)
      }
   }
   key <- serialize(x, connection = NULL, version = 2L)
   if (length(eintraege) >= .m2_case_key_limit) {
      eintraege <- eintraege[-1L]
   }
   eintraege[[length(eintraege) + 1L]] <- list(input = x, key = key)
   .m2_case_key_cache$entries <- eintraege
   key
}

.m2_case_tail_key <- function(tail_form, tail_shape, tail_rate) {
   if (identical(tail_form, "linear") ||
       (identical(tail_form, "power") && isTRUE(as.numeric(tail_shape) == 1)) ||
       (identical(tail_form, "exponential") &&
           isTRUE(abs(as.numeric(tail_rate)) < 1e-8))) {
      list(form = "linear", shape = 1, rate = 1)
   } else {
      list(form = tail_form, shape = as.numeric(tail_shape),
           rate = as.numeric(tail_rate))
   }
}

.m2_case_prep_inputs <- function(claims_data, historic_indices,
                                 first_orig_year, last_orig_year, threshold,
                                 reserve_classes, pool_of_annuities,
                                 expected_year, index_year, index_gross_future,
                                 index_re_future, history_column) {
   list(
      claims_data = claims_data,
      historic_indices = historic_indices,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      threshold = threshold,
      reserve_classes = reserve_classes,
      pool_of_annuities = pool_of_annuities,
      expected_year_of_growing_large = expected_year,
      index_year = index_year,
      index_gross_future = index_gross_future,
      index_re_future = index_re_future,
      history_column = history_column
   )
}

.m2_case_pool_inputs <- function(reserve_classes, years_for_pools,
                                 start_of_tail, end_of_tail,
                                 lower_outlier_limit, upper_outlier_limit,
                                 pool_of_annuities, tail_form = "linear",
                                 tail_shape = 1, tail_rate = 1) {
   list(
      reserve_classes = reserve_classes,
      years_for_pools = years_for_pools,
      start_of_tail = start_of_tail,
      end_of_tail = end_of_tail,
      lower_outlier_limit = lower_outlier_limit,
      upper_outlier_limit = upper_outlier_limit,
      pool_of_annuities = pool_of_annuities,
      tail = .m2_case_tail_key(tail_form, tail_shape, tail_rate)
   )
}

.m2_case_prep_get <- function(cache, key, build) {
   .m2_case_cache_check(cache)
   eintraege <- cache$prep
   for (i in seq_along(eintraege)) {
      if (.m2_identical_exact(eintraege[[i]]$key, key)) {
         cache$stats[["prep_hits"]] <- cache$stats[["prep_hits"]] + 1L
         return(list(id = eintraege[[i]]$id, value = eintraege[[i]]$value,
                     hit = TRUE))
      }
   }
   cache$stats[["prep_misses"]] <- cache$stats[["prep_misses"]] + 1L
   wert <- build()
   id <- length(eintraege) + 1L
   cache$prep[[id]] <- list(key = key, id = id, value = wert)
   list(id = id, value = wert, hit = FALSE)
}

.m2_case_pools_get <- function(cache, key, build) {
   .m2_case_cache_check(cache)
   eintraege <- cache$pools
   for (i in seq_along(eintraege)) {
      if (.m2_identical_exact(eintraege[[i]]$key, key)) {
         cache$stats[["pools_hits"]] <- cache$stats[["pools_hits"]] + 1L
         return(eintraege[[i]]$value)
      }
   }
   cache$stats[["pools_misses"]] <- cache$stats[["pools_misses"]] + 1L
   wert <- build()
   id <- length(eintraege) + 1L
   cache$pools[[id]] <- list(key = key, value = wert)
   wert
}

.m2_cell_stats <- function(df, reserve_class, dev_year, pool_type,
                           pool_of_annuities, thin_below) {
   n <- NROW(df)
   ann_cols <- grep("^New_annuity_", names(df), value = TRUE)
   ann_mat <- if (length(ann_cols) && n > 0L) {
      as.matrix(df[, ann_cols, drop = FALSE])
   } else {
      matrix(0, nrow = n, ncol = 0L)
   }
   ann_mat[is.na(ann_mat)] <- 0
   payment <- if ("Ind_cl_payment_cal" %in% names(df) && n > 0L) {
      as.numeric(df$Ind_cl_payment_cal)
   } else {
      rep(NA_real_, n)
   }
   exit_class <- if ("Exit_reserve_class" %in% names(df) && n > 0L) {
      as.numeric(df$Exit_reserve_class)
   } else {
      rep(NA_real_, n)
   }
   entry_reserve <- if ("Ind_entry_cl_reserve" %in% names(df) && n > 0L) {
      as.numeric(df$Ind_entry_cl_reserve)
   } else {
      rep(NA_real_, n)
   }

   is_dummy <- n == 1L &&
      !is.na(payment[1L]) && payment[1L] == 0 &&
      all(ann_mat == 0) &&
      !is.na(exit_class[1L]) && exit_class[1L] == reserve_class &&
      !is.na(entry_reserve[1L]) && entry_reserve[1L] == 0
   n_dummy <- if (is_dummy) 1L else 0L
   n_eff <- n - n_dummy
   valid <- if (n_dummy == 1L) logical(0) else rep(TRUE, n)

   share_positive <- if (n > 0L && any(valid) && all(!is.na(payment[valid]))) {
      mean(payment[valid] > 0)
   } else {
      NA_real_
   }
   mean_payment <- if (n > 0L && any(valid) && all(!is.na(payment[valid]))) {
      mean(payment[valid])
   } else {
      NA_real_
   }
   links <- if (ncol(ann_mat) > 0L && n > 0L) {
      which(ann_mat > 0, arr.ind = TRUE)
   } else {
      matrix(integer(0), ncol = 2L)
   }
   n_links <- NROW(links)
   new_annuity_rate <- if (n > 0L && any(valid) && ncol(ann_mat) > 0L) {
      mean(rowSums(ann_mat[valid, , drop = FALSE] > 0) > 0)
   } else if (n > 0L && any(valid)) {
      0
   } else {
      NA_real_
   }

   annuity_age <- NA_real_
   annuity_male <- NA_real_
   if (n_links > 0L && !is.null(pool_of_annuities) &&
       NROW(pool_of_annuities) > 0L) {
      idx <- as.integer(ann_mat[links])
      idx <- idx[idx >= 1L & idx <= NROW(pool_of_annuities)]
      if (length(idx)) {
         ann <- pool_of_annuities[idx, , drop = FALSE]
         if (all(c("Entering_year", "Birth_year") %in% names(ann))) {
            annuity_age <- mean(as.numeric(ann$Entering_year) -
                                   as.numeric(ann$Birth_year))
         }
         if ("Gender" %in% names(ann)) {
            annuity_male <- mean(ann$Gender == "m")
         }
      }
   }

   data.frame(
      pool_type = pool_type,
      reserve_class = as.integer(reserve_class),
      dev_year = as.integer(dev_year),
      n = as.integer(n),
      n_dummy = as.integer(n_dummy),
      n_eff = as.integer(n_eff),
      empty = n_eff == 0L,
      thin = n_eff > 0L & n_eff < thin_below,
      expected_claims = NA_integer_,
      share_positive_payment = share_positive,
      mean_payment = mean_payment,
      new_annuity_links = as.integer(n_links),
      new_annuity_rate = new_annuity_rate,
      annuity_mean_age = annuity_age,
      annuity_share_male = annuity_male,
      stringsAsFactors = FALSE
   )
}

.m2_cell_list <- function(pools) {
   out <- list()
   rc_attr <- attr(pools, "reserve_classes")
   start_of_tail <- as.integer(attr(pools, "start_of_tail"))
   number_of_reserve_classes <- length(rc_attr) + 1L
   pretail <- pools[[1L]]
   tail <- pools[[2L]]
   for (rc_idx in seq_len(number_of_reserve_classes)) {
      reserve_class <- rc_idx - 1L
      if (rc_idx <= length(pretail)) {
         for (d in seq_along(pretail[[rc_idx]])) {
            out[[length(out) + 1L]] <- list(
               type = "pretail", reserve_class = reserve_class,
               dev_year = d + 1L, df = pretail[[rc_idx]][[d]]
            )
         }
      }
   }
   for (rc_idx in seq_len(number_of_reserve_classes)) {
      reserve_class <- rc_idx - 1L
      if (rc_idx <= length(tail)) {
         out[[length(out) + 1L]] <- list(
            type = "tail", reserve_class = reserve_class,
            dev_year = start_of_tail, df = tail[[rc_idx]]
         )
      }
   }
   out
}

pool_diagnostics <- function(pools,
                             large_claims_list = NULL,
                             first_orig_year = NULL,
                             last_orig_year = NULL,
                             exposure = NULL,
                             years_for_ibnr_pools = NULL,
                             thin_below = 5L) {
   if (!is.list(pools) || length(pools) < 3L ||
       is.null(attr(pools, "reserve_classes")) ||
       is.null(attr(pools, "start_of_tail"))) {
      stop("pools muss die Ausgabe von generate_pools() sein.", call. = FALSE)
   }
   thin_below <- .m2_int_scalar(thin_below, "thin_below", min = 1L)
   pool_of_annuities <- pools[[3L]]

   zeilen <- lapply(.m2_cell_list(pools), function(cell) {
      .m2_cell_stats(cell$df, cell$reserve_class, cell$dev_year, cell$type,
                     pool_of_annuities, thin_below)
   })

   if (!is.null(large_claims_list)) {
      if (!is.data.frame(large_claims_list)) {
         stop("large_claims_list muss ein data.frame sein.", call. = FALSE)
      }
      if (is.null(first_orig_year) || is.null(last_orig_year)) {
         stop("first_orig_year und last_orig_year sind fuer IBNR-Pools noetig.",
              call. = FALSE)
      }
      first_orig_year <- .m2_int_scalar(first_orig_year, "first_orig_year")
      last_orig_year <- .m2_int_scalar(last_orig_year, "last_orig_year")
      prep <- sicr_prepare_ibnr(
         large_claims_list = large_claims_list,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year,
         exposure = exposure,
         years_for_ibnr_pools = years_for_ibnr_pools
      )
      ibnr_list <- prep[[1L]]
      ibnr_pools <- prep[[2L]]
      erwartet <- if (NROW(ibnr_list) > 0L) {
         table(ibnr_list$Dev_year_of_growing_large)
      } else {
         integer(0)
      }
      for (k in seq_along(ibnr_pools)) {
         dev_year <- k + 1L
         n <- length(ibnr_pools[[k]])
         expected <- if (as.character(dev_year) %in% names(erwartet)) {
            as.integer(erwartet[[as.character(dev_year)]])
         } else {
            0L
         }
         zeilen[[length(zeilen) + 1L]] <- data.frame(
            pool_type = "ibnr",
            reserve_class = NA_integer_,
            dev_year = as.integer(dev_year),
            n = as.integer(n),
            n_dummy = 0L,
            n_eff = as.integer(n),
            empty = n == 0L,
            thin = n > 0L & n < thin_below,
            expected_claims = expected,
            share_positive_payment = NA_real_,
            mean_payment = NA_real_,
            new_annuity_links = NA_integer_,
            new_annuity_rate = NA_real_,
            annuity_mean_age = NA_real_,
            annuity_share_male = NA_real_,
            stringsAsFactors = FALSE
         )
      }
   }

   occupancy <- do.call(rbind, zeilen)
   rownames(occupancy) <- NULL
   list(
      occupancy = occupancy,
      composition = pool_composition(pools, large_claims_list = large_claims_list,
                                     first_orig_year = first_orig_year,
                                     last_orig_year = last_orig_year,
                                     years_for_ibnr_pools = years_for_ibnr_pools,
                                     exposure = exposure, thin_below = thin_below),
      parameters = pool_parameters(pools, large_claims_list = large_claims_list,
                                   first_orig_year = first_orig_year,
                                   last_orig_year = last_orig_year,
                                   years_for_ibnr_pools = years_for_ibnr_pools,
                                   exposure = exposure),
      thin_below = thin_below
   )
}

pool_composition <- function(pools,
                             large_claims_list = NULL,
                             first_orig_year = NULL,
                             last_orig_year = NULL,
                             years_for_ibnr_pools = NULL,
                             exposure = NULL,
                             thin_below = 5L) {
   if (!is.list(pools) || length(pools) < 3L ||
       is.null(attr(pools, "reserve_classes"))) {
      stop("pools muss die Ausgabe von generate_pools() sein.", call. = FALSE)
   }
   thin_below <- .m2_int_scalar(thin_below, "thin_below", min = 1L)
   cells <- .m2_cell_list(pools)
   pool_of_annuities <- pools[[3L]]
   werte <- list()
   add <- function(component, metric, value) {
      werte[[length(werte) + 1L]] <<- data.frame(
         component = component, metric = metric,
         value = as.numeric(value), stringsAsFactors = FALSE
      )
   }

   for (typ in c("pretail", "tail")) {
      typ_cells <- Filter(function(z) z$type == typ, cells)
      dfs <- lapply(typ_cells, `[[`, "df")
      stats <- lapply(typ_cells, function(z) {
         .m2_cell_stats(z$df, z$reserve_class, z$dev_year, z$type,
                        pool_of_annuities, thin_below)
      })
      occ <- if (length(stats)) do.call(rbind, stats) else NULL
      alle_payments <- unlist(lapply(dfs, function(df) {
         if ("Ind_cl_payment_cal" %in% names(df)) {
            as.numeric(df$Ind_cl_payment_cal)
         } else {
            numeric(0)
         }
      }))
      valid_rows <- if (!is.null(occ)) {
         sum(occ$n_eff)
      } else {
         0L
      }
      # Dummy-Zeilen nicht in die Zahlungszusammensetzung aufnehmen.
      nicht_dummy_payments <- unlist(lapply(seq_along(dfs), function(i) {
         df <- dfs[[i]]
         if (!("Ind_cl_payment_cal" %in% names(df))) return(numeric(0))
         p <- as.numeric(df$Ind_cl_payment_cal)
         if (occ$n_dummy[i] == 1L) numeric(0) else p
      }))
      ann_rate <- if (!is.null(occ) && any(occ$n_eff > 0L)) {
         weighted.mean(occ$new_annuity_rate[occ$n_eff > 0L],
                       occ$n_eff[occ$n_eff > 0L], na.rm = TRUE)
      } else {
         NA_real_
      }
      add(typ, "n_cells", NROW(occ))
      add(typ, "n_pool_rows", if (is.null(occ)) 0 else sum(occ$n))
      add(typ, "n_dummy_rows", if (is.null(occ)) 0 else sum(occ$n_dummy))
      add(typ, "n_effective_rows", valid_rows)
      add(typ, "n_empty_cells", if (is.null(occ)) 0 else sum(occ$empty))
      add(typ, "n_thin_cells", if (is.null(occ)) 0 else sum(occ$thin))
      add(typ, "share_positive_payment",
          if (length(nicht_dummy_payments)) {
             mean(nicht_dummy_payments > 0)
          } else {
             NA_real_
          })
      add(typ, "mean_payment",
          if (length(nicht_dummy_payments)) {
             mean(nicht_dummy_payments)
          } else {
             NA_real_
          })
      add(typ, "median_payment",
          if (length(nicht_dummy_payments)) {
             stats::median(nicht_dummy_payments)
          } else {
             NA_real_
          })
      add(typ, "new_annuity_links",
          if (is.null(occ)) 0 else sum(occ$new_annuity_links, na.rm = TRUE))
      add(typ, "new_annuity_rate", ann_rate)
   }

   if (!is.null(pool_of_annuities) && NROW(pool_of_annuities) > 0L) {
      ann <- pool_of_annuities
      add("annuities", "n_pool_of_annuities", NROW(ann))
      if (all(c("Entering_year", "Birth_year") %in% names(ann))) {
         add("annuities", "mean_age_at_entering",
             mean(as.numeric(ann$Entering_year) - as.numeric(ann$Birth_year)))
      }
      if ("Gender" %in% names(ann)) {
         add("annuities", "share_male", mean(ann$Gender == "m"))
         add("annuities", "share_female", mean(ann$Gender %in% c("f", "w")))
      }
      if ("Annual_payment" %in% names(ann)) {
         add("annuities", "mean_annual_payment",
             mean(as.numeric(ann$Annual_payment)))
      }
      if ("Dynamic" %in% names(ann)) {
         add("annuities", "share_dynamic", mean(as.numeric(ann$Dynamic) != 0))
      }
   }
   alle_spalten <- unique(unlist(lapply(cells, function(z) names(z$df))))
   add("payment_types", "claim_payment_columns",
       sum(grepl("^Ind_.*payment", alle_spalten)))
   add("payment_types", "new_annuity_slots",
       sum(grepl("^New_annuity_", alle_spalten)))

   if (!is.null(large_claims_list) && is.data.frame(large_claims_list)) {
      add("large_claims", "n", NROW(large_claims_list))
      if ("Origin_year" %in% names(large_claims_list) &&
          NROW(large_claims_list) > 0L) {
         add("large_claims", "origin_year_min",
             min(as.numeric(large_claims_list$Origin_year)))
         add("large_claims", "origin_year_max",
             max(as.numeric(large_claims_list$Origin_year)))
      }
      if ("Cl_reserve" %in% names(large_claims_list) &&
          NROW(large_claims_list) > 0L) {
         add("large_claims", "reserve_total",
             sum(as.numeric(large_claims_list$Cl_reserve)))
         add("large_claims", "reserve_median",
             stats::median(as.numeric(large_claims_list$Cl_reserve)))
      }
      if ("Large_since" %in% names(large_claims_list) &&
          NROW(large_claims_list) > 0L) {
         add("large_claims", "large_since_min",
             min(as.numeric(large_claims_list$Large_since)))
         add("large_claims", "large_since_max",
             max(as.numeric(large_claims_list$Large_since)))
      }
   }

   if (!is.null(large_claims_list)) {
      if (is.null(first_orig_year) || is.null(last_orig_year)) {
         stop("first_orig_year und last_orig_year sind fuer IBNR-Pools noetig.",
              call. = FALSE)
      }
      prep <- sicr_prepare_ibnr(
         large_claims_list = large_claims_list,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year,
         exposure = exposure,
         years_for_ibnr_pools = years_for_ibnr_pools
      )
      ibnr_pools <- prep[[2L]]
      laengen <- lengths(ibnr_pools)
      add("ibnr", "n_expected_claims", NROW(prep[[1L]]))
      add("ibnr", "n_pools_nonempty", sum(laengen > 0L))
      add("ibnr", "n_pools_empty", sum(laengen == 0L))
      add("ibnr", "n_pools_thin", sum(laengen > 0L & laengen < thin_below))
   }

   out <- do.call(rbind, werte)
   rownames(out) <- NULL
   out
}

pool_parameters <- function(pools,
                            large_claims_list = NULL,
                            first_orig_year = NULL,
                            last_orig_year = NULL,
                            years_for_ibnr_pools = NULL,
                            exposure = NULL) {
   if (!is.list(pools) || length(pools) < 3L ||
       is.null(attr(pools, "reserve_classes")) ||
       is.null(attr(pools, "years_for_pools"))) {
      stop("pools muss die Ausgabe von generate_pools() sein.", call. = FALSE)
   }
   rc_attr <- attr(pools, "reserve_classes")
   start_of_tail <- attr(pools, "start_of_tail")
   end_of_tail <- attr(pools, "end_of_tail")
   years <- sort(unique(as.integer(attr(pools, "years_for_pools"))))
   zeilen <- list()
   add <- function(parameter, value) {
      zeilen[[length(zeilen) + 1L]] <<- data.frame(
         parameter = parameter, value = as.character(value),
         stringsAsFactors = FALSE
      )
   }
   add("reserve_classes", paste(rc_attr, collapse = ";"))
   add("n_reserve_classes", length(rc_attr) + 1L)
   add("index_year", attr(pools, "index_year"))
   add("threshold_G", attr(pools, "threshold"))
   add("start_of_tail_M_plus_1", start_of_tail)
   add("M", start_of_tail - 1)
   add("end_of_tail_T", end_of_tail)
   add("lower_outlier_limit", attr(pools, "lower_outlier_limit"))
   add("upper_outlier_limit", attr(pools, "upper_outlier_limit"))
   add("history_first", if (length(years)) min(years) else NA)
   add("history_last", if (length(years)) max(years) else NA)
   add("history_years", length(years))
   add("history_window", paste(years, collapse = ";"))
   add("n_pretail_cells",
       length(pools[[1L]]) * if (length(pools[[1L]])) {
          length(pools[[1L]][[1L]])
       } else {
          0L
       })
   add("n_tail_cells", length(pools[[2L]]))
   add("pool_of_annuities_rows", NROW(pools[[3L]]))
   if (!is.null(years_for_ibnr_pools)) {
      ibnr_years <- sort(unique(as.integer(years_for_ibnr_pools)))
      add("ibnr_history_first", min(ibnr_years))
      add("ibnr_history_last", max(ibnr_years))
      add("ibnr_history_years", length(ibnr_years))
   } else {
      add("ibnr_history_window", "all")
   }
   if (!is.null(first_orig_year)) add("first_orig_year", first_orig_year)
   if (!is.null(last_orig_year)) add("last_orig_year", last_orig_year)
   if (!is.null(large_claims_list) && is.data.frame(large_claims_list)) {
      add("n_large_claims", NROW(large_claims_list))
      if ("Origin_year" %in% names(large_claims_list) &&
          NROW(large_claims_list) > 0L) {
         add("large_claims_origin_first",
             min(as.numeric(large_claims_list$Origin_year)))
         add("large_claims_origin_last",
             max(as.numeric(large_claims_list$Origin_year)))
      }
      if ("Cl_reserve" %in% names(large_claims_list) &&
          NROW(large_claims_list) > 0L) {
         add("large_claims_reserve_total",
             sum(as.numeric(large_claims_list$Cl_reserve)))
      }
   }
   out <- do.call(rbind, zeilen)
   rownames(out) <- NULL
   out
}

.m2_scenario_context <- function(config, cache = NULL) {
   if (!is.list(config)) stop("config muss eine benannte Liste sein.",
                              call. = FALSE)
   required <- c("claims_data", "historic_indices", "first_orig_year",
                 "last_orig_year", "threshold", "reserve_classes",
                 "index_year", "years_for_pools",
                 "start_of_tail", "end_of_tail")
   unbekannt <- setdiff(names(config), .m2_config_fields())
   if (length(unbekannt)) {
      stop("Unbekannte Parameter in config: ",
           paste(unbekannt, collapse = ", "), call. = FALSE)
   }
   fehlt <- required[vapply(required, function(nm) is.null(config[[nm]]),
                            logical(1L))]
   if (length(fehlt)) {
      stop("config fehlt: ", paste(fehlt, collapse = ", "), call. = FALSE)
   }
   first_orig_year <- .m2_int_scalar(config$first_orig_year, "first_orig_year")
   last_orig_year <- .m2_int_scalar(config$last_orig_year, "last_orig_year")
   index_year <- .m2_int_scalar(config$index_year, "index_year")
   start_of_tail <- .m2_int_scalar(config$start_of_tail, "start_of_tail",
                                   min = 3L)
   end_of_tail <- .m2_int_scalar(config$end_of_tail, "end_of_tail",
                                 min = start_of_tail)
   threshold <- .m2_num_scalar(config$threshold, "threshold")
   expected_year <- .m2_int_scalar(
      .m2_default(config$expected_year_of_growing_large, 3L),
      "expected_year_of_growing_large", min = 1L
   )
   index_gross_future <- .m2_num_scalar(
      .m2_default(config$index_gross_future, 0), "index_gross_future")
   index_re_future <- .m2_num_scalar(
      .m2_default(config$index_re_future, 0), "index_re_future")
   lower_outlier_limit <- .m2_default(config$lower_outlier_limit, -Inf)
   upper_outlier_limit <- .m2_default(config$upper_outlier_limit, Inf)
   if (!is.numeric(lower_outlier_limit) || length(lower_outlier_limit) != 1L ||
       is.na(lower_outlier_limit)) {
      stop("lower_outlier_limit muss eine Zahl sein.", call. = FALSE)
   }
   if (!is.numeric(upper_outlier_limit) || length(upper_outlier_limit) != 1L ||
       is.na(upper_outlier_limit)) {
      stop("upper_outlier_limit muss eine Zahl sein.", call. = FALSE)
   }
   history_column <- .m2_default(config$history_column, "Cl_payment_cal")
   if (!is.null(cache)) .m2_case_cache_check(cache)

   settings <- list(
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      index_year = index_year,
      start_of_tail = start_of_tail,
      end_of_tail = end_of_tail,
      threshold = threshold,
      expected_year = expected_year,
      index_gross_future = index_gross_future,
      index_re_future = index_re_future,
      lower_outlier_limit = lower_outlier_limit,
      upper_outlier_limit = upper_outlier_limit,
      history_column = history_column
   )
   baue_vorbereitung <- function() {
      indices <- sicr::add_transition_factor(
         sicr::expand_historic_indices(config$historic_indices,
                                       first_orig_year = first_orig_year,
                                       last_orig_year = last_orig_year,
                                       index_gross_future = index_gross_future,
                                       index_re_future = index_re_future),
         index_year = index_year
      )
      extended <- sicr_prepare_data(
         claims_data = config$claims_data,
         indices = indices,
         threshold = threshold,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year,
         expected_year_of_growing_large = expected_year,
         reserve_classes = config$reserve_classes,
         pool_of_annuities = config$pool_of_annuities
      )
      large_claims_list <- sicr::generate_claims_list(
         extended, first_orig_year, last_orig_year
      )
      history <- sicr_generate_history_per_claim(
         extended, history_column, first_orig_year, last_orig_year
      )
      list(indices = indices, extended = extended,
           large_claims_list = large_claims_list, history = history)
   }
   baue_pools <- function(extended) {
      sicr_generate_pools(
         extended_claims_data = extended,
         reserve_classes = config$reserve_classes,
         years_for_pools = config$years_for_pools,
         start_of_tail = start_of_tail,
         end_of_tail = end_of_tail,
         lower_outlier_limit = lower_outlier_limit,
         upper_outlier_limit = upper_outlier_limit,
         pool_of_annuities = config$pool_of_annuities
      )
   }
   prep_key <- function() {
      .m2_case_effective_key(.m2_case_prep_inputs(
         claims_data = config$claims_data,
         historic_indices = config$historic_indices,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year,
         threshold = threshold,
         reserve_classes = config$reserve_classes,
         pool_of_annuities = config$pool_of_annuities,
         expected_year = expected_year,
         index_year = index_year,
         index_gross_future = index_gross_future,
         index_re_future = index_re_future,
         history_column = history_column
      ))
   }
   pools_key <- function(prep_id) {
      .m2_case_effective_key(list(
         prep_id = prep_id,
         inputs = .m2_case_pool_inputs(
            reserve_classes = config$reserve_classes,
            years_for_pools = config$years_for_pools,
            start_of_tail = start_of_tail,
            end_of_tail = end_of_tail,
            lower_outlier_limit = lower_outlier_limit,
            upper_outlier_limit = upper_outlier_limit,
            pool_of_annuities = config$pool_of_annuities,
            tail_form = "linear", tail_shape = 1, tail_rate = 1
         )
      ))
   }
   list(settings = settings, config = config, cache = cache,
        baue_vorbereitung = baue_vorbereitung, baue_pools = baue_pools,
        prep_key = prep_key, pools_key = pools_key)
}

.m2_scenario_settings <- function(config) {
   .m2_scenario_context(config)$settings
}

# Interne Vorbereitung ohne Pools fuer Aufrufer, die nur die invarianten
# vorbereiteten Daten (z. B. die Bootstrap-Basis) benoetigen. Verwendet
# denselben Validierungs-/Cache-Pfad wie sicr_scenario_build().
.m2_scenario_prepare <- function(config, cache = NULL) {
   ctx <- .m2_scenario_context(config, cache)
   if (is.null(cache)) {
      vorbereitung <- ctx$baue_vorbereitung()
      id <- NULL
   } else {
      prep <- .m2_case_prep_get(cache, ctx$prep_key(),
                                 ctx$baue_vorbereitung)
      vorbereitung <- prep$value
      id <- prep$id
   }
   list(settings = ctx$settings, prep_id = id,
        indices = vorbereitung$indices,
        extended = vorbereitung$extended,
        large_claims_list = vorbereitung$large_claims_list,
        history = vorbereitung$history)
}

sicr_scenario_build <- function(config, cache = NULL) {
   ctx <- .m2_scenario_context(config, cache)
   if (is.null(cache)) {
      vorbereitung <- ctx$baue_vorbereitung()
      pools <- ctx$baue_pools(vorbereitung$extended)
   } else {
      prep <- .m2_case_prep_get(cache, ctx$prep_key(),
                                 ctx$baue_vorbereitung)
      vorbereitung <- prep$value
      pools <- .m2_case_pools_get(
         cache,
         ctx$pools_key(prep$id),
         function() ctx$baue_pools(vorbereitung$extended)
      )
   }
   list(
      config = config,
      indices = vorbereitung$indices,
      extended = vorbereitung$extended,
      pools = pools,
      large_claims_list = vorbereitung$large_claims_list,
      history = vorbereitung$history
   )
}

.m2_risk_summary <- function(x, level) {
   n <- length(x)
   q <- as.numeric(stats::quantile(x, probs = c(0.5, level), names = FALSE,
                                   type = 7))
   tail_wert <- x[x >= q[2L]]
   tvar <- if (length(tail_wert)) mean(tail_wert) else q[2L]
   c(mean = mean(x),
     sd = if (n > 1L) stats::sd(x) else NA_real_,
     median = q[1L],
     var = q[2L],
     tvar = tvar)
}

sicr_scenario_run <- function(base,
                              overrides = list(),
                              n = 1L,
                              seed = 12345L,
                              level = 0.95,
                              progress = FALSE,
                              cache = NULL,
                              context = NULL) {
   n <- .m2_int_scalar(n, "n", min = 1L)
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
       !is.finite(seed)) {
      stop("seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   seed <- as.integer(seed)
   if (!is.numeric(level) || length(level) != 1L || is.na(level) ||
       !is.finite(level) || level <= 0 || level >= 1) {
      stop("level muss im Bereich (0, 1) liegen.", call. = FALSE)
   }
   if (!is.logical(progress) || length(progress) != 1L) {
      stop("progress muss TRUE oder FALSE sein.", call. = FALSE)
   }
   merged <- .m2_merge_config(base, overrides)
   case <- sicr_scenario_build(merged, cache = cache)

   had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   old_seed <- if (had_seed) get(".Random.seed", envir = .GlobalEnv,
                                 inherits = FALSE) else NULL
   on.exit({
      if (had_seed) {
         assign(".Random.seed", old_seed, envir = .GlobalEnv)
      } else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
         rm(".Random.seed", envir = .GlobalEnv)
      }
   }, add = TRUE)

   start_time <- Sys.time()
   sims <- sicr_batch(
      seeds = seed - 1L + seq_len(n),
      large_claims_list = case$large_claims_list,
      first_orig_year = merged$first_orig_year,
      last_orig_year = merged$last_orig_year,
      pools = case$pools,
      indices = case$indices,
      history = case$history,
      exposure = merged$exposure,
      years_for_ibnr_pools = merged$years_for_ibnr_pools,
      active_annuities = merged$active_annuities,
      age_shift = merged$age_shift,
      mortality = merged$mortality,
      reinsurance = merged$reinsurance,
      progress = FALSE,
      summary = FALSE,
      context = context
   )
   realisations <- vector("list", n)
   for (i in seq_len(n)) {
      if (progress) {
         cat(sprintf("\r%d of %d (%d%%)", i, n, as.integer(100 * i / n)))
         utils::flush.console()
      }
      sim <- sims[[i]]
      gross <- sum(sim[, , "Gross_sum"])
      ceded <- sum(sim[, , "Reinsurance_sum"])
      realisations[[i]] <- data.frame(
         realisation = i,
         seed = seed + i - 1L,
         gross = gross,
         ceded = ceded,
         net = gross - ceded,
         stringsAsFactors = FALSE
      )
   }
   if (progress) cat("\n")
   realisations <- do.call(rbind, realisations)

   gross_s <- .m2_risk_summary(realisations$gross, level)
   ceded_s <- .m2_risk_summary(realisations$ceded, level)
   net_s <- .m2_risk_summary(realisations$net, level)
   metrics <- data.frame(
      gross_mean = gross_s[["mean"]],
      gross_sd = gross_s[["sd"]],
      gross_median = gross_s[["median"]],
      gross_var = gross_s[["var"]],
      gross_tvar = gross_s[["tvar"]],
      ceded_mean = ceded_s[["mean"]],
      ceded_var = ceded_s[["var"]],
      net_mean = net_s[["mean"]],
      net_sd = net_s[["sd"]],
      net_median = net_s[["median"]],
      net_var = net_s[["var"]],
      net_tvar = net_s[["tvar"]],
      stringsAsFactors = FALSE
   )
   list(
      realisations = realisations,
      metrics = metrics,
      n = n,
      seed = seed,
      seed_range = c(seed, seed + n - 1L),
      level = level,
      overrides = overrides,
      config = merged,
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                             units = "secs"))
   )
}

sicr_scenarios <- function(base,
                           scenarios = list(),
                           n = 10L,
                           seed = 12345L,
                           include_baseline = TRUE,
                           level = 0.95,
                           progress = FALSE,
                           cache = NULL,
                           context = NULL) {
   if (!is.list(scenarios)) {
      stop("scenarios muss eine benannte Liste von Overrides sein.",
           call. = FALSE)
   }
   if (length(scenarios) &&
       (is.null(names(scenarios)) || any(!nzchar(names(scenarios))))) {
      stop("scenarios muss benannt sein.", call. = FALSE)
   }
   if (!is.logical(include_baseline) || length(include_baseline) != 1L) {
      stop("include_baseline muss TRUE oder FALSE sein.", call. = FALSE)
   }
   if (include_baseline && "baseline" %in% names(scenarios)) {
      stop("'baseline' ist fuer include_baseline = TRUE reserviert.",
           call. = FALSE)
   }
   if (include_baseline) scenarios <- c(list(baseline = list()), scenarios)
   if (!length(scenarios)) {
      stop("scenarios darf nicht leer sein.", call. = FALSE)
   }
   if (is.null(cache)) cache <- sicr_case_cache_new()
   else .m2_case_cache_check(cache)
   if (is.null(context)) context <- .sicr_setup_context_new()
   else if (!is.environment(context)) {
      stop("context muss NULL oder ein Setup-Kontext sein.", call. = FALSE)
   }

   start_time <- Sys.time()
   zeilen <- vector("list", length(scenarios))
   realisations <- vector("list", length(scenarios))
   overrides_gespeichert <- vector("list", length(scenarios))
   names(realisations) <- names(overrides_gespeichert) <- names(scenarios)
   for (i in seq_along(scenarios)) {
      nm <- names(scenarios)[i]
      run <- sicr_scenario_run(base, scenarios[[i]], n = n, seed = seed,
                               level = level, progress = progress,
                               cache = cache, context = context)
      zeilen[[i]] <- cbind(
         data.frame(scenario = nm, stringsAsFactors = FALSE),
         run$metrics
      )
      realisations[[nm]] <- run$realisations
      overrides_gespeichert[[nm]] <- scenarios[[i]]
   }
   out <- do.call(rbind, zeilen)
   rownames(out) <- NULL
   attr(out, "n") <- as.integer(n)
   attr(out, "seed") <- as.integer(seed)
   attr(out, "seed_range") <- c(as.integer(seed), as.integer(seed) + as.integer(n) - 1L)
   attr(out, "level") <- level
   attr(out, "overrides") <- overrides_gespeichert
   attr(out, "realisations") <- realisations
   attr(out, "elapsed_seconds") <- as.numeric(
      difftime(Sys.time(), start_time, units = "secs")
   )
   out
}

sicr_tornado <- function(result, metric = "gross_mean",
                         baseline = "baseline") {
   if (!is.data.frame(result) || !("scenario" %in% names(result))) {
      stop("result muss die Ausgabe von sicr_scenarios() sein.", call. = FALSE)
   }
   if (!is.character(metric) || length(metric) != 1L ||
       !(metric %in% names(result))) {
      stop("metric muss eine Spalte von result sein.", call. = FALSE)
   }
   if (!is.character(baseline) || length(baseline) != 1L) {
      stop("baseline muss ein Szenarioname sein.", call. = FALSE)
   }
   base_idx <- which(result$scenario == baseline)
   if (!length(base_idx)) {
      stop("Baseline-Szenario '", baseline, "' fehlt in result.",
           call. = FALSE)
   }
   base_value <- as.numeric(result[[metric]][base_idx[1L]])
   keep <- result$scenario != baseline
   if (!any(keep)) {
      out <- data.frame(scenario = character(0), value = numeric(0),
                        delta = numeric(0), delta_pct = numeric(0),
                        stringsAsFactors = FALSE)
      attr(out, "metric") <- metric
      attr(out, "baseline") <- baseline
      attr(out, "baseline_value") <- base_value
      return(out)
   }
   werte <- as.numeric(result[[metric]][keep])
   delta <- werte - base_value
   out <- data.frame(
      scenario = result$scenario[keep],
      value = werte,
      delta = delta,
      delta_pct = if (base_value != 0) 100 * delta / abs(base_value) else NA_real_,
      stringsAsFactors = FALSE
   )
   out <- out[order(-abs(out$delta), out$scenario), , drop = FALSE]
   rownames(out) <- NULL
   attr(out, "metric") <- metric
   attr(out, "baseline") <- baseline
   attr(out, "baseline_value") <- base_value
   out
}

sicr_scenario_grid <- function(base, history_short_fraction = 0.5,
                               index_step = 0.02,
                               boundary_factor = c(0.8, 1.25),
                               outlier_limits = NULL) {
   if (!is.list(base)) stop("base muss eine benannte Liste sein.",
                            call. = FALSE)
   required <- c("threshold", "reserve_classes", "years_for_pools",
                 "start_of_tail", "end_of_tail", "first_orig_year",
                 "last_orig_year")
   fehlt <- required[vapply(required, function(nm) is.null(base[[nm]]),
                            logical(1L))]
   if (length(fehlt)) {
      stop("base fehlt: ", paste(fehlt, collapse = ", "), call. = FALSE)
   }
   if (!is.numeric(history_short_fraction) ||
       length(history_short_fraction) != 1L ||
       history_short_fraction <= 0 || history_short_fraction >= 1) {
      stop("history_short_fraction muss in (0, 1) liegen.", call. = FALSE)
   }
   if (!is.numeric(index_step) || length(index_step) != 1L ||
       index_step < 0) {
      stop("index_step muss nichtnegativ sein.", call. = FALSE)
   }
   if (!is.numeric(boundary_factor) || length(boundary_factor) != 2L ||
       any(boundary_factor <= 0)) {
      stop("boundary_factor muss zwei positive Zahlen enthalten.",
           call. = FALSE)
   }
   G <- .m2_num_scalar(base$threshold, "threshold")
   rc <- as.numeric(base$reserve_classes)
   if (!length(rc)) stop("reserve_classes darf nicht leer sein.", call. = FALSE)
   years <- sort(unique(as.integer(base$years_for_pools)))
   if (!length(years)) stop("years_for_pools darf nicht leer sein.",
                            call. = FALSE)
   M <- base$start_of_tail - 1
   T <- base$end_of_tail
   M_low <- max(2, M - 2)
   M_high <- M + 2
   T_low <- max(as.integer(base$start_of_tail), as.integer(T) - 10L)
   T_high <- as.integer(T) + 10L
   rc_low <- c(rc[1L], rc[-1L] * boundary_factor[1L])
   rc_high <- c(rc[1L], rc[-1L] * boundary_factor[2L])
   hist_n <- max(1L, floor(length(years) * history_short_fraction))
   hist_low <- tail(years, hist_n)
   ext <- length(years) - length(hist_low)
   hist_high <- seq.int(min(years) - ext, max(years))
   hist_low_ov <- list(years_for_pools = hist_low)
   hist_high_ov <- list(years_for_pools = hist_high)
   if (!is.null(base$years_for_ibnr_pools)) {
      hist_low_ov$years_for_ibnr_pools <- hist_low
      hist_high_ov$years_for_ibnr_pools <- hist_high
   }
   idx_g <- .m2_default(base$index_gross_future, 0)
   idx_r <- .m2_default(base$index_re_future, 0)
   if (is.null(outlier_limits)) {
      outlier_limits <- list(
         tight = list(lower_outlier_limit = 0,
                      upper_outlier_limit = G),
         loose = list(lower_outlier_limit = -Inf,
                      upper_outlier_limit = 5 * G)
      )
   }
   if (!is.list(outlier_limits) ||
       is.null(outlier_limits$tight) || is.null(outlier_limits$loose)) {
      stop("outlier_limits muss tight und loose enthalten.", call. = FALSE)
   }
   list(
      G_low = list(threshold = G * 0.8),
      G_high = list(threshold = G * 1.2),
      M_low = list(start_of_tail = as.integer(M_low + 1)),
      M_high = list(start_of_tail = as.integer(M_high + 1)),
      T_low = list(end_of_tail = as.integer(T_low)),
      T_high = list(end_of_tail = as.integer(T_high)),
      reserve_classes_low = list(reserve_classes = rc_low),
      reserve_classes_high = list(reserve_classes = rc_high),
      history_low = hist_low_ov,
      history_high = hist_high_ov,
      index_low = list(
         index_gross_future = max(0, idx_g - index_step),
         index_re_future = max(0, idx_r - index_step)
      ),
      index_high = list(
         index_gross_future = idx_g + index_step,
         index_re_future = idx_r + index_step
      ),
      outlier_tight = outlier_limits$tight,
      outlier_loose = outlier_limits$loose
   )
}
