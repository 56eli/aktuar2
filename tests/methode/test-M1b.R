library(testthat)
library(sicr)

source(file.path(Sys.getenv("AKTUAR_ROOT", "../.."), "methode", "M1b.R"))

baue_m1b_base <- function() {
   first_orig_year <- 1989L
   last_orig_year <- 2023L
   reserve_classes <- c(1, 200001, 400001, 700001, 1400001)
   list(
      claims_data = minimal_claims_data_xmpl,
      historic_indices = historic_indices_xmpl,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      threshold = 400000,
      expected_year_of_growing_large = 3,
      reserve_classes = reserve_classes,
      pool_of_annuities = minimal_pool_of_annuities_xmpl,
      index_year = 2022L,
      index_gross_future = 0.03,
      index_re_future = 0.02,
      years_for_pools = 2014:2023,
      years_for_ibnr_pools = 2014:2023,
      start_of_tail = 17,
      end_of_tail = 50,
      lower_outlier_limit = -Inf,
      upper_outlier_limit = Inf,
      exposure = exposure_xmpl,
      active_annuities = minimal_active_annuities_xmpl,
      age_shift = age_shift_xmpl,
      mortality = mortality_xmpl,
      reinsurance = reinsurance_xmpl
   )
}

test_that("M1b: bootstrap_claims() resampelt Schaeden und ihre Renten", {
   cd <- data.frame(
      Claim_id = c("A", "A", "B", "C"),
      Origin_year = c(2000L, 2000L, 2001L, 2002L),
      Calendar_year = c(2000L, 2001L, 2001L, 2002L),
      Cl_payment_cal = c(10, 5, 20, 30),
      Cl_reserve = c(1, 0, 2, 3),
      An_payment_cal = c(0, 0, 0, 0),
      An_reserve = c(0, 0, 0, 0),
      stringsAsFactors = FALSE
   )
   pool <- data.frame(
      Claim_id = c("A", "A", "B"),
      Annuity_id = c("1", "2", "1"),
      Entering_year = c(2000L, 2001L, 2001L),
      stringsAsFactors = FALSE
   )
   active <- data.frame(
      Claim_id = c("C", "A"),
      Annuity_id = c("1", "1"),
      stringsAsFactors = FALSE
   )

   r <- bootstrap_claims(cd, pool, active, seed = 1L)
   expect_equal(names(r),
                c("claims_data", "pool_of_annuities", "active_annuities",
                  "claim_ids", "units", "unit", "seed", "n_units",
                  "n_claims", "n_distinct_source_claims",
                  "n_distinct_source_units"))
   expect_equal(r$unit, "claim")
   expect_equal(r$n_units, 3L)
   expect_equal(r$units$n_claims, rep(1L, 3L))
   expect_equal(r$claim_ids$source_unit, r$claim_ids$source_claim_id)
   expect_equal(r$n_claims, 3L)
   expect_equal(r$n_distinct_source_claims, r$n_distinct_source_units)
   expect_equal(nrow(r$claim_ids), 3L)
   expect_true(all(r$claim_ids$source_claim_id %in% unique(cd$Claim_id)))
   expect_equal(length(unique(r$claims_data$Claim_id)), 3L)
   expect_true(all(r$claim_ids$claim_id == unique(r$claims_data$Claim_id)))

   # Jede gezogene Einheit behaelt ihre Schadenjahre, nur die Claim_id neu
   for (j in seq_len(nrow(r$claim_ids))) {
      src <- r$claim_ids$source_claim_id[j]
      nid <- r$claim_ids$claim_id[j]
      got <- r$claims_data[r$claims_data$Claim_id == nid, , drop = FALSE]
      erwartet <- cd[cd$Claim_id == src, , drop = FALSE]
      erwartet$Claim_id <- nid
      rownames(got) <- rownames(erwartet) <- NULL
      expect_equal(got, erwartet)
   }

   # Renten werden je Ziehung mitvervielfacht und auf die neue Claim_id gemappt
   erwartete_pool_rows <- sum(vapply(r$claim_ids$source_claim_id, function(id) {
      sum(pool$Claim_id == id)
   }, integer(1)))
   erwartete_active_rows <- sum(vapply(r$claim_ids$source_claim_id, function(id) {
      sum(active$Claim_id == id)
   }, integer(1)))
   expect_equal(nrow(r$pool_of_annuities), erwartete_pool_rows)
   expect_equal(nrow(r$active_annuities), erwartete_active_rows)
   expect_true(all(r$pool_of_annuities$Claim_id %in% r$claim_ids$claim_id))
   expect_true(all(r$active_annuities$Claim_id %in% r$claim_ids$claim_id))
   for (j in seq_len(nrow(r$claim_ids))) {
      nid <- r$claim_ids$claim_id[j]
      src <- r$claim_ids$source_claim_id[j]
      expect_equal(sum(r$pool_of_annuities$Claim_id == nid),
                   sum(pool$Claim_id == src))
      expect_equal(sum(r$active_annuities$Claim_id == nid),
                   sum(active$Claim_id == src))
   }
   expect_true(r$n_distinct_source_claims <= 3L)
   expect_true(r$n_distinct_source_claims >= 1L)

   # Reproduzierbar und ohne Aenderung der Sitzungs-Zufallsseed
   set.seed(999)
   vorher <- .Random.seed
   r2 <- bootstrap_claims(cd, pool, active, seed = 1L)
   expect_equal(r, r2)
   expect_equal(.Random.seed, vorher)
   r3 <- bootstrap_claims(cd, pool, active, seed = 2L)
   expect_false(identical(r$claim_ids$source_claim_id,
                          r3$claim_ids$source_claim_id))

   # Ohne Aux-Tabellen bleibt NULL erhalten
   nur_schaden <- bootstrap_claims(cd, seed = 1L)
   expect_null(nur_schaden$pool_of_annuities)
   expect_null(nur_schaden$active_annuities)

   expect_error(bootstrap_claims(list(), seed = 1L), "data.frame")
   ohne_spalte <- cd
   ohne_spalte$Cl_reserve <- NULL
   expect_error(bootstrap_claims(ohne_spalte, seed = 1L), "fehlt")
   expect_error(bootstrap_claims(cd[0, , drop = FALSE], seed = 1L), "leer")
   expect_error(bootstrap_claims(cd, pool = list(), seed = 1L),
                "pool_of_annuities")
   expect_error(bootstrap_claims(cd, active_annuities = data.frame(x = 1),
                                 seed = 1L), "Claim_id")
   expect_error(bootstrap_claims(cd, seed = NA_real_), "seed")
   expect_error(bootstrap_claims(cd, seed = 1L, unit = "year"), "unit")
})

test_that("M1b: bootstrap_claims() resampelt Kalenderjahreskohorten", {
   cd <- data.frame(
      Claim_id = c("A", "A", "B", "C", "D", "D"),
      Origin_year = c(2000L, 2000L, 2000L, 2001L, 2002L, 2002L),
      Calendar_year = c(2000L, 2001L, 2000L, 2001L, 2002L, 2003L),
      Cl_payment_cal = c(10, 5, 20, 30, 40, 8),
      Cl_reserve = c(1, 0, 2, 3, 4, 0),
      An_payment_cal = c(0, 0, 0, 0, 0, 0),
      An_reserve = c(0, 0, 0, 0, 0, 0),
      stringsAsFactors = FALSE
   )
   pool <- data.frame(
      Claim_id = c("A", "A", "B", "D"),
      Annuity_id = c("1", "2", "1", "1"),
      Entering_year = c(2000L, 2001L, 2000L, 2002L),
      stringsAsFactors = FALSE
   )
   active <- data.frame(
      Claim_id = c("C", "D"),
      Annuity_id = c("1", "1"),
      stringsAsFactors = FALSE
   )
   erwartet <- list("2000" = c("A", "B"), "2001" = "C",
                    "2002" = c("D"))

   set.seed(999)
   vorher <- .Random.seed
   r <- bootstrap_claims(cd, pool, active, seed = 1L,
                         unit = "calendar_year")
   expect_equal(.Random.seed, vorher)
   expect_equal(r$unit, "calendar_year")
   expect_equal(r$n_units, 3L)
   expect_equal(nrow(r$units), 3L)
   expect_equal(r$units$draw, 1:3)
   expect_true(all(r$units$source_unit %in% c(2000L, 2001L, 2002L)))
   expect_equal(
      unname(r$units$n_claims),
      unname(vapply(as.character(r$units$source_unit), function(j) {
         length(erwartet[[j]])
      }, integer(1L)))
   )
   expect_equal(r$n_claims, sum(r$units$n_claims))
   expect_equal(nrow(r$claim_ids), r$n_claims)
   expect_equal(r$n_distinct_source_units,
                length(unique(r$units$source_unit)))

   # Jede Ziehung enthaelt alle Schaden einer Anfalljahreskohorte, ohne
   # einzelne Schaden einer Kohorte auszuwaehlen.
   for (j in seq_len(r$n_units)) {
      zeilen <- r$claim_ids[r$claim_ids$draw == j, , drop = FALSE]
      jahr <- as.character(r$units$source_unit[r$units$draw == j])
      expect_setequal(zeilen$source_claim_id, erwartet[[jahr]])
      expect_true(all(zeilen$source_unit == as.integer(jahr)))
      expect_equal(nrow(zeilen), length(erwartet[[jahr]]))
   }

   # Auch bei Kalenderjahr-Ziehung bleibt die mehrjaehrige Schadenhistorie
   # zusammen; nur die Claim_id wird neu vergeben.
   for (j in seq_len(nrow(r$claim_ids))) {
      src <- r$claim_ids$source_claim_id[j]
      nid <- r$claim_ids$claim_id[j]
      got <- r$claims_data[r$claims_data$Claim_id == nid, , drop = FALSE]
      erwartet_rows <- cd[cd$Claim_id == src, , drop = FALSE]
      erwartet_rows$Claim_id <- nid
      rownames(got) <- rownames(erwartet_rows) <- NULL
      expect_equal(got, erwartet_rows)
   }
   expect_equal(length(unique(r$claims_data$Claim_id)), r$n_claims)
   expect_equal(anyDuplicated(r$claims_data[, c("Claim_id", "Calendar_year")]),
                0L)
   expect_true(all(r$pool_of_annuities$Claim_id %in% r$claim_ids$claim_id))
   expect_true(all(r$active_annuities$Claim_id %in% r$claim_ids$claim_id))
   for (j in seq_len(nrow(r$claim_ids))) {
      nid <- r$claim_ids$claim_id[j]
      src <- r$claim_ids$source_claim_id[j]
      expect_equal(sum(r$pool_of_annuities$Claim_id == nid),
                   sum(pool$Claim_id == src))
      expect_equal(sum(r$active_annuities$Claim_id == nid),
                   sum(active$Claim_id == src))
   }

   r2 <- bootstrap_claims(cd, pool, active, seed = 1L,
                          unit = "calendar_year")
   expect_equal(r, r2)

   expect_error(bootstrap_claims(cd, seed = 1L, unit = NA_character_),
                "unit")
   doppelt <- cd
   doppelt$Origin_year[2] <- 2001L
   expect_error(bootstrap_claims(doppelt, seed = 1L,
                                 unit = "calendar_year"), "Origin_year")
   ohne_origin <- cd
   ohne_origin$Origin_year[1] <- NA_integer_
   expect_error(bootstrap_claims(ohne_origin, seed = 1L,
                                 unit = "calendar_year"), "ganzzahlig")
   ungerade <- cd
   ungerade$Origin_year[4] <- 2001.5
   expect_error(bootstrap_claims(ungerade, seed = 1L,
                                 unit = "calendar_year"), "ganzzahlig")
})

test_that("M1b: sicr_bootstrap() baut Pools/Anzahlen neu und koppelt Seeds", {
   base <- baue_m1b_base()
   set.seed(999)
   vorher <- .Random.seed
   b <- sicr_bootstrap(base, n_boot = 2L, n = 1L, seed = 77L,
                       process_seed = 77L)
   expect_equal(.Random.seed, vorher)

   expect_true(all(c("replicates", "realisations", "parameter_summary",
                     "n_boot", "n", "seed", "process_seed",
                     "draw_seed_range", "process_seed_range", "level",
                     "unit", "elapsed_seconds") %in% names(b)))
   expect_equal(b$unit, "claim")
   expect_equal(b$n_boot, 2L)
   expect_equal(b$n, 1L)
   expect_equal(b$draw_seed_range, c(77L, 78L))
   expect_equal(b$process_seed_range, c(77L, 77L))
   rep <- b$replicates
   expect_equal(nrow(rep), 2L)
   expect_equal(rep$replicate, 1:2)
   expect_equal(rep$draw_seed, c(77L, 78L))
   expect_true(all(rep$n_known_claims > 0L))
   expect_true(all(rep$n_ibnr_claims >= 0L))
   expect_true(all(rep$n_pretail_rows > 0L))
   expect_true(all(rep$n_tail_rows > 0L))
   expect_true(all(is.finite(rep$gross_mean)))
   expect_true(all(rep$gross_tvar >= rep$gross_var))
   expect_equal(rep$net_mean, rep$gross_mean - rep$ceded_mean)

   expect_equal(nrow(b$realisations), 2L)
   expect_equal(b$realisations$replicate, c(1L, 2L))
   expect_equal(b$realisations$draw_seed, c(77L, 78L))
   expect_equal(b$realisations$net,
                b$realisations$gross - b$realisations$ceded)
   expect_equal(b$realisations$gross[1], rep$gross_mean[1])
   expect_equal(b$realisations$gross[2], rep$gross_mean[2])

   ps <- b$parameter_summary
   expect_true(all(ps$component == "parameter_bootstrap"))
   expect_true(all(c("gross_mean", "gross_var", "gross_tvar",
                     "n_known_claims", "n_ibnr_claims") %in% ps$metric))
   expect_true(all(ps$min <= ps$median & ps$median <= ps$max))
   expect_true(all(ps$sd >= 0, na.rm = TRUE))

   # Gleiche Argumente reproduzieren, anderer Prozessseed aendert nur die
   # Prozessrealisation, nicht die gezogenen Pools/Anzahlen
   b2 <- sicr_bootstrap(base, n_boot = 2L, n = 1L, seed = 77L,
                        process_seed = 77L)
   expect_equal(b$replicates, b2$replicates)
   expect_equal(b$realisations, b2$realisations)
   b3 <- sicr_bootstrap(base, n_boot = 2L, n = 1L, seed = 77L,
                        process_seed = 999L)
   expect_equal(b$replicates$n_known_claims, b3$replicates$n_known_claims)
   expect_equal(b$replicates$n_pretail_rows, b3$replicates$n_pretail_rows)
   expect_false(isTRUE(all.equal(b$realisations$gross,
                                 b3$realisations$gross)))

   # Anderer Ziehungsseed aendert die neu geschaetzten Pools und Anzahlen
   b4 <- sicr_bootstrap(base, n_boot = 1L, n = 1L, seed = 78L,
                        process_seed = 77L)
   expect_false(identical(b4$replicates$n_pretail_rows,
                          b$replicates$n_pretail_rows) &&
                   identical(b4$replicates$n_ibnr_claims,
                             b$replicates$n_ibnr_claims))

   expect_error(sicr_bootstrap(list(), n_boot = 1L), "claims_data")
   expect_error(sicr_bootstrap(base, n_boot = 0L), "mindestens")
   expect_error(sicr_bootstrap(base, n = 0L), "mindestens")
   expect_error(sicr_bootstrap(base, n_boot = 1L, seed = NA_real_), "seed")
   expect_error(sicr_bootstrap(base, n_boot = 1L, level = 1), "Bereich")
   expect_error(sicr_bootstrap(base, n_boot = 1L, progress = NA), "progress")
   expect_error(sicr_bootstrap(base, n_boot = 1L, unit = "year"), "unit")

   # Auch die Kalenderjahr-Einheit laeuft durch die volle Bootstrap-Huelle.
   b_cal <- sicr_bootstrap(base, n_boot = 1L, n = 1L, seed = 77L,
                           process_seed = 77L, unit = "calendar_year")
   boot_cal <- bootstrap_claims(base$claims_data, base$pool_of_annuities,
                                base$active_annuities, seed = 77L,
                                unit = "calendar_year")
   expect_equal(b_cal$unit, "calendar_year")
   expect_equal(nrow(b_cal$replicates), 1L)
   expect_equal(b_cal$replicates$n_distinct_source_claims,
                boot_cal$n_distinct_source_claims)
   expect_true(is.finite(b_cal$replicates$gross_mean))
})

test_that("M1b: sicr_uncertainty_report() weist Komponenten getrennt aus", {
   base <- baue_m1b_base()
   set.seed(999)
   vorher <- .Random.seed
   rep <- sicr_uncertainty_report(
      base,
      n = 1L,
      n_boot = 2L,
      n_scenario = 1L,
      seed = 42L,
      process_seed = 42L,
      scenario_seed = 42L,
      scenarios = list(G_low = list(threshold = 320000))
   )
   expect_equal(.Random.seed, vorher)

   expect_true(all(c("process", "process_realisations",
                     "parameter_bootstrap", "parameter_summary",
                     "parameter_realisations", "scenario_ensemble",
                     "scenario_tornado", "metadata", "elapsed_seconds",
                     "elapsed_components") %in% names(rep)))
   expect_false(any(c("total", "combined") %in% names(rep)))
   expect_true(isTRUE(rep$metadata$components_separate))
   expect_match(rep$metadata$note, "getrennt")
   expect_equal(rep$metadata$n, 1L)
   expect_equal(rep$metadata$n_boot, 2L)
   expect_equal(rep$metadata$n_scenario, 1L)
   expect_equal(rep$metadata$unit, "claim")

   proc <- rep$process
   expect_true(all(proc$component == "process_fixed_parameters"))
   expect_equal(sort(unique(proc$view)), c("ceded", "gross", "net"))
   expect_true(all(is.finite(proc$value)))
   expect_equal(nrow(rep$process_realisations), 1L)

   expect_equal(nrow(rep$parameter_bootstrap), 2L)
   expect_equal(rep$parameter_bootstrap$replicate, 1:2)
   expect_equal(nrow(rep$parameter_realisations), 2L)
   expect_equal(rep$parameter_realisations$replicate, c(1L, 2L))
   expect_true(all(rep$parameter_summary$component == "parameter_bootstrap"))

   scen <- rep$scenario_ensemble
   expect_equal(scen$scenario, c("baseline", "G_low"))
   expect_equal(rep$scenario_tornado$scenario, "G_low")
   expect_equal(attr(scen, "seed_range"), c(42L, 42L))
   # Der Baseline-Lauf des Szenario-Ensembles ist mit dem Prozesslauf
   # gekoppelt (gleicher Seed, feste Pools) und liefert denselben Mittelwert.
   gross_mean <- proc$value[proc$view == "gross" & proc$measure == "mean"]
   expect_equal(scen$gross_mean[scen$scenario == "baseline"], gross_mean)
   expect_equal(rep$elapsed_components[["process"]] >= 0, TRUE)
   expect_equal(rep$elapsed_components[["parameter_bootstrap"]] >= 0, TRUE)
   expect_equal(rep$elapsed_components[["scenario_ensemble"]] >= 0, TRUE)

   expect_error(sicr_uncertainty_report(base, n = 0L), "mindestens")
   expect_error(sicr_uncertainty_report(base, n_boot = 0L), "mindestens")
   expect_error(sicr_uncertainty_report(base, n_scenario = 0L),
                "mindestens")
   expect_error(sicr_uncertainty_report(base, level = 0), "Bereich")
   expect_error(sicr_uncertainty_report(base, n = 1L, n_boot = 1L,
                                        n_scenario = 1L, unit = "year"),
                "unit")

   # unit wird auch im vollstaendigen Bericht bis in den Bootstrap durchgereicht.
   rep_cal <- sicr_uncertainty_report(
      base,
      n = 1L,
      n_boot = 1L,
      n_scenario = 1L,
      seed = 42L,
      process_seed = 42L,
      scenario_seed = 42L,
      scenarios = list(G_low = list(threshold = 320000)),
      unit = "calendar_year"
   )
   expect_equal(rep_cal$metadata$unit, "calendar_year")
   boot_cal <- bootstrap_claims(base$claims_data, base$pool_of_annuities,
                                base$active_annuities, seed = 42L,
                                unit = "calendar_year")
   expect_equal(rep_cal$parameter_bootstrap$n_distinct_source_claims,
                boot_cal$n_distinct_source_claims)
})
