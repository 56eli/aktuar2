library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Simulation.R"))
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M3.R"))
source(file.path(root, "methode", "M5.R"))
source(file.path(root, "methode", "Geschwindigkeit.R"))

kontext_indices <- function(base) {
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

test_that("Kontext-Architektur: Variantenreihe beschraenkt Ansichten auf Ist-Jahre", {
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      vb <- .m5_vignette_base(base, 2022L)
      case <- .m5_build_case(vb, "linear", 1, 1)
      tail_opts <- .m5_check_tail("linear", 1, 1)
      views <- c("claims", "annuities", "gross", "rv")

      ser <- .m5_variant_series(
         case, vb, tail_opts, "shared", n = 2L, seed = 12345L,
         views = views, progress = FALSE
      )
      jahre <- as.character(dimnames(ser$claims)[[2L]])
      expect_true("2023" %in% jahre, info = datensatz)
      expect_true("2024" %in% jahre, info = datensatz)
      act23 <- .m5_vignette_actual(base, vb, case, 2023L)
      act2324 <- .m5_vignette_actual(base, vb, case, 2023:2024)

      ser1 <- .m5_variant_series(
         case, vb, tail_opts, "shared", n = 2L, seed = 12345L,
         views = views, progress = FALSE, years = 2023L
      )
      ser2 <- .m5_variant_series(
         case, vb, tail_opts, "shared", n = 2L, seed = 12345L,
         views = views, progress = FALSE, years = c(2023L, 2024L)
      )
      for (v in views) {
         info <- paste(datensatz, v)
         expect_identical(dimnames(ser1[[v]])[[2L]], "2023", info = info)
         expect_identical(dimnames(ser2[[v]])[[2L]],
                          c("2023", "2024"), info = info)
         expect_identical(
            as.numeric(ser1[[v]]),
            as.numeric(ser[[v]][, "2023", , drop = FALSE]),
            info = paste(info, "Werte 2023")
         )
         expect_identical(
            as.numeric(ser2[[v]]),
            as.numeric(ser[[v]][, c("2023", "2024"), , drop = FALSE]),
            info = paste(info, "Werte 2023:2024")
         )
         for (nm in c("columns", "large_claims_list", "last_orig_year")) {
            expect_identical(attr(ser1[[v]], nm), attr(ser[[v]], nm),
                             info = paste(info, nm))
         }
         expect_identical(dimnames(ser1[[v]])[c(1L, 3L)],
                          dimnames(ser[[v]])[c(1L, 3L)], info = info)

         cov_args <- list(levels = c(0.5, 0.9, 0.95),
                          groups = c("reserve_class", "origin_year",
                                     "dev_year"))
         expect_identical(
            do.call(distribution_coverage,
                    c(list(sim = ser1[[v]], actual = act23[[v]]), cov_args)),
            do.call(distribution_coverage,
                    c(list(sim = ser[[v]], actual = act23[[v]]), cov_args)),
            info = paste(info, "Abdeckung 2023")
         )
         expect_identical(
            do.call(distribution_coverage,
                    c(list(sim = ser2[[v]], actual = act2324[[v]]), cov_args)),
            do.call(distribution_coverage,
                    c(list(sim = ser[[v]], actual = act2324[[v]]), cov_args)),
            info = paste(info, "Abdeckung 2023:2024")
         )
      }

      # Nicht enthaltene Jahre fallen auf die volle Ansicht zurueck; ungueltige
      # oder doppelte Jahre werden vor der Simulation abgelehnt.
      ser_fallback <- .m5_variant_series(
         case, vb, tail_opts, "shared", n = 2L, seed = 12345L,
         views = views, progress = FALSE, years = 1800L
      )
      expect_identical(ser_fallback, ser, info = datensatz)
      for (bad in list(integer(0), NA_integer_, c(2023L, 2023L), "",
                       "abc", 2023.5, TRUE, Inf, NaN)) {
         expect_error(
            .m5_variant_series(
               case, vb, tail_opts, "shared", n = 1L, seed = 12345L,
               views = "claims", progress = FALSE, years = bad
            ),
            "eindeutige gueltige Kalenderjahre",
            info = paste(datensatz, deparse(bad))
         )
      }
   }
})

test_that("Kontext-Architektur: Variantenreihe nutzt detailed_export = FALSE", {
   base <- sicr_benchmark_base("minimal")
   vb <- .m5_vignette_base(base, 2022L)
   case <- .m5_build_case(vb, "linear", 1, 1)
   ziel <- environment(.m5_variant_series)
   alt <- get("sicr_batch", envir = ziel, inherits = TRUE)
   hatte <- exists("sicr_batch", envir = ziel, inherits = FALSE)
   aufrufe <- new.env(parent = emptyenv())
   aufrufe$detailed_export <- logical(0)
   assign("sicr_batch", function(..., detailed_export = TRUE) {
      aufrufe$detailed_export <- c(aufrufe$detailed_export, detailed_export)
      alt(..., detailed_export = detailed_export)
   }, envir = ziel)
   on.exit({
      if (hatte) {
         assign("sicr_batch", alt, envir = ziel)
      } else {
         rm("sicr_batch", envir = ziel)
      }
   }, add = TRUE)

   ser <- .m5_variant_series(
      case, vb, .m5_check_tail("linear", 1, 1), "shared",
      n = 1L, seed = 12345L, views = c("claims", "gross"),
      progress = FALSE, years = 2023L
   )
   expect_identical(aufrufe$detailed_export, FALSE)
   expect_identical(dimnames(ser$claims)[[2L]], "2023")
})

test_that("Kontext-Architektur: generate_pools-Fast-Pfad und Rueckfaelle sind bitgleich", {
   base <- sicr_benchmark_base("minimal")
   extended <- sicr_prepare_data(
      base$claims_data, kontext_indices(base), base$threshold,
      base$first_orig_year, base$last_orig_year,
      base$expected_year_of_growing_large, base$reserve_classes,
      base$pool_of_annuities
   )
   args <- list(
      extended_claims_data = extended,
      reserve_classes = base$reserve_classes,
      years_for_pools = base$years_for_pools,
      start_of_tail = base$start_of_tail,
      end_of_tail = base$end_of_tail,
      lower_outlier_limit = base$lower_outlier_limit,
      upper_outlier_limit = base$upper_outlier_limit,
      pool_of_annuities = base$pool_of_annuities
   )
   expect_identical(
      do.call(sicr_generate_pools, args),
      do.call(sicr::generate_pools, args)
   )

   # Regulaere Eingaben nutzen den Fast-Pfad; geerbte Spaltenattribute und
   # andere Zellmerkmale bleiben exakt wie im Paket.
   varianten <- list(
      clamp = local({
         x <- extended
         x$Ind_cl_payment_cal[seq_len(5L)] <-
            c(-10, 0, 1e7, 2e7, 3e7)
         v <- args
         v$extended_claims_data <- x
         v$lower_outlier_limit <- 0
         v$upper_outlier_limit <- 1e6
         v
      }),
      char_rownames = local({
         x <- extended
         rownames(x) <- paste0("Z", seq_len(nrow(x)))
         v <- args
         v$extended_claims_data <- x
         v
      }),
      int_rownames = local({
         x <- extended
         rownames(x) <- seq.int(101L, 100L + nrow(x))
         v <- args
         v$extended_claims_data <- x
         v
      }),
      kurzer_tail = local({
         v <- args
         v$start_of_tail <- 3L
         v$end_of_tail <- 4L
         v
      })
   )
   for (nm in names(varianten)) {
      expect_identical(
         do.call(sicr_generate_pools, varianten[[nm]]),
         do.call(sicr::generate_pools, varianten[[nm]]),
         info = nm
      )
   }

   cnt <- new.env(parent = emptyenv())
   cnt$pkg <- 0L
   assign(".KONTEXT_TEST_CNT", cnt, envir = .GlobalEnv)
   on.exit(rm(".KONTEXT_TEST_CNT", envir = .GlobalEnv), add = TRUE)
   trace("generate_pools", where = asNamespace("sicr"),
         tracer = quote(.KONTEXT_TEST_CNT$pkg <-
                           .KONTEXT_TEST_CNT$pkg + 1L),
         print = FALSE)
   on.exit(untrace("generate_pools", where = asNamespace("sicr")),
           add = TRUE)
   erwartet <- do.call(sicr::generate_pools, varianten$clamp)
   vorher <- cnt$pkg
   expect_identical(do.call(sicr_generate_pools, varianten$clamp),
                    erwartet)
   expect_equal(cnt$pkg, vorher)

   x_attr <- unclass(extended)
   attributes(x_attr$New_annuity_1) <-
      c(attributes(x_attr$New_annuity_1),
        list(names = rep("n", length(x_attr$Claim_id))))
   class(x_attr) <- "data.frame"
   args_attr <- args
   args_attr$extended_claims_data <- x_attr
   ref_attr <- do.call(sicr::generate_pools, args_attr)
   vor_fall <- cnt$pkg
   expect_identical(
      do.call(sicr_generate_pools, args_attr),
      ref_attr
   )
   expect_equal(cnt$pkg, vor_fall + 1L)
})

test_that("Kontext-Architektur: Batch-Huellenmuster werden per AST erkannt", {
   for (at in c("shared", "none")) {
      fun <- .m5_make_sicr(.m5_check_tail("power", 2, 1), at)
      tf <- .sicr_batch_function(fun)
      txt <- gsub("[[:space:]]", "", paste(deparse(body(tf)),
                                           collapse = ""))
      expect_false(grepl("known_claims_realisation", txt, fixed = TRUE),
                   info = at)
      expect_false(grepl("output<-output[,,1:7", txt, fixed = TRUE),
                   info = at)
      expect_false(grepl("future_annuities_indices", txt, fixed = TRUE),
                   info = at)
      expect_false(grepl("rbind(known_claims_realisation", txt,
                         fixed = TRUE), info = at)
      expect_true(grepl("known_claims_gross", txt, fixed = TRUE),
                  info = at)
      expect_true(grepl(".sicr_kern_future_annuities(", txt,
                        fixed = TRUE), info = at)
   }
   std <- .sicr_batch_function(sicr::sicr)
   txt_std <- gsub("[[:space:]]", "", paste(deparse(body(std)),
                                            collapse = ""))
   expect_false(grepl("rbind(known_claims_realisation", txt_std,
                      fixed = TRUE))
   expect_true(grepl("known_claims_gross", txt_std, fixed = TRUE))
})
