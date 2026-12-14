# Zusammengeführte Korrektur zu E-F01, E-F02 und E-F03:
# aggregate_large_claims_results()
#
# E-F01: Der XL-Anteil der Spaetgrossschaeden (IBNR) wird nicht in
# large_ceded_xl_payments aufgenommen. sim_result enthaelt diese Anteile in
# Matrix 6 auch fuer die IBNR-Zeilen (R/sicr.R:591-592), und der Quotenanteil
# der IBNR-Zeilen wird beruecksichtigt. "Netto = Brutto - gedeckt" (Paper S. 55)
# ist damit zu hoch.
# E-F02: Die Quotenrueckversicherung wird ueber die Zeilenposition zugeordnet
# (`reinsurance$Quota_share[reinsurance$Origin_year %in% first:last]`). Bei
# unsortierten oder unvollstaendigen RV-Daten wirkt die falsche Quote.
# E-F03: `ind_known_claims <- 1:NROW(large_claims_list)` liefert fuer eine leere
# Schadenliste c(1, 0); die 1 selektiert die erste IBNR-Zeile.
#
# Die drei Korrekturen betreffen dieselbe Funktion und werden hier gemeinsam
# umgesetzt, damit das Laden der Einzeldateien keine Fassung verliert.

aggregate_large_claims_results_v <- function(sim_result,
                                             large_claims_list,
                                             large_extended_claims_data,
                                             history,
                                             reinsurance = NULL,
                                             indices,
                                             first_orig_year,
                                             last_orig_year) {
   # E-F02: RV-Daten ueber Origin_year zuordnen und validieren
   if (!is.null(reinsurance)) {
      if (!is.data.frame(reinsurance) ||
          !all(c("Origin_year", "Quota_share") %in% colnames(reinsurance))) {
         stop("reinsurance must be a data frame with Origin_year and Quota_share.",
              call. = FALSE)
      }
      if (anyDuplicated(reinsurance$Origin_year)) {
         stop("reinsurance must contain each origin year at most once.", call. = FALSE)
      }
      row_in_reinsurance <- match(first_orig_year:last_orig_year,
                                  reinsurance$Origin_year)
      if (anyNA(row_in_reinsurance)) {
         stop("reinsurance must contain one row per origin year between first_orig_year and last_orig_year.",
              call. = FALSE)
      }
      reinsurance <- reinsurance[row_in_reinsurance, , drop = FALSE]
   }

   # rows of known claims (E-F03: seq_len(0) ist integer(0))
   ind_known_claims <- seq_len(NROW(large_claims_list))


   # empty triangle and prediction is used where not data is available
   empty_triangle <- skeleton_triangle(first_orig_year = first_orig_year,
                                       last_orig_year = last_orig_year)
   empty_prediction <- skeleton_prediction(first_orig_year = first_orig_year,
                                           last_orig_year = last_orig_year)



   ##### Large Claims #####
   # Claims (without annuities)
   large_claims_paid <- generate_triangle(data = large_extended_claims_data,
                                                   col_name = "Cl_payment_cal",
                                                   first_orig_year = first_orig_year,
                                                   last_orig_year = last_orig_year)

   large_claims_reserved <- generate_triangle(data = large_extended_claims_data,
                                              col_name = "Cl_reserve",
                                              first_orig_year = first_orig_year,
                                              last_orig_year = last_orig_year)

   large_claims_prediction <- convert_single2dev_year_prediction(cashflow = sim_result[ind_known_claims, , 3],
                                                                 claims_orig_years = large_claims_list$Origin_year,
                                                                 first_orig_year = first_orig_year,
                                                                 last_orig_year = last_orig_year)

   large_claims_payments <- cbind(large_claims_paid, large_claims_prediction)


   # Known annuities
   large_annuities_paid <- generate_triangle(data = large_extended_claims_data,
                                                      col_name = "An_payment_cal",
                                                      first_orig_year = first_orig_year,
                                                      last_orig_year = last_orig_year)

   large_annuities_reserved <- generate_triangle(data = large_extended_claims_data,
                                                 col_name = "An_reserve",
                                                 first_orig_year = first_orig_year,
                                                 last_orig_year = last_orig_year)

   large_known_annuities_prediction <- convert_single2dev_year_prediction(cashflow = sim_result[ind_known_claims, , 4],
                                                                          claims_orig_years = large_claims_list$Origin_year,
                                                                          first_orig_year = first_orig_year,
                                                                          last_orig_year = last_orig_year)

   large_known_annuities_payments <- cbind(large_annuities_paid, large_known_annuities_prediction)


   # Future annuities
   large_future_annuities_prediction <- convert_single2dev_year_prediction(cashflow = sim_result[ind_known_claims, , 5],
                                                                           claims_orig_years = large_claims_list$Origin_year,
                                                                           first_orig_year = first_orig_year,
                                                                           last_orig_year = last_orig_year)

   large_future_annuities_payments <- cbind(empty_triangle, large_future_annuities_prediction)


   # ibnr
   ibnr_list <- attr(sim_result, "ibnr_list")
   if (NROW(ibnr_list) == 0) {
      large_ibnr_payments <- cbind(empty_triangle, empty_prediction)
   } else {
      ind_ibnr <- (NROW(large_claims_list) + 1):NROW(sim_result)
      large_ibnr_payments <- cbind(empty_triangle,
                                   convert_single2dev_year_prediction(cashflow = sim_result[ind_ibnr, , 1],
                                                                      claims_orig_years = ibnr_list$Origin_year,
                                                                      first_orig_year = first_orig_year,
                                                                      last_orig_year = last_orig_year))
   }


   # reinsurance
   if (!is.null(reinsurance)) {
      if (NROW(large_claims_list) > 0) {
         large_ceded_xl_per_claim_history <- xl_cashflow(future_payments = matrix(0, nrow = NROW(large_claims_list), ncol = 250),
                                                         claims_list = large_claims_list,
                                                         history = history,
                                                         reinsurance = reinsurance,
                                                         indices = indices,
                                                         output = "history")

         # xl
         large_ceded_xl_paid <- convert_single2dev_year_triangle(cashflow = large_ceded_xl_per_claim_history,
                                                                          claims_orig_years = large_claims_list$Origin_year,
                                                                          first_orig_year = first_orig_year,
                                                                          last_orig_year = last_orig_year)

         large_ceded_xl_prediction <- convert_single2dev_year_prediction(cashflow = sim_result[ind_known_claims, , 6],
                                                                         claims_orig_years = large_claims_list$Origin_year,
                                                                         first_orig_year = first_orig_year,
                                                                         last_orig_year = last_orig_year)

         large_ceded_xl_payments <- cbind(large_ceded_xl_paid, large_ceded_xl_prediction)
      } else {
         # E-F03: ohne bekannte Grossschaeden nur der IBNR-XL-Anteil
         large_ceded_xl_payments <- cbind(empty_triangle, empty_prediction)
      }

      # E-F01: XL-Anteil der IBNR-Zeilen mitnehmen
      if (NROW(ibnr_list) > 0) {
         ind_ibnr <- (NROW(large_claims_list) + 1):NROW(sim_result)
         ibnr_xl <- convert_single2dev_year_prediction(cashflow = sim_result[ind_ibnr, , 6],
                                                       claims_orig_years = ibnr_list$Origin_year,
                                                       first_orig_year = first_orig_year,
                                                       last_orig_year = last_orig_year)
         future_years <- colnames(ibnr_xl)
         large_ceded_xl_payments[, future_years] <-
            large_ceded_xl_payments[, future_years] + ibnr_xl
      }

      # quota share (reinsurance ist bereits nach Anfalljahren geordnet)
      large_ceded_quota_payments <- (large_claims_payments +
                                        large_known_annuities_payments +
                                        large_future_annuities_payments +
                                        large_ibnr_payments) *
         reinsurance$Quota_share
   } else {
      large_ceded_xl_payments <- large_ceded_quota_payments <- cbind(empty_triangle, empty_prediction)
   }

   return(list(large_claims_payments = large_claims_payments,
               large_claims_reserved = large_claims_reserved,
               large_known_annuities_payments = large_known_annuities_payments,
               large_annuities_reserved = large_annuities_reserved,
               large_future_annuities_payments = large_future_annuities_payments,
               large_ibnr_payments = large_ibnr_payments,
               large_ceded_xl_payments = large_ceded_xl_payments,
               large_ceded_quota_payments = large_ceded_quota_payments))
}
