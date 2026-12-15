#!/usr/bin/env Rscript
# Beispiel- und Messlauf zu M4 (Poolstabilitaet: spaete IBNR-Jahre buendeln,
# Mindestpoolgroesse, gekuerzte Historien pruefen).
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_m4.R [minimal|full] [n]
# Vergleicht die unveraenderten IBNR-Pools mit gruppierten Varianten
# (group_from, min_pool_size), schreibt Poolgroessen und Wirkung auf Best
# Estimate/Verteilung nach ergebnisse/, schaetzt das Jahr des Grosswerdens
# aus den vollen Jahrgaengen (3.2.7) und prueft den Beitrag gekuerzter
# Historien.
suppressPackageStartupMessages(library(sicr))
args <- commandArgs(trailingOnly = TRUE)
datensatz <- if (length(args) >= 1L) args[[1L]] else "minimal"
n <- if (length(args) >= 2L) as.integer(args[[2L]]) else {
   if (datensatz == "minimal") 10L else 5L
}
if (!datensatz %in% c("minimal", "full")) {
   stop("datensatz muss 'minimal' oder 'full' sein.", call. = FALSE)
}
if (is.na(n) || n < 1L) stop("n muss eine positive ganze Zahl sein.", call. = FALSE)

root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "M2.R"))
source(file.path(root, "methode", "M4.R"))

first_orig_year <- 1989L
last_orig_year <- 2023L
reserve_classes <- c(1, 200001, 400001, 700001, 1400001)
if (datensatz == "minimal") {
   claims_data <- minimal_claims_data_xmpl
   pool_annuities <- minimal_pool_of_annuities_xmpl
   active_annuities <- minimal_active_annuities_xmpl
} else {
   claims_data <- claims_data_xmpl
   pool_annuities <- pool_of_annuities_xmpl
   active_annuities <- active_annuities_xmpl
}

base <- list(
   claims_data = claims_data,
   historic_indices = historic_indices_xmpl,
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year,
   threshold = 400000,
   expected_year_of_growing_large = 3,
   reserve_classes = reserve_classes,
   pool_of_annuities = pool_annuities,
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
   active_annuities = active_annuities,
   age_shift = age_shift_xmpl,
   mortality = mortality_xmpl,
   reinsurance = reinsurance_xmpl
)
fall <- sicr_scenario_build(base)
dir.create("ergebnisse", showWarnings = FALSE)

varianten <- list(
   baseline = list(),
   group_from_7 = list(group_from = 7L),
   min_pool_size_5 = list(min_pool_size = 5L),
   group_from_7_min_pool_size_5 = list(group_from = 7L, min_pool_size = 5L),
   side_min_pool_size_5 = list(min_pretail_tail_pool_size = 5L),
   side_min_pool_size_10 = list(min_pretail_tail_pool_size = 10L),
   all_min_pool_size_5 = list(min_pool_size = 5L,
                              min_pretail_tail_pool_size = 5L)
)

risikokennzahlen <- function(x, level = 0.95) {
   q <- as.numeric(stats::quantile(x, probs = c(0.5, level), names = FALSE,
                                   type = 7))
   tail_wert <- x[x >= q[2L]]
   c(mean = mean(x),
     sd = if (length(x) > 1L) stats::sd(x) else NA_real_,
     median = q[1L],
     var = q[2L],
     tvar = if (length(tail_wert)) mean(tail_wert) else q[2L])
}

pool_tabellen <- list()
pretail_pool_tabellen <- list()
tail_pool_tabellen <- list()
pretail_summary_tabellen <- list()
tail_summary_tabellen <- list()
side_uebersicht_tabellen <- list()
effekt_tabellen <- list()
for (nm in names(varianten)) {
   opt <- varianten[[nm]]
   grp <- ibnr_pool_groups(
      large_claims_list = fall$large_claims_list,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      exposure = exposure_xmpl,
      years_for_ibnr_pools = base$years_for_ibnr_pools,
      min_pool_size = opt$min_pool_size,
      group_from = opt$group_from
   )
   if (nm == "baseline" || !is.null(opt$min_pool_size) ||
       !is.null(opt$group_from)) {
      g <- grp$groups
      g$variant <- nm
      pool_tabellen[[nm]] <- g[, c("variant", "dev_year", "pool_n",
                                   "expected_claims", "group_id",
                                   "group_first_dev_year",
                                   "group_last_dev_year",
                                   "group_pool_n", "group_expected_claims",
                                   "min_expected_origin", "sample_n",
                                   "excluded_by_origin")]
   }
   side_grp <- pretail_tail_pool_groups(
      pools = fall$pools,
      min_pool_size = opt$min_pretail_tail_pool_size
   )
   side_min <- opt$min_pretail_tail_pool_size
   if (nm == "baseline" || !is.null(side_min)) {
      pt <- side_grp$pretail
      pt$variant <- nm
      pretail_pool_tabellen[[nm]] <- pt[, c("variant",
                                            setdiff(names(pt), "variant"))]
      tt <- side_grp$tail
      tt$variant <- nm
      tail_pool_tabellen[[nm]] <- tt[, c("variant",
                                         setdiff(names(tt), "variant"))]
      ps <- side_grp$pretail_summary
      ps$variant <- nm
      pretail_summary_tabellen[[nm]] <- ps[, c("variant",
                                                setdiff(names(ps), "variant"))]
      ts <- side_grp$tail_summary
      ts$variant <- nm
      tail_summary_tabellen[[nm]] <- ts[, c("variant",
                                            setdiff(names(ts), "variant"))]
      ps_real <- ps$n_eff[ps$has_real]
      ts_real <- ts$n_eff[ts$has_real]
      side_uebersicht_tabellen[[nm]] <- data.frame(
         variant = nm,
         min_pretail_tail_pool_size =
            if (is.null(side_min)) NA_integer_ else as.integer(side_min),
         pretail_groups = nrow(ps),
         pretail_groups_multi_dev = sum(ps$n_dev_years > 1L),
         pretail_groups_empty = sum(!ps$has_real),
         pretail_groups_below_min = if (is.null(side_min)) NA_integer_ else sum(ps$n_eff < side_min),
         pretail_n_eff_min_real = if (length(ps_real)) min(ps_real) else NA_integer_,
         pretail_n_eff_median_real = if (length(ps_real)) stats::median(ps_real) else NA_real_,
         pretail_n_eff_max_real = if (length(ps_real)) max(ps_real) else NA_integer_,
         tail_groups = nrow(ts),
         tail_groups_multi_class = sum(ts$n_classes > 1L),
         tail_groups_empty = sum(!ts$has_real),
         tail_groups_below_min = if (is.null(side_min)) NA_integer_ else sum(ts$n_eff < side_min),
         tail_n_eff_min_real = if (length(ts_real)) min(ts_real) else NA_integer_,
         tail_n_eff_median_real = if (length(ts_real)) stats::median(ts_real) else NA_real_,
         tail_n_eff_max_real = if (length(ts_real)) max(ts_real) else NA_integer_,
         stringsAsFactors = FALSE
      )
   }

   s <- grp$summary
   nichtleer <- s$pool_n[s$pool_n > 0L]
   nutzbar <- grp$groups$sample_n[grp$groups$expected_claims > 0L]
   if (nm == "baseline" || !is.null(opt$min_pool_size) ||
       !is.null(opt$group_from)) {
      pool_tabellen[[paste0(nm, "_summary")]] <- data.frame(
         variant = nm,
         group_from = if (is.null(opt$group_from)) NA_integer_ else opt$group_from,
         min_pool_size = if (is.null(opt$min_pool_size)) NA_integer_ else opt$min_pool_size,
         n_dev_years = nrow(g),
         n_groups = nrow(s),
         n_groups_multi_dev = sum(s$n_dev_years > 1L),
         n_groups_nonempty = sum(s$pool_n > 0L),
         n_groups_empty = sum(s$pool_n == 0L),
         n_groups_below_min = if (is.null(opt$min_pool_size)) NA_integer_ else sum(s$pool_n < opt$min_pool_size),
         pool_n_min_nonempty = if (length(nichtleer)) min(nichtleer) else NA_integer_,
         pool_n_median_nonempty = if (length(nichtleer)) stats::median(nichtleer) else NA_real_,
         pool_n_max = if (length(nichtleer)) max(nichtleer) else NA_integer_,
         n_pool_claims = sum(g$pool_n),
         n_expected_claims = sum(g$expected_claims),
         sample_n_min_expected = if (length(nutzbar)) min(nutzbar) else NA_integer_,
         sample_n_median_expected = if (length(nutzbar)) stats::median(nutzbar) else NA_real_,
         sample_n_max_expected = if (length(nutzbar)) max(nutzbar) else NA_integer_,
         n_excluded_by_origin = sum(g$excluded_by_origin),
         stringsAsFactors = FALSE
      )
   }

   zeit <- system.time({
      realisierungen <- lapply(seq_len(n), function(i) {
         sim <- sicr_pool_stability(
            n = 1L,
            large_claims_list = fall$large_claims_list,
            first_orig_year = first_orig_year,
            last_orig_year = last_orig_year,
            pools = fall$pools,
            indices = fall$indices,
            history = fall$history,
            exposure = exposure_xmpl,
            years_for_ibnr_pools = base$years_for_ibnr_pools,
            active_annuities = active_annuities,
            age_shift = age_shift_xmpl,
            mortality = mortality_xmpl,
            reinsurance = reinsurance_xmpl,
            seed = 12345L + i - 1L,
            progress = FALSE,
            summary = FALSE,
            detailed_export = FALSE,
            min_pool_size = opt$min_pool_size,
            group_from = opt$group_from,
            min_pretail_tail_pool_size = opt$min_pretail_tail_pool_size
         )
         ibnr_rows <- seq.int(NROW(fall$large_claims_list) + 1L,
                              dim(sim)[1L])
         gross <- sum(sim[, , "Gross_sum"])
         ceded <- sum(sim[, , "Reinsurance_sum"])
         list(gross = gross,
              ibnr = sum(sim[ibnr_rows, , "Gross_sum"]),
              ceded = ceded,
              net = gross - ceded)
      })
   })
   d <- data.frame(
      gross = vapply(realisierungen, `[[`, numeric(1), "gross"),
      ibnr = vapply(realisierungen, `[[`, numeric(1), "ibnr"),
      ceded = vapply(realisierungen, `[[`, numeric(1), "ceded"),
      net = vapply(realisierungen, `[[`, numeric(1), "net")
   )
   gs <- risikokennzahlen(d$gross)
   ib <- risikokennzahlen(d$ibnr)
   ns <- risikokennzahlen(d$net)
   effekt_tabellen[[nm]] <- data.frame(
      variant = nm,
      group_from = if (is.null(opt$group_from)) NA_integer_ else opt$group_from,
      min_pool_size = if (is.null(opt$min_pool_size)) NA_integer_ else opt$min_pool_size,
      min_pretail_tail_pool_size = if (is.null(side_min)) NA_integer_ else as.integer(side_min),
      n = n,
      gross_mean = gs[["mean"]],
      gross_sd = gs[["sd"]],
      gross_var = gs[["var"]],
      gross_tvar = gs[["tvar"]],
      ibnr_mean = ib[["mean"]],
      net_mean = ns[["mean"]],
      net_var = ns[["var"]],
      net_tvar = ns[["tvar"]],
      elapsed_seconds = zeit[["elapsed"]],
      stringsAsFactors = FALSE
   )
}

# 3.2.7: Jahr des Grosswerdens aus den vollstaendigen Jahrgaengen schaetzen
# und die Wirkung der geschaetzten Large_since fuer gekuerzte Historien messen.
growth_data <- prepare_data_growing_large(
   claims_data = base$claims_data,
   indices = fall$indices,
   threshold = base$threshold,
   first_orig_year = first_orig_year,
   last_orig_year = last_orig_year,
   reserve_classes = reserve_classes,
   pool_of_annuities = pool_annuities,
   method = "median"
)
growth_est <- attr(growth_data, "growing_large_estimate")
growth_pools <- sicr::generate_pools(
   extended_claims_data = growth_data,
   reserve_classes = reserve_classes,
   years_for_pools = base$years_for_pools,
   start_of_tail = base$start_of_tail,
   end_of_tail = base$end_of_tail,
   lower_outlier_limit = base$lower_outlier_limit,
   upper_outlier_limit = base$upper_outlier_limit,
   pool_of_annuities = pool_annuities
)
growth_lcl <- sicr::generate_claims_list(growth_data, first_orig_year,
                                         last_orig_year)
growth_history <- sicr::generate_history_per_claim(
   growth_data, "Cl_payment_cal", first_orig_year, last_orig_year
)
zeit_growth <- system.time({
   growth_realisierungen <- lapply(seq_len(n), function(i) {
      sim <- sicr_pool_stability(
         n = 1L,
         large_claims_list = growth_lcl,
         first_orig_year = first_orig_year,
         last_orig_year = last_orig_year,
         pools = growth_pools,
         indices = fall$indices,
         history = growth_history,
         exposure = exposure_xmpl,
         years_for_ibnr_pools = base$years_for_ibnr_pools,
         active_annuities = active_annuities,
         age_shift = age_shift_xmpl,
         mortality = mortality_xmpl,
         reinsurance = reinsurance_xmpl,
         seed = 12345L + i - 1L,
         progress = FALSE,
         summary = FALSE,
         detailed_export = FALSE
      )
      ibnr_rows <- seq.int(NROW(growth_lcl) + 1L, dim(sim)[1L])
      gross <- sum(sim[, , "Gross_sum"])
      ceded <- sum(sim[, , "Reinsurance_sum"])
      list(gross = gross,
           ibnr = sum(sim[ibnr_rows, , "Gross_sum"]),
           ceded = ceded,
           net = gross - ceded)
   })
})
growth_ergebnis <- data.frame(
   gross = vapply(growth_realisierungen, `[[`, numeric(1), "gross"),
   ibnr = vapply(growth_realisierungen, `[[`, numeric(1), "ibnr"),
   ceded = vapply(growth_realisierungen, `[[`, numeric(1), "ceded"),
   net = vapply(growth_realisierungen, `[[`, numeric(1), "net")
)
growth_gs <- risikokennzahlen(growth_ergebnis$gross)
growth_ib <- risikokennzahlen(growth_ergebnis$ibnr)
growth_ns <- risikokennzahlen(growth_ergebnis$net)
effekt_tabellen[["estimate_growing_large_median"]] <- data.frame(
   variant = "estimate_growing_large_median",
   group_from = NA_integer_,
   min_pool_size = NA_integer_,
   min_pretail_tail_pool_size = NA_integer_,
   n = n,
   gross_mean = growth_gs[["mean"]],
   gross_sd = growth_gs[["sd"]],
   gross_var = growth_gs[["var"]],
   gross_tvar = growth_gs[["tvar"]],
   ibnr_mean = growth_ib[["mean"]],
   net_mean = growth_ns[["mean"]],
   net_var = growth_ns[["var"]],
   net_tvar = growth_ns[["tvar"]],
   elapsed_seconds = zeit_growth[["elapsed"]],
   stringsAsFactors = FALSE
)
growth_table <- data.frame(
   datensatz = datensatz,
   first_orig_year = first_orig_year,
   method = growth_est$method,
   estimate = growth_est$estimate,
   estimate_mean_rounded = as.integer(floor(growth_est$mean + 0.5)),
   estimate_mode = growth_est$mode,
   n_claims_full_history = growth_est$n_claims,
   mean = growth_est$mean,
   median = growth_est$median,
   mode = growth_est$mode,
   min = growth_est$min,
   max = growth_est$max,
   n_claims_short_history = length(unique(
      growth_data$Claim_id[growth_data$Origin_year < first_orig_year]
   )),
   n_rows_short_history = sum(growth_data$Origin_year < first_orig_year),
   stringsAsFactors = FALSE
)
growth_distribution <- cbind(datensatz = datensatz, growth_est$distribution)

pool_gruppen <- do.call(rbind, pool_tabellen[!grepl("_summary$", names(pool_tabellen))])
rownames(pool_gruppen) <- NULL
pool_uebersicht <- do.call(rbind, pool_tabellen[grepl("_summary$", names(pool_tabellen))])
rownames(pool_uebersicht) <- NULL
effekt <- do.call(rbind, effekt_tabellen)
rownames(effekt) <- NULL
pretail_pools <- do.call(rbind, pretail_pool_tabellen)
rownames(pretail_pools) <- NULL
tail_pools <- do.call(rbind, tail_pool_tabellen)
rownames(tail_pools) <- NULL
pretail_summaries <- do.call(rbind, pretail_summary_tabellen)
rownames(pretail_summaries) <- NULL
tail_summaries <- do.call(rbind, tail_summary_tabellen)
rownames(tail_summaries) <- NULL
side_uebersicht <- do.call(rbind, side_uebersicht_tabellen)
rownames(side_uebersicht) <- NULL
write.csv(pool_gruppen,
          file.path("ergebnisse", paste0("methode_m4_pools_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(pool_uebersicht,
          file.path("ergebnisse", paste0("methode_m4_pool_summary_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(pretail_pools,
          file.path("ergebnisse", paste0("methode_m4_pretail_pools_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(tail_pools,
          file.path("ergebnisse", paste0("methode_m4_tail_pools_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(pretail_summaries,
          file.path("ergebnisse", paste0("methode_m4_pretail_summary_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(tail_summaries,
          file.path("ergebnisse", paste0("methode_m4_tail_summary_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(effekt,
          file.path("ergebnisse", paste0("methode_m4_effect_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(side_uebersicht,
          file.path("ergebnisse", paste0("methode_m4_side_summary_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(growth_table,
          file.path("ergebnisse", paste0("methode_m4_growing_large_", datensatz, ".csv")),
          row.names = FALSE)
write.csv(growth_distribution,
          file.path("ergebnisse", paste0("methode_m4_growing_large_distribution_", datensatz, ".csv")),
          row.names = FALSE)

# Gekuerzte Historien nach 3.2.7: Alt-Schaeden mit Origin_year vor
# first_orig_year tragen ueber die geschaetzte Large_since zu den Pools bei.
ext <- fall$extended
pool_zeilen <- ext[ext$Calendar_year %in% base$years_for_pools &
                      ext$Dev_year_since_large >= 2 &
                      ext$Dev_year_since_large <= base$end_of_tail, ,
                   drop = FALSE]
kurz <- pool_zeilen[pool_zeilen$Origin_year < first_orig_year, , drop = FALSE]
kurz_ext <- unique(ext[ext$Origin_year < first_orig_year,
                       c("Claim_id", "Origin_year", "Large_since")])
geschichte <- data.frame(
   datensatz = datensatz,
   first_orig_year = first_orig_year,
   expected_year_of_growing_large = base$expected_year_of_growing_large,
   n_pool_rows = NROW(pool_zeilen),
   n_pool_rows_short_history = NROW(kurz),
   n_claims_short_history_in_pools = length(unique(kurz$Claim_id)),
   n_claims_short_history_extended = NROW(kurz_ext),
   n_short_history_large_since_estimated = sum(
      kurz_ext$Large_since == kurz_ext$Origin_year +
         base$expected_year_of_growing_large - 1L
   ),
   n_large_claims_list_short_history =
      sum(fall$large_claims_list$Origin_year < first_orig_year),
   stringsAsFactors = FALSE
)
write.csv(geschichte,
          file.path("ergebnisse", paste0("methode_m4_history_", datensatz, ".csv")),
          row.names = FALSE)

cat(sprintf("Datensatz: %s, n = %d, Seed %d..%d\n",
            datensatz, n, 12345L, 12345L + n - 1L))
cat("Poolgroessen je Variante:\n")
print(pool_uebersicht, row.names = FALSE)
cat("Pretail-/Nachlauf-Poolgroessen je Variante:\n")
print(side_uebersicht, row.names = FALSE)
cat("Wirkung auf Best Estimate und Verteilung:\n")
print(effekt[, c("variant", "gross_mean", "ibnr_mean", "gross_sd",
                 "gross_var", "gross_tvar", "net_mean", "net_var")],
      row.names = FALSE)
cat("Schaetzung Jahres des Grosswerdens aus vollen Jahrgaengen (3.2.7):\n")
print(growth_table, row.names = FALSE)
cat("Verteilung der vollen Jahrgaenge:\n")
print(growth_est$distribution, row.names = FALSE)
cat("Gekuerzte Historien (3.2.7):\n")
print(geschichte, row.names = FALSE)
cat("Vollstaendige Tabellen unter ergebnisse/methode_m4_*_", datensatz,
    ".csv\n", sep = "")
