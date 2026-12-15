# Empfehlung M4 (Schritte 1-2, adaptive Schwellen und 3.2.7-Schaetzung):
# Poolstabilitaet fuer Spaetgrossschaeden.
#
# ibnr_pool_groups() baut die IBNR-Pools unveraendert wie sicr 1.1.1 ueber
# prepare_ibnr() und fasst sie optional zusammen:
#   * group_from = k: alle Abwicklungsjahre >= k teilen sich einen Pool,
#   * min_pool_size = m: duenne IBNR-Pools werden mit benachbarten
#     Abwicklungsjahren gebuendelt, bis die Gruppe mindestens m historische
#     Schaeden enthaelt (die letzte Restgruppe wird mit der vorherigen
#     zusammengelegt),
#   * adaptive_target_rel_se = s: optionale datenabhaengige Schwelle je
#     Abwicklungsjahr aus dem beobachteten Variationskoeffizienten der
#     Poolwerte, die eine Gruppe mindestens ziehen muss, um das mittlere
#     Poolniveau mit relativer Standardabweichung <= s zu schaetzen
#     (adaptive_pool_threshold(); min_pool_size ist dann die Untergrenze,
#     adaptive_max_pool_size eine optionale Obergrenze).
# Die erwartete Anzahl kuenftiger IBNR-Schaeden und ihre Abwicklungsjahre
# bleiben unveraendert; nur die Hoehenziehung greift auf den gebuendelten Pool
# zu. sicr_pool_stability() ist eine duenne Huelle um sicr(), die diese
# gruppierten Pools in die unveraenderte sicr()-Simulation einspeist.
# estimate_year_of_growing_large() schaetzt das Jahr des Grosswerdens aus den
# Grossschaeden mit voller Historie (Origin_year >= first_orig_year);
# prepare_data_growing_large() ist die optionale Huelle um sicr::prepare_data(),
# die fuer die gekuerzte Historie (Origin_year < first_orig_year) diesen
# Schaetzer statt des festen expected_year_of_growing_large verwendet.
# sicr_pool_threshold_calibration() validiert feste und adaptive Varianten mit
# der M3-Verteilungsabdeckung (distribution_coverage()) im Vignettenbeispiel;
# alle Varianten sind optional, Defaults und Paper-Konformitaet bleiben
# unveraendert.

if (!exists("sicr_scenario_build", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M2.R"))
}
if (!exists("distribution_coverage", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M3.R"))
}

.m4_int_scalar <- function(x, name, min = NULL) {
   if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x) ||
       x != floor(x)) {
      stop(name, " muss eine ganze Zahl sein.", call. = FALSE)
   }
   if (!is.null(min) && x < min) {
      stop(name, " muss mindestens ", min, " sein.", call. = FALSE)
   }
   as.integer(x)
}

.m4_num_scalar <- function(x, name, positive = FALSE) {
   if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x)) {
      stop(name, " muss eine endliche Zahl sein.", call. = FALSE)
   }
   if (positive && x <= 0) {
      stop(name, " muss groesser als 0 sein.", call. = FALSE)
   }
   as.numeric(x)
}

# Optionale adaptive Mindestpoolgroesse aus der beobachteten Streuung der
# Poolwerte: benoetigte Stichprobengroesse, damit der Standardfehler des
# Poolmittels hoechstens target_rel_se * |Mittelwert| ist. Bei weniger als
# zwei Werten, Mittelwert 0 oder Streuung 0 greift die Untergrenze
# min_pool_size (Default 2, damit Einzel- und Leerzellen gebuendelt werden).
adaptive_pool_threshold <- function(values,
                                    target_rel_se = 0.5,
                                    min_pool_size = 2L,
                                    max_pool_size = NULL) {
   target_rel_se <- .m4_num_scalar(target_rel_se, "target_rel_se",
                                   positive = TRUE)
   min_pool_size <- .m4_int_scalar(min_pool_size, "min_pool_size", min = 1L)
   if (!is.null(max_pool_size)) {
      max_pool_size <- .m4_int_scalar(max_pool_size, "max_pool_size",
                                      min = 1L)
      if (max_pool_size < min_pool_size) {
         stop("max_pool_size muss mindestens min_pool_size sein.",
              call. = FALSE)
      }
   }
   if (!is.numeric(values)) {
      stop("values muss numerisch sein.", call. = FALSE)
   }
   values <- as.numeric(values)
   if (any(!is.finite(values))) {
      stop("values darf nur endliche Werte enthalten.", call. = FALSE)
   }
   if (length(values) < 2L) return(as.integer(min_pool_size))
   mittel <- mean(values)
   streuung <- stats::sd(values)
   if (!is.finite(streuung) || streuung == 0 || mittel == 0) {
      return(as.integer(min_pool_size))
   }
   cv <- streuung / abs(mittel)
   required <- as.integer(ceiling((cv / target_rel_se)^2))
   required <- max(min_pool_size, required)
   if (!is.null(max_pool_size)) required <- min(max_pool_size, required)
   as.integer(required)
}

.m4_merge_under <- function(labels, sizes, thresholds) {
   repeat {
      ids <- unique(labels)
      if (length(ids) <= 1L) break
      under <- which(vapply(ids, function(id) {
         members <- labels == id
         sum(sizes[members]) < max(thresholds[members])
      }, logical(1)))
      if (!length(under)) break
      pos <- under[1L]
      target <- if (pos < length(ids)) pos + 1L else pos - 1L
      labels[labels == ids[pos]] <- ids[target]
   }
   match(labels, unique(labels))
}

.m4_group_labels <- function(pool_n, dev_years, min_pool_size, group_from,
                             thresholds = NULL) {
   n <- length(pool_n)
   labels <- seq_len(n)
   if (!is.null(group_from)) {
      idx <- which(dev_years >= group_from)
      if (length(idx)) labels[idx] <- min(idx)
   }
   if (!is.null(thresholds) || !is.null(min_pool_size)) {
      if (is.null(thresholds)) {
         thresholds <- rep(as.integer(min_pool_size), n)
      } else if (!is.null(min_pool_size)) {
         thresholds <- pmax(as.integer(thresholds), as.integer(min_pool_size))
      }
      labels <- .m4_merge_under(labels, pool_n, as.integer(thresholds))
   }
   match(labels, unique(labels))
}

ibnr_pool_groups <- function(large_claims_list,
                             first_orig_year,
                             last_orig_year,
                             exposure = NULL,
                             years_for_ibnr_pools = NULL,
                             min_pool_size = NULL,
                             group_from = NULL,
                             adaptive_target_rel_se = NULL,
                             adaptive_max_pool_size = NULL) {
   if (!is.data.frame(large_claims_list)) {
      stop("large_claims_list muss ein data.frame sein.", call. = FALSE)
   }
   first_orig_year <- .m4_int_scalar(first_orig_year, "first_orig_year")
   last_orig_year <- .m4_int_scalar(last_orig_year, "last_orig_year")
   if (last_orig_year <= first_orig_year) {
      stop("last_orig_year muss groesser als first_orig_year sein.",
           call. = FALSE)
   }
   max_dev_year <- last_orig_year - first_orig_year
   if (!is.null(min_pool_size)) {
      min_pool_size <- .m4_int_scalar(min_pool_size, "min_pool_size", min = 1L)
   }
   if (!is.null(group_from)) {
      group_from <- .m4_int_scalar(group_from, "group_from", min = 2L)
      if (group_from > max_dev_year) {
         stop("group_from darf hoechstens ", max_dev_year,
              " (letztes IBNR-Abwicklungsjahr) sein.", call. = FALSE)
      }
   }
   if (!is.null(adaptive_target_rel_se)) {
      adaptive_target_rel_se <- .m4_num_scalar(
         adaptive_target_rel_se, "adaptive_target_rel_se", positive = TRUE
      )
      if (!is.null(adaptive_max_pool_size)) {
         adaptive_max_pool_size <- .m4_int_scalar(
            adaptive_max_pool_size, "adaptive_max_pool_size", min = 1L
         )
         if (adaptive_max_pool_size <
             (if (is.null(min_pool_size)) 2L else min_pool_size)) {
            stop("adaptive_max_pool_size muss mindestens der Untergrenze ",
                 "der adaptiven Schwelle entsprechen.", call. = FALSE)
         }
      }
      if (!("Cl_reserve" %in% names(large_claims_list))) {
         stop("large_claims_list braucht Cl_reserve fuer adaptive Schwellen.",
              call. = FALSE)
      }
   } else if (!is.null(adaptive_max_pool_size)) {
      stop("adaptive_max_pool_size erfordert adaptive_target_rel_se.",
           call. = FALSE)
   }

   basis <- sicr::prepare_ibnr(
      large_claims_list = large_claims_list,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      exposure = exposure,
      years_for_ibnr_pools = years_for_ibnr_pools
   )
   ibnr_list <- basis[[1L]]
   base_pools <- basis[[2L]]
   dev_years <- seq_along(base_pools) + 1L
   pool_n <- lengths(base_pools)
   expected_claims <- vapply(dev_years, function(d) {
      if (NROW(ibnr_list) == 0L) {
         0L
      } else {
         as.integer(sum(as.integer(ibnr_list$Dev_year_of_growing_large) == d))
      }
   }, integer(1))

   adaptive_thresholds <- NULL
   adaptive_floor <- if (is.null(min_pool_size)) 2L else min_pool_size
   if (!is.null(adaptive_target_rel_se)) {
      adaptive_thresholds <- vapply(seq_along(base_pools), function(k) {
         idx <- base_pools[[k]]
         werte <- if (length(idx)) {
            as.numeric(large_claims_list$Cl_reserve[idx])
         } else {
            numeric(0)
         }
         adaptive_pool_threshold(
            werte,
            target_rel_se = adaptive_target_rel_se,
            min_pool_size = adaptive_floor,
            max_pool_size = adaptive_max_pool_size
         )
      }, integer(1))
   }
   group_id <- .m4_group_labels(
      pool_n, dev_years, min_pool_size, group_from,
      thresholds = adaptive_thresholds
   )
   groups <- data.frame(
      dev_year = as.integer(dev_years),
      pool_n = as.integer(pool_n),
      expected_claims = as.integer(expected_claims),
      group_id = as.integer(group_id),
      stringsAsFactors = FALSE
   )
   if (!is.null(adaptive_thresholds)) {
      groups$adaptive_required <- as.integer(adaptive_thresholds)
   }
   summary <- do.call(rbind, lapply(seq_len(max(group_id)), function(g) {
      members <- which(group_id == g)
      data.frame(
         group_id = as.integer(g),
         first_dev_year = as.integer(min(dev_years[members])),
         last_dev_year = as.integer(max(dev_years[members])),
         n_dev_years = as.integer(length(members)),
         pool_n = as.integer(sum(pool_n[members])),
         expected_claims = as.integer(sum(expected_claims[members])),
         stringsAsFactors = FALSE
      )
   }))
   if (!is.null(adaptive_thresholds)) {
      summary$adaptive_required_max <- vapply(
         summary$group_id,
         function(g) {
            max(adaptive_thresholds[group_id == g])
         },
         integer(1)
      )
   }
   groups$group_first_dev_year <-
      summary$first_dev_year[match(groups$group_id, summary$group_id)]
   groups$group_last_dev_year <-
      summary$last_dev_year[match(groups$group_id, summary$group_id)]
   groups$group_pool_n <-
      summary$pool_n[match(groups$group_id, summary$group_id)]
   groups$group_expected_claims <-
      summary$expected_claims[match(groups$group_id, summary$group_id)]

   grouped_pools <- vector("list", length(base_pools))
   group_members <- lapply(seq_len(max(group_id)), function(g) {
      as.integer(sort(unique(unlist(base_pools[which(group_id == g)],
                                           use.names = FALSE))))
   })
   min_expected_origin <- rep(NA_integer_, length(base_pools))
   sample_n <- integer(length(base_pools))
   for (k in seq_along(base_pools)) {
      d <- dev_years[k]
      erwartet <- if (NROW(ibnr_list) == 0L) {
         integer(0)
      } else {
         as.integer(ibnr_list$Origin_year[
            as.integer(ibnr_list$Dev_year_of_growing_large) == d
         ])
      }
      kandidaten <- group_members[[group_id[k]]]
      if (length(erwartet)) {
         min_expected_origin[k] <- min(erwartet)
         # sample_ibnr() verschiebt die Historie um
         # erwartetes Anfalljahr - historisches Anfalljahr; ein negativer
         # Abstand ist dort nicht vorgesehen und wuerde die Ausrichtung
         # brechen.
         kandidaten <- kandidaten[
            as.integer(large_claims_list$Origin_year[kandidaten]) <=
               min_expected_origin[k]
         ]
      }
      grouped_pools[[k]] <- as.integer(kandidaten)
      sample_n[k] <- length(kandidaten)
   }
   groups$min_expected_origin <- as.integer(min_expected_origin)
   groups$sample_n <- as.integer(sample_n)
   groups$excluded_by_origin <-
      as.integer(groups$group_pool_n - groups$sample_n)
   summary$sample_n_min <- vapply(summary$group_id, function(g) {
      as.integer(min(groups$sample_n[groups$group_id == g]))
   }, integer(1))
   summary$sample_n_max <- vapply(summary$group_id, function(g) {
      as.integer(max(groups$sample_n[groups$group_id == g]))
   }, integer(1))

   list(
      groups = groups,
      summary = summary,
      pools = grouped_pools,
      base_pools = base_pools,
      ibnr_list = ibnr_list,
      min_pool_size = min_pool_size,
      group_from = group_from,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      adaptive_target_rel_se = adaptive_target_rel_se,
      adaptive_max_pool_size = adaptive_max_pool_size,
      adaptive_thresholds = if (is.null(adaptive_thresholds)) {
         NULL
      } else {
         data.frame(dev_year = as.integer(dev_years),
                    threshold = as.integer(adaptive_thresholds),
                    stringsAsFactors = FALSE)
      }
   )
}

sicr_pool_stability <- function(n,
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
                                progress = TRUE,
                                summary = TRUE,
                                detailed_export = FALSE,
                                min_pool_size = NULL,
                                group_from = NULL,
                                min_pretail_tail_pool_size = NULL,
                                adaptive_target_rel_se = NULL,
                                adaptive_pretail_tail_target_rel_se = NULL,
                                adaptive_max_pool_size = NULL) {
   if (!is.null(adaptive_max_pool_size) &&
       is.null(adaptive_target_rel_se) &&
       is.null(adaptive_pretail_tail_target_rel_se)) {
      stop("adaptive_max_pool_size erfordert adaptive_target_rel_se oder adaptive_pretail_tail_target_rel_se.",
           call. = FALSE)
   }
   grouping <- NULL
   side_grouping <- NULL
   lauf <- sicr::sicr
   pools_use <- pools
   if (!is.null(min_pretail_tail_pool_size) ||
       !is.null(adaptive_pretail_tail_target_rel_se)) {
      side_grouping <- pretail_tail_pool_groups(
         pools = pools,
         min_pool_size = min_pretail_tail_pool_size,
         adaptive_target_rel_se = adaptive_pretail_tail_target_rel_se,
         adaptive_max_pool_size = if (is.null(
            adaptive_pretail_tail_target_rel_se
         )) {
            NULL
         } else {
            adaptive_max_pool_size
         }
      )
      pools_use <- side_grouping$pools
   }
   if (!is.null(min_pool_size) || !is.null(group_from) ||
       !is.null(adaptive_target_rel_se)) {
      grouping <- ibnr_pool_groups(
         large_claims_list = large_claims_list,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year,
         exposure = exposure,
         years_for_ibnr_pools = years_for_ibnr_pools,
         min_pool_size = min_pool_size,
         group_from = group_from,
         adaptive_target_rel_se = adaptive_target_rel_se,
         adaptive_max_pool_size = if (is.null(
            adaptive_target_rel_se
         )) {
            NULL
         } else {
            adaptive_max_pool_size
         }
      )
      env <- new.env(parent = asNamespace("sicr"))
      env$prepare_ibnr <- function(...) {
         list(grouping$ibnr_list, grouping$pools)
      }
      environment(lauf) <- env
   }
   out <- lauf(
      n = n,
      large_claims_list = large_claims_list,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      pools = pools_use,
      indices = indices,
      history = history,
      exposure = exposure,
      years_for_ibnr_pools = years_for_ibnr_pools,
      active_annuities = active_annuities,
      age_shift = age_shift,
      mortality = mortality,
      reinsurance = reinsurance,
      seed = seed,
      progress = progress,
      summary = summary,
      detailed_export = detailed_export
   )
   if (!is.null(grouping)) {
      attr(out, "ibnr_pool_groups") <- grouping$summary
      attr(out, "ibnr_grouping") <- grouping$groups
      if (!is.null(grouping$adaptive_thresholds)) {
         attr(out, "ibnr_adaptive_thresholds") <-
            grouping$adaptive_thresholds
      }
   }
   if (!is.null(side_grouping)) {
      attr(out, "pretail_tail_pool_groups") <- list(
         pretail = side_grouping$pretail_summary,
         tail = side_grouping$tail_summary,
         min_pool_size = side_grouping$min_pool_size,
         adaptive_target_rel_se = side_grouping$adaptive_target_rel_se,
         adaptive_max_pool_size = side_grouping$adaptive_max_pool_size
      )
      attr(out, "pretail_tail_grouping") <- list(
         pretail = side_grouping$pretail,
         tail = side_grouping$tail
      )
      if (!is.null(side_grouping$adaptive_thresholds)) {
         attr(out, "pretail_tail_adaptive_thresholds") <-
            side_grouping$adaptive_thresholds
      }
   }
   out
}

# --- Bundelung duenner Pretail-/Nachlaufklassen (M4 zweiter Schritt) ---------

.m4_is_dummy_row <- function(df, reserve_class) {
   n <- NROW(df)
   if (n != 1L) return(FALSE)
   payment <- if ("Ind_cl_payment_cal" %in% names(df)) {
      as.numeric(df$Ind_cl_payment_cal[1L])
   } else {
      NA_real_
   }
   ann_cols <- grep("^New_annuity_", names(df), value = TRUE)
   ann_ok <- if (!length(ann_cols)) {
      TRUE
   } else {
      all(vapply(ann_cols, function(nm) {
         value <- df[[nm]][1L]
         !is.na(value) && as.numeric(value) == 0
      }, logical(1)))
   }
   exit_ok <- "Exit_reserve_class" %in% names(df) &&
      !is.na(df$Exit_reserve_class[1L]) &&
      as.numeric(df$Exit_reserve_class[1L]) == reserve_class
   entry_ok <- "Ind_entry_cl_reserve" %in% names(df) &&
      !is.na(df$Ind_entry_cl_reserve[1L]) &&
      as.numeric(df$Ind_entry_cl_reserve[1L]) == 0
   !is.na(payment) && payment == 0 && ann_ok && exit_ok && entry_ok
}

.m4_empty_pool <- function(prototype, reserve_class) {
   out <- prototype[1L, , drop = FALSE]
   for (nm in names(out)) out[[nm]] <- 0
   if ("Exit_reserve_class" %in% names(out)) {
      out$Exit_reserve_class <- reserve_class
   }
   rownames(out) <- NULL
   out
}

.m4_merge_thin_labels <- function(labels, sizes, min_pool_size,
                                  thresholds = NULL) {
   if (is.null(thresholds) && is.null(min_pool_size)) {
      return(match(labels, unique(labels)))
   }
   if (is.null(thresholds)) {
      thresholds <- rep(as.integer(min_pool_size), length(labels))
   } else if (!is.null(min_pool_size)) {
      thresholds <- pmax(as.integer(thresholds), as.integer(min_pool_size))
   }
   .m4_merge_under(labels, sizes, as.integer(thresholds))
}

.m4_pool_row_values <- function(df, reserve_class) {
   real <- df[!.m4_is_dummy_row(df, reserve_class), , drop = FALSE]
   if (!NROW(real)) return(numeric(0))
   if (!("Ind_cl_payment_cal" %in% names(real))) {
      stop("Pools brauchen Ind_cl_payment_cal fuer adaptive Schwellen.",
           call. = FALSE)
   }
   as.numeric(real$Ind_cl_payment_cal)
}

pretail_tail_pool_groups <- function(pools,
                                     min_pool_size = NULL,
                                     adaptive_target_rel_se = NULL,
                                     adaptive_max_pool_size = NULL) {
   if (!is.list(pools) || length(pools) < 3L ||
       is.null(attr(pools, "reserve_classes")) ||
       is.null(attr(pools, "start_of_tail"))) {
      stop("pools muss die Ausgabe von generate_pools() sein.", call. = FALSE)
   }
   if (!is.null(min_pool_size)) {
      min_pool_size <- .m4_int_scalar(min_pool_size, "min_pool_size", min = 1L)
   }
   if (!is.null(adaptive_target_rel_se)) {
      adaptive_target_rel_se <- .m4_num_scalar(
         adaptive_target_rel_se, "adaptive_target_rel_se", positive = TRUE
      )
      if (!is.null(adaptive_max_pool_size)) {
         adaptive_max_pool_size <- .m4_int_scalar(
            adaptive_max_pool_size, "adaptive_max_pool_size", min = 1L
         )
         if (adaptive_max_pool_size <
             (if (is.null(min_pool_size)) 2L else min_pool_size)) {
            stop("adaptive_max_pool_size muss mindestens der Untergrenze ",
                 "der adaptiven Schwelle entsprechen.", call. = FALSE)
         }
      }
   } else if (!is.null(adaptive_max_pool_size)) {
      stop("adaptive_max_pool_size erfordert adaptive_target_rel_se.",
           call. = FALSE)
   }
   adaptive_floor <- if (is.null(min_pool_size)) 2L else min_pool_size
   use_adaptive <- !is.null(adaptive_target_rel_se)
   use_group <- !is.null(min_pool_size) || use_adaptive
   reserve_classes <- attr(pools, "reserve_classes")
   n_classes <- length(reserve_classes) + 1L
   pretail <- pools[[1L]]
   tail <- pools[[2L]]
   if (!is.list(pretail) || !is.list(tail) ||
       length(pretail) != n_classes || length(tail) != n_classes) {
      stop("pools hat nicht die erwartete Pretail-/Nachlaufstruktur.",
           call. = FALSE)
   }
   n_pretail_dev <- if (n_classes > 0L) length(pretail[[1L]]) else 0L
   dev_years <- seq_len(n_pretail_dev) + 1L

   new_pretail <- pretail
   new_tail <- tail
   pretail_rows <- list()
   pretail_summary_rows <- list()
   pretail_offset <- 0L
   adaptive_pretail_tbl <- list()
   if (use_group) new_pretail <- vector("list", n_classes)
   for (ci in seq_len(n_classes)) {
      cells <- pretail[[ci]]
      if (length(cells) != n_pretail_dev) {
         stop("Pretail-Pools haben unterschiedlich viele Abwicklungsjahre.",
              call. = FALSE)
      }
      rc <- ci - 1L
      m <- length(cells)
      if (m == 0L) {
         if (use_group) new_pretail[[ci]] <- cells
         next
      }
      n_raw <- vapply(cells, NROW, integer(1))
      n_dummy <- vapply(cells, function(df) {
         sum(.m4_is_dummy_row(df, rc))
      }, integer(1))
      n_eff <- as.integer(n_raw - n_dummy)
      adaptive_thr <- NULL
      if (use_adaptive) {
         adaptive_thr <- vapply(cells, function(df) {
            adaptive_pool_threshold(
               .m4_pool_row_values(df, rc),
               target_rel_se = adaptive_target_rel_se,
               min_pool_size = adaptive_floor,
               max_pool_size = adaptive_max_pool_size
            )
         }, integer(1))
         adaptive_pretail_tbl[[length(adaptive_pretail_tbl) + 1L]] <-
            data.frame(reserve_class = as.integer(rc),
                       dev_year = as.integer(dev_years),
                       threshold = as.integer(adaptive_thr),
                       stringsAsFactors = FALSE)
      }
      local <- .m4_merge_thin_labels(seq_along(cells), n_eff, min_pool_size,
                                     thresholds = adaptive_thr)
      n_groups <- max(local)
      group_pool_n <- integer(n_groups)
      if (use_group) {
         new_class <- vector("list", m)
         for (g in seq_len(n_groups)) {
            members <- which(local == g)
            reals <- lapply(members, function(d) {
               df <- cells[[d]]
               df[!.m4_is_dummy_row(df, rc), , drop = FALSE]
            })
            reals <- Filter(function(z) NROW(z) > 0L, reals)
            if (length(reals)) {
               combined <- do.call(rbind, reals)
               rownames(combined) <- NULL
            } else {
               combined <- .m4_empty_pool(cells[[members[1L]]], rc)
            }
            for (d in members) new_class[[d]] <- combined
            group_pool_n[g] <- NROW(combined)
         }
         new_pretail[[ci]] <- new_class
      } else {
         group_pool_n <- n_raw[match(seq_len(n_groups), local)]
      }
      base <- pretail_offset
      pretail_offset <- base + n_groups
      for (g in seq_len(n_groups)) {
         members <- which(local == g)
         ps_row <- data.frame(
            group_id = as.integer(base + g),
            reserve_class = as.integer(rc),
            first_dev_year = as.integer(min(dev_years[members])),
            last_dev_year = as.integer(max(dev_years[members])),
            n_dev_years = as.integer(length(members)),
            n = as.integer(sum(n_raw[members])),
            n_dummy = as.integer(sum(n_dummy[members])),
            n_eff = as.integer(sum(n_eff[members])),
            pool_n = as.integer(group_pool_n[g]),
            has_real = sum(n_eff[members]) > 0L,
            stringsAsFactors = FALSE
         )
         if (use_adaptive) {
            ps_row$adaptive_required <-
               as.integer(max(adaptive_thr[members]))
         }
         pretail_summary_rows[[length(pretail_summary_rows) + 1L]] <- ps_row
      }
      for (d in seq_len(m)) {
         g <- local[d]
         members <- which(local == g)
         pr_row <- data.frame(
            reserve_class = as.integer(rc),
            dev_year = as.integer(dev_years[d]),
            n = as.integer(n_raw[d]),
            n_dummy = as.integer(n_dummy[d]),
            n_eff = as.integer(n_eff[d]),
            group_id = as.integer(base + g),
            group_first_dev_year = as.integer(min(dev_years[members])),
            group_last_dev_year = as.integer(max(dev_years[members])),
            group_pool_n = as.integer(group_pool_n[g]),
            group_n_eff = as.integer(sum(n_eff[members])),
            stringsAsFactors = FALSE
         )
         if (use_adaptive) {
            pr_row$adaptive_required <- as.integer(adaptive_thr[d])
         }
         pretail_rows[[length(pretail_rows) + 1L]] <- pr_row
      }
   }

   tail_raw <- vapply(tail, NROW, integer(1))
   tail_dummy <- vapply(seq_len(n_classes), function(ci) {
      sum(.m4_is_dummy_row(tail[[ci]], ci - 1L))
   }, integer(1))
   tail_eff <- as.integer(tail_raw - tail_dummy)
   adaptive_tail_thr <- NULL
   if (use_adaptive) {
      adaptive_tail_thr <- vapply(seq_len(n_classes), function(ci) {
         adaptive_pool_threshold(
            .m4_pool_row_values(tail[[ci]], ci - 1L),
            target_rel_se = adaptive_target_rel_se,
            min_pool_size = adaptive_floor,
            max_pool_size = adaptive_max_pool_size
         )
      }, integer(1))
   }
   tail_local <- .m4_merge_thin_labels(seq_len(n_classes), tail_eff,
                                       min_pool_size,
                                       thresholds = adaptive_tail_thr)
   tail_groups <- max(tail_local)
   tail_pool_n <- integer(tail_groups)
   if (use_group) {
      new_tail <- vector("list", n_classes)
      for (g in seq_len(tail_groups)) {
         members <- which(tail_local == g)
         reals <- lapply(members, function(ci) {
            df <- tail[[ci]]
            df[!.m4_is_dummy_row(df, ci - 1L), , drop = FALSE]
         })
         reals <- Filter(function(z) NROW(z) > 0L, reals)
         if (length(reals)) {
            combined <- do.call(rbind, reals)
            rownames(combined) <- NULL
            for (ci in members) new_tail[[ci]] <- combined
            tail_pool_n[g] <- NROW(combined)
         } else {
            for (ci in members) {
               new_tail[[ci]] <- .m4_empty_pool(tail[[ci]], ci - 1L)
            }
            tail_pool_n[g] <- 1L
         }
      }
   } else {
      tail_pool_n <- tail_raw[match(seq_len(tail_groups), tail_local)]
   }
   tail_rows <- list()
   tail_summary_rows <- list()
   for (g in seq_len(tail_groups)) {
      members <- which(tail_local == g)
      ts_row <- data.frame(
         group_id = as.integer(g),
         first_reserve_class = as.integer(min(members) - 1L),
         last_reserve_class = as.integer(max(members) - 1L),
         n_classes = as.integer(length(members)),
         n = as.integer(sum(tail_raw[members])),
         n_dummy = as.integer(sum(tail_dummy[members])),
         n_eff = as.integer(sum(tail_eff[members])),
         pool_n = as.integer(tail_pool_n[g]),
         has_real = sum(tail_eff[members]) > 0L,
         stringsAsFactors = FALSE
      )
      if (use_adaptive) {
         ts_row$adaptive_required <-
            as.integer(max(adaptive_tail_thr[members]))
      }
      tail_summary_rows[[length(tail_summary_rows) + 1L]] <- ts_row
   }
   for (ci in seq_len(n_classes)) {
      g <- tail_local[ci]
      members <- which(tail_local == g)
      tr_row <- data.frame(
         reserve_class = as.integer(ci - 1L),
         n = as.integer(tail_raw[ci]),
         n_dummy = as.integer(tail_dummy[ci]),
         n_eff = as.integer(tail_eff[ci]),
         group_id = as.integer(g),
         group_first_reserve_class = as.integer(min(members) - 1L),
         group_last_reserve_class = as.integer(max(members) - 1L),
         group_pool_n = as.integer(tail_pool_n[g]),
         group_n_eff = as.integer(sum(tail_eff[members])),
         stringsAsFactors = FALSE
      )
      if (use_adaptive) {
         tr_row$adaptive_required <- as.integer(adaptive_tail_thr[ci])
      }
      tail_rows[[ci]] <- tr_row
   }

   grouped_pools <- if (!use_group) {
      pools
   } else {
      out <- pools
      out[[1L]] <- new_pretail
      out[[2L]] <- new_tail
      out
   }
   pretail_tbl <- do.call(rbind, pretail_rows)
   tail_tbl <- do.call(rbind, tail_rows)
   pretail_sum <- do.call(rbind, pretail_summary_rows)
   tail_sum <- do.call(rbind, tail_summary_rows)
   rownames(pretail_tbl) <- NULL
   rownames(tail_tbl) <- NULL
   rownames(pretail_sum) <- NULL
   rownames(tail_sum) <- NULL
   list(
      pretail = pretail_tbl,
      tail = tail_tbl,
      pretail_summary = pretail_sum,
      tail_summary = tail_sum,
      pools = grouped_pools,
      min_pool_size = min_pool_size,
      adaptive_target_rel_se = adaptive_target_rel_se,
      adaptive_max_pool_size = adaptive_max_pool_size,
      adaptive_thresholds = if (!use_adaptive) {
         NULL
      } else {
         list(pretail = do.call(rbind, adaptive_pretail_tbl),
              tail = data.frame(reserve_class = as.integer(seq_len(n_classes) - 1L),
                                threshold = as.integer(adaptive_tail_thr),
                                stringsAsFactors = FALSE))
      }
   )
}

# --- 3.2.7: Schaetzung des Jahres des Grosswerdens aus vollen Jahrgaengen ---

estimate_year_of_growing_large <- function(extended_claims_data,
                                           first_orig_year,
                                           method = c("median", "mean",
                                                      "mode")) {
   if (!is.data.frame(extended_claims_data)) {
      stop("extended_claims_data muss ein data.frame sein.", call. = FALSE)
   }
   first_orig_year <- .m4_int_scalar(first_orig_year, "first_orig_year")
   method <- match.arg(method)
   required <- c("Origin_year", "Dev_year_of_growing_large")
   fehlt <- setdiff(required, names(extended_claims_data))
   if (length(fehlt)) {
      stop("extended_claims_data fehlt: ", paste(fehlt, collapse = ", "),
           call. = FALSE)
   }
   df <- extended_claims_data
   if ("Claim_id" %in% names(df)) {
      # extended_claims_data fuehrt einen Schaden je Kalenderjahr; fuer die
      # Verteilung zaehlt jeder Schaden einmal.
      df <- df[!duplicated(paste(df$Claim_id, df$Origin_year, sep = "\r")), ,
               drop = FALSE]
   }
   origin <- suppressWarnings(as.integer(df$Origin_year))
   dev <- suppressWarnings(as.integer(df$Dev_year_of_growing_large))
   keep <- !is.na(origin) & origin >= first_orig_year &
      !is.na(dev) & dev >= 1L
   dev <- dev[keep]
   if (!length(dev)) {
      stop("Keine Grossschaeden mit voller Historie ab first_orig_year.",
           call. = FALSE)
   }
   tab <- table(dev)
   dev_years <- as.integer(names(tab))
   counts <- as.integer(tab)
   ord <- order(dev_years)
   dev_years <- dev_years[ord]
   counts <- counts[ord]
   dist <- data.frame(
      dev_year = dev_years,
      n = counts,
      share = counts / sum(counts),
      stringsAsFactors = FALSE
   )
   mean_dev <- mean(dev)
   median_dev <- stats::median(dev)
   mode_dev <- dist$dev_year[which.max(dist$n)]
   est_raw <- switch(method,
                     mean = mean_dev,
                     median = median_dev,
                     mode = as.numeric(mode_dev))
   list(
      estimate = as.integer(floor(est_raw + 0.5)),
      method = method,
      n_claims = length(dev),
      mean = mean_dev,
      median = median_dev,
      mode = as.integer(mode_dev),
      min = min(dev),
      max = max(dev),
      distribution = dist
   )
}

prepare_data_growing_large <- function(claims_data,
                                       indices,
                                       threshold,
                                       first_orig_year,
                                       last_orig_year,
                                       reserve_classes,
                                       pool_of_annuities = NULL,
                                       method = c("median", "mean",
                                                  "mode")) {
   method <- match.arg(method)
   probe <- sicr::prepare_data(
      claims_data = claims_data,
      indices = indices,
      threshold = threshold,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      expected_year_of_growing_large = 1L,
      reserve_classes = reserve_classes,
      pool_of_annuities = pool_of_annuities
   )
   est <- estimate_year_of_growing_large(probe, first_orig_year,
                                         method = method)
   out <- sicr::prepare_data(
      claims_data = claims_data,
      indices = indices,
      threshold = threshold,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      expected_year_of_growing_large = est$estimate,
      reserve_classes = reserve_classes,
      pool_of_annuities = pool_of_annuities
   )
   attr(out, "growing_large_estimate") <- est
   attr(out, "expected_year_of_growing_large") <- est$estimate
   out
}

# --- M3-Validierung und Kalibrierung fester/adaptiver Schwellen ---------------

.m4_base_to_year <- function(base, year) {
   year <- .m4_int_scalar(year, "year")
   if (is.null(base$claims_data) || !is.data.frame(base$claims_data) ||
       !all(c("Calendar_year", "Origin_year") %in% names(base$claims_data))) {
      stop("base$claims_data braucht Calendar_year und Origin_year.",
           call. = FALSE)
   }
   out <- base
   out$claims_data <- base$claims_data[
      as.integer(base$claims_data$Calendar_year) <= year, , drop = FALSE
   ]
   if (!is.null(base$historic_indices)) {
      if (!is.data.frame(base$historic_indices) ||
          !("Calendar_year" %in% names(base$historic_indices))) {
         stop("base$historic_indices braucht Calendar_year.", call. = FALSE)
      }
      out$historic_indices <- base$historic_indices[
         as.integer(base$historic_indices$Calendar_year) <= year, ,
         drop = FALSE
      ]
   }
   out$last_orig_year <- year
   if (!is.null(base$years_for_pools)) {
      out$years_for_pools <- base$years_for_pools[
         base$years_for_pools <= year
      ]
   }
   if (!is.null(base$years_for_ibnr_pools)) {
      out$years_for_ibnr_pools <- base$years_for_ibnr_pools[
         base$years_for_ibnr_pools <= year
      ]
   }
   if (!is.null(base$active_annuities)) {
      a <- base$active_annuities
      if (!is.data.frame(a) ||
          !all(c("Entering_year", "Annuity_start", "Annuity_end") %in%
               names(a))) {
         stop("active_annuities braucht Entering_year, Annuity_start und Annuity_end.",
              call. = FALSE)
      }
      a <- a[a$Entering_year <= year & a$Annuity_start <= year &
                (a$Annuity_end == 0L | a$Annuity_end > year), ,
             drop = FALSE]
      a$Calendar_year <- year
      out$active_annuities <- a
   }
   if (!is.null(base$exposure)) {
      if (!is.data.frame(base$exposure) ||
          !("Origin_year" %in% names(base$exposure))) {
         stop("exposure braucht Origin_year.", call. = FALSE)
      }
      out$exposure <- base$exposure[
         base$exposure$Origin_year <= year, , drop = FALSE
      ]
   }
   if (!is.null(base$reinsurance)) {
      r <- base$reinsurance
      if (!is.data.frame(r) || !("Origin_year" %in% names(r))) {
         stop("reinsurance braucht Origin_year.", call. = FALSE)
      }
      out$reinsurance <- r[r$Origin_year <= year, , drop = FALSE]
   }
   out
}

.m4_vignette_base <- function(base, valuation_year) {
   if (!is.list(base)) stop("base muss eine benannte Liste sein.", call. = FALSE)
   first_orig_year <- .m4_int_scalar(base$first_orig_year, "first_orig_year")
   last_orig_year <- .m4_int_scalar(base$last_orig_year, "last_orig_year")
   valuation_year <- .m4_int_scalar(valuation_year, "valuation_year")
   if (valuation_year < first_orig_year || valuation_year >= last_orig_year) {
      stop("valuation_year muss vor base$last_orig_year liegen.", call. = FALSE)
   }
   if (!is.null(base$index_year) &&
       as.integer(base$index_year) > valuation_year) {
      stop("valuation_year muss mindestens base$index_year sein.", call. = FALSE)
   }
   if (is.null(base$claims_data) || !is.data.frame(base$claims_data) ||
       !all(c("Calendar_year", "Origin_year") %in% names(base$claims_data))) {
      stop("base$claims_data braucht Calendar_year und Origin_year.",
           call. = FALSE)
   }
   if (!any(as.integer(base$claims_data$Calendar_year) > valuation_year)) {
      stop("base$claims_data enthaelt kein Ist-Jahr nach valuation_year.",
           call. = FALSE)
   }
   if (is.null(base$historic_indices) || !is.data.frame(base$historic_indices) ||
       !("Calendar_year" %in% names(base$historic_indices))) {
      stop("base$historic_indices braucht Calendar_year.", call. = FALSE)
   }
   .m4_base_to_year(base, valuation_year)
}

.m4_vignette_actual <- function(full_base, vignette_base, case,
                                backtest_year) {
   ids <- as.character(case$large_claims_list$Claim_id)
   claims_data <- full_base$claims_data
   actual_claims <- actual_payments_matrix(
      claims_data, ids, backtest_year, columns = "Cl_payment_cal"
   )
   actual_annuities <- actual_payments_matrix(
      claims_data, ids, backtest_year, columns = "An_payment_cal"
   )
   actual_gross <- actual_claims + actual_annuities
   actual_rv <- matrix(
      0, nrow = length(ids), ncol = 1L,
      dimnames = list(ids, as.character(backtest_year))
   )
   if (!is.null(full_base$reinsurance)) {
      future_actual <- matrix(
         0, nrow = length(ids), ncol = 250L,
         dimnames = list(ids,
                         as.character(backtest_year:(backtest_year + 249L)))
      )
      future_actual[, 1L] <- actual_gross[, 1L]
      xl_indices <- sicr::generate_xl_indices_per_claim(
         claims_list = case$large_claims_list,
         reinsurance = full_base$reinsurance,
         indices = case$indices,
         first_orig_year = vignette_base$first_orig_year,
         last_orig_year = vignette_base$last_orig_year
      )
      actual_rv_future <- sicr::xl_cashflow(
         future_payments = future_actual,
         claims_list = case$large_claims_list,
         history = case$history,
         reinsurance = full_base$reinsurance,
         indices = case$indices,
         xl_indices_per_claim = xl_indices,
         output = "future"
      )
      actual_rv <- actual_rv_future[, 1L, drop = FALSE]
      rownames(actual_rv) <- ids
      colnames(actual_rv) <- as.character(backtest_year)
   }
   list(claims = actual_claims, annuities = actual_annuities,
        gross = actual_gross, rv = actual_rv)
}

.m4_calibration_variant_fields <- function() {
   c("min_pool_size", "group_from", "min_pretail_tail_pool_size",
     "adaptive_target_rel_se", "adaptive_pretail_tail_target_rel_se",
     "adaptive_max_pool_size")
}

.m4_check_calibration_variants <- function(variants, include_baseline) {
   if (!is.list(variants) || length(variants) < 1L) {
      stop("variants muss eine nicht-leere benannte Liste sein.",
           call. = FALSE)
   }
   if (is.null(names(variants)) || any(!nzchar(names(variants))) ||
       anyDuplicated(names(variants))) {
      stop("variants muss eindeutig benannt sein.", call. = FALSE)
   }
   if (include_baseline && "baseline" %in% names(variants)) {
      stop("'baseline' ist fuer include_baseline = TRUE reserviert.",
           call. = FALSE)
   }
   erlaubt <- .m4_calibration_variant_fields()
   for (nm in names(variants)) {
      ov <- variants[[nm]]
      if (!is.list(ov)) {
         stop("Variante '", nm, "' muss eine Liste sein.", call. = FALSE)
      }
      if (length(ov)) {
         if (is.null(names(ov)) || any(!nzchar(names(ov)))) {
            stop("Variante '", nm, "' muss benannt sein.", call. = FALSE)
         }
         unbekannt <- setdiff(names(ov), erlaubt)
         if (length(unbekannt)) {
            stop("Unbekannte Parameter in Variante '", nm, "': ",
                 paste(unbekannt, collapse = ", "), call. = FALSE)
         }
      }
   }
   if (include_baseline) {
      variants <- c(list(baseline = list()), variants)
   }
   variants
}

sicr_pool_threshold_calibration <- function(base,
                                            variants = NULL,
                                            n = 10L,
                                            seed = 12345L,
                                            valuation_year = NULL,
                                            include_baseline = TRUE,
                                            views = c("claims", "gross"),
                                            levels = c(0.5, 0.9, 0.95),
                                            groups = c("reserve_class",
                                                       "origin_year",
                                                       "dev_year"),
                                            progress = FALSE) {
   if (!is.list(base)) stop("base muss eine benannte Liste sein.", call. = FALSE)
   n <- .m4_int_scalar(n, "n", min = 1L)
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
       !is.finite(seed)) {
      stop("seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   seed <- as.integer(seed)
   if (!is.logical(include_baseline) || length(include_baseline) != 1L ||
       is.na(include_baseline)) {
      stop("include_baseline muss TRUE oder FALSE sein.", call. = FALSE)
   }
   if (!is.logical(progress) || length(progress) != 1L || is.na(progress)) {
      stop("progress muss TRUE oder FALSE sein.", call. = FALSE)
   }
   if (!is.character(views) || length(views) < 1L || anyNA(views) ||
       anyDuplicated(views) ||
       !all(views %in% c("claims", "annuities", "gross", "rv"))) {
      stop("views muss eine nicht-leere Liste eindeutiger Werte aus claims, annuities, gross, rv sein.",
           call. = FALSE)
   }
   if (!is.numeric(levels) || length(levels) < 1L || any(!is.finite(levels)) ||
       any(levels <= 0 | levels >= 1)) {
      stop("levels muss Werte strikt zwischen 0 und 1 enthalten.",
           call. = FALSE)
   }
   levels <- as.numeric(levels)
   erlaubt_gruppen <- c("reserve_class", "origin_year", "dev_year")
   if (!is.character(groups) || length(groups) < 1L || anyNA(groups) ||
       anyDuplicated(groups) || !all(groups %in% erlaubt_gruppen)) {
      stop("groups muss eine nicht-leere Liste eindeutiger Werte aus reserve_class, origin_year, dev_year sein.",
           call. = FALSE)
   }
   if (is.null(valuation_year)) {
      valuation_year <- .m4_int_scalar(base$last_orig_year,
                                      "last_orig_year") - 1L
   }
   valuation_year <- .m4_int_scalar(valuation_year, "valuation_year")
   backtest_year <- valuation_year + 1L
   vignette_base <- .m4_vignette_base(base, valuation_year)
   if (!any(as.integer(base$claims_data$Calendar_year) == backtest_year)) {
      stop("base$claims_data enthaelt keine Ist-Daten fuer backtest_year.",
           call. = FALSE)
   }
   if (is.null(variants)) {
      variants <- list(
         fixed_min_pool_size_5 = list(min_pool_size = 5L,
                                      min_pretail_tail_pool_size = 5L),
         adaptive_rel_se_0_5 = list(adaptive_target_rel_se = 0.5,
                                    adaptive_pretail_tail_target_rel_se = 0.5),
         adaptive_rel_se_0_75 = list(adaptive_target_rel_se = 0.75,
                                     adaptive_pretail_tail_target_rel_se = 0.75)
      )
   }
   variants <- .m4_check_calibration_variants(variants, include_baseline)
   case <- sicr_scenario_build(vignette_base)
   if (NROW(case$large_claims_list) < 1L) {
      stop("Vignette enthaelt keine bekannten Schaeden.", call. = FALSE)
   }
   actual_full <- .m4_vignette_actual(base, vignette_base, case,
                                      backtest_year)
   n_known <- NROW(case$large_claims_list)

   # IBNR-Zellen, die im backtest_year gross werden (M3-Abdeckung der Hoehen).
   prep <- sicr::prepare_ibnr(
      large_claims_list = case$large_claims_list,
      first_orig_year = vignette_base$first_orig_year,
      last_orig_year = vignette_base$last_orig_year,
      exposure = vignette_base$exposure,
      years_for_ibnr_pools = vignette_base$years_for_ibnr_pools
   )
   ibnr_list <- prep[[1L]]
   full_base <- .m4_base_to_year(base, backtest_year)
   full_case <- sicr_scenario_build(full_base)
   full_lcl <- full_case$large_claims_list
   old_ids <- as.character(case$large_claims_list$Claim_id)
   neu <- full_lcl[
      as.integer(full_lcl$Large_since) == backtest_year &
         as.integer(full_lcl$Origin_year) <= valuation_year &
         !(as.character(full_lcl$Claim_id) %in% old_ids),
      , drop = FALSE
   ]
   ibnr_target <- ibnr_list[
      as.integer(ibnr_list$Origin_year) +
         as.integer(ibnr_list$Dev_year_of_growing_large) - 1L ==
         backtest_year,
      , drop = FALSE
   ]
   ziel_keys <- unique(c(
      if (NROW(ibnr_target)) {
         paste(as.integer(ibnr_target$Origin_year),
               as.integer(ibnr_target$Dev_year_of_growing_large), sep = "_")
      } else character(0),
      if (NROW(neu)) {
         paste(as.integer(neu$Origin_year),
               as.integer(neu$Dev_year_of_growing_large), sep = "_")
      } else character(0)
   ))
   if (length(ziel_keys)) {
      teile <- do.call(rbind, strsplit(ziel_keys, "_", fixed = TRUE))
      cohort_cells <- data.frame(
         cell_id = paste0("IBNR_", teile[, 1L], "_", teile[, 2L]),
         key = ziel_keys,
         Origin_year = as.integer(teile[, 1L]),
         Dev_year_of_growing_large = as.integer(teile[, 2L]),
         Large_since = as.integer(backtest_year),
         stringsAsFactors = FALSE
      )
      ord <- order(cohort_cells$Origin_year,
                   cohort_cells$Dev_year_of_growing_large)
      cohort_cells <- cohort_cells[ord, , drop = FALSE]
      rownames(cohort_cells) <- NULL
      actual_gross_cell <- numeric(nrow(cohort_cells))
      if (NROW(neu)) {
         neu_gross <- rowSums(actual_payments_matrix(
            base$claims_data, neu$Claim_id, backtest_year,
            columns = c("Cl_payment_cal", "An_payment_cal")
         ))
         neu_keys <- paste(as.integer(neu$Origin_year),
                           as.integer(neu$Dev_year_of_growing_large),
                           sep = "_")
         for (k in seq_len(NROW(neu))) {
            pos <- match(neu_keys[k], cohort_cells$key)
            if (is.na(pos)) {
               stop("Neue grosse Schaeden passen nicht zu den IBNR-Zellen.",
                    call. = FALSE)
            }
            actual_gross_cell[pos] <- actual_gross_cell[pos] + neu_gross[k]
         }
      }
      actual_ibnr <- matrix(
         actual_gross_cell, ncol = 1L,
         dimnames = list(cohort_cells$cell_id, as.character(backtest_year))
      )
      meta_ibnr <- data.frame(
         Claim_id = cohort_cells$cell_id,
         Origin_year = cohort_cells$Origin_year,
         Exit_reserve_class = rep(NA_integer_, nrow(cohort_cells)),
         Large_since = cohort_cells$Large_since,
         stringsAsFactors = FALSE
      )
      ibnr_groups <- intersect(groups, c("origin_year", "dev_year"))
      if (!length(ibnr_groups)) ibnr_groups <- c("origin_year", "dev_year")
   } else {
      cohort_cells <- NULL
      actual_ibnr <- NULL
      meta_ibnr <- NULL
      ibnr_groups <- NULL
   }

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
   coverage_detail <- list()
   pool_groups <- list()
   pool_summary_rows <- list()
   coverage_rows <- list()
   for (nm in names(variants)) {
      ov <- variants[[nm]]
      opts <- list(
         min_pool_size = ov$min_pool_size,
         group_from = ov$group_from,
         min_pretail_tail_pool_size = ov$min_pretail_tail_pool_size,
         adaptive_target_rel_se = ov$adaptive_target_rel_se,
         adaptive_pretail_tail_target_rel_se =
            ov$adaptive_pretail_tail_target_rel_se,
         adaptive_max_pool_size = ov$adaptive_max_pool_size
      )
      ig <- ibnr_pool_groups(
         large_claims_list = case$large_claims_list,
         first_orig_year = vignette_base$first_orig_year,
         last_orig_year = vignette_base$last_orig_year,
         exposure = vignette_base$exposure,
         years_for_ibnr_pools = vignette_base$years_for_ibnr_pools,
         min_pool_size = opts$min_pool_size,
         group_from = opts$group_from,
         adaptive_target_rel_se = opts$adaptive_target_rel_se,
         adaptive_max_pool_size = if (is.null(
            opts$adaptive_target_rel_se
         )) {
            NULL
         } else {
            opts$adaptive_max_pool_size
         }
      )
      sg <- pretail_tail_pool_groups(
         pools = case$pools,
         min_pool_size = opts$min_pretail_tail_pool_size,
         adaptive_target_rel_se =
            opts$adaptive_pretail_tail_target_rel_se,
         adaptive_max_pool_size = if (is.null(
            opts$adaptive_pretail_tail_target_rel_se
         )) {
            NULL
         } else {
            opts$adaptive_max_pool_size
         }
      )
      pool_groups[[nm]] <- list(ibnr = ig, side = sg)
      igs <- ig$summary
      ibnr_below <- if (!is.null(igs$adaptive_required_max)) {
         sum(igs$pool_n < igs$adaptive_required_max)
      } else if (!is.null(opts$min_pool_size)) {
         sum(igs$pool_n < opts$min_pool_size)
      } else {
         NA_integer_
      }
      pss <- sg$pretail_summary
      tss <- sg$tail_summary
      pretail_below <- if (!is.null(pss$adaptive_required)) {
         sum(pss$n_eff < pss$adaptive_required)
      } else if (!is.null(opts$min_pretail_tail_pool_size)) {
         sum(pss$n_eff < opts$min_pretail_tail_pool_size)
      } else {
         NA_integer_
      }
      tail_below <- if (!is.null(tss$adaptive_required)) {
         sum(tss$n_eff < tss$adaptive_required)
      } else if (!is.null(opts$min_pretail_tail_pool_size)) {
         sum(tss$n_eff < opts$min_pretail_tail_pool_size)
      } else {
         NA_integer_
      }
      thr_ibnr <- if (!is.null(ig$adaptive_thresholds)) {
         ig$adaptive_thresholds$threshold
      } else integer(0)
      thr_side <- if (!is.null(sg$adaptive_thresholds)) {
         c(sg$adaptive_thresholds$pretail$threshold,
           sg$adaptive_thresholds$tail$threshold)
      } else integer(0)
      pool_summary_rows[[nm]] <- data.frame(
         variant = nm,
         min_pool_size = if (is.null(opts$min_pool_size)) NA_integer_ else
            as.integer(opts$min_pool_size),
         group_from = if (is.null(opts$group_from)) NA_integer_ else
            as.integer(opts$group_from),
         min_pretail_tail_pool_size =
            if (is.null(opts$min_pretail_tail_pool_size)) NA_integer_ else
               as.integer(opts$min_pretail_tail_pool_size),
         adaptive_target_rel_se =
            if (is.null(opts$adaptive_target_rel_se)) NA_real_ else
               as.numeric(opts$adaptive_target_rel_se),
         adaptive_pretail_tail_target_rel_se =
            if (is.null(opts$adaptive_pretail_tail_target_rel_se)) NA_real_
            else as.numeric(opts$adaptive_pretail_tail_target_rel_se),
         adaptive_max_pool_size =
            if (is.null(opts$adaptive_max_pool_size)) NA_integer_ else
               as.integer(opts$adaptive_max_pool_size),
         ibnr_groups = nrow(igs),
         ibnr_groups_multi_dev = sum(igs$n_dev_years > 1L),
         ibnr_groups_below_threshold = as.integer(ibnr_below),
         ibnr_pool_n_min_nonempty =
            if (any(igs$pool_n > 0L)) min(igs$pool_n[igs$pool_n > 0L])
            else NA_integer_,
         ibnr_pool_n_median_nonempty =
            if (any(igs$pool_n > 0L)) stats::median(igs$pool_n[igs$pool_n > 0L])
            else NA_real_,
         ibnr_pool_n_max =
            if (nrow(igs)) max(igs$pool_n) else NA_integer_,
         ibnr_adaptive_threshold_min =
            if (length(thr_ibnr)) min(thr_ibnr) else NA_integer_,
         ibnr_adaptive_threshold_median =
            if (length(thr_ibnr)) stats::median(thr_ibnr) else NA_real_,
         ibnr_adaptive_threshold_max =
            if (length(thr_ibnr)) max(thr_ibnr) else NA_integer_,
         pretail_groups = nrow(pss),
         pretail_groups_multi_dev = sum(pss$n_dev_years > 1L),
         pretail_groups_below_threshold = as.integer(pretail_below),
         tail_groups = nrow(tss),
         tail_groups_multi_class = sum(tss$n_classes > 1L),
         tail_groups_below_threshold = as.integer(tail_below),
         side_adaptive_threshold_min =
            if (length(thr_side)) min(thr_side) else NA_integer_,
         side_adaptive_threshold_median =
            if (length(thr_side)) stats::median(thr_side) else NA_real_,
         side_adaptive_threshold_max =
            if (length(thr_side)) max(thr_side) else NA_integer_,
         stringsAsFactors = FALSE
      )

      known_listen <- stats::setNames(
         lapply(views, function(v) vector("list", n)), views
      )
      ibnr_listen <- if (!is.null(cohort_cells)) {
         vector("list", n)
      } else {
         NULL
      }
      for (i in seq_len(n)) {
         if (progress) {
            cat(sprintf("\r%s: %d of %d (%d%%)", nm, i, n,
                        as.integer(100 * i / n)))
            utils::flush.console()
         }
         sim <- sicr_pool_stability(
            n = 1L,
            large_claims_list = case$large_claims_list,
            first_orig_year = vignette_base$first_orig_year,
            last_orig_year = vignette_base$last_orig_year,
            pools = case$pools,
            indices = case$indices,
            history = case$history,
            exposure = vignette_base$exposure,
            years_for_ibnr_pools = vignette_base$years_for_ibnr_pools,
            active_annuities = vignette_base$active_annuities,
            age_shift = vignette_base$age_shift,
            mortality = vignette_base$mortality,
            reinsurance = vignette_base$reinsurance,
            seed = seed - 1L + i,
            progress = FALSE,
            summary = FALSE,
            detailed_export = TRUE,
            min_pool_size = opts$min_pool_size,
            group_from = opts$group_from,
            min_pretail_tail_pool_size =
               opts$min_pretail_tail_pool_size,
            adaptive_target_rel_se = opts$adaptive_target_rel_se,
            adaptive_pretail_tail_target_rel_se =
               opts$adaptive_pretail_tail_target_rel_se,
            adaptive_max_pool_size = opts$adaptive_max_pool_size
         )
         hole <- function(cols) {
            rowSums(sim[seq_len(n_known), , cols, drop = FALSE], dims = 2)
         }
         claims <- hole("Claim_payments")
         annuities <- hole(c("Active_annuities_payments",
                             "Future_annuities_payments"))
         werte <- list(
            claims = claims,
            annuities = annuities,
            gross = claims + annuities,
            rv = hole("Reinsurance_sum")
         )
         for (v in views) known_listen[[v]][[i]] <- werte[[v]]
         if (!is.null(cohort_cells)) {
            ibnr_rows_n <- NROW(ibnr_list)
            ermittelt <- numeric(nrow(cohort_cells))
            if (ibnr_rows_n > 0L && nrow(sim) >= n_known + ibnr_rows_n) {
               sim_col <- as.integer(backtest_year -
                                        vignette_base$last_orig_year)
               key_i <- paste(as.integer(ibnr_list$Origin_year),
                              as.integer(ibnr_list$Dev_year_of_growing_large),
                              sep = "_")
               mi <- match(key_i, cohort_cells$key)
               sel <- which(!is.na(mi))
               if (length(sel)) {
                  gr <- sim[n_known + sel, sim_col, "Gross_sum"]
                  for (cidx in unique(mi[sel])) {
                     idx <- which(mi[sel] == cidx)
                     ermittelt[cidx] <- sum(gr[idx])
                  }
               }
            }
            ibnr_listen[[i]] <- matrix(
               ermittelt, ncol = 1L,
               dimnames = list(cohort_cells$cell_id,
                               as.character(backtest_year))
            )
         }
      }
      if (progress) cat("\n")
      known_series <- lapply(known_listen, function(lst) {
         arr <- simplify2array(lst)
         dimnames(arr)[[3L]] <- as.character(seed:(seed + n - 1L))
         arr
      })
      for (v in views) {
         attr(known_series[[v]], "large_claims_list") <-
            case$large_claims_list
         attr(known_series[[v]], "columns") <- v
      }
      coverage_detail[[nm]] <- list(known_claims = list())
      for (v in views) {
         cov <- distribution_coverage(
            known_series[[v]], actual_full[[v]],
            levels = levels, groups = groups, include_overall = TRUE
         )
         coverage_detail[[nm]]$known_claims[[v]] <- cov
         gesamt <- cov[cov$group == "overall" & cov$level == "all", ,
                       drop = FALSE]
         if (nrow(gesamt) != 1L) {
            stop("Overall-Zeile der Abdeckung fehlt.", call. = FALSE)
         }
         zeile <- gesamt[, setdiff(names(gesamt), c("group", "level")),
                         drop = FALSE]
         rownames(zeile) <- NULL
         zeile$actual_total <- as.numeric(sum(actual_full[[v]]))
         arr_v <- known_series[[v]]
         jahr_lab <- as.character(backtest_year)
         if (jahr_lab %in% dimnames(arr_v)[[2L]]) {
            arr_v <- arr_v[, jahr_lab, , drop = FALSE]
         } else {
            arr_v <- arr_v[, 1L, , drop = FALSE]
         }
         zeile$sim_mean_total <- as.numeric(
            mean(colSums(matrix(arr_v, nrow = dim(arr_v)[1L])))
         )
         zeile <- cbind(
            data.frame(variant = nm, scope = "known_claims", view = v,
                       stringsAsFactors = FALSE),
            zeile
         )
         coverage_rows[[length(coverage_rows) + 1L]] <- zeile
      }
      if (!is.null(cohort_cells)) {
         ibnr_series <- simplify2array(ibnr_listen)
         dimnames(ibnr_series)[[3L]] <- as.character(seed:(seed + n - 1L))
         attr(ibnr_series, "large_claims_list") <- meta_ibnr
         cov <- distribution_coverage(
            ibnr_series, actual_ibnr,
            levels = levels, groups = ibnr_groups, include_overall = TRUE
         )
         coverage_detail[[nm]]$ibnr <- list(gross = cov)
         gesamt <- cov[cov$group == "overall" & cov$level == "all", ,
                       drop = FALSE]
         if (nrow(gesamt) != 1L) {
            stop("Overall-Zeile der IBNR-Abdeckung fehlt.", call. = FALSE)
         }
         zeile <- gesamt[, setdiff(names(gesamt), c("group", "level")),
                         drop = FALSE]
         rownames(zeile) <- NULL
         zeile$actual_total <- as.numeric(sum(actual_ibnr))
         zeile$sim_mean_total <- as.numeric(
            mean(colSums(matrix(ibnr_series,
                                nrow = dim(ibnr_series)[1L])))
         )
         zeile <- cbind(
            data.frame(variant = nm, scope = "ibnr", view = "gross",
                       stringsAsFactors = FALSE),
            zeile
         )
         coverage_rows[[length(coverage_rows) + 1L]] <- zeile
      }
   }
   coverage <- do.call(rbind, coverage_rows)
   rownames(coverage) <- NULL
   metric_cols <- c(
      grep("^coverage_", names(coverage), value = TRUE),
      "pit_mean", "crps_mean"
   )
   for (dc in paste0("delta_", metric_cols)) coverage[[dc]] <- NA_real_
   if ("baseline" %in% names(variants)) {
      basis <- coverage[coverage$variant == "baseline", , drop = FALSE]
      for (k in seq_len(nrow(coverage))) {
         basis_row <- basis[basis$scope == coverage$scope[k] &
                               basis$view == coverage$view[k], ,
                            drop = FALSE]
         if (nrow(basis_row) == 1L) {
            for (m in metric_cols) {
               coverage[[paste0("delta_", m)]][k] <-
                  coverage[[m]][k] - basis_row[[m]][1L]
            }
         }
      }
   }
   ranking_rows <- lapply(names(variants), function(nm) {
      z <- coverage[coverage$variant == nm, , drop = FALSE]
      cov_cols <- grep("^coverage_", names(z), value = TRUE)
      erwartet <- as.numeric(gsub("_", ".",
                                  sub("^coverage_", "", cov_cols))) / 100
      cov_err <- if (length(cov_cols)) {
         mean(vapply(seq_along(cov_cols), function(j) {
            abs(z[[cov_cols[j]]] - erwartet[j])
         }, numeric(nrow(z))))
      } else {
         NA_real_
      }
      pit_err <- mean(abs(z$pit_mean - 0.5))
      data.frame(
         variant = nm,
         n_rows = nrow(z),
         coverage_error = cov_err,
         pit_error = pit_err,
         score = cov_err + pit_err,
         mean_crps = mean(z$crps_mean),
         stringsAsFactors = FALSE
      )
   })
   ranking <- do.call(rbind, ranking_rows)
   ranking$rank <- rank(ranking$score, ties.method = "first")
   ranking <- ranking[order(ranking$rank), , drop = FALSE]
   rownames(ranking) <- NULL
   pool_summary <- do.call(rbind, pool_summary_rows)
   rownames(pool_summary) <- NULL

   list(
      coverage = coverage,
      coverage_detail = coverage_detail,
      ranking = ranking,
      recommended_variant = ranking$variant[1L],
      pool_summary = pool_summary,
      pool_groups = pool_groups,
      cohort_cells = cohort_cells,
      valuation_year = as.integer(valuation_year),
      backtest_year = as.integer(backtest_year),
      n = as.integer(n),
      seed = seed,
      seed_range = c(seed, seed + n - 1L),
      levels = levels,
      views = views,
      groups = groups,
      variants = variants,
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                             units = "secs")),
      note = paste(
         "M3-Verteilungsabdeckung (Intervallueberdeckung, PIT, CRPS) fuer",
         "feste und adaptive M4-Poolvarianten im Vignettenbeispiel",
         "(Bewertung valuation_year, Ist backtest_year): bekannte Schaeden",
         "je Sicht und IBNR-Zellen, die im backtest_year gross werden",
         "(brutto). ranking$score ist eine illustrative",
         "Abdeckungs-/PIT-Abweichung auf Beispieldaten, keine Kalibrierung",
         "auf Realbestaenden; Defaults und Paper-Konformitaet bleiben",
         "unveraendert, keine automatische Uebernahme der Empfehlung."
      )
   )
}
