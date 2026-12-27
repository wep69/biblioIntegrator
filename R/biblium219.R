# Fase C (itens 31-39): wrappers biblium_* para os indicadores do biblium
# 2.19. Todos seguem o padrao dos wrappers existentes: validacao em R antes
# de tocar o backend (erros de entrada sao identicos com ou sem Python),
# chamada unica via .bi_bridge_call() e objeto S3 com engine="biblium".
# Se o biblium instalado nao tiver o metodo (versao < 2.19), a ponte levanta
# erro claro nomeando metodo e versao; nenhum resultado e inventado.

.bi_entity_column <- function(entity) {
  switch(entity, source="Source title", author="Authors",
         keyword="Author Keywords", entity)
}

.bi_check_refs <- function(x, what) {
  refs <- to_biblium(x)$References
  if (!any(nzchar(trimws(refs))))
    stop(what, " needs cited references (x$references); none found. ",
         "Import a corpus whose references carry publication years ",
         "(e.g. Scopus-style reference strings).", call.=FALSE)
  invisible(refs)
}

#' Characteristic Scores and Scales with Biblium 2.19
#'
#' Glanzel & Schubert (1988) citation classes from iterative thresholds
#' (beta1 = mean citations, beta2 = mean above beta1, beta3 = mean above
#' beta2): poorly / fairly / remarkably / outstandingly cited. With
#' `by_year=TRUE` thresholds are computed within each publication year
#' (years smaller than `min_year_size` fall back to the global thresholds).
#' @param x A `biblio_project`.
#' @param by_year Compute thresholds per publication year.
#' @param n_classes Number of CSS classes (default 4).
#' @param min_year_size Minimum works per year for year-specific thresholds.
#' @param python Optional Python executable.
#' @return A `biblio_citation_css` list with `summary` (thresholds and class
#'   shares, per year when `by_year=TRUE`) and per-work `classes`.
#' @export
#' @examples
#' \dontrun{
#' x <- as_biblio_project(example_biblio())
#' biblium_citation_css(x)
#' biblium_citation_css(x, by_year=TRUE, min_year_size=2)
#' }
biblium_citation_css <- function(x, by_year=FALSE, n_classes=4L,
                                 min_year_size=10L, python=NULL) {
  x <- as_biblio_project(x)
  if (length(n_classes) != 1L || is.na(n_classes) || n_classes < 2L)
    stop("`n_classes` must be a single integer >= 2.", call.=FALSE)
  if (!any(!is.na(x$works$cited_by_count)))
    stop("No citation counts available in works.", call.=FALSE)
  ans <- .bi_bridge_call("citation_css",
    list(to_biblium(x), isTRUE(by_year), as.integer(n_classes),
         as.integer(min_year_size)), python=python)
  cls <- .bi_pyframe(ans$classes)
  if (nrow(cls) == nrow(x$works))
    cls <- data.frame(work_id=x$works$work_id, cls, check.names=FALSE)
  structure(list(engine="biblium", by_year=isTRUE(by_year),
                 n_classes=as.integer(n_classes),
                 summary=.bi_pyframe(ans$summary), classes=cls),
            class="biblio_citation_css")
}

#' Percentile citation indicators with Biblium 2.19
#'
#' Leiden-style indicators per entity: P, TCS, MCS, MNCS (year-normalized
#' mean citation score), PP(top 10\%), PP(top 1\%) and h. A work is in the
#' top X\% when its within-year citation percentile rank (average ties) is
#' strictly above 100 - X. Full counting: a work counts fully for each of
#' its entities. Unlike Biblium's own default (`min_docs=5`), the default
#' here is `min_docs=1` so small corpora are not silently emptied.
#' @param x A `biblio_project`.
#' @param entity `"source"`, `"author"` or `"keyword"`.
#' @param min_docs Minimum works per entity kept in the table.
#' @param top_n Maximum entities returned (`NULL` for all).
#' @param thresholds Percentile thresholds, default `c(10, 1)`.
#' @param python Optional Python executable.
#' @return A `biblio_percentile_indicators` list with the indicator `table`.
#' @export
#' @examples
#' \dontrun{
#' x <- as_biblio_project(example_biblio())
#' biblium_percentile_indicators(x)
#' biblium_percentile_indicators(x, entity="author", thresholds=c(10, 5, 1))
#' }
biblium_percentile_indicators <- function(x, entity=c("source","author","keyword"),
                                          min_docs=1L, top_n=50L,
                                          thresholds=c(10, 1), python=NULL) {
  entity <- match.arg(entity); x <- as_biblio_project(x)
  if (!length(thresholds) || any(is.na(thresholds)) ||
      any(thresholds <= 0) || any(thresholds >= 100))
    stop("`thresholds` must lie in (0, 100), e.g. c(10, 1).", call.=FALSE)
  ans <- .bi_bridge_call("percentile_indicators",
    list(to_biblium(x), .bi_entity_column(entity), as.integer(min_docs),
         if (is.null(top_n)) NULL else as.integer(top_n),
         as.list(as.numeric(thresholds))), python=python)
  structure(list(engine="biblium", entity=entity,
                 thresholds=as.numeric(thresholds),
                 table=.bi_pyframe(ans$table)),
            class="biblio_percentile_indicators")
}

#' Reference age, Price index and citing half-life with Biblium 2.19
#'
#' Ages of cited references (publication year minus reference year, parsed
#' from reference strings): Price index (share of references at most
#' `price_window` years old, in \%), mean/median age and citing half-life
#' (median age of all references), per publication year and overall.
#' References must carry publication years (Scopus-style strings); bare
#' identifiers yield no ages and are reported as such, never imputed.
#' @param x A `biblio_project` with references.
#' @param price_window Price index window in years (default 5).
#' @param python Optional Python executable.
#' @return A `biblio_reference_age` list with `by_year`, `overall` and
#'   per-work `per_doc` tables.
#' @export
#' @examples
#' \dontrun{
#' x <- as_biblio_project(example_biblio())
#' biblium_reference_age(x)
#' biblium_reference_age(x, price_window=10)
#' }
biblium_reference_age <- function(x, price_window=5L, python=NULL) {
  x <- as_biblio_project(x); .bi_check_refs(x, "Reference age")
  if (length(price_window) != 1L || is.na(price_window) || price_window < 0L)
    stop("`price_window` must be a single non-negative integer.", call.=FALSE)
  ans <- .bi_bridge_call("reference_age",
    list(to_biblium(x), as.integer(price_window)), python=python)
  per <- .bi_pyframe(ans$per_doc)
  if (nrow(per) == nrow(x$works))
    per <- data.frame(work_id=x$works$work_id, per, check.names=FALSE)
  structure(list(engine="biblium", price_window=as.integer(price_window),
                 by_year=.bi_pyframe(ans$by_year), overall=ans$overall,
                 per_doc=per),
            class="biblio_reference_age")
}

#' Concentration of output or citations with Biblium 2.19
#'
#' Lorenz curve, Gini and Theil indices (plus HHI and top shares) of
#' documents or citations across authors, sources or keywords.
#' @param x A `biblio_project`.
#' @param entity `"author"`, `"source"` or `"keyword"`.
#' @param value `"documents"` (output counts) or `"citations"`.
#' @param python Optional Python executable.
#' @return A `biblio_concentration` list with the ranked `table`, scalar
#'   `stats` (gini, theil, hhi, top shares) and `lorenz` curve points.
#' @export
#' @examples
#' \dontrun{
#' x <- as_biblio_project(example_biblio())
#' biblium_concentration(x)
#' biblium_concentration(x, entity="source", value="citations")
#' }
biblium_concentration <- function(x, entity=c("author","source","keyword"),
                                  value=c("documents","citations"),
                                  python=NULL) {
  entity <- match.arg(entity); value <- match.arg(value)
  x <- as_biblio_project(x)
  ans <- .bi_bridge_call("concentration",
    list(to_biblium(x), .bi_entity_column(entity),
         if (identical(value, "citations")) "Cited by" else NULL),
    python=python)
  structure(list(engine="biblium", entity=entity, value=value,
                 table=.bi_pyframe(ans$table), stats=ans$stats,
                 lorenz=.bi_pyframe(ans$lorenz)),
            class="biblio_concentration")
}

#' RPYS patterns with Biblium 2.19
#'
#' Reference Publication Year Spectroscopy with a centered or backward
#' rolling median, plus classification of cited references into Hot Paper,
#' Sleeping Beauty, Constant Performer, Life Cycle and Other patterns from
#' their citation time series. References must carry publication years.
#' @param x A `biblio_project` with references.
#' @param min_citations Minimum citations for a reference to be classified.
#' @param median_mode `"centered"` or `"backward"` rolling median.
#' @param median_window Rolling-median window in years.
#' @param python Optional Python executable.
#' @return A `biblio_rpys_patterns` list with `rpys`, `patterns`, `summary`
#'   and the reference `timeseries`.
#' @export
#' @examples
#' \dontrun{
#' x <- as_biblio_project(example_biblio())
#' biblium_rpys_patterns(x, min_citations=2)
#' biblium_rpys_patterns(x, median_mode="backward")
#' }
biblium_rpys_patterns <- function(x, min_citations=3L,
                                  median_mode=c("centered","backward"),
                                  median_window=5L, python=NULL) {
  median_mode <- match.arg(median_mode); x <- as_biblio_project(x)
  .bi_check_refs(x, "RPYS patterns")
  ans <- .bi_bridge_call("rpys_patterns",
    list(to_biblium(x), as.integer(min_citations), median_mode,
         as.integer(median_window)), python=python)
  structure(list(engine="biblium", median_mode=median_mode,
                 min_citations=as.integer(min_citations),
                 rpys=.bi_pyframe(ans$rpys),
                 patterns=.bi_pyframe(ans$patterns),
                 summary=.bi_pyframe(ans$summary),
                 timeseries=.bi_pyframe(ans$timeseries)),
            class="biblio_rpys_patterns")
}

#' Dual-map overlay of disciplines with Biblium 2.19
#'
#' ASJC-based analogue of the CiteSpace dual-map overlay: disciplines of the
#' citing corpus (from source titles) against disciplines of cited journals
#' (parsed from reference strings), with fractional counting by default.
#' Sources or references outside Biblium's bundled ASJC map contribute no
#' flow; `stats` reports the mapped coverage so an empty table is explained,
#' never silently presented as a finding.
#' @param x A `biblio_project` with references.
#' @param level ASJC level: `"Area"`, `"Field"` or `"Science"`.
#' @param fractional Fractional counting of multi-area citations.
#' @param min_flow Minimum flow kept in the table (stats use all flows).
#' @param python Optional Python executable.
#' @return A `biblio_dual_map` list with `flows`, flow `matrix`, per-area
#'   `summary` and coverage `stats`.
#' @export
#' @examples
#' \dontrun{
#' x <- as_biblio_project(example_biblio())
#' biblium_dual_map(x)
#' biblium_dual_map(x, level="Science", fractional=FALSE)
#' }
biblium_dual_map <- function(x, level=c("Area","Field","Science"),
                             fractional=TRUE, min_flow=1, python=NULL) {
  level <- match.arg(level); x <- as_biblio_project(x)
  .bi_check_refs(x, "Dual-map overlay")
  ans <- .bi_bridge_call("dual_map",
    list(to_biblium(x), level, isTRUE(fractional), as.numeric(min_flow)),
    python=python)
  flows <- .bi_pyframe(ans$flows)
  if (!nrow(flows))
    warning("Dual-map overlay found no mapped flows: citing sources and/or ",
            "cited journals are outside Biblium's ASJC map (see $stats ",
            "coverage).", call.=FALSE)
  structure(list(engine="biblium", level=level,
                 fractional=isTRUE(fractional), flows=flows,
                 matrix=.bi_labelled_frame(ans$matrix),
                 summary=.bi_pyframe(ans$summary), stats=ans$stats),
            class="biblio_dual_map")
}

#' VOSviewer-style term extraction with Biblium 2.19
#'
#' Candidate noun phrases from titles/abstracts, a binary document x term
#' matrix and Kullback-Leibler relevance scores (van Eck & Waltman, 2011);
#' the most relevant `share` of terms is kept (VOSviewer's default is 60\%).
#' Unlike Biblium's own default (`min_occurrences=10`), the default here is
#' 2 so small corpora still yield terms.
#' @param x A `biblio_project`.
#' @param fields Text fields: any of `"title"`, `"abstract"`.
#' @param max_len Maximum phrase length in words.
#' @param min_occurrences Minimum document occurrences per term.
#' @param share Share of most relevant terms kept, in (0, 1].
#' @param python Optional Python executable.
#' @return A `biblio_extract_terms` list with the ranked `terms` table,
#'   `term_list` and term `cooccurrence` matrix.
#' @export
#' @examples
#' \dontrun{
#' x <- as_biblio_project(example_biblio())
#' biblium_extract_terms(x, fields="title", min_occurrences=1)
#' biblium_extract_terms(x, min_occurrences=2, share=0.8)
#' }
biblium_extract_terms <- function(x, fields=c("title","abstract"),
                                  max_len=3L, min_occurrences=2L,
                                  share=0.6, python=NULL) {
  fields <- match.arg(fields, c("title","abstract"), several.ok=TRUE)
  x <- as_biblio_project(x)
  if (length(share) != 1L || is.na(share) || share <= 0 || share > 1)
    stop("`share` must lie in (0, 1].", call.=FALSE)
  txt <- unlist(lapply(fields, function(f) as.character(x$works[[f]])))
  if (!any(nzchar(trimws(txt %||% ""))))
    stop("No text in field(s) ", paste(fields, collapse=", "),
         " for term extraction.", call.=FALSE)
  cols <- unname(c(title="Title", abstract="Abstract")[fields])
  ans <- .bi_bridge_call("extract_terms",
    list(to_biblium(x), as.list(cols), as.integer(max_len),
         as.integer(min_occurrences), as.numeric(share)), python=python)
  structure(list(engine="biblium", fields=fields,
                 terms=.bi_pyframe(ans$terms),
                 term_list=as.character(ans$term_list),
                 cooccurrence=.bi_labelled_frame(ans$cooccurrence)),
            class="biblio_extract_terms")
}

#' Automatic methods text with Biblium 2.19
#'
#' Deterministic Methods paragraph assembled by Biblium from the dataset
#' (size, period) and the analyses actually run, with their parameters and
#' software references. Because a fresh Biblium object has run nothing,
#' `analyses` optionally names 2.19 analyses to execute first (with their
#' defaults) on the same object, so the text describes real computations:
#' any of `"citation_css"`, `"percentile_indicators"`, `"reference_age"`,
#' `"concentration"`, `"rpys_patterns"`, `"dual_map"`, `"extract_terms"`.
#' @param x A `biblio_project`.
#' @param language `"en"` or `"sl"` (Biblium's supported languages).
#' @param include_references Append the software/method references.
#' @param analyses Optional 2.19 analyses to run before generating text.
#' @param python Optional Python executable.
#' @return A `biblio_methods_text` list with the generated `text`.
#' @export
#' @examples
#' \dontrun{
#' x <- as_biblio_project(example_biblio())
#' biblium_methods_text(x)
#' biblium_methods_text(x, analyses=c("citation_css", "concentration"))
#' }
biblium_methods_text <- function(x, language=c("en","sl"),
                                 include_references=TRUE, analyses=NULL,
                                 python=NULL) {
  language <- match.arg(language); x <- as_biblio_project(x)
  known <- c("citation_css","percentile_indicators","reference_age",
             "concentration","rpys_patterns","dual_map","extract_terms")
  if (!is.null(analyses)) {
    bad <- setdiff(analyses, known)
    if (length(bad))
      stop("Unknown analyses: ", paste(bad, collapse=", "),
           ". Known: ", paste(known, collapse=", "), ".", call.=FALSE)
  }
  ans <- .bi_bridge_call("methods_text",
    list(to_biblium(x), language, isTRUE(include_references),
         if (is.null(analyses)) NULL else as.list(analyses)), python=python)
  structure(list(engine="biblium", language=language,
                 analyses=analyses %||% character(),
                 text=as.character(ans$text)),
            class="biblio_methods_text")
}

#' Print a Biblium methods text
#' @param x A `biblio_methods_text`.
#' @param ... Unused.
#' @return `x`, invisibly.
#' @export
print.biblio_methods_text <- function(x, ...) {
  cat(paste(x$text, collapse="\n"), "\n", sep="")
  invisible(x)
}

#' Permutation association tests with Biblium 2.19
#'
#' Group x entity association with permutation inference (chi-squared,
#' Cramer's V and cell residuals, BH-adjusted), valid with overlapping
#' groups and multi-valued entities. Biblium 2.19.1 advertises
#' `BiblioGroupAnalysis.association_tests(permutations=999)`; the bridge
#' calls it when the installed Biblium provides it and otherwise falls back
#' -- transparently, via the `method_used` field -- to the equivalent
#' permutation machinery of `associate_author_keywords()` /
#' `associate_authors()` (`inference="both"`). Results always come from
#' Biblium itself; nothing is approximated in R.
#' @param x A `biblio_project`.
#' @param groups Group definition accepted by [form_groups()].
#' @param entity `"keyword"` or `"author"`.
#' @param permutations Number of permutations (default 999).
#' @param seed Random seed.
#' @param python Optional Python executable.
#' @return A `biblio_association_tests` list with `method_used`, global
#'   statistics, adjusted cell p-values and the observed contingency table.
#' @export
#' @examples
#' \dontrun{
#' x <- as_biblio_project(example_biblio())
#' g <- ifelse(x$works$year < 2022, "early", "late")
#' biblium_association_tests(x, g, permutations=99, seed=1)
#' biblium_association_tests(x, g, entity="author", permutations=99, seed=1)
#' }
biblium_association_tests <- function(x, groups, entity=c("keyword","author"),
                                      permutations=999L, seed=NULL,
                                      python=NULL) {
  entity <- match.arg(entity); x <- as_biblio_project(x)
  if (length(permutations) != 1L || is.na(permutations) || permutations < 1L)
    stop("`permutations` must be a single positive integer.", call.=FALSE)
  G <- as.data.frame(form_groups(x, groups), check.names=FALSE)
  ans <- .bi_bridge_call("association_tests",
    list(to_biblium(x), G, entity, as.integer(permutations),
         if (is.null(seed)) NULL else as.integer(seed)), python=python)
  structure(list(engine="biblium", entity=entity,
                 method_used=ans$method_used,
                 permutations=as.integer(ans$permutations %||% permutations),
                 chi_square=as.numeric(ans$chi_square),
                 p_value=as.numeric(ans$p_value),
                 cramers_v=as.numeric(ans$cramers_v),
                 cramers_v_p=as.numeric(ans$cramers_v_p %||% NA_real_),
                 observed=.bi_labelled_frame(ans$observed),
                 residuals_p_adjusted=
                   if (is.null(ans$residuals_p_adjusted)) NULL
                   else .bi_labelled_frame(ans$residuals_p_adjusted),
                 extra=ans$extra),
            class="biblio_association_tests")
}
