library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M5.R"))
source(file.path(root, "methode", "Validierung.R"))
source(file.path(root, "methode", "Geschwindigkeit.R"))

memo_batch_args <- function(base) {
   case <- sicr_scenario_build(base)
   list(
      large_claims_list = case$large_claims_list,
      first_orig_year = base$first_orig_year,
      last_orig_year = base$last_orig_year,
      pools = case$pools,
      indices = case$indices,
      history = case$history,
      exposure = base$exposure,
      years_for_ibnr_pools = base$years_for_ibnr_pools,
      active_annuities = base$active_annuities,
      age_shift = base$age_shift,
      mortality = base$mortality,
      reinsurance = base$reinsurance,
      progress = FALSE,
      summary = FALSE
   )
}

test_that("Memo: Case-Cache-Schluessel sind unkomprimierte serialize()-Bytes", {
   x <- list(
      claims = data.frame(
         Claim_id = c("A", "B"), Cl_payment_cal = c(10.5, NA_real_),
         stringsAsFactors = FALSE
      ),
      indices = c(0.01, -0.02, 0.03)
   )
   key <- .m2_case_key(x)
   expect_type(key, "raw")
   expect_identical(key, serialize(x, connection = NULL, version = 2L))
   expect_identical(.m2_case_key(x), key)
   x_mod <- x
   x_mod$claims$Cl_payment_cal[1L] <- 11
   expect_false(identical(.m2_case_key(x_mod), key))

   base <- sicr_benchmark_base("minimal")
   cc <- sicr_case_cache_new()
   erst <- sicr_scenario_build(base, cache = cc)
   zweit <- sicr_scenario_build(base, cache = cc)
   expect_identical(zweit, erst)
   stats <- sicr_case_cache_stats(cc)
   expect_equal(stats[["prep_hits"]], 1L)
   expect_equal(stats[["pools_hits"]], 1L)
   expect_equal(stats[["prep_entries"]], 1L)
   expect_equal(stats[["pools_entries"]], 1L)
})

test_that("Memo: Validierung memoisiert Erfolge und laesst Fehler unveraendert", {
   base <- sicr_benchmark_base("minimal")
   .sicr_memo_reset()
   v1 <- sicr_validate(base)
   v2 <- sicr_validate(base)
   expect_identical(v2, v1)
   expect_true(v1$valid)
   st <- .sicr_memo_stats("validate_base")
   expect_equal(unname(st[c("hits", "misses", "entries")]),
                c(1L, 1L, 1L))

   v3 <- sicr_validate(base, report = list())
   expect_equal(.sicr_memo_stats("validate_base")[["hits"]], 2L)
   expect_identical(v3$checks[seq_len(nrow(v1$checks)), , drop = FALSE],
                    v1$checks)

   bad <- base
   bad$threshold <- -1
   .sicr_memo_reset("validate_base")
   vb1 <- sicr_validate(bad)
   vb2 <- sicr_validate(bad)
   expect_identical(vb1, vb2)
   expect_false(vb1$valid)
   st_bad <- .sicr_memo_stats("validate_base")
   expect_equal(unname(st_bad[c("hits", "misses", "entries")]),
                c(0L, 2L, 0L))

   gut2 <- base
   gut2$threshold <- 320000
   .sicr_memo_reset("validate_base")
   vg <- sicr_validate(gut2)
   expect_true(vg$valid)
   expect_false(identical(vg$checks, v1$checks))
   st_neu <- .sicr_memo_stats("validate_base")
   expect_equal(unname(st_neu[c("hits", "misses", "entries")]),
                c(0L, 1L, 1L))

   # Einzelpruefung: Erfolg wird gespeichert, ungueltige Eingabe liefert
   # weiterhin dieselbe Ausgabe wie sicr::claims_data_ok() und wird nicht
   # gespeichert.
   .sicr_memo_reset("claims_data_ok")
   expect_true(sicr_memo_claims_data_ok(base$claims_data,
                                        base$last_orig_year))
   expect_true(sicr_memo_claims_data_ok(base$claims_data,
                                        base$last_orig_year))
   st_ok <- .sicr_memo_stats("claims_data_ok")
   expect_equal(unname(st_ok[c("hits", "misses", "entries")]),
                c(1L, 1L, 1L))

   falsch <- rbind(base$claims_data, base$claims_data[1L, , drop = FALSE])
   aus_pkg <- capture.output(r_pkg <- sicr::claims_data_ok(
      falsch, base$last_orig_year
   ))
   aus1 <- capture.output(r1 <- sicr_memo_claims_data_ok(
      falsch, base$last_orig_year
   ))
   aus2 <- capture.output(r2 <- sicr_memo_claims_data_ok(
      falsch, base$last_orig_year
   ))
   expect_identical(aus1, aus_pkg)
   expect_identical(aus2, aus_pkg)
   expect_identical(r1, r_pkg)
   expect_identical(r2, r_pkg)
   expect_false(r1)
   st_bad_cd <- .sicr_memo_stats("claims_data_ok")
   expect_equal(unname(st_bad_cd[c("hits", "misses", "entries")]),
                c(1L, 3L, 1L))
})

test_that("Memo: prepare_data entspricht sicr::prepare_data und memoisiert Pruefungen", {
   base <- sicr_benchmark_base("minimal")
   indices <- sicr::add_transition_factor(
      sicr::expand_historic_indices(
         base$historic_indices,
         first_orig_year = base$first_orig_year,
         last_orig_year = base$last_orig_year,
         index_gross_future = base$index_gross_future,
         index_re_future = base$index_re_future
      ),
      index_year = base$index_year
   )
   .sicr_memo_reset("claims_data_ok")
   d1 <- sicr_prepare_data(
      base$claims_data, indices, base$threshold, base$first_orig_year,
      base$last_orig_year, base$expected_year_of_growing_large,
      base$reserve_classes, base$pool_of_annuities
   )
   d2 <- sicr_prepare_data(
      base$claims_data, indices, base$threshold, base$first_orig_year,
      base$last_orig_year, base$expected_year_of_growing_large,
      base$reserve_classes, base$pool_of_annuities
   )
   d_pkg <- sicr::prepare_data(
      base$claims_data, indices, base$threshold, base$first_orig_year,
      base$last_orig_year, base$expected_year_of_growing_large,
      base$reserve_classes, base$pool_of_annuities
   )
   expect_identical(d1, d_pkg)
   expect_identical(d2, d_pkg)
   st <- .sicr_memo_stats("claims_data_ok")
   expect_equal(st[["hits"]], 1L)
   expect_equal(st[["misses"]], 1L)

   bad <- base$claims_data
   bad <- rbind(bad, bad[1L, , drop = FALSE])
   aus1 <- capture.output(e1 <- tryCatch(
      sicr_prepare_data(bad, indices, base$threshold, base$first_orig_year,
                        base$last_orig_year,
                        base$expected_year_of_growing_large,
                        base$reserve_classes, base$pool_of_annuities),
      error = function(e) conditionMessage(e)
   ))
   aus2 <- capture.output(e2 <- tryCatch(
      sicr::prepare_data(bad, indices, base$threshold, base$first_orig_year,
                         base$last_orig_year,
                         base$expected_year_of_growing_large,
                         base$reserve_classes, base$pool_of_annuities),
      error = function(e) conditionMessage(e)
   ))
   expect_identical(aus1, aus2)
   expect_identical(e1, e2)
})

test_that("Memo: Setup-Helfer speichern nur warnungsfreie exakte Eingaben", {
   base <- sicr_benchmark_base("minimal")
   case <- sicr_scenario_build(base)
   .sicr_memo_reset()

   p1 <- sicr_prepare_ibnr(
      case$large_claims_list, base$first_orig_year, base$last_orig_year,
      base$exposure, base$years_for_ibnr_pools
   )
   p2 <- sicr_prepare_ibnr(
      case$large_claims_list, base$first_orig_year, base$last_orig_year,
      base$exposure, base$years_for_ibnr_pools
   )
   p_pkg <- sicr::prepare_ibnr(
      case$large_claims_list, base$first_orig_year, base$last_orig_year,
      base$exposure, base$years_for_ibnr_pools
   )
   expect_identical(p1, p_pkg)
   expect_identical(p2, p_pkg)
   st <- .sicr_memo_stats("prepare_ibnr")
   expect_equal(unname(st[c("hits", "misses", "entries")]),
                c(1L, 1L, 1L))
   p3 <- sicr_prepare_ibnr(
      case$large_claims_list, base$first_orig_year, base$last_orig_year,
      base$exposure, 2015:2023
   )
   expect_identical(
      p3,
      sicr::prepare_ibnr(case$large_claims_list, base$first_orig_year,
                         base$last_orig_year, base$exposure, 2015:2023)
   )
   expect_equal(.sicr_memo_stats("prepare_ibnr")[["misses"]], 2L)
   err1 <- tryCatch(
      sicr_prepare_ibnr(NULL, NULL, base$last_orig_year, base$exposure,
                        base$years_for_ibnr_pools),
      error = function(e) conditionMessage(e)
   )
   err2 <- tryCatch(
      sicr_prepare_ibnr(NULL, NULL, base$last_orig_year, base$exposure,
                        base$years_for_ibnr_pools),
      error = function(e) conditionMessage(e)
   )
   err_pkg <- tryCatch(
      sicr::prepare_ibnr(NULL, NULL, base$last_orig_year, base$exposure,
                         base$years_for_ibnr_pools),
      error = function(e) conditionMessage(e)
   )
   expect_identical(err1, err_pkg)
   expect_identical(err2, err_pkg)
   expect_equal(.sicr_memo_stats("prepare_ibnr")[["entries"]], 2L)

   orig_p2m <- get("pools2matrix", envir = asNamespace("sicr"),
                   inherits = FALSE)
   m1 <- sicr_memo_pools2matrix(case$pools)
   m2 <- sicr_memo_pools2matrix(case$pools)
   expect_identical(m1, orig_p2m(case$pools))
   expect_identical(m2, orig_p2m(case$pools))
   st_m <- .sicr_memo_stats("pools2matrix")
   expect_equal(unname(st_m[c("hits", "misses", "entries")]),
                c(1L, 1L, 1L))
   pools2 <- case$pools
   pools2[[1L]][[1L]][[1L]]$Ind_cl_payment_cal[1L] <-
      pools2[[1L]][[1L]][[1L]]$Ind_cl_payment_cal[1L] + 1
   expect_identical(sicr_memo_pools2matrix(pools2), orig_p2m(pools2))
   expect_equal(.sicr_memo_stats("pools2matrix")[["misses"]], 2L)
   pe1 <- tryCatch(sicr_memo_pools2matrix(list()),
                   error = function(e) conditionMessage(e))
   pe2 <- tryCatch(sicr_memo_pools2matrix(list()),
                   error = function(e) conditionMessage(e))
   pe_pkg <- tryCatch(orig_p2m(list()),
                      error = function(e) conditionMessage(e))
   expect_identical(pe1, pe_pkg)
   expect_identical(pe2, pe_pkg)
   expect_equal(.sicr_memo_stats("pools2matrix")[["entries"]], 2L)

   a1 <- sicr_memo_generate_annuity_probabilities(
      base$active_annuities, base$mortality, base$age_shift
   )
   a2 <- sicr_memo_generate_annuity_probabilities(
      base$active_annuities, base$mortality, base$age_shift
   )
   a_pkg <- sicr::generate_annuity_probabilities(
      base$active_annuities, base$mortality, base$age_shift
   )
   expect_identical(a1, a_pkg)
   expect_identical(a2, a_pkg)
   st_a <- .sicr_memo_stats("generate_annuity_probabilities")
   expect_equal(unname(st_a[c("hits", "misses", "entries")]),
                c(1L, 1L, 1L))
   ann2 <- base$active_annuities
   ann2$Annual_payment[1L] <- ann2$Annual_payment[1L] + 1
   expect_identical(
      sicr_memo_generate_annuity_probabilities(ann2, base$mortality,
                                               base$age_shift),
      sicr::generate_annuity_probabilities(ann2, base$mortality,
                                           base$age_shift)
   )
   expect_equal(
      .sicr_memo_stats("generate_annuity_probabilities")[["misses"]], 2L
   )

   warn_ann <- base$pool_of_annuities
   min_m <- min(base$age_shift$Birth_year[base$age_shift$Gender == "m"])
   row_m <- which(warn_ann$Gender == "m")[1L]
   warn_ann$Birth_year[row_m] <- min_m - 1L
   w_pkg <- character(0)
   w1 <- character(0)
   w2 <- character(0)
   r_pkg <- withCallingHandlers(
      sicr::generate_annuity_probabilities(warn_ann, base$mortality,
                                           base$age_shift),
      warning = function(w) {
         w_pkg <<- c(w_pkg, conditionMessage(w))
         invokeRestart("muffleWarning")
      }
   )
   r1 <- withCallingHandlers(
      sicr_memo_generate_annuity_probabilities(warn_ann, base$mortality,
                                               base$age_shift),
      warning = function(w) {
         w1 <<- c(w1, conditionMessage(w))
         invokeRestart("muffleWarning")
      }
   )
   r2 <- withCallingHandlers(
      sicr_memo_generate_annuity_probabilities(warn_ann, base$mortality,
                                               base$age_shift),
      warning = function(w) {
         w2 <<- c(w2, conditionMessage(w))
         invokeRestart("muffleWarning")
      }
   )
   expect_identical(r1, r_pkg)
   expect_identical(r2, r_pkg)
   expect_gt(length(w_pkg), 0L)
   expect_identical(w1, w_pkg)
   expect_identical(w2, w_pkg)
   expect_equal(
      .sicr_memo_stats("generate_annuity_probabilities")[["entries"]], 2L
   )
})

test_that("Memo: sicr_batch nutzt die memoisierten Helfer und bleibt bitgleich", {
   base <- sicr_benchmark_base("minimal")
   gemeinsam <- memo_batch_args(base)
   .sicr_memo_reset()

   sims1 <- do.call(sicr_batch, c(gemeinsam,
                                  list(seeds = c(12345L, 12346L))))
   st1 <- list(
      pools2matrix = .sicr_memo_stats("pools2matrix"),
      generate_annuity_probabilities =
         .sicr_memo_stats("generate_annuity_probabilities"),
      prepare_ibnr = .sicr_memo_stats("prepare_ibnr")
   )
   expect_true(all(vapply(st1, function(s) s[["misses"]] > 0L,
                          logical(1L))))
   expect_true(all(vapply(st1, function(s) s[["hits"]] == 0L,
                          logical(1L))))
   sims2 <- do.call(sicr_batch, c(gemeinsam,
                                  list(seeds = c(12345L, 12346L))))
   expect_identical(sims2, sims1)
   for (scope in names(st1)) {
      st2 <- .sicr_memo_stats(scope)
      expect_true(st2[["hits"]] > st1[[scope]][["hits"]], info = scope)
      expect_equal(st2[["misses"]], st1[[scope]][["misses"]], info = scope)
   }

   direkt <- lapply(c(12345L, 12346L), function(s) {
      do.call(sicr::sicr, c(gemeinsam, list(n = 1L, seed = s)))
   })
   expect_identical(sims1, direkt)

   custom <- new.env(parent = asNamespace("sicr"))
   custom$pools2matrix <- function(pools) list(pools)
   custom$active_annuities_ok <- function(...) TRUE
   kern <- .sicr_kern_env(custom)
   expect_identical(get("pools2matrix", envir = kern, inherits = TRUE),
                    custom$pools2matrix)
   expect_identical(get("active_annuities_ok", envir = kern, inherits = TRUE),
                    custom$active_annuities_ok)
})
