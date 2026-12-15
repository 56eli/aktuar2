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
      cells = cells,
      estimation_cells = estimation,
      n_cells = nrow(cells),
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
   for (i in seq_len(n)) {
      if (progress) {
         cat(sprintf("\r%d of %d (%d%%)", i, n, as.integer(100 * i / n)))
         utils::flush.console()
      }
      ibnr_list_i <- sicr::ibnr_transform2dataframe(counts[, , i])
      lauf <- sicr::sicr
      env <- new.env(parent = asNamespace("sicr"))
      env$prepare_ibnr <- .m6_make_prepare(ibnr_list_i, ibnr_pools)
      environment(lauf) <- env
      sim <- lauf(
         n = 1L,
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
         seed = seed - 1L + i,
         progress = FALSE,
         summary = FALSE
      )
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
