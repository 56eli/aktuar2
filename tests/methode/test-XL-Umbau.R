library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Geschwindigkeit.R"))
source(file.path(root, "methode", "Simulation.R"))

xl_common_args <- function(base) {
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

test_that("XL-Umbau: prepare_state und interner Pfad sind bitgleich inklusive Dimnames", {
   opt_xl <- .sicr_kern_make_xl_cashflow(sicr::xl_cashflow,
                                         asNamespace("sicr"))
   set.seed(20261218)
   szenarien <- list(
      list(n = 1L, h = 1L, f = 3L, hr = NULL, hc = "h1",
           fr = NULL, fc = c("f1", "f2", "f3")),
      list(n = 1L, h = 2L, f = 1L, hr = "r1",
           hc = c("h1", "h2"), fr = NULL, fc = NULL),
      list(n = 2L, h = 1L, f = 1L, hr = NULL, hc = NULL,
           fr = NULL, fc = NULL),
      list(n = 3L, h = 2L, f = 3L, hr = paste0("r", 1:3),
           hc = c("h1", "h2"), fr = NULL,
           fc = c("f1", "f2", "f3")),
      list(n = 3L, h = 2L, f = 3L, hr = NULL, hc = NULL,
           fr = NULL, fc = NULL),
      list(n = 2L, h = 2L, f = 2L, hr = NULL, hc = NULL,
           fr = NULL, fc = c("f1", "f2"))
   )
   for (s in szenarien) {
      hist <- matrix(sample(c(-100, 0, 100, 1000), s$n * s$h, TRUE),
                     s$n, s$h)
      fut <- matrix(sample(c(-50, 0, 1, 500, 1e5), s$n * s$f, TRUE),
                    s$n, s$f)
      if (!is.null(s$hr)) rownames(hist) <- s$hr
      if (!is.null(s$hc)) colnames(hist) <- s$hc
      if (!is.null(s$fr)) rownames(fut) <- s$fr
      if (!is.null(s$fc)) colnames(fut) <- s$fc
      claims <- data.frame(
         Claim_id = paste0("c", seq_len(s$n)),
         Origin_year = rep(2020L, s$n)
      )
      reins <- data.frame(
         Origin_year = 2020L, Priority = 50, Limit = 1e5,
         Quota_share = 0.2
      )
      idx <- matrix(runif(s$n * (s$h + s$f), 0.5, 2), s$n, s$h + s$f)
      state <- .xl_prepare_state(hist, claims, reins, idx,
                                 need_history = TRUE)
      expect_false(is.null(state))
      state_future <- .xl_prepare_state(hist, claims, reins, idx,
                                        need_history = FALSE)
      expect_false(is.null(state_future))
      for (out in c("future", "history", "total")) {
         ref <- suppressWarnings(sicr::xl_cashflow(
            future_payments = fut, claims_list = claims,
            history = hist, reinsurance = reins,
            xl_indices_per_claim = idx, output = out
         ))
         expect_identical(
            suppressWarnings(opt_xl(
               future_payments = fut, claims_list = claims,
               history = hist, reinsurance = reins,
               xl_indices_per_claim = idx, output = out
            )),
            ref
         )
         expect_identical(
            suppressWarnings(.xl_cashflow_internal(
               future_payments = fut, claims_list = claims,
               history = hist, reinsurance = reins,
               xl_indices_per_claim = idx, output = out,
               xl_state = state
            )),
            ref
         )
      }
      expect_identical(
         suppressWarnings(.xl_cashflow_internal(
            future_payments = fut, claims_list = claims, history = hist,
            reinsurance = reins, xl_indices_per_claim = idx,
            output = "future", xl_state = state_future
         )),
         suppressWarnings(sicr::xl_cashflow(
            future_payments = fut, claims_list = claims, history = hist,
            reinsurance = reins, xl_indices_per_claim = idx,
            output = "future"
         ))
      )
   }

   # Nullzahlungen, eine aktive Zeile und trailing-zero-Zukunftsspalten
   hist <- matrix(round(rnorm(9L) * 100), nrow = 3L)
   fut <- matrix(0, nrow = 3L, ncol = 250L)
   claims <- data.frame(
      Claim_id = paste0("c", 1:3),
      Origin_year = c(2020L, 2021L, 2022L)
   )
   reins <- data.frame(
      Origin_year = 2020:2022, Priority = c(0, 100, 1000),
      Limit = c(1e5, 1e9, 0), Quota_share = c(0.1, 0.2, 0.3)
   )
   idx <- matrix(runif(3L * 253L, 0.5, 2), nrow = 3L)
   for (fall in 1:3) {
      if (fall == 2L) fut[2L, 1L] <- 42
      if (fall == 3L) fut[3L, 250L] <- -7
      for (out in c("future", "history", "total")) {
         expect_identical(
            suppressWarnings(opt_xl(
               future_payments = fut, claims_list = claims,
               history = hist, reinsurance = reins,
               xl_indices_per_claim = idx, output = out
            )),
            suppressWarnings(sicr::xl_cashflow(
               future_payments = fut, claims_list = claims,
               history = hist, reinsurance = reins,
               xl_indices_per_claim = idx, output = out
            ))
         )
      }
   }

   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      case <- sicr_scenario_build(base)
      gemeinsam <- xl_common_args(base)
      r <- do.call(sicr::sicr, c(gemeinsam, list(
         n = 1L, seed = 20261217L, detailed_export = TRUE
      )))
      n <- nrow(case$large_claims_list)
      fut <- matrix(r[1:n, , 1], nrow = n)
      hist <- rbind(case$history)
      idx <- get("generate_xl_indices_per_claim",
                 envir = asNamespace("sicr"))(
         claims_list = case$large_claims_list,
         reinsurance = base$reinsurance, indices = case$indices,
         first_orig_year = base$first_orig_year,
         last_orig_year = base$last_orig_year
      )
      state <- .xl_prepare_state(hist, case$large_claims_list,
                                 base$reinsurance, idx,
                                 need_history = FALSE)
      expect_false(is.null(state), info = datensatz)
      for (out in c("future", "history", "total")) {
         ref <- sicr::xl_cashflow(
            future_payments = fut,
            claims_list = case$large_claims_list,
            history = hist, reinsurance = base$reinsurance,
            xl_indices_per_claim = idx, output = out
         )
         expect_identical(
            opt_xl(
               future_payments = fut,
               claims_list = case$large_claims_list,
               history = hist, reinsurance = base$reinsurance,
               xl_indices_per_claim = idx, output = out
            ),
            ref,
            info = paste(datensatz, out)
         )
         expect_identical(
            .xl_cashflow_internal(
               future_payments = fut,
               claims_list = case$large_claims_list,
               history = hist, reinsurance = base$reinsurance,
               xl_indices_per_claim = idx, output = out,
               xl_state = state
            ),
            ref,
            info = paste(datensatz, out, "state")
         )
      }
      expect_identical(
         opt_xl(
            future_payments = fut,
            claims_list = case$large_claims_list,
            history = hist, reinsurance = base$reinsurance,
            indices = case$indices, output = "future"
         ),
         sicr::xl_cashflow(
            future_payments = fut,
            claims_list = case$large_claims_list,
            history = hist, reinsurance = base$reinsurance,
            indices = case$indices, output = "future"
         ),
         info = paste(datensatz, "indices")
      )
   }
})

test_that("XL-Umbau: sicr_batch teilt den XL-Zustand einmal und bleibt bitgleich", {
   fun <- .sicr_batch_function(sicr::sicr)
   norm <- function(x) {
      gsub("[[:space:]]", "", paste(deparse(x), collapse = ""))
   }
   txt <- norm(body(fun))
   expect_true(grepl(
      ".sicr_kern_xl_state<-.xl_prepare_state(history,large_claims_list,reinsurance,xl_indices_per_claim,need_history=FALSE)",
      txt, fixed = TRUE
   ))
   expect_length(gregexpr(".xl_prepare_state(", txt, fixed = TRUE)[[1L]], 1L)
   expect_true(grepl(
      "xl_cashflow(future_payments=known_claims_gross,claims_list=large_claims_list,history=history,reinsurance=reinsurance,xl_indices_per_claim=xl_indices_per_claim,output=\"future\",.xl_state=.sicr_kern_xl_state)",
      txt, fixed = TRUE
   ))

   gemeinsam <- xl_common_args(sicr_benchmark_base("minimal"))
   seeds <- c(7101L, 7102L)
   set.seed(20261218)
   batched <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds)))
   rng_batch <- .Random.seed
   set.seed(20261218)
   direkt <- lapply(seeds, function(s) {
      do.call(sicr::sicr, c(gemeinsam, list(n = 1L, seed = s)))
   })
   rng_direkt <- .Random.seed
   expect_identical(batched, direkt)
   expect_identical(rng_batch, rng_direkt)
})

test_that("XL-Umbau: Referenz-Fallback, Hooks und Sonderwerte bleiben bitgleich", {
   hist <- matrix(round(rnorm(6L) * 100), nrow = 2L)
   colnames(hist) <- c("2020", "2021", "2022")
   fut <- matrix(round(rnorm(8L) * 100), nrow = 2L)
   claims <- data.frame(
      Claim_id = c("a", "b"), Origin_year = c(2020L, 2020L)
   )
   reins <- data.frame(
      Origin_year = 2020L, Priority = 100, Limit = 1e9,
      Quota_share = 0.1
   )
   idx <- matrix(runif(2L * 7L, 0.5, 2), nrow = 2L)

   # ungueltiges output warnet und liefert wie das Paket die Gesamtmatrix
   expect_warning(
      neu_foo <- .sicr_kern_make_xl_cashflow(
         sicr::xl_cashflow, asNamespace("sicr")
      )(fut, claims, hist, reins, xl_indices_per_claim = idx,
        output = "foo"),
      "not valid"
   )
   ref_foo <- suppressWarnings(sicr::xl_cashflow(
      fut, claims, hist, reins, xl_indices_per_claim = idx,
      output = "foo"
   ))
   expect_identical(neu_foo, ref_foo)

   for (wert in list(NA_real_, NaN, Inf, -Inf)) {
      hist_s <- hist
      fut_s <- fut
      hist_s[1L, 2L] <- wert
      fut_s[2L, 1L] <- wert
      fut_only <- fut
      fut_only[2L, 1L] <- wert
      for (out in c("future", "history", "total")) {
         expect_identical(
            suppressWarnings(sicr::xl_cashflow(
               fut_s, claims, hist_s, reins,
               xl_indices_per_claim = idx, output = out
            )),
            suppressWarnings(.sicr_kern_make_xl_cashflow(
               sicr::xl_cashflow, asNamespace("sicr")
            )(fut_s, claims, hist_s, reins,
              xl_indices_per_claim = idx, output = out))
         )
         expect_identical(
            suppressWarnings(sicr::xl_cashflow(
               fut_only, claims, hist, reins,
               xl_indices_per_claim = idx, output = out
            )),
            suppressWarnings(.sicr_kern_make_xl_cashflow(
               sicr::xl_cashflow, asNamespace("sicr")
            )(fut_only, claims, hist, reins,
              xl_indices_per_claim = idx, output = out))
         )
      }
   }

   # nicht-positive/ungueltige Indizes bleiben beim Paketverhalten
   for (ival in list(0, -1, NA_real_, Inf)) {
      idx_s <- idx
      idx_s[2L, 3L] <- ival
      ref <- tryCatch(
         suppressWarnings(sicr::xl_cashflow(
            fut, claims, hist, reins, xl_indices_per_claim = idx_s,
            output = "future"
         )),
         error = function(e) conditionMessage(e)
      )
      neu <- tryCatch(
         suppressWarnings(.sicr_kern_make_xl_cashflow(
            sicr::xl_cashflow, asNamespace("sicr")
         )(fut, claims, hist, reins, xl_indices_per_claim = idx_s,
           output = "future")),
         error = function(e) conditionMessage(e)
      )
      expect_identical(neu, ref)
   }

   # .xl_prepare_state verweigert Randfaelle (Referenz-Fallback)
   expect_null(.xl_prepare_state(as.data.frame(hist), claims, reins, idx))
   hist_na <- hist
   hist_na[1L, 1L] <- NA_real_
   expect_null(.xl_prepare_state(hist_na, claims, reins, idx))
   idx_zero <- idx
   idx_zero[1L, 1L] <- 0
   expect_null(.xl_prepare_state(hist, claims, reins, idx_zero))
   claims_alt <- data.frame(
      Claim_id = c("a", "b"), Origin_year = c(2020L, 1999L)
   )
   expect_null(.xl_prepare_state(hist, claims_alt, reins, idx))

   # Custom-Hooks werden in der bisherigen Reihenfolge aufgerufen
   inc_calls <- 0L
   cum_calls <- 0L
   pkg_inc <- get("inc2cum", envir = asNamespace("sicr"))
   pkg_cum <- get("cum2inc", envir = asNamespace("sicr"))
   hook_parent <- new.env(parent = asNamespace("sicr"))
   hook_parent$inc2cum <- function(x) {
      inc_calls <<- inc_calls + 1L
      pkg_inc(x)
   }
   hook_parent$cum2inc <- function(x) {
      cum_calls <<- cum_calls + 1L
      pkg_cum(x)
   }
   hook_xl <- .sicr_kern_make_xl_cashflow(sicr::xl_cashflow, hook_parent)
   hook_res <- hook_xl(fut, claims, hist, reins,
                       xl_indices_per_claim = idx, output = "total")
   ref_hook <- sicr::xl_cashflow(fut, claims, hist, reins,
                                 xl_indices_per_claim = idx,
                                 output = "total")
   expect_identical(hook_res, ref_hook)
   expect_equal(inc_calls, 2L)
   expect_equal(cum_calls, 1L)

   # unpassender geteilter Zustand wird nicht verwendet
   reins_offen <- data.frame(
      Origin_year = 2020L, Priority = 100, Limit = 1e9,
      Quota_share = 0
   )
   hist_m <- matrix(1000, nrow = 2L, ncol = 3L)
   colnames(hist_m) <- colnames(hist)
   state <- .xl_prepare_state(hist_m, claims, reins_offen, idx,
                              need_history = FALSE)
   hist_anderes <- hist_m
   hist_anderes[1L, 1L] <- 5000
   fut_anderes <- fut
   fut_anderes[1L, 1L] <- 1e5
   erwartet <- sicr::xl_cashflow(
      fut_anderes, claims, hist_anderes, reins_offen,
      xl_indices_per_claim = idx, output = "future"
   )
   erhalten <- .xl_cashflow_internal(
      fut_anderes, claims, hist_anderes, reins_offen, idx, "future",
      xl_state = state
   )
   expect_identical(erhalten, erwartet)
})
