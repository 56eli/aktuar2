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

# dplyr liefert Attribute in der Reihenfolge names,row.names,class und
# zusaetzliche Attribute danach; base data.frame() nutzt names,class,row.names.
# Beide Reihenfolgen muessen von den Schnellpfaden akzeptiert werden.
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
   # Alle drei Kern-Attributreihenfolgen und gemischte Zeilenreihenfolge.
   red_alt <- brp_attrs(base$claims_data, c("names", "class", "row.names"))
   expect_identical(
      brp_serialize(sicr_reduce_data(red_alt, st$indices, base$threshold)),
      brp_serialize(st$red)
   )
   red_dplyr <- brp_attrs(base$claims_data,
                          c("row.names", "names", "class"))
   expect_identical(
      brp_serialize(sicr_reduce_data(red_dplyr, st$indices,
                                     base$threshold)),
      brp_serialize(st$red)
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
   flc_alt <- sicr_filter_large_claims(
      aic_alt, base$threshold, base$first_orig_year,
      base$expected_year_of_growing_large
   )
   expect_identical(flc_alt, st$flc)
   expect_identical(brp_serialize(flc_alt), brp_serialize(st$flc))
   aic_dplyr <- brp_attrs(st$aic, c("row.names", "names", "class"))
   expect_identical(
      brp_serialize(sicr_filter_large_claims(
         aic_dplyr, base$threshold, base$first_orig_year,
         base$expected_year_of_growing_large
      )),
      brp_serialize(st$flc)
   )
   acl_alt <- brp_attrs(st$flc, c("names", "class", "row.names"))
   expect_identical(sicr_add_classes(acl_alt, base$reserve_classes), st$acl)
   expect_identical(
      brp_serialize(sicr_add_classes(acl_alt, base$reserve_classes)),
      brp_serialize(st$acl)
   )
   acl_alt2 <- st$acl[sample(nrow(st$acl)), , drop = FALSE]
   rownames(acl_alt2) <- NULL
   acl_alt2 <- brp_attrs(acl_alt2, c("names", "class", "row.names"))
   expect_identical(
      sicr_attach_future_annuities(acl_alt2, base$pool_of_annuities),
      sicr::attach_future_annuities(acl_alt2, base$pool_of_annuities)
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
      sicr_add_columns(st$amy[0, , drop = FALSE]),
      sicr::add_columns(st$amy[0, , drop = FALSE])
   )
   expect_identical(
      sicr_add_indexed_columns(st$ac[0, , drop = FALSE], st$indices),
      sicr::add_indexed_columns(st$ac[0, , drop = FALSE], st$indices)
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
