#!/usr/bin/env Rscript
# End-to-End-Validierung mit synthetischer Wahrheit: Bias-, Abdeckungs- und
# SBC-Lauf, Permutationspruefung und Failure-Injection.
# Aufruf aus der Repo-Wurzel:
#   Rscript skripte/methode_e2e.R [R] [n]
# Schreibt die maschinenlesbaren Tabellen nach ergebnisse/.
suppressPackageStartupMessages(library(sicr))
args <- commandArgs(trailingOnly = TRUE)
R <- if (length(args) >= 1L) as.integer(args[[1L]]) else 16L
n <- if (length(args) >= 2L) as.integer(args[[2L]]) else 150L
if (is.na(R) || R < 1L) stop("R muss eine positive ganze Zahl sein.", call. = FALSE)
if (is.na(n) || n < 1L) stop("n muss eine positive ganze Zahl sein.", call. = FALSE)

root <- normalizePath(".", mustWork = TRUE)
Sys.setenv(AKTUAR_ROOT = root)
source(file.path(root, "methode", "E2E.R"))
dir.create("ergebnisse", showWarnings = FALSE)

cal <- sicr_e2e_calibration(
   R = R,
   n = n,
   seed = 1L,
   process_seed = 1000L,
   n_per_year = 3L,
   history_years = 5L,
   history_per_year = 20L,
   first_orig_year = 2021L,
   last_orig_year = 2024L,
   duration = 4L,
   means = c(300, 200, 120, 60),
   shape = 4,
   threshold = 200,
   quota_share = 0.2,
   levels = c(0.5, 0.9, 0.95),
   mc_z = 2
)

sim <- sicr_e2e_simulate(
   seed = 1L,
   n_per_year = 3L,
   history_years = 5L,
   history_per_year = 20L,
   first_orig_year = 2021L,
   last_orig_year = 2024L,
   duration = 4L,
   means = c(300, 200, 120, 60),
   shape = 4,
   threshold = 200,
   quota_share = 0.2
)
perm <- sicr_e2e_permutation_check(
   sim$base,
   n = 1L,
   n_boot = 1L,
   n_scenario = 1L,
   seed = 42L,
   scenarios = list(),
   thin_below = 5L,
   permutations = 2L
)
fail <- sicr_e2e_failure_check(
   sim$base,
   n = 1L,
   n_boot = 1L,
   n_scenario = 1L,
   seed = 42L,
   scenarios = list(),
   thin_below = 5L
)

write.csv(cal$bias, "ergebnisse/methode_e2e_bias.csv", row.names = FALSE)
write.csv(cal$coverage, "ergebnisse/methode_e2e_coverage.csv", row.names = FALSE)
write.csv(cal$sbc, "ergebnisse/methode_e2e_sbc.csv", row.names = FALSE)
write.csv(cal$replicates, "ergebnisse/methode_e2e_replicates.csv",
          row.names = FALSE)
write.csv(cal$coverage_detail, "ergebnisse/methode_e2e_coverage_detail.csv",
          row.names = FALSE)
write.csv(perm$check, "ergebnisse/methode_e2e_permutation.csv",
          row.names = FALSE)
write.csv(fail$check, "ergebnisse/methode_e2e_failures.csv",
          row.names = FALSE)

meta <- list(
   R = R,
   n = n,
   seed = 1L,
   process_seed = 1000L,
   n_per_year = 3L,
   history_years = 5L,
   history_per_year = 20L,
   first_orig_year = 2021L,
   last_orig_year = 2024L,
   duration = 4L,
   means = "300;200;120;60",
   shape = 4,
   threshold = 200,
   quota_share = 0.2,
   levels = "0.5;0.9;0.95",
   mc_z = 2,
   all_within_mc = cal$metadata$all_within_mc,
   permutation_all_equal = perm$all_equal,
   failure_all_matched = fail$all_matched,
   all_ok = cal$metadata$all_within_mc && perm$all_equal && fail$all_matched
)
meta_df <- data.frame(
   key = names(meta),
   value = vapply(meta, function(x) paste(as.character(x), collapse = ";"),
                  character(1L)),
   stringsAsFactors = FALSE
)
write.csv(meta_df, "ergebnisse/methode_e2e_metadata.csv", row.names = FALSE)

cat(sprintf("Kalibrierung: R = %d, n = %d, Laufzeit %.2f s, within MC = %s\n",
            R, n, cal$elapsed_seconds,
            if (cal$metadata$all_within_mc) "TRUE" else "FALSE"))
cat("Bias (Monte-Carlo-Streuung ueber R Wiederholungen):\n")
print(cal$bias, row.names = FALSE)
cat("Intervallueberdeckung:\n")
print(cal$coverage, row.names = FALSE)
cat("SBC-Mittelrang:\n")
print(cal$sbc, row.names = FALSE)
cat(sprintf("Permutationspruefung: %d Faelle, alle gleich = %s\n",
            nrow(perm$check),
            if (perm$all_equal) "TRUE" else "FALSE"))
cat(sprintf("Failure-Injection: %d Faelle, alle erwartet = %s\n",
            nrow(fail$check),
            if (fail$all_matched) "TRUE" else "FALSE"))
cat("Geschriebene Tabellen:\n")
cat(paste0("  ergebnisse/", c(
   "methode_e2e_bias.csv", "methode_e2e_coverage.csv",
   "methode_e2e_sbc.csv", "methode_e2e_replicates.csv",
   "methode_e2e_coverage_detail.csv", "methode_e2e_permutation.csv",
   "methode_e2e_failures.csv", "methode_e2e_metadata.csv"
), collapse = "\n"), "\n")

if (!meta$all_ok) quit(status = 1L)
