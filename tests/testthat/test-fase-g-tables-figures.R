## Fase G: tabelas/figuras (itens 71-84, 13) + pendencias da Fase F
## (item 67, forma completa do 68, biblio_table/autoplot p/ boot/bayes).
## Motores ausentes (brms/cmdstanr/Rbeast/mcp/gt/flextable neste
## ambiente) sao testados pelo erro claro; tinytable/ggplot2/bslib,
## quando presentes, sao exercitados de verdade.

fase_g_project <- function() as_biblio_project(example_biblio())

fase_g_boot <- function() {
  set.seed(1); cit <- rpois(60, 10)
  biblio_boot(function(i) c(mean_citations = mean(cit[i])),
              n = 60, B = 199, seed = 1)
}

fase_g_bayes <- function() {
  set.seed(1)
  d <- data.frame(journal = rep(c("A", "B", "C", "small"),
                                c(200, 200, 200, 5)),
                  top10 = c(rbinom(200, 1, 0.30), rbinom(200, 1, 0.10),
                            rbinom(200, 1, 0.18), c(1, 1, 0, 1, 0)))
  biblio_bayes_shrinkage(d, "journal", "beta_binomial",
                         value = "top10", seed = 42)
}

test_that("biblio_table engine=data confere contra o objeto (boot)", {
  b <- fase_g_boot()
  tab <- biblio_table(b, engine = "data")
  expect_identical(attr(tab, "source_data"), b$estimates)
  expect_match(tab$estimate_ci95, "^[0-9.]+ \\[[0-9.]+; [0-9.]+\\]$")
  parsed <- as.numeric(strsplit(gsub("\\[|\\]|;", " ",
                                     tab$estimate_ci95), "\\s+")[[1]])
  expect_equal(parsed, round(c(b$estimates$estimate,
                               b$estimates$ci95_lo,
                               b$estimates$ci95_hi), 2),
               tolerance = 0.011)
  expect_match(attr(tab, "notes"), "Engine: bca")
  expect_match(attr(tab, "notes"), "B = 199")
})

test_that("biblio_table metodos: bayes, grupo, projeto, rede, metrics, checklist", {
  fit <- fase_g_bayes()
  tab <- biblio_table(fit, engine = "data", style = "apa7")
  expect_identical(attr(tab, "source_data"), fit$estimates)
  expect_true(all(c("group", "n", "raw", "posterior_hdi95") %in%
                  names(tab)))
  expect_match(attr(tab, "notes"), "rope_pct is a proportion")

  x <- fase_g_project()
  g <- compare_groups(x, ifelse(x$works$year < 2022, "early", "late"),
                      permutations = 19, seed = 1)
  tab_g <- biblio_table(g, engine = "data")
  expect_equal(nrow(tab_g), nrow(association_residuals(g)))
  expect_match(attr(tab_g, "notes"), "Cramer's V")

  tab_p <- biblio_table(x, engine = "data")
  expect_identical(attr(tab_p, "source_data"), temporal_growth(x))

  net <- bibliographic_network(x, "coauthor")
  tab_n <- biblio_table(net, engine = "data")
  expect_equal(nrow(tab_n), igraph::vcount(net))
  expect_true(all(diff(as.numeric(tab_n$strength)) <= 1e-9))

  m <- biblio_metrics(x)
  tab_m <- biblio_table(m, engine = "data")
  expect_identical(attr(tab_m, "source_data"), m)
  expect_match(attr(tab_m, "caption"), "Author-level")

  chk <- biblio_checklist(x)
  tab_c <- biblio_table(chk, engine = "data")
  expect_identical(attr(tab_c, "source_data"), chk)
  expect_match(attr(tab_c, "notes"), "not_assessable")

  expect_error(biblio_table(list(a = 1), engine = "data"),
               "No `biblio_table\\(\\)` method")
  expect_error(biblio_table(m, engine = "data", digits = -1), "digits")
})

test_that("biblio_table tinytable real; gt/flextable erro claro se ausentes", {
  skip_if_not_installed("tinytable")
  b <- fase_g_boot()
  tab <- biblio_table(b)  # default tinytable, estilo qss
  expect_true(inherits(tab, "tinytable"))
  expect_identical(attr(tab, "biblio_style"), "qss")
  md <- tinytable::save_tt(tab, output = "markdown")
  expect_match(md, "mean_citations", fixed = TRUE)
  latex <- tinytable::save_tt(tab, output = "latex")
  expect_match(latex, "tabularray", fixed = TRUE)
  if (!requireNamespace("gt", quietly = TRUE))
    expect_error(biblio_table(b, engine = "gt"), "not installed")
  if (!requireNamespace("flextable", quietly = TRUE))
    expect_error(biblio_table(b, engine = "flextable"), "not installed")
})

test_that("theme_biblio_pub e biblio_save_figure validam dpi/tamanho", {
  skip_if_not_installed("ggplot2")
  th <- theme_biblio_pub("qss")
  expect_s3_class(th, "theme")
  expect_s3_class(theme_biblio_pub("apa7", colour = "bw"), "theme")

  x <- fase_g_project()
  p <- biblio_plot_trajectory(x)
  f_png <- tempfile(fileext = ".png")
  info <- biblio_save_figure(p, f_png, columns = 1)
  expect_true(file.exists(f_png))
  expect_equal(info$width, 3.3); expect_equal(info$dpi, 300)
  expect_gt(info$bytes, 1000)
  ## dimensoes reais do PNG: 3.3in x 2.475in a 300dpi
  hdr <- readBin(f_png, "raw", n = 24)
  px <- function(bytes) sum(as.integer(bytes) * 256^(3:0))
  expect_equal(px(hdr[17:20]), round(3.3 * 300), tolerance = 2)
  expect_equal(px(hdr[21:24]), round(2.475 * 300), tolerance = 2)

  f_pdf <- tempfile(fileext = ".pdf")
  info_pdf <- biblio_save_figure(p, f_pdf, columns = 2)
  expect_true(file.exists(f_pdf)); expect_gt(info_pdf$bytes, 1000)
  expect_true(is.na(info_pdf$dpi))

  f_tiff <- tempfile(fileext = ".tiff")
  expect_error(biblio_save_figure(p, f_tiff, dpi = 150),
               "below the editorial minimum of 300")
  expect_error(biblio_save_figure(p, f_tiff, kind = "line", dpi = 600),
               "minimum of 1000")
  expect_error(biblio_save_figure(p, tempfile(fileext = ".bmp")),
               "Unsupported figure extension")
  expect_error(biblio_save_figure(p, f_png, columns = 3), "columns")
  expect_warning(biblio_save_figure(p, tempfile(fileext = ".png"),
                                    width = 8, height = 4),
                 "above the QSS ceiling")
})

test_that("figuras 76-83 usam dados reais dos objetos", {
  skip_if_not_installed("ggplot2")
  x <- fase_g_project()

  p <- biblio_plot_trajectory(x)
  expect_s3_class(p, "ggplot")
  d <- attr(p, "biblio_data")
  expect_equal(sum(d$value[d$panel == "Documents"]), nrow(x$works))
  expect_equal(sum(d$value[d$panel == "Citations"]),
               sum(x$works$cited_by_count))

  counts <- c(8, 9, 11, 10, 9, 12, 24, 27, 25, 29, 26, 28)
  cp <- biblio_bayes_changepoint(counts, years = 2014:2025, seed = 42)
  p_cp <- biblio_plot_trajectory(cp)
  expect_equal(attr(p_cp, "biblio_data")$value, counts)
  expect_match(p_cp$labels$caption, "P\\(no change\\)")

  fit <- fase_g_bayes()
  p_sh <- biblio_plot_shrinkage(fit, rope = c(0.15, 0.25))
  d_sh <- attr(p_sh, "biblio_data")
  expect_equal(sort(d_sh$raw), sort(fit$estimates$raw))
  expect_equal(sort(d_sh$posterior_median),
               sort(fit$estimates$posterior_median))
  expect_error(biblio_plot_shrinkage(x), "biblio_bayes_shrinkage")

  b <- fase_g_boot()
  p_st <- biblio_plot_stability(b)
  expect_equal(attr(p_st, "biblio_data")$estimate, b$estimates$estimate)
  expect_s3_class(ggplot2::autoplot(b), "ggplot")
  expect_s3_class(ggplot2::autoplot(fit), "ggplot")
  expect_s3_class(ggplot2::autoplot(cp), "ggplot")

  e <- data.frame(citing_id = c("a", "b", "b", "c", "f", "g"),
                  cited_id = c("f", "f", "r1", "r1", "r1", "f"))
  suite <- disruption_suite("f", citation_edges = e)
  p_di <- biblio_plot_disruption(suite)
  expect_equal(attr(p_di, "biblio_data")$DI_star, suite$DI_star)

  smap <- thematic_strategic_map(x)
  p_sm <- biblio_plot_strategic(smap)
  expect_equal(nrow(attr(p_sm, "biblio_data")), nrow(smap))
  expect_s3_class(biblio_plot_strategic(x), "ggplot")

  set.seed(1)
  years_ref <- sample(1980:2020, 400, replace = TRUE)
  r <- rpys(years_ref)
  h <- data.frame(id = rep(c("dormant", "immediate"), each = 12),
                  year = rep(2000:2011, 2),
                  citations = c(rep(0, 9), 5, 40, 35,
                                40, 30, 20, 10, 5, 3, 2, 1, 1, 0, 0, 0))
  sb <- sleeping_beauties(h)
  p_rp <- biblio_plot_rpys(r, beauties = sb)
  expect_equal(sum(attr(p_rp, "biblio_data")$n), 400)
  expect_equal(attr(attr(p_rp, "biblio_data"), "awakening_years"),
               sb$awakening_year)

  s <- biblio_network_stability(x, fractions = c(0.7, 0.9), B = 19,
                                seed = 1)
  p_ns <- biblio_plot_network_stability(s)
  expect_equal(sort(unique(attr(p_ns, "biblio_data")$fraction)),
               c(0.7, 0.9))
  g <- bibliographic_network(x, "keyword")
  p_ns2 <- biblio_plot_network_stability(s, graph = g)
  expect_true(inherits(p_ns2, "patchwork") || inherits(p_ns2, "ggplot"))
  if (inherits(p_ns2, "patchwork"))
    expect_equal(sum(attr(p_ns2, "biblio_data")$communities$nodes),
                 igraph::vcount(g))

  p_pr <- biblio_plot_prisma_global(x)
  stages <- attr(p_pr, "biblio_data")
  expect_equal(stages$label[1], "not recorded in object")
  expect_match(stages$label[2], sprintf("n = %d", nrow(x$works)),
               fixed = TRUE)
})

test_that("figuras geradas em arquivo: tamanho e dimensoes conferidos", {
  skip_if_not_installed("ggplot2")
  x <- fase_g_project()
  figs <- list(
    trajectory = biblio_plot_trajectory(x),
    shrinkage = biblio_plot_shrinkage(fase_g_bayes()),
    stability = biblio_plot_stability(fase_g_boot()),
    strategic = biblio_plot_strategic(thematic_strategic_map(x)),
    prisma = biblio_plot_prisma_global(x))
  for (nm in names(figs)) {
    f <- tempfile(fileext = ".png")
    info <- biblio_save_figure(figs[[nm]], f, columns = 1.5)
    expect_true(file.exists(f), info = nm)
    expect_gt(info$bytes, 2000)
    hdr <- readBin(f, "raw", n = 24)
    px <- function(bytes) sum(as.integer(bytes) * 256^(3:0))
    expect_equal(px(hdr[17:20]), 1500, tolerance = 2)   # 5in x 300dpi
    expect_equal(px(hdr[21:24]), 1125, tolerance = 2)   # 3.75in
  }
})

test_that("item 13: plots existentes defensivos, formals intactos", {
  x <- fase_g_project()
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  expect_equal(sum(biblio_plot_annual(x)$n), nrow(x$works))
  expect_true(nrow(biblio_plot_terms(x, top_n = 3)) <= 3)
  expect_true(nrow(biblio_plot_sources(x, top_n = 2)) <= 2)
  expect_s3_class(biblio_plot_citations(x), "histogram")
  expect_error(biblio_plot_terms(x, top_n = 0), "top_n")
  expect_error(biblio_plot_sources(x, top_n = -1), "top_n")
  empty <- x; empty$works <- x$works[0, ]
  expect_error(biblio_plot_annual(empty), "Empty corpus")
  expect_identical(names(formals(biblio_plot_annual)), "x")
  expect_identical(names(formals(biblio_plot_terms)),
                   c("x", "top_n", "field"))
  expect_identical(names(formals(biblio_plot_sources)),
                   c("x", "top_n"))
  expect_identical(names(formals(biblio_plot_citations)), "x")
})

test_that("item 67: validacao e erro claro sem brms/cmdstanr", {
  d <- data.frame(citations = c(0, 3, 12, 0, 25, 8),
                  journal = rep(c("A", "B"), each = 3))
  expect_error(biblio_bayes_citations("citations ~ 1", d), "formula")
  expect_error(biblio_bayes_citations(citations ~ 1, d[0, ]),
               "non-empty")
  expect_error(biblio_bayes_citations(citations ~ absent, d),
               "not in `data`")
  expect_error(biblio_bayes_citations(
    citations ~ 1, transform(d, citations = -citations)),
    "non-negative")
  expect_error(biblio_bayes_citations(
    citations ~ 1, transform(d, citations = citations + 0.5)),
    "integer counts")
  if (!requireNamespace("brms", quietly = TRUE)) {
    expect_error(biblio_bayes_citations(
      citations ~ 1 + (1 | journal), d),
      "not installed.*brms|brms.*not installed")
    expect_error(biblio_bayes_citations(
      citations ~ 1 + (1 | journal), d),
      "Nothing was approximated")
  }
})

test_that("item 68 completo: validacao e erro claro sem Rbeast/mcp", {
  counts <- c(8, 9, 11, 10, 24, 27, 25, 29, 26, 28)
  expect_error(biblio_bayes_changepoint_full(counts[1:4]), ">= 6")
  expect_error(biblio_bayes_changepoint_full(-counts), "non-negative")
  expect_error(biblio_bayes_changepoint_full(
    data.frame(year = 2020:2025)), "year.*count")
  if (!requireNamespace("Rbeast", quietly = TRUE))
    expect_error(biblio_bayes_changepoint_full(
      counts, years = 2016:2025, engine = "Rbeast"),
      "Rbeast.*Nothing was approximated|Nothing was approximated")
  if (!requireNamespace("mcp", quietly = TRUE))
    expect_error(biblio_bayes_changepoint_full(
      counts, years = 2016:2025, engine = "mcp"),
      "Nothing was approximated")
})

test_that("item 84: biblio_app constroi (bslib se presente) e servidor responde", {
  skip_if_not_installed("shiny")
  app <- biblio_app(example_biblio())
  expect_s3_class(app, "shiny.appobj")
  expect_identical(names(formals(biblio_app)), "data")
  shiny::testServer(app, {
    session$setInputs(top_n = 5, years = c(1900, 2100), keyword = "",
                      ntype = "coauthor", minw = 1)
    expect_true(!is.null(output$summary))
    expect_true(!is.null(output$health))
    expect_true(!is.null(output$terms))
    expect_true(!is.null(output$centrality))
  })
})
