# Empfehlung M6: Spaetgrossschadenzahlen stochastisch modellieren.
#
# ibnr_count_model() legt eine Zaehlschicht um das additive Erwartungsmodell
# aus sicr 1.1.1 (get_additive_ibnr_model(), get_expected_ibnr_numbers()).
# Die erwartete Matrix bleibt der Mittelwertparameter; die deterministische
# Fassung (round_expected_ibnr_numbers()) bleibt als Vergleichsfall erhalten.
# Die Ueberdispersion wird an den historischen Zellen je Anfall- und
# Abwicklungsjahr ueber die Pearson-Statistik geprueft; optional lassen sich
# aufeinanderfolgende positive Anfalljahrszellen je Abwicklungsjahr buendeln (cell_pooling =
# "origin_cohort") und alpha per Momenten- oder Maximum-Likelihood-Schaetzer
# bestimmen (alpha_method). Bei signifikanter Ueberdispersion wird eine
# Negativ-Binomial-Verteilung (NB2) gewaehlt, sonst Poisson. Beide haben den
# Exposure-Offset bereits in der erwarteten Matrix. Als nichtparametrische
# Alternative zieht method = "bootstrap" je Realisation und Abwicklungsjahr
# historische Anfalljahrszellen mit Zuruecklegen (Gewicht = Expected =
# Exposure * Faktor) und multipliziert die Zielerwartung mit dem beobachteten
# Verhaeltnis O/E der gezogenen Zelle; das Expected-gewichtete mittlere
# Verhaeltnis ist sum(O)/sum(E) (in den Beispieldaten 1), der Mittelwert bleibt
# also nahe der Erwartungsmatrix. Das Ergebnis wird stochastisch gerundet.
# draw_ibnr_counts() zieht Anzahlen je Realisation,
# sicr_count_layer_run() speist die gezogenen Anzahlen in unveraendertem
# sicr() ueber eine lokale Kind-Umgebung ein (ohne Paket-Namespace oder
# sicr()-Quelltext zu aendern); die Hoehen werden wie bisher aus den
# IBNR-Pools gesampelt. Ohne ausreichende Historienzellen schrumpft "auto"
# auf die deterministische Anzahl; "bootstrap" ist eine explizite Option.

if (!exists("sicr_scenario_build", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M2.R"))
}
if (!exists("distribution_coverage", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "M3.R"))
}
if (!exists("sicr_batch", mode = "function")) {
   source(file.path(Sys.getenv("AKTUAR_ROOT", "."), "methode", "Simulation.R"))
}

.m6_int_scalar <- function(x, name, min = NULL) {
   if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x) ||
       x != floor(x)) {
      stop(name, " muss eine ganze Zahl sein.", call. = FALSE)
   }
   if (!is.null(min) && x < min) {
      stop(name, " muss mindestens ", min, " sein.", call. = FALSE)
   }
   as.integer(x)
}

.m6_num_scalar <- function(x, name) {
   if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x)) {
      stop(name, " muss eine endliche Zahl sein.", call. = FALSE)
   }
   as.numeric(x)
}

.m6_exposure <- function(exposure, first_orig_year, last_orig_year) {
   orig_years <- seq.int(first_orig_year, last_orig_year)
   if (is.null(exposure)) {
      return(data.frame(Origin_year = orig_years,
                        Exposure = rep(1, length(orig_years))))
   }
   if (!is.data.frame(exposure)) {
      stop("exposure muss NULL oder ein data.frame sein.", call. = FALSE)
   }
   fehlt <- setdiff(c("Origin_year", "Exposure"), names(exposure))
   if (length(fehlt)) {
      stop("exposure fehlt: ", paste(fehlt, collapse = ", "), call. = FALSE)
   }
   if (anyDuplicated(exposure$Origin_year)) {
      stop("exposure enthaelt doppelte Origin_year.", call. = FALSE)
   }
   if (!all(orig_years %in% exposure$Origin_year)) {
      stop("exposure muss eine Zeile je Anfalljahr enthalten.", call. = FALSE)
   }
   werte <- as.numeric(exposure$Exposure[
      match(orig_years, exposure$Origin_year)
   ])
   if (anyNA(werte) || any(!is.finite(werte)) || any(werte < 0)) {
      stop("exposure$Exposure muss endlich und nichtnegativ sein.",
           call. = FALSE)
   }
   data.frame(Origin_year = as.integer(orig_years), Exposure = werte)
}

.m6_nb2_loglik <- function(alpha, y, mu) {
   if (alpha <= 0) {
      return(sum(stats::dpois(y, lambda = mu, log = TRUE)))
   }
   sum(stats::dnbinom(y, size = 1 / alpha, mu = mu, log = TRUE))
}

.m6_alpha_mle <- function(y, mu) {
   ll0 <- if (length(y)) {
      sum(stats::dpois(y, lambda = mu, log = TRUE))
   } else {
      0
   }
   if (!length(y) || all(y == 0)) {
      return(list(alpha_raw = 0, loglik_poisson = ll0, loglik_mle = ll0))
   }
   untere <- log(1e-10)
   obere <- log(1e4)
   objektiv <- function(log_alpha) {
      ll <- .m6_nb2_loglik(exp(log_alpha), y, mu)
      if (!is.finite(ll)) return(1e100)
      -ll
   }
   opt <- stats::optimize(objektiv, interval = c(untere, obere),
                          tol = 1e-10)
   alpha_hat <- exp(opt$minimum)
   ll_hat <- -opt$objective
   if (!is.finite(ll_hat) || opt$minimum <= untere + 1e-4 ||
       alpha_hat < 1e-6 ||
       ll_hat <= ll0 + 1e-6 * max(1, abs(ll0))) {
      alpha_hat <- 0
      ll_hat <- ll0
   }
   list(alpha_raw = alpha_hat, loglik_poisson = ll0, loglik_mle = ll_hat)
}

.m6_pool_cells <- function(cells, pooling, width) {
   if (pooling == "none" || !nrow(cells)) return(cells)
   bloecke <- list()
   for (d in sort(unique(cells$Dev_year))) {
      teil <- cells[cells$Dev_year == d, , drop = FALSE]
      teil <- teil[order(teil$Origin_year), , drop = FALSE]
      gruppe <- ceiling(seq_len(nrow(teil)) / width)
      for (g in unique(gruppe)) {
         block <- teil[gruppe == g, , drop = FALSE]
         bloecke[[length(bloecke) + 1L]] <- data.frame(
            Origin_year = as.integer(min(block$Origin_year)),
            Origin_year_end = as.integer(max(block$Origin_year)),
            Dev_year = as.integer(d),
            Observed = as.numeric(sum(block$Observed)),
            Expected = as.numeric(sum(block$Expected)),
            n_orig_cells = as.integer(nrow(block)),
            stringsAsFactors = FALSE
         )
      }
   }
   do.call(rbind, bloecke)
}

.m6_overdispersion <- function(additive_model, large_claims_list,
                               exposure, first_orig_year, last_orig_year,
                               years_for_ibnr_pools, expected, alpha_level,
                               alpha_method, cell_pooling, cell_pool_width) {
   dev_years <- as.integer(colnames(expected))
   orig_years <- seq.int(first_orig_year, last_orig_year)
   gefiltert <- large_claims_list[
      large_claims_list$Large_since %in% years_for_ibnr_pools, , drop = FALSE
   ]
   zeilen <- list()
   for (d in dev_years) {
      faktor <- additive_model$Factor[additive_model$Dev_year == d]
      if (!length(faktor) || !is.finite(faktor) || faktor <= 0) next
      kandidaten <- orig_years[
         (orig_years + d - 1L) %in% years_for_ibnr_pools
      ]
      for (oy in kandidaten) {
         beobachtet <- sum(
            gefiltert$Origin_year == oy &
               gefiltert$Dev_year_of_growing_large == d
         )
         erwartet <- exposure$Exposure[exposure$Origin_year == oy] * faktor
         zeilen[[length(zeilen) + 1L]] <- data.frame(
            Origin_year = as.integer(oy),
            Dev_year = as.integer(d),
            Observed = as.integer(beobachtet),
            Expected = as.numeric(erwartet),
            stringsAsFactors = FALSE
         )
      }
   }
   cells <- if (length(zeilen)) {
      do.call(rbind, zeilen)
   } else {
      data.frame(Origin_year = integer(0), Dev_year = integer(0),
                 Observed = integer(0), Expected = numeric(0))
   }
   stats <- .m6_dispersion_stats(
      cells = cells,
      alpha_level = alpha_level,
      alpha_method = alpha_method,
      cell_pooling = cell_pooling,
      cell_pool_width = cell_pool_width
   )
   c(list(cells = cells, n_cells = nrow(cells)), stats)
}

.m6_dispersion_stats <- function(cells,
                                 alpha_level = 0.05,
                                 alpha_method = c("moments", "mle"),
                                 cell_pooling = c("none", "origin_cohort"),
                                 cell_pool_width = 2L) {
   alpha_method <- match.arg(alpha_method)
   cell_pooling <- match.arg(cell_pooling)
   cell_pool_width <- .m6_int_scalar(cell_pool_width, "cell_pool_width",
                                     min = 1L)
   if (cell_pooling == "none") cell_pool_width <- 1L
   positiv <- cells[cells$Expected > 0, , drop = FALSE]
   estimation <- .m6_pool_cells(positiv, cell_pooling, cell_pool_width)
   n_params <- length(unique(estimation$Dev_year))
   df <- nrow(estimation) - n_params
   if (df > 0L) {
      chi2 <- sum((estimation$Observed - estimation$Expected)^2 /
                     estimation$Expected)
      dispersion <- chi2 / df
      p_value <- stats::pchisq(chi2, df = df, lower.tail = FALSE)
   } else {
      chi2 <- NA_real_
      dispersion <- NA_real_
      p_value <- NA_real_
   }
   nenner <- sum(estimation$Expected^2)
   alpha_moments_raw <- if (nenner > 0) {
      sum((estimation$Observed - estimation$Expected)^2 -
             estimation$Expected) / nenner
   } else {
      0
   }
   alpha_moments <- max(0, alpha_moments_raw)
   mle <- .m6_alpha_mle(estimation$Observed, estimation$Expected)
   if (alpha_method == "mle") {
      alpha_raw <- mle$alpha_raw
      alpha <- max(0, alpha_raw)
   } else {
      alpha_raw <- alpha_moments_raw
      alpha <- alpha_moments
   }
   overdispersed <- !is.na(p_value) && dispersion > 1 && p_value < alpha_level
   size <- if (alpha > 0) 1 / alpha else Inf
   list(
      estimation_cells = estimation,
      n_cells_positive = nrow(positiv),
      n_estimation_cells = nrow(estimation),
      df = as.integer(df),
      chi2 = chi2,
      dispersion = dispersion,
      p_value = p_value,
      alpha_method = alpha_method,
      alpha_moments_raw = alpha_moments_raw,
      alpha_moments = alpha_moments,
      alpha_mle = mle$alpha_raw,
      alpha_raw = alpha_raw,
      alpha = alpha,
      size = size,
      loglik_poisson = mle$loglik_poisson,
      loglik_mle = mle$loglik_mle,
      overdispersed = overdispersed,
      alpha_level = alpha_level,
      cell_pooling = cell_pooling,
      cell_pool_width = cell_pool_width
   )
}

.m6_bootstrap_setup <- function(overdispersion, expected) {
   cells <- overdispersion$cells
   pos <- cells[cells$Expected > 0, , drop = FALSE]
   if (nrow(pos)) {
      ratios <- pos$Observed / pos$Expected
      weights <- pos$Expected
      ratio_mean <- sum(weights * ratios) / sum(weights)
      ratio_sd <- sqrt(sum(weights * (ratios - ratio_mean)^2) / sum(weights))
   } else {
      ratios <- numeric(0)
      weights <- numeric(0)
      ratio_mean <- NA_real_
      ratio_sd <- NA_real_
   }
   target_devs <- as.integer(colnames(expected))[colSums(expected > 0) > 0]
   missing_dev_years <- setdiff(target_devs, sort(unique(pos$Dev_year)))
   list(
      cells = pos,
      n_cells = nrow(pos),
      n_dev_years = length(unique(pos$Dev_year)),
      ratios = ratios,
      weights = weights,
      ratio_mean = ratio_mean,
      ratio_sd = ratio_sd,
      missing_dev_years = as.integer(missing_dev_years)
   )
}

.m6_check_bootstrap <- function(bootstrap) {
   if (is.null(bootstrap) || bootstrap$n_cells < 1L) {
      stop("bootstrap benoetigt historische Zellen mit positiver Erwartung.",
           call. = FALSE)
   }
   if (length(bootstrap$missing_dev_years)) {
      stop(paste("bootstrap fehlen historische Zellen fuer Abwicklungsjahr",
                 paste(bootstrap$missing_dev_years, collapse = ", "), "."),
           call. = FALSE)
   }
   invisible(TRUE)
}

ibnr_count_model <- function(large_claims_list,
                             first_orig_year,
                             last_orig_year,
                             exposure = NULL,
                             years_for_ibnr_pools = NULL,
                             method = c("auto", "poisson", "negbin",
                                        "deterministic", "bootstrap"),
                             dispersion_alpha = 0.05,
                             alpha_method = c("moments", "mle"),
                             cell_pooling = c("none", "origin_cohort"),
                             cell_pool_width = 2L) {
   if (!is.data.frame(large_claims_list)) {
      stop("large_claims_list muss ein data.frame sein.", call. = FALSE)
   }
   fehlt <- setdiff(c("Origin_year", "Large_since",
                      "Dev_year_of_growing_large"),
                    names(large_claims_list))
   if (length(fehlt)) {
      stop("large_claims_list fehlt: ", paste(fehlt, collapse = ", "),
           call. = FALSE)
   }
   first_orig_year <- .m6_int_scalar(first_orig_year, "first_orig_year")
   last_orig_year <- .m6_int_scalar(last_orig_year, "last_orig_year")
   if (last_orig_year <= first_orig_year) {
      stop("last_orig_year muss groesser als first_orig_year sein.",
           call. = FALSE)
   }
   method <- match.arg(method)
   dispersion_alpha <- .m6_num_scalar(dispersion_alpha, "dispersion_alpha")
   if (dispersion_alpha <= 0 || dispersion_alpha >= 1) {
      stop("dispersion_alpha muss im Bereich (0, 1) liegen.", call. = FALSE)
   }
   alpha_method <- match.arg(alpha_method)
   cell_pooling <- match.arg(cell_pooling)
   cell_pool_width <- .m6_int_scalar(cell_pool_width, "cell_pool_width",
                                     min = 1L)
   if (cell_pooling == "none") cell_pool_width <- 1L
   orig_years <- seq.int(first_orig_year, last_orig_year)
   if (is.null(years_for_ibnr_pools)) {
      years <- orig_years
   } else {
      if (!is.numeric(years_for_ibnr_pools) || anyNA(years_for_ibnr_pools) ||
          any(!is.finite(years_for_ibnr_pools))) {
         stop("years_for_ibnr_pools muss endliche Jahreszahlen enthalten.",
              call. = FALSE)
      }
      years <- sort(unique(as.integer(years_for_ibnr_pools)))
   }
   exp_sorted <- .m6_exposure(exposure, first_orig_year, last_orig_year)

   additive_model <- sicr::get_additive_ibnr_model(
      large_claims_list = large_claims_list,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      exposure = exp_sorted,
      years_for_ibnr_pools = years
   )
   expected <- sicr::get_expected_ibnr_numbers(additive_model, exp_sorted)
   deterministic <- sicr::round_expected_ibnr_numbers(expected)
   over <- .m6_overdispersion(
      additive_model = additive_model,
      large_claims_list = large_claims_list,
      exposure = exp_sorted,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      years_for_ibnr_pools = years,
      expected = expected,
      alpha_level = dispersion_alpha,
      alpha_method = alpha_method,
      cell_pooling = cell_pooling,
      cell_pool_width = cell_pool_width
   )
   bootstrap <- .m6_bootstrap_setup(over, expected)
   if (method == "auto") {
      if (is.na(over$df) || over$df <= 0L) {
         selected <- "deterministic"
         reason <- "zu wenige historische Zellen fuer eine Ueberdispersionspruefung"
      } else if (over$overdispersed && over$alpha > 0) {
         selected <- "negbin"
         reason <- "signifikante Ueberdispersion"
      } else {
         selected <- "poisson"
         reason <- "keine signifikante Ueberdispersion"
      }
   } else {
      selected <- method
      reason <- "explizit gewaehlt"
      if (selected == "negbin" && !(over$alpha > 0)) {
         stop("negbin benoetigt eine positive Ueberdispersion (alpha > 0).",
              call. = FALSE)
      }
      if (selected == "bootstrap") {
         .m6_check_bootstrap(bootstrap)
      }
   }

   structure(list(
      additive_model = additive_model,
      expected = expected,
      deterministic = deterministic,
      deterministic_claims = sicr::ibnr_transform2dataframe(deterministic),
      exposure = exp_sorted,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      years_for_ibnr_pools = years,
      overdispersion = over,
      bootstrap = bootstrap,
      alpha_method = alpha_method,
      cell_pooling = cell_pooling,
      cell_pool_width = cell_pool_width,
      method_requested = method,
      method = selected,
      method_reason = reason,
      alpha = over$alpha,
      size = over$size,
      expected_total = sum(expected),
      deterministic_total = sum(deterministic),
      rounding_difference = sum(expected) - sum(deterministic)
   ), class = c("m6_ibnr_count_model", "list"))
}

.m6_resolve_method <- function(model, method) {
   if (!inherits(model, "m6_ibnr_count_model")) {
      stop("model muss aus ibnr_count_model() stammen.", call. = FALSE)
   }
   if (is.null(method)) method <- model$method
   if (!is.character(method) || length(method) != 1L || is.na(method)) {
      stop("method muss ein einzelner Text sein.", call. = FALSE)
   }
   if (method == "auto") method <- model$method
   if (!(method %in%
         c("poisson", "negbin", "deterministic", "bootstrap"))) {
      stop(paste("method muss 'auto', 'poisson', 'negbin', 'deterministic'",
                 "oder 'bootstrap' sein."),
           call. = FALSE)
   }
   if (method == "negbin" && !(model$overdispersion$alpha > 0)) {
      stop("negbin benoetigt eine positive Ueberdispersion (alpha > 0).",
           call. = FALSE)
   }
   if (method == "bootstrap") {
      .m6_check_bootstrap(model$bootstrap)
   }
   method
}

.m6_bootstrap_counts <- function(model, n) {
   .m6_check_bootstrap(model$bootstrap)
   expected <- model$expected
   dims <- dim(expected)
   out <- array(0L, dim = c(dims, n),
                dimnames = list(rownames(expected), colnames(expected),
                                paste0("realisation_", seq_len(n))))
   tgt <- which(expected > 0, arr.ind = TRUE)
   if (!nrow(tgt)) return(out)
   tgt <- tgt[order(tgt[, 1L], tgt[, 2L]), , drop = FALSE]
   tgt_dev <- as.integer(colnames(expected)[tgt[, 2L]])
   mu_base <- expected[tgt]
   bs <- model$bootstrap
   cells <- bs$cells
   devs <- sort(unique(cells$Dev_year))
   by_dev <- split(seq_len(nrow(cells)), cells$Dev_year)
   ratio_by_dev <- lapply(by_dev, function(idx) bs$ratios[idx])
   prob_by_dev <- lapply(by_dev, function(idx) {
      w <- bs$weights[idx]
      if (sum(w) > 0) w / sum(w) else rep(1 / length(w), length(w))
   })
   for (i in seq_len(n)) {
      x <- mu_base
      for (d in devs) {
         k <- which(tgt_dev == d)
         if (!length(k)) next
         ratio <- ratio_by_dev[[as.character(d)]]
         prob <- prob_by_dev[[as.character(d)]]
         r <- ratio[sample.int(length(ratio), length(k), replace = TRUE,
                               prob = prob)]
         x[k] <- mu_base[k] * r
      }
      val <- as.integer(floor(pmax(0, x) + stats::runif(length(x))))
      mat <- matrix(0L, dims[1L], dims[2L])
      mat[tgt] <- val
      out[, , i] <- mat
   }
   out
}

draw_ibnr_counts <- function(model, n = 1L, seed = 12345L, method = NULL) {
   method <- .m6_resolve_method(model, method)
   n <- .m6_int_scalar(n, "n", min = 1L)
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
       !is.finite(seed)) {
      stop("seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   seed <- as.integer(seed)
   expected <- model$expected
   dims <- dim(expected)
   dn <- list(rownames(expected), colnames(expected),
              paste0("realisation_", seq_len(n)))
   counts <- array(0L, dim = c(dims, n), dimnames = dn)
   if (method == "deterministic") {
      for (i in seq_len(n)) counts[, , i] <- model$deterministic
   } else {
      had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
      old_seed <- if (had_seed) get(".Random.seed", envir = .GlobalEnv,
                                    inherits = FALSE) else NULL
      on.exit({
         if (had_seed) {
            assign(".Random.seed", old_seed, envir = .GlobalEnv)
         } else if (exists(".Random.seed", envir = .GlobalEnv,
                           inherits = FALSE)) {
            rm(".Random.seed", envir = .GlobalEnv)
         }
      }, add = TRUE)
      set.seed(seed)
      if (method == "bootstrap") {
         counts <- .m6_bootstrap_counts(model, n)
      } else {
         mu <- as.vector(expected)
         for (i in seq_len(n)) {
            werte <- if (method == "poisson") {
               stats::rpois(length(mu), lambda = mu)
            } else {
               stats::rnbinom(length(mu), mu = mu,
                              size = model$overdispersion$size)
            }
            werte[mu <= 0] <- 0L
            counts[, , i] <- matrix(werte, nrow = dims[1L], ncol = dims[2L])
         }
      }
   }
   attr(counts, "method") <- method
   attr(counts, "seed") <- seed
   attr(counts, "seed_range") <- c(seed, seed + n - 1L)
   attr(counts, "expected") <- expected
   attr(counts, "deterministic") <- model$deterministic
   counts
}

.m6_make_prepare <- function(ibnr_list, ibnr_pools) {
   force(ibnr_list)
   force(ibnr_pools)
   function(...) list(ibnr_list, ibnr_pools)
}

.m6_filter_active_annuities <- function(a, year) {
   if (!is.data.frame(a) ||
       !all(c("Entering_year", "Annuity_start", "Annuity_end") %in%
            names(a))) {
      stop(paste("active_annuities braucht Entering_year, Annuity_start",
                 "und Annuity_end."), call. = FALSE)
   }
   a <- a[a$Entering_year <= year &
             a$Annuity_start <= year &
             (a$Annuity_end == 0L | a$Annuity_end > year), , drop = FALSE]
   a$Calendar_year <- year
   a
}

.m6_base_to_year <- function(base, year) {
   out <- base
   if (is.null(base$claims_data) || !is.data.frame(base$claims_data) ||
       !("Calendar_year" %in% names(base$claims_data))) {
      stop("base$claims_data braucht Calendar_year.", call. = FALSE)
   }
   out$claims_data <- base$claims_data[
      as.integer(base$claims_data$Calendar_year) <= year, , drop = FALSE
   ]
   if (!is.null(base$historic_indices)) {
      if (!is.data.frame(base$historic_indices) ||
          !("Calendar_year" %in% names(base$historic_indices))) {
         stop("base$historic_indices braucht Calendar_year.", call. = FALSE)
      }
      out$historic_indices <- base$historic_indices[
         as.integer(base$historic_indices$Calendar_year) <= year, ,
         drop = FALSE
      ]
   }
   out$last_orig_year <- year
   if (!is.null(base$years_for_pools)) {
      out$years_for_pools <- base$years_for_pools[
         base$years_for_pools <= year
      ]
   }
   if (!is.null(base$years_for_ibnr_pools)) {
      out$years_for_ibnr_pools <- base$years_for_ibnr_pools[
         base$years_for_ibnr_pools <= year
      ]
   }
   if (!is.null(base$active_annuities)) {
      out$active_annuities <- .m6_filter_active_annuities(
         base$active_annuities, year
      )
   }
   if (!is.null(base$reinsurance)) {
      if (!is.data.frame(base$reinsurance) ||
          !("Origin_year" %in% names(base$reinsurance))) {
         stop("base$reinsurance braucht Origin_year.", call. = FALSE)
      }
      out$reinsurance <- base$reinsurance[
         base$reinsurance$Origin_year <= year, , drop = FALSE
      ]
   }
   if (!is.null(base$exposure)) {
      if (!is.data.frame(base$exposure) ||
          !("Origin_year" %in% names(base$exposure))) {
         stop("base$exposure braucht Origin_year.", call. = FALSE)
      }
      out$exposure <- base$exposure[
         base$exposure$Origin_year <= year, , drop = FALSE
      ]
   }
   out
}

.m6_vignette_base <- function(base, valuation_year) {
   if (!is.list(base)) stop("base muss eine benannte Liste sein.", call. = FALSE)
   first_orig_year <- .m2_int_scalar(base$first_orig_year, "first_orig_year")
   last_orig_year <- .m2_int_scalar(base$last_orig_year, "last_orig_year")
   valuation_year <- .m2_int_scalar(valuation_year, "valuation_year")
   if (valuation_year < first_orig_year || valuation_year >= last_orig_year) {
      stop("valuation_year muss vor base$last_orig_year liegen.", call. = FALSE)
   }
   if (!is.null(base$index_year)) {
      index_year <- .m2_int_scalar(base$index_year, "index_year")
      if (index_year > valuation_year) {
         stop("valuation_year muss mindestens base$index_year sein.",
              call. = FALSE)
      }
   }
   if (is.null(base$claims_data) || !is.data.frame(base$claims_data) ||
       !("Calendar_year" %in% names(base$claims_data))) {
      stop("base$claims_data braucht Calendar_year.", call. = FALSE)
   }
   if (!any(as.integer(base$claims_data$Calendar_year) > valuation_year)) {
      stop("base$claims_data enthaelt kein Ist-Jahr nach valuation_year.",
           call. = FALSE)
   }
   .m6_base_to_year(base, valuation_year)
}

.m6_cohort_cells <- function(expected, deterministic, year) {
   origins <- as.integer(rownames(expected))
   devs <- as.integer(colnames(expected))
   zeilen <- list()
   for (o in origins) {
      d <- as.integer(year - o + 1L)
      if (!(as.character(d) %in% colnames(expected))) next
      zeilen[[length(zeilen) + 1L]] <- data.frame(
         cell_id = paste0("IBNR_", o, "_", d),
         key = paste(o, d, sep = "_"),
         Origin_year = as.integer(o),
         Dev_year_of_growing_large = as.integer(d),
         Large_since = as.integer(year),
         expected = as.numeric(expected[as.character(o), as.character(d)]),
         deterministic = as.numeric(
            deterministic[as.character(o), as.character(d)]
         ),
         stringsAsFactors = FALSE
      )
   }
   if (length(zeilen)) {
      out <- do.call(rbind, zeilen)
      rownames(out) <- NULL
   } else {
      out <- data.frame(
         cell_id = character(0), key = character(0),
         Origin_year = integer(0), Dev_year_of_growing_large = integer(0),
         Large_since = integer(0), expected = numeric(0),
         deterministic = numeric(0), stringsAsFactors = FALSE
      )
   }
   out
}

sicr_count_layer_run <- function(base,
                                 overrides = list(),
                                 n = 10L,
                                 seed = 12345L,
                                 count_method = c("auto", "poisson", "negbin",
                                                  "deterministic",
                                                  "bootstrap"),
                                 count_seed = NULL,
                                 dispersion_alpha = 0.05,
                                 level = 0.95,
                                 progress = FALSE,
                                 alpha_method = c("moments", "mle"),
                                 cell_pooling = c("none", "origin_cohort"),
                                 cell_pool_width = 2L,
                                 collect_year = NULL) {
   n <- .m6_int_scalar(n, "n", min = 1L)
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
       !is.finite(seed)) {
      stop("seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   seed <- as.integer(seed)
   if (is.null(count_seed)) count_seed <- seed + 100000L
   if (!is.numeric(count_seed) || length(count_seed) != 1L ||
       is.na(count_seed) || !is.finite(count_seed)) {
      stop("count_seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   count_seed <- as.integer(count_seed)
   count_method <- match.arg(count_method)
   alpha_method <- match.arg(alpha_method)
   cell_pooling <- match.arg(cell_pooling)
   cell_pool_width <- .m6_int_scalar(cell_pool_width, "cell_pool_width",
                                     min = 1L)
   if (cell_pooling == "none") cell_pool_width <- 1L
   if (!is.numeric(level) || length(level) != 1L || is.na(level) ||
       !is.finite(level) || level <= 0 || level >= 1) {
      stop("level muss im Bereich (0, 1) liegen.", call. = FALSE)
   }
   if (!is.logical(progress) || length(progress) != 1L) {
      stop("progress muss TRUE oder FALSE sein.", call. = FALSE)
   }
   if (!is.list(overrides)) {
      stop("overrides muss eine Liste sein.", call. = FALSE)
   }
   merged <- .m2_merge_config(base, overrides)
   case <- sicr_scenario_build(merged)
   model <- ibnr_count_model(
      large_claims_list = case$large_claims_list,
      first_orig_year = merged$first_orig_year,
      last_orig_year = merged$last_orig_year,
      exposure = merged$exposure,
      years_for_ibnr_pools = merged$years_for_ibnr_pools,
      method = count_method,
      dispersion_alpha = dispersion_alpha,
      alpha_method = alpha_method,
      cell_pooling = cell_pooling,
      cell_pool_width = cell_pool_width
   )
   counts <- draw_ibnr_counts(model, n = n, seed = count_seed,
                              method = model$method)
   prep <- sicr::prepare_ibnr(
      large_claims_list = case$large_claims_list,
      first_orig_year = merged$first_orig_year,
      last_orig_year = merged$last_orig_year,
      exposure = model$exposure,
      years_for_ibnr_pools = model$years_for_ibnr_pools
   )
   ibnr_pools <- prep[[2L]]
   if (!is.null(collect_year)) {
      collect_year <- .m6_int_scalar(collect_year, "collect_year")
      if (collect_year < merged$last_orig_year + 1L ||
          collect_year > merged$last_orig_year + 250L) {
         stop("collect_year muss im Simulationszeitraum liegen.",
              call. = FALSE)
      }
      cohort_cells <- .m6_cohort_cells(model$expected, model$deterministic,
                                       collect_year)
      if (!nrow(cohort_cells)) {
         stop("Keine IBNR-Zellen mit Grosswerden in collect_year.",
              call. = FALSE)
      }
      sim_col <- as.integer(collect_year - merged$last_orig_year)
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
   n_known <- NROW(case$large_claims_list)
   realisations <- vector("list", n)
   if (!is.null(collect_year)) {
      n_cohort <- nrow(cohort_cells)
      cohort_dim <- c(n_cohort, 1L, n)
      cohort_dn <- list(cohort_cells$cell_id, as.character(collect_year),
                        as.character(seed + seq_len(n) - 1L))
      cohort_count <- cohort_gross <- cohort_ceded <-
         array(0, dim = cohort_dim, dimnames = cohort_dn)
   }
   ibnr_list_list <- lapply(seq_len(n), function(i) {
      sicr::ibnr_transform2dataframe(counts[, , i])
   })
   ibnr_prepared_list <- lapply(ibnr_list_list, function(ibnr_list_i) {
      list(ibnr_list_i, ibnr_pools)
   })
   lauf <- sicr::sicr
   env <- new.env(parent = asNamespace("sicr"))
   env$prepare_ibnr <- .m6_make_prepare(ibnr_list_list[[1L]], ibnr_pools)
   environment(lauf) <- env
   sims <- sicr_batch(
      seeds = seed - 1L + seq_len(n),
      large_claims_list = case$large_claims_list,
      first_orig_year = merged$first_orig_year,
      last_orig_year = merged$last_orig_year,
      pools = case$pools,
      indices = case$indices,
      history = case$history,
      exposure = model$exposure,
      years_for_ibnr_pools = model$years_for_ibnr_pools,
      active_annuities = merged$active_annuities,
      age_shift = merged$age_shift,
      mortality = merged$mortality,
      reinsurance = merged$reinsurance,
      sim_fun = lauf,
      ibnr_prepared_list = ibnr_prepared_list,
      progress = FALSE,
      summary = FALSE
   )
   for (i in seq_len(n)) {
      if (progress) {
         cat(sprintf("\r%d of %d (%d%%)", i, n, as.integer(100 * i / n)))
         utils::flush.console()
      }
      ibnr_list_i <- ibnr_list_list[[i]]
      sim <- sims[[i]]
      n_rows <- dim(sim)[1L]
      known_rows <- if (n_known > 0L) seq_len(min(n_known, n_rows)) else integer(0)
      ibnr_rows <- if (n_rows > n_known) {
         seq.int(n_known + 1L, n_rows)
      } else {
         integer(0)
      }
      if (!is.null(collect_year)) {
         key_i <- paste(ibnr_list_i$Origin_year,
                        ibnr_list_i$Dev_year_of_growing_large, sep = "_")
         mi <- match(key_i, cohort_cells$key)
         sel <- which(!is.na(mi))
         counts_i <- tabulate(mi[sel], nbins = n_cohort)
         gross_i <- ceded_i <- numeric(n_cohort)
         if (length(sel)) {
            gr <- sim[n_known + sel, sim_col, "Gross_sum"]
            ce <- sim[n_known + sel, sim_col, "Reinsurance_sum"]
            for (cidx in unique(mi[sel])) {
               idx <- which(mi[sel] == cidx)
               gross_i[cidx] <- sum(gr[idx])
               ceded_i[cidx] <- sum(ce[idx])
            }
         }
         cohort_count[, 1L, i] <- counts_i
         cohort_gross[, 1L, i] <- gross_i
         cohort_ceded[, 1L, i] <- ceded_i
      }
      gross <- sum(sim[, , "Gross_sum"])
      ceded <- sum(sim[, , "Reinsurance_sum"])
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
      ibnr_gross <- if (length(ibnr_rows)) {
         sum(sim[ibnr_rows, , "Gross_sum", drop = FALSE])
      } else {
         0
      }
      realisations[[i]] <- data.frame(
         realisation = i,
         seed = seed + i - 1L,
         count_seed = count_seed,
         gross = gross,
         known_gross = known_gross,
         ibnr = ibnr_gross,
         ceded = ceded,
         net = gross - ceded,
         claim_payments = claim,
         active_annuities = active,
         future_annuities = future,
         rv_share = if (gross != 0) ceded / gross else NA_real_,
         n_ibnr_claims = as.integer(NROW(ibnr_list_i)),
         n_ibnr_expected = model$expected_total,
         stringsAsFactors = FALSE
      )
   }
   if (progress) cat("\n")
   realisations <- do.call(rbind, realisations)
   totals <- function(x) {
      out <- .m2_risk_summary(x, level)
      data.frame(
         mean = out[["mean"]], sd = out[["sd"]], median = out[["median"]],
         var = out[["var"]], tvar = out[["tvar"]], stringsAsFactors = FALSE
      )
   }
   gs <- totals(realisations$gross)
   cs <- totals(realisations$ceded)
   rs <- totals(realisations$rv_share)
   ns <- totals(realisations$net)
   ib <- totals(realisations$ibnr)
   ibc <- .m2_risk_summary(realisations$n_ibnr_claims, level)
   metrics <- data.frame(
      method = model$method,
      alpha_method = model$alpha_method,
      cell_pooling = model$cell_pooling,
      cell_pool_width = model$cell_pool_width,
      gross_mean = gs$mean, gross_sd = gs$sd, gross_median = gs$median,
      gross_var = gs$var, gross_tvar = gs$tvar,
      known_gross_mean = mean(realisations$known_gross),
      ibnr_mean = ib$mean, ibnr_sd = ib$sd, ibnr_var = ib$var,
      ibnr_tvar = ib$tvar,
      claim_mean = mean(realisations$claim_payments),
      active_annuities_mean = mean(realisations$active_annuities),
      future_annuities_mean = mean(realisations$future_annuities),
      ceded_mean = cs$mean, ceded_sd = cs$sd, ceded_var = cs$var,
      ceded_tvar = cs$tvar,
      rv_share_mean = rs$mean, rv_share_sd = rs$sd,
      rv_share_var = rs$var, rv_share_tvar = rs$tvar,
      net_mean = ns$mean, net_sd = ns$sd, net_median = ns$median,
      net_var = ns$var, net_tvar = ns$tvar,
      ibnr_count_mean = ibc[["mean"]], ibnr_count_sd = ibc[["sd"]],
      ibnr_count_var = ibc[["var"]],
      ibnr_count_min = min(realisations$n_ibnr_claims),
      ibnr_count_max = max(realisations$n_ibnr_claims),
      expected_claims = model$expected_total,
      deterministic_claims = model$deterministic_total,
      dispersion = model$overdispersion$dispersion,
      dispersion_p_value = model$overdispersion$p_value,
      overdispersion_alpha = model$overdispersion$alpha,
      bootstrap_n_cells = model$bootstrap$n_cells,
      bootstrap_ratio_mean = model$bootstrap$ratio_mean,
      bootstrap_ratio_sd = model$bootstrap$ratio_sd,
      stringsAsFactors = FALSE
   )
   out <- list(
      realisations = realisations,
      metrics = metrics,
      n = n,
      seed = seed,
      seed_range = c(seed, seed + n - 1L),
      count_seed = count_seed,
      count_method_requested = count_method,
      method = model$method,
      method_reason = model$method_reason,
      alpha_method = model$alpha_method,
      cell_pooling = model$cell_pooling,
      cell_pool_width = model$cell_pool_width,
      level = level,
      overrides = overrides,
      config = merged,
      large_claims_list = case$large_claims_list,
      count_model = model,
      counts = counts,
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                             units = "secs"))
   )
   if (!is.null(collect_year)) {
      out$ibnr_cohorts <- list(
         year = as.integer(collect_year),
         cells = cohort_cells[, setdiff(names(cohort_cells), "key"),
                              drop = FALSE],
         series = list(count = cohort_count, gross = cohort_gross,
                       ceded = cohort_ceded)
      )
   }
   out
}

# Validiert die Zaehlschicht mit der M3-Verteilungsabdeckung im
# Vignetten-/Beispielszenario: Bewertung zum valuation_year, Ist-Daten des
# Folgejahres (backtest_year). Verglichen werden die Zaehlmethoden
# (deterministic, poisson, bei Ueberdispersion negbin, bootstrap) auf den
# IBNR-Schaeden, die im backtest_year gross werden. Diese werden je Zelle aus
# Origin_year x Dev_year_of_growing_large (eine Pseudo-Forderung je Zelle) als
# Anzahl und Bruttoschaden im backtest_year zusammengefasst und ueber
# distribution_coverage() ausgewertet (Intervallueberdeckung, PIT, CRPS).
# Ist-Schaeden sind die im backtest_year neu gross gewordenen Schaeden mit
# Origin_year <= valuation_year aus den Ist-Daten; neue Anfalljahre
# (Origin_year > valuation_year) gehoeren nicht zum IBNR-Modell dieser
# Bewertung. Die Defaults der Zaehlschicht und von sicr() bleiben unveraendert.
sicr_count_layer_calibration <- function(base,
                                         valuation_year = NULL,
                                         n = 10L,
                                         seed = 12345L,
                                         methods = NULL,
                                         count_seed = NULL,
                                         dispersion_alpha = 0.05,
                                         alpha_method = c("moments", "mle"),
                                         cell_pooling = c("none",
                                                          "origin_cohort"),
                                         cell_pool_width = 2L,
                                         levels = c(0.5, 0.9, 0.95),
                                         groups = c("origin_year", "dev_year"),
                                         views = c("count", "gross"),
                                         progress = FALSE) {
   if (!is.list(base)) stop("base muss eine benannte Liste sein.", call. = FALSE)
   n <- .m6_int_scalar(n, "n", min = 1L)
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
       !is.finite(seed)) {
      stop("seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   seed <- as.integer(seed)
   alpha_method <- match.arg(alpha_method)
   cell_pooling <- match.arg(cell_pooling)
   cell_pool_width <- .m6_int_scalar(cell_pool_width, "cell_pool_width",
                                     min = 1L)
   if (cell_pooling == "none") cell_pool_width <- 1L
   if (!is.logical(progress) || length(progress) != 1L || is.na(progress)) {
      stop("progress muss TRUE oder FALSE sein.", call. = FALSE)
   }
   if (!is.numeric(levels) || length(levels) < 1L || any(!is.finite(levels)) ||
       any(levels <= 0 | levels >= 1)) {
      stop("levels muss Werte strikt zwischen 0 und 1 enthalten.",
           call. = FALSE)
   }
   levels <- as.numeric(levels)
   if (!is.character(groups) || length(groups) < 1L || anyNA(groups) ||
       anyDuplicated(groups) || !all(groups %in% c("origin_year", "dev_year"))) {
      stop(paste("groups darf nur origin_year und/oder dev_year enthalten",
                 "(IBNR-Schaeden haben vor dem Grosswerden keine",
                 "Reserveklasse)."), call. = FALSE)
   }
   erlaubt_views <- c("count", "gross")
   if (!is.character(views) || length(views) < 1L || anyNA(views) ||
       anyDuplicated(views) || !all(views %in% erlaubt_views)) {
      stop("views muss eine nicht-leere Liste eindeutiger Werte aus count, gross sein.",
           call. = FALSE)
   }
   erlaubt_methoden <- c("deterministic", "poisson", "negbin", "bootstrap")
   if (!is.null(methods)) {
      if (!is.character(methods) || length(methods) < 1L ||
          anyNA(methods) || anyDuplicated(methods) ||
          !all(methods %in% erlaubt_methoden)) {
         stop(paste("methods muss eine nicht-leere Liste eindeutiger Werte",
                    "aus deterministic, poisson, negbin, bootstrap sein."),
              call. = FALSE)
      }
   }
   if (is.null(valuation_year)) {
      valuation_year <- .m2_int_scalar(base$last_orig_year,
                                      "last_orig_year") - 1L
   }
   valuation_year <- .m2_int_scalar(valuation_year, "valuation_year")
   backtest_year <- valuation_year + 1L
   vignette_base <- .m6_vignette_base(base, valuation_year)
   if (!any(as.integer(base$claims_data$Calendar_year) == backtest_year)) {
      stop("base$claims_data enthaelt keine Ist-Daten fuer backtest_year.",
           call. = FALSE)
   }

   start_time <- Sys.time()
   lauf_one <- function(meth) {
      sicr_count_layer_run(
         base = vignette_base, n = n, seed = seed,
         count_method = meth, count_seed = count_seed,
         dispersion_alpha = dispersion_alpha,
         alpha_method = alpha_method,
         cell_pooling = cell_pooling,
         cell_pool_width = cell_pool_width,
         progress = progress,
         collect_year = backtest_year
      )
   }
   runs <- list()
   if (is.null(methods)) {
      for (m in c("deterministic", "poisson")) runs[[m]] <- lauf_one(m)
      alpha_ok <- runs[["deterministic"]]$count_model$overdispersion$alpha > 0
      methods <- c("deterministic", "poisson",
                   if (alpha_ok) "negbin", "bootstrap")
      for (m in methods) {
         if (is.null(runs[[m]])) runs[[m]] <- lauf_one(m)
      }
   } else {
      for (m in methods) runs[[m]] <- lauf_one(m)
   }

   cells <- runs[[1L]]$ibnr_cohorts$cells
   cells$actual_claims <- numeric(nrow(cells))
   cells$actual_gross <- numeric(nrow(cells))

   base_actual <- .m6_base_to_year(base, backtest_year)
   case_actual <- sicr_scenario_build(base_actual)
   full_lcl <- case_actual$large_claims_list
   if (!all(c("Claim_id", "Origin_year", "Dev_year_of_growing_large",
              "Large_since") %in% names(full_lcl))) {
      stop("large_claims_list der Ist-Daten braucht Claim_id, Origin_year, Dev_year_of_growing_large und Large_since.",
           call. = FALSE)
   }
   old_ids <- as.character(runs[[1L]]$large_claims_list$Claim_id)
   neu <- full_lcl[
      as.integer(full_lcl$Large_since) == backtest_year &
         as.integer(full_lcl$Origin_year) <= valuation_year &
         !(as.character(full_lcl$Claim_id) %in% old_ids),
      , drop = FALSE
   ]
   key_cells <- paste(cells$Origin_year, cells$Dev_year_of_growing_large,
                      sep = "_")
   if (nrow(neu)) {
      keys_neu <- paste(as.integer(neu$Origin_year),
                        as.integer(neu$Dev_year_of_growing_large), sep = "_")
      m_neu <- match(keys_neu, key_cells)
      if (anyNA(m_neu)) {
         stop("Neue grosse Schaeden passen nicht zu den IBNR-Zellen.",
              call. = FALSE)
      }
      actual_neu <- actual_payments_matrix(
         base$claims_data, neu$Claim_id, backtest_year,
         columns = c("Cl_payment_cal", "An_payment_cal")
      )
      for (k in seq_len(nrow(neu))) {
         idx <- m_neu[k]
         cells$actual_claims[idx] <- cells$actual_claims[idx] + 1
         cells$actual_gross[idx] <- cells$actual_gross[idx] +
            actual_neu[k, 1L]
      }
   }
   cells$active <- cells$expected > 0 | cells$actual_claims > 0
   if (!any(cells$active)) {
      stop("Keine aktive IBNR-Zelle fuer die Abdeckungsauswertung.",
           call. = FALSE)
   }
   active <- cells[cells$active, , drop = FALSE]
   ids <- active$cell_id
   actual <- list(
      count = matrix(active$actual_claims, ncol = 1L,
                     dimnames = list(ids, as.character(backtest_year))),
      gross = matrix(active$actual_gross, ncol = 1L,
                     dimnames = list(ids, as.character(backtest_year)))
   )
   meta <- data.frame(
      Claim_id = ids,
      Origin_year = as.integer(active$Origin_year),
      Exit_reserve_class = rep(NA_integer_, length(ids)),
      Large_since = as.integer(active$Large_since),
      Dev_year_of_growing_large =
         as.integer(active$Dev_year_of_growing_large),
      stringsAsFactors = FALSE
   )

   zeilen <- list()
   detail <- list()
   for (m in methods) {
      run <- runs[[m]]
      coh <- run$ibnr_cohorts
      if (is.null(coh) || as.integer(coh$year) != backtest_year) {
         stop("IBNR-Kohorten des Laufs fehlen.", call. = FALSE)
      }
      detail[[m]] <- list()
      for (v in views) {
         arr_all <- coh$series[[v]]
         idx <- match(ids, dimnames(arr_all)[[1L]])
         if (anyNA(idx)) {
            stop("IBNR-Zellen der Laeufe stimmen nicht ueberein.",
                 call. = FALSE)
         }
         sim <- arr_all[idx, , , drop = FALSE]
         dimnames(sim)[[1L]] <- ids
         dimnames(sim)[[2L]] <- as.character(backtest_year)
         attr(sim, "large_claims_list") <- meta
         cov <- distribution_coverage(
            sim, actual[[v]], levels = levels, groups = groups,
            include_overall = TRUE
         )
         detail[[m]][[v]] <- cov
         gesamt <- cov[cov$group == "overall" & cov$level == "all", ,
                       drop = FALSE]
         if (nrow(gesamt) != 1L) {
            stop("Overall-Zeile der Abdeckung fehlt.", call. = FALSE)
         }
         zeile <- gesamt[, setdiff(names(gesamt), c("group", "level")),
                         drop = FALSE]
         rownames(zeile) <- NULL
         zeile$actual_total <- as.numeric(sum(actual[[v]]))
         zeile$sim_mean_total <- as.numeric(
            mean(colSums(matrix(sim, nrow = length(ids))))
         )
         zeile <- cbind(
            data.frame(count_method = m, view = v, stringsAsFactors = FALSE),
            zeile
         )
         zeilen[[length(zeilen) + 1L]] <- zeile
      }
   }
   coverage <- do.call(rbind, zeilen)
   rownames(coverage) <- NULL

   ov <- runs[[1L]]$count_model$overdispersion
   auto_method <- if (is.na(ov$dispersion)) {
      "deterministic"
   } else if (isTRUE(ov$overdispersed) && isTRUE(ov$alpha > 0)) {
      "negbin"
   } else {
      "poisson"
   }
   list(
      coverage = coverage,
      coverage_detail = detail,
      cells = cells,
      actual = actual,
      valuation_year = as.integer(valuation_year),
      backtest_year = as.integer(backtest_year),
      n = as.integer(n),
      seed = seed,
      seed_range = c(seed, seed + n - 1L),
      count_seed = runs[[1L]]$count_seed,
      methods = methods,
      views = views,
      levels = levels,
      groups = groups,
      alpha_method = alpha_method,
      cell_pooling = cell_pooling,
      cell_pool_width = cell_pool_width,
      auto_method = auto_method,
      count_model = runs[[1L]]$count_model,
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                             units = "secs")),
      note = paste(
         "Abdeckung der M6-Zaehlschicht auf IBNR-Zellen, die im backtest_year",
         "gross werden (Pseudo-Schaeden je Origin_year x",
         "Dev_year_of_growing_large; aktive Zellen mit expected > 0 oder",
         "Ist-Schaeden); count = Anzahl, gross = Bruttoschaden. Keine",
         "Default-Aenderung; Beispieldaten, keine Kalibrierung auf",
         "Realbestaenden."
      )
   )
}

# --- Kalibrierungs-/Diagnosebericht und synthetische Kalibrierung ---
# sicr_count_calibration_diagnostic() vergleicht Varianten der
# Ueberdispersionspruefung (dispersion_alpha), Zellbuendelung (cell_pooling,
# cell_pool_width) und des alpha-Schaetzers (alpha_method) sowie die
# Zaehlmethoden (deterministic, poisson, negbin, bootstrap) mit der
# M3-Verteilungsabdeckung. data_origin muss ausdruecklich angegeben werden;
# es wird kein Default geaendert.
# sicr_m6_synthetic_calibration() kalibriert Ueberdispersionspruefung,
# Zellbuendelung und alpha-Schaetzer auf synthetischen NB2-/Poisson-Daten mit
# bekanntem alpha (Ablehnungsrate/Groesse, Bias/RMSE) und validiert die
# praediktive Abdeckung (M3 distribution_coverage()) gegen die bekannte
# Wahrheit.

.m6_check_data_origin <- function(data_origin) {
   if (is.null(data_origin) || !is.character(data_origin) ||
       length(data_origin) != 1L || is.na(data_origin) ||
       !(data_origin %in% c("synthetic", "example", "real"))) {
      stop("data_origin muss ausdruecklich 'synthetic', 'example' oder 'real' sein.",
           call. = FALSE)
   }
   data_origin
}

.m6_default_variants <- function() {
   list(
      baseline = list(alpha_method = "moments", cell_pooling = "none",
                      cell_pool_width = 1L, dispersion_alpha = 0.05),
      alpha_mle = list(alpha_method = "mle", cell_pooling = "none",
                       cell_pool_width = 1L, dispersion_alpha = 0.05),
      dispersion_alpha_0_10 = list(alpha_method = "moments",
                                   cell_pooling = "none",
                                   cell_pool_width = 1L,
                                   dispersion_alpha = 0.10),
      pooling_w2 = list(alpha_method = "moments",
                        cell_pooling = "origin_cohort",
                        cell_pool_width = 2L, dispersion_alpha = 0.05),
      pooling_w3 = list(alpha_method = "moments",
                        cell_pooling = "origin_cohort",
                        cell_pool_width = 3L, dispersion_alpha = 0.05),
      mle_pooling_w2 = list(alpha_method = "mle",
                            cell_pooling = "origin_cohort",
                            cell_pool_width = 2L, dispersion_alpha = 0.05)
   )
}

.m6_normalise_variants <- function(variants) {
   if (is.null(variants)) return(.m6_default_variants())
   if (!is.list(variants) || !length(variants)) {
      stop("variants muss eine nicht-leere benannte Liste sein.",
           call. = FALSE)
   }
   if (is.null(names(variants)) || any(!nzchar(names(variants))) ||
       anyDuplicated(names(variants))) {
      stop("variants braucht eindeutige, nicht-leere Namen.", call. = FALSE)
   }
   out <- lapply(names(variants), function(nm) {
      v <- variants[[nm]]
      if (!is.list(v)) {
         stop("Variante '", nm, "' muss eine Liste sein.", call. = FALSE)
      }
      unbekannt <- setdiff(names(v),
                           c("alpha_method", "cell_pooling",
                             "cell_pool_width", "dispersion_alpha"))
      if (length(unbekannt)) {
         stop("Unbekannte Felder in Variante '", nm, "': ",
              paste(unbekannt, collapse = ", "), call. = FALSE)
      }
      am <- if (is.null(v$alpha_method)) "moments" else v$alpha_method
      if (!is.character(am) || length(am) != 1L || is.na(am) ||
          !(am %in% c("moments", "mle"))) {
         stop("alpha_method in Variante '", nm,
              "' muss 'moments' oder 'mle' sein.", call. = FALSE)
      }
      cp <- if (is.null(v$cell_pooling)) "none" else v$cell_pooling
      if (!is.character(cp) || length(cp) != 1L || is.na(cp) ||
          !(cp %in% c("none", "origin_cohort"))) {
         stop("cell_pooling in Variante '", nm,
              "' muss 'none' oder 'origin_cohort' sein.", call. = FALSE)
      }
      cw <- if (is.null(v$cell_pool_width)) 2L else v$cell_pool_width
      cw <- .m6_int_scalar(cw, "cell_pool_width", min = 1L)
      if (cp == "none") cw <- 1L
      da <- if (is.null(v$dispersion_alpha)) 0.05 else v$dispersion_alpha
      da <- .m6_num_scalar(da, "dispersion_alpha")
      if (da <= 0 || da >= 1) {
         stop("dispersion_alpha muss im Bereich (0, 1) liegen.",
              call. = FALSE)
      }
      list(alpha_method = am, cell_pooling = cp,
           cell_pool_width = cw, dispersion_alpha = da)
   })
   names(out) <- names(variants)
   out
}

.m6_calibration_decision_template <- function(topic_evidence) {
   vorlage <- list(
      overdispersion_check = list(
         list("Pearson-Ueberdispersionspruefung mit dispersion_alpha = 0.05 und die bestehende 'auto'-Regel als Default beibehalten; Schwellen je Bestand nur ueber diese Diagnose kalibrieren.", TRUE, FALSE),
         list("Alternative dispersion_alpha (z. B. 0.10) als optionale Sensitivitaet je Bestand zulassen, Default 0.05 unveraendert; erst nach Realbestand-Validierung.", FALSE, FALSE),
         list("Ueberdispersionsschwelle oder 'auto'-Regel global als Default aendern; erst nach Realbestand-Validierung und Owner-Freigabe.", FALSE, TRUE)
      ),
      cell_pooling = list(
         list("Paperkonforme Zellbasis (cell_pooling = 'none', Breite 1) als Default beibehalten; Buendelung bleibt optionale Variante.", TRUE, FALSE),
         list("Zellbuendelung (cell_pooling = 'origin_cohort' mit Breite) je Bestand ueber diese Diagnose waehlen, Default 'none' unveraendert; erst nach Realbestand-Validierung.", FALSE, FALSE),
         list("Zellbuendelung global als Default setzen; erst nach Realbestand-Validierung und Owner-Freigabe.", FALSE, TRUE)
      ),
      alpha_estimator = list(
         list("Momentenschaetzer (alpha_method = 'moments') als Default beibehalten; MLE bleibt optionale Variante.", TRUE, FALSE),
         list("alpha-MLE (alpha_method = 'mle') je Bestand ueber diese Diagnose waehlen, Default 'moments' unveraendert; erst nach Realbestand-Validierung.", FALSE, FALSE),
         list("alpha-MLE global als Default setzen; erst nach Realbestand-Validierung und Owner-Freigabe.", FALSE, TRUE)
      ),
      count_layer_method = list(
         list("Paperkonforme deterministische Fassung als Standard beibehalten; Zaehlschicht (Poisson/NB2/Bootstrap) bleibt optionale, explizit gewaehlte Huelle.", TRUE, FALSE),
         list("Zaehlmethode (Poisson, NB2 oder nichtparametrischer O/E-Bootstrap) je Bestand ueber diese Diagnose waehlen, Default unveraendert; erst nach Realbestand-Validierung.", FALSE, FALSE),
         list("Zaehlschicht/'auto' global als Default setzen; erst nach Realbestand-Validierung und Owner-Freigabe.", FALSE, TRUE)
      )
   )
   optionen <- c("A", "B", "C")
   zeilen <- list()
   for (topic in names(vorlage)) {
      ev <- topic_evidence[topic_evidence$topic == topic, , drop = FALSE]
      best_variant <- if (nrow(ev) == 1L) ev$best_variant[1L] else NA_character_
      best_method <- if (nrow(ev) == 1L) ev$best_method[1L] else NA_character_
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
            evidence_variant = best_variant,
            evidence_method = best_method,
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

sicr_count_calibration_diagnostic <- function(base,
                                              valuation_year = NULL,
                                              n = 5L,
                                              seed = 12345L,
                                              count_seed = NULL,
                                              variants = NULL,
                                              levels = c(0.5, 0.9, 0.95),
                                              groups = c("origin_year",
                                                         "dev_year"),
                                              views = c("count", "gross"),
                                              data_origin = NULL,
                                              portfolio_label = NULL,
                                              progress = FALSE) {
   data_origin <- .m6_check_data_origin(data_origin)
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
   varianten <- .m6_normalise_variants(variants)
   start_time <- Sys.time()
   laeufe <- list()
   coverage_liste <- list()
   modell_liste <- list()
   detail <- list()
   for (nm in names(varianten)) {
      v <- varianten[[nm]]
      cal <- sicr_count_layer_calibration(
         base,
         valuation_year = valuation_year,
         n = n,
         seed = seed,
         count_seed = count_seed,
         dispersion_alpha = v$dispersion_alpha,
         alpha_method = v$alpha_method,
         cell_pooling = v$cell_pooling,
         cell_pool_width = v$cell_pool_width,
         levels = levels,
         groups = groups,
         views = views,
         progress = progress
      )
      laeufe[[nm]] <- cal
      coverage_liste[[nm]] <- cbind(
         data.frame(variant = nm,
                    alpha_method = v$alpha_method,
                    cell_pooling = v$cell_pooling,
                    cell_pool_width = v$cell_pool_width,
                    dispersion_alpha = v$dispersion_alpha,
                    stringsAsFactors = FALSE),
         cal$coverage
      )
      o <- cal$count_model$overdispersion
      modell_liste[[nm]] <- data.frame(
         variant = nm,
         alpha_method = v$alpha_method,
         cell_pooling = v$cell_pooling,
         cell_pool_width = v$cell_pool_width,
         dispersion_alpha = v$dispersion_alpha,
         n_cells = o$n_cells,
         n_cells_positive = o$n_cells_positive,
         n_estimation_cells = o$n_estimation_cells,
         df = o$df,
         chi2 = o$chi2,
         dispersion = o$dispersion,
         p_value = o$p_value,
         overdispersed = o$overdispersed,
         alpha_moments_raw = o$alpha_moments_raw,
         alpha_moments = o$alpha_moments,
         alpha_mle = o$alpha_mle,
         alpha_raw = o$alpha_raw,
         alpha = o$alpha,
         negbin_size = o$size,
         loglik_poisson = o$loglik_poisson,
         loglik_mle = o$loglik_mle,
         auto_method = cal$auto_method,
         methods = paste(cal$methods, collapse = ";"),
         bootstrap_n_cells = cal$count_model$bootstrap$n_cells,
         bootstrap_ratio_mean = cal$count_model$bootstrap$ratio_mean,
         bootstrap_ratio_sd = cal$count_model$bootstrap$ratio_sd,
         stringsAsFactors = FALSE
      )
      detail[[nm]] <- cal$coverage_detail
   }
   coverage <- do.call(rbind, coverage_liste)
   rownames(coverage) <- NULL
   models <- do.call(rbind, modell_liste)
   rownames(models) <- NULL

   coverage_cols <- grep("^coverage_", names(coverage), value = TRUE)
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
      data.frame(
         n_rows = nrow(z),
         coverage_error = cov_err,
         pit_error = pit_err,
         score = cov_err + pit_err,
         mean_crps = mean(z$crps_mean),
         stringsAsFactors = FALSE
      )
   }

   ranking_list <- lapply(names(varianten), function(nm) {
      v <- varianten[[nm]]
      z <- coverage[coverage$variant == nm, , drop = FALSE]
      cbind(
         data.frame(variant = nm,
                    alpha_method = v$alpha_method,
                    cell_pooling = v$cell_pooling,
                    cell_pool_width = v$cell_pool_width,
                    dispersion_alpha = v$dispersion_alpha,
                    stringsAsFactors = FALSE),
         score_rows(z)
      )
   })
   ranking <- do.call(rbind, ranking_list)
   basis_name <- if ("baseline" %in% ranking$variant) {
      "baseline"
   } else {
      ranking$variant[1L]
   }
   basis_score <- ranking$score[ranking$variant == basis_name][1L]
   ranking$delta_score_vs_baseline <- ranking$score - basis_score
   ranking$improves_baseline <- ifelse(
      is.finite(ranking$delta_score_vs_baseline),
      ranking$delta_score_vs_baseline < 0,
      NA
   )
   ranking$rank <- rank(ranking$score, ties.method = "first")
   ranking <- ranking[order(ranking$rank), , drop = FALSE]
   rownames(ranking) <- NULL

   method_liste <- list()
   for (nm in names(varianten)) {
      z <- coverage[coverage$variant == nm, , drop = FALSE]
      for (m in unique(z$count_method)) {
         for (v in unique(z$view)) {
            sub <- z[z$count_method == m & z$view == v, , drop = FALSE]
            if (!nrow(sub)) next
            cov_err <- mean(vapply(seq_along(coverage_cols), function(j) {
               mean(abs(sub[[coverage_cols[j]]] - erwartet[j]))
            }, numeric(1L)))
            pit_err <- mean(abs(sub$pit_mean - 0.5))
            method_liste[[length(method_liste) + 1L]] <- data.frame(
               variant = nm,
               count_method = m,
               view = v,
               n_rows = nrow(sub),
               coverage_error = cov_err,
               pit_error = pit_err,
               score = cov_err + pit_err,
               mean_crps = mean(sub$crps_mean),
               stringsAsFactors = FALSE
            )
         }
      }
   }
   ranking_method <- do.call(rbind, method_liste)
   rownames(ranking_method) <- NULL
   ranking_method$rank <- ave(
      ranking_method$score,
      ranking_method$variant, ranking_method$view,
      FUN = function(x) rank(x, ties.method = "first")
   )
   ranking_method$delta_score_vs_baseline_method <- NA_real_
   for (nm in names(varianten)) {
      for (v in unique(ranking_method$view)) {
         idx <- which(ranking_method$variant == nm &
                         ranking_method$view == v)
         if (!length(idx)) next
         det <- idx[ranking_method$count_method[idx] == "deterministic"]
         if (!length(det)) det <- idx[ranking_method$count_method[idx] == "poisson"]
         if (!length(det)) det <- idx[1L]
         basis <- ranking_method$score[det[1L]]
         ranking_method$delta_score_vs_baseline_method[idx] <-
            ranking_method$score[idx] - basis
      }
   }

   baseline_cfg <- varianten[[basis_name]]
   variant_evidence <- function(topic) {
      namen <- names(varianten)[vapply(names(varianten), function(nm) {
         v <- varianten[[nm]]
         if (nm == basis_name) return(FALSE)
         if (topic == "overdispersion_check") {
            return(!isTRUE(all.equal(v$dispersion_alpha,
                                     baseline_cfg$dispersion_alpha)))
         }
         if (topic == "cell_pooling") {
            return(v$cell_pooling != baseline_cfg$cell_pooling ||
                      v$cell_pool_width != baseline_cfg$cell_pool_width)
         }
         if (topic == "alpha_estimator") {
            return(v$alpha_method != baseline_cfg$alpha_method)
         }
         FALSE
      }, logical(1L))]
      if (!length(namen)) {
         row <- data.frame(
            n_variants = 0L,
            best_variant = NA_character_,
            best_score = NA_real_,
            baseline_score = basis_score,
            delta_score = NA_real_,
            improves_baseline = NA,
            best_mean_crps = NA_real_,
            stringsAsFactors = FALSE
         )
      } else {
         sub <- ranking[ranking$variant %in% namen, , drop = FALSE]
         best <- sub[which.min(sub$score), , drop = FALSE]
         delta <- best$score[1L] - basis_score
         row <- data.frame(
            n_variants = length(namen),
            best_variant = best$variant[1L],
            best_score = best$score[1L],
            baseline_score = basis_score,
            delta_score = delta,
            improves_baseline = if (is.finite(delta)) delta < 0 else NA,
            best_mean_crps = best$mean_crps[1L],
            stringsAsFactors = FALSE
         )
      }
      row
   }

   topic_defs <- list(
      overdispersion_check = list(
         current_default = paste(
            "Pearson-Ueberdispersionspruefung, dispersion_alpha = 0.05,",
            "'auto'-Regel (Poisson/NB2/deterministic)"
         ),
         method_based = FALSE
      ),
      cell_pooling = list(
         current_default = paste(
            "cell_pooling = 'none', cell_pool_width = 1",
            "(keine Buendelung, paperkonform)"
         ),
         method_based = FALSE
      ),
      alpha_estimator = list(
         current_default = "alpha_method = 'moments' (Momentenschaetzer)",
         method_based = FALSE
      ),
      count_layer_method = list(
         current_default = paste(
            "sicr deterministisch (Standard), Zaehlschicht",
            "(Poisson/NB2/nichtparametrischer O/E-Bootstrap) optional"
         ),
         method_based = TRUE
      )
   )

   method_topic <- NULL
   base_methods <- coverage[coverage$variant == basis_name, , drop = FALSE]
   if (nrow(base_methods)) {
      m_rows <- lapply(unique(base_methods$count_method), function(m) {
         z <- base_methods[base_methods$count_method == m, , drop = FALSE]
         cov_err <- mean(vapply(seq_along(coverage_cols), function(j) {
            mean(abs(z[[coverage_cols[j]]] - erwartet[j]))
         }, numeric(1L)))
         pit_err <- mean(abs(z$pit_mean - 0.5))
         data.frame(
            count_method = m,
            coverage_error = cov_err,
            pit_error = pit_err,
            score = cov_err + pit_err,
            mean_crps = mean(z$crps_mean),
            stringsAsFactors = FALSE
         )
      })
      m_table <- do.call(rbind, m_rows)
      m_table <- m_table[order(m_table$score), , drop = FALSE]
      m_base <- m_table$score[m_table$count_method == "deterministic"][1L]
      if (!is.finite(m_base)) {
         m_base <- m_table$score[1L]
      }
      m_best <- m_table[1L, , drop = FALSE]
      method_topic <- data.frame(
         n_variants = 1L,
         best_variant = basis_name,
         best_method = m_best$count_method[1L],
         best_score = m_best$score[1L],
         baseline_score = m_base,
         delta_score = m_best$score[1L] - m_base,
         improves_baseline = if (is.finite(m_best$score[1L] - m_base)) {
            (m_best$score[1L] - m_base) < 0
         } else {
            NA
         },
         best_mean_crps = m_best$mean_crps[1L],
         stringsAsFactors = FALSE
      )
   }

   calibration_status <- if (data_origin == "real") {
      "diagnose_realbestand"
   } else {
      "illustrativ"
   }
   topic_rows <- lapply(names(topic_defs), function(topic) {
      def <- topic_defs[[topic]]
      if (isTRUE(def$method_based)) {
         if (is.null(method_topic)) {
            ev <- data.frame(
               n_variants = 0L, best_variant = NA_character_,
               best_method = NA_character_, best_score = NA_real_,
               baseline_score = NA_real_, delta_score = NA_real_,
               improves_baseline = NA, best_mean_crps = NA_real_,
               stringsAsFactors = FALSE
            )
         } else {
            ev <- method_topic
         }
      } else {
         ev <- variant_evidence(topic)
         ev$best_method <- NA_character_
         ev <- ev[, c("n_variants", "best_variant", "best_method",
                      "best_score", "baseline_score", "delta_score",
                      "improves_baseline", "best_mean_crps")]
      }
      cbind(
         data.frame(topic = topic,
                    current_default = def$current_default,
                    evidence_status = calibration_status,
                    stringsAsFactors = FALSE),
         ev
      )
   })
   topic_evidence <- do.call(rbind, topic_rows)
   rownames(topic_evidence) <- NULL

   recommendation <- lapply(names(topic_defs), function(topic) {
      def <- topic_defs[[topic]]
      ev <- topic_evidence[topic_evidence$topic == topic, , drop = FALSE]
      empfehlung <- if (data_origin == "real") {
         "Paperkonforme Defaults beibehalten; beste Variante/Methode als Kandidat fuer die Owner-Entscheidung pruefen, keine automatische Uebernahme."
      } else {
         "Paperkonforme Defaults beibehalten; Diagnose auf Beispiel-/synthetischen Daten ist nur illustrativ, keine Default-Aenderung."
      }
      data.frame(
         topic = topic,
         current_default = def$current_default,
         best_variant = ev$best_variant[1L],
         best_method = ev$best_method[1L],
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
   decision_template <- .m6_calibration_decision_template(topic_evidence)

   limitation <- if (data_origin == "real") {
      paste(
         "Diagnose auf dem uebergebenen Realbestand; Gueltigkeit haengt von",
         "Zellanzahl, beobachteter Ueberdispersion, Exposure und",
         "Modellannahmen ab. Die Empfehlung ist eine Entscheidungsvorlage an",
         "den Owner und aendert keinen Default."
      )
   } else {
      paste(
         "Beispiel-/synthetische Daten aus dem Repository, keine Kalibrierung",
         "auf Realbestaenden; Ranking, Themenbelege und Empfehlung sind nur",
         "illustrativ und aendern keinen Default."
      )
   }
   dispersion_note <- paste(
      "Auf den Beispieldaten ist die Ueberdispersion nicht signifikant",
      "(alpha = 0), daher wird NB2 dort nicht automatisch gewaehlt; Groesse",
      "und Power der Ueberdispersionspruefung sowie Bias/RMSE der",
      "alpha-Schaetzer kalibriert sicr_m6_synthetic_calibration() auf",
      "synthetischen NB2-/Poisson-Daten mit bekanntem alpha."
   )
   bootstrap_note <- paste(
      "Der nichtparametrische multiplikative O/E-Bootstrap ist eine explizite",
      "Alternative und aendert die 'auto'-Wahl nicht; seine Abdeckung wird",
      "wie die der parametrischen Zaehlschicht mit der M3-Verteilung",
      "verglichen, nicht mit einer Default-Uebernahme."
   )
   limitations <- c(limitation, dispersion_note, bootstrap_note)

   erster <- laeufe[[1L]]
   metadata <- list(
      data_origin = data_origin,
      portfolio_label = portfolio_label,
      valuation_year = erster$valuation_year,
      backtest_year = erster$backtest_year,
      n = erster$n,
      seed = erster$seed,
      seed_range = erster$seed_range,
      count_seed = erster$count_seed,
      levels = erster$levels,
      groups = erster$groups,
      views = erster$views,
      variants = names(varianten),
      n_variants = length(varianten),
      calibration_status = calibration_status,
      default_changed = FALSE,
      note = paste(
         "M6-Kalibrierungs-/Diagnosebericht; Empfehlung ist eine",
         "Entscheidungsvorlage an den Owner, keine Default-Aenderung.",
         "Ranking-Score = coverage_error + pit_error (illustrativ)."
      )
   )

   list(
      coverage = coverage,
      coverage_detail = detail,
      ranking = ranking,
      ranking_method = ranking_method,
      models = models,
      topic_evidence = topic_evidence,
      recommendation = recommendation,
      decision_template = decision_template,
      recommended_variant = ranking$variant[1L],
      limitations = limitations,
      metadata = metadata,
      calibrations = laeufe,
      data_origin = data_origin,
      portfolio_label = portfolio_label,
      valuation_year = erster$valuation_year,
      backtest_year = erster$backtest_year,
      n = erster$n,
      seed = erster$seed,
      seed_range = erster$seed_range,
      count_seed = erster$count_seed,
      variants = varianten,
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                             units = "secs"))
   )
}

sicr_m6_synthetic_calibration <- function(alpha_values = c(0, 0.05, 0.1, 0.2),
                                          n_sim = 100L,
                                          n_orig = 6L,
                                          n_dev = 4L,
                                          exposure = 1000,
                                          factors = NULL,
                                          dispersion_levels = c(0.05, 0.10),
                                          cell_pool_widths = c(1L, 2L, 3L),
                                          alpha_methods = c("moments", "mle"),
                                          levels = c(0.5, 0.9, 0.95),
                                          n_predict = 100L,
                                          seed = 12345L) {
   if (!is.numeric(alpha_values) || !length(alpha_values) ||
       anyNA(alpha_values) || any(!is.finite(alpha_values)) ||
       any(alpha_values < 0)) {
      stop("alpha_values muss nichtnegative endliche Zahlen enthalten.",
           call. = FALSE)
   }
   alpha_values <- as.numeric(alpha_values)
   if (anyDuplicated(alpha_values)) {
      stop("alpha_values enthaelt Duplikate.", call. = FALSE)
   }
   n_sim <- .m6_int_scalar(n_sim, "n_sim", min = 1L)
   n_orig <- .m6_int_scalar(n_orig, "n_orig", min = 2L)
   n_dev <- .m6_int_scalar(n_dev, "n_dev", min = 2L)
   exposure <- .m6_num_scalar(exposure, "exposure")
   if (exposure <= 0) {
      stop("exposure muss positiv sein.", call. = FALSE)
   }
   if (is.null(factors)) {
      factors <- seq(0.5, 1.5, length.out = n_dev)
   }
   if (!is.numeric(factors) || length(factors) != n_dev || anyNA(factors) ||
       any(!is.finite(factors)) || any(factors <= 0)) {
      stop("factors braucht ", n_dev,
           " positive endliche Werte (einer je Abwicklungsjahr).",
           call. = FALSE)
   }
   factors <- as.numeric(factors)
   if (!is.numeric(dispersion_levels) || !length(dispersion_levels) ||
       anyNA(dispersion_levels) || any(!is.finite(dispersion_levels)) ||
       any(dispersion_levels <= 0 | dispersion_levels >= 1)) {
      stop("dispersion_levels muss Werte strikt zwischen 0 und 1 enthalten.",
           call. = FALSE)
   }
   dispersion_levels <- as.numeric(dispersion_levels)
   if (anyDuplicated(dispersion_levels)) {
      stop("dispersion_levels enthaelt Duplikate.", call. = FALSE)
   }
   if (!is.numeric(cell_pool_widths) || !length(cell_pool_widths) ||
       anyNA(cell_pool_widths) || any(!is.finite(cell_pool_widths)) ||
       any(cell_pool_widths != floor(cell_pool_widths)) ||
       any(cell_pool_widths < 1)) {
      stop("cell_pool_widths muss mindestens eine positive ganze Zahl enthalten.",
           call. = FALSE)
   }
   cell_pool_widths <- as.integer(cell_pool_widths)
   if (anyDuplicated(cell_pool_widths)) {
      stop("cell_pool_widths enthaelt Duplikate.", call. = FALSE)
   }
   if (!is.character(alpha_methods) || !length(alpha_methods) ||
       anyNA(alpha_methods) || anyDuplicated(alpha_methods) ||
       !all(alpha_methods %in% c("moments", "mle"))) {
      stop("alpha_methods darf nur moments und/oder mle enthalten.",
           call. = FALSE)
   }
   if (!is.numeric(levels) || !length(levels) || anyNA(levels) ||
       any(!is.finite(levels)) || any(levels <= 0 | levels >= 1)) {
      stop("levels muss Werte strikt zwischen 0 und 1 enthalten.",
           call. = FALSE)
   }
   levels <- as.numeric(levels)
   n_predict <- .m6_int_scalar(n_predict, "n_predict", min = 1L)
   if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
       !is.finite(seed)) {
      stop("seed muss eine endliche Zahl sein.", call. = FALSE)
   }
   seed <- as.integer(seed)

   had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
   old_seed <- if (had_seed) get(".Random.seed", envir = .GlobalEnv,
                                 inherits = FALSE) else NULL
   on.exit({
      if (had_seed) {
         assign(".Random.seed", old_seed, envir = .GlobalEnv)
      } else if (exists(".Random.seed", envir = .GlobalEnv,
                        inherits = FALSE)) {
         rm(".Random.seed", envir = .GlobalEnv)
      }
   }, add = TRUE)
   set.seed(seed)

   start_time <- Sys.time()
   n_cells <- n_orig * n_dev
   mu_mat <- matrix(exposure * rep(factors, each = n_orig),
                    nrow = n_orig, ncol = n_dev)
   mu_vec <- as.vector(mu_mat)
   cells_frame <- data.frame(
      Origin_year = rep(seq_len(n_orig), times = n_dev),
      Dev_year = rep(seq_len(n_dev), each = n_orig),
      Expected = mu_vec,
      stringsAsFactors = FALSE
   )
   width_labels <- ifelse(cell_pool_widths == 1L, "none", "origin_cohort")

   ueber_liste <- list()
   alpha_liste <- list()
   m3_liste <- list()

   for (a_idx in seq_along(alpha_values)) {
      alpha_true <- alpha_values[a_idx]
      n_w <- length(cell_pool_widths)
      n_m <- length(alpha_methods)
      n_l <- length(dispersion_levels)
      raw_arr <- array(NA_real_, c(n_sim, n_w, n_m))
      alpha_arr <- array(NA_real_, c(n_sim, n_w, n_m))
      rejection_arr <- array(FALSE, c(n_sim, n_w, n_l))
      dispersion_arr <- matrix(NA_real_, n_sim, n_w)
      p_arr <- matrix(NA_real_, n_sim, n_w)
      est_cells <- rep(NA_integer_, n_w)

      for (s in seq_len(n_sim)) {
         y <- if (alpha_true > 0) {
            stats::rnbinom(n_cells, mu = mu_vec, size = 1 / alpha_true)
         } else {
            stats::rpois(n_cells, lambda = mu_vec)
         }
         # Wie in ibnr_count_model() wird der Abwicklungsjahresfaktor aus
         # den historischen Zellen geschaetzt (hier je Abwicklungsjahr das
         # mittlere beobachtete Niveau); die Pearson-Statistik nutzt diese
         # gefittete Erwartung, nicht den bekannten DGP-Parameter.
         obs_mat <- matrix(as.integer(y), nrow = n_orig, ncol = n_dev)
         fit_mean <- colMeans(obs_mat)
         cells <- cells_frame
         cells$Expected <- rep(fit_mean, each = n_orig)
         cells$Observed <- as.integer(y)
         for (w in seq_len(n_w)) {
            st <- .m6_dispersion_stats(
               cells = cells,
               alpha_level = dispersion_levels[1L],
               alpha_method = "moments",
               cell_pooling = width_labels[w],
               cell_pool_width = cell_pool_widths[w]
            )
            dispersion_arr[s, w] <- st$dispersion
            p_arr[s, w] <- st$p_value
            est_cells[w] <- st$n_estimation_cells
            for (l in seq_len(n_l)) {
               rejection_arr[s, w, l] <- is.finite(st$p_value) &&
                  st$dispersion > 1 &&
                  st$p_value < dispersion_levels[l]
            }
            for (m in seq_len(n_m)) {
               if (alpha_methods[m] == "mle") {
                  raw <- st$alpha_mle
                  val <- max(0, raw)
               } else {
                  raw <- st$alpha_moments_raw
                  val <- st$alpha_moments
               }
               raw_arr[s, w, m] <- raw
               alpha_arr[s, w, m] <- val
            }
         }
      }
      for (w in seq_len(n_w)) {
         for (l in seq_len(n_l)) {
            ueber_liste[[length(ueber_liste) + 1L]] <- data.frame(
               alpha_true = alpha_true,
               truth = if (alpha_true == 0) "poisson" else "nb2",
               cell_pooling = width_labels[w],
               cell_pool_width = cell_pool_widths[w],
               dispersion_level = dispersion_levels[l],
               type = if (alpha_true == 0) "size" else "power",
               n_sim = n_sim,
               n_estimation_cells = est_cells[w],
               dispersion_mean = mean(dispersion_arr[, w], na.rm = TRUE),
               dispersion_sd = stats::sd(dispersion_arr[, w], na.rm = TRUE),
               p_value_mean = mean(p_arr[, w], na.rm = TRUE),
               n_rejected = sum(rejection_arr[, w, l], na.rm = TRUE),
               rejection_rate = mean(rejection_arr[, w, l], na.rm = TRUE),
               stringsAsFactors = FALSE
            )
         }
         for (m in seq_len(n_m)) {
            raw <- raw_arr[, w, m]
            val <- alpha_arr[, w, m]
            alpha_liste[[length(alpha_liste) + 1L]] <- data.frame(
               alpha_true = alpha_true,
               truth = if (alpha_true == 0) "poisson" else "nb2",
               cell_pooling = width_labels[w],
               cell_pool_width = cell_pool_widths[w],
               alpha_method = alpha_methods[m],
               n_sim = n_sim,
               alpha_raw_mean = mean(raw),
               alpha_raw_bias = mean(raw - alpha_true),
               alpha_raw_rmse = sqrt(mean((raw - alpha_true)^2)),
               alpha_mean = mean(val),
               alpha_sd = stats::sd(val),
               alpha_bias = mean(val - alpha_true),
               alpha_rmse = sqrt(mean((val - alpha_true)^2)),
               zero_share = mean(val == 0),
               stringsAsFactors = FALSE
            )
         }
      }

      # M3-Verteilungsabdeckung gegen bekannte Wahrheit (ein zukuenftiges
      # Zellbild je Replikation mit NB2-/Poisson-Wahrheit).
      rows <- n_sim * n_cells
      cell_ids <- paste0("R", rep(seq_len(n_sim), each = n_cells),
                         "_C", rep(seq_len(n_cells), times = n_sim))
      mu_rep <- rep(mu_vec, times = n_sim)
      actual <- matrix(
         if (alpha_true > 0) {
            stats::rnbinom(rows, mu = mu_rep, size = 1 / alpha_true)
         } else {
            stats::rpois(rows, lambda = mu_rep)
         },
         ncol = 1L,
         dimnames = list(cell_ids, "1")
      )
      meta <- data.frame(
         Claim_id = cell_ids,
         Origin_year = rep(cells_frame$Origin_year, times = n_sim),
         Exit_reserve_class = rep(NA_integer_, rows),
         Large_since = rep(cells_frame$Dev_year, times = n_sim),
         Dev_year_of_growing_large =
            rep(cells_frame$Dev_year, times = n_sim),
         stringsAsFactors = FALSE
      )
      modell_defs <- list(list(model = "poisson",
                               alpha_method = NA_character_,
                               cell_pooling = "none",
                               cell_pool_width = 1L,
                               alpha_vec = rep(0, n_sim)))
      for (w in seq_len(n_w)) {
         for (m in seq_len(n_m)) {
            modell_defs[[length(modell_defs) + 1L]] <- list(
               model = "negbin",
               alpha_method = alpha_methods[m],
               cell_pooling = width_labels[w],
               cell_pool_width = cell_pool_widths[w],
               alpha_vec = alpha_arr[, w, m]
            )
         }
      }
      for (md in modell_defs) {
         alpha_hat <- rep(md$alpha_vec, each = n_cells)
         alpha_draw <- rep(alpha_hat, times = n_predict)
         mu_draw <- rep(mu_rep, times = n_predict)
         draw <- stats::rpois(length(mu_draw), lambda = mu_draw)
         pos <- alpha_draw > 0
         if (any(pos)) {
            draw[pos] <- stats::rnbinom(
               sum(pos), mu = mu_draw[pos], size = 1 / alpha_draw[pos]
            )
         }
         pred <- matrix(draw, nrow = rows, ncol = n_predict)
         sim <- array(
            as.vector(pred),
            dim = c(rows, 1L, n_predict),
            dimnames = list(cell_ids, "1",
                            paste0("predict_", seq_len(n_predict)))
         )
         attr(sim, "large_claims_list") <- meta
         cov <- distribution_coverage(
            sim, actual, levels = levels, groups = "origin_year",
            include_overall = TRUE
         )
         gesamt <- cov[cov$group == "overall" & cov$level == "all", ,
                       drop = FALSE]
         if (nrow(gesamt) != 1L) {
            stop("Overall-Zeile der synthetischen Abdeckung fehlt.",
                 call. = FALSE)
         }
         zeile <- gesamt[, setdiff(names(gesamt), c("group", "level")),
                         drop = FALSE]
         rownames(zeile) <- NULL
         m3_liste[[length(m3_liste) + 1L]] <- cbind(
            data.frame(
               alpha_true = alpha_true,
               truth = if (alpha_true == 0) "poisson" else "nb2",
               model = md$model,
               alpha_method = md$alpha_method,
               cell_pooling = md$cell_pooling,
               cell_pool_width = md$cell_pool_width,
               n_sim = n_sim,
               n_cells_per_sim = n_cells,
               n_predict = n_predict,
               alpha_hat_mean = mean(alpha_hat),
               stringsAsFactors = FALSE
            ),
            zeile
         )
      }
   }
   overdispersion <- do.call(rbind, ueber_liste)
   rownames(overdispersion) <- NULL
   alpha_estimates <- do.call(rbind, alpha_liste)
   rownames(alpha_estimates) <- NULL
   m3_coverage <- do.call(rbind, m3_liste)
   rownames(m3_coverage) <- NULL

   metadata <- list(
      data_origin = "synthetic",
      alpha_values = alpha_values,
      n_sim = n_sim,
      n_orig = n_orig,
      n_dev = n_dev,
      n_cells = n_cells,
      exposure = exposure,
      factors = factors,
      dispersion_levels = dispersion_levels,
      cell_pool_widths = cell_pool_widths,
      alpha_methods = alpha_methods,
      levels = levels,
      n_predict = n_predict,
      seed = seed,
      calibration_status = "illustrativ",
      default_changed = FALSE,
      note = paste(
         "Synthetische NB2-/Poisson-Kalibrierung mit bekanntem alpha;",
         "Groesse/Power der Ueberdispersionspruefung, Bias/RMSE der",
         "alpha-Schaetzer und M3-Abdeckung gegen die bekannte Wahrheit.",
         "Keine Kalibrierung auf Realbestaenden, keine Default-Aenderung."
      )
   )
   list(
      overdispersion = overdispersion,
      alpha_estimates = alpha_estimates,
      m3_coverage = m3_coverage,
      metadata = metadata,
      elapsed_seconds = as.numeric(difftime(Sys.time(), start_time,
                                             units = "secs"))
   )
}
