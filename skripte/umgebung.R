# Gibt R- und Paketversionen aus, damit Abweichungen (z. B. lintr-Regeln)
# diagnostizierbar sind. Aufruf aus der Repo-Wurzel: Rscript skripte/umgebung.R
cat(R.version.string, "\n")
pakete <- c("sicr", "data.table", "dplyr", "tidyr", "openxlsx2", "ggplot2",
            "testthat", "bench", "knitr", "rmarkdown", "ggrepel", "gridExtra",
            "lintr", "cyclocomp")
for (p in pakete) {
   version <- if (requireNamespace(p, quietly = TRUE)) {
      as.character(utils::packageVersion(p))
   } else {
      "nicht installiert"
   }
   cat(sprintf("%-12s %s\n", p, version))
}
cat("\n")
print(utils::sessionInfo())
