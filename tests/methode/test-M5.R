library(testthat)
library(sicr)

source(file.path(Sys.getenv("AKTUAR_ROOT", "../.."), "methode", "M5.R"))

baue_m5_base <- function() {
   first_orig_year <- 1989L
   last_orig_year <- 2023L
   reserve_classes <- c(1, 200001, 400001, 700001, 1400001)
   list(
      claims_data = minimal_claims_data_xmpl,
      historic_indices = historic_indices_xmpl,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      threshold = 400000,
      expected_year_of_growing_large = 3,
      reserve_classes = reserve_classes,
      pool_of_annuities = minimal_pool_of_annuities_xmpl,
      index_year = 2022L,
      index_gross_future = 0.03,
      index_re_future = 0.02,
      years_for_pools = 2014:2023,
      years_for_ibnr_pools = 2014:2023,
      start_of_tail = 17,
      end_of_tail = 50,
      lower_outlier_limit = -Inf,
      upper_outlier_limit = Inf,
      exposure = exposure_xmpl,
      active_annuities = minimal_active_annuities_xmpl,
      age_shift = age_shift_xmpl,
      mortality = mortality_xmpl,
      reinsurance = reinsurance_xmpl
   )
}

test_that("M5: tail_factor_form() ist paperkonform und nichtlinear optional", {
   dev <- 1:60
   start <- 17L
   end <- 50L
   expect_equal(tail_factor_form(dev, start, end),
                sicr::tail_factor(dev, start, end))
   expect_equal(tail_factor_form(dev, start, end, form = "linear"),
                sicr::tail_factor(dev, start, end))
   expect_equal(tail_factor_form(dev, start, end, form = "power", shape = 1),
                sicr::tail_factor(dev, start, end))
   expect_equal(
      tail_factor_form(dev, start, end, form = "exponential", rate = 0),
      sicr::tail_factor(dev, start, end)
   )
   expect_equal(tail_factor_form(c(1, start - 1), start, end),
                c(1, 1))
   expect_equal(tail_factor_form(c(end + 1, end + 20), start, end),
                c(0, 0))
   expect_true(all(diff(tail_factor_form(dev, start, end,
                                         form = "power", shape = 2)) <= 0))
   expect_true(all(diff(tail_factor_form(dev, start, end,
                                         form = "exponential", rate = 1)) <= 0))
   mitte <- 25L
   lin <- tail_factor_form(mitte, start, end, form = "linear")
   expect_lt(tail_factor_form(mitte, start, end, form = "power", shape = 2),
             lin)
   expect_gt(tail_factor_form(mitte, start, end, form = "power", shape = 0.5),
             lin)
   expect_lt(tail_factor_form(mitte, start, end,
                              form = "exponential", rate = 1), lin)
   expect_gt(tail_factor_form(mitte, start, end,
                              form = "exponential", rate = -1), lin)

   expect_error(tail_factor_form("17", start, end), "numerisch")
   expect_error(tail_factor_form(dev, start, end, form = "foo"), "one of")
   expect_error(tail_factor_form(dev, start, end, form = "power",
                                 shape = 0), "shape")
   expect_error(tail_factor_form(dev, start, end, form = "exponential",
                                 rate = NA_real_), "rate")
   expect_error(tail_factor_form(dev, 2, 1), "end_of_tail")
})

test_that("M5: stress_mortality() skaliert Sterblichkeit und Altersverschiebung", {
   m <- data.frame(
      Gender = rep(c("m", "f"), each = 4),
      Age = rep(0:3, 2),
      Probability = rep(c(0.1, 0.2, 0.3, 1), 2),
      stringsAsFactors = FALSE
   )
   a <- data.frame(
      Gender = rep(c("m", "f"), each = 2),
      Birth_year = rep(c(1950L, 1960L), 2),
      Age_shift = rep(c(1L, 2L), 2),
      stringsAsFactors = FALSE
   )

   s0 <- stress_mortality(m, a)
   expect_equal(s0$mortality, m)
   expect_equal(s0$age_shift, a)

   s <- stress_mortality(m, a, age_shift_delta = -2L,
                         mortality_factor = 0.5)
   expect_equal(s$mortality$Probability, rep(c(0.05, 0.1, 0.15, 1), 2))
   expect_equal(s$age_shift$Age_shift, c(-1L, 0L, -1L, 0L))
   expect_true(all(tapply(s$mortality$Probability, s$mortality$Gender,
                          max) == 1))

   s2 <- stress_mortality(m, mortality_factor = 3)
   expect_equal(s2$mortality$Probability, rep(c(0.3, 0.6, 0.9, 1), 2))
   expect_null(s2$age_shift)

   # Faktor 5 kappt bereits mittlere, nicht-terminale Altersstufen (0.2*5 und
   # 0.3*5) auf 1; ohne die pmin(1, ...)-Kappung waere hier 1.5.
   s3 <- stress_mortality(m, mortality_factor = 5)
   expect_equal(s3$mortality$Probability, rep(c(0.5, 1, 1, 1), 2))

   nur_a <- stress_mortality(age_shift = a, age_shift_delta = 2L)
   expect_null(nur_a$mortality)
   expect_equal(nur_a$age_shift$Age_shift, c(3L, 4L, 3L, 4L))

   expect_error(stress_mortality(), "beide NULL")
   expect_error(stress_mortality(m, mortality_factor = 0), "positiv")
   expect_error(stress_mortality(m, age_shift_delta = 1.5), "ganze Zahl")
   expect_error(stress_mortality(m[, c("Gender", "Age")]), "fehlt")
   expect_error(stress_mortality(a[, c("Gender", "Birth_year")]), "fehlt")
   falsch <- m
   falsch$Probability[1] <- 1.5
   expect_error(stress_mortality(falsch), "\\[0, 1\\]")
})

test_that("M5: generation_table() erzeugt eine optionale Generationstafel", {
   m <- data.frame(
      Gender = rep(c("m", "f"), each = 3),
      Age = rep(0:2, 2),
      Probability = rep(c(0.1, 0.2, 1), 2),
      stringsAsFactors = FALSE
   )
   a <- data.frame(
      Gender = rep(c("m", "f"), each = 3),
      Birth_year = rep(c(1950L, 1960L, 1970L), 2),
      Age_shift = rep(c(4L, 2L, 0L), 2),
      stringsAsFactors = FALSE
   )

   basis <- generation_table(m, a)
   expect_equal(basis$mortality, m)
   expect_equal(basis$age_shift, a)
   expect_equal(generation_table(m, a, cohort_trend = 0,
                                 reference_year = 1950L)$age_shift, a)

   # Lineare Generationstafel: Referenzjahr bleibt unveraendert, juengere
   # Geburtsjahrgaenge reagieren staerker (negative Neigung = laengere
   # Rentenlaufzeit).
   long <- generation_table(m, a, cohort_trend = -0.1,
                            reference_year = 1960L)
   expect_equal(long$age_shift$Age_shift, rep(c(5L, 2L, -1L), 2))
   expect_equal(long$mortality, m)
   adverse <- generation_table(m, a, cohort_trend = 0.1,
                               reference_year = 1960L)
   expect_equal(adverse$age_shift$Age_shift, rep(c(3L, 2L, 1L), 2))
   expect_true(all(long$age_shift$Age_shift[1:3] ==
                      a$Age_shift + c(1, 0, -1)))
   expect_equal(which(long$age_shift$Birth_year == 1960L),
                which(long$age_shift$Age_shift == a$Age_shift))
   # Rundung auf ganze Jahre, wie von sicr intern erwartet.
   gerundet <- generation_table(m, a, cohort_trend = -0.07,
                                reference_year = 1960L)
   expect_type(gerundet$age_shift$Age_shift, "integer")
   expect_equal(gerundet$age_shift$Age_shift[3L], -1L)
   # Default-Referenzjahr ist die abgerundete Mitte des Geburtsjahresbereichs.
   ohne_ref <- generation_table(m, a, cohort_trend = -0.1)
   expect_equal(ohne_ref$age_shift, long$age_shift)

   expect_error(generation_table(m, NULL), "age_shift")
   expect_error(generation_table(m, a, cohort_trend = NA_real_), "cohort_trend")
   expect_error(generation_table(m, a, reference_year = 1960.5),
                "reference_year")
   expect_error(generation_table(m[, c("Gender", "Age")], a), "fehlt")
})

test_that("M5: vollstaendiges Rentenbeispiel belegt den Renten-Nachlauf", {
   # Vollständiger Rentenaufbau (Schaden, Pool, Mortalität, Age-Shift):
   # Schaden A tritt bei last_orig_year = 2010 in den Nachlauf (start_of_tail = 5,
   # end_of_tail = 10). Aus dem Nachlaufpool der Klasse 2 wird 2011 eine neue
   # Rente mit 1000 p.a., Eintritt 2009, Aktivierung im Nachlaufjahr Dev 6
   # gezogen. Mortalität q(85) = 1 laesst den vereinbarten Strom ueber das
   # Nachlaufende T = 10 hinaus laufen. sicr 1.1.1 multipliziert den gesamten
   # Strom mit tail_factor(6, 5, 10) = 5/6.
   first_orig_year <- 2006L
   last_orig_year <- 2010L
   threshold <- 1000
   reserve_classes <- c(1, 10000)
   claims_data <- data.frame(
      Claim_id = c(rep("A", 5), rep("B", 6)),
      Origin_year = c(rep(2006L, 5), rep(2005L, 6)),
      Calendar_year = c(2006:2010, 2005:2010),
      Cl_payment_cal = c(0, 0, 0, 0, 0, 0, 0, 0, 0, 100, 0),
      Cl_reserve = c(50000, 50000, 50000, 50000, 40000,
                     50000, 40000, 40000, 40000, 0, 0),
      An_payment_cal = 0,
      An_reserve = 0,
      stringsAsFactors = FALSE
   )
   pool_of_annuities <- data.frame(
      Claim_id = "B", Annuity_id = "1", Origin_year = 2005L,
      Calendar_year = 2009L, Entering_year = 2009L,
      Annuity_start = 2009L, Annuity_end = 0L,
      Birth_year = 1940L, Gender = "m", Annual_payment = 1000,
      Dynamic = 0, stringsAsFactors = FALSE
   )
   mortality <- data.frame(
      Gender = rep(c("m", "f"), each = 122),
      Age = rep(0:121, 2),
      Probability = rep(ifelse(0:121 == 85, 1, 0), 2)
   )
   age_shift <- do.call(rbind, lapply(c("m", "f"), function(g) {
      data.frame(Gender = g, Birth_year = 1900:2010, Age_shift = 0L)
   }))
   historic_indices <- data.frame(Calendar_year = 2000:2010,
                                  Index_gross = 0, Index_re = 0)
   indices <- add_transition_factor(
      expand_historic_indices(historic_indices, first_orig_year,
                              last_orig_year, 0, 0),
      index_year = 2010L
   )
   extended <- prepare_data(
      claims_data = claims_data, indices = indices, threshold = threshold,
      first_orig_year = first_orig_year, last_orig_year = last_orig_year,
      expected_year_of_growing_large = 1, reserve_classes = reserve_classes,
      pool_of_annuities = pool_of_annuities
   )
   pools <- generate_pools(
      extended_claims_data = extended, reserve_classes = reserve_classes,
      years_for_pools = 2005:2009, start_of_tail = 5, end_of_tail = 10,
      lower_outlier_limit = -Inf, upper_outlier_limit = Inf,
      pool_of_annuities = pool_of_annuities
   )
   tail_class2 <- pools[[2]][[3]]
   expect_equal(nrow(tail_class2), 1L)
   expect_equal(tail_class2$New_annuity_1, 1)
   expect_equal(tail_class2$Ind_cl_payment_cal, 100)
   expect_equal(tail_class2$Exit_reserve_class, 0)

   lcl <- generate_claims_list(extended, first_orig_year, last_orig_year)
   expect_equal(lcl$Claim_id, "A")
   expect_equal(lcl$Dev_year_since_large, 5L)
   history <- generate_history_per_claim(extended, "Cl_payment_cal",
                                         first_orig_year, last_orig_year)
   set.seed(1)
   sim <- sicr(
      n = 1L, large_claims_list = lcl, first_orig_year = first_orig_year,
      last_orig_year = last_orig_year, pools = pools, indices = indices,
      history = history, exposure = NULL,
      years_for_ibnr_pools = 2005:2009, active_annuities = NULL,
      age_shift = age_shift, mortality = mortality, reinsurance = NULL,
      seed = 1L, progress = FALSE, summary = FALSE, detailed_export = TRUE
   )

   tf <- tail_factor(6, 5, 10)
   expect_equal(tf, 5 / 6)
   payments <- generate_annuity_payments(
      annuities = pool_of_annuities, last_orig_year = last_orig_year,
      indices = indices, future_annuities = TRUE
   )
   probs <- generate_annuity_probabilities(
      annuities = pool_of_annuities, age_shift = age_shift,
      mortality = mortality
   )
   set.seed(1)
   rolled <- roll_out_annuity(payments[1, ], probs[1, ])
   strom <- sim["A", 1:130, "Future_annuities_payments"]
   expect_gt(max(which(rolled != 0)), 5L)
   expect_gt(max(which(strom != 0)), 5L)
   expect_equal(unname(strom), unname(rolled * tf), tolerance = 1e-8)
   expect_equal(sum(strom), sum(rolled) * tf, tolerance = 1e-8)
   expect_equal(sum(strom) / sum(rolled), 5 / 6, tolerance = 1e-12)
   # Auch die Schadenzahlung im Nachlauf wird mit dem Faktor des Ziehjahres
   # skaliert; die Rente traegt denselben einen Faktor fuer alle Jahre.
   expect_equal(sim["A", 1L, "Claim_payments"], 100 * tf, tolerance = 1e-8)
   expect_true(all(strom[6:130][rolled[6:130] > 0] > 0))

   # Sensitivitaetsvariante annuity_tail = "none": die Rente laeuft mit ihrem
   # eigenen Auszahlungsverlauf (Summe 17.000), die Schadenzahlung im Ziehjahr
   # behaelt den gemeinsamen Tail-Faktor (83,33). Default bleibt "shared".
   klein_base <- list(
      claims_data = claims_data, historic_indices = historic_indices,
      first_orig_year = first_orig_year, last_orig_year = last_orig_year,
      threshold = threshold, expected_year_of_growing_large = 1L,
      reserve_classes = reserve_classes,
      pool_of_annuities = pool_of_annuities,
      index_year = 2010L, index_gross_future = 0, index_re_future = 0,
      years_for_pools = 2005:2009, years_for_ibnr_pools = 2005:2009,
      start_of_tail = 5, end_of_tail = 10,
      lower_outlier_limit = -Inf, upper_outlier_limit = Inf,
      exposure = NULL, active_annuities = NULL,
      age_shift = age_shift, mortality = mortality, reinsurance = NULL
   )
   shared <- sicr_tail_scenario_run(klein_base, list(), n = 1L, seed = 1L)
   none <- sicr_tail_scenario_run(klein_base, list(annuity_tail = "none"),
                                  n = 1L, seed = 1L)
   expect_equal(shared$annuity_tail, "shared")
   expect_equal(none$annuity_tail, "none")
   expect_equal(shared$realisations$claim_payments, 100 * tf,
                tolerance = 1e-8)
   expect_equal(none$realisations$claim_payments, 100 * tf,
                tolerance = 1e-8)
   expect_equal(shared$realisations$future_annuities, sum(rolled) * tf,
                tolerance = 1e-8)
   expect_equal(none$realisations$future_annuities, sum(rolled),
                tolerance = 1e-8)
   expect_equal(none$realisations$future_annuities, 17000,
                tolerance = 1e-8)
   expect_equal(none$realisations$gross - shared$realisations$gross,
                sum(rolled) * (1 - tf), tolerance = 1e-8)
   expect_equal(none$realisations$claim_payments +
                   none$realisations$future_annuities,
                none$realisations$gross, tolerance = 1e-6)
   expect_equal(none$metrics$future_annuities_mean,
                none$realisations$future_annuities)

   # Auch mit nichtlinearer Schadentail-Form bleibt die Rente unverkaerzt;
   # die Schadenzahlung folgt der nichtlinearen Form.
   nl <- sicr_tail_scenario_run(
      klein_base,
      list(tail_form = "power", tail_shape = 2, annuity_tail = "none"),
      n = 1L, seed = 1L
   )
   tf_p <- tail_factor_form(6, 5, 10, form = "power", shape = 2)
   expect_equal(nl$realisations$claim_payments, 100 * tf_p,
                tolerance = 1e-8)
   expect_equal(nl$realisations$future_annuities, sum(rolled),
                tolerance = 1e-8)
   expect_error(sicr_tail_scenario_run(klein_base,
                                       list(annuity_tail = "foo")),
                "annuity_tail")
})

test_that("M5: sicr_tail_scenario_run() koppelt Seeds und Defaults bleiben linear", {
   base <- baue_m5_base()
   set.seed(999)
   vorher <- .Random.seed
   run <- sicr_tail_scenario_run(base, list(), n = 2L, seed = 77L)
   expect_equal(.Random.seed, vorher)
   expect_equal(run$tail_form, "linear")
   expect_equal(run$tail_shape, 1)
   expect_equal(run$tail_rate, 1)
   expect_equal(run$annuity_tail, "shared")
   expect_equal(run$n, 2L)
   expect_equal(run$seed_range, c(77L, 78L))
   expect_equal(run$realisations$seed, c(77L, 78L))
   expect_equal(run$realisations$net,
                run$realisations$gross - run$realisations$ceded)
   expect_equal(run$realisations$rv_share,
                run$realisations$ceded / run$realisations$gross)
   expect_equal(run$realisations$claim_payments +
                   run$realisations$active_annuities +
                   run$realisations$future_annuities +
                   run$realisations$ibnr,
                run$realisations$gross, tolerance = 1e-6)
   expect_equal(run$realisations$claim_payments +
                   run$realisations$active_annuities +
                   run$realisations$future_annuities,
                run$realisations$gross - run$realisations$ibnr,
                tolerance = 1e-6)
   expect_equal(run$metrics$gross_mean, mean(run$realisations$gross))
   expect_equal(run$metrics$gross_sd, sd(run$realisations$gross))
   expect_equal(run$metrics$gross_var,
                unname(quantile(run$realisations$gross, 0.95, type = 7)))
   expect_equal(run$metrics$rv_share_mean,
                mean(run$realisations$rv_share))
   expect_equal(run$metrics$ibnr_mean, mean(run$realisations$ibnr))

   m2 <- sicr_scenario_run(base, list(), n = 2L, seed = 77L)
   expect_equal(run$realisations[, c("realisation", "seed", "gross",
                                     "ceded", "net")],
                m2$realisations)
   expect_equal(run$metrics$gross_mean, m2$metrics$gross_mean)
   expect_equal(run$metrics$net_tvar, m2$metrics$net_tvar)

   base1 <- sicr_tail_scenario_run(base, list(), n = 1L, seed = 77L)
   linear <- sicr_tail_scenario_run(
      base, list(tail_form = "power", tail_shape = 1), n = 1L, seed = 77L
   )
   exp0 <- sicr_tail_scenario_run(
      base, list(tail_form = "exponential", tail_rate = 0), n = 1L, seed = 77L
   )
   expect_equal(linear$realisations$gross, base1$realisations$gross)
   expect_equal(exp0$realisations$gross, base1$realisations$gross)

   fast <- sicr_tail_scenario_run(
      base, list(tail_form = "power", tail_shape = 2), n = 1L, seed = 77L
   )
   expect_equal(fast$tail_form, "power")
   expect_equal(fast$tail_shape, 2)
   expect_false(isTRUE(all.equal(fast$realisations$gross,
                                 base1$realisations$gross)))

   long <- stress_mortality(base$mortality, base$age_shift,
                            mortality_factor = 0.8)
   run_long <- sicr_tail_scenario_run(
      base, list(mortality = long$mortality, age_shift = long$age_shift),
      n = 1L, seed = 77L
   )
   expect_equal(run_long$config$mortality, long$mortality)
   expect_false(isTRUE(all.equal(run_long$realisations$gross,
                                 base1$realisations$gross)))

   expect_error(sicr_tail_scenario_run(base, n = 0L), "mindestens")
   expect_error(sicr_tail_scenario_run(base, seed = NA_real_), "seed")
   expect_error(sicr_tail_scenario_run(base, list(unbekannt = 1)),
                "Unbekannte")
   expect_error(sicr_tail_scenario_run(base, list(tail_form = "foo")),
                "tail_form")
   expect_error(sicr_tail_scenario_run(base, list(tail_shape = 0)),
                "tail_shape")
   expect_error(sicr_tail_scenario_run(list(), list()), "config fehlt")
})

test_that("M5: sicr_tail_scenarios() und Szenario-Raster M/T/Tail/Sterblichkeit", {
   base <- baue_m5_base()
   grid <- sicr_tail_scenario_grid(base)
   expect_equal(names(grid),
                c("M_low", "M_high", "T_low", "T_high", "tail_fast",
                  "tail_slow", "tail_exponential", "annuity_tail_separate",
                  "age_shift_longevity", "age_shift_adverse",
                  "generation_longevity", "generation_adverse",
                  "mortality_longevity", "mortality_adverse"))
   expect_equal(grid$annuity_tail_separate$annuity_tail, "none")
   expect_equal(grid$M_low$start_of_tail, 15L)
   expect_equal(grid$M_high$start_of_tail, 19L)
   expect_equal(grid$T_low$end_of_tail, 40L)
   expect_equal(grid$T_high$end_of_tail, 60L)
   expect_equal(grid$tail_fast$tail_form, "power")
   expect_equal(grid$tail_fast$tail_shape, 2)
   expect_equal(grid$tail_slow$tail_shape, 0.5)
   expect_equal(grid$tail_exponential$tail_form, "exponential")
   expect_equal(grid$tail_exponential$tail_rate, 1)
   expect_equal(grid$age_shift_longevity$age_shift$Age_shift,
                base$age_shift$Age_shift - 2L)
   expect_equal(grid$age_shift_adverse$age_shift$Age_shift,
                base$age_shift$Age_shift + 2L)
   gen_long <- generation_table(base$mortality, base$age_shift,
                                cohort_trend = -0.05)
   gen_adv <- generation_table(base$mortality, base$age_shift,
                               cohort_trend = 0.05)
   expect_equal(grid$generation_longevity$age_shift$Age_shift,
                gen_long$age_shift$Age_shift)
   expect_equal(grid$generation_adverse$age_shift$Age_shift,
                gen_adv$age_shift$Age_shift)
   expect_false(identical(grid$generation_longevity$age_shift$Age_shift,
                          base$age_shift$Age_shift))
   expect_true(all(tapply(grid$mortality_longevity$mortality$Probability,
                          grid$mortality_longevity$mortality$Gender,
                          max) == 1))
   expect_true(all(grid$mortality_longevity$mortality$Probability <=
                      base$mortality$Probability |
                      grid$mortality_longevity$mortality$Age == 121L))
   expect_true(any(grid$mortality_adverse$mortality$Probability !=
                      base$mortality$Probability))

   set.seed(999)
   vorher <- .Random.seed
   res <- sicr_tail_scenarios(
      base,
      list(tail_fast = grid$tail_fast,
           mortality_longevity = grid$mortality_longevity),
      n = 1L, seed = 11L
   )
   expect_equal(.Random.seed, vorher)
   expect_equal(res$scenario,
                c("baseline", "tail_fast", "mortality_longevity"))
   expect_equal(attr(res, "seed_range"), c(11L, 11L))
   expect_equal(attr(res, "n"), 1L)
   expect_true(all(c("gross_mean", "rv_share_mean", "ceded_mean",
                     "net_mean", "ibnr_mean", "claim_mean",
                     "active_annuities_mean", "future_annuities_mean") %in%
                      names(res)))
   endlich <- setdiff(names(res), c("scenario", "gross_sd", "ceded_sd",
                                   "rv_share_sd", "net_sd"))
   expect_true(all(is.finite(as.matrix(res[, endlich]))))
   expect_equal(attr(res, "overrides")$tail_fast$tail_form, "power")
   real <- attr(res, "realisations")
   expect_equal(names(real), c("baseline", "tail_fast",
                               "mortality_longevity"))
   expect_false(isTRUE(all.equal(real$tail_fast$gross,
                                 real$baseline$gross)))

   tor <- sicr_tornado(res, metric = "gross_mean")
   expect_equal(nrow(tor), 2L)
   expect_false("baseline" %in% tor$scenario)
   expect_equal(attr(tor, "baseline_value"),
                res$gross_mean[res$scenario == "baseline"])
   tor_rv <- sicr_tornado(res, metric = "rv_share_mean")
   expect_equal(nrow(tor_rv), 2L)

   expect_error(sicr_tail_scenarios(base, list(baseline = list())),
                "reserviert")
   expect_error(sicr_tail_scenarios(base, list(), include_baseline = FALSE),
                "leer")
   expect_error(sicr_tail_scenario_grid(list()), "fehlt")
   ohne <- base
   ohne$mortality <- NULL
   ohne$age_shift <- NULL
   expect_error(sicr_tail_scenario_grid(ohne), "Sterblichkeit")
   expect_error(sicr_tail_scenario_grid(base, generation_trends = c(0.1, 0.2)),
                "generation_trends")
   expect_error(sicr_tail_scenario_grid(base, generation_trends = c(-0.1)),
                "generation_trends")
})

test_that("M5: Kalibrierungsauswertung vergleicht Szenarien mit M3-Diagnosen", {
   base <- baue_m5_base()
   vb <- .m5_vignette_base(base, 2022L)
   case <- .m5_build_case(vb, "linear", 1, 1)
   szenarien <- list(
      tail_fast = list(tail_form = "power", tail_shape = 2),
      annuity_none = list(annuity_tail = "none"),
      early_tail = list(start_of_tail = 5L, end_of_tail = 10L)
   )

   jahre <- 2020:2022
   paid <- matrix(0, 3, 3, dimnames = list(as.character(jahre),
                                           as.character(jahre)))
   reserved <- paid
   paid["2020", ] <- c(100, 50, 25)
   reserved["2020", ] <- c(300, 200, 100)
   paid["2021", ] <- c(0, 80, 40)
   reserved["2021", ] <- c(0, 240, 120)
   paid["2022", ] <- c(0, 0, 60)
   reserved["2022", ] <- c(0, 0, 180)

   set.seed(999)
   vorher <- .Random.seed
   res <- sicr_tail_scenario_calibration(
      base, scenarios = szenarien, n = 2L, seed = 12345L,
      valuation_year = 2022L,
      paid = paid, reserved = reserved, benchmarks = 0.10
   )
   expect_equal(.Random.seed, vorher)

   expect_true(is.list(res))
   expect_equal(res$valuation_year, 2022L)
   expect_equal(res$backtest_year, 2023L)
   expect_equal(res$seed_range, c(12345L, 12346L))
   expect_equal(names(res$overrides),
                c("baseline", "tail_fast", "annuity_none", "early_tail"))
   cov <- res$coverage
   expect_equal(unique(cov$scenario),
                c("baseline", "tail_fast", "annuity_none", "early_tail"))
   expect_equal(unique(cov$view),
                c("claims", "annuities", "gross", "rv"))
   expect_equal(nrow(cov), 16L)
   expect_true(all(c("coverage_50", "coverage_90", "coverage_95",
                     "pit_mean", "crps_mean", "delta_crps_mean") %in%
                      names(cov)))
   expect_equal(unique(cov$n_cells), NROW(case$large_claims_list))
   expect_equal(unique(cov$n_claims), NROW(case$large_claims_list))
   expect_true(all(res$coverage_detail$baseline$claims$group ==
                      "reserve_class" |
                      res$coverage_detail$baseline$claims$group ==
                      "origin_year" |
                      res$coverage_detail$baseline$claims$group ==
                      "dev_year" |
                      res$coverage_detail$baseline$claims$group == "overall"))
   basis <- cov[cov$scenario == "baseline", , drop = FALSE]
   expect_true(all(basis$delta_crps_mean == 0))
   expect_true(all(basis$delta_coverage_50 == 0))
   for (s in c("tail_fast", "annuity_none", "early_tail")) {
      for (v in res$views) {
         z <- cov[cov$scenario == s & cov$view == v, , drop = FALSE]
         b <- cov[cov$scenario == "baseline" & cov$view == v, ,
                  drop = FALSE]
         expect_equal(z$delta_coverage_95,
                      z$coverage_95 - b$coverage_95)
         expect_equal(z$delta_pit_mean,
                      z$pit_mean - b$pit_mean)
         expect_equal(z$delta_crps_mean,
                      z$crps_mean - b$crps_mean)
      }
   }

   # Ein starkes Override veraendert die Abdeckung nachweisbar; der Default
   # bleibt unveraendert.
   frueh <- cov[cov$scenario == "early_tail" & cov$view == "claims", ,
                drop = FALSE]
   basis_claims <- cov[cov$scenario == "baseline" & cov$view == "claims", ,
                       drop = FALSE]
   expect_false(isTRUE(all.equal(frueh$crps_mean,
                                 basis_claims$crps_mean)))
   expect_false(isTRUE(all.equal(frueh$coverage_50,
                                 basis_claims$coverage_50)))

   expect_equal(res$ultimate$summary,
                ultimate_backtest(paid, reserved, benchmarks = 0.10)$summary)
   expect_equal(res$ultimate_summary, res$ultimate$summary)
   expect_match(attr(res$ultimate, "benchmark_origin"), "Feuer, Sach")

   # Linearer Default der Szenario-Serie stimmt mit sicr_series() ueberein.
   serien <- .m5_variant_series(
      case, vb, list(form = "linear", shape = 1, rate = 1), "shared",
      n = 2L, seed = 77L, views = c("claims", "annuities", "gross", "rv")
   )
   gemeinsam <- list(
      n = 2L, large_claims_list = case$large_claims_list,
      first_orig_year = vb$first_orig_year,
      last_orig_year = vb$last_orig_year,
      pools = case$pools, indices = case$indices, history = case$history,
      exposure = NULL, years_for_ibnr_pools = NULL,
      active_annuities = vb$active_annuities,
      age_shift = vb$age_shift, mortality = vb$mortality,
      reinsurance = vb$reinsurance, seed = 77L, progress = FALSE
   )
   direkt_claims <- do.call(sicr_series,
                            c(gemeinsam, list(columns = "Claim_payments")))
   direkt_ann <- do.call(
      sicr_series,
      c(gemeinsam,
        list(columns = c("Active_annuities_payments",
                         "Future_annuities_payments")))
   )
   direkt_rv <- do.call(sicr_series,
                        c(gemeinsam, list(columns = "Reinsurance_sum")))
   expect_equal(serien$claims, direkt_claims)
   expect_equal(serien$annuities, direkt_ann)
   expect_equal(serien$rv, direkt_rv)
   expect_equal(dim(serien$gross), dim(serien$claims))
   expect_equal(as.numeric(serien$gross),
                as.numeric(serien$claims + serien$annuities))

   # Ist-Matrizen des Vignettenfalls: Schadenzahlungen, Renten, brutto und RV.
   base_full <- base
   base_full$claims_data <- claims_data_xmpl
   base_full$pool_of_annuities <- pool_of_annuities_xmpl
   base_full$active_annuities <- active_annuities_xmpl
   vb_full <- .m5_vignette_base(base_full, 2022L)
   case_full <- .m5_build_case(vb_full, "linear", 1, 1)
   act <- .m5_vignette_actual(base_full, vb_full, case_full, 2023L)
   ids_full <- case_full$large_claims_list$Claim_id
   expect_equal(act$claims,
                actual_payments_matrix(base_full$claims_data, ids_full,
                                       2023L, columns = "Cl_payment_cal"))
   expect_equal(act$annuities,
                actual_payments_matrix(base_full$claims_data, ids_full,
                                       2023L, columns = "An_payment_cal"))
   expect_equal(act$gross, act$claims + act$annuities)
   expect_equal(sum(act$claims), 9326314, tolerance = 1)
   expect_equal(sum(act$annuities), 1148289, tolerance = 1)
   expect_equal(sum(act$rv), 1005092, tolerance = 1)
   expect_gt(sum(act$rv), 0)

   # Ohne Baseline bleiben die Delta-Spalten NA; Eingaben werden geprueft.
   ohne <- sicr_tail_scenario_calibration(
      base, scenarios = list(tail_fast = list(tail_form = "power")),
      n = 1L, seed = 3L, valuation_year = 2022L, views = "claims",
      include_baseline = FALSE
   )
   expect_equal(nrow(ohne$coverage), 1L)
   expect_true(all(is.na(ohne$coverage$delta_crps_mean)))
   expect_null(ohne$ultimate)
   expect_error(sicr_tail_scenario_calibration(
      base, scenarios = list(), include_baseline = FALSE
   ), "leer")
   expect_error(sicr_tail_scenario_calibration(
      base, scenarios = list(baseline = list())
   ), "reserviert")
   expect_error(sicr_tail_scenario_calibration(
      base, scenarios = list(x = list(last_orig_year = 2020L))
   ), "Bewertungsjahre")
   expect_error(sicr_tail_scenario_calibration(
      base, scenarios = list(x = list(first_orig_year = 2000L))
   ), "Datenbasis")
   expect_error(sicr_tail_scenario_calibration(
      base, scenarios = list(x = list(claims_data = base$claims_data))
   ), "Datenbasis")
   expect_error(sicr_tail_scenario_calibration(
      base, scenarios = list(x = list(unbekannt = 1))
   ), "Unbekannte")
   expect_error(sicr_tail_scenario_calibration(
      base, scenarios = list(x = list()), valuation_year = 2023L
   ), "last_orig_year")
   expect_error(sicr_tail_scenario_calibration(
      base, scenarios = list(x = list()), views = "foo"
   ), "views")
   expect_error(sicr_tail_scenario_calibration(
      base, scenarios = list(x = list()), paid = paid
   ), "gemeinsam")
})

test_that("M5: Zeitreihe ueber Bewertungsstichtage und Versionssaetze", {
   base <- baue_m5_base()
   jahre <- 2020:2022
   paid <- matrix(0, 3, 3, dimnames = list(as.character(jahre),
                                           as.character(jahre)))
   reserved <- paid
   paid["2020", ] <- c(100, 50, 25)
   reserved["2020", ] <- c(300, 200, 100)
   paid["2021", ] <- c(0, 80, 40)
   reserved["2021", ] <- c(0, 240, 120)
   paid["2022", ] <- c(0, 0, 60)
   reserved["2022", ] <- c(0, 0, 180)
   specs <- list(
      s1 = list(valuation_year = 2021L,
                base_overrides = list(index_year = 2021L),
                package_version = "1.1.1"),
      s2 = list(valuation_year = 2022L,
                base_overrides = list(index_year = 2022L),
                package_version = "1.1.1"),
      s3 = list(valuation_year = 2022L,
                base_overrides = list(index_year = 2022L),
                package_version = "1.1.1-alt"),
      s4 = list(valuation_year = 2022L,
                base_overrides = list(index_year = 2022L),
                package_version = "1.1.1-alt", scenarios = list())
   )

   set.seed(999)
   vorher <- .Random.seed
   res <- sicr_tail_scenario_timeseries(
      base, specs,
      scenarios = list(tail_fast = list(tail_form = "power", tail_shape = 2)),
      n = 1L, seed = 12345L, views = "claims",
      paid = paid, reserved = reserved, benchmarks = 0.10
   )
   expect_equal(.Random.seed, vorher)
   expect_true(is.list(res))
   expect_equal(res$n, 1L)
   expect_equal(res$seed, 12345L)
   expect_equal(res$seed_range, c(12345L, 12345L))
   expect_equal(res$drift_tolerance, 0.05)
   expect_equal(res$views, "claims")
   expect_true(res$elapsed_seconds >= 0)
   expect_equal(names(res$coverage_detail), c("s1", "s2", "s3", "s4"))
   expect_equal(vapply(res$specs, `[[`, character(1), "label"),
                c("s1", "s2", "s3", "s4"))
   expect_equal(vapply(res$specs, `[[`, logical(1), "has_scenarios"),
                c(FALSE, FALSE, FALSE, TRUE))

   cov <- res$coverage
   expect_equal(nrow(cov), 7L)
   expect_equal(unique(cov$version_set), c("s1", "s2", "s3", "s4"))
   expect_equal(unique(cov$scenario[cov$version_set == "s4"]), "baseline")
   expect_equal(unique(cov$package_version),
                c("1.1.1", "1.1.1-alt"))
   expect_equal(unique(cov$valuation_year), c(2021L, 2022L))
   expect_equal(unique(cov$backtest_year), c(2022L, 2023L))
   expect_true(all(c("version_set", "package_version", "valuation_year",
                     "backtest_year", "scenario", "view",
                     "prev_version_set", "drift_coverage_50",
                     "drift_pit_mean", "drift_crps_mean", "drift_crps_rel",
                     "drift_hint", "drift_detail") %in% names(cov)))
   expect_true(all(is.na(cov$prev_version_set[cov$version_set == "s1"])))
   expect_true(all(is.na(cov$drift_hint[cov$version_set == "s1"])))
   expect_true(all(is.na(cov$drift_detail[cov$version_set == "s1"])))

   for (sc in c("baseline", "tail_fast")) {
      jetzt <- cov[cov$version_set == "s2" & cov$scenario == sc, ,
                   drop = FALSE]
      vor <- cov[cov$version_set == "s1" & cov$scenario == sc, ,
                 drop = FALSE]
      expect_equal(jetzt$prev_version_set, "s1")
      expect_equal(jetzt$drift_coverage_50,
                   jetzt$coverage_50 - vor$coverage_50)
      expect_equal(jetzt$drift_coverage_90,
                   jetzt$coverage_90 - vor$coverage_90)
      expect_equal(jetzt$drift_coverage_95,
                   jetzt$coverage_95 - vor$coverage_95)
      expect_equal(jetzt$drift_pit_mean, jetzt$pit_mean - vor$pit_mean)
      expect_equal(jetzt$drift_crps_mean,
                   jetzt$crps_mean - vor$crps_mean)
      expect_equal(jetzt$drift_crps_rel,
                   (jetzt$crps_mean - vor$crps_mean) / abs(vor$crps_mean))
      erwartet <- abs(jetzt$drift_coverage_50) > 0.05 ||
         abs(jetzt$drift_coverage_90) > 0.05 ||
         abs(jetzt$drift_coverage_95) > 0.05 ||
         abs(jetzt$drift_pit_mean) > 0.05 ||
         abs(jetzt$drift_crps_rel) > 0.05
      expect_equal(jetzt$drift_hint, erwartet)
      if (erwartet) {
         expect_true(nzchar(jetzt$drift_detail))
      } else {
         expect_equal(jetzt$drift_detail, "")
      }
   }

   s3 <- cov[cov$version_set == "s3", , drop = FALSE]
   expect_true(all(s3$prev_version_set == "s2"))
   expect_true(all(s3$drift_coverage_50 == 0))
   expect_true(all(s3$drift_pit_mean == 0))
   expect_true(all(s3$drift_crps_mean == 0))
   expect_true(all(s3$drift_crps_rel == 0))
   expect_true(all(!s3$drift_hint))
   expect_true(all(s3$drift_detail == ""))

   s4 <- cov[cov$version_set == "s4", , drop = FALSE]
   expect_equal(nrow(s4), 1L)
   expect_equal(s4$prev_version_set, "s3")
   expect_equal(s4$drift_crps_mean, 0)
   expect_false(s4$drift_hint)
   expect_equal(s4$drift_detail, "")

   expect_true(all(c("drift_tolerance", "n", "seed_range", "note") %in%
                      names(attributes(cov))))
   expect_equal(attr(cov, "drift_tolerance"), 0.05)
   expect_equal(attr(cov, "n"), 1L)
   expect_equal(attr(cov, "seed_range"), c(12345L, 12345L))
   expect_match(attr(cov, "note"), "Drift")
   expect_match(attr(cov, "note"), "Signifikanzaussage")

   runs <- res$runs
   expect_equal(nrow(runs), 4L)
   expect_equal(runs$version_set, c("s1", "s2", "s3", "s4"))
   expect_equal(runs$package_version,
                c("1.1.1", "1.1.1", "1.1.1-alt", "1.1.1-alt"))
   expect_equal(runs$valuation_year, c(2021L, 2022L, 2022L, 2022L))
   expect_equal(runs$backtest_year, c(2022L, 2023L, 2023L, 2023L))
   expect_equal(runs$n_scenarios, c(2L, 2L, 2L, 1L))
   expect_true(all(runs$n == 1L))
   expect_true(all(runs$seed_start == 12345L))
   expect_true(all(runs$seed_end == 12345L))

   ult <- res$ultimate
   df_ult <- ultimate_backtest(paid, reserved, benchmarks = 0.10)$series
   expect_equal(nrow(ult), 4L)
   expect_equal(ult$version_set, c("s1", "s2", "s3", "s4"))
   expect_equal(ult$portfolio, rep("portfolio", 4L))
   expect_equal(ult$valuation_year, c(2021L, 2022L, 2022L, 2022L))
   expect_equal(ult$backtest_year, c(2022L, 2023L, 2023L, 2023L))
   expect_equal(ult$metric[1],
                df_ult$metric[df_ult$valuation_year == 2021L])
   expect_equal(ult$metric[2],
                df_ult$metric[df_ult$valuation_year == 2022L])
   expect_true(is.na(ult$prev_version_set[1]))
   expect_true(is.na(ult$drift_hint[1]))
   expect_equal(ult$prev_version_set[2:4], c("s1", "s2", "s3"))
   expect_equal(ult$drift_metric[2], ult$metric[2] - ult$metric[1])
   expect_equal(ult$drift_hint[2], abs(ult$drift_metric[2]) > 0.05)
   expect_true(all(ult$drift_metric[3:4] == 0))
   expect_true(all(!ult$drift_hint[3:4]))
   expect_true(all(ult$drift_detail[3:4] == ""))
})

test_that("M5: Zeitreihe validiert specs und Eingaben", {
   base <- baue_m5_base()
   specs_ok <- list(a = list(valuation_year = 2022L,
                             base_overrides = list(index_year = 2022L)))
   expect_error(sicr_tail_scenario_timeseries(base, list()),
                "nicht-leer")
   expect_error(sicr_tail_scenario_timeseries(
      base, list(list(valuation_year = 2022L))
   ), "benannt")
   expect_error(sicr_tail_scenario_timeseries(
      base, list(a = list(valuation_year = 2022L),
                 a = list(valuation_year = 2022L))
   ), "eindeutig")
   expect_error(sicr_tail_scenario_timeseries(
      base, list(list(label = "", valuation_year = 2022L))
   ), "label")
   expect_error(sicr_tail_scenario_timeseries(base, list(a = list())),
                "valuation_year")
   expect_error(sicr_tail_scenario_timeseries(
      base, list(a = list(valuation_year = 2022.5))
   ), "ganze Zahl")
   expect_error(sicr_tail_scenario_timeseries(
      base, list(a = list(valuation_year = 2022L, foo = 1))
   ), "Unbekannte Angabe")
   expect_error(sicr_tail_scenario_timeseries(
      base, list(a = list(valuation_year = 2022L,
                          base_overrides = list(foo = 1)))
   ), "Unbekannte Parameter")
   expect_error(sicr_tail_scenario_timeseries(
      base, list(a = list(valuation_year = 2022L,
                          base_overrides = list(index_year = 2022L),
                          package_version = ""))
   ), "package_version")
   expect_error(sicr_tail_scenario_timeseries(
      base, specs_ok, n = 0L
   ), "mindestens")
   expect_error(sicr_tail_scenario_timeseries(
      base, specs_ok, drift_tolerance = 0
   ), "positiv")
   expect_error(sicr_tail_scenario_timeseries(
      base, specs_ok, drift_tolerance = NA_real_
   ), "endliche Zahl")
   expect_error(sicr_tail_scenario_timeseries(
      base, specs_ok, progress = NA
   ), "TRUE oder FALSE")
   expect_error(sicr_tail_scenario_calibration(
      base, scenarios = list(), n = 1L, valuation_year = 2022L,
      progress = NA
   ), "TRUE oder FALSE")
   expect_error(sicr_tail_scenario_run(
      base, n = 1L, progress = NA
   ), "TRUE oder FALSE")

   res <- sicr_tail_scenario_timeseries(
      base,
      list(list(label = "nur_label", valuation_year = 2022L,
                base_overrides = list(index_year = 2022L))),
      scenarios = list(), n = 1L, seed = 7L, views = "claims"
   )
   expect_equal(unique(res$coverage$version_set), "nur_label")
   expect_equal(unique(res$coverage$package_version),
                as.character(utils::packageVersion("sicr")))
   expect_null(res$ultimate)
   expect_true(all(is.na(res$coverage$prev_version_set)))
   expect_true(all(is.na(res$coverage$drift_hint)))
   eq <- res$specs[[1L]]
   expect_equal(eq$label, "nur_label")
   expect_equal(eq$valuation_year, 2022L)
   expect_false(eq$has_scenarios)
   expect_equal(res$seed_range, c(7L, 7L))
})

test_that("M5: Kalibrierungsdiagnose liefert Ranking, Themenbelege und Entscheidungsvorlage", {
   base <- baue_m5_base()
   base$index_year <- 2020L
   gen <- generation_table(base$mortality, base$age_shift, cohort_trend = -0.05)
   szenarien <- list(
      tail_fast = list(tail_form = "power", tail_shape = 2),
      annuity_none = list(annuity_tail = "none"),
      generation = list(age_shift = gen$age_shift)
   )
   jahre <- 2020:2022
   paid <- matrix(0, 3, 3, dimnames = list(as.character(jahre),
                                           as.character(jahre)))
   reserved <- paid
   paid["2020", ] <- c(100, 50, 25)
   reserved["2020", ] <- c(300, 200, 100)
   paid["2021", ] <- c(0, 80, 40)
   reserved["2021", ] <- c(0, 240, 120)
   paid["2022", ] <- c(0, 0, 60)
   reserved["2022", ] <- c(0, 0, 180)

   set.seed(999)
   vorher <- .Random.seed
   res <- sicr_tail_calibration_diagnostic(
      base,
      scenarios = szenarien,
      n = 1L,
      seed = 12345L,
      valuation_year = 2020L,
      horizons = 2L,
      views = c("claims", "annuities"),
      groups = "origin_year",
      paid = paid,
      reserved = reserved,
      benchmarks = 0.10,
      data_origin = "example",
      portfolio_label = "minimal"
   )
   expect_equal(.Random.seed, vorher)
   expect_true(is.list(res))
   expect_equal(res$data_origin, "example")
   expect_equal(res$portfolio_label, "minimal")
   expect_equal(res$valuation_year, 2020L)
   expect_equal(res$backtest_year, 2021L)
   expect_equal(res$backtest_years, c(2021L, 2022L))
   expect_equal(res$horizons, 2L)
   expect_equal(res$calibration$horizons, 2L)
   expect_equal(res$calibration$backtest_years, c(2021L, 2022L))
   expect_equal(attr(res$coverage, "horizons"), 2L)
   expect_equal(attr(res$coverage, "backtest_years"), c(2021L, 2022L))

   expect_equal(res$metadata$data_origin, "example")
   expect_equal(res$metadata$portfolio_label, "minimal")
   expect_equal(res$metadata$horizons, 2L)
   expect_equal(res$metadata$backtest_years, c(2021L, 2022L))
   expect_equal(res$metadata$n_scenarios, 4L)
   expect_equal(res$metadata$calibration_status, "illustrativ")
   expect_false(res$metadata$default_changed)
   expect_match(res$metadata$note, "Entscheidungsvorlage")
   expect_length(res$limitations, 2L)
   expect_match(res$limitations[1L], "Beispiel")
   expect_match(res$limitations[2L], "Mehrjahres-Horizont 2")

   cov <- res$coverage
   expect_equal(unique(cov$scenario),
                c("baseline", "tail_fast", "annuity_none", "generation"))
   expect_equal(unique(cov$view), c("claims", "annuities"))
   expect_equal(nrow(cov), 8L)
   expect_equal(unique(cov$n_cells), 2L * unique(cov$n_claims))
   expect_equal(res$ultimate$summary,
                ultimate_backtest(paid, reserved, benchmarks = 0.10)$summary)
   expect_equal(res$ultimate_summary, res$ultimate$summary)

   ranking <- res$ranking
   expect_equal(ranking$scenario,
                c("baseline", "tail_fast", "annuity_none", "generation"))
   expect_equal(ranking$rank, 1:4)
   expect_equal(ranking$score, ranking$coverage_error + ranking$pit_error)
   expect_equal(ranking$delta_score_vs_baseline[1L], 0)
   expect_true(all(is.logical(ranking$improves_baseline)))
   expect_equal(res$recommended_scenario, ranking$scenario[1L])
   rv <- res$ranking_by_view
   expect_equal(nrow(rv), 8L)
   expect_equal(unique(rv$view), c("claims", "annuities"))
   expect_true(all(rv$rank_in_view %in% 1:4))

   tev <- res$topic_evidence
   expect_equal(tev$topic,
                c("tail_m_t_form", "annuity_tail", "mortality_generation"))
   expect_equal(tev$n_scenarios, c(1L, 1L, 1L))
   expect_equal(tev$best_scenario,
                c("tail_fast", "annuity_none", "generation"))
   expect_equal(tev$baseline_score, rep(ranking$score[1L], 3L))
   expect_equal(tev$evidence_status, rep("illustrativ", 3L))
   expect_match(tev$current_default[1L], "linear")
   expect_match(tev$current_default[2L], "shared")
   expect_match(tev$current_default[3L], "Generationstafel")

   rec <- res$recommendation
   expect_equal(nrow(rec), 3L)
   expect_equal(rec$topic, tev$topic)
   expect_equal(rec$best_scenario, tev$best_scenario)
   expect_true(all(!rec$default_change))
   expect_true(all(rec$decision_status == "owner_decision_required"))
   expect_true(all(rec$calibration_status == "illustrativ"))
   expect_true(all(rec$data_origin == "example"))
   expect_true(all(rec$portfolio_label == "minimal"))
   expect_match(rec$recommendation[1L], "Baseline")

   dt <- res$decision_template
   expect_equal(nrow(dt), 9L)
   expect_equal(unique(dt$topic), tev$topic)
   expect_equal(sum(dt$recommended), 3L)
   expect_true(all(dt$option[dt$recommended] == "A"))
   expect_equal(sum(dt$default_change), 3L)
   expect_true(all(dt$option[dt$default_change] == "C"))
   expect_equal(sum(dt$requires_real_validation), 6L)
   expect_true(all(dt$requires_real_validation == (dt$option != "A")))
   expect_true(all(dt$status == "owner_decision_required"))
   expect_true(all(dt$evidence_status == "illustrativ"))
   expect_equal(dt$evidence_scenario[dt$topic == "annuity_tail"],
                rep("annuity_none", 3L))

   expect_error(sicr_tail_calibration_diagnostic(
      base, scenarios = szenarien, n = 1L, valuation_year = 2020L
   ), "data_origin")
   expect_error(sicr_tail_calibration_diagnostic(
      base, scenarios = szenarien, n = 1L, valuation_year = 2020L,
      data_origin = "falsch"
   ), "data_origin")
   expect_error(sicr_tail_calibration_diagnostic(
      base, scenarios = szenarien, n = 1L, valuation_year = 2020L,
      data_origin = "example", portfolio_label = ""
   ), "portfolio_label")
   expect_error(sicr_tail_calibration_diagnostic(
      base, scenarios = szenarien, n = 1L, valuation_year = 2020L,
      data_origin = "example", horizons = 0L
   ), "mindestens")
   expect_error(sicr_tail_calibration_diagnostic(
      base, scenarios = szenarien, n = 1L, valuation_year = 2020L,
      data_origin = "example", horizons = 251L
   ), "hoechstens 250")
   expect_error(sicr_tail_scenario_calibration(
      base, scenarios = list(), valuation_year = 2022L, horizons = 2L
   ), "horizons")
})

test_that("M5: Kalibrierungsdiagnose kennzeichnet Realbestand und fehlende Themen", {
   base <- baue_m5_base()
   base$index_year <- 2020L
   res <- sicr_tail_calibration_diagnostic(
      base,
      scenarios = list(tail_fast = list(tail_form = "power", tail_shape = 2)),
      n = 1L,
      seed = 7L,
      valuation_year = 2020L,
      horizons = 1L,
      views = "claims",
      include_baseline = FALSE,
      data_origin = "real",
      portfolio_label = "Testbestand"
   )
   expect_equal(res$metadata$data_origin, "real")
   expect_equal(res$metadata$calibration_status, "diagnose_realbestand")
   expect_false(res$metadata$default_changed)
   expect_equal(res$metadata$n_scenarios, 1L)
   expect_equal(res$backtest_years, 2021L)
   expect_match(res$limitations[1L], "Realbestand")
   expect_match(res$limitations[2L], "Ein-Jahres-Horizont")
   expect_equal(res$ranking$scenario, "tail_fast")
   expect_true(all(is.na(res$ranking$delta_score_vs_baseline)))
   expect_true(all(is.na(res$ranking$improves_baseline)))
   tev <- res$topic_evidence
   expect_equal(tev$n_scenarios, c(1L, 0L, 0L))
   expect_equal(tev$best_scenario[1L], "tail_fast")
   expect_true(all(is.na(tev$best_scenario[2:3])))
   expect_true(all(is.na(tev$delta_score)))
   expect_equal(tev$evidence_status, rep("diagnose_realbestand", 3L))
   expect_true(all(!res$recommendation$default_change))
   expect_equal(res$recommendation$calibration_status,
                rep("diagnose_realbestand", 3L))
   expect_equal(res$decision_template$evidence_status,
                rep("diagnose_realbestand", 9L))
   expect_true(all(is.na(
      res$decision_template$evidence_scenario[res$decision_template$topic !=
                                                  "tail_m_t_form"]
   )))
   expect_equal(res$decision_template$evidence_scenario[
      res$decision_template$topic == "tail_m_t_form"
   ], rep("tail_fast", 3L))
})
