library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "Simulation.R"))
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M5.R"))
source(file.path(root, "methode", "Geschwindigkeit.R"))

ohne_zeiten <- function(x) {
   if (is.list(x) && !is.data.frame(x)) {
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

fange_ausgabe <- function(expr) {
   warns <- character(0)
   fehler <- NULL
   wert <- tryCatch(
      withCallingHandlers(
         expr,
         warning = function(w) {
            warns <<- c(warns, conditionMessage(w))
            invokeRestart("muffleWarning")
         }
      ),
      error = function(e) {
         fehler <<- conditionMessage(e)
         NULL
      }
   )
   list(wert = wert, warns = warns, fehler = fehler)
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

referenz_batch <- function(seeds, sim_fun, args, detailed_export = NULL) {
   out <- vector("list", length(seeds))
   for (i in seq_along(seeds)) {
      a <- args
      a$n <- 1L
      a$seed <- seeds[[i]]
      if (!is.null(detailed_export)) a$detailed_export <- detailed_export
      out[[i]] <- do.call(sim_fun, a)
   }
   out
}

standard_args_kompakt <- function(ds) {
   base <- sicr_benchmark_base(ds)
   szenarien <- sicr_tail_scenario_grid(base)[
      c("tail_fast", "annuity_tail_separate")
   ]
   backtest <- list(
      specs = list(vy2022 = list(valuation_year = 2022L,
                                 base_overrides = list(index_year = 2022L))),
      scenarios = szenarien,
      n = 1L,
      seed = 4242L,
      paid = list(claims = all_claims_paid_xmpl,
                  annuities = all_annuities_paid_xmpl),
      reserved = list(claims = all_claims_reserved_xmpl,
                      annuities = all_annuities_reserved_xmpl),
      benchmarks = c(claims = 0.10, annuities = 0.10),
      drift_tolerance = 0.05
   )
   list(
      base = base,
      n = 1L,
      n_boot = 1L,
      n_scenario = 1L,
      seed = 4242L,
      process_seed = 4242L,
      scenario_seed = 4242L,
      level = 0.95,
      progress = FALSE,
      unit = "claim",
      thin_below = 5L,
      scenarios = list(G_low = list(threshold = 320000)),
      backtest = backtest
   )
}

fake_sim_fun <- function(k = 1) {
   f <- eval(substitute(function(progress = FALSE, ...) {
      indices <- list(Transition_factor = numeric(0))
      claims_count <- 1L
      end_of_tail <- 1L
      include_ibnr <- FALSE
      pool_of_annuities <- NULL
      for (realisation in seq(n)) {
         output <- K + realisation
      }
      return(output)
   }, list(K = k)))
   environment(f) <- asNamespace("sicr")
   f
}

test_that("Batch-Cache: Standardbericht, Szenarien und Backtest bleiben bitgleich", {
   for (ds in c("minimal", "full")) {
      args <- standard_args_kompakt(ds)
      .sicr_batch_cache_reset()
      .sicr_memo_reset()
      set.seed(9991)
      kalt <- do.call(sicr_standard_report, args)
      rng_kalt <- .Random.seed
      st_kalt <- .sicr_batch_cache_stats()
      expect_gt(st_kalt[["misses"]], 0L, label = ds)

      .sicr_memo_reset()
      set.seed(9991)
      warm <- do.call(sicr_standard_report, args)
      rng_warm <- .Random.seed
      st_warm <- .sicr_batch_cache_stats()
      expect_identical(ohne_zeiten(warm), ohne_zeiten(kalt), info = ds)
      expect_identical(rng_warm, rng_kalt, info = ds)
      expect_gt(st_warm[["hits"]], st_kalt[["hits"]], label = ds)
      expect_identical(ohne_zeiten(warm$backtest),
                       ohne_zeiten(kalt$backtest), info = ds)
      expect_identical(ohne_zeiten(warm$scenario_ensemble),
                       ohne_zeiten(kalt$scenario_ensemble), info = ds)
   }
})

test_that("Batch-Cache: Template-Schluessel nutzt Body und Formals, begrenzt und leert", {
   .sicr_batch_cache_reset()
   expect_identical(unname(.sicr_batch_cache_stats()), c(0L, 0L, 0L))
   expect_error(.sicr_batch_template(1), "sim_fun muss eine Funktion sein")

   # Gleicher Body mit unterschiedlichem Umgebungswert teilt sich das Template.
   f1 <- fake_sim_fun(1)
   f2 <- fake_sim_fun(1)
   f3 <- fake_sim_fun(2)
   t1 <- .sicr_batch_template(f1)
   t2 <- .sicr_batch_template(f2)
   expect_identical(t2, t1)
   st <- .sicr_batch_cache_stats()
   expect_equal(unname(st[c("hits", "misses", "entries")]),
                c(1L, 1L, 1L))
   t3 <- .sicr_batch_template(f3)
   expect_false(identical(t3, t1))
   st <- .sicr_batch_cache_stats()
   expect_equal(unname(st[c("hits", "misses", "entries")]),
                c(1L, 2L, 2L))

   # Gleicher Body, geaenderte Formals (hier Default detailed_export) ist ein
   # anderer Eintrag und darf das Standard-Template nicht wiederverwenden.
   f_detail <- sicr::sicr
   formals(f_detail)$detailed_export <- TRUE
   t_detail <- .sicr_batch_template(f_detail)
   expect_true(isTRUE(t_detail$formals$detailed_export))
   t_std <- .sicr_batch_template(sicr::sicr)
   expect_false(identical(t_detail$formals, t_std$formals))
   expect_false(isTRUE(t_std$formals$detailed_export))

   # Begrenzung: aeltester Eintrag weicht bei Ueberschreiten des Limits.
   .sicr_batch_cache_reset()
   limit <- .sicr_batch_template_limit
   for (i in seq_len(limit + 1L)) {
      .sicr_batch_template(fake_sim_fun(i))
   }
   st <- .sicr_batch_cache_stats()
   expect_equal(st[["entries"]], as.integer(limit))
   expect_equal(st[["misses"]], as.integer(limit + 1L))
   # Erster Eintrag wurde verdraengt (Miss), letzter ist noch da (Hit).
   before <- st[["misses"]]
   invisible(.sicr_batch_template(fake_sim_fun(1)))
   after <- .sicr_batch_cache_stats()
   expect_equal(after[["misses"]], before + 1L)
   invisible(.sicr_batch_template(fake_sim_fun(limit + 1L)))
   after2 <- .sicr_batch_cache_stats()
   expect_equal(after2[["hits"]], after[["hits"]] + 1L)
   expect_equal(after2[["entries"]], as.integer(limit))

   .sicr_batch_cache_reset()
   expect_equal(unname(.sicr_batch_cache_stats()),
                c(0L, 0L, 0L))
   expect_length(.sicr_batch_cache$templates, 0L)
   expect_false(exists("standard_function", envir = .sicr_batch_cache,
                        inherits = FALSE))
})

test_that("Batch-Cache: gleicher Body mit verschiedener Umgebung vermischt sich nicht", {
   base <- sicr_benchmark_base("minimal")
   gemeinsam <- batch_common_args(base)
   seeds <- c(31L, 32L)

   .sicr_batch_cache_reset()
   .sicr_memo_reset()
   t_power2 <- .m5_check_tail("power", 2, 1)
   t_power3 <- .m5_check_tail("power", 3, 1)
   f_power2 <- .m5_make_sicr(t_power2, "shared")
   f_power3 <- .m5_make_sicr(t_power3, "shared")
   expect_identical(body(f_power2), body(f_power3))
   expect_identical(formals(f_power2), formals(f_power3))
   expect_false(identical(environment(f_power2), environment(f_power3)))

   b2a <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds,
                                                sim_fun = f_power2)))
   b3a <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds,
                                                sim_fun = f_power3)))
   b2b <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds,
                                                sim_fun = f_power2)))
   b3b <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds,
                                                sim_fun = f_power3)))
   expect_identical(b2b, b2a)
   expect_identical(b3b, b3a)
   expect_false(identical(b2a, b3a))
   expect_identical(
      b2a,
      referenz_batch(seeds, f_power2, gemeinsam)
   )
   expect_identical(
      b3a,
      referenz_batch(seeds, f_power3, gemeinsam)
   )
   st <- .sicr_batch_cache_stats()
   expect_gt(st[["hits"]], 2L)

   # Auch bei identischem gepatchtem Body duerfen verschiedene
   # annuity_tail_factor-Closures nicht vermischt werden. Die Wirkung zeigt
   # sich auf dem volleren Datensatz (im minimalen Bestand greift der
   # Renten-Nachlauf nicht).
   .sicr_batch_cache_reset()
   full <- sicr_benchmark_base("full")
   gemeinsam_full <- batch_common_args(full)
   f_none <- .m5_make_sicr(.m5_check_tail("linear", 1, 1), "none")
   env_halb <- new.env(parent = asNamespace("sicr"))
   env_halb$annuity_tail_factor <- function(dev_year, start_of_tail,
                                            end_of_tail) {
      rep(0.5, length(dev_year))
   }
   f_halb <- f_none
   environment(f_halb) <- env_halb
   expect_identical(body(f_none), body(f_halb))

   n1 <- do.call(sicr_batch, c(gemeinsam_full, list(seeds = 41L,
                                                    sim_fun = f_none)))
   h1 <- do.call(sicr_batch, c(gemeinsam_full, list(seeds = 41L,
                                                    sim_fun = f_halb)))
   n2 <- do.call(sicr_batch, c(gemeinsam_full, list(seeds = 41L,
                                                    sim_fun = f_none)))
   h2 <- do.call(sicr_batch, c(gemeinsam_full, list(seeds = 41L,
                                                    sim_fun = f_halb)))
   expect_identical(n2, n1)
   expect_identical(h2, h1)
   expect_false(identical(n1, h1))
   expect_identical(n1, referenz_batch(41L, f_none, gemeinsam_full))
   expect_identical(h1, referenz_batch(41L, f_halb, gemeinsam_full))

   # Die je Aufruf neu gebaute Huelle teilt keine veraenderliche Umgebung:
   # gleicher sim_fun-Body mit anderer Tail-Umgebung bekommt je Aufruf eine
   # neue Kern-Umgebung und den jeweiligen tail_factor.
   u2 <- environment(.sicr_batch_function(
      .m5_make_sicr(t_power2, "shared")
   ))
   u3 <- environment(.sicr_batch_function(
      .m5_make_sicr(t_power3, "shared")
   ))
   u2b <- environment(.sicr_batch_function(
      .m5_make_sicr(t_power2, "shared")
   ))
   expect_false(identical(u2, u2b))
   expect_false(identical(u2, u3))
   tf2 <- get("tail_factor", envir = u2, inherits = TRUE)
   tf3 <- get("tail_factor", envir = u3, inherits = TRUE)
   expect_false(identical(tf2, tf3))
   expect_false(isTRUE(all.equal(tf2(30, 17, 50), tf3(30, 17, 50))))
})

test_that("Batch-Cache: Tail-Formen, annuity_tail, Formals und detailed_export bleiben exakt", {
   base <- sicr_benchmark_base("minimal")
   gemeinsam <- batch_common_args(base)
   seeds <- 41L

   kombinationen <- list(
      list(t = list("linear", 1, 1), a = "shared"),
      list(t = list("linear", 1, 1), a = "none"),
      list(t = list("power", 2, 1), a = "shared"),
      list(t = list("power", 2, 1), a = "none"),
      list(t = list("exponential", 2, 1), a = "shared"),
      list(t = list("exponential", 2, 1), a = "none")
   )
   .sicr_batch_cache_reset()
   .sicr_memo_reset()
   ergebnisse <- list()
   for (i in seq_along(kombinationen)) {
      k <- kombinationen[[i]]
      tail_opts <- .m5_check_tail(k$t[[1]], k$t[[2]], k$t[[3]])
      fun <- .m5_make_sicr(tail_opts, k$a)
      bat <- do.call(sicr_batch, c(gemeinsam,
                                   list(seeds = seeds, sim_fun = fun)))
      expect_identical(bat, referenz_batch(seeds, fun, gemeinsam),
                       info = paste(unlist(k), collapse = ":"))
      ergebnisse[[i]] <- bat
   }
   # Wiederholte Aufrufe mit warmem Template-Cache sind bitgleich.
   for (i in c(1L, 2L, 5L)) {
      k <- kombinationen[[i]]
      tail_opts <- .m5_check_tail(k$t[[1]], k$t[[2]], k$t[[3]])
      fun <- .m5_make_sicr(tail_opts, k$a)
      bat <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds,
                                                   sim_fun = fun)))
      expect_identical(bat, ergebnisse[[i]], info = paste("warm", i))
   }
   expect_false(identical(
      .sicr_batch_template(.m5_make_sicr(.m5_check_tail("linear", 1, 1),
                                         "shared"))$body,
      .sicr_batch_template(.m5_make_sicr(.m5_check_tail("linear", 1, 1),
                                         "none"))$body
   ))
   expect_gt(.sicr_batch_cache_stats()[["hits"]], 3L)

   # Auf full wirkt annuity_tail = "none" messbar; der Body-Wechsel darf das
   # Template nicht verwechseln.
   full <- sicr_benchmark_base("full")
   gemeinsam_full <- batch_common_args(full)
   f_shared <- .m5_make_sicr(.m5_check_tail("linear", 1, 1), "shared")
   f_none <- .m5_make_sicr(.m5_check_tail("linear", 1, 1), "none")
   b_shared <- do.call(sicr_batch, c(gemeinsam_full,
                                     list(seeds = 43L, sim_fun = f_shared)))
   b_none <- do.call(sicr_batch, c(gemeinsam_full,
                                   list(seeds = 43L, sim_fun = f_none)))
   expect_false(identical(b_shared, b_none))
   expect_identical(b_shared, referenz_batch(43L, f_shared, gemeinsam_full))
   expect_identical(b_none, referenz_batch(43L, f_none, gemeinsam_full))

   # Formals-Default detailed_export invalidiert das Template und wirkt.
   .sicr_batch_cache_reset()
   f_detail <- sicr::sicr
   formals(f_detail)$detailed_export <- TRUE
   bat_detail <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds,
                                                       sim_fun = f_detail)))
   ref_detail <- referenz_batch(seeds, sicr::sicr, gemeinsam,
                                detailed_export = TRUE)
   expect_identical(bat_detail, ref_detail)
   bat_normal <- do.call(sicr_batch, c(gemeinsam, list(seeds = seeds,
                                                       sim_fun = sicr::sicr)))
   ref_normal <- referenz_batch(seeds, sicr::sicr, gemeinsam,
                                detailed_export = FALSE)
   expect_identical(bat_normal, ref_normal)
   expect_false(identical(bat_detail, bat_normal))

   # n = 1 und n > 1 auf demselben Custom-Template.
   fun <- .m5_make_sicr(.m5_check_tail("power", 2, 1), "none")
   b_n1 <- do.call(sicr_batch, c(gemeinsam, list(seeds = 51L,
                                                 sim_fun = fun)))
   b_n2 <- do.call(sicr_batch, c(gemeinsam, list(seeds = c(51L, 52L),
                                                 sim_fun = fun)))
   expect_identical(b_n1, referenz_batch(51L, fun, gemeinsam))
   expect_identical(b_n2, referenz_batch(c(51L, 52L), fun, gemeinsam))
   expect_identical(b_n2[[1L]], b_n1[[1L]])
})

test_that("Batch-Cache: M5-Variantenreihe und Szenario-Pfad bleiben bitgleich", {
   base <- sicr_benchmark_base("minimal")
   tail_opts <- .m5_check_tail("power", 2, 1)
   case <- sicr_scenario_build(base)
   .sicr_batch_cache_reset()
   .sicr_memo_reset()
   v_kalt <- .m5_variant_series(
      case, base, tail_opts, "none", n = 2L, seed = 61L,
      views = c("claims", "gross", "rv"), progress = FALSE
   )
   st_kalt <- .sicr_batch_cache_stats()
   expect_gt(st_kalt[["misses"]], 0L)
   .sicr_memo_reset()
   v_warm <- .m5_variant_series(
      case, base, tail_opts, "none", n = 2L, seed = 61L,
      views = c("claims", "gross", "rv"), progress = FALSE
   )
   expect_identical(v_warm, v_kalt)
   expect_gt(.sicr_batch_cache_stats()[["hits"]], st_kalt[["hits"]])

   # Szenario-Lauf mit Custom-Tail und Custom-annuity_tail, n = 1 und n > 1.
   szenario <- list(tail_form = "exponential", tail_rate = 2,
                    annuity_tail = "none")
   .sicr_batch_cache_reset()
   .sicr_memo_reset()
   s_kalt <- sicr_tail_scenario_run(base, szenario, n = 2L, seed = 71L,
                                    progress = FALSE)
   .sicr_memo_reset()
   s_warm <- sicr_tail_scenario_run(base, szenario, n = 2L, seed = 71L,
                                    progress = FALSE)
   expect_identical(ohne_zeiten(s_warm), ohne_zeiten(s_kalt))
   expect_gt(.sicr_batch_cache_stats()[["hits"]], 0L)
})

test_that("Batch-Cache: Fehler, Warnungen und ungueltige sim_fun werden nicht gecacht", {
   .sicr_batch_cache_reset()
   schlecht <- function(x) {
      for (realisation in seq(n)) {
         out <- x
      }
   }
   e1 <- fange_ausgabe(.sicr_batch_template(schlecht))
   e2 <- fange_ausgabe(.sicr_batch_template(schlecht))
   expect_identical(e1, e2)
   expect_true(nzchar(e1$fehler))
   expect_equal(.sicr_batch_cache$template_stats[["misses"]], 2L)
   expect_equal(.sicr_batch_cache$template_stats[["entries"]], 0L)
   expect_error(.sicr_batch_template(NULL), "sim_fun muss eine Funktion sein")

   # Warnungen und Fehler in der Ausfuehrung bleiben unveraendert und werden
   # nicht als Ergebnis gespeichert (nur das gepatchte Template wird gecacht).
   warn_fun <- function(progress = FALSE, ...) {
      indices <- list(Transition_factor = numeric(0))
      claims_count <- 1L
      end_of_tail <- 1L
      include_ibnr <- FALSE
      pool_of_annuities <- NULL
      for (realisation in seq(n)) {
         warning("warnung aus sim_fun")
         output <- realisation
      }
      return(output)
   }
   environment(warn_fun) <- asNamespace("sicr")
   w1 <- fange_ausgabe(sicr_batch(c(5L, 6L), sim_fun = warn_fun))
   w2 <- fange_ausgabe(sicr_batch(c(5L, 6L), sim_fun = warn_fun))
   expect_identical(w2, w1)
   expect_true(is.null(w1$fehler))
   expect_length(w1$warns, 2L)
   expect_identical(w1$warns, rep("warnung aus sim_fun", 2L))
   expect_identical(w1$wert, list(1L, 1L))
   expect_equal(.sicr_batch_cache$template_stats[["hits"]], 1L)

   fehler_fun <- function(progress = FALSE, ...) {
      indices <- list(Transition_factor = numeric(0))
      claims_count <- 1L
      end_of_tail <- 1L
      include_ibnr <- FALSE
      pool_of_annuities <- NULL
      for (realisation in seq(n)) {
         stop("fehler aus sim_fun")
      }
      return(output)
   }
   environment(fehler_fun) <- asNamespace("sicr")
   f1 <- fange_ausgabe(sicr_batch(7L, sim_fun = fehler_fun))
   f2 <- fange_ausgabe(sicr_batch(7L, sim_fun = fehler_fun))
   expect_identical(f2, f1)
   expect_identical(f1$fehler, "fehler aus sim_fun")
   expect_true(is.null(f1$wert))

   # Fehler in sicr_batch() bleiben vor dem Template-Aufbau erhalten.
   expect_error(sicr_batch(numeric(0)), "endlichen")
   expect_error(sicr_batch(c(1L, 2L), pools_list = list()), "pools_list")
   expect_error(sicr_batch(c(1L, 2L), ibnr_prepared_list = list()),
                "ibnr_prepared_list")
})
