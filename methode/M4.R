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
                                group_from = NULL) {
   grouping <- NULL
   lauf <- sicr::sicr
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
      pools = pools,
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
   out
}
