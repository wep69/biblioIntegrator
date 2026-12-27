## Fase G (itens 71-83 + metodos biblio_table/autoplot pendentes das
## fases E/F): tabelas editoriais multi-motor e figuras editoriais.
## Principios: (i) nenhum numero inventado -- cada tabela/figura le os
## valores do objeto recebido e guarda os dados plotados/tabulados em
## atributo para conferencia; (ii) motores pesados apenas em Suggests,
## via requireNamespace(), com erro claro se ausentes -- nunca uma
## aproximacao silenciosa; (iii) ggplot2/tinytable/gt/flextable nao sao
## Imports: sem ggplot2 as figuras param com erro claro e as tabelas
## continuam disponiveis em engine = "data".

utils::globalVariables(c(
  "year", "documents", "citations", "panel", "value", "group", "raw",
  "posterior_median", "lo", "hi", "term", "estimate", "DI_star",
  "DI_hash", "DI5", "classification", "centrality", "density",
  "cluster", "n_works", "n", "deviation", "baseline", "fraction",
  "metric", "community", "nodes", "x", "y", "label",
  "stage", "yend"))

.bi_require_pkg <- function(pkg, what) {
  if (!requireNamespace(pkg, quietly = TRUE))
    stop("Package `", pkg, "` is not installed. It is an optional ",
         "Suggests engine for ", what, "; install it with ",
         "install.packages(\"", pkg, "\"). Nothing was approximated ",
         "in R.", call. = FALSE)
  invisible(TRUE)
}

.bi_fmt_num <- function(v, digits) {
  out <- formatC(v, format = "f", digits = digits)
  out[!is.finite(v)] <- "NA"
  out
}

## incerteza compacta editorial: 1.42 [1.28; 1.57]
.bi_fmt_ci <- function(est, lo, hi, digits) {
  sprintf("%s [%s; %s]", .bi_fmt_num(est, digits),
          .bi_fmt_num(lo, digits), .bi_fmt_num(hi, digits))
}

## --- extracao de dados de tabela por classe (item 72) ------------------
## Devolve list(data = data.frame numerico de origem,
##              display = data.frame formatado p/ exibicao,
##              caption, notes). biblio_metrics() e biblio_checklist()
## devolvem data.frame sem classe propria (API existente intacta), por
## isso entram pelo metodo data.frame; a rede (igraph) entra pelo
## metodo igraph com a tabela de centralidade -- nao existe classe
## biblio_network nem biblio_metrics neste pacote, e nenhuma foi criada
## retroativamente para nao quebrar a API.
.bi_table_payload <- function(x, digits, caption, notes, ...) {
  UseMethod(".bi_table_payload")
}

.bi_payload <- function(data, display, caption, notes) {
  list(data = data, display = display, caption = caption, notes = notes)
}

.bi_format_df <- function(d, digits) {
  out <- d
  for (nm in names(out)) {
    if (is.numeric(out[[nm]]) && !is.integer(out[[nm]]))
      out[[nm]] <- .bi_fmt_num(out[[nm]], digits)
    else if (is.logical(out[[nm]]))
      out[[nm]] <- ifelse(is.na(out[[nm]]), "NA",
                          ifelse(out[[nm]], "yes", "no"))
    else out[[nm]] <- as.character(out[[nm]])
  }
  out
}

.bi_table_payload.data.frame <- function(x, digits, caption, notes, ...) {
  kind <- if (all(c("guideline", "item_id", "status") %in% names(x)))
    "checklist" else if (all(c("author", "h_index", "g_index") %in%
                             names(x))) "metrics" else "data"
  cap <- caption %||% switch(kind,
    checklist = "Reporting checklist audit (GLOBAL/BIBLIO, operationalized)",
    metrics = "Author-level bibliometric metrics",
    "Bibliometric table")
  nt <- notes %||% switch(kind,
    checklist = paste0("Status: pass/warn/fail from evidence in the ",
                       "object; not_assessable items must be supplied ",
                       "by the author. N = ", nrow(x), " items."),
    metrics = paste0("h = h-index; g = g-index; m = h / active years. ",
                     "N = ", nrow(x), " authors."),
    paste0("N = ", nrow(x), " rows."))
  .bi_payload(x, .bi_format_df(x, digits), cap, nt)
}

.bi_table_payload.default <- function(x, digits, caption, notes, ...) {
  stop("No `biblio_table()` method for class(es) ",
       paste(class(x), collapse = "/"),
       ". Supported: data.frame (incl. biblio_metrics()/",
       "biblio_checklist() output), biblio_group_comparison, ",
       "biblio_boot, biblio_bayes, biblio_bayes_glmmtmb, ",
       "biblio_bayes_citations, biblio_project and igraph networks.",
       call. = FALSE)
}

.bi_table_payload.biblio_boot <- function(x, digits, caption, notes, ...) {
  e <- x$estimates
  lo_cols <- grep("^ci[0-9]+_lo$", names(e), value = TRUE)
  display <- data.frame(term = e$term, stringsAsFactors = FALSE)
  for (lc in lo_cols) {
    lab <- sub("^ci([0-9]+)_lo$", "\\1", lc)
    display[[paste0("estimate_ci", lab)]] <- .bi_fmt_ci(
      e$estimate, e[[lc]], e[[sub("_lo$", "_hi", lc)]], digits)
  }
  display$se <- .bi_fmt_num(e$se, digits)
  display$bias <- .bi_fmt_num(e$bias, digits)
  display$interval_method <- e$interval_method
  cfg <- x$config
  .bi_payload(e, display,
    caption %||% paste0("Resampling estimates: ", cfg$statistic),
    notes %||% paste0(
      "Estimate [interval] per confidence level; SE = empirical ",
      "standard error; bias = estimated resampling bias. Engine: ",
      cfg$engine, "; B = ", cfg$B, " replicates; n = ", cfg$n,
      if (!is.null(cfg$seed)) paste0("; seed = ", cfg$seed) else "",
      "."))
}

.bi_table_payload.biblio_bayes <- function(x, digits, caption, notes, ...) {
  e <- x$estimates
  lo_cols <- grep("^hdi[0-9]+_lo$", names(e), value = TRUE)
  id_col <- intersect(c("group", "term"), names(e))[1L]
  centre <- if ("posterior_median" %in% names(e)) e$posterior_median
            else e$posterior_mean
  display <- data.frame(id = e[[id_col]], stringsAsFactors = FALSE)
  names(display) <- id_col
  if ("n" %in% names(e)) display$n <- e$n
  if ("raw" %in% names(e)) display$raw <- .bi_fmt_num(e$raw, digits)
  for (lc in lo_cols) {
    lab <- sub("^hdi([0-9]+)_lo$", "\\1", lc)
    display[[paste0("posterior_hdi", lab)]] <- .bi_fmt_ci(
      centre, e[[lc]], e[[sub("_lo$", "_hi", lc)]], digits)
  }
  if ("rope_pct" %in% names(e))
    display$rope_pct <- .bi_fmt_num(e$rope_pct, digits)
  .bi_payload(e, display,
    caption %||% paste0("Bayesian estimates (", x$family, ")"),
    notes %||% paste0(
      "Posterior median [HDI] per level; HDI = highest density ",
      "interval; rope_pct is a proportion on the 0-1 scale (x100 for ",
      "percent). Method: ", x$method, ". Priors/hyperparameters: ",
      paste(sprintf("%s=%.4g", names(x$priors), x$priors),
            collapse = ", "), ". ", x$config$limitation))
}

.bi_table_payload.biblio_bayes_glmmtmb <- function(x, digits, caption,
                                                    notes, ...) {
  e <- x$estimates
  display <- data.frame(
    component = e$component, term = e$term,
    estimate_ci95 = .bi_fmt_ci(e$estimate, e$ci95_lo, e$ci95_hi, digits),
    se = .bi_fmt_num(e$se, digits), z = .bi_fmt_num(e$z, digits),
    p_value = .bi_fmt_num(e$p_value, max(digits, 3L)),
    stringsAsFactors = FALSE)
  .bi_payload(e, display,
    caption %||% paste0("glmmTMB hurdle model (", x$config$family, ")"),
    notes %||% paste0(
      "Estimate [Wald 95% CI] -- frequentist Laplace/BLUP fit, not a ",
      "Bayesian posterior; intervals are never HDIs. AIC = ",
      round(x$aic, 1), "."))
}

.bi_table_payload.biblio_bayes_citations <- function(x, digits, caption,
                                                     notes, ...) {
  e <- x$estimates
  lo_cols <- grep("^hdi[0-9]+_lo$", names(e), value = TRUE)
  display <- data.frame(term = e$term, stringsAsFactors = FALSE)
  for (lc in lo_cols) {
    lab <- sub("^hdi([0-9]+)_lo$", "\\1", lc)
    display[[paste0("posterior_hdi", lab)]] <- .bi_fmt_ci(
      e$posterior_median, e[[lc]], e[[sub("_lo$", "_hi", lc)]], digits)
  }
  display$pd <- .bi_fmt_num(e$pd, digits)
  .bi_payload(e, display,
    caption %||% paste0("Full Bayesian citation model (", x$family, ")"),
    notes %||% paste0(
      "Posterior median [HDI]; pd = probability of direction. ",
      "Method: ", x$method, ". ", x$config$limitation))
}

.bi_table_payload.biblio_group_comparison <- function(x, digits, caption,
                                                      notes, ...) {
  d <- association_residuals(x)
  d <- d[order(-abs(d$residual)), , drop = FALSE]
  rownames(d) <- NULL
  display <- data.frame(
    group = d$group, entity = d$entity,
    observed = .bi_fmt_num(d$observed, digits),
    expected = .bi_fmt_num(d$expected, digits),
    residual = .bi_fmt_num(d$residual, digits),
    stringsAsFactors = FALSE)
  .bi_payload(d, display,
    caption %||% paste0("Group x ", x$entity, " association residuals"),
    notes %||% paste0(
      "Standardized residuals, ordered by |residual|. Chi-square = ",
      .bi_fmt_num(x$chi_square, digits), ", p = ",
      .bi_fmt_num(x$p_value, max(digits, 3L)), " (", x$p_method,
      "), Cramer's V = ", .bi_fmt_num(x$cramers_v, digits),
      ". Engine: ", x$engine, "."))
}

.bi_table_payload.biblio_project <- function(x, digits, caption, notes,
                                             ...) {
  d <- temporal_growth(x)
  .bi_payload(d, .bi_format_df(d, digits),
    caption %||% "Annual production and citations",
    notes %||% paste0("N = ", nrow(x$works), " works; growth_pct is ",
                      "the year-on-year change in documents (%)."))
}

.bi_table_payload.igraph <- function(x, digits, caption, notes, ...) {
  d <- network_centrality(x)
  d <- d[order(-d$strength, -d$degree), , drop = FALSE]
  rownames(d) <- NULL
  .bi_payload(d, .bi_format_df(d, digits),
    caption %||% "Network centrality",
    notes %||% paste0(
      "Ordered by strength. N = ", igraph::vcount(x), " nodes, ",
      igraph::ecount(x), " edges; betweenness is normalized with ",
      "inverse-weight distances."))
}

#' Editorial tables for bibliometric objects (items 71-73)
#'
#' Multi-engine S3 generic. `engine = "tinytable"` (default, light
#' Suggests engine; HTML/LaTeX/Typst/Markdown/DOCX/PNG/PDF via
#' [tinytable::save_tt()]), `"gt"` (HTML/Excel-oriented) and
#' `"flextable"` (DOCX/APA 7) render the formatted display table with
#' booktabs structure -- no vertical rules, three horizontal rules, no
#' colour in journal styles (`"qss"`, `"elsevier"`, `"springer"`;
#' `"apa7"` likewise uncoloured), compact uncertainty
#' (`1.42 [1.28; 1.57]`) and automatic footnotes with abbreviations,
#' `N` and the estimator. `engine = "data"` needs no extra package and
#' returns the formatted display `data.frame` with the numeric source
#' table, caption and notes in attributes (`source_data`, `caption`,
#' `notes`, `style`) -- the exportable form. Missing engines stop with
#' a clear error; nothing is approximated.
#'
#' Methods cover `biblio_boot`, `biblio_bayes`,
#' `biblio_bayes_glmmtmb`, `biblio_bayes_citations`,
#' `biblio_group_comparison`, `biblio_project`, igraph networks
#' (centrality table) and plain `data.frame`s -- which is how
#' [biblio_metrics()] and [biblio_checklist()] output enters, since
#' those functions return unclassed data frames and no class was added
#' retroactively (existing API intact; there is no `biblio_network`
#' class in this package).
#' @param x Object to tabulate (see Details).
#' @param engine Rendering engine.
#' @param style Editorial profile: `"qss"`, `"apa7"`, `"elsevier"` or
#'   `"springer"` (all booktabs, no vertical rules, no colour).
#' @param digits Decimal digits in formatted numbers.
#' @param caption,notes Optional overrides; defaults are built from the
#'   object (estimator, `N`, abbreviations).
#' @param ... Passed to the engine constructor.
#' @return Engine object (`tinytable`/`gt`/`flextable`), or for
#'   `engine = "data"` the formatted data frame with attributes.
#' @export
#' @examples
#' x <- as_biblio_project(example_biblio())
#' biblio_table(biblio_metrics(x), engine = "data")
#' biblio_table(x, engine = "data", style = "apa7")
#' set.seed(1); cit <- rpois(60, 10)
#' b <- biblio_boot(function(i) c(mean_citations = mean(cit[i])),
#'                  n = 60, B = 199, seed = 1)
#' biblio_table(b, engine = "data")
#' if (requireNamespace("tinytable", quietly = TRUE))
#'   biblio_table(b)
biblio_table <- function(x, engine = c("tinytable", "gt", "flextable",
                                       "data"),
                         style = c("qss", "apa7", "elsevier", "springer"),
                         digits = 2L, caption = NULL, notes = NULL, ...) {
  engine <- match.arg(engine); style <- match.arg(style)
  if (length(digits) != 1L || !is.finite(digits) || digits < 0)
    stop("`digits` must be a single non-negative number.", call. = FALSE)
  digits <- as.integer(digits)
  payload <- .bi_table_payload(x, digits, caption, notes, ...)
  display <- payload$display
  if (engine == "data") {
    attr(display, "source_data") <- payload$data
    attr(display, "caption") <- payload$caption
    attr(display, "notes") <- payload$notes
    attr(display, "style") <- style
    return(display)
  }
  if (engine == "tinytable") {
    .bi_require_pkg("tinytable", "biblio_table(engine = \"tinytable\")")
    tab <- tinytable::tt(display, caption = payload$caption,
                         notes = payload$notes, ...)
    ## booktabs: sem filetes verticais, 3 regras horizontais, sem cor
    tab <- tinytable::style_tt(tab, i = 0, line = "t", line_width = 0.08)
    tab <- tinytable::style_tt(tab, i = 0, line = "b", line_width = 0.05)
    tab <- tinytable::style_tt(tab, i = nrow(display), line = "b",
                               line_width = 0.08)
    attr(tab, "biblio_style") <- style
    attr(tab, "source_data") <- payload$data
    return(tab)
  }
  if (engine == "gt") {
    .bi_require_pkg("gt", "biblio_table(engine = \"gt\")")
    tab <- gt::gt(display, ...)
    tab <- gt::tab_header(tab, title = payload$caption)
    tab <- gt::tab_source_note(tab, source_note = payload$notes)
    tab <- gt::tab_options(
      tab, table.border.top.style = "solid",
      table.border.bottom.style = "solid",
      column_labels.border.bottom.style = "solid",
      table_body.hlines.style = "none",
      table_body.vlines.style = "none")
    attr(tab, "biblio_style") <- style
    attr(tab, "source_data") <- payload$data
    return(tab)
  }
  .bi_require_pkg("flextable", "biblio_table(engine = \"flextable\")")
  tab <- flextable::flextable(display, ...)
  tab <- flextable::theme_booktabs(tab)
  tab <- flextable::set_caption(tab, caption = payload$caption)
  tab <- flextable::add_footer_lines(tab, values = payload$notes)
  tab <- flextable::align(tab, align = "center", part = "all")
  attr(tab, "biblio_style") <- style
  attr(tab, "source_data") <- payload$data
  tab
}

## --- tema e exportacao (itens 74-75) -----------------------------------

.bi_palette <- function(colour) {
  if (colour == "bw") return(c("#000000", "#666666", "#999999",
                               "#333333", "#BBBBBB", "#555555"))
  ## Okabe-Ito, seguro para daltonismo
  c("#0072B2", "#D55E00", "#009E73", "#CC79A7", "#E69F00", "#56B4E9",
    "#F0E442", "#000000")
}

#' Editorial ggplot2 theme for bibliometric figures (item 74)
#'
#' Journal-calibrated profiles (`"qss"`, `"elsevier"`, `"springer"`,
#' `"apa7"`): Arial/Helvetica for QSS/Elsevier/Springer, Times for
#' APA 7 (falling back to the device default when the family is not
#' installed -- the family name is only a request to the device),
#' no panel grid colour, black axes, `linewidth` (ggplot2 4.0+)
#' instead of the deprecated `size`. Pair with [biblio_save_figure()]
#' for real column widths (1/1.5/2 columns, about 3.3/5/7 inches).
#' Colour use in the figure functions follows the colourblind-safe
#' Okabe-Ito palette, or greys with `colour = "bw"` for print.
#' @param style Journal profile.
#' @param base_size Base font size (points) at final size.
#' @param colour `"colourblind"` (Okabe-Ito) or `"bw"`.
#' @return A `ggplot2` theme object.
#' @export
#' @examples
#' if (requireNamespace("ggplot2", quietly = TRUE)) {
#'   theme_biblio_pub("qss")
#'   theme_biblio_pub("apa7", colour = "bw")
#' }
theme_biblio_pub <- function(style = c("qss", "elsevier", "springer",
                                       "apa7"),
                             base_size = 9,
                             colour = c("colourblind", "bw")) {
  style <- match.arg(style); colour <- match.arg(colour)
  .bi_require_pkg("ggplot2", "theme_biblio_pub()")
  family <- if (style == "apa7") "serif" else "sans"
  ggplot2::theme_bw(base_size = base_size, base_family = family) +
    ggplot2::theme(
      panel.grid.major = ggplot2::element_blank(),
      panel.grid.minor = ggplot2::element_blank(),
      panel.border = ggplot2::element_blank(),
      axis.line = ggplot2::element_line(colour = "black",
                                        linewidth = 0.4),
      axis.ticks = ggplot2::element_line(colour = "black",
                                         linewidth = 0.4),
      strip.background = ggplot2::element_blank(),
      strip.text = ggplot2::element_text(face = "bold"),
      legend.key = ggplot2::element_blank(),
      plot.title = ggplot2::element_text(face = "bold", hjust = 0),
      plot.caption = ggplot2::element_text(hjust = 0, colour = "grey30"))
}

.bi_gg <- function(what) .bi_require_pkg("ggplot2", what)

#' Save a figure at editorial size and resolution (item 75)
#'
#' Calibrated exporter: vector PDF/EPS/SVG (fonts requested embedded
#' via the cairo device when available) or raster TIFF/PNG.
#' `columns` maps to journal column widths (1 = 3.3 in, 1.5 = 5 in,
#' 2 = 7 in; QSS ceiling 7 x 10 in is enforced with a warning, not
#' silently). Raster resolution is validated against editorial
#' minima by `kind`: 300 dpi halftone/colour, 500 dpi
#' line + halftone, 1000 dpi bitmap line art -- asking for less is an
#' error naming the minimum, never a silent downgrade. Files above
#' 10 MB warn.
#' @param plot A `ggplot` object (or patchwork composite).
#' @param file Output path; extension selects the format
#'   (`pdf`, `eps`, `svg`, `tiff`/`tif`, `png`).
#' @param columns Journal columns: 1, 1.5 or 2 (ignored if `width`
#'   is given).
#' @param width,height Size in inches; `height` defaults to
#'   `0.75 * width`.
#' @param dpi Raster resolution; defaults to the editorial minimum
#'   for `kind`.
#' @param kind Artwork kind for the dpi minimum.
#' @return Invisibly, a list with `file`, `format`, `width`, `height`,
#'   `dpi` and `bytes` actually written.
#' @export
#' @examples
#' if (requireNamespace("ggplot2", quietly = TRUE)) {
#'   x <- as_biblio_project(example_biblio())
#'   f <- tempfile(fileext = ".png")
#'   biblio_save_figure(biblio_plot_trajectory(x), f, columns = 1)
#'   file.exists(f)
#' }
biblio_save_figure <- function(plot, file, columns = 2,
                               width = NULL, height = NULL, dpi = NULL,
                               kind = c("halftone", "line_halftone",
                                        "line")) {
  kind <- match.arg(kind)
  .bi_gg("biblio_save_figure()")
  ext <- tolower(tools::file_ext(file))
  format <- switch(ext, pdf = "pdf", eps = "eps", svg = "svg",
                   tiff = "tiff", tif = "tiff", png = "png",
                   stop("Unsupported figure extension `.", ext,
                        "`; use pdf/eps/svg/tiff/png.", call. = FALSE))
  if (is.null(width)) {
    if (!columns %in% c(1, 1.5, 2))
      stop("`columns` must be 1, 1.5 or 2 (or supply `width`).",
           call. = FALSE)
    width <- c("1" = 3.3, "1.5" = 5, "2" = 7)[[as.character(columns)]]
  }
  if (!is.finite(width) || width <= 0)
    stop("`width` must be positive.", call. = FALSE)
  if (is.null(height)) height <- 0.75 * width
  if (!is.finite(height) || height <= 0)
    stop("`height` must be positive.", call. = FALSE)
  if (width > 7 || height > 10)
    warning("Figure is ", width, " x ", height, " in, above the QSS ",
            "ceiling of 7 x 10 in.", call. = FALSE)
  min_dpi <- switch(kind, halftone = 300, line_halftone = 500,
                    line = 1000)
  raster <- format %in% c("tiff", "png")
  if (raster) {
    if (is.null(dpi)) dpi <- min_dpi
    if (!is.finite(dpi) || dpi < min_dpi)
      stop("dpi = ", dpi, " is below the editorial minimum of ",
           min_dpi, " dpi for kind = \"", kind, "\".", call. = FALSE)
  } else dpi <- NA_integer_
  dir.create(dirname(file), recursive = TRUE, showWarnings = FALSE)
  device <- switch(format,
    pdf = if (capabilities("cairo")) grDevices::cairo_pdf else "pdf",
    eps = if (capabilities("cairo")) grDevices::cairo_ps else "eps",
    svg = if (requireNamespace("svglite", quietly = TRUE))
            svglite::svglite else "svg",
    tiff = "tiff", png = "png")
  ggplot2::ggsave(file, plot = plot, device = device, width = width,
                  height = height, units = "in",
                  dpi = if (raster) dpi else 300)
  bytes <- file.info(file)$size
  if (is.finite(bytes) && bytes > 10 * 1024^2)
    warning("Figure file is ", round(bytes / 1024^2, 1),
            " MB, above the 10 MB editorial limit.", call. = FALSE)
  invisible(list(file = file, format = format, width = width,
                 height = height, dpi = dpi, bytes = bytes))
}

## --- figuras editoriais (itens 76-83) ----------------------------------
## Todas devolvem ggplot com attr "biblio_data" = dados reais plotados.

.bi_finish_plot <- function(p, data) {
  attr(p, "biblio_data") <- data
  p
}

#' Production and impact trajectory, separate panels (item 76)
#'
#' Annual documents and citations in vertically stacked panels with
#' free scales -- never dual axes. `x` is a `biblio_project`, a data
#' frame with `year`/`documents`/`citations` (e.g. [temporal_growth()]
#' output), or a `biblio_bayes` changepoint object (its stored counts
#' are plotted). With `changepoint` (a [biblio_bayes_changepoint()]
#' object, or the same object as `x`) the modal changepoint year is
#' marked and `P(no change)` is reported in the caption from the
#' object -- no probability is invented when no changepoint fit is
#' supplied.
#' @param x Project, annual data frame, or changepoint object.
#' @param changepoint Optional `biblio_bayes_changepoint()` object.
#' @param style,colour See [theme_biblio_pub()].
#' @return A `ggplot` with plotted data in `attr(, "biblio_data")`.
#' @export
#' @examples
#' if (requireNamespace("ggplot2", quietly = TRUE)) {
#'   x <- as_biblio_project(example_biblio())
#'   biblio_plot_trajectory(x)
#'   counts <- c(8, 9, 11, 10, 9, 12, 24, 27, 25, 29, 26, 28)
#'   fit <- biblio_bayes_changepoint(counts, years = 2014:2025,
#'                                   seed = 42)
#'   biblio_plot_trajectory(fit)
#' }
biblio_plot_trajectory <- function(x, changepoint = NULL,
                                   style = "qss",
                                   colour = c("colourblind", "bw")) {
  colour <- match.arg(colour); .bi_gg("biblio_plot_trajectory()")
  if (inherits(x, "biblio_bayes") && !is.null(x$changepoint)) {
    if (is.null(changepoint)) changepoint <- x
    annual <- data.frame(year = x$config$years,
                         documents = x$config$counts,
                         citations = NA_real_)
  } else if (inherits(x, "biblio_project")) {
    annual <- temporal_growth(x)
  } else if (is.data.frame(x) &&
             all(c("year", "documents") %in% names(x))) {
    annual <- x
    if (!"citations" %in% names(annual)) annual$citations <- NA_real_
  } else {
    stop("`x` must be a biblio_project, an annual data frame with ",
         "year/documents, or a biblio_bayes_changepoint() object.",
         call. = FALSE)
  }
  annual <- annual[order(annual$year), , drop = FALSE]
  long <- rbind(
    data.frame(year = annual$year, panel = "Documents",
               value = annual$documents, stringsAsFactors = FALSE),
    data.frame(year = annual$year, panel = "Citations",
               value = annual$citations, stringsAsFactors = FALSE))
  long <- long[is.finite(long$value), , drop = FALSE]
  if (!nrow(long)) stop("No finite annual values to plot.", call. = FALSE)
  long$panel <- factor(long$panel, levels = c("Documents", "Citations"))
  pal <- .bi_palette(colour)
  p <- ggplot2::ggplot(long, ggplot2::aes(x = year, y = value)) +
    ggplot2::geom_col(fill = pal[1L], width = 0.8) +
    ggplot2::geom_point(colour = pal[2L], size = 1.2) +
    ggplot2::facet_wrap(~panel, ncol = 1L, scales = "free_y") +
    ggplot2::labs(x = "Year", y = NULL,
                  title = "Annual production and impact") +
    theme_biblio_pub(style, colour = colour)
  caption <- NULL
  if (!is.null(changepoint)) {
    if (!inherits(changepoint, "biblio_bayes") ||
        is.null(changepoint$changepoint))
      stop("`changepoint` must be a biblio_bayes_changepoint() object.",
           call. = FALSE)
    cp <- changepoint$changepoint
    cp <- cp[cp$model == "changepoint", , drop = FALSE]
    modal <- cp$year[which.max(cp$probability)]
    p <- p + ggplot2::geom_vline(xintercept = modal - 0.5,
                                 colour = pal[2L], linewidth = 0.6,
                                 linetype = "dashed")
    caption <- sprintf(
      "Dashed line: modal changepoint year %s (posterior p = %.2f); P(no change) = %.2f (level-1 grid posterior).",
      modal, max(cp$probability), changepoint$p_no_change)
  }
  if (!is.null(caption)) p <- p + ggplot2::labs(caption = caption)
  .bi_finish_plot(p, long)
}

#' Shrinkage caterpillar: raw vs posterior (item 77)
#'
#' Per group: raw estimate (open point), posterior median (filled
#' point) and the widest HDI stored in the object, ordered by
#' posterior median. `rope` optionally shades a region of practical
#' equivalence. Only values stored in the `biblio_bayes` shrinkage
#' object are plotted.
#' @param x A [biblio_bayes_shrinkage()] object.
#' @param rope Optional `c(lower, upper)` ROPE band.
#' @param style,colour See [theme_biblio_pub()].
#' @return A `ggplot` with plotted data in `attr(, "biblio_data")`.
#' @export
#' @examples
#' if (requireNamespace("ggplot2", quietly = TRUE)) {
#'   set.seed(1)
#'   d <- data.frame(journal = rep(c("A", "B", "C", "small"),
#'                                 c(200, 200, 200, 5)),
#'                   top10 = c(rbinom(200, 1, 0.30), rbinom(200, 1, 0.10),
#'                             rbinom(200, 1, 0.18), c(1, 1, 0, 1, 0)))
#'   fit <- biblio_bayes_shrinkage(d, "journal", "beta_binomial",
#'                                 value = "top10", seed = 42)
#'   biblio_plot_shrinkage(fit, rope = c(0.15, 0.25))
#' }
biblio_plot_shrinkage <- function(x, rope = NULL, style = "qss",
                                  colour = c("colourblind", "bw")) {
  colour <- match.arg(colour); .bi_gg("biblio_plot_shrinkage()")
  if (!inherits(x, "biblio_bayes") ||
      !all(c("group", "raw", "posterior_median") %in%
           names(x$estimates)))
    stop("`x` must be a biblio_bayes_shrinkage() object.", call. = FALSE)
  rope <- .bi_bayes_check_rope(rope)
  e <- x$estimates
  lo_cols <- grep("^hdi[0-9]+_lo$", names(e), value = TRUE)
  if (!length(lo_cols)) stop("No HDI columns in the object.",
                             call. = FALSE)
  lc <- lo_cols[length(lo_cols)]
  d <- data.frame(group = e$group, raw = e$raw,
                  posterior_median = e$posterior_median,
                  lo = e[[lc]], hi = e[[sub("_lo$", "_hi", lc)]],
                  stringsAsFactors = FALSE)
  d <- d[is.finite(d$raw) & is.finite(d$lo) & is.finite(d$hi), ,
         drop = FALSE]
  if (!nrow(d)) stop("No finite estimates to plot.", call. = FALSE)
  d <- d[order(d$posterior_median), , drop = FALSE]
  d$group <- factor(d$group, levels = d$group)
  pal <- .bi_palette(colour)
  p <- ggplot2::ggplot(d, ggplot2::aes(x = posterior_median, y = group))
  if (!is.null(rope))
    p <- p + ggplot2::annotate("rect", xmin = rope[1L], xmax = rope[2L],
                               ymin = -Inf, ymax = Inf,
                               fill = pal[3L], alpha = 0.15)
  p <- p +
    ggplot2::geom_errorbar(ggplot2::aes(xmin = lo, xmax = hi),
                           orientation = "y", width = 0.25,
                           colour = pal[1L], linewidth = 0.5) +
    ggplot2::geom_point(ggplot2::aes(x = raw), shape = 1,
                        colour = pal[2L], size = 2) +
    ggplot2::geom_point(colour = pal[1L], size = 2) +
    ggplot2::labs(
      x = "Estimate (filled: posterior median + widest HDI; open: raw)",
      y = NULL, title = paste0("Shrinkage (", x$family, ", level 1)"),
      caption = if (!is.null(rope))
        sprintf("Shaded band: ROPE [%.3g; %.3g].", rope[1L], rope[2L])
        else NULL) +
    theme_biblio_pub(style, colour = colour)
  .bi_finish_plot(p, d)
}

#' Stability intervals, Leiden-style dot-whisker (item 78)
#'
#' Ordered dot-whisker of a `biblio_boot` object's estimates with the
#' widest interval stored in it (confidence or delete-d/subsample
#' stability interval, as labelled in the object). This is also the
#' `autoplot()` method for `biblio_boot`.
#' @param x A `biblio_boot` object.
#' @param style,colour See [theme_biblio_pub()].
#' @return A `ggplot` with plotted data in `attr(, "biblio_data")`.
#' @export
#' @examples
#' if (requireNamespace("ggplot2", quietly = TRUE)) {
#'   set.seed(1); cit <- rpois(60, 10)
#'   b <- biblio_boot(function(i) c(mean_citations = mean(cit[i])),
#'                    n = 60, B = 199, seed = 1)
#'   biblio_plot_stability(b)
#' }
biblio_plot_stability <- function(x, style = "qss",
                                  colour = c("colourblind", "bw")) {
  colour <- match.arg(colour); .bi_gg("biblio_plot_stability()")
  if (!inherits(x, "biblio_boot"))
    stop("`x` must be a biblio_boot object.", call. = FALSE)
  e <- x$estimates
  lo_cols <- grep("^ci[0-9]+_lo$", names(e), value = TRUE)
  if (!length(lo_cols)) stop("No interval columns in the object.",
                             call. = FALSE)
  lc <- lo_cols[length(lo_cols)]
  d <- data.frame(term = e$term, estimate = e$estimate,
                  lo = e[[lc]], hi = e[[sub("_lo$", "_hi", lc)]],
                  interval_method = e$interval_method,
                  stringsAsFactors = FALSE)
  d <- d[is.finite(d$estimate) & is.finite(d$lo) & is.finite(d$hi), ,
         drop = FALSE]
  if (!nrow(d)) stop("No finite estimates/intervals to plot.",
                     call. = FALSE)
  d <- d[order(d$estimate), , drop = FALSE]
  d$term <- factor(d$term, levels = d$term)
  pal <- .bi_palette(colour)
  p <- ggplot2::ggplot(d, ggplot2::aes(x = estimate, y = term)) +
    ggplot2::geom_errorbar(ggplot2::aes(xmin = lo, xmax = hi),
                           orientation = "y", width = 0.25,
                           colour = pal[1L], linewidth = 0.5) +
    ggplot2::geom_point(colour = pal[1L], size = 2) +
    ggplot2::labs(
      x = "Estimate with widest stored interval", y = NULL,
      title = x$config$statistic,
      caption = paste0("Engine: ", x$config$engine, "; B = ",
                       x$config$B, "; interval: ",
                       paste(unique(d$interval_method),
                             collapse = ", "), ".")) +
    theme_biblio_pub(style, colour = colour)
  .bi_finish_plot(p, d)
}

#' Disruption biplot DI* x DI# (item 79)
#'
#' Scatter of the Leydesdorff et al. (2021) decomposition from
#' [disruption_suite()] output: DI* (disruption share) against DI#
#' (consolidation share), point size by DI5 where defined, colour by
#' the object's own classification (disruptive / consolidating /
#' dual / neutral). Undefined rows (no citers or references) are
#' dropped with a warning, never plotted as zero.
#' @param x Data frame from [disruption_suite()].
#' @param style,colour See [theme_biblio_pub()].
#' @return A `ggplot` with plotted data in `attr(, "biblio_data")`.
#' @export
#' @examples
#' if (requireNamespace("ggplot2", quietly = TRUE)) {
#'   e <- data.frame(citing_id = c("a", "b", "b", "c", "f", "g"),
#'                   cited_id = c("f", "f", "r1", "r1", "r1", "f"))
#'   biblio_plot_disruption(disruption_suite("f", citation_edges = e))
#' }
biblio_plot_disruption <- function(x, style = "qss",
                                   colour = c("colourblind", "bw")) {
  colour <- match.arg(colour); .bi_gg("biblio_plot_disruption()")
  if (!is.data.frame(x) ||
      !all(c("DI_star", "DI_hash", "classification") %in% names(x)))
    stop("`x` must be disruption_suite() output with DI_star, ",
         "DI_hash and classification columns.", call. = FALSE)
  d <- x[is.finite(x$DI_star) & is.finite(x$DI_hash), , drop = FALSE]
  if (nrow(d) < nrow(x))
    warning(nrow(x) - nrow(d), " undefined focal work(s) dropped ",
            "from the biplot (not plotted as zero).", call. = FALSE)
  if (!nrow(d)) stop("No defined DI*/DI# rows to plot.", call. = FALSE)
  pal <- .bi_palette(colour)
  p <- ggplot2::ggplot(
      d, ggplot2::aes(x = DI_star, y = DI_hash,
                      colour = classification)) +
    ggplot2::geom_abline(slope = 1, intercept = 0, linetype = "dotted",
                         colour = "grey50", linewidth = 0.4) +
    ggplot2::geom_point(size = 2.2) +
    ggplot2::scale_colour_manual(values = pal) +
    ggplot2::labs(x = "DI* (disruption share)",
                  y = "DI# (consolidation share)",
                  colour = NULL, title = "Disruption biplot") +
    theme_biblio_pub(style, colour = colour)
  if ("DI5" %in% names(d) && any(is.finite(d$DI5)))
    p <- p + ggplot2::labs(caption = paste0(
      "DI5 range in plotted works: [",
      .bi_fmt_num(min(d$DI5, na.rm = TRUE), 2), "; ",
      .bi_fmt_num(max(d$DI5, na.rm = TRUE), 2), "]."))
  .bi_finish_plot(p, d)
}

#' Callon strategic diagram (item 80)
#'
#' Four-quadrant strategic diagram from [thematic_strategic_map()]
#' output (or a `biblio_project`, mapped first): centrality (external
#' cohesion) against density (internal cohesion), split at the
#' medians stored in the object's attributes, point size by works,
#' labelled by cluster. Quadrant names are the object's own.
#' @param x [thematic_strategic_map()] output or a `biblio_project`.
#' @param style,colour See [theme_biblio_pub()].
#' @return A `ggplot` with plotted data in `attr(, "biblio_data")`.
#' @export
#' @examples
#' if (requireNamespace("ggplot2", quietly = TRUE)) {
#'   x <- as_biblio_project(example_biblio())
#'   biblio_plot_strategic(thematic_strategic_map(x))
#' }
biblio_plot_strategic <- function(x, style = "qss",
                                  colour = c("colourblind", "bw")) {
  colour <- match.arg(colour); .bi_gg("biblio_plot_strategic()")
  if (inherits(x, "biblio_project")) x <- thematic_strategic_map(x)
  if (!is.data.frame(x) ||
      !all(c("centrality", "density", "cluster") %in% names(x)))
    stop("`x` must be thematic_strategic_map() output or a ",
         "biblio_project.", call. = FALSE)
  c_med <- attr(x, "centrality_median") %||% stats::median(x$centrality)
  d_med <- attr(x, "density_median") %||% stats::median(x$density)
  d <- x[is.finite(x$centrality) & is.finite(x$density), , drop = FALSE]
  if (!nrow(d)) stop("No finite centrality/density rows.", call. = FALSE)
  pal <- .bi_palette(colour)
  p <- ggplot2::ggplot(d, ggplot2::aes(x = centrality, y = density)) +
    ggplot2::geom_vline(xintercept = c_med, linetype = "dashed",
                        colour = "grey50", linewidth = 0.4) +
    ggplot2::geom_hline(yintercept = d_med, linetype = "dashed",
                        colour = "grey50", linewidth = 0.4) +
    ggplot2::geom_point(ggplot2::aes(size = n_works), colour = pal[1L]) +
    ggplot2::geom_text(ggplot2::aes(label = cluster), vjust = -0.9,
                       size = 3) +
    ggplot2::labs(x = "Centrality (external cohesion)",
                  y = "Density (internal cohesion)",
                  size = "Works", title = "Strategic diagram (Callon)",
                  caption = paste0(
                    "Quadrants split at medians (centrality ",
                    .bi_fmt_num(c_med, 2), ", density ",
                    .bi_fmt_num(d_med, 2),
                    "): motor / basic / niche / emerging_or_declining.")) +
    theme_biblio_pub(style, colour = colour)
  .bi_finish_plot(p, d)
}

#' RPYS spectrogram with sleeping-beauty awakening years (item 81)
#'
#' Reference Publication Year Spectroscopy: deviation of cited
#' reference counts from the rolling-median baseline (bars), counts
#' and baseline in the plotted data. `x` is [rpys()] output or a
#' numeric vector of reference years (passed to [rpys()]). With
#' `beauties` ([sleeping_beauties()] output) awakening years are
#' marked on the axis -- the articulation is visual only; no
#' correspondence between RPYS peaks and awakenings is asserted.
#' @param x [rpys()] output or numeric reference years.
#' @param beauties Optional [sleeping_beauties()] output.
#' @param style,colour See [theme_biblio_pub()].
#' @return A `ggplot` with plotted data in `attr(, "biblio_data")`.
#' @export
#' @examples
#' if (requireNamespace("ggplot2", quietly = TRUE)) {
#'   set.seed(1)
#'   biblio_plot_rpys(rpys(sample(1980:2020, 400, replace = TRUE,
#'                               prob = exp(-(2020:1980) / 25))))
#' }
biblio_plot_rpys <- function(x, beauties = NULL, style = "qss",
                             colour = c("colourblind", "bw")) {
  colour <- match.arg(colour); .bi_gg("biblio_plot_rpys()")
  if (is.numeric(x)) x <- rpys(x)
  if (!is.data.frame(x) ||
      !all(c("year", "n", "baseline", "deviation") %in% names(x)))
    stop("`x` must be rpys() output or numeric reference years.",
         call. = FALSE)
  d <- x[order(x$year), , drop = FALSE]
  pal <- .bi_palette(colour)
  p <- ggplot2::ggplot(d, ggplot2::aes(x = year, y = deviation)) +
    ggplot2::geom_col(fill = pal[1L], width = 0.8) +
    ggplot2::geom_hline(yintercept = 0, colour = "black",
                        linewidth = 0.4) +
    ggplot2::labs(x = "Reference publication year",
                  y = "Deviation from rolling-median baseline",
                  title = "RPYS spectrogram") +
    theme_biblio_pub(style, colour = colour)
  if (!is.null(beauties)) {
    if (!is.data.frame(beauties) ||
        !"awakening_year" %in% names(beauties))
      stop("`beauties` must be sleeping_beauties() output.",
           call. = FALSE)
    aw <- beauties[is.finite(beauties$awakening_year), , drop = FALSE]
    if (nrow(aw))
      p <- p + ggplot2::geom_rug(
        data = data.frame(year = aw$awakening_year),
        ggplot2::aes(x = year), inherit.aes = FALSE,
        colour = pal[2L], linewidth = 0.5) +
        ggplot2::labs(caption = paste0(
          "Rug marks: sleeping-beauty awakening years (n = ",
          nrow(aw), "); visual articulation only."))
    attr(d, "awakening_years") <- aw$awakening_year
  }
  .bi_finish_plot(p, d)
}

#' Network stability panel: topology + stability curves (item 82)
#'
#' Composite panel from a [biblio_network_stability()] object:
#' Spearman centrality-rank stability and community ARI against the
#' retained fraction of works (points are the object's estimates,
#' whiskers its widest stored interval). With `graph` (the
#' full-sample igraph network) a second panel shows Leiden/Louvain
#' community sizes of that network, composed with `patchwork` when
#' available; without it the stability panel is returned alone and
#' the caption says so -- topology is never fabricated.
#' @param x A [biblio_network_stability()] `biblio_boot` object.
#' @param graph Optional full-sample igraph network.
#' @param method Community method for the topology panel.
#' @param style,colour See [theme_biblio_pub()].
#' @return A `ggplot` (or patchwork composite) with plotted data in
#'   `attr(, "biblio_data")`.
#' @export
#' @examples
#' if (requireNamespace("ggplot2", quietly = TRUE)) {
#'   x <- as_biblio_project(example_biblio())
#'   s <- biblio_network_stability(x, fractions = c(0.7, 0.9),
#'                                 B = 19, seed = 1)
#'   biblio_plot_network_stability(s)
#' }
biblio_plot_network_stability <- function(x, graph = NULL,
                                          method = "louvain",
                                          style = "qss",
                                          colour = c("colourblind",
                                                     "bw")) {
  colour <- match.arg(colour); .bi_gg("biblio_plot_network_stability()")
  if (!inherits(x, "biblio_boot") ||
      !any(grepl("::", x$estimates$term)))
    stop("`x` must be a biblio_network_stability() object (terms ",
         "like \"0.7::spearman_rank\").", call. = FALSE)
  e <- x$estimates
  lo_cols <- grep("^ci[0-9]+_lo$", names(e), value = TRUE)
  lc <- lo_cols[length(lo_cols)]
  parts <- strsplit(e$term, "::", fixed = TRUE)
  d <- data.frame(
    fraction = suppressWarnings(as.numeric(vapply(parts, `[`,
                                                  character(1L), 1L))),
    metric = vapply(parts, `[`, character(1L), 2L),
    estimate = e$estimate, lo = e[[lc]],
    hi = e[[sub("_lo$", "_hi", lc)]], stringsAsFactors = FALSE)
  d <- d[is.finite(d$fraction) & is.finite(d$estimate), , drop = FALSE]
  if (!nrow(d)) stop("No finite stability estimates.", call. = FALSE)
  pal <- .bi_palette(colour)
  p <- ggplot2::ggplot(d, ggplot2::aes(x = fraction, y = estimate,
                                       colour = metric)) +
    ggplot2::geom_errorbar(ggplot2::aes(ymin = lo, ymax = hi),
                           width = 0.02, linewidth = 0.5) +
    ggplot2::geom_line(linewidth = 0.6) +
    ggplot2::geom_point(size = 2) +
    ggplot2::scale_colour_manual(values = pal) +
    ggplot2::labs(x = "Retained fraction of works",
                  y = "Stability (estimate + widest interval)",
                  colour = NULL, title = "Network stability") +
    theme_biblio_pub(style, colour = colour)
  if (is.null(graph)) {
    p <- p + ggplot2::labs(caption = paste0(
      "Stability panel only: supply `graph` for the community ",
      "topology panel."))
    return(.bi_finish_plot(p, d))
  }
  if (!inherits(graph, "igraph"))
    stop("`graph` must be an igraph network.", call. = FALSE)
  comm <- network_communities(graph, method = method)
  sizes <- as.data.frame(table(comm$community),
                         stringsAsFactors = FALSE)
  names(sizes) <- c("community", "nodes")
  sizes$community <- factor(sizes$community,
                            levels = sizes$community[order(-sizes$nodes)])
  p2 <- ggplot2::ggplot(sizes, ggplot2::aes(x = community, y = nodes)) +
    ggplot2::geom_col(fill = pal[3L], width = 0.8) +
    ggplot2::labs(x = paste0("Community (", method, ")"),
                  y = "Nodes", title = "Community topology") +
    theme_biblio_pub(style, colour = colour)
  if (!requireNamespace("patchwork", quietly = TRUE)) {
    warning("Package `patchwork` is not installed; returning the ",
            "stability panel only.", call. = FALSE)
    return(.bi_finish_plot(p, d))
  }
  out <- patchwork::wrap_plots(p2, p, ncol = 2L)
  attr(out, "biblio_data") <- list(stability = d, communities = sizes)
  out
}

#' PRISMA/GLOBAL flow diagram from project provenance (item 83)
#'
#' Flow boxes built only from what the object actually records:
#' works in the corpus, works with DOI, authors, keywords,
#' reference edges (and the in-corpus resolved share), plus the
#' provenance operations recorded. Screening stages the object does
#' not store (records identified/screened/excluded before import)
#' are shown as "not recorded in object" -- counts are never
#' invented (GLOBAL item 3.7 spirit).
#' @param x A `biblio_project`.
#' @param style,colour See [theme_biblio_pub()].
#' @return A `ggplot` with stage data in `attr(, "biblio_data")`.
#' @export
#' @examples
#' if (requireNamespace("ggplot2", quietly = TRUE)) {
#'   biblio_plot_prisma_global(as_biblio_project(example_biblio()))
#' }
biblio_plot_prisma_global <- function(x, style = "qss",
                                      colour = c("colourblind", "bw")) {
  colour <- match.arg(colour); .bi_gg("biblio_plot_prisma_global()")
  if (!inherits(x, "biblio_project"))
    stop("`x` must be a biblio_project.", call. = FALSE)
  w <- x$works
  n_doi <- sum(!is.na(w$doi) & nzchar(as.character(w$doi)))
  refs <- x$references
  n_refs <- if (is.null(refs)) 0L else nrow(refs)
  resolved <- if (n_refs) sum(refs$cited_id %in% w$work_id) else 0L
  prov <- x$provenance
  ops <- if (!is.null(prov) && nrow(prov))
    paste(unique(prov$operation), collapse = ", ") else "none recorded"
  stages <- data.frame(
    stage = c("Records identified / screened",
              "Works in corpus",
              "Works with DOI",
              "Authors / keyword links",
              "Reference edges (resolved in corpus)"),
    label = c("not recorded in object",
              sprintf("n = %d", nrow(w)),
              sprintf("n = %d (%.0f%%)", n_doi,
                      if (nrow(w)) 100 * n_doi / nrow(w) else NA),
              sprintf("%d authors; %d links", nrow(x$authors),
                      nrow(x$keywords)),
              sprintf("n = %d (%d resolved)", n_refs, resolved)),
    stringsAsFactors = FALSE)
  d <- data.frame(x = 0.5, y = rev(seq_len(nrow(stages))),
                  label = paste0(stages$stage, "\n", stages$label),
                  stringsAsFactors = FALSE)
  pal <- .bi_palette(colour)
  p <- ggplot2::ggplot(d, ggplot2::aes(x = x, y = y)) +
    ggplot2::geom_tile(width = 0.92, height = 0.72, fill = "white",
                       colour = pal[1L], linewidth = 0.6) +
    ggplot2::geom_text(ggplot2::aes(label = label), size = 3.2) +
    ggplot2::geom_segment(
      data = data.frame(x = 0.5, y = utils::head(d$y, -1L) - 0.36,
                        yend = utils::tail(d$y, -1L) + 0.36),
      ggplot2::aes(x = x, y = y, xend = x, yend = yend),
      inherit.aes = FALSE, colour = pal[1L], linewidth = 0.5,
      arrow = ggplot2::arrow(length = ggplot2::unit(0.12, "inches"))) +
    ggplot2::xlim(0, 1) +
    ggplot2::labs(x = NULL, y = NULL,
                  title = "Selection / cleaning flow (GLOBAL)",
                  caption = paste0("Provenance operations recorded: ",
                                   ops, ".")) +
    theme_biblio_pub(style, colour = colour) +
    ggplot2::theme(axis.text = ggplot2::element_blank(),
                   axis.ticks = ggplot2::element_blank(),
                   axis.line = ggplot2::element_blank())
  .bi_finish_plot(p, stages)
}

## --- autoplot (pendencias fases E/F) -----------------------------------

#' Autoplot a biblio_boot object (stability dot-whisker)
#' @param object A `biblio_boot` object.
#' @param ... Passed to [biblio_plot_stability()].
#' @return A `ggplot`.
#' @exportS3Method ggplot2::autoplot
autoplot.biblio_boot <- function(object, ...) {
  biblio_plot_stability(object, ...)
}

#' Autoplot a biblio_bayes object (shrinkage or trajectory)
#' @param object A `biblio_bayes` shrinkage or changepoint object.
#' @param ... Passed to [biblio_plot_shrinkage()] or
#'   [biblio_plot_trajectory()].
#' @return A `ggplot`.
#' @exportS3Method ggplot2::autoplot
autoplot.biblio_bayes <- function(object, ...) {
  if (all(c("group", "raw") %in% names(object$estimates)))
    return(biblio_plot_shrinkage(object, ...))
  if (!is.null(object$changepoint))
    return(biblio_plot_trajectory(object, ...))
  stop("autoplot() for this biblio_bayes object needs a shrinkage ",
       "or changepoint fit.", call. = FALSE)
}
