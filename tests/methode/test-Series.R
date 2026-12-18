library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "M3.R"))
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M5.R"))
source(file.path(root, "methode", "Geschwindigkeit.R"))

ser_serialize <- function(x) serialize(x, NULL, version = 2L)

ser_args <- function(datensatz, seed = 12345L) {
   base <- sicr_benchmark_base(datensatz)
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
      seed = seed,
      progress = FALSE
   )
}

ser_capture <- function(expr) {
   warns <- list()
   value <- tryCatch(
      withCallingHandlers(
         expr,
         warning = function(w) {
            warns[[length(warns) + 1L]] <<- w
            invokeRestart("muffleWarning")
         }
      ),
      error = function(e) e
   )
   list(value = value, warnings = warns)
}

ser_compare <- function(a, args, label = NULL) {
   set.seed(9911)
   pkg <- do.call(sicr::sicr_series, c(args, a))
   pkg_rng <- .Random.seed
   set.seed(9911)
   lok <- do.call(sicr_series, c(args, a))
   lok_rng <- .Random.seed
   expect_identical(lok, pkg, info = label)
   expect_identical(ser_serialize(lok), ser_serialize(pkg), info = label)
   expect_identical(lok_rng, pkg_rng, info = label)
   invisible(list(pkg = pkg, lok = lok))
}

ser_ast_has_call <- function(e, name) {
   if (!is.call(e)) return(FALSE)
   if (identical(e[[1L]], as.name(name))) return(TRUE)
   any(vapply(as.list(e)[-1L], function(x) {
      !is.null(x) && ser_ast_has_call(x, name)
   }, logical(1L)))
}

ser_ast_has_string <- function(e, target) {
   if (is.character(e) && length(e) == 1L && !is.na(e) &&
       identical(e, target)) {
      return(TRUE)
   }
   if (!is.call(e) && !is.pairlist(e) && !is.expression(e)) return(FALSE)
   any(vapply(as.list(e), function(x) {
      !is.null(x) && ser_ast_has_string(x, target)
   }, logical(1L)))
}

ser_script_sources_m3 <- function(path) {
   exprs <- parse(file = path, keep.source = FALSE)
   any(vapply(as.list(exprs), function(e) {
      ser_ast_has_call(e, "source") && ser_ast_has_string(e, "M3.R")
   }, logical(1L)))
}

ser_child_rscript <- function(lines) {
   script <- tempfile("series_child_", fileext = ".R")
   on.exit(unlink(script), add = TRUE)
   writeLines(lines, script, useBytes = TRUE)
   rscript <- file.path(R.home("bin"), "Rscript")
   root_abs <- normalizePath(root, mustWork = TRUE)
   log <- suppressWarnings(system2(
      rscript,
      shQuote(script),
      stdout = TRUE, stderr = TRUE,
      env = paste0("AKTUAR_ROOT=", shQuote(root_abs))
   ))
   status <- attr(log, "status")
   list(ok = is.null(status) || identical(status, 0L),
        log = log, status = status)
}

test_that("Series: lokaler Wrapper entspricht Paket auf minimal und full", {
   faelle <- list(
      list(ds = "minimal", n = 1L,
           cols = "Claim_payments", drop = TRUE),
      list(ds = "minimal", n = 2L,
           cols = c("Claim_payments", "Gross_sum"), drop = FALSE),
      list(ds = "minimal", n = 2L,
           cols = c("Reserve_class", "Dev_year",
                    "Random_sampling_index"), drop = TRUE),
      list(ds = "minimal", n = 2L,
           cols = c("Reinsurance_sum", "Reinsurance_xl",
                    "Reinsurance_quota_share"), drop = FALSE),
      list(ds = "full", n = 1L,
           cols = "Claim_payments", drop = TRUE),
      list(ds = "full", n = 2L,
           cols = "Claim_payments", drop = TRUE)
   )
   for (f in faelle) {
      args <- ser_args(f$ds)
      a <- list(n = f$n, columns = f$cols,
                drop_ibnr_claims = f$drop)
      label <- paste(f$ds, f$n, paste(f$cols, collapse = ","), f$drop)
      out <- ser_compare(a, args, label)
      expect_identical(dimnames(out$lok)[[3]],
                       as.character(12345:(12345 + f$n - 1L)),
                       info = label)
      expect_identical(attr(out$lok, "last_orig_year"),
                       args$last_orig_year, info = label)
      expect_identical(attr(out$lok, "columns"), f$cols, info = label)
      expect_identical(attr(out$lok, "large_claims_list"),
                       args$large_claims_list, info = label)
      expect_identical(names(attributes(out$lok)),
                       c("dim", "dimnames", "last_orig_year", "columns",
                         "large_claims_list"), info = label)
   }

   # Alle 15 Ebenen und wiederholte/umgeordnete Spaltenauswahl.
   args <- ser_args("minimal")
   alle <- c("Gross_sum", "Reinsurance_sum", "Claim_payments",
             "Active_annuities_payments", "Future_annuities_payments",
             "Reinsurance_xl", "Reinsurance_quota_share",
             "Reserve_class", "Dev_year", "Future_annuities_index1",
             "Future_annuities_index2", "Future_annuities_index3",
             "Future_annuities_index4", "Future_annuities_index5",
             "Random_sampling_index")
   ser_compare(list(n = 2L, columns = alle, drop_ibnr_claims = FALSE),
               args, "alle Ebenen")
   ser_compare(list(n = 2L,
                    columns = c("Gross_sum", "Claim_payments", "Gross_sum"),
                    drop_ibnr_claims = TRUE),
               args, "wiederholte Spalten")
})

test_that("Series: Setup-Sharing ist aktiv, gecacht und mehrfach bitgleich", {
   .sicr_batch_cache_reset()
   .sicr_memo_reset()
   args <- ser_args("minimal")
   a <- list(n = 2L, columns = "Claim_payments")
   expect_false(exists("series_function", envir = .sicr_batch_cache,
                       inherits = FALSE))
   vorher <- .sicr_batch_cache_stats()

   set.seed(123)
   r1 <- do.call(sicr_series, c(args, a))
   rng1 <- .Random.seed
   expect_true(exists("series_function", envir = .sicr_batch_cache,
                      inherits = FALSE))
   nachher <- .sicr_batch_cache_stats()
   expect_gt(nachher[["misses"]], vorher[["misses"]])

   set.seed(123)
   r2 <- do.call(sicr_series, c(args, a))
   rng2 <- .Random.seed
   expect_identical(r2, r1)
   expect_identical(rng2, rng1)
   expect_identical(.sicr_batch_cache_stats(), nachher)

   .sicr_batch_cache_reset()
   expect_false(exists("series_function", envir = .sicr_batch_cache,
                       inherits = FALSE))
   set.seed(123)
   r3 <- do.call(sicr_series, c(args, a))
   expect_identical(r3, r1)
   expect_true(exists("series_function", envir = .sicr_batch_cache,
                      inherits = FALSE))

   set.seed(321)
   p1 <- do.call(sicr::sicr_series, c(args, a))
   p2 <- do.call(sicr::sicr_series, c(args, a))
   p_rng <- .Random.seed
   set.seed(321)
   l1 <- do.call(sicr_series, c(args, a))
   l2 <- do.call(sicr_series, c(args, a))
   l_rng <- .Random.seed
   expect_identical(l1, p1)
   expect_identical(l2, p2)
   expect_identical(l1, l2)
   expect_identical(l_rng, p_rng)
})

test_that("Series: Warnungen, Fehler und conditionCall entsprechen Paket", {
   args <- ser_args("minimal")

   # Attributwarnung: eine Warnung je Realisation mit identischem Call.
   args_w <- args
   attr(args_w$pools, "index_year") <-
      attr(args_w$pools, "index_year") + 1L
   a_w <- list(n = 3L, columns = "Claim_payments")
   set.seed(777)
   pkg_w <- ser_capture(do.call(sicr::sicr_series, c(args_w, a_w)))
   pkg_rng <- .Random.seed
   set.seed(777)
   lok_w <- ser_capture(do.call(sicr_series, c(args_w, a_w)))
   lok_rng <- .Random.seed
   expect_identical(lok_w$value, pkg_w$value)
   expect_identical(lok_rng, pkg_rng)
   expect_length(pkg_w$warnings, 3L)
   expect_identical(length(lok_w$warnings), length(pkg_w$warnings))
   expect_identical(vapply(lok_w$warnings, conditionMessage, ""),
                    vapply(pkg_w$warnings, conditionMessage, ""))
   expect_identical(lapply(lok_w$warnings, conditionCall),
                    lapply(pkg_w$warnings, conditionCall))
   expect_identical(ser_serialize(lok_w$warnings),
                    ser_serialize(pkg_w$warnings))

   # Warnung aus generate_annuity_probabilities(): je Realisation wiederholt,
   # Botschaft und Call-Deparse entsprechen dem Paket.
   args_h <- args
   poa <- args_h$pools[[3L]]
   poa$Birth_year[1L] <- 1900
   args_h$pools[[3L]] <- poa
   a_h <- list(n = 2L, columns = "Claim_payments")
   set.seed(778)
   pkg_h <- ser_capture(do.call(sicr::sicr_series, c(args_h, a_h)))
   pkg_rng <- .Random.seed
   set.seed(778)
   lok_h <- ser_capture(do.call(sicr_series, c(args_h, a_h)))
   lok_rng <- .Random.seed
   expect_identical(lok_h$value, pkg_h$value)
   expect_identical(lok_rng, pkg_rng)
   expect_length(pkg_h$warnings, 2L)
   expect_identical(length(lok_h$warnings), length(pkg_h$warnings))
   expect_identical(vapply(lok_h$warnings, conditionMessage, ""),
                    vapply(pkg_h$warnings, conditionMessage, ""))
   expect_identical(
      lapply(lok_h$warnings, function(w) deparse(conditionCall(w))),
      lapply(pkg_h$warnings, function(w) deparse(conditionCall(w)))
   )

   # Setup-Fehler: Botschaft, Klasse, Call und serialisierte Bedingung gleich.
   args_e <- args
   args_e$active_annuities <- data.frame(bad = 1)
   a_e <- list(n = 2L, columns = "Claim_payments")
   pkg_e <- NULL
   lok_e <- NULL
   capture.output({
      pkg_e <- tryCatch(
         do.call(sicr::sicr_series, c(args_e, a_e)),
         error = function(e) e
      )
   })
   capture.output({
      lok_e <- tryCatch(
         do.call(sicr_series, c(args_e, a_e)),
         error = function(e) e
      )
   })
   expect_true(inherits(lok_e, "error"))
   expect_identical(conditionMessage(lok_e), conditionMessage(pkg_e))
   expect_identical(conditionCall(lok_e), conditionCall(pkg_e))
   expect_identical(class(lok_e), class(pkg_e))
   expect_identical(ser_serialize(lok_e), ser_serialize(pkg_e))

   # Ungueltige Spaltenauswahl und fehlendes Pflichtargument nutzen den
   # Paket-Fallback mit identischer Bedingung inklusive conditionCall.
   for (fall in list(
      list(label = "Spalten", a = c(args, list(n = 1L, columns = "Foo"))),
      list(label = "Pflichtargument",
           a = c(args[setdiff(names(args), "history")],
                 list(n = 1L, columns = "Claim_payments")))
   )) {
      pkg_c <- tryCatch(
         do.call(sicr::sicr_series, fall$a),
         error = function(e) e
      )
      lok_c <- tryCatch(
         do.call(sicr_series, fall$a),
         error = function(e) e
      )
      expect_true(inherits(lok_c, "error"), info = fall$label)
      expect_identical(conditionMessage(lok_c), conditionMessage(pkg_c),
                       info = fall$label)
      expect_identical(conditionCall(lok_c), conditionCall(pkg_c),
                       info = fall$label)
      expect_identical(class(lok_c), class(pkg_c), info = fall$label)
      expect_identical(ser_serialize(lok_c), ser_serialize(pkg_c),
                       info = fall$label)
   }
})

test_that("Series: progress = TRUE und ungewoehnliche n nutzen Paket-Fallback", {
   args <- ser_args("minimal")
   args_np <- args
   args_np$progress <- NULL

   # Auch der Paket-Default progress = TRUE (ohne Argument) bleibt erhalten.
   set.seed(554)
   capture.output(
      pkg_d <- do.call(sicr::sicr_series,
                       c(args_np, list(n = 1L, columns = "Claim_payments")))
   )
   pkg_d_rng <- .Random.seed
   set.seed(554)
   ausgabe_d <- capture.output(
      lok_d <- do.call(sicr_series,
                       c(args_np, list(n = 1L, columns = "Claim_payments")))
   )
   lok_d_rng <- .Random.seed
   expect_identical(lok_d, pkg_d)
   expect_identical(lok_d_rng, pkg_d_rng)
   expect_true(any(grepl("1 of 1", ausgabe_d, fixed = TRUE)))

   set.seed(555)
   capture.output(
      pkg_p <- do.call(sicr::sicr_series,
                       c(args_np, list(n = 2L, columns = "Claim_payments",
                                       progress = TRUE)))
   )
   pkg_rng <- .Random.seed
   set.seed(555)
   ausgabe <- capture.output(
      lok_p <- do.call(sicr_series,
                       c(args_np, list(n = 2L, columns = "Claim_payments",
                                       progress = TRUE)))
   )
   lok_rng <- .Random.seed
   expect_identical(lok_p, pkg_p)
   expect_identical(ser_serialize(lok_p), ser_serialize(pkg_p))
   expect_identical(lok_rng, pkg_rng)
   expect_true(any(grepl("1 of 2", ausgabe, fixed = TRUE)))
   expect_true(any(grepl("2 of 2", ausgabe, fixed = TRUE)))
   expect_true(any(grepl("100%", ausgabe, fixed = TRUE)))

   # Nicht-ganzzahliges n wird exakt wie im Paket behandelt.
   set.seed(556)
   pkg_f <- do.call(sicr::sicr_series,
                    c(args, list(n = 1.5, columns = "Claim_payments")))
   pkg_rng <- .Random.seed
   set.seed(556)
   lok_f <- do.call(sicr_series,
                    c(args, list(n = 1.5, columns = "Claim_payments")))
   lok_rng <- .Random.seed
   expect_identical(lok_f, pkg_f)
   expect_identical(lok_rng, pkg_rng)
})

test_that("Series: Umgebungs-Hooks werden wie im Paket ignoriert", {
   args <- ser_args("minimal")
   a <- list(n = 1L, columns = "Claim_payments")
   alte <- list()
   for (nm in c("tail_factor", "prepare_ibnr",
                "generate_annuity_probabilities")) {
      if (exists(nm, envir = .GlobalEnv, inherits = FALSE)) {
         alte[[nm]] <- get(nm, envir = .GlobalEnv, inherits = FALSE)
      }
      assign(nm, function(...) stop("globaler Hook ", nm),
             envir = .GlobalEnv)
   }
   on.exit({
      for (nm in c("tail_factor", "prepare_ibnr",
                   "generate_annuity_probabilities")) {
         if (nm %in% names(alte)) {
            assign(nm, alte[[nm]], envir = .GlobalEnv)
         } else if (exists(nm, envir = .GlobalEnv, inherits = FALSE)) {
            rm(list = nm, envir = .GlobalEnv)
         }
      }
   }, add = TRUE)

   set.seed(557)
   pkg <- do.call(sicr::sicr_series, c(args, a))
   pkg_rng <- .Random.seed
   set.seed(557)
   lok <- do.call(sicr_series, c(args, a))
   lok_rng <- .Random.seed
   expect_identical(lok, pkg)
   expect_identical(ser_serialize(lok), ser_serialize(pkg))
   expect_identical(lok_rng, pkg_rng)
})

test_that("Series: JIT-Zustand und Package-Fallback werden exakt wiederhergestellt", {
   args <- ser_args("minimal")
   a <- list(n = 1L, columns = "Claim_payments")

   alt <- compiler::enableJIT(-1L)
   on.exit(compiler::enableJIT(alt), add = TRUE)
   compiler::enableJIT(3L)
   set.seed(558)
   lok <- do.call(sicr_series, c(args, a))
   expect_identical(compiler::enableJIT(-1L), 3L)

   bad <- args
   bad$active_annuities <- data.frame(bad = 1)
   expect_error(do.call(sicr_series, c(bad, a)))
   expect_identical(compiler::enableJIT(-1L), 3L)

   args_p <- args
   args_p$progress <- TRUE
   capture.output(do.call(sicr_series, c(args_p, a)))
   expect_identical(compiler::enableJIT(-1L), 3L)

   compiler::enableJIT(0L)
   expect_identical(do.call(sicr_series, c(args, a)), lok)
   expect_identical(compiler::enableJIT(-1L), 0L)
   compiler::enableJIT(alt)

   # Ein Fehler in der Huelle selbst faellt unveraendert auf das Paket
   # zurueck und hinterlaesst weder Ergebnis- noch RNG- oder JIT-Aenderung.
   alte_fun <- .sicr_series_function
   on.exit(assign(".sicr_series_function", alte_fun, envir = .GlobalEnv),
           add = TRUE)
   assign(".sicr_series_function", function() stop("Huelle nicht verfuegbar"),
          envir = .GlobalEnv)
   set.seed(559)
   pkg <- do.call(sicr::sicr_series, c(args, a))
   pkg_rng <- .Random.seed
   set.seed(559)
   fallback <- do.call(sicr_series, c(args, a))
   fallback_rng <- .Random.seed
   expect_identical(fallback, pkg)
   expect_identical(ser_serialize(fallback), ser_serialize(pkg))
   expect_identical(fallback_rng, pkg_rng)
   expect_identical(compiler::enableJIT(-1L), alt)
})

test_that("Series: M3-/M8-Pfade erreichen den lokalen Wrapper", {
   expect_true(exists("sicr_series", envir = .GlobalEnv, mode = "function"))
   expect_false(identical(sicr_series, sicr::sicr_series))
   expect_true(exists(".sicr_series_function", envir = .GlobalEnv,
                      mode = "function"))

   # Echte Code-Pfade (geparster AST, keine Kommentartreffer) statt grep:
   # alle drei Skripte sourcen methode/M3.R und erhalten so den Wrapper.
   for (skript in c("methode_m3.R", "methode_m8.R",
                    "methode_kalibrierung_casdatasets.R")) {
      expect_true(ser_script_sources_m3(
         file.path(root, "skripte", skript)
      ), info = skript)
   }

   # Frischer R-Prozess: nur M3.R (nach library(sicr)) darf den lokalen
   # Wrapper definieren; spaetere M2-/M5-Sources koennen ihn nicht maskieren.
   child_m3 <- ser_child_rscript(c(
      'suppressPackageStartupMessages(library(sicr))',
      'root <- Sys.getenv("AKTUAR_ROOT")',
      'stopifnot(nzchar(root))',
      'source(file.path(root, "methode", "M3.R"))',
      'stopifnot(exists("sicr_series", envir = .GlobalEnv, inherits = FALSE))',
      'stopifnot(is.function(get("sicr_series", envir = .GlobalEnv)))',
      'stopifnot(!identical(get("sicr_series", envir = .GlobalEnv),',
      '                       sicr::sicr_series))',
      'stopifnot(exists(".sicr_series_function", envir = .GlobalEnv,',
      '                     inherits = FALSE))',
      'cat("SERIES_WRAPPER_OK\\n")'
   ))
   expect_true(child_m3$ok, info = paste(child_m3$log, collapse = "\n"))

   # Frischer R-Prozess fuer den M8-Pfad: M3.R und M8.R in Skriptreihenfolge,
   # ohne spaetere Methode-Dateien, danach existiert der lokale Wrapper.
   child_m8 <- ser_child_rscript(c(
      'suppressPackageStartupMessages(library(sicr))',
      'root <- Sys.getenv("AKTUAR_ROOT")',
      'stopifnot(nzchar(root))',
      'source(file.path(root, "methode", "M3.R"))',
      'source(file.path(root, "methode", "M8.R"))',
      'stopifnot(exists("sicr_series", envir = .GlobalEnv, inherits = FALSE))',
      'stopifnot(is.function(get("sicr_series", envir = .GlobalEnv)))',
      'stopifnot(!identical(get("sicr_series", envir = .GlobalEnv),',
      '                       sicr::sicr_series))',
      'stopifnot(exists("sicr_m3_cell_residuals", envir = .GlobalEnv,',
      '                     inherits = FALSE))',
      'cat("SERIES_WRAPPER_OK\\n")'
   ))
   expect_true(child_m8$ok, info = paste(child_m8$log, collapse = "\n"))
})
