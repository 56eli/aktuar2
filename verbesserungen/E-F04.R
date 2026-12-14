# Zusammengeführte Korrektur zu E-F04, E-F05 und E-V01: indices_ok()
#
# E-F04: indices_ok() legt die Struktur (Calendar_year, Index_gross, Index_re)
# an, ruft check_dataframe_structure() aber nie auf. Fehlende Spalten (z. B.
# Index_re) oder falsche Spaltentypen werden deshalb nicht erkannt.
# E-F05: Bei indices == NULL liefert indices_ok() den Character-Wert "FALSE"
# statt des logischen FALSE.
# E-V01: Die Sortierprüfung vergleicht df$Calendar_year mit der sortierten
# Fassung; is.unsorted() prüft dasselbe in einem Durchlauf.
#
# Die drei Korrekturen betreffen dieselbe Funktion und werden hier gemeinsam
# umgesetzt, damit das Laden der Einzeldateien keine Fassung verliert.

indices_ok_v <- function(indices, first_orig_year, last_orig_year) {

   structure_list <- list(
      Calendar_year = "integer",
      Index_gross   = "numeric",
      Index_re      = "numeric"
   )

   structure <- data.frame(Colname = names(structure_list), Coltype = unlist(structure_list))

   p <- TRUE

   df <- indices

   # check for NULL
   if (is.null(df)) {
      cat("indices must not be NULL.")
      return(FALSE)
   }

   # dataframe check
   if (!is.data.frame(df)) {
      cat("indices must be a dataframe.\n")
      return(FALSE)
   }

   # structure check (E-F04)
   if (!check_dataframe_structure(df, structure)) return(FALSE)

   # check for double entries
   if (any(duplicated(df[, c("Calendar_year")]))) {
      cat("At least one Calendar_year is included more than once.\n")
      p <- FALSE
   }

   # check if all calendar years + 250 future calendar years are included
   if (!all(first_orig_year:(last_orig_year + 250) %in% df$Calendar_year)) {
      cat("At least one Calendar_year between first_orig_year and last_orig_year + 250 is missing.\n")
      p <- FALSE
   }

   # check for correct order (E-V01)
   if (is.unsorted(df$Calendar_year)) {
      cat("Calendar_year is in wrong order.\n")
      p <- FALSE
   }

   # check if index is between -1 and 1
   if (any(df$Index_re < -1 | df$Index_re > 1 | df$Index_gross < -1 | df$Index_gross > 1)) {
      cat("At least one index is not between -1 and 1.\n")
      p <- FALSE
   }

   # check for attribute index_year
   if (!is.numeric(attr(df, "index_year"))) {
      cat("Attribute index_year is missing. Please use predefined functions to create dataframe indices.")
      p <- FALSE
   }

   return(p)
}
