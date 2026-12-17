library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Geschwindigkeit.R"))
source(file.path(root, "methode", "Simulation.R"))

kern_common_args <- function(base) {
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

test_that("Kernschleifen: Lookup-Tabellen entsprechen get_matrix_info()", {
   orig_gmi <- get("get_matrix_info", envir = asNamespace("sicr"))
   pools2matrix <- get("pools2matrix", envir = asNamespace("sicr"))
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      case <- sicr_scenario_build(base)
      lengths_vector <- pools2matrix(case$pools)[[1]]
      st <- as.integer(attr(case$pools, "start_of_tail"))
      nres <- length(attr(case$pools, "reserve_classes")) + 1L
      lookup <- .sicr_kern_matrix_info_lookup(
         st, nres, lengths_vector, orig_gmi
      )
      dv <- rep(2:(st + 3L), times = nres)
      rc <- rep(0:(nres - 1L), each = st + 2L)
      di <- dv
      di[di > st - 1L] <- st
      idx <- (di - 2L) + rc * (st - 1L) + 1L
      expect_identical(
         lookup$start[idx],
         orig_gmi(dv, rc, st, nres, lengths_vector, "start"),
         info = paste(datensatz, "start")
      )
      expect_identical(
         lookup$sample_size[idx],
         orig_gmi(dv, rc, st, nres, lengths_vector, "sample_size"),
         info = paste(datensatz, "sample_size")
      )
   }
   set.seed(4711)
   lengths_syn <- as.numeric(sample(1:100, 40L, replace = TRUE))
   st_syn <- 7L
   nres_syn <- 4L
   lookup_syn <- .sicr_kern_matrix_info_lookup(
      st_syn, nres_syn, lengths_syn, orig_gmi
   )
   dv_syn <- rep(2:(st_syn + 2L), times = nres_syn)
   rc_syn <- rep(0:(nres_syn - 1L), each = st_syn + 1L)
   di_syn <- dv_syn
   di_syn[di_syn > st_syn - 1L] <- st_syn
   idx_syn <- (di_syn - 2L) + rc_syn * (st_syn - 1L) + 1L
   expect_identical(lookup_syn$start[idx_syn],
                    orig_gmi(dv_syn, rc_syn, st_syn, nres_syn,
                             lengths_syn, "start"))
   expect_identical(lookup_syn$sample_size[idx_syn],
                    orig_gmi(dv_syn, rc_syn, st_syn, nres_syn,
                             lengths_syn, "sample_size"))
})

test_that("Kernschleifen: sample_next_year Slow-Pfad behandelt NA elementweise", {
   base <- sicr_benchmark_base("minimal")
   case <- sicr_scenario_build(base)
   pools_mat <- get("pools2matrix", envir = asNamespace("sicr"))(case$pools)
   frame <- new.env(parent = asNamespace("sicr"))
   frame$pools_as_matrix <- pools_mat
   frame$start_of_tail <- as.integer(attr(case$pools, "start_of_tail"))
   frame$end_of_tail <- as.integer(attr(case$pools, "end_of_tail"))
   frame$number_of_reserve_classes <-
      length(attr(case$pools, "reserve_classes")) + 1L
   frame$claims_count <- 2L
   fn <- .sicr_kern_make_sample_next_year(frame)
   set.seed(77)
   expect_warning(
      res <- fn(c(0, 1), c(NA_real_, 1)),
      "NAs produced"
   )
   expect_true(is.na(res[1L, 1L]))
})

test_that("Kernschleifen: optimiertes xl_cashflow() ist bitgleich", {
   orig_xl <- sicr::xl_cashflow
   opt_xl <- .sicr_kern_make_xl_cashflow(orig_xl, asNamespace("sicr"))
   gen_idx <- get("generate_xl_indices_per_claim",
                  envir = asNamespace("sicr"))
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      case <- sicr_scenario_build(base)
      gemeinsam <- kern_common_args(base)
      r <- do.call(sicr::sicr, c(gemeinsam, list(
         n = 1L, seed = 20261217L, detailed_export = TRUE
      )))
      n <- nrow(case$large_claims_list)
      fut <- matrix(r[1:n, , 1], nrow = n)
      idx <- gen_idx(
         claims_list = case$large_claims_list,
         reinsurance = base$reinsurance, indices = case$indices,
         first_orig_year = base$first_orig_year,
         last_orig_year = base$last_orig_year
      )
      orig <- sicr::xl_cashflow(
         future_payments = fut, claims_list = case$large_claims_list,
         history = case$history, reinsurance = base$reinsurance,
         xl_indices_per_claim = idx, output = "future"
      )
      opt <- opt_xl(
         future_payments = fut, claims_list = case$large_claims_list,
         history = case$history, reinsurance = base$reinsurance,
         xl_indices_per_claim = idx, output = "future"
      )
      expect_identical(opt, orig, info = datensatz)

      orig_null <- sicr::xl_cashflow(
         future_payments = fut, claims_list = case$large_claims_list,
         history = case$history, reinsurance = base$reinsurance,
         indices = case$indices, output = "future"
      )
      opt_null <- opt_xl(
         future_payments = fut, claims_list = case$large_claims_list,
         history = case$history, reinsurance = base$reinsurance,
         indices = case$indices, output = "future"
      )
      opt_null_2 <- opt_xl(
         future_payments = fut, claims_list = case$large_claims_list,
         history = case$history, reinsurance = base$reinsurance,
         indices = case$indices, output = "future"
      )
      expect_identical(opt_null, orig_null,
                       info = paste(datensatz, "ohne xl_indices"))
      expect_identical(opt_null_2, orig_null,
                       info = paste(datensatz, "Cache-Wiederverwendung"))

      fut_null <- fut
      fut_null[] <- 0
      orig_zero <- sicr::xl_cashflow(
         future_payments = fut_null, claims_list = case$large_claims_list,
         history = case$history, reinsurance = base$reinsurance,
         xl_indices_per_claim = idx, output = "future"
      )
      opt_zero <- opt_xl(
         future_payments = fut_null, claims_list = case$large_claims_list,
         history = case$history, reinsurance = base$reinsurance,
         xl_indices_per_claim = idx, output = "future"
      )
      expect_identical(opt_zero, orig_zero,
                       info = paste(datensatz, "Nullzahlungen"))

      fut_one <- fut_null
      fut_one[1L, seq_len(min(4L, ncol(fut_one)))] <- 1e6
      orig_one <- sicr::xl_cashflow(
         future_payments = fut_one, claims_list = case$large_claims_list,
         history = case$history, reinsurance = base$reinsurance,
         xl_indices_per_claim = idx, output = "future"
      )
      opt_one <- opt_xl(
         future_payments = fut_one, claims_list = case$large_claims_list,
         history = case$history, reinsurance = base$reinsurance,
         xl_indices_per_claim = idx, output = "future"
      )
      expect_identical(opt_one, orig_one,
                       info = paste(datensatz, "eine aktive Zeile"))
   }
   base <- sicr_benchmark_base("minimal")
   case <- sicr_scenario_build(base)
   gemeinsam <- kern_common_args(base)
   r <- do.call(sicr::sicr, c(gemeinsam, list(
      n = 1L, seed = 7L, detailed_export = TRUE
   )))
   n <- nrow(case$large_claims_list)
   fut <- matrix(r[1:n, , 1], nrow = n)
   idx <- gen_idx(
      claims_list = case$large_claims_list,
      reinsurance = base$reinsurance, indices = case$indices,
      first_orig_year = base$first_orig_year,
      last_orig_year = base$last_orig_year
   )
   for (out in c("history", "total")) {
      expect_identical(
         opt_xl(future_payments = fut,
                claims_list = case$large_claims_list,
                history = case$history, reinsurance = base$reinsurance,
                xl_indices_per_claim = idx, output = out),
         sicr::xl_cashflow(future_payments = fut,
                           claims_list = case$large_claims_list,
                           history = case$history,
                           reinsurance = base$reinsurance,
                           xl_indices_per_claim = idx, output = out),
         info = out
      )
   }
})

test_that("Kernschleifen: sicr_batch() ist bitgleich und seed-reproduzierbar", {
   seeds <- c(5151L, 5152L)
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      gemeinsam <- kern_common_args(base)
      direkt <- lapply(seeds, function(s) {
         do.call(sicr::sicr, c(gemeinsam, list(n = 1L, seed = s)))
      })
      set.seed(31415)
      batched <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds)))
      expect_identical(batched, direkt, info = datensatz)

      set.seed(31415)
      for (s in seeds) {
         do.call(sicr::sicr, c(gemeinsam, list(n = 1L, seed = s)))
      }
      rng_direkt <- .Random.seed
      set.seed(31415)
      batched_2 <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds)))
      rng_batch <- .Random.seed
      expect_identical(batched_2, batched,
                       info = paste(datensatz, "Wiederholung"))
      expect_identical(rng_batch, rng_direkt,
                       info = paste(datensatz, "RNG-Zustand"))
   }

   gemeinsam <- kern_common_args(sicr_benchmark_base("minimal"))
   gemeinsam$reinsurance <- NULL
   direkt <- lapply(seeds, function(s) {
      do.call(sicr::sicr, c(gemeinsam, list(n = 1L, seed = s)))
   })
   batched <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds)))
   expect_identical(batched, direkt, info = "ohne Rueckversicherung")
})
