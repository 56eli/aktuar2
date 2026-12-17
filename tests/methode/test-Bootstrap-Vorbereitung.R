library(testthat)
library(sicr)

root <- Sys.getenv("AKTUAR_ROOT", "../..")
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M1b.R"))
source(file.path(root, "methode", "Geschwindigkeit.R"))

ohne_zeiten_boot <- function(x) {
   if (is.list(x) && !is.data.frame(x)) {
      if ("elapsed_seconds" %in% names(x)) x$elapsed_seconds <- NULL
      for (i in seq_along(x)) {
         if (is.list(x[[i]]) && !is.data.frame(x[[i]])) {
            if ("elapsed_seconds" %in% names(x[[i]])) {
               x[[i]]$elapsed_seconds <- NULL
            }
         }
      }
   }
   x
}

referenz_bootstrap_config <- function(base, seed, unit = "claim") {
   boot <- bootstrap_claims(
      claims_data = base$claims_data,
      pool_of_annuities = base$pool_of_annuities,
      active_annuities = base$active_annuities,
      seed = seed,
      unit = unit
   )
   config <- base
   config$claims_data <- boot$claims_data
   if (!is.null(base$pool_of_annuities)) {
      config$pool_of_annuities <- boot$pool_of_annuities
   }
   if (!is.null(base$active_annuities)) {
      config$active_annuities <- boot$active_annuities
   }
   list(config = config, case = sicr_scenario_build(config),
        bootstrap = boot)
}

test_that("Bootstrap-Vorbereitung: Fast-Pfad ist aktiv und bitgleich", {
   base <- sicr_benchmark_base("minimal")
   plan <- .m1b_bootstrap_plan(
      base$claims_data, base$pool_of_annuities,
      base$active_annuities, unit = "claim"
   )
   ctx <- .m1b_bootstrap_context_new()
   for (seed in c(77L, 78L)) {
      gebaut <- .m1b_bootstrap_config(
         base, seed, unit = "claim", boot_plan = plan, context = ctx
      )
      erwartet <- referenz_bootstrap_config(base, seed, unit = "claim")
      expect_identical(gebaut$bootstrap, erwartet$bootstrap)
      expect_identical(gebaut$config, erwartet$config)
      expect_identical(gebaut$case, erwartet$case)
   }
   expect_true(ctx$fast)
   expect_equal(ctx$fast_calls, 2L)
   expect_equal(ctx$fallback_calls, 0L)

   # Auch auf dem vollen Beispieldatensatz inklusive Claim_id-Sortierung mit
   # mehrstelligen Ziehungsnummern bitgleich.
   base_full <- sicr_benchmark_base("full")
   plan_full <- .m1b_bootstrap_plan(
      base_full$claims_data, base_full$pool_of_annuities,
      base_full$active_annuities, unit = "claim"
   )
   ctx_full <- .m1b_bootstrap_context_new()
   gebaut_full <- .m1b_bootstrap_config(
      base_full, 12347L, unit = "claim", boot_plan = plan_full,
      context = ctx_full
   )
   erwartet_full <- referenz_bootstrap_config(base_full, 12347L, unit = "claim")
   expect_true(ctx_full$fast)
   expect_equal(ctx_full$fast_calls, 1L)
   expect_equal(ctx_full$fallback_calls, 0L)
   expect_identical(gebaut_full$bootstrap, erwartet_full$bootstrap)
   expect_identical(gebaut_full$case, erwartet_full$case)
})

test_that("Bootstrap-Vorbereitung: Plan/Draw und Kalenderjahr bleiben exakt", {
   base <- sicr_benchmark_base("minimal")
   plan <- .m1b_bootstrap_plan(
      base$claims_data, base$pool_of_annuities,
      base$active_annuities, unit = "calendar_year"
   )
   ctx <- .m1b_bootstrap_context_new()
   for (seed in c(77L, 78L)) {
      gebaut <- .m1b_bootstrap_config(
         base, seed, unit = "calendar_year", boot_plan = plan,
         context = ctx
      )
      erwartet <- referenz_bootstrap_config(base, seed,
                                            unit = "calendar_year")
      expect_identical(gebaut$bootstrap, erwartet$bootstrap)
      expect_identical(gebaut$config, erwartet$config)
      expect_identical(gebaut$case, erwartet$case)
   }
   expect_true(ctx$fast)
   expect_equal(ctx$fast_calls, 2L)
   expect_equal(ctx$fallback_calls, 0L)

   plan_claim <- .m1b_bootstrap_plan(
      base$claims_data, base$pool_of_annuities,
      base$active_annuities, unit = "claim"
   )
   set.seed(999)
   vor <- .Random.seed
   direkt <- .m1b_bootstrap_draw(plan_claim, 77L)
   expect_identical(.Random.seed, vor)
   expect_identical(
      direkt,
      bootstrap_claims(base$claims_data, base$pool_of_annuities,
                       base$active_annuities, seed = 77L)
   )
   expect_error(.m1b_bootstrap_plan(base$claims_data, unit = "year"),
                "unit")
   expect_error(.m1b_bootstrap_plan(list(), unit = "claim"),
                "data.frame")
})

test_that("Bootstrap-Vorbereitung: Unsichere Faelle fallen zurueck", {
   base <- sicr_benchmark_base("minimal")

   # Mehr als fuenf neue Renten je Schaden/Kalenderjahr: der Basisaufbau warnt;
   # der Fast-Pfad wird deaktiviert und die Warnung erscheint je Replikat
   # genau einmal wie zuvor.
   pool <- base$pool_of_annuities
   vorlage <- pool[1L, , drop = FALSE]
   extra <- do.call(rbind, lapply(1:6, function(i) {
      z <- vorlage
      z$Annuity_id <- paste0("ZUSATZ_", i)
      z
   }))
   base_warn <- base
   base_warn$pool_of_annuities <- rbind(pool, extra)
   ctx_warn <- .m1b_bootstrap_context_new()
   n_warn <- 0L
   gebaut <- withCallingHandlers(
      .m1b_bootstrap_config(base_warn, 77L, unit = "claim",
                            context = ctx_warn),
      warning = function(w) {
         n_warn <<- n_warn + 1L
         invokeRestart("muffleWarning")
      }
   )
   erwartet <- suppressWarnings(
      .m1b_bootstrap_config(base_warn, 77L, unit = "claim")
   )
   expect_false(ctx_warn$fast)
   expect_equal(ctx_warn$fast_calls, 0L)
   expect_equal(ctx_warn$fallback_calls, 1L)
   expect_equal(n_warn, 1L)
   expect_identical(gebaut$case, erwartet$case)

   # Dieselbe Basis mit bereits vorbereitetem Fall (wie im Standardlauf):
   # die Warnung kam schon beim Basisaufbau, der Fast-Pfad bleibt trotzdem aus.
   basis_fall <- suppressWarnings(sicr_scenario_build(base_warn))
   ctx_prep <- .m1b_bootstrap_context_new(base_prep = basis_fall)
   .m1b_bootstrap_ensure_context(ctx_prep, base_warn)
   expect_false(ctx_prep$fast)

   # Keine grossen Schaeden (leeres extended): Fallback mit gleichem Ergebnis.
   base_leer <- base
   base_leer$threshold <- 1e12
   ctx_leer <- .m1b_bootstrap_context_new()
   gebaut_leer <- .m1b_bootstrap_config(base_leer, 77L, context = ctx_leer)
   erwartet_leer <- .m1b_bootstrap_config(base_leer, 77L)
   expect_false(ctx_leer$fast)
   expect_equal(ctx_leer$fast_calls, 0L)
   expect_equal(ctx_leer$fallback_calls, 1L)
   expect_identical(gebaut_leer$case, erwartet_leer$case)

   # Fehlt im Replikat ein Basis-Kalenderjahr, kann sich die Schwelle in
   # reduce_data() verschieben; der Fast-Pfad lehnt das Replikat ab.
   ctx <- .m1b_bootstrap_context_new()
   .m1b_bootstrap_ensure_context(ctx, base)
   plan <- .m1b_bootstrap_plan(
      base$claims_data, base$pool_of_annuities,
      base$active_annuities, unit = "claim"
   )
   boot <- .m1b_bootstrap_draw(plan, 77L)
   config <- base
   config$claims_data <- boot$claims_data
   config$pool_of_annuities <- boot$pool_of_annuities
   config$active_annuities <- boot$active_annuities
   expect_false(is.null(.m1b_bootstrap_fast_case(ctx, config, boot)))
   boot_luecke <- boot
   jahr <- unique(base$claims_data$Calendar_year)[1L]
   boot_luecke$claims_data <- boot$claims_data[
      boot$claims_data$Calendar_year != jahr, , drop = FALSE
   ]
   expect_null(.m1b_bootstrap_fast_case(ctx, config, boot_luecke))
})

test_that("Bootstrap-Vorbereitung: sicr_bootstrap() bleibt bitgleich", {
   base <- sicr_benchmark_base("minimal")
   set.seed(999)
   vor <- .Random.seed
   schnell <- sicr_bootstrap(base, n_boot = 2L, n = 1L, seed = 77L,
                             process_seed = 77L)
   expect_identical(.Random.seed, vor)

   # Referenz ueber den bisherigen Pfad (je Replikat frischer
   # sicr_scenario_build()); der Fast-Pfad wird dafuer im Test deaktiviert.
   ziel <- environment(.m1b_bootstrap_impl)
   alt <- get(".m1b_bootstrap_context_new", envir = ziel, inherits = TRUE)
   assign(".m1b_bootstrap_context_new",
          function(base_prep = NULL) {
             ctx <- alt(base_prep)
             ctx$initialized <- TRUE
             ctx$fast <- FALSE
             ctx
          },
          envir = ziel)
   on.exit(assign(".m1b_bootstrap_context_new", alt, envir = ziel),
           add = TRUE)
   langsam <- sicr_bootstrap(base, n_boot = 2L, n = 1L, seed = 77L,
                             process_seed = 77L)
   expect_identical(ohne_zeiten_boot(schnell), ohne_zeiten_boot(langsam))
   expect_equal(schnell$replicates$n_distinct_source_claims,
                langsam$replicates$n_distinct_source_claims)
})
