# Empfehlung M1 (zweiter Schritt): aeussere Bootstrap- und Szenariokomponente.
#
# bootstrap_claims() zieht historische Schaeden als Einheiten mit Zuruecklegen
# (inklusive der ueber Claim_id verknuepften Renten in pool_of_annuities und
# active_annuities) und vergibt neue eindeutige Claim_ids. Mit
# unit = "calendar_year" werden stattdessen ganze Anfalljahreskohorten
# (Origin_year, das Kalenderjahr des Schadens) gezogen; die vollstaendige
# Schadenhistorie und die verknuepften Renten bleiben dabei zusammen.
# Eine Gruppierung nach der Spalte Calendar_year wuerde Schaeden ueber
# mehrere Jahre zerschneiden; Origin_year ordnet jeden Schaden eindeutig
# genau einer Kalenderjahr-Kohorte zu.
# sicr_bootstrap() baut je Bootstrap-Replikation Pools, Liste der bekannten
# Schaeden und Historie ueber sicr_scenario_build() neu; die IBNR-Erwartung
# schaetzen prepare_ibnr()/sicr() dabei ebenfalls neu. Die Prozessrealisationen
# laufen mit festen, ueber Replikationen gekoppelten Seeds.
# sicr_uncertainty_report() weist die drei Unsicherheitsquellen getrennt
# aus: Prozessverteilung bei festen Pools/Parametern, Parameter-Bootstrap ueber
# historische Schaeden und Szenario-Ensemble ueber G, M, T, Reserveklassen,
# Indexierung und Historienfenster. Die Komponenten werden nicht stillschweigend
# zu einer Gesamtzahl addiert.

if (!exists("sicr_realisations", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M1.R"))
}
if (!exists("sicr_scenario_build", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M2.R"))
}

.m1b_int_scalar <- function(x, name, min = NULL) {
   if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x) ||
       x != floor(x)) {
      stop(name, " muss eine ganze Zahl sein.", call. = FALSE)
   }
   if (!is.null(min) && x < min) {
      stop(name, " muss mindestens ", min, " sein.", call. = FALSE)
   }
   as.integer(x)
}

.m1b_seed <- function(seed) {
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
       !is.finite(seed)) {
      stop("seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   as.integer(seed)
}

.m1b_unit <- function(unit) {
   if (!is.character(unit) || length(unit) != 1L || is.na(unit) ||
       !(unit %in% c("claim", "calendar_year"))) {
      stop("unit muss 'claim' oder 'calendar_year' sein.", call. = FALSE)
   }
   unit
}

.m1b_risk_summary <- function(x, level) {
   n <- length(x)
   q <- as.numeric(stats::quantile(x, probs = c(0.5, level), names = FALSE,
                                   type = 7))
   tail_wert <- x[x >= q[2L]]
   c(mean = mean(x),
     sd = if (n > 1L) stats::sd(x) else NA_real_,
     median = q[1L],
     var = q[2L],
     tvar = if (length(tail_wert)) mean(tail_wert) else q[2L])
}

bootstrap_claims <- function(claims_data,
                             pool_of_annuities = NULL,
                             active_annuities = NULL,
                             seed = 12345L,
                             unit = "claim") {
   if (!is.data.frame(claims_data)) {
      stop("claims_data muss ein data.frame sein.", call. = FALSE)
   }
   required <- c("Claim_id", "Origin_year", "Calendar_year",
                 "Cl_payment_cal", "Cl_reserve", "An_payment_cal",
                 "An_reserve")
   fehlt <- setdiff(required, names(claims_data))
   if (length(fehlt)) {
      stop("claims_data fehlt: ", paste(fehlt, collapse = ", "),
           call. = FALSE)
   }
   if (NROW(claims_data) < 1L) {
      stop("claims_data darf nicht leer sein.", call. = FALSE)
   }
   ids <- as.character(claims_data$Claim_id)
   if (anyNA(ids) || any(!nzchar(ids))) {
      stop("claims_data$Claim_id muss nichtleer und ohne NA sein.",
           call. = FALSE)
   }
   unit <- .m1b_unit(unit)

   pruefe_aux <- function(df, name) {
      if (is.null(df)) return(NULL)
      if (!is.data.frame(df)) {
         stop(name, " muss NULL oder ein data.frame sein.", call. = FALSE)
      }
      if (!("Claim_id" %in% names(df))) {
         stop(name, " muss die Spalte Claim_id enthalten.", call. = FALSE)
      }
      df
   }
   pool_of_annuities <- pruefe_aux(pool_of_annuities, "pool_of_annuities")
   active_annuities <- pruefe_aux(active_annuities, "active_annuities")
   seed <- .m1b_seed(seed)

   unique_ids <- unique(ids)
   if (unit == "calendar_year") {
      if (!is.numeric(claims_data$Origin_year) ||
          anyNA(claims_data$Origin_year) ||
          any(claims_data$Origin_year != floor(claims_data$Origin_year))) {
         stop(paste(
            "claims_data$Origin_year muss fuer unit = 'calendar_year'",
            "ganzzahlig und ohne NA sein."
         ), call. = FALSE)
      }
      origin_per_id <- split(as.integer(claims_data$Origin_year), ids)
      if (any(vapply(origin_per_id, function(z) length(unique(z)) != 1L,
                     logical(1L)))) {
         stop(paste(
            "unit = 'calendar_year' braucht genau ein Origin_year je Claim_id."
         ), call. = FALSE)
      }
      claim_origin <- vapply(unique_ids, function(id) {
         origin_per_id[[id]][1L]
      }, integer(1L))
      unit_values <- sort(unique(claim_origin))
      claims_by_unit <- lapply(unit_values, function(y) {
         unique_ids[claim_origin == y]
      })
   } else {
      unit_values <- unique_ids
      claims_by_unit <- lapply(unique_ids, function(id) id)
   }
   n_units <- length(unit_values)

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

   set.seed(seed)
   drawn_pos <- sample.int(n_units, n_units, replace = TRUE)
   drawn_units <- unit_values[drawn_pos]
   if (unit == "claim") {
      n_per_draw <- rep(1L, n_units)
      source_claim_occ <- drawn_units
      draw_of_occ <- seq_len(n_units)
      source_unit_occ <- drawn_units
   } else {
      unit_claims <- claims_by_unit[drawn_pos]
      n_per_draw <- lengths(unit_claims)
      source_claim_occ <- unlist(unit_claims, use.names = FALSE)
      draw_of_occ <- rep(seq_len(n_units), times = n_per_draw)
      source_unit_occ <- rep(drawn_units, times = n_per_draw)
   }
   n_claim_draws <- length(source_claim_occ)
   new_ids <- paste0("BOOT_", seq_len(n_claim_draws), "_",
                     source_claim_occ)

   rows_by_claim <- split(seq_len(nrow(claims_data)), ids)
   idx_draw <- rows_by_claim[source_claim_occ]
   out_claims <- claims_data[unlist(idx_draw, use.names = FALSE), ,
                             drop = FALSE]
   out_claims$Claim_id <- rep(new_ids, lengths(idx_draw))
   rownames(out_claims) <- NULL

   remap_aux <- function(df) {
      if (is.null(df)) return(NULL)
      aux_ids <- as.character(df$Claim_id)
      rows <- split(seq_len(nrow(df)), aux_ids)
      idx <- lapply(source_claim_occ, function(id) {
         v <- rows[[id]]
         if (is.null(v)) integer(0) else v
      })
      out <- df[unlist(idx, use.names = FALSE), , drop = FALSE]
      out$Claim_id <- rep(new_ids, lengths(idx))
      rownames(out) <- NULL
      out
   }

   list(
      claims_data = out_claims,
      pool_of_annuities = remap_aux(pool_of_annuities),
      active_annuities = remap_aux(active_annuities),
      claim_ids = data.frame(
         draw = as.integer(draw_of_occ),
         source_unit = source_unit_occ,
         source_claim_id = source_claim_occ,
         claim_id = new_ids,
         stringsAsFactors = FALSE
      ),
      units = data.frame(
         draw = seq_len(n_units),
         source_unit = drawn_units,
         n_claims = as.integer(n_per_draw),
         stringsAsFactors = FALSE
      ),
      unit = unit,
      seed = seed,
      n_units = as.integer(n_units),
      n_claims = as.integer(n_claim_draws),
      n_distinct_source_claims = as.integer(length(unique(source_claim_occ))),
      n_distinct_source_units = as.integer(length(unique(drawn_units)))
   )
}

.m1b_bootstrap_config <- function(base, seed, unit = "claim") {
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
   case <- sicr_scenario_build(config)
   list(config = config, case = case, bootstrap = boot)
}

.m1b_parameter_summary <- function(replicates) {
   metrics <- c("n_distinct_source_claims", "n_known_claims", "n_ibnr_claims",
                "n_pretail_rows", "n_tail_rows", "n_annuity_pool_rows",
                "gross_mean", "gross_var", "gross_tvar",
                "ceded_mean", "ceded_var", "ceded_tvar",
                "net_mean", "net_var", "net_tvar")
   metrics <- metrics[metrics %in% names(replicates)]
   out <- do.call(rbind, lapply(metrics, function(m) {
      v <- as.numeric(replicates[[m]])
      q <- as.numeric(stats::quantile(v, probs = c(0.05, 0.5, 0.95),
                                      names = FALSE, type = 7))
      data.frame(
         component = "parameter_bootstrap",
         metric = m,
         min = min(v),
         q05 = q[1L],
         median = q[2L],
         mean = mean(v),
         q95 = q[3L],
         max = max(v),
         sd = if (length(v) > 1L) stats::sd(v) else NA_real_,
         stringsAsFactors = FALSE
      )
   }))
   rownames(out) <- NULL
   out
}

sicr_bootstrap <- function(base,
                           n_boot = 10L,
                           n = 10L,
                           seed = 12345L,
                           process_seed = seed,
                           level = 0.95,
                           progress = FALSE,
                           unit = "claim") {
   if (!is.list(base)) {
      stop("base muss eine benannte Liste sein.", call. = FALSE)
   }
   n_boot <- .m1b_int_scalar(n_boot, "n_boot", min = 1L)
   n <- .m1b_int_scalar(n, "n", min = 1L)
   seed <- .m1b_seed(seed)
   process_seed <- .m1b_seed(process_seed)
   unit <- .m1b_unit(unit)
   if (!is.numeric(level) || length(level) != 1L || is.na(level) ||
       !is.finite(level) || level <= 0 || level >= 1) {
      stop("level muss im Bereich (0, 1) liegen.", call. = FALSE)
   }
   if (!is.logical(progress) || length(progress) != 1L || is.na(progress)) {
      stop("progress muss TRUE oder FALSE sein.", call. = FALSE)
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

   start_time <- Sys.time()
   rep_rows <- vector("list", n_boot)
   realisations <- vector("list", n_boot)
   for (b in seq_len(n_boot)) {
      if (progress) {
         cat(sprintf("\r%d of %d (%d%%)", b, n_boot,
                     as.integer(100 * b / n_boot)))
         utils::flush.console()
      }
      draw_seed <- seed + b - 1L
      built <- .m1b_bootstrap_config(base, draw_seed, unit = unit)
      cfg <- built$config
      case <- built$case
      boot <- built$bootstrap

      r <- sicr_realisations(
         n = n,
         large_claims_list = case$large_claims_list,
         first_orig_year = cfg$first_orig_year,
         last_orig_year = cfg$last_orig_year,
         pools = case$pools,
         indices = case$indices,
         history = case$history,
         exposure = cfg$exposure,
         years_for_ibnr_pools = cfg$years_for_ibnr_pools,
         active_annuities = cfg$active_annuities,
         age_shift = cfg$age_shift,
         mortality = cfg$mortality,
         reinsurance = cfg$reinsurance,
         seed = process_seed,
         progress = FALSE
      )
      ibnr_list <- sicr::prepare_ibnr(
         large_claims_list = case$large_claims_list,
         first_orig_year = cfg$first_orig_year,
         last_orig_year = cfg$last_orig_year,
         exposure = cfg$exposure,
         years_for_ibnr_pools = cfg$years_for_ibnr_pools
      )[[1L]]

      gross_s <- .m1b_risk_summary(r$totals$gross, level)
      ceded_s <- .m1b_risk_summary(r$totals$ceded, level)
      net_s <- .m1b_risk_summary(r$totals$net, level)
      rep_rows[[b]] <- data.frame(
         replicate = as.integer(b),
         draw_seed = as.integer(draw_seed),
         n_distinct_source_claims = boot$n_distinct_source_claims,
         n_known_claims = NROW(case$large_claims_list),
         n_ibnr_claims = NROW(ibnr_list),
         n_pretail_rows = sum(vapply(case$pools[[1L]], function(cl) {
            sum(vapply(cl, NROW, integer(1)))
         }, integer(1))),
         n_tail_rows = sum(vapply(case$pools[[2L]], NROW, integer(1))),
         n_annuity_pool_rows = NROW(case$pools[[3L]]),
         gross_mean = gross_s[["mean"]],
         gross_sd = gross_s[["sd"]],
         gross_median = gross_s[["median"]],
         gross_var = gross_s[["var"]],
         gross_tvar = gross_s[["tvar"]],
         ceded_mean = ceded_s[["mean"]],
         ceded_var = ceded_s[["var"]],
         ceded_tvar = ceded_s[["tvar"]],
         net_mean = net_s[["mean"]],
         net_sd = net_s[["sd"]],
         net_median = net_s[["median"]],
         net_var = net_s[["var"]],
         net_tvar = net_s[["tvar"]],
         stringsAsFactors = FALSE
      )
      rt <- r$totals
      rt$replicate <- as.integer(b)
      rt$draw_seed <- as.integer(draw_seed)
      rt$realisation <- seq_len(n)
      realisations[[b]] <- rt[, c("replicate", "draw_seed", "realisation",
                                  "gross", "ceded", "net", "ceded_xl",
                                  "ceded_quota")]
   }
   if (progress) cat("\n")

   replicates <- do.call(rbind, rep_rows)
   rownames(replicates) <- NULL
   realisations <- do.call(rbind, realisations)
   rownames(realisations) <- NULL
   list(
      replicates = replicates,
      realisations = realisations,
      parameter_summary = .m1b_parameter_summary(replicates),
      n_boot = n_boot,
      n = n,
      seed = seed,
      process_seed = process_seed,
      draw_seed_range = c(seed, seed + n_boot - 1L),
      process_seed_range = c(process_seed, process_seed + n - 1L),
      level = level,
      unit = unit,
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                             units = "secs"))
   )
}

sicr_uncertainty_report <- function(base,
                                    n = 10L,
                                    n_boot = 10L,
                                    n_scenario = n,
                                    seed = 12345L,
                                    process_seed = seed,
                                    scenario_seed = seed,
                                    level = 0.95,
                                    probs = c(0.5, 0.9, 0.95, 0.99, 0.995),
                                    scenarios = NULL,
                                    n_boot_mc = 200L,
                                    progress = FALSE,
                                    unit = "claim",
                                    cache = NULL) {
   if (!is.list(base)) {
      stop("base muss eine benannte Liste sein.", call. = FALSE)
   }
   n <- .m1b_int_scalar(n, "n", min = 1L)
   n_boot <- .m1b_int_scalar(n_boot, "n_boot", min = 1L)
   n_scenario <- .m1b_int_scalar(n_scenario, "n_scenario", min = 1L)
   seed <- .m1b_seed(seed)
   process_seed <- .m1b_seed(process_seed)
   scenario_seed <- .m1b_seed(scenario_seed)
   unit <- .m1b_unit(unit)
   if (!is.numeric(level) || length(level) != 1L || is.na(level) ||
       !is.finite(level) || level <= 0 || level >= 1) {
      stop("level muss im Bereich (0, 1) liegen.", call. = FALSE)
   }
   if (!is.logical(progress) || length(progress) != 1L || is.na(progress)) {
      stop("progress muss TRUE oder FALSE sein.", call. = FALSE)
   }
   if (is.null(cache)) cache <- sicr_case_cache_new()
   else .m2_case_cache_check(cache)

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
   t0 <- Sys.time()
   case <- sicr_scenario_build(base, cache = cache)
   r_process <- sicr_realisations(
      n = n,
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
      seed = process_seed,
      progress = FALSE
   )
   process_tab <- sicr_risk_report(
      r_process,
      views = c("gross", "ceded", "net"),
      probs = probs,
      n_boot = n_boot_mc,
      seed = seed
   )
   process_tab$component <- "process_fixed_parameters"
   process_tab <- process_tab[, c("component", "view", "measure", "level",
                                  "value", "mc_se")]
   process_seconds <- as.numeric(difftime(Sys.time(), t0, units = "secs"))

   t0 <- Sys.time()
   boot <- sicr_bootstrap(base, n_boot = n_boot, n = n, seed = seed,
                          process_seed = process_seed, level = level,
                          progress = progress, unit = unit)
   bootstrap_seconds <- as.numeric(difftime(Sys.time(), t0, units = "secs"))

   t0 <- Sys.time()
   if (is.null(scenarios)) scenarios <- sicr_scenario_grid(base)
   scen <- sicr_scenarios(base, scenarios, n = n_scenario, seed = scenario_seed,
                          include_baseline = TRUE, level = level,
                          progress = progress, cache = cache)
   tornado <- sicr_tornado(scen, metric = "gross_mean")
   scenario_seconds <- as.numeric(difftime(Sys.time(), t0, units = "secs"))

   list(
      process = process_tab,
      process_realisations = r_process$totals,
      parameter_bootstrap = boot$replicates,
      parameter_summary = boot$parameter_summary,
      parameter_realisations = boot$realisations,
      scenario_ensemble = scen,
      scenario_tornado = tornado,
      metadata = list(
         n = n,
         n_boot = n_boot,
         n_scenario = n_scenario,
         seed = seed,
         process_seed = process_seed,
         scenario_seed = scenario_seed,
         level = level,
         probs = probs,
         unit = unit,
         components_separate = TRUE,
         note = paste(
            "process, parameter_bootstrap und scenario_ensemble werden",
            "getrennt ausgewiesen und nicht zu einer Gesamtzahl addiert."
         )
      ),
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                             units = "secs")),
      elapsed_components = c(process = process_seconds,
                             parameter_bootstrap = bootstrap_seconds,
                             scenario_ensemble = scenario_seconds)
   )
}
