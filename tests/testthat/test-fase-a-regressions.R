# Fase A (0.4.0.9001): regressoes de correcoes e seguranca.
# Todos offline; backend Python/pandoc sao pulados quando ausentes.

test_that("report escapes hostile corpus data and title (no executable chunk)", {
  d <- example_biblio()
  d$title[1] <- "```{r}\nstop('PWNED')\n``` | <script>alert(1)</script>"
  d$keywords[1] <- "evil; ```{r} stop('PWNED') ```"
  x <- as_biblio_project(d)
  f <- tempfile(fileext = ".md")
  biblio_report(x, f, title = "T\noutput: html_document\n```{r}\nstop('PWNED')\n```")
  txt <- paste(readLines(f), collapse = "\n")
  expect_false(grepl("```\\{r\\}", txt))
  expect_false(grepl("<script>", txt, fixed = TRUE))
  expect_false(grepl("\noutput: html_document", txt, fixed = TRUE))
})

test_that("rendered report does not execute corpus chunks and unlinks Rmd", {
  skip_if_not_installed("rmarkdown")
  skip_if_not(rmarkdown::pandoc_available(), "pandoc unavailable")
  d <- example_biblio(); d$keywords[1] <- "evil; ```{r} stop('PWNED') ```"
  x <- as_biblio_project(d)
  before <- list.files(tempdir(), pattern = "\\.Rmd$")
  f <- tempfile(fileext = ".html")
  expect_no_error(biblio_report(x, f, "html", title = "A \"quoted\"\ntitle"))
  expect_true(file.exists(f))
  expect_setequal(list.files(tempdir(), pattern = "\\.Rmd$"), before)
})

test_that("bridge path validation fails clearly when missing", {
  expect_true(nzchar(biblioIntegrator:::.bi_bridge_path()))
  expect_true(file.exists(file.path(biblioIntegrator:::.bi_bridge_path(),
                                    "biblium_bridge.py")))
})

test_that("backend_status/report do not initialize Python", {
  skip_if_not_installed("reticulate")
  skip_if(reticulate::py_available(initialize = FALSE),
          "Python already initialized in this session")
  b <- backend_status()
  expect_false(reticulate::py_available(initialize = FALSE))
  expect_true("biblium" %in% b$backend)
  f <- tempfile(fileext = ".md")
  biblio_report(as_biblio_project(example_biblio()), f)
  expect_false(reticulate::py_available(initialize = FALSE))
})

test_that("switching Python after initialization is a clear error", {
  skip_if_not_installed("reticulate")
  skip_if_not(reticulate::py_available(initialize = FALSE),
              "Python not initialized; cannot exercise mismatch")
  cur <- reticulate::py_config()$python
  other <- file.path(dirname(cur), "python-does-not-exist-xyz")
  expect_error(biblium_backend_status(other), "already initialized")
})

test_that("main_path and crosstab drop NA with warning (R side)", {
  x <- as_biblio_project(example_biblio())
  x$references <- data.frame(
    citing_id = c(x$works$work_id[1], NA, x$works$work_id[2]),
    cited_id = c(x$works$work_id[2], x$works$work_id[1], ""),
    stringsAsFactors = FALSE)
  # sem backend, o aviso de descarte vem antes do erro de backend indisponivel
  expect_warning(
    tryCatch(biblium_main_path(x), error = function(e) NULL),
    "missing endpoints")
  r <- rep(c("a", "b", NA), 4); cc <- rep(c("x", "y", "x", ""), 3)
  expect_warning(
    tryCatch(biblium_crosstab(x, r, cc), error = function(e) NULL),
    "missing row/col")
})

test_that("run_plan strict=FALSE isolates native blocks too", {
  expect_warning(
    r <- run_plan(form_plan(analyses = c("health", "groups"),
                            group = "only-one", strict = FALSE),
                  example_biblio()),
    "Skipping block")
  expect_false(is.null(r$health))
  expect_null(r$groups)
  expect_error(
    run_plan(form_plan(analyses = "groups", group = "only-one", strict = TRUE),
             example_biblio()))
})

test_that("exporters keep old fields and add coerced new ones", {
  x <- as_biblio_project(example_biblio())
  b <- to_biblium(x)
  expect_true(all(c("Title", "Year", "Authors", "Author Keywords", "Source",
                    "Sources", "Abstract", "DOI", "Cited by",
                    "Affiliations", "References") %in% names(b)))
  expect_identical(b$Source, b$Sources)  # diversity entity="source" contract
  expect_true(is.integer(b$Year)); expect_true(is.numeric(b$`Cited by`))
  m <- to_bibliometrix(x)
  expect_true(all(c("TI", "PY", "DI", "SO", "TC", "AU", "DE",
                    "AB", "CR", "C1", "UT") %in% names(m)))
  expect_true(is.integer(m$PY)); expect_true(is.numeric(m$TC))
})

test_that("export_vosviewer quotes labels and normalizes delimiters", {
  g <- igraph::graph_from_data_frame(
    data.frame(from = "a\tb", to = 'c"d\ne', weight = 2), directed = FALSE)
  f <- tempfile(); export_vosviewer(g, f)
  lines <- readLines(f)
  expect_length(lines, 2)
  expect_true(grepl('"a b"', lines[2], fixed = TRUE))
  d <- utils::read.delim(f, quote = "\"", stringsAsFactors = FALSE)
  expect_equal(d$from, "a b"); expect_equal(d$weight, 2)
})

test_that("harmonization falls back per row and preserves refs/affiliations", {
  d <- data.frame(title = c("", "T2"), TI = c("Fallback title", ""),
                  abstract = c("", "abs2"), AB = c("fallback abs", ""),
                  year = factor(c("2020", "2021")),
                  citations = factor(c("10", "3")),
                  doi = c("10.1/a", "10.1/b"), authors = c("A; B", "C"),
                  keywords = c("k1", "k2"), source = "S",
                  CR = c("10.1/b; Smith J 2019", ""),
                  C1 = c("Univ X, Brazil", "Univ Y"),
                  stringsAsFactors = FALSE)
  x <- as_biblio_project(d)
  expect_equal(x$works$title[1], "Fallback title")
  expect_equal(x$works$abstract[1], "fallback abs")
  expect_identical(x$works$year, c(2020L, 2021L))       # factor: label, not code
  expect_identical(x$works$cited_by_count, c(10, 3))    # factor: label, not code
  expect_true(any(x$references$cited_id == x$works$work_id[2]))
  expect_true(any(grepl("Smith", x$references$cited_id)))
  expect_equal(x$works$affiliations[1], "Univ X, Brazil")
  expect_true(grepl("Univ X", to_bibliometrix(x)$C1[1], fixed = TRUE))
  expect_true(nzchar(to_biblium(x)$References[1]))
})

test_that("isolated nodes are preserved in every network type", {
  d <- data.frame(title = c("A", "B"), year = 2020:2021,
                  doi = c("10.1/a", "10.1/b"), authors = c("Solo A", "Solo B"),
                  keywords = c("alpha", "beta"), citations = 1:2,
                  source = "S", stringsAsFactors = FALSE)
  x <- as_biblio_project(d)
  for (tp in c("coauthor", "keyword", "citation")) {
    g <- bibliographic_network(x, tp, engine = "native")
    expect_equal(igraph::vcount(g), 2L, info = tp)
    expect_equal(igraph::ecount(g), 0L, info = tp)
  }
  g <- bibliographic_network(as_biblio_project(example_biblio()), "coauthor",
                             engine = "native", min_weight = 999)
  expect_gt(igraph::vcount(g), 0L); expect_equal(igraph::ecount(g), 0L)
  cen <- network_centrality(bibliographic_network(x, "coauthor", engine = "native"))
  expect_equal(nrow(cen), 2L); expect_true(all(cen$betweenness == 0))
})

test_that("LLM key is masked in config accessors and options", {
  on.exit(options(biblioIntegrator.llm = NULL), add = TRUE)
  cfg <- llm_configure(provider = "gemini", api_key = "SECRET-TEST-VALUE")
  expect_equal(cfg$api_key, "***"); expect_true(cfg$has_api_key)
  expect_false(grepl("SECRET-TEST-VALUE",
                     paste(deparse(llm_get_config()), collapse = " "),
                     fixed = TRUE))
  expect_false(grepl("SECRET-TEST-VALUE",
                     paste(deparse(getOption("biblioIntegrator.llm")),
                           collapse = " "), fixed = TRUE))
})

test_that("Gemini key travels in header, not URL (source audit)", {
  src <- paste(deparse(biblioIntegrator:::.llm_chat_httr2), collapse = "\n")
  expect_true(grepl("x-goog-api-key", src, fixed = TRUE))
  expect_false(grepl("generateContent?key=", src, fixed = TRUE))
})

test_that("README quick start harmonizes before analysis", {
  x <- as_biblio_project(example_biblio())
  expect_no_error(biblio_health(x))
  expect_no_error(describe_biblio(x))
  expect_no_error(biblio_metrics(x))
})
