library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Simulation.R"))
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M1b.R"))
source(file.path(root, "methode", "Geschwindigkeit.R"))

brp_indices <- function(base) {
   sicr::add_transition_factor(
      sicr::expand_historic_indices(
         base$historic_indices,
         first_orig_year = base$first_orig_year,
         last_orig_year = base$last_orig_year,
         index_gross_future = base$index_gross_future,
         index_re_future = base$index_re_future
      ),
      index_year = base$index_year
   )
}

# Je nach dplyr/vctrs-Version koennen die Kernattribute names,row.names,class in
# jeder der sechs Reihenfolgen auftreten, Zusatzattribute stehen dahinter. Alle
# Reihenfolgen muessen von den Schnellpfaden akzeptiert werden.
brp_attrs <- function(x, order = c("names", "row.names", "class")) {
   n <- NROW(x)
   at <- attributes(x)
   zusatz <- setdiff(names(at), c("names", "row.names", "class"))
   out <- at[c(order, zusatz)]
   out$row.names <- if (n == 0L) integer(0) else c(NA_integer_, -as.integer(n))
   attributes(x) <- out
   x
}

brp_serialize <- function(x) serialize(x, NULL, version = 2L)

brp_stages <- function(base) {
   ind <- brp_indices(base)
   red <- sicr::reduce_data(base$claims_data, ind, base$threshold)
   amy <- sicr::add_missing_years(red, base$last_orig_year)
   ac <- sicr::add_columns(amy)
   aic <- sicr::add_indexed_columns(ac, ind)
   flc <- sicr::filter_large_claims(
      aic, base$threshold, base$first_orig_year,
      base$expected_year_of_growing_large
   )
   acl <- sicr::add_classes(flc, base$reserve_classes)
   afa <- sicr::attach_future_annuities(acl, base$pool_of_annuities)
   list(indices = ind, red = red, amy = amy, ac = ac, aic = aic,
        flc = flc, acl = acl, afa = afa)
}

test_that("Base-R prepare_data: Wrapper entsprechen Paket auf minimal/full", {
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      st <- brp_stages(base)
      expect_identical(
         sicr_reduce_data(base$claims_data, st$indices, base$threshold),
         st$red, info = paste(datensatz, "reduce_data")
      )
      expect_identical(
         brp_serialize(sicr_reduce_data(
            base$claims_data, st$indices, base$threshold
         )),
         brp_serialize(st$red),
         info = paste(datensatz, "reduce_data serialisiert")
      )
      expect_identical(
         sicr_add_missing_years(st$red, base$last_orig_year),
         st$amy, info = paste(datensatz, "add_missing_years")
      )
      expect_identical(
         brp_serialize(sicr_add_missing_years(
            st$red, base$last_orig_year
         )),
         brp_serialize(st$amy),
         info = paste(datensatz, "add_missing_years serialisiert")
      )
      expect_identical(
         sicr_add_columns(st$amy), st$ac,
         info = paste(datensatz, "add_columns")
      )
      expect_identical(
         brp_serialize(sicr_add_columns(st$amy)),
         brp_serialize(st$ac),
         info = paste(datensatz, "add_columns serialisiert")
      )
      expect_identical(
         sicr_add_indexed_columns(st$ac, st$indices), st$aic,
         info = paste(datensatz, "add_indexed_columns")
      )
      expect_identical(
         brp_serialize(sicr_add_indexed_columns(st$ac, st$indices)),
         brp_serialize(st$aic),
         info = paste(datensatz, "add_indexed_columns serialisiert")
      )
      expect_identical(
         sicr_filter_large_claims(
            st$aic, base$threshold, base$first_orig_year,
            base$expected_year_of_growing_large
         ), st$flc, info = paste(datensatz, "filter_large_claims")
      )
      expect_identical(
         brp_serialize(sicr_filter_large_claims(
            st$aic, base$threshold, base$first_orig_year,
            base$expected_year_of_growing_large
         )),
         brp_serialize(st$flc),
         info = paste(datensatz, "filter_large_claims serialisiert")
      )
      expect_identical(
         sicr_add_classes(st$flc, base$reserve_classes), st$acl,
         info = paste(datensatz, "add_classes")
      )
      expect_identical(
         brp_serialize(sicr_add_classes(st$flc, base$reserve_classes)),
         brp_serialize(st$acl),
         info = paste(datensatz, "add_classes serialisiert")
      )
      expect_identical(
         sicr_attach_future_annuities(st$acl, base$pool_of_annuities),
         st$afa, info = paste(datensatz, "attach_future_annuities")
      )
      expect_identical(
         brp_serialize(sicr_attach_future_annuities(
            st$acl, base$pool_of_annuities
         )),
         brp_serialize(st$afa),
         info = paste(datensatz, "attach_future_annuities serialisiert")
      )
      args <- list(
         claims_data = base$claims_data,
         indices = st$indices,
         threshold = base$threshold,
         first_orig_year = base$first_orig_year,
         last_orig_year = base$last_orig_year,
         expected_year_of_growing_large =
            base$expected_year_of_growing_large,
         reserve_classes = base$reserve_classes,
         pool_of_annuities = base$pool_of_annuities
      )
      expect_identical(
         brp_serialize(do.call(sicr_prepare_data, args)),
         brp_serialize(do.call(sicr::prepare_data, args)),
         info = paste(datensatz, "prepare_data serialisiert")
      )
   }
})

test_that("Base-R prepare_data: Attributreihenfolge, Permutation und Randfaelle", {
   base <- sicr_benchmark_base("minimal")
   st <- brp_stages(base)
   # Permutierte Eingaben: dplyr/vctrs kann die Kern-Attributreihenfolge je
   # nach Version normalisieren oder aus der Eingabe uebernehmen. Wrapper und
   # Paket muessen daher auf derselben Eingabe bitgleich serialisieren;
   # explizite Festordnungen bleiben nur fuer normalisierende Verben
   # (add_columns/add_indexed_columns).
   red_alt <- brp_attrs(base$claims_data, c("names", "class", "row.names"))
   ref_red_alt <- sicr::reduce_data(red_alt, st$indices, base$threshold)
   expect_identical(sicr_reduce_data(red_alt, st$indices, base$threshold),
                    ref_red_alt)
   expect_identical(
      brp_serialize(sicr_reduce_data(red_alt, st$indices, base$threshold)),
      brp_serialize(ref_red_alt)
   )
   red_dplyr <- brp_attrs(base$claims_data,
                          c("row.names", "names", "class"))
   ref_red_dplyr <- sicr::reduce_data(red_dplyr, st$indices, base$threshold)
   expect_identical(sicr_reduce_data(red_dplyr, st$indices, base$threshold),
                    ref_red_dplyr)
   expect_identical(
      brp_serialize(sicr_reduce_data(red_dplyr, st$indices,
                                     base$threshold)),
      brp_serialize(ref_red_dplyr)
   )
   amy_alt <- st$amy[sample(nrow(st$amy)), , drop = FALSE]
   rownames(amy_alt) <- NULL
   amy_alt <- brp_attrs(amy_alt, c("names", "class", "row.names"))
   expect_identical(sicr_add_columns(amy_alt), st$ac)
   expect_identical(brp_serialize(sicr_add_columns(amy_alt)),
                    brp_serialize(st$ac))
   ac_alt <- brp_attrs(st$ac, c("names", "class", "row.names"))
   expect_identical(sicr_add_indexed_columns(ac_alt, st$indices), st$aic)
   expect_identical(
      brp_serialize(sicr_add_indexed_columns(ac_alt, st$indices)),
      brp_serialize(st$aic)
   )
   aic_alt <- st$aic[sample(nrow(st$aic)), , drop = FALSE]
   rownames(aic_alt) <- NULL
   aic_alt <- brp_attrs(aic_alt, c("names", "class", "row.names"))
   ref_flc_alt <- sicr::filter_large_claims(
      aic_alt, base$threshold, base$first_orig_year,
      base$expected_year_of_growing_large
   )
   flc_alt <- sicr_filter_large_claims(
      aic_alt, base$threshold, base$first_orig_year,
      base$expected_year_of_growing_large
   )
   expect_identical(flc_alt, ref_flc_alt)
   expect_identical(brp_serialize(flc_alt), brp_serialize(ref_flc_alt))
   aic_dplyr <- brp_attrs(st$aic, c("row.names", "names", "class"))
   ref_flc_dplyr <- sicr::filter_large_claims(
      aic_dplyr, base$threshold, base$first_orig_year,
      base$expected_year_of_growing_large
   )
   expect_identical(
      brp_serialize(sicr_filter_large_claims(
         aic_dplyr, base$threshold, base$first_orig_year,
         base$expected_year_of_growing_large
      )),
      brp_serialize(ref_flc_dplyr)
   )
   acl_alt <- brp_attrs(st$flc, c("names", "class", "row.names"))
   ref_acl_alt <- sicr::add_classes(acl_alt, base$reserve_classes)
   expect_identical(sicr_add_classes(acl_alt, base$reserve_classes),
                    ref_acl_alt)
   expect_identical(
      brp_serialize(sicr_add_classes(acl_alt, base$reserve_classes)),
      brp_serialize(ref_acl_alt)
   )
   acl_alt2 <- st$acl[sample(nrow(st$acl)), , drop = FALSE]
   rownames(acl_alt2) <- NULL
   acl_alt2 <- brp_attrs(acl_alt2, c("names", "class", "row.names"))
   ref_afa_alt2 <- sicr::attach_future_annuities(
      acl_alt2, base$pool_of_annuities
   )
   expect_identical(
      sicr_attach_future_annuities(acl_alt2, base$pool_of_annuities),
      ref_afa_alt2
   )
   expect_identical(
      brp_serialize(sicr_attach_future_annuities(
         acl_alt2, base$pool_of_annuities
      )),
      brp_serialize(ref_afa_alt2)
   )

   # Mehrere Origin_years je Claim_id: Gruppierung nach Claim_id exakt wie
   # im Paket (auch wenn die Sortierung die Gruppe auseinanderzieht).
   multi <- data.frame(
      Claim_id = c("a", "a", "a", "b"),
      Origin_year = c(2020L, 2021L, 2020L, 2020L),
      Calendar_year = c(2020, 2022, 2021, 2020),
      Cl_payment_cal = c(0, 5, 2, 4),
      Cl_reserve = c(0, 1, 3, 2),
      An_payment_cal = c(0, 1, 0, 0),
      An_reserve = c(0, 0, 1, 1),
      stringsAsFactors = FALSE
   )
   indices <- st$indices
   expect_identical(
      sicr_reduce_data(multi, indices, 1),
      sicr::reduce_data(multi, indices, 1)
   )
   expect_identical(
      sicr_add_columns(brp_attrs(multi)),
      sicr::add_columns(brp_attrs(multi))
   )
   indexed_multi <- sicr::add_indexed_columns(
      sicr::add_columns(brp_attrs(multi)), indices
   )
   expect_identical(
      sicr_add_indexed_columns(sicr::add_columns(brp_attrs(multi)), indices),
      indexed_multi
   )

   # Leere Eingaben, Zusatzspalten und NA-Werte bleiben bitgleich.
   expect_identical(
      sicr_reduce_data(base$claims_data[0, , drop = FALSE], st$indices,
                        base$threshold),
      sicr::reduce_data(base$claims_data[0, , drop = FALSE], st$indices,
                         base$threshold)
   )
   expect_identical(
      sicr_add_missing_years(st$red[0, , drop = FALSE],
                             base$last_orig_year),
      sicr::add_missing_years(st$red[0, , drop = FALSE],
                              base$last_orig_year)
   )
   expect_identical(
      sicr_add_columns(st$amy[0, , drop = FALSE]),
      sicr::add_columns(st$amy[0, , drop = FALSE])
   )
   expect_identical(
      sicr_add_indexed_columns(st$ac[0, , drop = FALSE], st$indices),
      sicr::add_indexed_columns(st$ac[0, , drop = FALSE], st$indices)
   )
   expect_identical(
      sicr_filter_large_claims(
         st$aic[0, , drop = FALSE], base$threshold, base$first_orig_year,
         base$expected_year_of_growing_large
      ),
      sicr::filter_large_claims(
         st$aic[0, , drop = FALSE], base$threshold, base$first_orig_year,
         base$expected_year_of_growing_large
      )
   )
   expect_identical(
      sicr_add_classes(st$flc[0, , drop = FALSE], base$reserve_classes),
      sicr::add_classes(st$flc[0, , drop = FALSE], base$reserve_classes)
   )
   x_extra <- st$aic
   x_extra$Zusatz <- seq_len(nrow(x_extra))
   expect_identical(
      sicr_filter_large_claims(
         x_extra, base$threshold, base$first_orig_year,
         base$expected_year_of_growing_large
      ),
      sicr::filter_large_claims(
         x_extra, base$threshold, base$first_orig_year,
         base$expected_year_of_growing_large
      )
   )
   x_na <- st$aic
   x_na$Ind_incurred[1L] <- NA_real_
   expect_identical(
      sicr_filter_large_claims(
         x_na, base$threshold, base$first_orig_year,
         base$expected_year_of_growing_large
      ),
      sicr::filter_large_claims(
         x_na, base$threshold, base$first_orig_year,
         base$expected_year_of_growing_large
      )
   )
   x_class_na <- st$flc
   x_class_na$Ind_cl_reserve[1L] <- NA_real_
   expect_identical(
      sicr_add_classes(x_class_na, base$reserve_classes),
      sicr::add_classes(x_class_na, base$reserve_classes)
   )
   # Alt-Schaden vor first_orig_year: Large_since wird wie im Paket auf
   # Origin_year + expected_year_of_growing_large - 1 gesetzt.
   old <- st$aic
   old_id <- st$flc$Claim_id[1L]
   old$Origin_year[old$Claim_id == old_id] <- 1980L
   ref_old <- sicr::filter_large_claims(
      old, base$threshold, base$first_orig_year,
      base$expected_year_of_growing_large
   )
   new_old <- sicr_filter_large_claims(
      old, base$threshold, base$first_orig_year,
      base$expected_year_of_growing_large
   )
   expect_identical(new_old, ref_old)
   expect_true(all(new_old$Large_since[new_old$Claim_id == old_id] ==
                      (1980L + base$expected_year_of_growing_large - 1L)))
   # Ungueltige Klassenreihenfolge faellt auf die Paketfehlermeldung zurueck.
   msg_new <- tryCatch(
      sicr_add_classes(st$flc, c(2, 1)),
      error = function(e) conditionMessage(e)
   )
   msg_ref <- tryCatch(
      sicr::add_classes(st$flc, c(2, 1)),
      error = function(e) conditionMessage(e)
   )
   expect_identical(msg_new, msg_ref)
   expect_true(is.character(msg_new) && nzchar(msg_new))

   # Alle sechs Kern-Attributreihenfolgen mit Zusatzattributen dahinter:
   # Wrapper und Paket muessen je Verb bitgleich serialisieren.
   perms <- list(
      c("names", "row.names", "class"),
      c("names", "class", "row.names"),
      c("row.names", "names", "class"),
      c("row.names", "class", "names"),
      c("class", "names", "row.names"),
      c("class", "row.names", "names")
   )
   extra_ok <- vapply(perms, function(ord) {
      .sicr_prep_attrs_ok(brp_attrs(st$aic, ord), "index_year") &&
         .sicr_prep_attrs_ok(brp_attrs(st$flc, ord),
                             c("index_year", "threshold")) &&
         .sicr_prep_attrs_ok(brp_attrs(st$acl, ord),
                             c("index_year", "threshold",
                               "reserve_classes"))
   }, logical(1))
   expect_true(all(extra_ok))
   for (ord in perms) {
      label <- paste(ord, collapse = ",")
      red_o <- brp_attrs(base$claims_data, ord)
      expect_identical(
         brp_serialize(sicr_reduce_data(red_o, st$indices, base$threshold)),
         brp_serialize(sicr::reduce_data(red_o, st$indices,
                                         base$threshold)),
         info = paste("reduce_data", label)
      )
      amy_o <- brp_attrs(st$red, ord)
      expect_identical(
         brp_serialize(sicr_add_missing_years(amy_o, base$last_orig_year)),
         brp_serialize(sicr::add_missing_years(amy_o,
                                               base$last_orig_year)),
         info = paste("add_missing_years", label)
      )
      ac_o <- brp_attrs(st$amy, ord)
      expect_identical(
         brp_serialize(sicr_add_columns(ac_o)),
         brp_serialize(sicr::add_columns(ac_o)),
         info = paste("add_columns", label)
      )
      aic_o <- brp_attrs(st$ac, ord)
      expect_identical(
         brp_serialize(sicr_add_indexed_columns(aic_o, st$indices)),
         brp_serialize(sicr::add_indexed_columns(aic_o, st$indices)),
         info = paste("add_indexed_columns", label)
      )
      flc_o <- brp_attrs(st$aic, ord)
      expect_identical(
         brp_serialize(sicr_filter_large_claims(
            flc_o, base$threshold, base$first_orig_year,
            base$expected_year_of_growing_large
         )),
         brp_serialize(sicr::filter_large_claims(
            flc_o, base$threshold, base$first_orig_year,
            base$expected_year_of_growing_large
         )),
         info = paste("filter_large_claims", label)
      )
      acl_o <- brp_attrs(st$flc, ord)
      expect_identical(
         brp_serialize(sicr_add_classes(acl_o, base$reserve_classes)),
         brp_serialize(sicr::add_classes(acl_o, base$reserve_classes)),
         info = paste("add_classes", label)
      )
      afa_o <- brp_attrs(st$acl, ord)
      expect_identical(
         brp_serialize(sicr_attach_future_annuities(
            afa_o, base$pool_of_annuities
         )),
         brp_serialize(sicr::attach_future_annuities(
            afa_o, base$pool_of_annuities
         )),
         info = paste("attach_future_annuities", label)
      )
      pool_o <- brp_attrs(base$pool_of_annuities, ord)
      expect_identical(
         brp_serialize(sicr_attach_future_annuities(afa_o, pool_o)),
         brp_serialize(sicr::attach_future_annuities(afa_o, pool_o)),
         info = paste("attach_future_annuities Pool", label)
      )
   }

   # Tatsaechliche Paket-Probe je Verb/Eingabereihenfolge und sicherer
   # Paket-Fallback, wenn die Probe nicht verfuegbar ist.
   probe_env <- environment(sicr_reduce_data)
   orders_env <- get(".sicr_prep_orders", envir = probe_env)
   old_keys <- ls(orders_env)
   old_vals <- mget(old_keys, envir = orders_env)
   old_probe <- get(".sicr_prep_probe_core_order", envir = probe_env)
   on.exit({
      assign(".sicr_prep_probe_core_order", old_probe, envir = probe_env)
      rm(list = ls(orders_env), envir = orders_env)
      for (k in old_keys) assign(k, old_vals[[k]], envir = orders_env)
   }, add = TRUE)
   rm(list = ls(orders_env), envir = orders_env)
   probe_ok <- vapply(perms, function(ord) {
      identical(
         .sicr_prep_order("reduce_data", ord),
         .sicr_prep_core_order(sicr::reduce_data(
            brp_attrs(base$claims_data, ord), st$indices, base$threshold
         ))
      ) &&
         identical(
            .sicr_prep_order("add_missing_years", ord),
            .sicr_prep_core_order(sicr::add_missing_years(
               brp_attrs(st$red, ord), base$last_orig_year
            ))
         ) &&
         identical(
            .sicr_prep_order("add_columns", ord),
            .sicr_prep_core_order(sicr::add_columns(
               brp_attrs(st$amy, ord)
            ))
         ) &&
         identical(
            .sicr_prep_order("add_indexed_columns", ord),
            .sicr_prep_core_order(sicr::add_indexed_columns(
               brp_attrs(st$ac, ord), st$indices
            ))
         ) &&
         identical(
            .sicr_prep_order("filter_large_claims", ord),
            .sicr_prep_core_order(sicr::filter_large_claims(
               brp_attrs(st$aic, ord), base$threshold, base$first_orig_year,
               base$expected_year_of_growing_large
            ))
         ) &&
         identical(
            .sicr_prep_order("add_classes", ord),
            .sicr_prep_core_order(sicr::add_classes(
               brp_attrs(st$flc, ord), base$reserve_classes
            ))
         ) &&
         identical(
            .sicr_prep_order("attach_future_annuities", ord),
            .sicr_prep_core_order(sicr::attach_future_annuities(
               brp_attrs(st$acl, ord), base$pool_of_annuities
            ))
         ) &&
         identical(
            .sicr_prep_order("attach_pool_of_annuities", ord),
            .sicr_prep_core_order(attr(
               sicr::attach_future_annuities(
                  st$acl, brp_attrs(base$pool_of_annuities, ord)
               ),
               "pool_of_annuities", exact = TRUE
            ))
         )
   }, logical(1))
   expect_true(all(probe_ok))
   assign(".sicr_prep_probe_core_order",
          function(verb, in_ord) stop("Probe absichtlich fehlgeschlagen"),
          envir = probe_env)
   rm(list = ls(orders_env), envir = orders_env)
   expect_identical(
      sicr_reduce_data(base$claims_data, st$indices, base$threshold),
      sicr::reduce_data(base$claims_data, st$indices, base$threshold)
   )
   expect_identical(
      sicr_add_classes(st$flc, base$reserve_classes),
      sicr::add_classes(st$flc, base$reserve_classes)
   )
   expect_identical(
      sicr_attach_future_annuities(st$acl, base$pool_of_annuities),
      sicr::attach_future_annuities(st$acl, base$pool_of_annuities)
   )
   expect_length(ls(orders_env), 0L)
})

test_that("Base-R prepare_data: attach_future_annuities Warnung und Rueckfaelle", {
   base <- sicr_benchmark_base("minimal")
   st <- brp_stages(base)
   # Gruppe mit mehr als fuenf neuen Renten: Warnung genau einmal und
   # identisches Ergebnis wie das Paket; RNG-Zustand bleibt unberuehrt.
   big_pool <- rbind(
      base$pool_of_annuities,
      base$pool_of_annuities[1L, , drop = FALSE],
      base$pool_of_annuities[1L, , drop = FALSE],
      base$pool_of_annuities[1L, , drop = FALSE],
      base$pool_of_annuities[1L, , drop = FALSE],
      base$pool_of_annuities[1L, , drop = FALSE]
   )
   big_pool$Annuity_id <- seq_len(nrow(big_pool))
   rownames(big_pool) <- NULL
   warn_new <- character(0)
   warn_ref <- character(0)
   rnd_before <- if (exists(".Random.seed", envir = .GlobalEnv,
                            inherits = FALSE)) {
      get(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   } else NULL
   res_new <- withCallingHandlers(
      sicr_attach_future_annuities(st$acl, big_pool),
      warning = function(w) {
         warn_new <<- c(warn_new, conditionMessage(w))
         invokeRestart("muffleWarning")
      }
   )
   res_ref <- withCallingHandlers(
      sicr::attach_future_annuities(st$acl, big_pool),
      warning = function(w) {
         warn_ref <<- c(warn_ref, conditionMessage(w))
         invokeRestart("muffleWarning")
      }
   )
   expect_length(warn_new, 1L)
   expect_identical(warn_new, warn_ref)
   expect_identical(res_new, res_ref)
   expect_identical(brp_serialize(res_new), brp_serialize(res_ref))
   rnd_after <- if (exists(".Random.seed", envir = .GlobalEnv,
                            inherits = FALSE)) {
      get(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   } else NULL
   expect_identical(rnd_after, rnd_before)

   # Permutierter Pool und geaenderte Schluessel.
   pool_shuffled <- base$pool_of_annuities[
      sample(nrow(base$pool_of_annuities)), , drop = FALSE
   ]
   rownames(pool_shuffled) <- NULL
   expect_identical(
      sicr_attach_future_annuities(st$acl, pool_shuffled),
      sicr::attach_future_annuities(st$acl, pool_shuffled)
   )
   pool_changed <- base$pool_of_annuities
   pool_changed$Entering_year[1L] <- 2021L
   pool_changed$Claim_id[2L] <- "Claim#999"
   expect_identical(
      sicr_attach_future_annuities(st$acl, pool_changed),
      sicr::attach_future_annuities(st$acl, pool_changed)
   )
   # Fruehe Pfade und Rueckfaelle.
   expect_identical(
      sicr_attach_future_annuities(st$acl, NULL),
      sicr::attach_future_annuities(st$acl, NULL)
   )
   expect_identical(
      sicr_attach_future_annuities(
         st$acl, base$pool_of_annuities[0, , drop = FALSE]
      ),
      sicr::attach_future_annuities(
         st$acl, base$pool_of_annuities[0, , drop = FALSE]
      )
   )
   expect_identical(
      sicr_attach_future_annuities(
         st$acl[0, , drop = FALSE], base$pool_of_annuities
      ),
      sicr::attach_future_annuities(
         st$acl[0, , drop = FALSE], base$pool_of_annuities
      )
   )
   x_existing <- st$acl
   x_existing$New_annuity_1 <- 0
   expect_identical(
      sicr_attach_future_annuities(x_existing, base$pool_of_annuities),
      sicr::attach_future_annuities(x_existing, base$pool_of_annuities)
   )
   # Jede vorhandene Spalte mit Praefix New_annuity_ (auch ausserhalb 1..5)
   # faellt auf das Paket zurueck, weil mutate(across(starts_with(...))) dort
   # auch sie auf NA -> 0 bereinigt.
   x_existing6 <- st$acl
   x_existing6$New_annuity_6 <- NA_real_
   x_existing6$New_annuity_7 <- 7
   # $<- haengt bei data.frames mit Zusatzattributen class ans Ende; fuer den
   # Fast-Path-Guard die Kernattribute wieder vor die Zusatzattribute setzen.
   x_existing6 <- brp_attrs(x_existing6)
   ref_existing6 <- sicr::attach_future_annuities(
      x_existing6, base$pool_of_annuities
   )
   res_existing6 <- sicr_attach_future_annuities(
      x_existing6, base$pool_of_annuities
   )
   expect_identical(res_existing6, ref_existing6)
   expect_identical(brp_serialize(res_existing6),
                    brp_serialize(ref_existing6))
   expect_true(all(res_existing6$New_annuity_6 == 0))
})

test_that("Base-R prepare_data: Einbindung in prepare_data, Szenario und Bootstrap", {
   klon <- .sicr_prepare_data_clone()
   env <- environment(klon)
   expect_identical(env$reduce_data, sicr_reduce_data)
   expect_identical(env$add_missing_years, sicr_add_missing_years)
   expect_identical(env$add_columns, sicr_add_columns)
   expect_identical(env$add_indexed_columns, sicr_add_indexed_columns)
   expect_identical(env$filter_large_claims, sicr_filter_large_claims)
   expect_identical(env$add_classes, sicr_add_classes)
   expect_identical(env$attach_future_annuities,
                    sicr_attach_future_annuities)
   base <- sicr_benchmark_base("minimal")
   st <- brp_stages(base)
   fall <- sicr_scenario_build(base)
   expect_identical(fall$extended, st$afa)
   expect_identical(fall$indices, st$indices)
   # Bootstrap-Schnellpfad verwendet den lokalen attach-Wrapper und bleibt
   # bitgleich zu sicr_attach_future_annuities().
   x <- st$afa[1:20, setdiff(
      names(st$afa), grep("^New_annuity_", names(st$afa), value = TRUE)
   ), drop = FALSE]
   rownames(x) <- NULL
   x <- brp_attrs(x)
   # Der Bootstrap-Fast-Path uebergibt die Attribute wie in M1b.R.
   for (nm in setdiff(names(attributes(st$afa)),
                      c("names", "row.names", "class",
                        "pool_of_annuities"))) {
      attr(x, nm) <- attr(st$afa, nm)
   }
   expect_identical(
      sicr_attach_future_annuities(x, base$pool_of_annuities),
      sicr::attach_future_annuities(x, base$pool_of_annuities)
   )
})

test_that("Base-R prepare_data: Bootstrap-Fast-Pfad nutzt lokalen attach-Wrapper", {
   base <- sicr_benchmark_base("minimal")
   plan <- .m1b_bootstrap_plan(
      base$claims_data, base$pool_of_annuities,
      base$active_annuities, unit = "claim"
   )
   ziel <- environment(.m1b_bootstrap_fast_case)
   alt <- get("sicr_attach_future_annuities", envir = ziel, inherits = TRUE)
   zaehler <- 0L
   assign("sicr_attach_future_annuities", function(...) {
      zaehler <<- zaehler + 1L
      alt(...)
   }, envir = ziel)
   on.exit(assign("sicr_attach_future_annuities", alt, envir = ziel),
           add = TRUE)
   ctx <- .m1b_bootstrap_context_new()
   gebaut <- .m1b_bootstrap_config(
      base, 78L, unit = "claim", boot_plan = plan, context = ctx
   )
   expect_true(ctx$fast)
   expect_gt(zaehler, 0L)
   expect_identical(
      gebaut$config$claims_data,
      .m1b_bootstrap_draw(plan, 78L)$claims_data
   )
})
