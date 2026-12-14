# Korrektur zu D-F02 (und D-F03)
#
# compute_small_claims() prueft `if (!is.null("reinsurance"))`. Das ist immer
# wahr, weil "reinsurance" ein Zeichenvektor und nicht NULL ist. Bei
# reinsurance = NULL wird dadurch eine 3x253-Matrix mit NULL multipliziert;
# das Ergebnis ist ein leerer Vektor statt der dokumentierten Nullmatrix.
# Ausserdem ordnet die Originalfunktion die Quota-Share-Quote positions- statt
# anfalljahrabhaengig zu (D-F03).
#
# Die Korrektur uebergibt der Originalfunktion immer einen nach Anfalljahren
# vollstaendigen und sortierten Quota-Share-Datensatz (bei fehlendem
# RV-Programm mit Quote 0). Unsortierte RV-Daten werden per match() dem
# Anfalljahr zugeordnet; doppelte oder fehlende Anfalljahre werden abgewiesen.
# Die Argumentliste entspricht exakt der von sicr::compute_small_claims(),
# damit auch positionsbasierte Aufrufe funktionieren.
compute_small_claims_v <- function(first_orig_year,
                                   last_orig_year,
                                   indices,
                                   all_claims_paid,
                                   all_claims_reserved,
                                   all_annuities_paid = NULL,
                                   all_annuities_reserved = NULL,
                                   large_claims_list,
                                   large_claims_results,
                                   special_claims,
                                   special_claims_results,
                                   volume_paid_method = NULL,
                                   volume_incurred_method = NULL,
                                   external_paid_pattern = NULL,
                                   external_incurred_pattern = NULL,
                                   int2ext_transition_paid = NULL,
                                   int2ext_transition_incurred = NULL,
                                   weight_paid = 1,
                                   weight_incurred = 1,
                                   active_annuities = NULL,
                                   mortality = NULL,
                                   age_shift = NULL,
                                   pool_of_annuities = NULL,
                                   reinsurance = NULL) {
   origin_years <- first_orig_year:last_orig_year

   if (is.null(reinsurance)) {
      reinsurance <- data.frame(Origin_year = origin_years,
                                Quota_share = 0)
   } else {
      if (!is.data.frame(reinsurance) ||
          !all(c("Origin_year", "Quota_share") %in% colnames(reinsurance))) {
         stop("reinsurance must be a data frame with Origin_year and Quota_share.",
              call. = FALSE)
      }
      if (anyDuplicated(reinsurance$Origin_year)) {
         stop("reinsurance must contain each origin year at most once.",
              call. = FALSE)
      }
      quota <- reinsurance$Quota_share[match(origin_years, reinsurance$Origin_year)]
      if (anyNA(quota)) {
         stop("reinsurance must contain one non-missing Quota_share per origin year between first_orig_year and last_orig_year.",
              call. = FALSE)
      }
      reinsurance <- data.frame(Origin_year = origin_years,
                                Quota_share = quota)
   }

   sicr::compute_small_claims(
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      indices = indices,
      all_claims_paid = all_claims_paid,
      all_claims_reserved = all_claims_reserved,
      all_annuities_paid = all_annuities_paid,
      all_annuities_reserved = all_annuities_reserved,
      large_claims_list = large_claims_list,
      large_claims_results = large_claims_results,
      special_claims = special_claims,
      special_claims_results = special_claims_results,
      volume_paid_method = volume_paid_method,
      volume_incurred_method = volume_incurred_method,
      external_paid_pattern = external_paid_pattern,
      external_incurred_pattern = external_incurred_pattern,
      int2ext_transition_paid = int2ext_transition_paid,
      int2ext_transition_incurred = int2ext_transition_incurred,
      weight_paid = weight_paid,
      weight_incurred = weight_incurred,
      active_annuities = active_annuities,
      mortality = mortality,
      age_shift = age_shift,
      pool_of_annuities = pool_of_annuities,
      reinsurance = reinsurance)
}
