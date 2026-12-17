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
      known_claims_array <- array(data = 0,
                                  dim = c(claims_count, 250, 12))
      reinsurance_xl_array <- array(data = 0, dim = c(claims_count, 250))
      if (include_ibnr) {
         ibnr_array <- ibnr_reinsurance_xl_array <-
            array(data = 0, dim = c(ibnr_count, 250))
      }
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
   list(formals = formale, body = neuer_koerper)
}

.sicr_batch_template <- function(sim_fun) {
   if (!exists("default", envir = .sicr_batch_cache, inherits = FALSE)) {
      standard <- sicr::sicr
      assign("default", list(body = body(standard),
                             template = .sicr_batch_build(standard)),
             envir = .sicr_batch_cache)
   }
   standard <- get("default", envir = .sicr_batch_cache, inherits = FALSE)
   if (identical(body(sim_fun), standard$body)) {
      return(standard$template)
   }
   .sicr_batch_build(sim_fun)
}

.sicr_batch_function <- function(sim_fun) {
   tpl <- .sicr_batch_template(sim_fun)
   fun <- sim_fun
   formals(fun) <- tpl$formals
   body(fun) <- tpl$body
   environment(fun) <- environment(sim_fun)
   fun
}

sicr_batch <- function(seeds,
                       ...,
                       sim_fun = NULL,
                       pools_list = NULL,
                       ibnr_prepared_list = NULL) {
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
   argumente <- list(...)
   argumente$n <- length(seeds)
   argumente$seed <- seeds[[1L]]
   argumente$seeds <- seeds
   argumente$pools_list <- pools_list
   argumente$ibnr_prepared_list <- ibnr_prepared_list
   fun <- .sicr_batch_function(sim_fun)
   do.call(fun, argumente)
}
