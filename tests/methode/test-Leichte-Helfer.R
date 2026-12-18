library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Simulation.R"))
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M4.R"))
source(file.path(root, "methode", "M5.R"))
source(file.path(root, "methode", "M6.R"))
source(file.path(root, "methode", "Geschwindigkeit.R"))

lh_serialize <- function(x) serialize(x, NULL, version = 2L)

lh_eval <- function(expr) {
   warns <- character(0)
   err <- NULL
   value <- tryCatch(
      withCallingHandlers(
         expr,
         warning = function(w) {
            warns <<- c(warns, conditionMessage(w))
            invokeRestart("muffleWarning")
         }
      ),
      error = function(e) {
         err <<- conditionMessage(e)
         NULL
      }
   )
   list(value = value, warnings = warns, error = err)
}

lh_gleich <- function(neu, alt, label = NULL) {
   a <- lh_eval(neu)
   b <- lh_eval(alt)
   expect_identical(a, b, info = label)
   if (is.null(a$error)) {
      expect_identical(lh_serialize(a$value), lh_serialize(b$value),
                       info = label)
   }
   invisible(a)
}

lh_pools_pkg <- function(pools) {
   get("pools2matrix", envir = asNamespace("sicr"), inherits = FALSE)(pools)
}

test_that("Leichte Helfer: IBNR-Funktionen entsprechen sicr auf minimal/full", {
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      case <- sicr_scenario_build(base)
      args <- list(case$large_claims_list, base$first_orig_year,
                   base$last_orig_year, base$exposure,
                   base$years_for_ibnr_pools)
      add_neu <- do.call(sicr_get_additive_ibnr_model, args)
      add_pkg <- do.call(sicr::get_additive_ibnr_model, args)
      expect_identical(add_neu, add_pkg, info = paste(datensatz, "additive"))
      expect_identical(lh_serialize(add_neu), lh_serialize(add_pkg),
                       info = paste(datensatz, "additive serialize"))

      erwartet <- sicr::get_expected_ibnr_numbers(add_pkg, base$exposure)
      rnd_neu <- sicr_round_expected_ibnr_numbers(erwartet)
      rnd_pkg <- sicr::round_expected_ibnr_numbers(erwartet)
      expect_identical(rnd_neu, rnd_pkg, info = paste(datensatz, "round"))
      expect_identical(lh_serialize(rnd_neu), lh_serialize(rnd_pkg),
                       info = paste(datensatz, "round serialize"))

      df_neu <- sicr_ibnr_transform2dataframe(rnd_neu)
      df_pkg <- sicr::ibnr_transform2dataframe(rnd_pkg)
      expect_identical(df_neu, df_pkg, info = paste(datensatz, "transform"))
      expect_identical(lh_serialize(df_neu), lh_serialize(df_pkg),
                       info = paste(datensatz, "transform serialize"))

      pools_neu <- sicr_generate_ibnr_pools(
         case$large_claims_list, base$first_orig_year, base$last_orig_year,
         base$years_for_ibnr_pools
      )
      pools_pkg <- sicr::generate_ibnr_pools(
         case$large_claims_list, base$first_orig_year, base$last_orig_year,
         base$years_for_ibnr_pools
      )
      expect_identical(pools_neu, pools_pkg,
                       info = paste(datensatz, "ibnr pools"))
      expect_identical(lh_serialize(pools_neu), lh_serialize(pools_pkg),
                       info = paste(datensatz, "ibnr pools serialize"))

      prep_neu <- sicr_prepare_ibnr(
         case$large_claims_list, base$first_orig_year, base$last_orig_year,
         base$exposure, base$years_for_ibnr_pools
      )
      prep_pkg <- sicr::prepare_ibnr(
         case$large_claims_list, base$first_orig_year, base$last_orig_year,
         base$exposure, base$years_for_ibnr_pools
      )
      expect_identical(prep_neu, prep_pkg,
                       info = paste(datensatz, "prepare_ibnr"))
      expect_identical(lh_serialize(prep_neu), lh_serialize(prep_pkg),
                       info = paste(datensatz, "prepare_ibnr serialize"))
   }
})

test_that("Leichte Helfer: IBNR-Randfaelle und Paket-Fallbacks bleiben bitgleich", {
   base <- sicr_benchmark_base("minimal")
   case <- sicr_scenario_build(base)
   lcl <- case$large_claims_list
   exp <- base$exposure

   exp_int <- data.frame(Origin_year = exp$Origin_year,
                         Exposure = as.integer(round(exp$Exposure)))
   lh_gleich(
      sicr_get_additive_ibnr_model(lcl, base$first_orig_year,
                                   base$last_orig_year, exp_int,
                                   base$years_for_ibnr_pools),
      sicr::get_additive_ibnr_model(lcl, base$first_orig_year,
                                    base$last_orig_year, exp_int,
                                    base$years_for_ibnr_pools),
      "integer exposure"
   )
   lcl_na <- lcl
   lcl_na$Dev_year_of_growing_large[1] <- NA_integer_
   lh_gleich(
      sicr_get_additive_ibnr_model(lcl_na, base$first_orig_year,
                                   base$last_orig_year, exp,
                                   base$years_for_ibnr_pools),
      sicr::get_additive_ibnr_model(lcl_na, base$first_orig_year,
                                    base$last_orig_year, exp,
                                    base$years_for_ibnr_pools),
      "NA dev additive"
   )
   lcl_frac <- lcl
   lcl_frac$Dev_year_of_growing_large[1] <- 2.5
   lh_gleich(
      sicr_get_additive_ibnr_model(lcl_frac, base$first_orig_year,
                                   base$last_orig_year, exp,
                                   base$years_for_ibnr_pools),
      sicr::get_additive_ibnr_model(lcl_frac, base$first_orig_year,
                                    base$last_orig_year, exp,
                                    base$years_for_ibnr_pools),
      "fractional dev additive"
   )
   lcl_out <- lcl
   lcl_out$Dev_year_of_growing_large[1] <- 99L
   lh_gleich(
      sicr_get_additive_ibnr_model(lcl_out, base$first_orig_year,
                                   base$last_orig_year, exp,
                                   base$years_for_ibnr_pools),
      sicr::get_additive_ibnr_model(lcl_out, base$first_orig_year,
                                    base$last_orig_year, exp,
                                    base$years_for_ibnr_pools),
      "out of range dev additive"
   )
   lh_gleich(
      sicr_get_additive_ibnr_model(lcl[0, ], base$first_orig_year,
                                   base$last_orig_year, exp,
                                   base$years_for_ibnr_pools),
      sicr::get_additive_ibnr_model(lcl[0, ], base$first_orig_year,
                                    base$last_orig_year, exp,
                                    base$years_for_ibnr_pools),
      "empty lcl additive"
   )
   lh_gleich(
      sicr_get_additive_ibnr_model(lcl, base$first_orig_year,
                                   base$first_orig_year, exp,
                                   base$years_for_ibnr_pools),
      sicr::get_additive_ibnr_model(lcl, base$first_orig_year,
                                    base$first_orig_year, exp,
                                    base$years_for_ibnr_pools),
      "single year additive"
   )
   lh_gleich(
      sicr_get_additive_ibnr_model(lcl, base$last_orig_year,
                                   base$first_orig_year, exp,
                                   base$years_for_ibnr_pools),
      sicr::get_additive_ibnr_model(lcl, base$last_orig_year,
                                    base$first_orig_year, exp,
                                    base$years_for_ibnr_pools),
      "reversed years additive"
   )
   lh_gleich(
      sicr_get_additive_ibnr_model(lcl[, 1:2], base$first_orig_year,
                                   base$last_orig_year, exp,
                                   base$years_for_ibnr_pools),
      sicr::get_additive_ibnr_model(lcl[, 1:2], base$first_orig_year,
                                    base$last_orig_year, exp,
                                    base$years_for_ibnr_pools),
      "missing columns additive"
   )
   exp_char <- exp
   exp_char$Exposure <- as.character(exp_char$Exposure)
   lh_gleich(
      sicr_get_additive_ibnr_model(lcl, base$first_orig_year,
                                   base$last_orig_year, exp_char,
                                   base$years_for_ibnr_pools),
      sicr::get_additive_ibnr_model(lcl, base$first_orig_year,
                                    base$last_orig_year, exp_char,
                                    base$years_for_ibnr_pools),
      "character exposure"
   )

   rundfaelle <- list(
      neg = matrix(c(1.6, 0, -0.6, 0, 2.4, 0, 0, 1.5), 2,
                   dimnames = list(c("2021", "2022"),
                                   c("2", "3", "4", "5"))),
      doc = matrix(c(0, 0, 0, 2.09, 0, 0, 0.585, 0.741,
                     0, 0, 0, 0, 0.06, 0.072, 0.09, 0.114), 4,
                   dimnames = list(2020:2023, 2:5)),
      int = matrix(1:6, 2, dimnames = list(c("a", "b"),
                                           c("x", "y", "z"))),
      zero_rows = matrix(0, 0, 2,
                         dimnames = list(character(), c("a", "b"))),
      na = matrix(NA_real_, 1, 1),
      inf = matrix(Inf, 1, 1),
      empty_col = matrix(numeric(), 1, 0),
      empty_row = matrix(numeric(), 0, 0),
      nan = matrix(NaN, 1, 1),
      dimnames = matrix(c(1.5, 2.5, 0.4, 0.6), 2,
                        dimnames = list(c("2020", "2021"),
                                        c("2", "3")))
   )
   for (nm in names(rundfaelle)) {
      m <- rundfaelle[[nm]]
      lh_gleich(sicr_round_expected_ibnr_numbers(m),
                sicr::round_expected_ibnr_numbers(m),
                paste("round", nm))
   }

   lh_gleich(
      sicr_generate_ibnr_pools(lcl[0, ], base$first_orig_year,
                               base$last_orig_year,
                               base$years_for_ibnr_pools),
      sicr::generate_ibnr_pools(lcl[0, ], base$first_orig_year,
                                base$last_orig_year,
                                base$years_for_ibnr_pools),
      "empty lcl pools"
   )
   lh_gleich(
      sicr_generate_ibnr_pools(lcl, base$last_orig_year,
                               base$last_orig_year,
                               base$years_for_ibnr_pools),
      sicr::generate_ibnr_pools(lcl, base$last_orig_year,
                                base$last_orig_year,
                                base$years_for_ibnr_pools),
      "last == first pools"
   )
   lh_gleich(
      sicr_generate_ibnr_pools(lcl, base$last_orig_year,
                               base$first_orig_year,
                               base$years_for_ibnr_pools),
      sicr::generate_ibnr_pools(lcl, base$last_orig_year,
                                base$first_orig_year,
                                base$years_for_ibnr_pools),
      "last < first pools"
   )
   lcl_na2 <- lcl
   lcl_na2$Dev_year_of_growing_large[1] <- NA_integer_
   lh_gleich(
      sicr_generate_ibnr_pools(lcl_na2, base$first_orig_year,
                               base$last_orig_year,
                               base$years_for_ibnr_pools),
      sicr::generate_ibnr_pools(lcl_na2, base$first_orig_year,
                                base$last_orig_year,
                                base$years_for_ibnr_pools),
      "NA dev pools"
   )
   lcl_out2 <- lcl
   lcl_out2$Dev_year_of_growing_large[1] <- 999L
   lh_gleich(
      sicr_generate_ibnr_pools(lcl_out2, base$first_orig_year,
                               base$last_orig_year,
                               base$years_for_ibnr_pools),
      sicr::generate_ibnr_pools(lcl_out2, base$first_orig_year,
                                base$last_orig_year,
                                base$years_for_ibnr_pools),
      "out of range dev pools"
   )
   lcl_frac2 <- lcl
   lcl_frac2$Dev_year_of_growing_large[2] <- 2.5
   lh_gleich(
      sicr_generate_ibnr_pools(lcl_frac2, base$first_orig_year,
                               base$last_orig_year,
                               base$years_for_ibnr_pools),
      sicr::generate_ibnr_pools(lcl_frac2, base$first_orig_year,
                                base$last_orig_year,
                                base$years_for_ibnr_pools),
      "fractional dev pools"
   )
   lcl_char <- lcl
   lcl_char$Dev_year_of_growing_large <-
      as.character(lcl_char$Dev_year_of_growing_large)
   lh_gleich(
      sicr_generate_ibnr_pools(lcl_char, base$first_orig_year,
                               base$last_orig_year,
                               base$years_for_ibnr_pools),
      sicr::generate_ibnr_pools(lcl_char, base$first_orig_year,
                                base$last_orig_year,
                                base$years_for_ibnr_pools),
      "character dev pools"
   )
   lh_gleich(
      sicr_generate_ibnr_pools(lcl, base$first_orig_year,
                               base$last_orig_year, 1900:1901),
      sicr::generate_ibnr_pools(lcl, base$first_orig_year,
                                base$last_orig_year, 1900:1901),
      "empty years pools"
   )
   lh_gleich(
      sicr_generate_ibnr_pools(lcl, base$first_orig_year + 0.5,
                               base$last_orig_year,
                               base$years_for_ibnr_pools),
      sicr::generate_ibnr_pools(lcl, base$first_orig_year + 0.5,
                                base$last_orig_year,
                                base$years_for_ibnr_pools),
      "fractional year pools"
   )
})

test_that("Leichte Helfer: generate_xl_indices_per_claim entspricht sicr inklusive Randfaelle", {
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      case <- sicr_scenario_build(base)
      args <- list(case$large_claims_list, base$reinsurance, case$indices,
                   base$first_orig_year, base$last_orig_year)
      lh_gleich(do.call(sicr_generate_xl_indices_per_claim, args),
                do.call(sicr::generate_xl_indices_per_claim, args),
                paste(datensatz, "xl indices"))
   }

   base <- sicr_benchmark_base("minimal")
   case <- sicr_scenario_build(base)
   cl <- case$large_claims_list
   re <- base$reinsurance
   idx <- case$indices
   first <- base$first_orig_year
   last <- base$last_orig_year

   re_missing <- re[re$Origin_year != first, ]
   lh_gleich(
      sicr_generate_xl_indices_per_claim(cl, re_missing, idx, first, last),
      sicr::generate_xl_indices_per_claim(cl, re_missing, idx, first, last),
      "missing reinsurance row"
   )
   re_dup <- rbind(re, re[1, , drop = FALSE])
   lh_gleich(
      sicr_generate_xl_indices_per_claim(cl, re_dup, idx, first, last),
      sicr::generate_xl_indices_per_claim(cl, re_dup, idx, first, last),
      "duplicate reinsurance row"
   )
   re_fac <- re
   re_fac$Margin_type <- factor(re_fac$Margin_type)
   lh_gleich(
      sicr_generate_xl_indices_per_claim(cl, re_fac, idx, first, last),
      sicr::generate_xl_indices_per_claim(cl, re_fac, idx, first, last),
      "factor margin type"
   )
   re_flat <- re
   re_flat$Base_year <- 0L
   lh_gleich(
      sicr_generate_xl_indices_per_claim(cl, re_flat, idx, first, last),
      sicr::generate_xl_indices_per_claim(cl, re_flat, idx, first, last),
      "all base year zero"
   )
   re_unk <- re
   re_unk$Margin_type[1] <- "XYZ"
   lh_gleich(
      sicr_generate_xl_indices_per_claim(cl, re_unk, idx, first, last),
      sicr::generate_xl_indices_per_claim(cl, re_unk, idx, first, last),
      "unknown margin type"
   )
   re_unk0 <- re_unk
   re_unk0$Base_year[1] <- 0L
   lh_gleich(
      sicr_generate_xl_indices_per_claim(cl, re_unk0, idx, first, last),
      sicr::generate_xl_indices_per_claim(cl, re_unk0, idx, first, last),
      "unknown margin type base zero"
   )
   re_na <- re
   re_na$Margin[1] <- NA_real_
   lh_gleich(
      sicr_generate_xl_indices_per_claim(cl, re_na, idx, first, last),
      sicr::generate_xl_indices_per_claim(cl, re_na, idx, first, last),
      "NA margin"
   )
   re_old <- rbind(re, transform(re[1, , drop = FALSE],
                                 Origin_year = first - 10L))
   lh_gleich(
      sicr_generate_xl_indices_per_claim(cl, re_old, idx, first, last),
      sicr::generate_xl_indices_per_claim(cl, re_old, idx, first, last),
      "old extra row"
   )
   idx_noncons <- idx
   idx_noncons$Calendar_year <- idx_noncons$Calendar_year + 5L
   lh_gleich(
      sicr_generate_xl_indices_per_claim(cl, re, idx_noncons, first, last),
      sicr::generate_xl_indices_per_claim(cl, re, idx_noncons, first, last),
      "nonconsecutive calendar years"
   )
   idx_dup <- rbind(idx, idx[1, , drop = FALSE])
   lh_gleich(
      sicr_generate_xl_indices_per_claim(cl, re, idx_dup, first, last),
      sicr::generate_xl_indices_per_claim(cl, re, idx_dup, first, last),
      "duplicate calendar years"
   )
   idx_na <- idx
   idx_na$Index_re[2] <- NA_real_
   lh_gleich(
      sicr_generate_xl_indices_per_claim(cl, re, idx_na, first, last),
      sicr::generate_xl_indices_per_claim(cl, re, idx_na, first, last),
      "NA index"
   )
   cl_leer <- cl[0, , drop = FALSE]
   lh_gleich(
      sicr_generate_xl_indices_per_claim(cl_leer, re, idx, first, last),
      sicr::generate_xl_indices_per_claim(cl_leer, re, idx, first, last),
      "zero claims"
   )
   re_tiny <- re
   re_tiny$Base_year[1:2] <- idx$Calendar_year[2]
   re_tiny$Margin_type[1:2] <- "SIC"
   cal_start <- which(idx$Calendar_year == idx$Calendar_year[2])
   threshold <- cumprod(
      (1 + idx$Index_re)[cal_start:nrow(idx)]
   )[6L]
   re_tiny$Margin[1] <- threshold - 1
   re_tiny$Margin[2] <- threshold - 1 + 1e-16
   # Die beiden Margins unterscheiden sich nur im letzten Bit und liegen
   # beiderseits der cumprod-Schwelle; ein verlustbehafteter Key (%.15g)
   # wuerde sie zusammenfallen lassen.
   expect_true((1 + re_tiny$Margin[1]) <= threshold &&
                  (1 + re_tiny$Margin[2]) > threshold)
   expect_identical(sprintf("%.15g", re_tiny$Margin[1]),
                    sprintf("%.15g", re_tiny$Margin[2]))
   lh_gleich(
      sicr_generate_xl_indices_per_claim(cl, re_tiny, idx, first, last),
      sicr::generate_xl_indices_per_claim(cl, re_tiny, idx, first, last),
      "near equal margins"
   )
   re_noncontig <- re
   re_noncontig$Margin_type[23L] <- "APK"
   lh_gleich(
      sicr_generate_xl_indices_per_claim(cl, re_noncontig, idx, first, last),
      sicr::generate_xl_indices_per_claim(
         cl, re_noncontig, idx, first, last),
      "non-contiguous combo key"
   )
   erwartet <- sicr::generate_xl_indices_per_claim(cl, re, idx, first, last)
   expect_identical(dimnames(erwartet),
                    dimnames(sicr_generate_xl_indices_per_claim(
                       cl, re, idx, first, last)))
})

test_that("Leichte Helfer: pools2matrix bleibt bitgleich und Memo-Schluessel nutzt wirksame Elemente", {
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      case <- sicr_scenario_build(base)
      p <- case$pools
      lh_gleich(sicr_pools2matrix(p), lh_pools_pkg(p),
                paste(datensatz, "pools2matrix"))
      expect_identical(lh_serialize(sicr_pools2matrix(p)),
                       lh_serialize(lh_pools_pkg(p)),
                       info = paste(datensatz, "pools2matrix serialize"))
   }

   base <- sicr_benchmark_base("minimal")
   case <- sicr_scenario_build(base)
   p <- case$pools
   q <- p
   q[[1L]][[1L]][[1L]] <- q[[1L]][[1L]][[1L]][0, , drop = FALSE]
   lh_gleich(sicr_pools2matrix(q), lh_pools_pkg(q), "zero row fallback")
   q <- p
   q[[1L]][[1L]][[1L]][[1L]] <-
      as.character(q[[1L]][[1L]][[1L]][[1L]])
   lh_gleich(sicr_pools2matrix(q), lh_pools_pkg(q), "character column fallback")
   q <- p
   q[[2L]] <- q[[2L]][-1L]
   lh_gleich(sicr_pools2matrix(q), lh_pools_pkg(q), "missing class fallback")
   q <- p
   attr(q, "threshold") <- 999
   attr(q, "start_of_tail") <- 99L
   attr(q, "custom") <- "x"
   lh_gleich(sicr_pools2matrix(q), lh_pools_pkg(q), "outer attributes")
   expect_identical(sicr_pools2matrix(q), sicr_pools2matrix(p))

   q <- p
   for (r in seq_along(q[[1L]])) {
      for (j in seq_along(q[[1L]][[r]])) {
         df <- q[[1L]][[r]][[j]]
         df[[1L]] <- as.integer(round(df[[1L]]))
         df[[2L]] <- df[[2L]] > 0
         q[[1L]][[r]][[j]] <- df
      }
   }
   lh_gleich(sicr_pools2matrix(q), lh_pools_pkg(q),
             "integer logical columns")
   q <- p
   q[[1L]][[1L]][[1L]][[1L]] <-
      structure(q[[1L]][[1L]][[1L]][[1L]], class = "lh_klasse")
   lh_gleich(sicr_pools2matrix(q), lh_pools_pkg(q),
             "classed numeric fallback")

   for (bad in list(list(), list(p[[1L]]),
                    list(p[[1L]], p[[2L]]),
                    list(NULL, NULL, NULL),
                    list(p[[1L]], p[[2L]][1L], p[[3L]]))) {
      lh_gleich(sicr_pools2matrix(bad), lh_pools_pkg(bad),
                "invalid pools")
   }

   .sicr_memo_reset("pools2matrix")
   m1 <- sicr_memo_pools2matrix(p)
   p_attr <- p
   attr(p_attr, "threshold") <- 999
   attr(p_attr, "start_of_tail") <- 99L
   m2 <- sicr_memo_pools2matrix(p_attr)
   expect_identical(m1, m2)
   expect_identical(m1, lh_pools_pkg(p))
   st <- .sicr_memo_stats("pools2matrix")
   expect_equal(unname(st[c("hits", "misses", "entries")]),
                c(1L, 1L, 1L))
   p_inner <- p
   p_inner[[1L]][[1L]][[1L]]$Ind_cl_payment_cal[1L] <-
      p_inner[[1L]][[1L]][[1L]]$Ind_cl_payment_cal[1L] + 1
   expect_identical(sicr_memo_pools2matrix(p_inner), lh_pools_pkg(p_inner))
   expect_equal(.sicr_memo_stats("pools2matrix")[["misses"]], 2L)
})

test_that("Leichte Helfer: Warnungen, Attribute, RNG und Eingaben bleiben erhalten", {
   base <- sicr_benchmark_base("minimal")
   case <- sicr_scenario_build(base)
   cl <- case$large_claims_list
   re <- base$reinsurance
   idx <- case$indices
   first <- base$first_orig_year
   last <- base$last_orig_year
   p <- case$pools
   add_args <- list(cl, first, last, base$exposure,
                    base$years_for_ibnr_pools)
   add <- do.call(sicr::get_additive_ibnr_model, add_args)
   erwartet <- sicr::get_expected_ibnr_numbers(add, base$exposure)
   rnd <- sicr::round_expected_ibnr_numbers(erwartet)
   vorher <- list(
      lcl = lh_serialize(cl), re = lh_serialize(re),
      idx = lh_serialize(idx), p = lh_serialize(p),
      exp = lh_serialize(base$exposure), rnd = lh_serialize(erwartet)
   )
   set.seed(4242L)
   seed_vorher <- get(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   invisible(sicr_get_additive_ibnr_model(cl, first, last,
                                          base$exposure,
                                          base$years_for_ibnr_pools))
   invisible(sicr_round_expected_ibnr_numbers(erwartet))
   invisible(sicr_generate_ibnr_pools(cl, first, last,
                                      base$years_for_ibnr_pools))
   invisible(sicr_generate_xl_indices_per_claim(cl, re, idx, first, last))
   invisible(sicr_pools2matrix(p))
   invisible(sicr_ibnr_transform2dataframe(rnd))
   expect_identical(get(".Random.seed", envir = .GlobalEnv, inherits = FALSE),
                    seed_vorher)
   expect_identical(lh_serialize(cl), vorher$lcl)
   expect_identical(lh_serialize(re), vorher$re)
   expect_identical(lh_serialize(idx), vorher$idx)
   expect_identical(lh_serialize(p), vorher$p)
   expect_identical(lh_serialize(base$exposure), vorher$exp)

   expect_identical(attributes(sicr_get_additive_ibnr_model(
      cl, first, last, base$exposure, base$years_for_ibnr_pools)),
      attributes(sicr::get_additive_ibnr_model(
         cl, first, last, base$exposure, base$years_for_ibnr_pools)))
   expect_identical(attributes(sicr_ibnr_transform2dataframe(rnd)),
                    attributes(sicr::ibnr_transform2dataframe(rnd)))
   expect_identical(attributes(sicr_generate_ibnr_pools(
      cl, first, last, base$years_for_ibnr_pools)),
      attributes(sicr::generate_ibnr_pools(
         cl, first, last, base$years_for_ibnr_pools)))

   re_dup <- rbind(re, re[1, , drop = FALSE])
   a <- lh_eval(sicr_generate_xl_indices_per_claim(
      cl, re_dup, idx, first, last))
   b <- lh_eval(sicr::generate_xl_indices_per_claim(
      cl, re_dup, idx, first, last))
   expect_identical(a, b)
   expect_true(nzchar(a$error))
})

test_that("Leichte Helfer: Einbindung in Memo, prepare_ibnr und M6 bleibt bitgleich", {
   base <- sicr_benchmark_base("minimal")
   case <- sicr_scenario_build(base)
   xl_args <- list(
      claims_list = case$large_claims_list,
      reinsurance = base$reinsurance,
      indices = case$indices,
      first_orig_year = base$first_orig_year,
      last_orig_year = base$last_orig_year
   )
   .sicr_memo_reset("generate_xl_indices_per_claim")
   x1 <- do.call(sicr_memo_generate_xl_indices_per_claim, xl_args)
   x2 <- do.call(sicr_memo_generate_xl_indices_per_claim, xl_args)
   x_pkg <- do.call(sicr::generate_xl_indices_per_claim, xl_args)
   expect_identical(x1, x_pkg)
   expect_identical(lh_serialize(x1), lh_serialize(x_pkg))
   expect_identical(x2, x1)
   st_xl <- .sicr_memo_stats("generate_xl_indices_per_claim")
   expect_equal(unname(st_xl[c("hits", "misses")]), c(1L, 1L))

   m <- ibnr_count_model(
      case$large_claims_list, base$first_orig_year, base$last_orig_year,
      exposure = base$exposure,
      years_for_ibnr_pools = base$years_for_ibnr_pools,
      method = "deterministic"
   )
   expect_identical(m$deterministic_claims,
                    sicr::ibnr_transform2dataframe(m$deterministic))
   expect_identical(
      m$deterministic,
      sicr::round_expected_ibnr_numbers(
         sicr::get_expected_ibnr_numbers(
            sicr::get_additive_ibnr_model(
               case$large_claims_list, base$first_orig_year,
               base$last_orig_year, base$exposure,
               base$years_for_ibnr_pools
            ),
            base$exposure
         )
      )
   )

   custom <- new.env(parent = asNamespace("sicr"))
   kern <- .sicr_kern_env(custom)
   expect_identical(get("generate_xl_indices_per_claim", envir = kern,
                        inherits = TRUE),
                    sicr_memo_generate_xl_indices_per_claim)
   expect_identical(get("pools2matrix", envir = kern, inherits = TRUE),
                    sicr_memo_pools2matrix)
})
