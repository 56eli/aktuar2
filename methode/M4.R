# Empfehlung M4 (erster Schritt): Poolstabilitaet fuer Spaetgrossschaeden.
#
# ibnr_pool_groups() baut die IBNR-Pools unveraendert wie sicr 1.1.1 ueber
# prepare_ibnr() und fasst sie optional zusammen:
#   * group_from = k: alle Abwicklungsjahre >= k teilen sich einen Pool,
#   * min_pool_size = m: duenne IBNR-Pools werden mit benachbarten
#     Abwicklungsjahren gebuendelt, bis die Gruppe mindestens m historische
#     Schaeden enthaelt (die letzte Restgruppe wird mit der vorherigen
#     zusammengelegt).
# Die erwartete Anzahl kuenftiger IBNR-Schaeden und ihre Abwicklungsjahre
# bleiben unveraendert; nur die Hoehenziehung greift auf den gebuendelten Pool
# zu. sicr_pool_stability() ist eine duenne Huelle um sicr(), die diese
# gruppierten Pools in die unveraenderte sicr()-Simulation einspeist.
# estimate_year_of_growing_large() schaetzt das Jahr des Grosswerdens aus den
# Grossschaeden mit voller Historie (Origin_year >= first_orig_year);
# prepare_data_growing_large() ist die optionale Huelle um sicr::prepare_data(),
# die fuer die gekuerzte Historie (Origin_year < first_orig_year) diesen
# Schaetzer statt des festen expected_year_of_growing_large verwendet.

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

.m4_group_labels <- function(pool_n, dev_years, min_pool_size, group_from) {
   n <- length(pool_n)
   labels <- seq_len(n)
   if (!is.null(group_from)) {
      idx <- which(dev_years >= group_from)
      if (length(idx)) labels[idx] <- min(idx)
   }
   if (!is.null(min_pool_size)) {
      repeat {
         ids <- unique(labels)
         if (length(ids) <= 1L) break
         sizes <- vapply(ids, function(id) sum(pool_n[labels == id]),
                         numeric(1))
         under <- which(sizes < min_pool_size)
         if (!length(under)) break
         pos <- under[1L]
         target <- if (pos < length(ids)) pos + 1L else pos - 1L
         labels[labels == ids[pos]] <- ids[target]
      }
   }
   match(labels, unique(labels))
}

ibnr_pool_groups <- function(large_claims_list,
                             first_orig_year,
                             last_orig_year,
                             exposure = NULL,
                             years_for_ibnr_pools = NULL,
                             min_pool_size = NULL,
                             group_from = NULL) {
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

   group_id <- .m4_group_labels(pool_n, dev_years, min_pool_size, group_from)
   groups <- data.frame(
      dev_year = as.integer(dev_years),
      pool_n = as.integer(pool_n),
      expected_claims = as.integer(expected_claims),
      group_id = as.integer(group_id),
      stringsAsFactors = FALSE
   )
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
      last_orig_year = last_orig_year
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
                                min_pretail_tail_pool_size = NULL) {
   grouping <- NULL
   side_grouping <- NULL
   lauf <- sicr::sicr
   pools_use <- pools
   if (!is.null(min_pretail_tail_pool_size)) {
      side_grouping <- pretail_tail_pool_groups(
         pools = pools,
         min_pool_size = min_pretail_tail_pool_size
      )
      pools_use <- side_grouping$pools
   }
   if (!is.null(min_pool_size) || !is.null(group_from)) {
      grouping <- ibnr_pool_groups(
         large_claims_list = large_claims_list,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year,
         exposure = exposure,
         years_for_ibnr_pools = years_for_ibnr_pools,
         min_pool_size = min_pool_size,
         group_from = group_from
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
   }
   if (!is.null(side_grouping)) {
      attr(out, "pretail_tail_pool_groups") <- list(
         pretail = side_grouping$pretail_summary,
         tail = side_grouping$tail_summary,
         min_pool_size = side_grouping$min_pool_size
      )
      attr(out, "pretail_tail_grouping") <- list(
         pretail = side_grouping$pretail,
         tail = side_grouping$tail
      )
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

.m4_merge_thin_labels <- function(labels, sizes, min_pool_size) {
   if (is.null(min_pool_size)) return(match(labels, unique(labels)))
   repeat {
      ids <- unique(labels)
      if (length(ids) <= 1L) break
      group_sizes <- vapply(ids, function(id) sum(sizes[labels == id]),
                            numeric(1))
      under <- which(group_sizes < min_pool_size)
      if (!length(under)) break
      pos <- under[1L]
      target <- if (pos < length(ids)) pos + 1L else pos - 1L
      labels[labels == ids[pos]] <- ids[target]
   }
   match(labels, unique(labels))
}

pretail_tail_pool_groups <- function(pools, min_pool_size = NULL) {
   if (!is.list(pools) || length(pools) < 3L ||
       is.null(attr(pools, "reserve_classes")) ||
       is.null(attr(pools, "start_of_tail"))) {
      stop("pools muss die Ausgabe von generate_pools() sein.", call. = FALSE)
   }
   if (!is.null(min_pool_size)) {
      min_pool_size <- .m4_int_scalar(min_pool_size, "min_pool_size", min = 1L)
   }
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
   if (!is.null(min_pool_size)) new_pretail <- vector("list", n_classes)
   for (ci in seq_len(n_classes)) {
      cells <- pretail[[ci]]
      if (length(cells) != n_pretail_dev) {
         stop("Pretail-Pools haben unterschiedlich viele Abwicklungsjahre.",
              call. = FALSE)
      }
      rc <- ci - 1L
      m <- length(cells)
      if (m == 0L) {
         if (!is.null(min_pool_size)) new_pretail[[ci]] <- cells
         next
      }
      n_raw <- vapply(cells, NROW, integer(1))
      n_dummy <- vapply(cells, function(df) {
         sum(.m4_is_dummy_row(df, rc))
      }, integer(1))
      n_eff <- as.integer(n_raw - n_dummy)
      local <- .m4_merge_thin_labels(seq_along(cells), n_eff, min_pool_size)
      n_groups <- max(local)
      group_pool_n <- integer(n_groups)
      if (!is.null(min_pool_size)) {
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
         pretail_summary_rows[[length(pretail_summary_rows) + 1L]] <-
            data.frame(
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
      }
      for (d in seq_len(m)) {
         g <- local[d]
         members <- which(local == g)
         pretail_rows[[length(pretail_rows) + 1L]] <- data.frame(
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
      }
   }

   tail_raw <- vapply(tail, NROW, integer(1))
   tail_dummy <- vapply(seq_len(n_classes), function(ci) {
      sum(.m4_is_dummy_row(tail[[ci]], ci - 1L))
   }, integer(1))
   tail_eff <- as.integer(tail_raw - tail_dummy)
   tail_local <- .m4_merge_thin_labels(seq_len(n_classes), tail_eff,
                                       min_pool_size)
   tail_groups <- max(tail_local)
   tail_pool_n <- integer(tail_groups)
   if (!is.null(min_pool_size)) {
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
      tail_summary_rows[[length(tail_summary_rows) + 1L]] <-
         data.frame(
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
   }
   for (ci in seq_len(n_classes)) {
      g <- tail_local[ci]
      members <- which(tail_local == g)
      tail_rows[[ci]] <- data.frame(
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
   }

   grouped_pools <- if (is.null(min_pool_size)) {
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
      min_pool_size = min_pool_size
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
