## Item 13: os 4 biblio_plot_* existentes, reestruturados de forma
## defensiva (colunas ausentes, conjuntos vazios, top_n invalido),
## paleta acessivel Okabe-Ito em vez de hex fixo, sem dependencia nova
## (base graphics). Formals EXATAMENTE os mesmos de antes (API intacta):
## tema/titulo/escala editoriais e exportacao calibrada vivem em
## theme_biblio_pub()/biblio_save_figure() e nas biblio_plot_* da
## Fase G, nao em argumentos novos aqui.

.bi_plot_project <- function(x, need) {
  x <- as_biblio_project(x)
  absent <- setdiff(need, names(x$works))
  if (length(absent))
    stop("x$works lacks column(s): ", paste(absent, collapse = ", "),
         ".", call. = FALSE)
  if (!nrow(x$works)) stop("Empty corpus: nothing to plot.",
                           call. = FALSE)
  x
}

.bi_plot_top_n <- function(top_n) {
  top_n <- suppressWarnings(as.integer(top_n)[1L])
  if (!is.finite(top_n) || top_n < 1L)
    stop("`top_n` must be a positive integer.", call. = FALSE)
  top_n
}

#' Annual production barplot (base graphics, no extra packages)
#' @param x A `biblio_project`.
#' @return The plotted data, invisibly.
#' @export
#' @examples
#' biblio_plot_annual(as_biblio_project(example_biblio()))
biblio_plot_annual <- function(x) {
  x <- .bi_plot_project(x, "year")
  yr <- x$works$year[is.finite(x$works$year)]
  if (!length(yr)) stop("No finite years to plot.", call. = FALSE)
  t <- as.data.frame(table(yr), stringsAsFactors = FALSE)
  names(t) <- c("year", "n"); t$year <- as.integer(t$year)
  graphics::barplot(stats::setNames(t$n, t$year),
                    main = "Annual production", xlab = "Year",
                    ylab = "Works", col = "#0072B2")
  invisible(t)
}

#' Top terms barplot
#' @param x A `biblio_project`.
#' @param top_n Number of terms.
#' @param field `"title"` or `"abstract"`.
#' @return The plotted data, invisibly.
#' @export
#' @examples
#' biblio_plot_terms(as_biblio_project(example_biblio()))
biblio_plot_terms <- function(x,top_n=15L,field=c("title","abstract")) {
  x <- .bi_plot_project(x, character())
  t <- utils::head(term_frequency(x, field = match.arg(field)),
                   .bi_plot_top_n(top_n))
  if (!nrow(t)) stop("No terms found in the requested field.",
                     call. = FALSE)
  graphics::barplot(rev(stats::setNames(t$n, t$term)), horiz = TRUE,
                    las = 1, main = "Top terms", xlab = "Works",
                    col = "#0072B2", cex.names = 0.8)
  invisible(t)
}

#' Top sources barplot
#' @param x A `biblio_project`.
#' @param top_n Number of sources.
#' @return The plotted data, invisibly.
#' @export
#' @examples
#' biblio_plot_sources(as_biblio_project(example_biblio()))
biblio_plot_sources <- function(x,top_n=15L) {
  x <- .bi_plot_project(x, "source")
  src <- as.character(x$works$source)
  src <- src[!is.na(src) & nzchar(src)]
  if (!length(src)) stop("No non-empty sources to plot.", call. = FALSE)
  s <- utils::head(sort(table(src), decreasing = TRUE),
                   .bi_plot_top_n(top_n))
  graphics::barplot(rev(s), horiz = TRUE, las = 1, main = "Top sources",
                    xlab = "Works", col = "#0072B2", cex.names = 0.8)
  invisible(data.frame(source = names(s), n = as.integer(s),
                       row.names = NULL))
}

#' Citation distribution histogram
#' @param x A `biblio_project`.
#' @return The histogram object, invisibly.
#' @export
#' @examples
#' biblio_plot_citations(as_biblio_project(example_biblio()))
biblio_plot_citations <- function(x) {
  x <- .bi_plot_project(x, "cited_by_count")
  cit <- x$works$cited_by_count[is.finite(x$works$cited_by_count)]
  if (!length(cit)) stop("No finite citation counts to plot.",
                         call. = FALSE)
  h <- graphics::hist(cit, main = "Citation distribution",
                      xlab = "Citations", col = "#0072B2")
  invisible(h)
}
