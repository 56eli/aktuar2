# Empfehlung M5 (erster Schritt): Nachlauf, Renten-Nachlauf und Langlebigkeit.
#
# tail_factor_form() verallgemeinert den linearen paperkonformen Tail-Faktor
# aus sicr 1.1.1 um optionale nichtlineare Formen (Power, Exponential). Der
# Default "linear" ist identisch mit sicr::tail_factor().
# stress_mortality() erzeugt Sterblichkeits- und Altersverschiebungsszenarien
# ueber die vorhandenen mortality-/age_shift-Strukturen (Terminalalter bleibt
# bei Wahrscheinlichkeit 1, damit die Eingaben gueltig bleiben).
# generation_table() erzeugt eine optionale Generationstafel als
# kohortenspezifische Altersverschiebung ueber die vorhandene age_shift-Tabelle
# (lineare Generationstrend je Geburtsjahr, Default-Trend 0 = unveraendert).
# sicr_tail_scenario_run(), sicr_tail_scenarios() und
# sicr_tail_scenario_grid() bilden eine Szenario-Huelle um sicr() fuer M/T,
# Tail-Form, Renten-Nachlauf und Sterblichkeitstrend. Realisationen laufen mit
# denselben gekoppelten Seeds (seed .. seed + n - 1); Defaults bleiben paperkonform
# (lineare Nachlaufform, gemeinsamer Tail-Faktor fuer Schaeden und Renten,
# unveraenderte Sterbetafel/Altersverschiebung).
# Die Huelle aendert weder das Paket-Namespace noch sicr()-Quelltext; fuer
# nichtlineare Formen werden sicr() und generate_pools() in einer lokalen
# Kind-Umgebung mit einem angepassten tail_factor aufgerufen. Fuer
# annuity_tail = "none" wird nur in einer lokalen Kopie von sicr() die
# Multiplikation der kuenftigen Rentenzahlungen mit dem Schadentail-Faktor durch
# annuity_tail_factor() (Rueckgabe 1) ersetzt; Schadenzahlungen und Pools bleiben
# unveraendert.

if (!exists("sicr_scenario_build", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M2.R"))
}
if (!exists("sicr_batch", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "Simulation.R"))
}

.m5_int_scalar <- function(x, name, min = NULL) {
   if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x) ||
       x != floor(x)) {
      stop(name, " muss eine ganze Zahl sein.", call. = FALSE)
   }
   if (!is.null(min) && x < min) {
      stop(name, " muss mindestens ", min, " sein.", call. = FALSE)
   }
   as.integer(x)
}

.m5_num_scalar <- function(x, name) {
   if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x)) {
      stop(name, " muss eine endliche Zahl sein.", call. = FALSE)
   }
   as.numeric(x)
}

.m5_check_tail <- function(tail_form, tail_shape, tail_rate) {
   if (!is.character(tail_form) || length(tail_form) != 1L ||
       is.na(tail_form) ||
       !(tail_form %in% c("linear", "power", "exponential"))) {
      stop("tail_form muss 'linear', 'power' oder 'exponential' sein.",
           call. = FALSE)
   }
   tail_shape <- .m5_num_scalar(tail_shape, "tail_shape")
   if (tail_shape <= 0) {
      stop("tail_shape muss positiv sein.", call. = FALSE)
   }
   tail_rate <- .m5_num_scalar(tail_rate, "tail_rate")
   list(form = tail_form, shape = tail_shape, rate = tail_rate)
}

.m5_is_linear_tail <- function(tail_form, tail_shape, tail_rate) {
   tail_form == "linear" ||
      (tail_form == "power" && tail_shape == 1) ||
      (tail_form == "exponential" && abs(tail_rate) < 1e-8)
}

.m5_check_annuity_tail <- function(annuity_tail) {
   if (!is.character(annuity_tail) || length(annuity_tail) != 1L ||
       is.na(annuity_tail) ||
       !(annuity_tail %in% c("shared", "none"))) {
      stop("annuity_tail muss 'shared' oder 'none' sein.", call. = FALSE)
   }
   annuity_tail
}

# Ersetzt in einer lokalen Kopie von sicr() nur den Tail-Faktor-Aufruf der
# kuenftigen Rentenzahlungen (dev_year aus large_claims_list$Dev_year_since_large)
# durch annuity_tail_factor(); der Tail-Faktor der Schadenzahlungen und Pools
# bleibt unberuehrt.
.m5_patch_annuity_tail <- function(fun) {
   treffer <- 0L
   walk <- function(expr) {
      if (is.call(expr)) {
         if (is.name(expr[[1L]]) &&
             identical(as.character(expr[[1L]]), "tail_factor") &&
             !is.null(names(expr)) && "dev_year" %in% names(expr) &&
             any(grepl("Dev_year_since_large", deparse(expr$dev_year)))) {
            treffer <<- treffer + 1L
            expr[[1L]] <- as.name("annuity_tail_factor")
            return(expr)
         }
         if (length(expr) > 1L) {
            for (i in seq.int(2L, length(expr))) {
               if (!is.null(expr[[i]])) expr[[i]] <- walk(expr[[i]])
            }
         }
      }
      expr
   }
   body(fun) <- walk(body(fun))
   if (treffer != 1L) {
      stop("sicr()-Quelltext passt nicht zur erwarteten Renten-Tail-Stelle (",
           treffer, " Treffer).", call. = FALSE)
   }
   fun
}

.m5_make_sicr <- function(tail_opts, annuity_tail) {
   lauf <- sicr::sicr
   nichtlinear <- !.m5_is_linear_tail(tail_opts$form, tail_opts$shape,
                                      tail_opts$rate)
   if (annuity_tail == "none") {
      lauf <- .m5_patch_annuity_tail(lauf)
   }
   if (nichtlinear || annuity_tail != "shared") {
      env <- new.env(parent = asNamespace("sicr"))
      if (nichtlinear) {
         env$tail_factor <- .m5_tail_fun(tail_opts$form, tail_opts$shape,
                                         tail_opts$rate)
      }
      if (annuity_tail == "none") {
         env$annuity_tail_factor <- function(dev_year, start_of_tail,
                                             end_of_tail) {
            rep(1, length(dev_year))
         }
      }
      environment(lauf) <- env
   }
   lauf
}

tail_factor_form <- function(dev_year,
                             start_of_tail,
                             end_of_tail,
                             form = c("linear", "power", "exponential"),
                             shape = 1,
                             rate = 1) {
   if (!is.numeric(dev_year)) {
      stop("dev_year muss numerisch sein.", call. = FALSE)
   }
   form <- match.arg(form)
   start_of_tail <- .m5_int_scalar(start_of_tail, "start_of_tail", min = 1L)
   end_of_tail <- .m5_int_scalar(end_of_tail, "end_of_tail",
                                 min = start_of_tail)
   shape <- .m5_num_scalar(shape, "shape")
   if (shape <= 0) stop("shape muss positiv sein.", call. = FALSE)
   rate <- .m5_num_scalar(rate, "rate")

   span <- end_of_tail - start_of_tail + 1
   u <- pmin(1, pmax(0, (dev_year - start_of_tail) / span))
   out <- switch(
      form,
      linear = 1 - u,
      power = (1 - u)^shape,
      exponential = if (abs(rate) < 1e-8) {
         1 - u
      } else {
         (exp(-rate * u) - exp(-rate)) / (1 - exp(-rate))
      }
   )
   out[!is.na(dev_year) & dev_year <= start_of_tail] <- 1
   out[!is.na(dev_year) & dev_year > end_of_tail] <- 0
   out
}

stress_mortality <- function(mortality = NULL,
                             age_shift = NULL,
                             age_shift_delta = 0L,
                             mortality_factor = 1) {
   if (is.null(mortality) && is.null(age_shift)) {
      stop("mortality und age_shift duerfen nicht beide NULL sein.",
           call. = FALSE)
   }
   age_shift_delta <- .m5_int_scalar(age_shift_delta, "age_shift_delta")
   mortality_factor <- .m5_num_scalar(mortality_factor, "mortality_factor")
   if (mortality_factor <= 0) {
      stop("mortality_factor muss positiv sein.", call. = FALSE)
   }

   out_mortality <- NULL
   if (!is.null(mortality)) {
      if (!is.data.frame(mortality)) {
         stop("mortality muss NULL oder ein data.frame sein.", call. = FALSE)
      }
      fehlt <- setdiff(c("Gender", "Age", "Probability"), names(mortality))
      if (length(fehlt)) {
         stop("mortality fehlt: ", paste(fehlt, collapse = ", "),
              call. = FALSE)
      }
      p <- as.numeric(mortality$Probability)
      if (anyNA(p) || any(!is.finite(p)) || any(p < 0 | p > 1)) {
         stop("mortality$Probability muss in [0, 1] liegen.", call. = FALSE)
      }
      p <- pmin(1, pmax(0, p * mortality_factor))
      for (g in unique(as.character(mortality$Gender))) {
         idx <- which(as.character(mortality$Gender) == g)
         max_age <- max(mortality$Age[idx])
         p[idx[mortality$Age[idx] == max_age]] <- 1
      }
      out_mortality <- mortality
      out_mortality$Probability <- p
   }

   out_age_shift <- NULL
   if (!is.null(age_shift)) {
      if (!is.data.frame(age_shift)) {
         stop("age_shift muss NULL oder ein data.frame sein.", call. = FALSE)
      }
      fehlt <- setdiff(c("Gender", "Birth_year", "Age_shift"), names(age_shift))
      if (length(fehlt)) {
         stop("age_shift fehlt: ", paste(fehlt, collapse = ", "),
              call. = FALSE)
      }
      shift <- as.numeric(age_shift$Age_shift)
      if (anyNA(shift) || any(!is.finite(shift))) {
         stop("age_shift$Age_shift muss endlich und ohne NA sein.",
              call. = FALSE)
      }
      out_age_shift <- age_shift
      out_age_shift$Age_shift <- as.integer(shift + age_shift_delta)
   }

   list(mortality = out_mortality, age_shift = out_age_shift)
}

generation_table <- function(mortality = NULL,
                             age_shift = NULL,
                             cohort_trend = 0,
                             reference_year = NULL) {
   if (is.null(age_shift)) {
      stop("age_shift darf fuer die Generationstafel nicht NULL sein.",
           call. = FALSE)
   }
   geprueft <- stress_mortality(mortality = mortality, age_shift = age_shift)
   cohort_trend <- .m5_num_scalar(cohort_trend, "cohort_trend")
   birth_year <- as.integer(geprueft$age_shift$Birth_year)
   if (anyNA(birth_year)) {
      stop("age_shift$Birth_year muss ohne NA sein.", call. = FALSE)
   }
   if (is.null(reference_year)) {
      reference_year <- as.integer(floor(mean(range(birth_year))))
   } else {
      reference_year <- .m5_int_scalar(reference_year, "reference_year")
   }
   if (cohort_trend == 0) {
      return(list(mortality = geprueft$mortality,
                  age_shift = geprueft$age_shift))
   }
   shift <- as.numeric(geprueft$age_shift$Age_shift)
   neu <- shift + cohort_trend * (birth_year - reference_year)
   aus <- geprueft$age_shift
   aus$Age_shift <- as.integer(round(neu))
   list(mortality = geprueft$mortality, age_shift = aus)
}

.m5_tail_fun <- function(tail_form, tail_shape, tail_rate) {
   force(tail_form)
   force(tail_shape)
   force(tail_rate)
   function(dev_year, start_of_tail, end_of_tail) {
      tail_factor_form(dev_year, start_of_tail, end_of_tail,
                       form = tail_form, shape = tail_shape, rate = tail_rate)
   }
}

.m5_build_case <- function(config, tail_form, tail_shape, tail_rate,
                           cache = NULL) {
   if (!is.list(config)) stop("config muss eine benannte Liste sein.",
                              call. = FALSE)
   required <- c("claims_data", "historic_indices", "first_orig_year",
                 "last_orig_year", "threshold", "reserve_classes",
                 "index_year", "years_for_pools",
                 "start_of_tail", "end_of_tail")
   unbekannt <- setdiff(names(config), .m2_config_fields())
   if (length(unbekannt)) {
      stop("Unbekannte Parameter in config: ",
           paste(unbekannt, collapse = ", "), call. = FALSE)
   }
   fehlt <- required[vapply(required, function(nm) is.null(config[[nm]]),
                            logical(1L))]
   if (length(fehlt)) {
      stop("config fehlt: ", paste(fehlt, collapse = ", "), call. = FALSE)
   }
   first_orig_year <- .m2_int_scalar(config$first_orig_year, "first_orig_year")
   last_orig_year <- .m2_int_scalar(config$last_orig_year, "last_orig_year")
   index_year <- .m2_int_scalar(config$index_year, "index_year")
   start_of_tail <- .m2_int_scalar(config$start_of_tail, "start_of_tail",
                                   min = 3L)
   end_of_tail <- .m2_int_scalar(config$end_of_tail, "end_of_tail",
                                 min = start_of_tail)
   threshold <- .m2_num_scalar(config$threshold, "threshold")
   expected_year <- .m2_int_scalar(
      .m2_default(config$expected_year_of_growing_large, 3L),
      "expected_year_of_growing_large", min = 1L
   )
   index_gross_future <- .m2_num_scalar(
      .m2_default(config$index_gross_future, 0), "index_gross_future")
   index_re_future <- .m2_num_scalar(
      .m2_default(config$index_re_future, 0), "index_re_future")
   lower_outlier_limit <- .m2_default(config$lower_outlier_limit, -Inf)
   upper_outlier_limit <- .m2_default(config$upper_outlier_limit, Inf)
   if (!is.numeric(lower_outlier_limit) || length(lower_outlier_limit) != 1L ||
       is.na(lower_outlier_limit)) {
      stop("lower_outlier_limit muss eine Zahl sein.", call. = FALSE)
   }
   if (!is.numeric(upper_outlier_limit) || length(upper_outlier_limit) != 1L ||
       is.na(upper_outlier_limit)) {
      stop("upper_outlier_limit muss eine Zahl sein.", call. = FALSE)
   }
   history_column <- .m2_default(config$history_column, "Cl_payment_cal")
   if (!is.null(cache)) .m2_case_cache_check(cache)

   baue_vorbereitung <- function() {
      indices <- sicr::add_transition_factor(
         sicr::expand_historic_indices(config$historic_indices,
                                       first_orig_year = first_orig_year,
                                       last_orig_year = last_orig_year,
                                       index_gross_future = index_gross_future,
                                       index_re_future = index_re_future),
         index_year = index_year
      )
      extended <- sicr_prepare_data(
         claims_data = config$claims_data,
         indices = indices,
         threshold = threshold,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year,
         expected_year_of_growing_large = expected_year,
         reserve_classes = config$reserve_classes,
         pool_of_annuities = config$pool_of_annuities
      )
      large_claims_list <- sicr::generate_claims_list(
         extended, first_orig_year, last_orig_year
      )
      history <- sicr_generate_history_per_claim(
         extended, history_column, first_orig_year, last_orig_year
      )
      list(indices = indices, extended = extended,
           large_claims_list = large_claims_list, history = history)
   }
   baue_pools <- function(extended) {
      if (.m5_is_linear_tail(tail_form, tail_shape, tail_rate)) {
         return(sicr_generate_pools(
            extended_claims_data = extended,
            reserve_classes = config$reserve_classes,
            years_for_pools = config$years_for_pools,
            start_of_tail = start_of_tail,
            end_of_tail = end_of_tail,
            lower_outlier_limit = lower_outlier_limit,
            upper_outlier_limit = upper_outlier_limit,
            pool_of_annuities = config$pool_of_annuities
         ))
      }
      sicr_generate_pools(
         extended_claims_data = extended,
         reserve_classes = config$reserve_classes,
         years_for_pools = config$years_for_pools,
         start_of_tail = start_of_tail,
         end_of_tail = end_of_tail,
         lower_outlier_limit = lower_outlier_limit,
         upper_outlier_limit = upper_outlier_limit,
         pool_of_annuities = config$pool_of_annuities,
         tail_factor = .m5_tail_fun(tail_form, tail_shape, tail_rate)
      )
   }

   if (is.null(cache)) {
      vorbereitung <- baue_vorbereitung()
      pools <- baue_pools(vorbereitung$extended)
   } else {
      prep_key <- .m2_case_effective_key(.m2_case_prep_inputs(
         claims_data = config$claims_data,
         historic_indices = config$historic_indices,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year,
         threshold = threshold,
         reserve_classes = config$reserve_classes,
         pool_of_annuities = config$pool_of_annuities,
         expected_year = expected_year,
         index_year = index_year,
         index_gross_future = index_gross_future,
         index_re_future = index_re_future,
         history_column = history_column
      ))
      vorbereitung <- .m2_case_prep_get(cache, prep_key, baue_vorbereitung)
      pools <- .m2_case_pools_get(
         cache,
         .m2_case_effective_key(list(
            prep_id = vorbereitung$id,
            inputs = .m2_case_pool_inputs(
               reserve_classes = config$reserve_classes,
               years_for_pools = config$years_for_pools,
               start_of_tail = start_of_tail,
               end_of_tail = end_of_tail,
               lower_outlier_limit = lower_outlier_limit,
               upper_outlier_limit = upper_outlier_limit,
               pool_of_annuities = config$pool_of_annuities,
               tail_form = tail_form, tail_shape = tail_shape,
               tail_rate = tail_rate
            )
         )),
         function() baue_pools(vorbereitung$value$extended)
      )
      vorbereitung <- vorbereitung$value
   }
   list(
      config = config,
      indices = vorbereitung$indices,
      extended = vorbereitung$extended,
      pools = pools,
      large_claims_list = vorbereitung$large_claims_list,
      history = vorbereitung$history
   )
}

sicr_tail_scenario_run <- function(base,
                                   overrides = list(),
                                   n = 1L,
                                   seed = 12345L,
                                   level = 0.95,
                                   progress = FALSE,
                                   cache = NULL,
                                   context = NULL) {
   n <- .m2_int_scalar(n, "n", min = 1L)
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
       !is.finite(seed)) {
      stop("seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   seed <- as.integer(seed)
   if (!is.numeric(level) || length(level) != 1L || is.na(level) ||
       !is.finite(level) || level <= 0 || level >= 1) {
      stop("level muss im Bereich (0, 1) liegen.", call. = FALSE)
   }
   if (!is.logical(progress) || length(progress) != 1L || is.na(progress)) {
      stop("progress muss TRUE oder FALSE sein.", call. = FALSE)
   }
   if (!is.list(overrides)) {
      stop("overrides muss eine Liste sein.", call. = FALSE)
   }
   tail_names <- c("tail_form", "tail_shape", "tail_rate", "annuity_tail")
   erlaubt <- c(.m2_config_fields(), tail_names)
   if (length(overrides)) {
      if (is.null(names(overrides)) || any(!nzchar(names(overrides)))) {
         stop("overrides muss benannt sein.", call. = FALSE)
      }
      unbekannt <- setdiff(names(overrides), erlaubt)
      if (length(unbekannt)) {
         stop("Unbekannte Parameter in overrides: ",
              paste(unbekannt, collapse = ", "), call. = FALSE)
      }
   }
   tail_form <- .m2_default(overrides$tail_form, "linear")
   tail_shape <- .m2_default(overrides$tail_shape, 1)
   tail_rate <- .m2_default(overrides$tail_rate, 1)
   annuity_tail <- .m5_check_annuity_tail(
      .m2_default(overrides$annuity_tail, "shared")
   )
   tail_opts <- .m5_check_tail(tail_form, tail_shape, tail_rate)
   cfg_overrides <- overrides[setdiff(names(overrides), tail_names)]
   merged <- .m2_merge_config(base, cfg_overrides)
   case <- .m5_build_case(merged, tail_opts$form, tail_opts$shape,
                          tail_opts$rate, cache = cache)

   lauf <- .m5_make_sicr(tail_opts, annuity_tail)

   had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   old_seed <- if (had_seed) get(".Random.seed", envir = .GlobalEnv,
                                 inherits = FALSE) else NULL
   on.exit({
      if (had_seed) {
         assign(".Random.seed", old_seed, envir = .GlobalEnv)
      } else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
         rm(".Random.seed", envir = .GlobalEnv)
      }
   }, add = TRUE)

   start_time <- Sys.time()
   n_known <- NROW(case$large_claims_list)
   sims <- sicr_batch(
      seeds = seed - 1L + seq_len(n),
      large_claims_list = case$large_claims_list,
      first_orig_year = merged$first_orig_year,
      last_orig_year = merged$last_orig_year,
      pools = case$pools,
      indices = case$indices,
      history = case$history,
      exposure = merged$exposure,
      years_for_ibnr_pools = merged$years_for_ibnr_pools,
      active_annuities = merged$active_annuities,
      age_shift = merged$age_shift,
      mortality = merged$mortality,
      reinsurance = merged$reinsurance,
      sim_fun = lauf,
      progress = FALSE,
      summary = FALSE,
      context = context
   )
   realisations <- vector("list", n)
   for (i in seq_len(n)) {
      if (progress) {
         cat(sprintf("\r%d of %d (%d%%)", i, n, as.integer(100 * i / n)))
         utils::flush.console()
      }
      sim <- sims[[i]]
      gross <- sum(sim[, , "Gross_sum"])
      ceded <- sum(sim[, , "Reinsurance_sum"])
      n_rows <- dim(sim)[1L]
      known_rows <- if (n_known > 0L) seq_len(min(n_known, n_rows)) else integer(0)
      known_gross <- if (length(known_rows)) {
         sum(sim[known_rows, , "Gross_sum", drop = FALSE])
      } else {
         0
      }
      claim <- if (length(known_rows)) {
         sum(sim[known_rows, , "Claim_payments", drop = FALSE])
      } else {
         0
      }
      active <- if (length(known_rows)) {
         sum(sim[known_rows, , "Active_annuities_payments", drop = FALSE])
      } else {
         0
      }
      future <- if (length(known_rows)) {
         sum(sim[known_rows, , "Future_annuities_payments", drop = FALSE])
      } else {
         0
      }
      realisations[[i]] <- data.frame(
         realisation = i,
         seed = seed + i - 1L,
         gross = gross,
         ceded = ceded,
         net = gross - ceded,
         claim_payments = claim,
         active_annuities = active,
         future_annuities = future,
         ibnr = gross - known_gross,
         rv_share = if (gross != 0) ceded / gross else NA_real_,
         stringsAsFactors = FALSE
      )
   }
   if (progress) cat("\n")
   realisations <- do.call(rbind, realisations)

   gross_s <- .m2_risk_summary(realisations$gross, level)
   ceded_s <- .m2_risk_summary(realisations$ceded, level)
   net_s <- .m2_risk_summary(realisations$net, level)
   metrics <- data.frame(
      gross_mean = gross_s[["mean"]],
      gross_sd = gross_s[["sd"]],
      gross_median = gross_s[["median"]],
      gross_var = gross_s[["var"]],
      gross_tvar = gross_s[["tvar"]],
      known_gross_mean = mean(realisations$gross - realisations$ibnr),
      ibnr_mean = mean(realisations$ibnr),
      claim_mean = mean(realisations$claim_payments),
      active_annuities_mean = mean(realisations$active_annuities),
      future_annuities_mean = mean(realisations$future_annuities),
      ceded_mean = ceded_s[["mean"]],
      ceded_sd = ceded_s[["sd"]],
      ceded_var = ceded_s[["var"]],
      rv_share_mean = mean(realisations$rv_share, na.rm = TRUE),
      rv_share_sd = if (n > 1L) stats::sd(realisations$rv_share,
                                          na.rm = TRUE) else NA_real_,
      net_mean = net_s[["mean"]],
      net_sd = net_s[["sd"]],
      net_median = net_s[["median"]],
      net_var = net_s[["var"]],
      net_tvar = net_s[["tvar"]],
      stringsAsFactors = FALSE
   )
   list(
      realisations = realisations,
      metrics = metrics,
      n = n,
      seed = seed,
      seed_range = c(seed, seed + n - 1L),
      level = level,
      overrides = overrides,
      config = merged,
      tail_form = tail_opts$form,
      tail_shape = tail_opts$shape,
      tail_rate = tail_opts$rate,
      annuity_tail = annuity_tail,
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                             units = "secs"))
   )
}

sicr_tail_scenarios <- function(base,
                                scenarios = list(),
                                n = 10L,
                                seed = 12345L,
                                include_baseline = TRUE,
                                level = 0.95,
                                progress = FALSE,
                                cache = NULL,
                                context = NULL) {
   if (!is.list(scenarios)) {
      stop("scenarios muss eine benannte Liste von Overrides sein.",
           call. = FALSE)
   }
   if (length(scenarios) &&
       (is.null(names(scenarios)) || any(!nzchar(names(scenarios))))) {
      stop("scenarios muss benannt sein.", call. = FALSE)
   }
   if (!is.logical(include_baseline) || length(include_baseline) != 1L) {
      stop("include_baseline muss TRUE oder FALSE sein.", call. = FALSE)
   }
   if (include_baseline && "baseline" %in% names(scenarios)) {
      stop("'baseline' ist fuer include_baseline = TRUE reserviert.",
           call. = FALSE)
   }
   if (include_baseline) scenarios <- c(list(baseline = list()), scenarios)
   if (!length(scenarios)) {
      stop("scenarios darf nicht leer sein.", call. = FALSE)
   }
   if (is.null(cache)) cache <- sicr_case_cache_new()
   else .m2_case_cache_check(cache)
   if (is.null(context)) context <- .sicr_setup_context_new()
   else if (!is.environment(context)) {
      stop("context muss NULL oder ein Setup-Kontext sein.", call. = FALSE)
   }

   start_time <- Sys.time()
   zeilen <- vector("list", length(scenarios))
   realisations <- vector("list", length(scenarios))
   overrides_gespeichert <- vector("list", length(scenarios))
   names(realisations) <- names(overrides_gespeichert) <- names(scenarios)
   for (i in seq_along(scenarios)) {
      nm <- names(scenarios)[i]
      run <- sicr_tail_scenario_run(base, scenarios[[i]], n = n, seed = seed,
                                    level = level, progress = progress,
                                    cache = cache, context = context)
      zeilen[[i]] <- cbind(
         data.frame(scenario = nm, stringsAsFactors = FALSE),
         run$metrics
      )
      realisations[[nm]] <- run$realisations
      overrides_gespeichert[[nm]] <- scenarios[[i]]
   }
   out <- do.call(rbind, zeilen)
   rownames(out) <- NULL
   attr(out, "n") <- as.integer(n)
   attr(out, "seed") <- as.integer(seed)
   attr(out, "seed_range") <- c(as.integer(seed),
                                as.integer(seed) + as.integer(n) - 1L)
   attr(out, "level") <- level
   attr(out, "overrides") <- overrides_gespeichert
   attr(out, "realisations") <- realisations
   attr(out, "elapsed_seconds") <- as.numeric(
      difftime(Sys.time(), start_time, units = "secs")
   )
   out
}

sicr_tail_scenario_grid <- function(base,
                                    age_shift_step = 2L,
                                    mortality_factors = c(0.8, 1.2),
                                    generation_trends = c(-0.05, 0.05)) {
   if (!is.list(base)) stop("base muss eine benannte Liste sein.",
                            call. = FALSE)
   required <- c("start_of_tail", "end_of_tail")
   fehlt <- required[vapply(required, function(nm) is.null(base[[nm]]),
                            logical(1L))]
   if (length(fehlt)) {
      stop("base fehlt: ", paste(fehlt, collapse = ", "), call. = FALSE)
   }
   age_shift_step <- .m5_int_scalar(age_shift_step, "age_shift_step",
                                    min = 1L)
   if (!is.numeric(mortality_factors) || length(mortality_factors) != 2L ||
       anyNA(mortality_factors) || any(!is.finite(mortality_factors)) ||
       any(mortality_factors <= 0)) {
      stop("mortality_factors muss zwei positive Zahlen enthalten.",
           call. = FALSE)
   }
   if (!is.numeric(generation_trends) || length(generation_trends) != 2L ||
       anyNA(generation_trends) || any(!is.finite(generation_trends)) ||
       generation_trends[1L] > 0 || generation_trends[2L] < 0) {
      stop("generation_trends muss zwei endliche Zahlen mit erstem Wert <= 0 und zweitem Wert >= 0 enthalten.",
           call. = FALSE)
   }
   if (is.null(base$age_shift) && is.null(base$mortality)) {
      stop("base braucht age_shift oder mortality fuer Sterblichkeitsszenarien.",
           call. = FALSE)
   }
   start <- .m2_int_scalar(base$start_of_tail, "start_of_tail", min = 3L)
   T_end <- .m2_int_scalar(base$end_of_tail, "end_of_tail", min = start)
   M <- start - 1L
   M_low <- max(2L, M - 2L)
   M_high <- M + 2L
   T_low <- max(start, T_end - 10L)
   T_high <- T_end + 10L

   grid <- list(
      M_low = list(start_of_tail = as.integer(M_low + 1L)),
      M_high = list(start_of_tail = as.integer(M_high + 1L)),
      T_low = list(end_of_tail = as.integer(T_low)),
      T_high = list(end_of_tail = as.integer(T_high)),
      tail_fast = list(tail_form = "power", tail_shape = 2),
      tail_slow = list(tail_form = "power", tail_shape = 0.5),
      tail_exponential = list(tail_form = "exponential", tail_rate = 1),
      annuity_tail_separate = list(annuity_tail = "none")
   )
   if (!is.null(base$age_shift)) {
      low <- stress_mortality(mortality = base$mortality,
                              age_shift = base$age_shift,
                              age_shift_delta = -age_shift_step)
      high <- stress_mortality(mortality = base$mortality,
                               age_shift = base$age_shift,
                               age_shift_delta = age_shift_step)
      grid$age_shift_longevity <- list(age_shift = low$age_shift,
                                       mortality = low$mortality)
      grid$age_shift_adverse <- list(age_shift = high$age_shift,
                                     mortality = high$mortality)
      gen_low <- generation_table(mortality = base$mortality,
                                  age_shift = base$age_shift,
                                  cohort_trend = generation_trends[1L])
      gen_high <- generation_table(mortality = base$mortality,
                                   age_shift = base$age_shift,
                                   cohort_trend = generation_trends[2L])
      grid$generation_longevity <- list(age_shift = gen_low$age_shift,
                                        mortality = gen_low$mortality)
      grid$generation_adverse <- list(age_shift = gen_high$age_shift,
                                      mortality = gen_high$mortality)
   }
   if (!is.null(base$mortality)) {
      low <- stress_mortality(mortality = base$mortality,
                              age_shift = base$age_shift,
                              mortality_factor = mortality_factors[1L])
      high <- stress_mortality(mortality = base$mortality,
                               age_shift = base$age_shift,
                               mortality_factor = mortality_factors[2L])
      grid$mortality_longevity <- list(age_shift = low$age_shift,
                                       mortality = low$mortality)
      grid$mortality_adverse <- list(age_shift = high$age_shift,
                                     mortality = high$mortality)
   }
   grid
}

# --- Kalibrierungs-/Diagnoseauswertung der M5-Szenarien -----------------------
# Verbindet die M5-Szenario-Huelle mit den M3-Diagnosen: im Vignettenbeispiel
# (Reservierung valuation_year, Ist im Folgejahr) wird je Szenario die
# Verteilungsabdeckung (Intervallueberdeckung, PIT, CRPS) ueber
# distribution_coverage() ausgewertet; zusaetzlich kann das historische
# Ultimate-Backtesting aus ultimate_backtest() fuer die vorhandenen Dreiecke
# mitgefuehrt werden. Die Defaults der Szenario-Huelle bleiben unveraendert
# paperkonform; Abweichungen werden nur ausgewiesen.

if (!exists("distribution_coverage", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M3.R"))
}

.m5_vignette_base <- function(base, valuation_year) {
   if (!is.list(base)) stop("base muss eine benannte Liste sein.", call. = FALSE)
   first_orig_year <- .m2_int_scalar(base$first_orig_year, "first_orig_year")
   last_orig_year <- .m2_int_scalar(base$last_orig_year, "last_orig_year")
   valuation_year <- .m2_int_scalar(valuation_year, "valuation_year")
   if (valuation_year < first_orig_year || valuation_year >= last_orig_year) {
      stop("valuation_year muss vor base$last_orig_year liegen.", call. = FALSE)
   }
   if (!is.null(base$index_year) &&
       as.integer(base$index_year) > valuation_year) {
      stop("valuation_year muss mindestens base$index_year sein.",
           call. = FALSE)
   }
   if (is.null(base$claims_data) || !is.data.frame(base$claims_data) ||
       !all(c("Calendar_year", "Origin_year") %in% names(base$claims_data))) {
      stop("base$claims_data braucht Calendar_year und Origin_year.",
           call. = FALSE)
   }
   if (!any(as.integer(base$claims_data$Calendar_year) > valuation_year)) {
      stop("base$claims_data enthaelt kein Ist-Jahr nach valuation_year.",
           call. = FALSE)
   }
   if (is.null(base$historic_indices) || !is.data.frame(base$historic_indices) ||
       !("Calendar_year" %in% names(base$historic_indices))) {
      stop("base$historic_indices braucht Calendar_year.", call. = FALSE)
   }
   out <- base
   out$claims_data <- base$claims_data[
      as.integer(base$claims_data$Calendar_year) <= valuation_year, ,
      drop = FALSE
   ]
   out$historic_indices <- base$historic_indices[
      as.integer(base$historic_indices$Calendar_year) <= valuation_year, ,
      drop = FALSE
   ]
   out$last_orig_year <- valuation_year
   if (!is.null(base$years_for_pools)) {
      out$years_for_pools <- base$years_for_pools[
         base$years_for_pools <= valuation_year
      ]
   }
   if (!is.null(base$years_for_ibnr_pools)) {
      out$years_for_ibnr_pools <- base$years_for_ibnr_pools[
         base$years_for_ibnr_pools <= valuation_year
      ]
   }
   if (!is.null(base$active_annuities)) {
      a <- base$active_annuities
      if (!is.data.frame(a) ||
          !all(c("Entering_year", "Annuity_start", "Annuity_end") %in%
               names(a))) {
         stop("active_annuities braucht Entering_year, Annuity_start und Annuity_end.",
              call. = FALSE)
      }
      a <- a[a$Entering_year <= valuation_year &
                a$Annuity_start <= valuation_year &
                (a$Annuity_end == 0L | a$Annuity_end > valuation_year), ,
             drop = FALSE
      ]
      a$Calendar_year <- valuation_year
      out$active_annuities <- a
   }
   if (!is.null(base$reinsurance)) {
      r <- base$reinsurance
      if (!is.data.frame(r) || !("Origin_year" %in% names(r))) {
         stop("reinsurance braucht Origin_year.", call. = FALSE)
      }
      out$reinsurance <- r[r$Origin_year <= valuation_year, , drop = FALSE]
   }
   out
}

.m5_variant_series <- function(case, config, tail_opts, annuity_tail,
                               n, seed, views, progress = FALSE,
                               years = NULL, context = NULL) {
   lauf <- .m5_make_sicr(tail_opts, annuity_tail)
   n_known <- NROW(case$large_claims_list)
   if (n_known < 1L) {
      stop("Vignette enthaelt keine bekannten Schaeden.", call. = FALSE)
   }
   listen <- stats::setNames(
      lapply(views, function(v) vector("list", n)), views
   )
   # Issue #63, Schritt 13: im Backtest wertet distribution_coverage() nur die
   # Ist-Jahre aus; die Ansichten werden daher direkt auf diese Kalenderjahre
   # beschraenkt statt fuer alle 250 Jahre aggregiert. Ohne years bleibt das
   # Ergebnis unveraendert vollstaendig (interne Aufrufer/Tests).
   col_keep <- NULL
   if (!is.null(years)) {
      if (!is.numeric(years) || length(years) < 1L || anyNA(years) ||
          any(!is.finite(years)) || any(years != floor(years))) {
         stop("years muss eindeutige gueltige Kalenderjahre enthalten.",
              call. = FALSE)
      }
      jahre <- as.character(years)
      if (any(!nzchar(jahre)) || anyDuplicated(jahre)) {
         stop("years muss eindeutige gueltige Kalenderjahre enthalten.",
              call. = FALSE)
      }
   }
   sims <- sicr_batch(
      seeds = seed - 1L + seq_len(n),
      large_claims_list = case$large_claims_list,
      first_orig_year = config$first_orig_year,
      last_orig_year = config$last_orig_year,
      pools = case$pools,
      indices = case$indices,
      history = case$history,
      exposure = NULL,
      years_for_ibnr_pools = NULL,
      active_annuities = config$active_annuities,
      age_shift = config$age_shift,
      mortality = config$mortality,
      reinsurance = config$reinsurance,
      sim_fun = lauf,
      progress = FALSE,
      summary = FALSE,
      # Issue #63, Schritt 13: die Sichten nutzen nur Ebenen aus 1:5;
      # detailed_export = FALSE laesst die ungenutzten Ebenen 8:15 weg.
      detailed_export = FALSE,
      context = context
   )
   if (!is.null(years) && length(sims)) {
      col_keep <- match(jahre, as.character(dimnames(sims[[1L]])[[2L]]))
      if (anyNA(col_keep)) col_keep <- NULL
   }
   for (i in seq_len(n)) {
      if (progress) {
         cat(sprintf("\r%d of %d (%d%%)", i, n, as.integer(100 * i / n)))
         utils::flush.console()
      }
      # Wie im M3-Vignettenbeispiel ohne Exposure/IBNR-Zeilen; die Abdeckung
      # wertet die bekannten Schaeden (drop_ibnr_claims) gegen den Ist-Wert aus.
      sim <- sims[[i]]
      max_index <- min(n_known, dim(sim)[1L])
      hole <- function(cols) {
         teil <- if (is.null(col_keep)) {
            sim[seq_len(max_index), , cols, drop = FALSE]
         } else {
            sim[seq_len(max_index), col_keep, cols, drop = FALSE]
         }
         rowSums(teil, dims = 2)
      }
      claims <- hole("Claim_payments")
      annuities <- hole(c("Active_annuities_payments",
                          "Future_annuities_payments"))
      werte <- list(
         claims = claims,
         annuities = annuities,
         gross = claims + annuities,
         rv = hole("Reinsurance_sum")
      )
      for (v in views) listen[[v]][[i]] <- werte[[v]]
   }
   if (progress) cat("\n")
   out <- lapply(listen, function(lst) {
      arr <- simplify2array(lst)
      dimnames(arr)[[3L]] <- as.character(seed:(seed + n - 1L))
      arr
   })
   spalten <- list(
      claims = "Claim_payments",
      annuities = c("Active_annuities_payments",
                    "Future_annuities_payments"),
      gross = c("Claim_payments", "Active_annuities_payments",
                "Future_annuities_payments"),
      rv = "Reinsurance_sum"
   )
   for (v in views) {
      attr(out[[v]], "last_orig_year") <- config$last_orig_year
      attr(out[[v]], "columns") <- spalten[[v]]
      attr(out[[v]], "large_claims_list") <- case$large_claims_list
   }
   out
}

.m5_vignette_actual <- function(full_base, vignette_base, case,
                                backtest_years) {
   if (!is.numeric(backtest_years) || length(backtest_years) < 1L ||
       anyNA(backtest_years) || any(backtest_years != floor(backtest_years))) {
      stop("backtest_years muss ganze Kalenderjahre enthalten.", call. = FALSE)
   }
   backtest_years <- as.integer(backtest_years)
   if (anyDuplicated(backtest_years) ||
       any(diff(backtest_years) != 1L)) {
      stop("backtest_years muss aufeinanderfolgende Kalenderjahre enthalten.",
           call. = FALSE)
   }
   erste <- backtest_years[1L]
   ids <- as.character(case$large_claims_list$Claim_id)
   claims_data <- full_base$claims_data
   actual_claims <- actual_payments_matrix(
      claims_data, ids, backtest_years, columns = "Cl_payment_cal"
   )
   actual_annuities <- actual_payments_matrix(
      claims_data, ids, backtest_years, columns = "An_payment_cal"
   )
   actual_gross <- actual_claims + actual_annuities
   actual_rv <- matrix(
      0, nrow = length(ids), ncol = length(backtest_years),
      dimnames = list(ids, as.character(backtest_years))
   )
   if (!is.null(full_base$reinsurance)) {
      future_actual <- matrix(
         0, nrow = length(ids), ncol = 250L,
         dimnames = list(ids, as.character(erste:(erste + 249L)))
      )
      future_actual[, match(as.character(backtest_years),
                            colnames(future_actual))] <- actual_gross
      xl_indices <- sicr_generate_xl_indices_per_claim(
         claims_list = case$large_claims_list,
         reinsurance = full_base$reinsurance,
         indices = case$indices,
         first_orig_year = vignette_base$first_orig_year,
         last_orig_year = vignette_base$last_orig_year
      )
      actual_rv_future <- xl_cashflow(
         future_payments = future_actual,
         claims_list = case$large_claims_list,
         history = case$history,
         reinsurance = full_base$reinsurance,
         indices = case$indices,
         xl_indices_per_claim = xl_indices,
         output = "future"
      )
      spalten <- match(as.character(backtest_years),
                       colnames(actual_rv_future))
      if (anyNA(spalten)) {
         spalten <- seq_along(backtest_years)
      }
      actual_rv <- actual_rv_future[, spalten, drop = FALSE]
      rownames(actual_rv) <- ids
      colnames(actual_rv) <- as.character(backtest_years)
   }
   list(claims = actual_claims, annuities = actual_annuities,
        gross = actual_gross, rv = actual_rv)
}

sicr_tail_scenario_calibration <- function(base,
                                           scenarios = NULL,
                                           n = 10L,
                                           seed = 12345L,
                                           valuation_year = NULL,
                                           levels = c(0.5, 0.9, 0.95),
                                           views = c("claims", "annuities",
                                                     "gross", "rv"),
                                           groups = c("reserve_class",
                                                      "origin_year",
                                                      "dev_year"),
                                           paid = NULL,
                                           reserved = NULL,
                                           benchmarks = NULL,
                                           include_baseline = TRUE,
                                           progress = FALSE,
                                           horizons = 1L,
                                           cache = NULL,
                                           context = NULL) {
   if (!is.list(base)) stop("base muss eine benannte Liste sein.", call. = FALSE)
   n <- .m2_int_scalar(n, "n", min = 1L)
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
       !is.finite(seed)) {
      stop("seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   seed <- as.integer(seed)
   if (!is.logical(progress) || length(progress) != 1L || is.na(progress)) {
      stop("progress muss TRUE oder FALSE sein.", call. = FALSE)
   }
   horizons <- .m2_int_scalar(horizons, "horizons", min = 1L)
   if (horizons > 250L) {
      stop("horizons darf hoechstens 250 Kalenderjahre umfassen.",
           call. = FALSE)
   }
   if (!is.logical(include_baseline) || length(include_baseline) != 1L) {
      stop("include_baseline muss TRUE oder FALSE sein.", call. = FALSE)
   }
   if (!is.character(views) || length(views) < 1L || anyDuplicated(views) ||
       !all(views %in% c("claims", "annuities", "gross", "rv"))) {
      stop("views muss eine Teilmenge von claims, annuities, gross, rv sein.",
           call. = FALSE)
   }
   if (is.null(valuation_year)) {
      last <- .m2_int_scalar(base$last_orig_year, "last_orig_year")
      valuation_year <- last - 1L
   }
   valuation_year <- .m2_int_scalar(valuation_year, "valuation_year")
   backtest_year <- valuation_year + 1L
   if (xor(is.null(paid), is.null(reserved))) {
      stop("paid und reserved muessen gemeinsam gesetzt oder NULL sein.",
           call. = FALSE)
   }
   vignette_base <- .m5_vignette_base(base, valuation_year)
   backtest_years <- seq.int(backtest_year, by = 1L, length.out = horizons)
   if (!is.data.frame(base$claims_data) ||
       !("Calendar_year" %in% names(base$claims_data))) {
      stop("base$claims_data braucht Calendar_year.", call. = FALSE)
   }
   max_actual <- max(as.integer(base$claims_data$Calendar_year), na.rm = TRUE)
   if (!is.finite(max_actual) || backtest_year + horizons - 1L > max_actual) {
      stop("horizons reicht ueber die vorhandenen Ist-Jahre in ",
           "base$claims_data hinaus (hoechstens ",
           max(0L, max_actual - backtest_year + 1L), " Jahre ab ",
           backtest_year, ").", call. = FALSE)
   }
   if (is.null(scenarios)) {
      scenarios <- sicr_tail_scenario_grid(base)
   }
   if (!is.list(scenarios)) {
      stop("scenarios muss eine benannte Liste von Overrides sein.",
           call. = FALSE)
   }
   if (length(scenarios) &&
       (is.null(names(scenarios)) || any(!nzchar(names(scenarios))))) {
      stop("scenarios muss benannt sein.", call. = FALSE)
   }
   if (include_baseline && "baseline" %in% names(scenarios)) {
      stop("'baseline' ist fuer include_baseline = TRUE reserviert.",
           call. = FALSE)
   }
   if (include_baseline) scenarios <- c(list(baseline = list()), scenarios)
   if (!length(scenarios)) {
      stop("scenarios darf nicht leer sein.", call. = FALSE)
   }
   if (is.null(cache)) cache <- sicr_case_cache_new()
   else .m2_case_cache_check(cache)
   if (is.null(context)) context <- .sicr_setup_context_new()
   else if (!is.environment(context)) {
      stop("context muss NULL oder ein Setup-Kontext sein.", call. = FALSE)
   }
   tail_names <- c("tail_form", "tail_shape", "tail_rate", "annuity_tail")
   szenario_names <- c("start_of_tail", "end_of_tail", "age_shift", "mortality")
   erlaubt <- c(szenario_names, tail_names)
   if (length(scenarios)) {
      for (nm in names(scenarios)) {
         ov <- scenarios[[nm]]
         if (!is.list(ov)) {
            stop("overrides fuer '", nm, "' muessen eine Liste sein.",
                 call. = FALSE)
         }
         if (length(ov)) {
            if (is.null(names(ov)) || any(!nzchar(names(ov)))) {
               stop("overrides fuer '", nm, "' muessen benannt sein.",
                    call. = FALSE)
            }
            unbekannt <- setdiff(names(ov), erlaubt)
            if (length(unbekannt)) {
               if (any(unbekannt %in% .m2_config_fields())) {
                  stop("Szenario '", nm,
                       "' darf Datenbasis und Bewertungsjahre im Backtest nicht aendern: ",
                       paste(unbekannt, collapse = ", "), call. = FALSE)
               }
               stop("Unbekannte Parameter in overrides: ",
                    paste(unbekannt, collapse = ", "), call. = FALSE)
            }
         }
      }
   }

   had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   old_seed <- if (had_seed) get(".Random.seed", envir = .GlobalEnv,
                                 inherits = FALSE) else NULL
   on.exit({
      if (had_seed) {
         assign(".Random.seed", old_seed, envir = .GlobalEnv)
      } else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
         rm(".Random.seed", envir = .GlobalEnv)
      }
   }, add = TRUE)

   baseline_case <- .m5_build_case(vignette_base, "linear", 1, 1,
                                   cache = cache)
   actual <- .m5_vignette_actual(base, vignette_base, baseline_case,
                                 backtest_years)

   start_time <- Sys.time()
   zeilen <- list()
   detail <- list()
   for (i in seq_along(scenarios)) {
      nm <- names(scenarios)[i]
      ov <- scenarios[[nm]]
      tail_form <- .m2_default(ov$tail_form, "linear")
      tail_shape <- .m2_default(ov$tail_shape, 1)
      tail_rate <- .m2_default(ov$tail_rate, 1)
      annuity_tail <- .m5_check_annuity_tail(
         .m2_default(ov$annuity_tail, "shared")
      )
      tail_opts <- .m5_check_tail(tail_form, tail_shape, tail_rate)
      cfg_over <- ov[setdiff(names(ov), tail_names)]
      merged <- .m2_merge_config(vignette_base, cfg_over)
      case <- .m5_build_case(merged, tail_opts$form, tail_opts$shape,
                             tail_opts$rate, cache = cache)
      serien <- .m5_variant_series(case, merged, tail_opts, annuity_tail,
                                   n = n, seed = seed, views = views,
                                   progress = progress,
                                   years = backtest_years,
                                   context = context)
      detail[[nm]] <- list()
      for (view in views) {
         cov <- distribution_coverage(
            serien[[view]], actual[[view]],
            levels = levels, groups = groups
         )
         detail[[nm]][[view]] <- cov
         gesamt <- cov[cov$group == "overall", , drop = FALSE]
         zeile <- cbind(
            data.frame(scenario = nm, view = view,
                       stringsAsFactors = FALSE),
            gesamt[, setdiff(names(gesamt), c("group", "level")), drop = FALSE]
         )
         rownames(zeile) <- NULL
         zeilen[[length(zeilen) + 1L]] <- zeile
      }
   }
   coverage <- do.call(rbind, zeilen)
   rownames(coverage) <- NULL
   metric_cols <- c(
      grep("^coverage_", names(coverage), value = TRUE),
      "pit_mean", "crps_mean"
   )
   delta_cols <- paste0("delta_", metric_cols)
   for (dc in delta_cols) coverage[[dc]] <- NA_real_
   if (include_baseline) {
      baseline <- coverage[coverage$scenario == "baseline", , drop = FALSE]
      for (k in seq_len(nrow(coverage))) {
         base_row <- baseline[baseline$view == coverage$view[k], ,
                              drop = FALSE]
         if (nrow(base_row) == 1L) {
            for (m in metric_cols) {
               coverage[[paste0("delta_", m)]][k] <-
                  coverage[[m]][k] - base_row[[m]][1L]
            }
         }
      }
   }

   ultimate <- NULL
   if (!is.null(paid) && !is.null(reserved)) {
      ultimate <- ultimate_backtest(paid, reserved, benchmarks = benchmarks)
   }
   attr(coverage, "n") <- as.integer(n)
   attr(coverage, "seed_range") <- c(seed, seed + n - 1L)
   attr(coverage, "valuation_year") <- as.integer(valuation_year)
   attr(coverage, "backtest_year") <- as.integer(backtest_year)
   attr(coverage, "backtest_years") <- as.integer(backtest_years)
   attr(coverage, "horizons") <- as.integer(horizons)
   attr(coverage, "levels") <- as.numeric(levels)
   attr(coverage, "views") <- views
   attr(coverage, "note") <- paste(
      "M5-Szenarien im Vignettenbeispiel gegen Ist-Zahlungen der Folgejahre;",
      "delta_* ist die Abweichung zur Baseline (paperkonform).",
      "Keine Default-Aenderung ohne Validierung auf Realbestaenden."
   )
   list(
      coverage = coverage,
      coverage_detail = detail,
      ultimate = ultimate,
      ultimate_summary = if (!is.null(ultimate)) ultimate$summary else NULL,
      valuation_year = as.integer(valuation_year),
      backtest_year = as.integer(backtest_year),
      backtest_years = as.integer(backtest_years),
      horizons = as.integer(horizons),
      n = as.integer(n),
      seed = seed,
      seed_range = c(seed, seed + n - 1L),
      levels = as.numeric(levels),
      views = views,
      groups = groups,
      overrides = scenarios,
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                             units = "secs"))
   )
}

# --- Kalibrierungs-/Diagnosebericht mit Empfehlung und Entscheidungsvorlage ---
# sicr_tail_calibration_diagnostic() legt auf sicr_tail_scenario_calibration()
# auf und macht die Auswertung fuer einen explizit benannten Bestand
# (Beispiel-, synthetische oder reale Daten) als Empfehlung und
# Entscheidungsvorlage lesbar: Ranking der Szenarien, Themenbelege fuer
# M/T/Tail-Form, Renten-Nachlauf und Sterblichkeit/Generationstafel,
# Entscheidungsvorlage A/B/C und dokumentierte Grenzen. Es wird kein Default
# geaendert; data_origin muss ausdruecklich angegeben werden.

.m5_check_data_origin <- function(data_origin) {
   if (is.null(data_origin) || !is.character(data_origin) ||
       length(data_origin) != 1L || is.na(data_origin) ||
       !(data_origin %in% c("synthetic", "example", "real"))) {
      stop("data_origin muss ausdruecklich 'synthetic', 'example' oder 'real' sein.",
           call. = FALSE)
   }
   data_origin
}

.m5_tail_topic_defs <- function() {
   list(
      tail_m_t_form = list(
         keys = c("tail_form", "tail_shape", "tail_rate",
                  "start_of_tail", "end_of_tail"),
         current_default = paste(
            "paperkonform linear (Paper 2.4.4), M/T aus base",
            "(start_of_tail/end_of_tail)"
         )
      ),
      annuity_tail = list(
         keys = "annuity_tail",
         current_default = paste(
            "annuity_tail = 'shared' (gemeinsamer Schadentail-Faktor,",
            "paperkonform)"
         )
      ),
      mortality_generation = list(
         keys = c("mortality", "age_shift"),
         current_default = paste(
            "feste Sterbetafel/Altersverschiebung aus base",
            "(keine Generationstafel)"
         )
      )
   )
}

.m5_tail_decision_template <- function(topic_evidence) {
  vorlage <- list(
      tail_m_t_form = list(
         list("Paperkonforme Form (linear) und M/T der Basis beibehalten; M/T/Tail-Form je Bestand nur ueber diese Diagnose kalibrieren (keine globale Default-Aenderung).", TRUE, FALSE),
         list("Nichtlineare Tail-Form (Power/Exponential) als optionale Variante je Bestand zulassen, Default linear; erst nach Realbestand-Validierung und Owner-Freigabe.", FALSE, FALSE),
         list("Globale Defaults fuer M/T/Tail-Form aendern; erst nach Realbestand-Validierung mit mehreren Horizonten und Owner-Freigabe.", FALSE, TRUE)
      ),
      annuity_tail = list(
         list("annuity_tail = 'shared' als Default beibehalten; 'none' bleibt optionale Sensitivitaet; Default-Entscheidung erst nach Realbestand-Validierung.", TRUE, FALSE),
         list("annuity_tail = 'none' in Standard-/Diagnoseausgabe prominenter fuehren, Default shared bleibt.", FALSE, FALSE),
         list("annuity_tail = 'none' als Default setzen; erst nach Realbestand-Validierung und Owner-Freigabe.", FALSE, TRUE)
      ),
      mortality_generation = list(
         list("Feste Sterbetafel/Altersverschiebung als Default beibehalten; Generationstafel/Age-Shift/Mortalitaetsstress bleiben optionale Sensitivitaet.", TRUE, FALSE),
         list("Generationstafel als zusaetzliche optionale Standard-Sensitivitaet im Diagnoselauf fuehren (Default unveraendert).", FALSE, FALSE),
         list("Generationstafel/Generationssterblichkeit als Default setzen; erst nach Realbestand-Validierung und Owner-Freigabe.", FALSE, TRUE)
      )
   )
   optionen <- c("A", "B", "C")
   zeilen <- list()
   for (topic in names(vorlage)) {
      ev <- topic_evidence[topic_evidence$topic == topic, , drop = FALSE]
      best <- if (nrow(ev) == 1L) ev$best_scenario[1L] else NA_character_
      ev_status <- if (nrow(ev) == 1L) ev$evidence_status[1L] else NA_character_
      for (j in seq_along(optionen)) {
         eintrag <- vorlage[[topic]][[j]]
         zeilen[[length(zeilen) + 1L]] <- data.frame(
            topic = topic,
            option = optionen[j],
            recommendation = eintrag[[1L]],
            recommended = isTRUE(eintrag[[2L]]),
            default_change = isTRUE(eintrag[[3L]]),
            requires_real_validation = optionen[j] != "A",
            evidence_scenario = best,
            evidence_status = ev_status,
            status = "owner_decision_required",
            stringsAsFactors = FALSE
         )
      }
   }
   out <- do.call(rbind, zeilen)
   rownames(out) <- NULL
   out
}

sicr_tail_calibration_diagnostic <- function(base,
                                             scenarios = NULL,
                                             n = 10L,
                                             seed = 12345L,
                                             valuation_year = NULL,
                                             horizons = 1L,
                                             levels = c(0.5, 0.9, 0.95),
                                             views = c("claims", "annuities",
                                                       "gross", "rv"),
                                             groups = c("reserve_class",
                                                        "origin_year",
                                                        "dev_year"),
                                             paid = NULL,
                                             reserved = NULL,
                                             benchmarks = NULL,
                                             include_baseline = TRUE,
                                             data_origin = NULL,
                                             portfolio_label = NULL,
                                             progress = FALSE,
                                             cache = NULL) {
   data_origin <- .m5_check_data_origin(data_origin)
   if (is.null(portfolio_label)) {
      portfolio_label <- switch(
         data_origin,
         example = "Beispielbestand (Repo-Vignette)",
         synthetic = "Synthetischer Bestand",
         real = "Realbestand"
      )
   }
   if (!is.character(portfolio_label) || length(portfolio_label) != 1L ||
       is.na(portfolio_label) || !nzchar(portfolio_label)) {
      stop("portfolio_label muss eine nicht-leere Zeichenkette sein.",
           call. = FALSE)
   }
   if (is.null(scenarios)) scenarios <- sicr_tail_scenario_grid(base)
   if (!is.null(cache)) .m2_case_cache_check(cache)

   start_time <- Sys.time()
   cal <- sicr_tail_scenario_calibration(
      base,
      scenarios = scenarios,
      n = n,
      seed = seed,
      valuation_year = valuation_year,
      levels = levels,
      views = views,
      groups = groups,
      paid = paid,
      reserved = reserved,
      benchmarks = benchmarks,
      include_baseline = include_baseline,
      progress = progress,
      horizons = horizons,
      cache = cache
   )
   cov <- cal$coverage
   coverage_cols <- grep("^coverage_", names(cov), value = TRUE)
   erwartet <- as.numeric(gsub("_", ".",
                               sub("^coverage_", "", coverage_cols))) / 100
   score_rows <- function(z) {
      cov_err <- if (length(coverage_cols)) {
         mean(vapply(seq_along(coverage_cols), function(j) {
            mean(abs(z[[coverage_cols[j]]] - erwartet[j]))
         }, numeric(1L)))
      } else {
         NA_real_
      }
      pit_err <- mean(abs(z$pit_mean - 0.5))
      delta_crps <- if ("delta_crps_mean" %in% names(z)) {
         werte <- z$delta_crps_mean[is.finite(z$delta_crps_mean)]
         if (length(werte)) mean(werte) else NA_real_
      } else {
         NA_real_
      }
      data.frame(
         n_rows = nrow(z),
         coverage_error = cov_err,
         pit_error = pit_err,
         score = cov_err + pit_err,
         mean_crps = mean(z$crps_mean),
         mean_delta_crps = delta_crps,
         stringsAsFactors = FALSE
      )
   }

   szenarien <- unique(cov$scenario)
   ranking_list <- lapply(szenarien, function(nm) {
      z <- cov[cov$scenario == nm, , drop = FALSE]
      cbind(data.frame(scenario = nm, stringsAsFactors = FALSE),
            score_rows(z))
   })
   ranking <- do.call(rbind, ranking_list)
   basis_score <- if ("baseline" %in% ranking$scenario) {
      ranking$score[ranking$scenario == "baseline"][1L]
   } else {
      NA_real_
   }
   ranking$delta_score_vs_baseline <- ranking$score - basis_score
   ranking$improves_baseline <- ifelse(
      is.finite(ranking$delta_score_vs_baseline),
      ranking$delta_score_vs_baseline < 0,
      NA
   )
   ranking$rank <- rank(ranking$score, ties.method = "first")
   ranking <- ranking[order(ranking$rank), , drop = FALSE]
   rownames(ranking) <- NULL

   by_view_list <- list()
   for (nm in szenarien) {
      for (v in views) {
         z <- cov[cov$scenario == nm & cov$view == v, , drop = FALSE]
         if (!nrow(z)) next
         by_view_list[[length(by_view_list) + 1L]] <- cbind(
            data.frame(scenario = nm, view = v, stringsAsFactors = FALSE),
            score_rows(z)
         )
      }
   }
   ranking_by_view <- do.call(rbind, by_view_list)
   ranking_by_view$rank_in_view <- ave(
      ranking_by_view$score,
      ranking_by_view$view,
      FUN = function(x) rank(x, ties.method = "first")
   )
   rownames(ranking_by_view) <- NULL

   calibration_status <- if (data_origin == "real") {
      "diagnose_realbestand"
   } else {
      "illustrativ"
   }
   topic_defs <- .m5_tail_topic_defs()
   topic_rows <- lapply(names(topic_defs), function(topic) {
      def <- topic_defs[[topic]]
      szen <- szenarien[vapply(szenarien, function(nm) {
         ov <- cal$overrides[[nm]]
         if (nm == "baseline" || is.null(ov)) return(FALSE)
         any(names(ov) %in% def$keys)
      }, logical(1L))]
      if (!length(szen)) {
         return(data.frame(
            topic = topic,
            n_scenarios = 0L,
            best_scenario = NA_character_,
            best_score = NA_real_,
            baseline_score = basis_score,
            delta_score = NA_real_,
            improves_baseline = NA,
            best_mean_delta_crps = NA_real_,
            current_default = def$current_default,
            evidence_status = calibration_status,
            stringsAsFactors = FALSE
         ))
      }
      sub <- ranking[ranking$scenario %in% szen, , drop = FALSE]
      best <- sub[which.min(sub$score), , drop = FALSE]
      delta <- best$score[1L] - basis_score
      data.frame(
         topic = topic,
         n_scenarios = length(szen),
         best_scenario = best$scenario[1L],
         best_score = best$score[1L],
         baseline_score = basis_score,
         delta_score = delta,
         improves_baseline = if (is.finite(delta)) delta < 0 else NA,
         best_mean_delta_crps = best$mean_delta_crps[1L],
         current_default = def$current_default,
         evidence_status = calibration_status,
         stringsAsFactors = FALSE
      )
   })
   topic_evidence <- do.call(rbind, topic_rows)
   rownames(topic_evidence) <- NULL

   recommendation <- lapply(names(topic_defs), function(topic) {
      def <- topic_defs[[topic]]
      ev <- topic_evidence[topic_evidence$topic == topic, , drop = FALSE]
      empfehlung <- if (data_origin == "real") {
         "Paperkonforme Baseline als Default beibehalten; bestes Szenario als Kandidat fuer die Owner-Entscheidung pruefen, keine automatische Uebernahme."
      } else {
         "Paperkonforme Baseline als Default beibehalten; Diagnose auf Beispiel-/synthetischen Daten ist nur illustrativ, keine Default-Aenderung."
      }
      data.frame(
         topic = topic,
         current_default = def$current_default,
         best_scenario = ev$best_scenario[1L],
         delta_score_vs_baseline = ev$delta_score[1L],
         recommendation = empfehlung,
         default_change = FALSE,
         decision_status = "owner_decision_required",
         calibration_status = calibration_status,
         data_origin = data_origin,
         portfolio_label = portfolio_label,
         stringsAsFactors = FALSE
      )
   })
   recommendation <- do.call(rbind, recommendation)
   rownames(recommendation) <- NULL
   decision_template <- .m5_tail_decision_template(topic_evidence)

   limitation <- if (data_origin == "real") {
      paste(
         "Diagnose auf dem uebergebenen Realbestand; Gueltigkeit haengt von",
         "Datenumfang, beobachteten Horizonten, Preisbasis und Modellannahmen ab.",
         "Die Empfehlung ist eine Entscheidungsvorlage an den Owner und aendert",
         "keinen Default."
      )
   } else {
      paste(
         "Beispiel-/synthetische Daten aus dem Repository, keine Kalibrierung",
         "auf Realbestaenden; Ranking, Themenbelege und Empfehlung sind nur",
         "illustrativ und aendern keinen Default."
      )
   }
   horizon_note <- if (cal$horizons < 2L) {
      paste0(
         "Ein-Jahres-Horizont; Sterblichkeits-, Generationstafel- und ",
         "Renten-Nachlauf-Wirkungen sind langfristig und mit einem kurzen ",
         "Horizont nur eingeschraenkt diagnostizierbar."
      )
   } else {
      paste0(
         "Mehrjahres-Horizont ", cal$horizons, " Jahre ab ",
         cal$backtest_year, "; laengere Nachlauf- und Rentenhorizonte ",
         "brauchen entsprechende Ist-Daten des Realbestands."
      )
   }
   limitations <- c(limitation, horizon_note)

   metadata <- list(
      data_origin = data_origin,
      portfolio_label = portfolio_label,
      valuation_year = cal$valuation_year,
      backtest_year = cal$backtest_year,
      backtest_years = cal$backtest_years,
      horizons = cal$horizons,
      n = cal$n,
      seed = cal$seed,
      seed_range = cal$seed_range,
      levels = cal$levels,
      views = cal$views,
      groups = cal$groups,
      include_baseline = include_baseline,
      n_scenarios = length(cal$overrides),
      calibration_status = calibration_status,
      default_changed = FALSE,
      note = paste(
         "M5-Kalibrierungs-/Diagnosebericht; Empfehlung ist eine",
         "Entscheidungsvorlage an den Owner, keine Default-Aenderung.",
         "Ranking-Score = coverage_error + pit_error (illustrativ)."
      )
   )

   list(
      coverage = cov,
      coverage_detail = cal$coverage_detail,
      ultimate = cal$ultimate,
      ultimate_summary = cal$ultimate_summary,
      ranking = ranking,
      ranking_by_view = ranking_by_view,
      recommended_scenario = ranking$scenario[1L],
      topic_evidence = topic_evidence,
      recommendation = recommendation,
      decision_template = decision_template,
      limitations = limitations,
      metadata = metadata,
      calibration = cal,
      data_origin = data_origin,
      portfolio_label = portfolio_label,
      valuation_year = cal$valuation_year,
      backtest_year = cal$backtest_year,
      backtest_years = cal$backtest_years,
      horizons = cal$horizons,
      n = cal$n,
      seed = cal$seed,
      seed_range = cal$seed_range,
      overrides = cal$overrides,
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                             units = "secs"))
   )
}

# --- Zeitreihe ueber Bewertungsstichtage und Versionssaetze -------------------
# sicr_tail_scenario_timeseries() fuehrt eine benannte Liste von Versionssaetzen
# (je Eintrag Bewertungsjahr, optionale Basis-/Konfigurationsueberschreibungen,
# Paketversions-Label und optional eigene Szenarien) durch
# sicr_tail_scenario_calibration() und tabelliert die Ergebnisse samt
# Abweichungen und Drift-Hinweis gegenueber dem vorherigen Eintrag der Liste.
# Die Reihenfolge der specs bestimmt die Driftrichtung; derselbe Seed koppelt
# die Realisationen ueber die Stichtage. Defaults und Baseline bleiben
# paperkonform; der Drift-Hinweis ist eine Schwellenmarkierung, keine
# Signifikanzaussage.

.m5_timeseries_specs <- function(specs, base) {
   if (!is.list(specs) || length(specs) < 1L) {
      stop("specs muss eine nicht-leere Liste von Versionssaetzen sein.",
           call. = FALSE)
   }
   nm <- names(specs)
   if (is.null(nm)) nm <- rep("", length(specs))
   for (i in seq_along(specs)) {
      s <- specs[[i]]
      if (!is.list(s)) {
         stop("Eintrag ", i, " in specs muss eine Liste sein.", call. = FALSE)
      }
      if (!nzchar(nm[i])) {
         if (!is.null(s$label)) {
            if (!is.character(s$label) || length(s$label) != 1L ||
                !nzchar(s$label)) {
               stop("label in specs muss eine nicht-leere Zeichenkette sein.",
                    call. = FALSE)
            }
            nm[i] <- s$label
         } else {
            stop("specs muss benannt sein oder je Eintrag label enthalten.",
                 call. = FALSE)
         }
      }
   }
   if (anyDuplicated(nm)) {
      stop("Namen der Versionssaetze in specs muessen eindeutig sein.",
           call. = FALSE)
   }
   installiert <- as.character(utils::packageVersion("sicr"))
   erlaubt <- c("valuation_year", "base", "base_overrides",
                "package_version", "scenarios", "label")
   out <- vector("list", length(specs))
   for (i in seq_along(specs)) {
      s <- specs[[i]]
      unbekannt <- setdiff(names(s), erlaubt)
      if (length(unbekannt)) {
         stop("Unbekannte Angabe in specs['", nm[i], "']: ",
              paste(unbekannt, collapse = ", "), call. = FALSE)
      }
      if (is.null(s$valuation_year)) {
         stop("valuation_year fehlt in specs['", nm[i], "'].", call. = FALSE)
      }
      vy <- .m2_int_scalar(s$valuation_year,
                           paste0("valuation_year in specs['", nm[i], "']"))
      b <- base
      if ("base" %in% names(s)) {
         if (!is.list(s[["base"]])) {
            stop("base in specs['", nm[i], "'] muss eine Liste sein.",
                 call. = FALSE)
         }
         b <- s[["base"]]
      }
      if (!is.null(s[["base_overrides"]])) {
         b <- .m2_merge_config(b, s[["base_overrides"]])
      }
      pv <- s$package_version
      if (is.null(pv)) pv <- installiert
      if (!is.character(pv) || length(pv) != 1L || !nzchar(pv)) {
         stop("package_version in specs['", nm[i],
              "'] muss eine nicht-leere Zeichenkette sein.", call. = FALSE)
      }
      sc <- if ("scenarios" %in% names(s)) s$scenarios else NULL
      out[[i]] <- list(label = nm[i], valuation_year = vy, base = b,
                       package_version = pv, scenarios = sc)
   }
   list(specs = out, installed = installiert)
}

.m5_drift_coverage <- function(cov, specs, tolerance) {
   cov_cols <- grep("^coverage_", names(cov), value = TRUE)
   metric_cols <- c(cov_cols, "pit_mean", "crps_mean")
   for (m in metric_cols) cov[[paste0("drift_", m)]] <- NA_real_
   cov$drift_crps_rel <- NA_real_
   cov$prev_version_set <- NA_character_
   cov$drift_hint <- NA
   cov$drift_detail <- NA_character_
   if (length(specs) < 2L) return(cov)
   for (i in 2:length(specs)) {
      vor <- specs[[i - 1L]]$label
      jetzt <- specs[[i]]$label
      idx_cur <- which(cov$version_set == jetzt)
      idx_prev <- which(cov$version_set == vor)
      for (k in idx_cur) {
         p <- idx_prev[cov$scenario[idx_prev] == cov$scenario[k] &
                          cov$view[idx_prev] == cov$view[k]]
         if (length(p) != 1L) next
         p <- p[1L]
         cov$prev_version_set[k] <- vor
         details <- character(0)
         for (m in metric_cols) {
            a <- cov[[m]][k]
            b <- cov[[m]][p]
            d <- if (is.finite(a) && is.finite(b)) a - b else NA_real_
            cov[[paste0("drift_", m)]][k] <- d
            if (!is.finite(d)) next
            if (m == "crps_mean") {
               rel <- if (abs(b) > .Machine$double.eps) {
                  d / abs(b)
               } else {
                  NA_real_
               }
               cov$drift_crps_rel[k] <- rel
               flag <- if (is.finite(rel)) {
                  abs(rel) > tolerance
               } else {
                  abs(d) > tolerance
               }
               if (flag) {
                  details <- c(
                     details,
                     if (is.finite(rel)) {
                        sprintf("crps_mean %+.1f%%", 100 * rel)
                     } else {
                        sprintf("crps_mean %+.1f", d)
                     }
                  )
               }
            } else if (abs(d) > tolerance) {
               details <- c(details, sprintf("%s %+.3f", m, d))
            }
         }
         cov$drift_hint[k] <- length(details) > 0L
         cov$drift_detail[k] <- paste(details, collapse = "; ")
      }
   }
   cov
}

.m5_drift_ultimate <- function(ult, specs, tolerance) {
   if (is.null(ult) || !nrow(ult)) return(ult)
   for (m in c("metric", "benchmark_diff", "own_history_diff")) {
      ult[[paste0("drift_", m)]] <- NA_real_
   }
   ult$prev_version_set <- NA_character_
   ult$drift_hint <- NA
   ult$drift_detail <- NA_character_
   if (length(specs) < 2L) return(ult)
   for (i in 2:length(specs)) {
      vor <- specs[[i - 1L]]$label
      jetzt <- specs[[i]]$label
      idx_cur <- which(ult$version_set == jetzt)
      idx_prev <- which(ult$version_set == vor)
      for (k in idx_cur) {
         p <- idx_prev[ult$portfolio[idx_prev] == ult$portfolio[k]]
         if (length(p) != 1L) next
         p <- p[1L]
         ult$prev_version_set[k] <- vor
         for (m in c("metric", "benchmark_diff", "own_history_diff")) {
            a <- ult[[m]][k]
            b <- ult[[m]][p]
            ult[[paste0("drift_", m)]][k] <-
               if (is.finite(a) && is.finite(b)) a - b else NA_real_
         }
         d <- ult$drift_metric[k]
         if (is.finite(d)) {
            details <- if (abs(d) > tolerance) {
               sprintf("metric %+.3f", d)
            } else {
               character(0)
            }
            ult$drift_hint[k] <- length(details) > 0L
            ult$drift_detail[k] <- paste(details, collapse = "; ")
         }
      }
   }
   ult
}

sicr_tail_scenario_timeseries <- function(base,
                                          specs,
                                          scenarios = NULL,
                                          n = 10L,
                                          seed = 12345L,
                                          levels = c(0.5, 0.9, 0.95),
                                          views = c("claims", "annuities",
                                                    "gross", "rv"),
                                          groups = c("reserve_class",
                                                     "origin_year",
                                                     "dev_year"),
                                          paid = NULL,
                                          reserved = NULL,
                                          benchmarks = NULL,
                                          include_baseline = TRUE,
                                          drift_tolerance = 0.05,
                                          progress = FALSE,
                                          cache = NULL,
                                          context = NULL) {
   if (!is.list(base)) stop("base muss eine benannte Liste sein.",
                            call. = FALSE)
   n <- .m2_int_scalar(n, "n", min = 1L)
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
       !is.finite(seed)) {
      stop("seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   seed <- as.integer(seed)
   drift_tolerance <- .m2_num_scalar(drift_tolerance, "drift_tolerance")
   if (drift_tolerance <= 0) {
      stop("drift_tolerance muss positiv sein.", call. = FALSE)
   }
   if (!is.logical(progress) || length(progress) != 1L || is.na(progress)) {
      stop("progress muss TRUE oder FALSE sein.", call. = FALSE)
   }
   parsed <- .m5_timeseries_specs(specs, base)
   specs_i <- parsed$specs
   if (is.null(cache)) cache <- sicr_case_cache_new()
   else .m2_case_cache_check(cache)
   if (is.null(context)) context <- .sicr_setup_context_new()
   else if (!is.environment(context)) {
      stop("context muss NULL oder ein Setup-Kontext sein.", call. = FALSE)
   }
   had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   old_seed <- if (had_seed) {
      get(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   } else {
      NULL
   }
   on.exit({
      if (had_seed) {
         assign(".Random.seed", old_seed, envir = .GlobalEnv)
      } else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
         rm(".Random.seed", envir = .GlobalEnv)
      }
   }, add = TRUE)

   start_time <- Sys.time()
   cov_list <- list()
   ult_list <- list()
   detail <- list()
   runs <- vector("list", length(specs_i))
   meta <- c("version_set", "package_version", "valuation_year",
             "backtest_year")
   for (i in seq_along(specs_i)) {
      sp <- specs_i[[i]]
      sc <- if (!is.null(sp$scenarios)) sp$scenarios else scenarios
      cal <- sicr_tail_scenario_calibration(
         sp[["base"]], scenarios = sc, n = n, seed = seed,
         valuation_year = sp$valuation_year, levels = levels,
         views = views, groups = groups, paid = paid, reserved = reserved,
         benchmarks = benchmarks, include_baseline = include_baseline,
         progress = progress, cache = cache, context = context
      )
      cov <- cal$coverage
      cov$version_set <- rep(sp$label, nrow(cov))
      cov$package_version <- rep(sp$package_version, nrow(cov))
      cov$valuation_year <- rep(cal$valuation_year, nrow(cov))
      cov$backtest_year <- rep(cal$backtest_year, nrow(cov))
      cov <- cov[, c(meta, setdiff(names(cov), meta)), drop = FALSE]
      cov_list[[i]] <- cov
      detail[[sp$label]] <- cal$coverage_detail
      # Das Ultimate-Backtesting nutzt die gemeinsam uebergebenen Dreiecke
      # paid/reserved (unabhaengig von per-spec base/base_overrides). Fehlt
      # die passende Szenario-/Sicht- oder Portfoliozeile im vorherigen
      # Eintrag, bleibt der Drift-Vergleich NA.
      if (!is.null(cal$ultimate)) {
         ser <- cal$ultimate$series
         treffer <- ser[ser$valuation_year == sp$valuation_year, ,
                        drop = FALSE]
         if (!nrow(treffer)) {
            for (pf in unique(ser$portfolio)) {
               neu <- ser[1L, , drop = FALSE]
               neu[1L, ] <- NA
               neu$portfolio <- pf
               treffer <- rbind(treffer, neu)
            }
         }
         treffer$version_set <- rep(sp$label, nrow(treffer))
         treffer$package_version <- rep(sp$package_version, nrow(treffer))
         treffer$valuation_year <- rep(sp$valuation_year, nrow(treffer))
         treffer$backtest_year <- rep(sp$valuation_year + 1L, nrow(treffer))
         treffer <- treffer[, c(meta, setdiff(names(treffer), meta)),
                            drop = FALSE]
         ult_list[[i]] <- treffer
      }
      runs[[i]] <- data.frame(
         version_set = sp$label,
         package_version = sp$package_version,
         valuation_year = cal$valuation_year,
         backtest_year = cal$backtest_year,
         n = cal$n,
         seed_start = cal$seed_range[1L],
         seed_end = cal$seed_range[2L],
         n_scenarios = length(cal$overrides),
         elapsed_seconds = cal$elapsed_seconds,
         stringsAsFactors = FALSE
      )
   }
   coverage <- do.call(rbind, cov_list)
   rownames(coverage) <- NULL
   coverage <- .m5_drift_coverage(coverage, specs_i, drift_tolerance)
   ultimate <- if (length(ult_list)) do.call(rbind, ult_list) else NULL
   if (!is.null(ultimate)) {
      rownames(ultimate) <- NULL
      ultimate <- .m5_drift_ultimate(ultimate, specs_i, drift_tolerance)
   }
   run_df <- do.call(rbind, runs)
   rownames(run_df) <- NULL

   attr(coverage, "drift_tolerance") <- drift_tolerance
   attr(coverage, "n") <- as.integer(n)
   attr(coverage, "seed_range") <- c(seed, seed + n - 1L)
   attr(coverage, "levels") <- as.numeric(levels)
   attr(coverage, "views") <- views
   attr(coverage, "package_version") <- parsed$installed
   attr(coverage, "note") <- paste(
      "Zeitreihe ueber Bewertungsstichtage und Versionssaetze; Drift jeweils",
      "gegen den vorherigen specs-Eintrag (Abdeckung/PIT absolut, CRPS relativ",
      "oberhalb von drift_tolerance; Ultimate-Kennzahl absolut).",
      "Keine Signifikanzaussage und keine Default-Aenderung."
   )
   list(
      coverage = coverage,
      coverage_detail = detail,
      ultimate = ultimate,
      runs = run_df,
      specs = lapply(specs_i, function(x) {
         list(label = x$label, valuation_year = x$valuation_year,
              package_version = x$package_version,
              has_scenarios = !is.null(x$scenarios))
      }),
      n = as.integer(n),
      seed = seed,
      seed_range = c(seed, seed + n - 1L),
      levels = as.numeric(levels),
      views = views,
      groups = groups,
      drift_tolerance = drift_tolerance,
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                             units = "secs"))
   )
}
