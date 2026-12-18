library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Geschwindigkeit.R"))
source(file.path(root, "methode", "Simulation.R"))
source(file.path(root, "methode", "M2.R"))

kf_args <- function(base) {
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

kf_ref_sny <- function(frame, classes, dev) {
   orig_gmi <- get("get_matrix_info", envir = asNamespace("sicr"))
   st <- frame$start_of_tail
   nres <- frame$number_of_reserve_classes
   dv <- dev + 1
   start <- suppressWarnings(orig_gmi(
      dev_year = dv, reserve_class = classes, start_of_tail = st,
      number_of_reserve_classes = nres,
      lengths_vector = frame$pools_as_matrix[[1]], output = "start"
   ))
   sizes <- suppressWarnings(orig_gmi(
      dev_year = dv, reserve_class = classes, start_of_tail = st,
      number_of_reserve_classes = nres,
      lengths_vector = frame$pools_as_matrix[[1]], output = "sample_size"
   ))
   random_row <- floor(runif(frame$claims_count, 1, sizes + 1))
   result <- matrix(0, nrow = frame$claims_count, ncol = 8)
   active_claims <- which(dv <= frame$end_of_tail)
   result[active_claims, 1:7] <-
      frame$pools_as_matrix[[2]][start[active_claims] - 1 +
                                    random_row[active_claims], ]
   tf <- get("tail_factor", envir = frame, inherits = TRUE)
   result[, 1] <- result[, 1] *
      tf(dev_year = dv, start_of_tail = st,
         end_of_tail = frame$end_of_tail)
   result[active_claims, 8] <- random_row[active_claims]
   result
}

test_that("Kernschleifen-Feinschliff: Batch-Jahresschleife und Matrixpfade sind bitgleich", {
   fun <- .sicr_batch_function(sicr::sicr)
   txt <- gsub("[[:space:]]", "", paste(deparse(body(fun)), collapse = ""))
   expect_true(grepl(
      ".sicr_kern_sny_prepare_frame(environment(),.sicr_kern_year_cache)",
      txt, fixed = TRUE
   ))
   expect_true(grepl(".sicr_kern_year_cache<-new.env(parent=emptyenv())",
                     txt, fixed = TRUE))
   expect_true(grepl(".sicr_kern_sny_pool<-pools_as_matrix[[2L]]",
                     txt, fixed = TRUE))
   expect_false(grepl("known_claims_realisation", txt, fixed = TRUE))
   expect_false(grepl("reinsurance_xl_array<-array(data=0,dim=c(claims_count",
                      txt, fixed = TRUE))
   expect_true(grepl("reinsurance_xl_array<-reinsurance_xl_realisation",
                     txt, fixed = TRUE))
   expect_true(grepl("ibnr_array<-ibnr_realisation[[1]]", txt,
                     fixed = TRUE))

   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      gemeinsam <- kf_args(base)
      for (det in c(FALSE, TRUE)) {
         info <- paste(datensatz, "detailed_export", det)
         direkt <- do.call(sicr::sicr, c(gemeinsam, list(
            n = 1L, seed = 20261223L, detailed_export = det
         )))
         set.seed(4711)
         batched <- do.call(sicr_batch, c(gemeinsam, list(
            seeds = 20261223L, detailed_export = det
         )))[[1L]]
         rng_batched <- .Random.seed
         set.seed(4711)
         invisible(do.call(sicr::sicr, c(gemeinsam, list(
            n = 1L, seed = 20261223L, detailed_export = det
         ))))
         rng_direkt <- .Random.seed
         expect_identical(batched, direkt, info = info)
         expect_identical(
            serialize(batched, NULL, version = 2L),
            serialize(direkt, NULL, version = 2L),
            info = paste(info, "serialize")
         )
         expect_identical(rng_batched, rng_direkt,
                          info = paste(info, "RNG"))
         expect_identical(dim(batched)[3L],
                          if (det) 15L else 7L,
                          info = paste(info, "Ebenen"))
      }

      seeds <- c(12345L, 5151L)
      set.seed(20261224)
      batched_mehr <- do.call(sicr_batch, c(gemeinsam, list(
         seeds = seeds
      )))
      rng_batched <- .Random.seed
      set.seed(20261224)
      direkt_mehr <- lapply(seeds, function(s) {
         do.call(sicr::sicr, c(gemeinsam, list(n = 1L, seed = s)))
      })
      rng_direkt <- .Random.seed
      expect_identical(batched_mehr, direkt_mehr,
                       info = paste(datensatz, "mehrere Seeds"))
      expect_identical(
         serialize(batched_mehr, NULL, version = 2L),
         serialize(direkt_mehr, NULL, version = 2L),
         info = paste(datensatz, "mehrere Seeds serialize")
      )
      expect_identical(rng_batched, rng_direkt,
                       info = paste(datensatz, "mehrere Seeds RNG"))
   }
})

test_that("Kernschleifen-Feinschliff: sample_next_year-Cache und Guards bleiben Paket-exakt", {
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
   n <- frame$claims_count
   nres <- frame$number_of_reserve_classes
   classes <- as.numeric(seq_len(n) %% nres)

   clone_frame <- function(fr) {
      neu <- new.env(parent = parent.env(fr))
      for (nm in ls(fr, all.names = TRUE)) neu[[nm]] <- fr[[nm]]
      neu
   }
   vergleiche <- function(nm, fr, cl, dv) {
      fn <- .sicr_kern_make_sample_next_year(fr)
      set.seed(20261218L)
      neu <- tryCatch(suppressWarnings(fn(cl, dv)),
                      error = function(e) e)
      rng_neu <- .Random.seed
      set.seed(20261218L)
      ref <- tryCatch(suppressWarnings(kf_ref_sny(fr, cl, dv)),
                      error = function(e) e)
      rng_ref <- .Random.seed
      if (inherits(ref, "error")) {
         expect_true(inherits(neu, "error"), info = nm)
         expect_identical(conditionMessage(neu), conditionMessage(ref),
                          info = nm)
      } else {
         expect_false(inherits(neu, "error"), info = nm)
         expect_identical(neu, ref, info = nm)
      }
      expect_identical(rng_neu, rng_ref, info = paste(nm, "RNG"))
   }

   vergleiche("normal", frame, classes, rep(2, n))
   vergleiche("frac_dv", frame, classes, rep(2.5, n))
   vergleiche("frac_cl", frame, classes + 0.5, rep(2, n))
   vergleiche("na_dv", frame, classes, c(NA_real_, rep(2, n - 1L)))
   vergleiche("nan_dv", frame, classes, c(NaN, rep(2, n - 1L)))
   vergleiche("inf_dv", frame, classes, c(Inf, rep(2, n - 1L)))
   vergleiche("neginf_dv", frame, classes, c(-Inf, rep(2, n - 1L)))
   vergleiche("out_range", frame, classes, c(rep(2, n - 1L), 1000))
   neg_cl <- classes
   neg_cl[1L] <- -1
   vergleiche("neg_cl", frame, neg_cl, rep(2, n))
   vergleiche("empty_dv", frame, classes, numeric(0))

   for (nm in c("frac_start", "frac_end", "na_start", "na_end",
                "st1", "tolarge")) {
      fr <- clone_frame(frame)
      if (nm == "frac_start") fr$start_of_tail <- 17.5
      if (nm == "frac_end") fr$end_of_tail <- 50.5
      if (nm == "na_start") fr$start_of_tail <- NA_integer_
      if (nm == "na_end") fr$end_of_tail <- NA_integer_
      if (nm == "st1") fr$start_of_tail <- 1L
      if (nm == "tolarge") fr$start_of_tail <- 2000L
      vergleiche(nm, fr, classes, rep(2, n))
   }

   fr_custom <- clone_frame(frame)
   fr_custom$tail_factor <- function(dev_year, start_of_tail, end_of_tail) {
      ifelse(dev_year > end_of_tail, NaN, 0.5)
   }
   vergleiche("custom_tf", fr_custom, classes,
              rep(c(24, 60), length.out = n))

   fr_frac_len <- clone_frame(frame)
   fr_frac_len$pools_as_matrix[[1]] <-
      fr_frac_len$pools_as_matrix[[1]] + 0.5
   vergleiche("frac_lengths", fr_frac_len, classes, rep(2, n))

   # Cache-Guards: nicht-ganzzahlige lookups und dynamische get_matrix_info-
   # Bindungen invalidieren bzw. fallen auf die Paketfunktion zurueck.
   fr_cache <- clone_frame(frame)
   cache <- new.env(parent = emptyenv())
   fr_cache$start_of_tail <- 17.5
   .sicr_kern_sny_prepare_frame(fr_cache, cache)
   expect_false(cache$lookup_ok)
   expect_null(cache$start_lookup)
   expect_false(cache$valid_default)
   fr_cache$start_of_tail <- frame$start_of_tail
   .sicr_kern_sny_prepare_frame(fr_cache, cache)
   expect_true(cache$lookup_ok)
   expect_false(is.null(cache$start_lookup))
   expect_true(cache$valid_default)

   orig_gmi <- get("get_matrix_info", envir = asNamespace("sicr"))
   calls1 <- 0L
   wrapper1 <- function(...) {
      calls1 <<- calls1 + 1L
      orig_gmi(...)
   }
   fr_cache$get_matrix_info <- wrapper1
   .sicr_kern_sny_prepare_frame(fr_cache, cache)
   expect_true(identical(cache$orig_gmi, wrapper1))
   expect_gt(calls1, 0L)
   calls_vorher <- calls1
   .sicr_kern_sny_prepare_frame(fr_cache, cache)
   expect_identical(calls1, calls_vorher)

   calls2 <- 0L
   wrapper2 <- function(...) {
      calls2 <<- calls2 + 1L
      orig_gmi(...)
   }
   fr_cache$get_matrix_info <- wrapper2
   .sicr_kern_sny_prepare_frame(fr_cache, cache)
   expect_true(identical(cache$orig_gmi, wrapper2))
   expect_gt(calls2, 0L)

   # Bei nicht-ganzzahligem start_of_tail nutzt die Closure den Paketpfad.
   fr_cache$start_of_tail <- 17.5
   .sicr_kern_sny_prepare_frame(fr_cache, cache)
   expect_false(cache$lookup_ok)
   calls2 <- 0L
   fn_cache <- .sicr_kern_make_sample_next_year(fr_cache)
   set.seed(77)
   invisible(suppressWarnings(fn_cache(classes, rep(2, n))))
   expect_gt(calls2, 0L)
})

test_that("Kernschleifen-Feinschliff: Batch-Randfaelle und Custom-Hooks bleiben bitgleich", {
   base <- sicr_benchmark_base("minimal")
   gemeinsam <- kf_args(base)
   mods <- list(
      one_active = function(a) {
         d <- a$large_claims_list$Dev_year_since_large
         d[] <- 1000L
         d[1L] <- 2L
         a$large_claims_list$Dev_year_since_large <- d
         a
      },
      zero_active = function(a) {
         a$large_claims_list$Dev_year_since_large[] <- 1000L
         a
      },
      frac_dev = function(a) {
         a$large_claims_list$Dev_year_since_large <-
            a$large_claims_list$Dev_year_since_large + 0.5
         a
      },
      frac_class = function(a) {
         a$large_claims_list$Exit_reserve_class <-
            as.numeric(a$large_claims_list$Exit_reserve_class) + 0.5
         a
      },
      na_dev = function(a) {
         a$large_claims_list$Dev_year_since_large[1L] <- NA_real_
         a
      }
   )
   for (nm in names(mods)) {
      aa <- mods[[nm]](gemeinsam)
      for (det in c(FALSE, TRUE)) {
         info <- paste(nm, "detailed_export", det)
         direkt <- suppressWarnings(do.call(sicr::sicr, c(aa, list(
            n = 1L, seed = 20261223L, detailed_export = det
         ))))
         set.seed(4711)
         batched <- suppressWarnings(do.call(sicr_batch, c(aa, list(
            seeds = 20261223L, detailed_export = det
         ))))[[1L]]
         rng_batched <- .Random.seed
         set.seed(4711)
         invisible(suppressWarnings(do.call(sicr::sicr, c(aa, list(
            n = 1L, seed = 20261223L, detailed_export = det
         )))))
         rng_direkt <- .Random.seed
         expect_identical(batched, direkt, info = info)
         expect_identical(rng_batched, rng_direkt,
                          info = paste(info, "RNG"))
         # Bei NA im Dev-Jahr unterscheiden sich die NaN-Payload-Bytes von
         # `serialize()` zwischen Paket und Batch bereits auf origin/main
         # (identische R-Ausgabe); hier wird daher nur `identical()`/RNG geprueft.
         if (nm != "na_dev") {
            expect_identical(
               serialize(batched, NULL, version = 2L),
               serialize(direkt, NULL, version = 2L),
               info = paste(info, "serialize")
            )
         }
      }
   }

   ohne_rv <- gemeinsam
   ohne_rv$reinsurance <- NULL
   for (det in c(FALSE, TRUE)) {
      direkt <- do.call(sicr::sicr, c(ohne_rv, list(
         n = 1L, seed = 20261223L, detailed_export = det
      )))
      set.seed(4711)
      batched <- do.call(sicr_batch, c(ohne_rv, list(
         seeds = 20261223L, detailed_export = det
      )))[[1L]]
      rng_batched <- .Random.seed
      set.seed(4711)
      invisible(do.call(sicr::sicr, c(ohne_rv, list(
         n = 1L, seed = 20261223L, detailed_export = det
      ))))
      rng_direkt <- .Random.seed
      expect_identical(batched, direkt,
                       info = paste("ohne RV", det))
      expect_identical(
         serialize(batched, NULL, version = 2L),
         serialize(direkt, NULL, version = 2L),
         info = paste("ohne RV", det, "serialize")
      )
      expect_identical(rng_batched, rng_direkt,
                       info = paste("ohne RV", det, "RNG"))
   }

   base_full <- sicr_benchmark_base("full")
   gemeinsam_full <- kf_args(base_full)
   sim_custom <- sicr::sicr
   env <- new.env(parent = asNamespace("sicr"))
   env$tail_factor <- function(dev_year, start_of_tail, end_of_tail) {
      ifelse(dev_year > end_of_tail, NaN,
             pmax(0, pmin(1, 1 - (dev_year - start_of_tail) /
                             (end_of_tail - start_of_tail + 1))) ^ 2)
   }
   environment(sim_custom) <- env
   for (det in c(FALSE, TRUE)) {
      info <- paste("custom tail_factor", det)
      direkt <- suppressWarnings(do.call(sim_custom, c(
         gemeinsam_full, list(n = 1L, seed = 20261223L,
                              detailed_export = det)
      )))
      .sicr_batch_cache_reset()
      set.seed(4711)
      batched <- suppressWarnings(do.call(sicr_batch, c(
         gemeinsam_full, list(seeds = 20261223L,
                              detailed_export = det,
                              sim_fun = sim_custom)
      )))[[1L]]
      rng_batched <- .Random.seed
      set.seed(4711)
      invisible(suppressWarnings(do.call(sim_custom, c(
         gemeinsam_full, list(n = 1L, seed = 20261223L,
                              detailed_export = det)
      ))))
      rng_direkt <- .Random.seed
      expect_identical(batched, direkt, info = info)
      expect_identical(
         serialize(batched, NULL, version = 2L),
         serialize(direkt, NULL, version = 2L),
         info = paste(info, "serialize")
      )
      expect_identical(rng_batched, rng_direkt,
                       info = paste(info, "RNG"))
   }
})
