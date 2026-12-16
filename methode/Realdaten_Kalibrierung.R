# Kalibrierung der methode/-Diagnosen M3-M6 auf dem oeffentlich verfuegbaren
# CASdatasets-Feuerbestand (freclaimset3fire9207) mit Proxy-Indizes/-Exposure
# (deutsche CPI-/GDV-Reihen) und deaktivierten Renten/Rueckversicherung.
#
# Die Daten sind ein realer franzoesischer Einzelschadenbestand, aber kein
# deutscher Bestand; Indizes und Exposure sind ausdruecklich Proxys. Alle
# Helfer dokumentieren diese Grenze im Label und aendern keine Defaults von
# sicr oder der methode/-Funktionen.

.srk_proxy_label <- paste(
   "CASdatasets freclaimset3fire9207 (FR/Proxy-only:",
   "DE-CPI/GDV-Proxy-Indizes und -Exposure, Renten/RV deaktiviert)"
)

sicr_proxy_portfolio_label <- function() {
   .srk_proxy_label
}

sicr_proxy_base <- function(claims_data,
                            historic_indices,
                            exposure,
                            valuation_year = 2006L,
                            index_year = valuation_year,
                            first_orig_year = 1992L,
                            last_orig_year = 2007L,
                            threshold = 400000,
                            expected_year_of_growing_large = 3L,
                            reserve_classes = c(1, 200001, 400001,
                                                700001, 1400001),
                            years_for_pools = 1998:2007,
                            years_for_ibnr_pools = 1998:2007,
                            start_of_tail = 17L,
                            end_of_tail = 50L,
                            index_gross_future = 0.03,
                            index_re_future = 0.02,
                            lower_outlier_limit = -Inf,
                            upper_outlier_limit = Inf) {
   if (!is.data.frame(claims_data)) {
      stop("claims_data muss ein data.frame sein.", call. = FALSE)
   }
   if (!is.data.frame(historic_indices)) {
      stop("historic_indices muss ein data.frame sein.", call. = FALSE)
   }
   if (!is.data.frame(exposure)) {
      stop("exposure muss ein data.frame sein.", call. = FALSE)
   }
   valuation_year <- as.integer(valuation_year)
   index_year <- as.integer(index_year)
   first_orig_year <- as.integer(first_orig_year)
   last_orig_year <- as.integer(last_orig_year)
   if (is.na(valuation_year) || valuation_year < first_orig_year ||
       valuation_year >= last_orig_year) {
      stop("valuation_year muss zwischen first_orig_year und vor ",
           "last_orig_year liegen.", call. = FALSE)
   }
   if (is.na(index_year) || index_year > valuation_year) {
      stop("index_year darf nicht nach valuation_year liegen.",
           call. = FALSE)
   }
   list(
      claims_data = claims_data,
      historic_indices = historic_indices,
      first_orig_year = first_orig_year,
      last_orig_year = last_orig_year,
      threshold = threshold,
      expected_year_of_growing_large = as.integer(
         expected_year_of_growing_large
      ),
      reserve_classes = reserve_classes,
      pool_of_annuities = NULL,
      index_year = index_year,
      years_for_pools = as.integer(years_for_pools),
      years_for_ibnr_pools = as.integer(years_for_ibnr_pools),
      start_of_tail = as.integer(start_of_tail),
      end_of_tail = as.integer(end_of_tail),
      index_gross_future = index_gross_future,
      index_re_future = index_re_future,
      lower_outlier_limit = lower_outlier_limit,
      upper_outlier_limit = upper_outlier_limit,
      exposure = exposure,
      active_annuities = NULL,
      age_shift = NULL,
      mortality = NULL,
      reinsurance = NULL
   )
}

# Schneidet base auf den Bewertungsstichtag zurueck (wie die internen
# .m4_vignette_base()/.m5_vignette_base()/.m6_vignette_base()-Helfer), ohne
# Renten/RV oder Sterbetafel zu erfinden.
sicr_proxy_year_base <- function(base, year) {
   year <- as.integer(year)
   if (!is.list(base)) {
      stop("base muss eine benannte Liste sein.", call. = FALSE)
   }
   out <- base
   out$claims_data <- base$claims_data[
      as.integer(base$claims_data$Calendar_year) <= year, , drop = FALSE
   ]
   out$historic_indices <- base$historic_indices[
      as.integer(base$historic_indices$Calendar_year) <= year, , drop = FALSE
   ]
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
   if (!is.null(base$exposure)) {
      out$exposure <- base$exposure[
         as.integer(base$exposure$Origin_year) <= year, , drop = FALSE
      ]
   }
   if (!is.null(base$reinsurance)) {
      out$reinsurance <- base$reinsurance[
         as.integer(base$reinsurance$Origin_year) <= year, , drop = FALSE
      ]
   }
   out
}

# M5-Szenarien ohne Sterblichkeit/Renten, weil der CASdatasets-Bestand keine
# Geburtsjahre, Geschlechter oder Renten enthaelt; M/T und Tail-Formen bleiben
# die paperkonformen Sensitivitaeten.
sicr_proxy_m5_scenarios <- function(start_of_tail = 17L,
                                    end_of_tail = 50L) {
   start_of_tail <- as.integer(start_of_tail)
   end_of_tail <- as.integer(end_of_tail)
   M <- start_of_tail - 1L
   list(
      M_low = list(start_of_tail = as.integer(max(2L, M - 2L) + 1L)),
      M_high = list(start_of_tail = as.integer(M + 2L + 1L)),
      T_low = list(end_of_tail = as.integer(max(start_of_tail,
                                                end_of_tail - 10L))),
      T_high = list(end_of_tail = as.integer(end_of_tail + 10L)),
      tail_fast = list(tail_form = "power", tail_shape = 2),
      tail_slow = list(tail_form = "power", tail_shape = 0.5),
      tail_exponential = list(tail_form = "exponential", tail_rate = 1)
   )
}

# Kalenderjahr-Dreiecke (inkrementelle Zahlungen, Reserven am Jahresende)
# aus dem konvertierten claims_data-Schema; gleiche nominale Preisbasis.
sicr_proxy_ultimate_triangles <- function(claims_data,
                                          first_orig_year = 1992L,
                                          last_orig_year = 2007L) {
   if (!is.data.frame(claims_data) ||
       !all(c("Origin_year", "Calendar_year", "Cl_payment_cal",
              "Cl_reserve") %in% names(claims_data))) {
      stop("claims_data braucht Origin_year, Calendar_year, ",
           "Cl_payment_cal und Cl_reserve.", call. = FALSE)
   }
   first_orig_year <- as.integer(first_orig_year)
   last_orig_year <- as.integer(last_orig_year)
   years <- seq.int(first_orig_year, last_orig_year)
   labels <- as.character(years)
   baue <- function(spalte) {
      mat <- matrix(0, nrow = length(years), ncol = length(years),
                    dimnames = list(labels, labels))
      keep <- as.integer(claims_data$Origin_year) %in% years &
         as.integer(claims_data$Calendar_year) %in% years
      if (any(keep)) {
         oy <- as.character(as.integer(claims_data$Origin_year[keep]))
         cy <- as.character(as.integer(claims_data$Calendar_year[keep]))
         werte <- as.numeric(claims_data[[spalte]][keep])
         agg <- tapply(werte, list(oy, cy), sum, na.rm = TRUE)
         agg[is.na(agg)] <- 0
         ri <- match(rownames(agg), labels)
         ci <- match(colnames(agg), labels)
         mat[ri, ci] <- agg
      }
      mat
   }
   paid <- baue("Cl_payment_cal")
   reserved <- baue("Cl_reserve")
   list(paid = list(claims = paid), reserved = list(claims = reserved))
}
