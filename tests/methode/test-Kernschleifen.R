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

   # Auch ein ungueltiges end_of_tail nutzt den dynamischen Pfad
   # (0 * NA bleibt wie im Paket NA statt stillschweigend 0).
   frame$end_of_tail <- NA_integer_
   frame$claims_count <- 2L
   fn_na_end <- .sicr_kern_make_sample_next_year(frame)
   set.seed(78)
   res_na_end <- suppressWarnings(fn_na_end(c(0, 1), c(2, 2)))
   expect_true(all(is.na(res_na_end[, 1L])))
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

test_that("Kernschleifen: inc2cum-Schnellpfad und xl_cashflow-Streufaelle sind bitgleich", {
   pkg_inc2cum <- get("inc2cum", envir = asNamespace("sicr"))
   matrizen <- list(
      matrix(1, nrow = 1L, ncol = 1L),
      matrix(c(0, -2, 3, 0, 4, 5, 0, 0, 1), nrow = 3L),
      matrix(c(1L, 2L, 3L, 4L), nrow = 2L),
      matrix(c(Inf, 1, -Inf, 0), nrow = 2L),
      matrix(c(TRUE, FALSE, TRUE, FALSE), nrow = 2L),
      matrix(c(1 + 2i, 3, 0, 1i), nrow = 2L),
      `dimnames<-`(matrix(c(1, 2, 3, 4), nrow = 2L),
                   list(c("r1", "r2"), c("c1", "c2")))
   )
   for (m in matrizen) {
      schnell <- .sicr_kern_inc2cum_fast(m)
      original <- pkg_inc2cum(m)
      expect_identical(schnell, original)
      expect_identical(dim(schnell), dim(original))
      expect_identical(dimnames(schnell), dimnames(original))
   }

   base <- sicr_benchmark_base("minimal")
   case <- sicr_scenario_build(base)
   gemeinsam <- kern_common_args(base)
   r <- do.call(sicr::sicr, c(gemeinsam, list(
      n = 1L, seed = 20261217L, detailed_export = TRUE
   )))
   n <- nrow(case$large_claims_list)
   idx <- get("generate_xl_indices_per_claim", envir = asNamespace("sicr"))(
      claims_list = case$large_claims_list,
      reinsurance = base$reinsurance, indices = case$indices,
      first_orig_year = base$first_orig_year,
      last_orig_year = base$last_orig_year
   )
   opt_xl <- .sicr_kern_make_xl_cashflow(sicr::xl_cashflow,
                                         asNamespace("sicr"))
   set.seed(8877)
   faelle <- vector("list", 8L)
   for (fall in seq_along(faelle)) {
      m <- matrix(0, nrow = n, ncol = 250)
      zeilen <- sample.int(n, sample.int(n, 1L))
      spalten <- sample.int(250, sample.int(min(250L, 60L), 1L))
      m[cbind(
         rep(zeilen, length.out = length(zeilen) * length(spalten)),
         rep(spalten, each = length(zeilen))
      )] <- sample(c(-5, 0, 1, 1000, 1e5), replace = TRUE,
                   size = length(zeilen) * length(spalten))
      faelle[[fall]] <- m
   }
   faelle[[1L]] <- matrix(0, nrow = n, ncol = 250)
   faelle[[2L]][n, 250L] <- 42
   faelle[[2L]][1, 249L] <- -7
   for (fall in seq_along(faelle)) {
      fut_fall <- faelle[[fall]]
      neu <- opt_xl(
         future_payments = fut_fall,
         claims_list = case$large_claims_list,
         history = case$history,
         reinsurance = base$reinsurance,
         xl_indices_per_claim = idx, output = "future"
      )
      pkg <- sicr::xl_cashflow(
         future_payments = fut_fall,
         claims_list = case$large_claims_list,
         history = case$history,
         reinsurance = base$reinsurance,
         xl_indices_per_claim = idx, output = "future"
      )
      expect_identical(neu, pkg, info = paste("Fall", fall))
   }

   # Custom inc2cum/cum2inc-Hooks im Elternscope werden aufgerufen; der
   # Schnellpfad laeuft nur bei unveraenderten Paketfunktionen.
   inc_calls <- 0L
   cum_calls <- 0L
   pkg_inc2cum <- get("inc2cum", envir = asNamespace("sicr"))
   pkg_cum2inc <- get("cum2inc", envir = asNamespace("sicr"))
   hook_parent <- new.env(parent = asNamespace("sicr"))
   hook_parent$inc2cum <- function(incr_triangle) {
      inc_calls <<- inc_calls + 1L
      pkg_inc2cum(incr_triangle)
   }
   hook_parent$cum2inc <- function(cum_triangle) {
      cum_calls <<- cum_calls + 1L
      pkg_cum2inc(cum_triangle)
   }
   hook_xl <- .sicr_kern_make_xl_cashflow(sicr::xl_cashflow, hook_parent)
   fut_hook <- faelle[[2L]]
   hook_res <- hook_xl(
      future_payments = fut_hook,
      claims_list = case$large_claims_list,
      history = case$history,
      reinsurance = base$reinsurance,
      xl_indices_per_claim = idx, output = "future"
   )
   ref_hook <- sicr::xl_cashflow(
      future_payments = fut_hook,
      claims_list = case$large_claims_list,
      history = case$history,
      reinsurance = base$reinsurance,
      xl_indices_per_claim = idx, output = "future"
   )
   expect_identical(hook_res, ref_hook)
   expect_equal(inc_calls, 2L)
   expect_equal(cum_calls, 1L)
})

test_that("Kernschleifen: sample_next_year Fast-Pfad und Tailfaktor-Cache halten Overrides", {
   base <- sicr_benchmark_base("minimal")
   case <- sicr_scenario_build(base)
   pools_mat <- get("pools2matrix", envir = asNamespace("sicr"))(case$pools)
   frame <- new.env(parent = asNamespace("sicr"))
   frame$pools_as_matrix <- pools_mat
   frame$start_of_tail <- as.integer(attr(case$pools, "start_of_tail"))
   frame$end_of_tail <- as.integer(attr(case$pools, "end_of_tail"))
   frame$number_of_reserve_classes <-
      length(attr(case$pools, "reserve_classes")) + 1L
   frame$claims_count <- nrow(case$large_claims_list)

   ref_sny <- function(frame, classes, dev) {
      gmi <- get("get_matrix_info", envir = asNamespace("sicr"))
      st <- frame$start_of_tail
      nres <- frame$number_of_reserve_classes
      dv <- dev + 1
      start <- gmi(
         dev_year = dv, reserve_class = classes, start_of_tail = st,
         number_of_reserve_classes = nres,
         lengths_vector = frame$pools_as_matrix[[1]], output = "start"
      )
      sizes <- gmi(
         dev_year = dv, reserve_class = classes, start_of_tail = st,
         number_of_reserve_classes = nres,
         lengths_vector = frame$pools_as_matrix[[1]],
         output = "sample_size"
      )
      rr <- floor(runif(frame$claims_count, 1, sizes + 1))
      res <- matrix(0, nrow = frame$claims_count, ncol = 8)
      active <- which(dv <= frame$end_of_tail)
      res[active, 1:7] <-
         frame$pools_as_matrix[[2]][start[active] - 1 + rr[active], ]
      tf <- get("tail_factor", envir = frame, inherits = TRUE)
      res[, 1] <- res[, 1] *
         tf(dev_year = dv, start_of_tail = st,
            end_of_tail = frame$end_of_tail)
      res[active, 8] <- rr[active]
      res
   }

   fn <- .sicr_kern_make_sample_next_year(frame)
   n <- frame$claims_count
   nres <- frame$number_of_reserve_classes
   classes <- as.numeric(seq_len(n) %% nres)
   fortschritte <- lapply(1:55, function(jahr) {
      list(classes = classes,
           dev = as.numeric(pmin(70, jahr + (seq_len(n) %% 5))))
   })
   set.seed(20261217)
   neu <- lapply(fortschritte, function(a) fn(a$classes, a$dev))
   rng_neu <- .Random.seed
   set.seed(20261217)
   ref <- lapply(fortschritte, function(a) ref_sny(frame, a$classes, a$dev))
   rng_ref <- .Random.seed
   expect_identical(neu, ref)
   expect_identical(rng_neu, rng_ref)

   # Benutzerdefinierter tail_factor-Override wird dynamisch verwendet.
   frame$tail_factor <- function(dev_year, start_of_tail, end_of_tail) {
      u <- pmin(1, pmax(0, (dev_year - start_of_tail) /
                            (end_of_tail - start_of_tail + 1)))
      (1 - u)^2
   }
   set.seed(20261218)
   neu_override <- fn(classes, rep(24, n))
   rng_neu <- .Random.seed
   set.seed(20261218)
   ref_override <- ref_sny(frame, classes, rep(24, n))
   rng_ref <- .Random.seed
   expect_identical(neu_override, ref_override)
   expect_identical(rng_neu, rng_ref)

   # Auch bei inaktiven Zeilen bleibt das Verhalten eines Overrides exakt
   # erhalten (0 * NaN ergibt wie im Paket NaN).
   frame$tail_factor <- function(dev_year, start_of_tail, end_of_tail) {
      ifelse(dev_year > end_of_tail, NaN, 0.5)
   }
   dev_mix <- rep(c(24, 60), length.out = n)
   set.seed(20261219)
   neu_nan <- fn(classes, dev_mix)
   rng_neu <- .Random.seed
   set.seed(20261219)
   ref_nan <- ref_sny(frame, classes, dev_mix)
   rng_ref <- .Random.seed
   expect_identical(neu_nan, ref_nan)
   expect_identical(rng_neu, rng_ref)

   # Nach Rueckkehr zum Standardfaktor (ein Aufruf frischt den Cache mit
   # end_of_tail = 50 auf) invalidiert ein geaendertes end_of_tail den
   # Tailfaktor-Cache.
   rm("tail_factor", envir = frame)
   set.seed(20261220)
   invisible(fn(classes, rep(24, n)))
   frame$end_of_tail <- 30L
   set.seed(20261221)
   neu_end <- fn(classes, rep(c(24, 31), length.out = n))
   rng_neu <- .Random.seed
   set.seed(20261221)
   ref_end <- ref_sny(frame, classes, rep(c(24, 31), length.out = n))
   rng_ref <- .Random.seed
   expect_identical(neu_end, ref_end)
   expect_identical(rng_neu, rng_ref)
})

test_that("Kernschleifen: sample_ibnr Cache-Invalidierung und Faktortabelle bleiben bitgleich", {
   base <- sicr_benchmark_base("minimal")
   case <- sicr_scenario_build(base)
   vorbereitet <- sicr::prepare_ibnr(
      case$large_claims_list, base$first_orig_year, base$last_orig_year,
      base$exposure, base$years_for_ibnr_pools
   )
   ibnr_list <- vorbereitet[[1]][rep(1L, 3L), , drop = FALSE]
   rownames(ibnr_list) <- NULL
   ibnr_list$Origin_year <- base$last_orig_year - c(0L, 2L, 5L)
   frame <- new.env(parent = asNamespace("sicr"))
   frame$ibnr_list <- ibnr_list
   frame$ibnr_pools <- vorbereitet[[2]]
   frame$large_claims_list <- case$large_claims_list
   frame$history <- case$history
   frame$indices <- case$indices
   frame$reinsurance <- base$reinsurance
   frame$first_orig_year <- base$first_orig_year
   frame$last_orig_year <- base$last_orig_year
   frame$hist_dev_years_count <- ncol(case$history)
   frame$dev_years_count <- ncol(case$history) + 250L
   frame$include_reinsurance <- TRUE
   frame$xl_cashflow <- sicr::xl_cashflow

   gross <- matrix(seq_len(nrow(case$large_claims_list) * 250L) %% 97,
                   nrow = nrow(case$large_claims_list))
   fn <- .sicr_kern_make_sample_ibnr(frame)
   set.seed(20261220)
   a1 <- fn(gross)
   rng_a1 <- .Random.seed
   set.seed(20261220)
   b1 <- .sicr_kern_make_sample_ibnr(frame)(gross)
   rng_b1 <- .Random.seed
   expect_identical(a1, b1)
   expect_identical(rng_a1, rng_b1)
   expect_identical(rng_a1, .Random.seed)

   # Wechselnde IBNR-Liste (wie M6 je Realisation) aktualisiert die Metadaten.
   frame$ibnr_list <- frame$ibnr_list[c(1L, 3L), , drop = FALSE]
   set.seed(20261221)
   a2 <- fn(gross)
   set.seed(20261221)
   b2 <- .sicr_kern_make_sample_ibnr(frame)(gross)
   expect_identical(a2, b2)

   # Geaenderte indices-Transition_factors nutzen die neue Faktortabelle.
   ind2 <- frame$indices
   ind2$Transition_factor <- ind2$Transition_factor * 1.01
   frame$indices <- ind2
   set.seed(20261222)
   a3 <- fn(gross)
   set.seed(20261222)
   b3 <- .sicr_kern_make_sample_ibnr(frame)(gross)
   expect_identical(a3, b3)

   # Fehlende Kalenderjahre melden im direkten Lookup denselben Fehler.
   frame_err <- new.env(parent = asNamespace("sicr"))
   for (nm in ls(frame, all.names = TRUE)) {
      if (!identical(nm, "indices")) frame_err[[nm]] <- frame[[nm]]
   }
   frame_err$indices <- frame$indices[
      frame$indices$Calendar_year >= 2020L, , drop = FALSE
   ]
   fn_err <- .sicr_kern_make_sample_ibnr(frame_err)
   expect_error(
      fn_err(gross),
      "Each year of original_cal_years and new_cal_years must appear in indices",
      fixed = TRUE
   )
})

test_that("Kernschleifen: Future-Renten-Scan bleibt auf den Tail begrenzt und Export bitgleich", {
   fun <- .sicr_batch_function(sicr::sicr)
   bautext <- paste(deparse(body(fun)), collapse = "\n")
   expect_true(grepl(".sicr_kern_future_annuities",
                     bautext, fixed = TRUE))
   helpertext <- paste(deparse(body(.sicr_kern_future_annuities)),
                       collapse = "\n")
   expect_true(grepl("seq_len(end_of_tail)", helpertext, fixed = TRUE))
   expect_true(grepl("if (detailed_export) 15L else 7L",
                     bautext, fixed = TRUE))
   expect_false(grepl("output <- output", bautext, fixed = TRUE))
   expect_false(grepl("array <- rbind(known_claims_realisation",
                       bautext, fixed = TRUE))
   expect_false(grepl("known_claims_realisation", bautext, fixed = TRUE))
   expect_false(grepl("known_claims_array", bautext, fixed = TRUE))
   expect_false(grepl("start_array", bautext, fixed = TRUE))
   expect_false(grepl("c(claims_count, 250, 12)", bautext, fixed = TRUE))

   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      gemeinsam <- kern_common_args(base)
      for (det in c(FALSE, TRUE)) {
         direkt <- do.call(sicr::sicr, c(gemeinsam, list(
            n = 1L, seed = 20261223L, detailed_export = det
         )))
         batched <- do.call(sicr_batch, c(gemeinsam, list(
            seeds = 20261223L, detailed_export = det
         )))[[1L]]
         expect_identical(batched, direkt,
                          info = paste(datensatz, "detailed_export", det))
      }
   }

   # Ohne Future-Renten (age_shift fehlt) und mit deaktiviertem Pool duerfen
   # die 4:8-Indizes nicht verarbeitet werden; der Batch-Aufruf muss wie sicr()
   # durchlaufen und bitgleich bleiben.
   base <- sicr_benchmark_base("full")
   ohne_renten <- kern_common_args(base)
   ohne_renten$age_shift <- NULL
   for (det in c(FALSE, TRUE)) {
      direkt <- do.call(sicr::sicr, c(ohne_renten, list(
         n = 1L, seed = 20261224L, detailed_export = det
      )))
      batched <- do.call(sicr_batch, c(ohne_renten, list(
         seeds = 20261224L, detailed_export = det
      )))[[1L]]
      expect_identical(batched, direkt,
                       info = paste("ohne Renten", det))
   }
   nur_aktive <- kern_common_args(base)
   nur_aktive$pools[3L] <- list(NULL)
   direkt <- do.call(sicr::sicr, c(nur_aktive, list(
      n = 1L, seed = 20261225L, detailed_export = FALSE
   )))
   batched <- do.call(sicr_batch, c(nur_aktive, list(
      seeds = 20261225L, detailed_export = FALSE
   )))[[1L]]
   expect_identical(batched, direkt, info = "ohne Future-Rentenpool")
})
