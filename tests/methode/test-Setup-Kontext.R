library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Simulation.R"))
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M3.R"))
source(file.path(root, "methode", "M5.R"))
source(file.path(root, "methode", "Geschwindigkeit.R"))

ohne_zeiten <- function(x) {
   if (is.data.frame(x)) {
      for (nm in c("elapsed_seconds", "elapsed_components")) {
         if (nm %in% names(x)) x[[nm]] <- NULL
         if (nm %in% names(attributes(x))) attr(x, nm) <- NULL
      }
      return(x)
   }
   if (is.list(x)) {
      for (nm in c("elapsed_seconds", "elapsed_components")) {
         if (nm %in% names(x)) x[[nm]] <- NULL
         if (nm %in% names(attributes(x))) attr(x, nm) <- NULL
      }
      for (i in seq_along(x)) {
         if (!is.null(x[[i]])) x[[i]] <- ohne_zeiten(x[[i]])
      }
   }
   if (!is.null(attributes(x))) {
      for (nm in c("elapsed_seconds", "elapsed_components")) {
         if (nm %in% names(attributes(x))) attr(x, nm) <- NULL
      }
   }
   x
}

batch_common_args <- function(base) {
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

kontext_delta <- function(vorher, nachher, feld) {
   nms <- sort(union(names(vorher), names(nachher)))
   out <- vapply(nms, function(nm) {
      a <- if (is.null(vorher[[nm]])) 0L else as.integer(vorher[[nm]][[feld]])
      b <- if (is.null(nachher[[nm]])) 0L else as.integer(nachher[[nm]][[feld]])
      b - a
   }, integer(1))
   behalte <- out != 0L
   out <- out[behalte]
   names(out) <- nms[behalte]
   out
}

test_that("Setup-Kontext: sicr_batch() ist bitgleich und teilt alle Bausteine", {
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      argumente <- batch_common_args(base)
      ctx <- .sicr_setup_context_new()

      set.seed(20261218L)
      referenz <- do.call(sicr_batch, c(argumente,
                                        list(seeds = c(311L, 312L))))
      rng_referenz <- .Random.seed
      set.seed(20261218L)
      mit_kontext <- do.call(sicr_batch, c(argumente,
                                           list(seeds = c(311L, 312L),
                                                context = ctx)))
      rng_kontext <- .Random.seed
      expect_identical(mit_kontext, referenz, info = datensatz)
      expect_identical(serialize(mit_kontext, NULL, version = 2L),
                       serialize(referenz, NULL, version = 2L),
                       info = datensatz)
      expect_identical(rng_kontext, rng_referenz, info = datensatz)

      stats <- .sicr_setup_context_stats(ctx)
      expect_equal(stats$total[["hits"]], 0L, info = datensatz)
      expect_equal(stats$total[["misses"]], 6L, info = datensatz)
      expect_equal(sort(names(stats$components)),
                   c("annuities", "history_matrix", "pools_info",
                     "prepare_ibnr", "validation", "xl"),
                   info = datensatz)
      for (nm in names(stats$components)) {
         expect_equal(stats$components[[nm]],
                      c(hits = 0L, misses = 1L, entries = 1L),
                      info = paste(datensatz, nm))
      }

      wiederholt <- do.call(sicr_batch, c(argumente,
                                          list(seeds = c(311L, 312L),
                                               context = ctx)))
      expect_identical(wiederholt, referenz, info = datensatz)
      stats <- .sicr_setup_context_stats(ctx)
      expect_equal(stats$total[["hits"]], 6L, info = datensatz)
      expect_equal(stats$total[["misses"]], 6L, info = datensatz)
      for (nm in names(stats$components)) {
         expect_equal(stats$components[[nm]],
                      c(hits = 1L, misses = 1L, entries = 1L),
                      info = paste(datensatz, nm))
      }

      if (datensatz == "minimal") {
         ctx_detail <- .sicr_setup_context_new()
         detail_args <- c(argumente,
                          list(seeds = 311L, detailed_export = TRUE))
         ref_detail <- do.call(sicr_batch, detail_args)
         got_detail <- do.call(sicr_batch,
                               c(detail_args, list(context = ctx_detail)))
         expect_identical(got_detail, ref_detail)
         expect_equal(.sicr_setup_context_stats(ctx_detail)$total,
                      c(hits = 0L, misses = 6L))
      }
   }
})

test_that("Setup-Kontext: nur geaenderte Felder bauen Komponenten neu", {
   base <- sicr_benchmark_base("minimal")
   ctx <- .sicr_setup_context_new()
   leer <- list()
   st <- function() .sicr_setup_context_stats(ctx)$components

   sicr_tail_scenario_run(base, list(), n = 1L, seed = 31L, context = ctx)
   s1 <- st()
   expect_equal(kontext_delta(leer, s1, "misses"),
                setNames(rep(1L, 6L),
                         c("annuities", "history_matrix", "pools_info",
                           "prepare_ibnr", "validation", "xl")))
   expect_length(kontext_delta(leer, s1, "hits"), 0L)

   sicr_tail_scenario_run(base, list(), n = 1L, seed = 31L, context = ctx)
   s2 <- st()
   expect_length(kontext_delta(s1, s2, "misses"), 0L)
   expect_equal(kontext_delta(s1, s2, "hits"),
                setNames(rep(1L, 6L),
                         c("annuities", "history_matrix", "pools_info",
                           "prepare_ibnr", "validation", "xl")))

   sicr_tail_scenario_run(base, list(tail_form = "power", tail_shape = 2),
                          n = 1L, seed = 31L, context = ctx)
   s3 <- st()
   expect_equal(kontext_delta(s2, s3, "misses"), c(pools_info = 1L))
   expect_equal(kontext_delta(s2, s3, "hits"),
                c(annuities = 1L, history_matrix = 1L, prepare_ibnr = 1L,
                  validation = 1L, xl = 1L))

   sicr_tail_scenario_run(base, list(tail_form = "power", tail_shape = 2),
                          n = 1L, seed = 31L, context = ctx)
   s4 <- st()
   expect_length(kontext_delta(s3, s4, "misses"), 0L)
   expect_equal(kontext_delta(s3, s4, "hits"),
                setNames(rep(1L, 6L),
                         c("annuities", "history_matrix", "pools_info",
                           "prepare_ibnr", "validation", "xl")))

   m80 <- stress_mortality(base$mortality, base$age_shift,
                           mortality_factor = 0.8)
   sicr_tail_scenario_run(
      base,
      list(mortality = m80$mortality,
           tail_form = "power", tail_shape = 2),
      n = 1L, seed = 31L, context = ctx
   )
   s5 <- st()
   expect_equal(kontext_delta(s4, s5, "misses"),
                c(annuities = 1L, validation = 1L))
   expect_equal(kontext_delta(s4, s5, "hits"),
                c(history_matrix = 1L, pools_info = 1L, prepare_ibnr = 1L,
                  xl = 1L))

   sicr_tail_scenario_run(base, list(threshold = 320000),
                          n = 1L, seed = 31L, context = ctx)
   s6 <- st()
   expect_equal(kontext_delta(s5, s6, "misses"),
                c(annuities = 1L, history_matrix = 1L, pools_info = 1L,
                  prepare_ibnr = 1L, xl = 1L))
   expect_equal(kontext_delta(s5, s6, "hits"), c(validation = 1L))
})

test_that("Setup-Kontext: Grenzfaelle, Warnungen, Fehler und Fallbacks sind exakt", {
   base <- sicr_benchmark_base("minimal")

   varianten <- list(
      ohne_rv = list(reinsurance = NULL),
      ohne_aktive_renten = list(active_annuities = NULL),
      leere_aktive_renten = list(active_annuities =
                                    base$active_annuities[0, , drop = FALSE]),
      ohne_zukunfts_renten = list(pool_of_annuities = NULL),
      ohne_alles = list(active_annuities = NULL, reinsurance = NULL,
                        pool_of_annuities = NULL)
   )
   for (nm in names(varianten)) {
      b <- base
      ov <- varianten[[nm]]
      for (feld in names(ov)) b[[feld]] <- ov[[feld]]
      ctx <- .sicr_setup_context_new()
      set.seed(91)
      referenz <- sicr_scenario_run(b, list(), n = 1L, seed = 5L)
      rng_referenz <- .Random.seed
      set.seed(91)
      mit_kontext <- sicr_scenario_run(b, list(), n = 1L, seed = 5L,
                                       context = ctx)
      rng_kontext <- .Random.seed
      a <- ohne_zeiten(referenz)
      got <- ohne_zeiten(mit_kontext)
      expect_identical(got, a, info = nm)
      expect_identical(serialize(got, NULL, version = 2L),
                       serialize(a, NULL, version = 2L), info = nm)
      expect_identical(rng_kontext, rng_referenz, info = nm)
      expect_equal(.sicr_setup_context_stats(ctx)$total[["misses"]], 6L,
                   info = nm)
      expect_equal(.sicr_setup_context_stats(ctx)$total[["hits"]], 0L,
                   info = nm)
   }

   argumente <- batch_common_args(base)
   argumente$seeds <- c(11L, 12L)
   argumente$pools <- unserialize(serialize(argumente$pools, NULL))
   attr(argumente$pools, "index_year") <- 1900L
   sammle <- function(fun) {
      warnungen <- list()
      set.seed(3)
      wert <- withCallingHandlers(
         fun(),
         warning = function(w) {
            warnungen[[length(warnungen) + 1L]] <<- list(
               message = conditionMessage(w),
               call = deparse(conditionCall(w))
            )
            invokeRestart("muffleWarning")
         }
      )
      list(wert = wert, warnungen = warnungen, rng = .Random.seed)
   }
   ctx <- .sicr_setup_context_new()
   referenz <- sammle(function() do.call(sicr_batch, argumente))
   mit_kontext <- sammle(function() {
      do.call(sicr_batch, c(argumente, list(context = ctx)))
   })
   expect_identical(mit_kontext$wert, referenz$wert)
   expect_identical(mit_kontext$warnungen, referenz$warnungen)
   expect_length(mit_kontext$warnungen, 1L)
   expect_identical(mit_kontext$rng, referenz$rng)
   stats <- .sicr_setup_context_stats(ctx)
   expect_equal(stats$components$validation[["misses"]], 1L)
   expect_equal(stats$components$validation[["entries"]], 0L)
   expect_equal(stats$total[["misses"]], 1L)

   # Die Warnung wird nicht als Kontexttreffer gespeichert.
   mit_kontext2 <- sammle(function() {
      do.call(sicr_batch, c(argumente, list(context = ctx)))
   })
   expect_identical(mit_kontext2$warnungen, referenz$warnungen)
   stats <- .sicr_setup_context_stats(ctx)
   expect_equal(stats$components$validation[["misses"]], 2L)
   expect_equal(stats$components$validation[["hits"]], 0L)
   expect_equal(stats$components$validation[["entries"]], 0L)

   fehler_argumente <- batch_common_args(base)
   fehler_argumente$seeds <- 11L
   fehler_argumente$mortality <- data.frame(foo = 1)
   fange <- function(fun) {
      tryCatch(fun(), error = function(e) {
         list(message = conditionMessage(e),
              call = deparse(conditionCall(e)))
      })
   }
   ref_fehler <- fange(function() do.call(sicr_batch, fehler_argumente))
   got_fehler <- fange(function() {
      do.call(sicr_batch,
              c(fehler_argumente,
                list(context = .sicr_setup_context_new())))
   })
   expect_identical(got_fehler, ref_fehler)
   expect_match(got_fehler$message, "mortality")

   # pools_list, summary/progress und eigene Hooks umgehen den Kontext.
   pfeile <- batch_common_args(base)
   pfeile$seeds <- 11L
   ctx_pools <- .sicr_setup_context_new()
   ref_pools <- do.call(sicr_batch,
                        c(pfeile, list(pools_list = list(pfeile$pools))))
   got_pools <- do.call(sicr_batch,
                        c(pfeile, list(pools_list = list(pfeile$pools),
                                       context = ctx_pools)))
   expect_identical(got_pools, ref_pools)
   expect_equal(.sicr_setup_context_stats(ctx_pools)$total,
                c(hits = 0L, misses = 0L))

   standard <- .m5_make_sicr(.m5_check_tail("power", 2, 1), "none")
   expect_true(.sicr_context_supported_sim(sicr::sicr))
   expect_true(.sicr_context_supported_sim(standard))
   expect_false(.sicr_context_supported_sim(function(x) x))
   aufrufe <- new.env(parent = emptyenv())
   aufrufe$n <- 0L
   hook_fun <- sicr::sicr
   hook_env <- new.env(parent = asNamespace("sicr"))
   hook_env$generate_annuity_probabilities <- function(...) {
      aufrufe$n <- aufrufe$n + 1L
      sicr::generate_annuity_probabilities(...)
   }
   environment(hook_fun) <- hook_env
   expect_false(.sicr_context_supported_sim(hook_fun))
   ctx_hook <- .sicr_setup_context_new()
   hook_args <- batch_common_args(base)
   hook_args$seeds <- 11L
   hook_args$sim_fun <- hook_fun
   ref_hook <- do.call(sicr_batch, hook_args)
   got_hook <- do.call(sicr_batch,
                       c(hook_args, list(context = ctx_hook)))
   expect_identical(got_hook, ref_hook)
   expect_gt(aufrufe$n, 0L)
   expect_equal(.sicr_setup_context_stats(ctx_hook)$total,
                c(hits = 0L, misses = 0L))

   # Eigener Hook mit geaendertem Prefix und leerer Umgebung muss den Kontext
   # umgehen; sonst wuerde der Kontext-Prefix den Hook-Prefix ersetzen.
   prefix_hook <- sicr::sicr
   exprs <- as.list(body(prefix_hook))
   idx <- which(vapply(exprs, function(e) {
      is.call(e) && identical(e[[1L]], as.name("<-")) &&
         identical(e[[2L]], as.name("include_reinsurance"))
   }, logical(1L)))
   expect_length(idx, 1L)
   exprs[[idx]] <- quote(include_reinsurance <- FALSE)
   body(prefix_hook) <- as.call(exprs)
   environment(prefix_hook) <- new.env(parent = asNamespace("sicr"))
   expect_false(.sicr_context_supported_sim(prefix_hook))
   prefix_args <- batch_common_args(base)
   prefix_args$seeds <- 11L
   prefix_args$sim_fun <- prefix_hook
   ref_prefix <- do.call(sicr_batch, prefix_args)
   standard_args <- prefix_args
   standard_args$sim_fun <- NULL
   standard_result <- do.call(sicr_batch, standard_args)
   expect_false(identical(ref_prefix, standard_result))
   ctx_prefix <- .sicr_setup_context_new()
   got_prefix <- do.call(sicr_batch,
                         c(prefix_args, list(context = ctx_prefix)))
   expect_identical(got_prefix, ref_prefix)
   expect_equal(.sicr_setup_context_stats(ctx_prefix)$total,
                c(hits = 0L, misses = 0L))
})

test_that("Setup-Kontext: Szenario-, Kalibrierungs- und Zeitreihen-Huellen sind bitgleich", {
   base <- sicr_benchmark_base("minimal")
   m80 <- stress_mortality(base$mortality, base$age_shift,
                           mortality_factor = 0.8)
   pruefe <- function(label, lauf) {
      ctx <- .sicr_setup_context_new()
      set.seed(777)
      referenz <- lauf(NULL)
      rng_referenz <- .Random.seed
      set.seed(777)
      mit_kontext <- lauf(ctx)
      rng_kontext <- .Random.seed
      a <- ohne_zeiten(referenz)
      b <- ohne_zeiten(mit_kontext)
      expect_identical(b, a, info = label)
      expect_identical(serialize(b, NULL, version = 2L),
                       serialize(a, NULL, version = 2L), info = label)
      expect_identical(rng_kontext, rng_referenz, info = label)
      stats <- .sicr_setup_context_stats(ctx)
      expect_true(stats$total[["hits"]] + stats$total[["misses"]] > 0L,
                  info = label)
      invisible(stats)
   }

   pruefe("sicr_scenarios", function(ctx) {
      sicr_scenarios(
         base,
         list(a = list(), b = list(threshold = 320000),
              c = list(mortality = m80$mortality)),
         n = 1L, seed = 13L, context = ctx
      )
   })
   pruefe("sicr_tail_scenarios", function(ctx) {
      sicr_tail_scenarios(
         base,
         list(a = list(), b = list(tail_form = "power", tail_shape = 2),
              c = list(start_of_tail = 15L)),
         n = 1L, seed = 15L, context = ctx
      )
   })
   pruefe("sicr_tail_scenario_calibration", function(ctx) {
      sicr_tail_scenario_calibration(
         base,
         scenarios = list(a = list(),
                          b = list(tail_form = "power", tail_shape = 2),
                          c = list(annuity_tail = "none")),
         n = 1L, seed = 16L, horizons = 1L, progress = FALSE,
         groups = "reserve_class", views = "gross", context = ctx
      )
   })
   pruefe("sicr_tail_scenario_timeseries", function(ctx) {
      sicr_tail_scenario_timeseries(
         base,
         list(s1 = list(valuation_year = 2022L,
                        base_overrides = list(index_year = 2022L),
                        package_version = "1.1.1")),
         scenarios = list(tail_fast = list(tail_form = "power",
                                           tail_shape = 2)),
         n = 1L, seed = 17L, views = "claims",
         groups = "reserve_class", context = ctx
      )
   })
   for (datensatz in c("minimal", "full")) {
      b <- sicr_benchmark_base(datensatz)
      pruefe(paste("sicr_tail_scenario_run", datensatz), function(ctx) {
         sicr_tail_scenario_run(
            b,
            list(tail_form = "power", tail_shape = 2, annuity_tail = "none"),
            n = 1L, seed = 14L, context = ctx
         )
      })
   }

   expect_error(.sicr_setup_context_stats(list()), "context muss")
   expect_error(sicr_scenarios(base, list(a = list()), n = 1L, seed = 1L,
                               context = list()),
                "context muss NULL oder ein Setup-Kontext sein")
   expect_error(sicr_tail_scenarios(base, list(a = list()), n = 1L,
                                    seed = 1L, context = list()),
                "context muss NULL oder ein Setup-Kontext sein")
   expect_error(sicr_tail_scenario_calibration(
      base, scenarios = list(a = list()), n = 1L, seed = 1L,
      progress = FALSE, context = list()
   ), "context muss NULL oder ein Setup-Kontext sein")
   expect_error(sicr_tail_scenario_timeseries(
      base,
      list(s1 = list(valuation_year = 2022L,
                     base_overrides = list(index_year = 2022L))),
      n = 1L, seed = 1L, views = "claims", context = list()
   ), "context muss NULL oder ein Setup-Kontext sein")
   expect_error(sicr_batch(1L, pools_list = list(sicr_scenario_build(base)$pools),
                           context = list()),
                "context muss NULL oder ein Setup-Kontext sein")
})

test_that("Setup-Kontext: nichtlineare Pool-Tails nutzen den schnellen Pfad exakt", {
   for (datensatz in c("minimal", "full")) {
      base <- sicr_benchmark_base(datensatz)
      vb <- .m5_vignette_base(base, base$last_orig_year - 1L)
      cache <- sicr_case_cache_new()
      ctx <- .m2_scenario_context(vb, cache)
      extended <- ctx$baue_vorbereitung()$extended
      specs <- if (datensatz == "minimal") {
         list(c("power", 2, 1), c("power", 0.5, 1),
              c("exponential", 1, 0.1))
      } else {
         list(c("power", 2, 1))
      }
      for (spec in specs) {
         tf <- .m5_tail_fun(spec[[1L]], as.numeric(spec[[2L]]),
                            as.numeric(spec[[3L]]))
         gp <- sicr::generate_pools
         env <- new.env(parent = asNamespace("sicr"))
         env$tail_factor <- tf
         environment(gp) <- env
         argumente <- list(
            extended_claims_data = extended,
            reserve_classes = vb$reserve_classes,
            years_for_pools = vb$years_for_pools,
            start_of_tail = vb$start_of_tail,
            end_of_tail = vb$end_of_tail,
            lower_outlier_limit = -Inf,
            upper_outlier_limit = Inf,
            pool_of_annuities = vb$pool_of_annuities
         )
         referenz <- do.call(gp, argumente)
         schnell <- do.call(sicr_generate_pools,
                            c(argumente, list(tail_factor = tf)))
         info <- paste(datensatz, paste(spec, collapse = "/"))
         expect_identical(schnell, referenz, info = info)
         expect_identical(serialize(schnell, NULL, version = 2L),
                          serialize(referenz, NULL, version = 2L),
                          info = info)
         default_pools <- do.call(sicr_generate_pools, argumente)
         expect_false(identical(schnell, default_pools), info = info)
      }
      if (datensatz == "minimal") {
         linear <- do.call(sicr_generate_pools,
                           c(argumente, list(tail_factor = sicr::tail_factor)))
         expect_identical(linear, default_pools)
      }
   }
})

test_that("Setup-Kontext: effektive Schluessel vergleichen strikt", {
   .m2_case_key_reset()
   on.exit(.m2_case_key_reset(), add = TRUE)
   x0 <- list(v = 0, df = data.frame(a = c(1, 2)))
   xn <- list(v = -0, df = data.frame(a = c(1, 2)))
   k0 <- .m2_case_key(x0)
   kn <- .m2_case_key(xn)
   expect_identical(k0, serialize(x0, NULL, version = 2L))
   expect_identical(kn, serialize(xn, NULL, version = 2L))
   expect_false(identical(k0, kn))

   xa <- list(t = structure(1, a = 1, b = 2))
   xb <- list(t = structure(1, b = 2, a = 1))
   ka <- .m2_case_key(xa)
   kb <- .m2_case_key(xb)
   expect_identical(ka, serialize(xa, NULL, version = 2L))
   expect_identical(kb, serialize(xb, NULL, version = 2L))
   expect_false(identical(ka, kb))

   cache <- sicr_case_cache_new()
   erst <- .m2_case_prep_get(cache, .m2_case_effective_key(xa),
                             function() "a")
   zweit <- .m2_case_prep_get(cache, .m2_case_effective_key(xb),
                              function() "b")
   expect_false(erst$hit)
   expect_false(zweit$hit)
   expect_identical(erst$value, "a")
   expect_identical(zweit$value, "b")
   expect_equal(sicr_case_cache_stats(cache)[["prep_misses"]], 2L)
   dritt <- .m2_case_prep_get(cache, .m2_case_effective_key(xa),
                              function() "neu")
   expect_true(dritt$hit)
   expect_identical(dritt$value, "a")
   expect_equal(sicr_case_cache_stats(cache)[["prep_hits"]], 1L)

   ctx <- .sicr_setup_context_new()
   e1 <- .sicr_context_component_get(ctx, "probe", list(0), function() "0")
   e2 <- .sicr_context_component_get(ctx, "probe", list(-0),
                                     function() "-0")
   expect_true(isTRUE(e1$ok))
   expect_true(isTRUE(e2$ok))
   expect_identical(e1$value, "0")
   expect_identical(e2$value, "-0")
   st <- .sicr_setup_context_stats(ctx)
   expect_equal(st$total[["misses"]], 2L)
   expect_equal(st$total[["hits"]], 0L)
})
