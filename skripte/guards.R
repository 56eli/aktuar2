# Waechter fuer das Methoden-Artefakt: die HTML-Seite darf keine externen
# Skripte, Stile, Schriften oder Bilder und keinen MathJax-Lader enthalten.
pruefe_artefakt_html <- function(html) {
   link_tags <- regmatches(html, gregexpr("<link[^>]*>", html,
                                          ignore.case = TRUE, perl = TRUE))[[1]]
   extern_url <- "(https?:)?//"
   extern <- grepl(paste0("(?i)\\bsrc\\s*=\\s*[\"']?", extern_url), html, perl = TRUE) ||
      any(grepl(paste0("(?i)\\bhref\\s*=\\s*[\"']?", extern_url), link_tags, perl = TRUE)) ||
      grepl("(?i)@import", html, perl = TRUE) ||
      grepl(paste0("(?i)url\\(\\s*[\"']?", extern_url), html, perl = TRUE) ||
      grepl("(?i)<script[^>]*mathjax", html, perl = TRUE)
   if (isTRUE(extern)) {
      stop("sicr_methode.html lädt externe Ressourcen oder MathJax", call. = FALSE)
   }
   invisible(TRUE)
}
