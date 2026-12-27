# Fase C (itens 29-39): ponte biblium 2.19 + provisionamento opt-in.
# Offline: a ponte e substituida por mocks (local_mocked_bindings) e os
# testes com backend real sao pulados sem biblium. Nenhuma rede aqui.

.bi_mock_bridge <- function(fixtures) {
  calls <- new.env(parent = emptyenv()); calls$log <- list()
  mock <- function(fun, args, python = NULL) {
    calls$log[[length(calls$log) + 1L]] <- list(fun = fun, args = args)
    out <- fixtures[[fun]]
    if (is.null(out)) stop("unexpected bridge call: ", fun)
    out
  }
  list(mock = mock, calls = calls)
}

.bi_corpus_refs <- function() {
  d <- example_biblio()
  d$abstract <- paste("Soil carbon and silicon stress in crops.", d$title)
  d$references <- paste0(
    "Smith, J., Soil carbon dynamics, Soil Biology and Biochemistry, 50, ",
    "pp. 1-9, (2018); Doe, A., Silicon in plants, Plant and Soil, 400, ",
    "pp. 10-20, (2016)")
  as_biblio_project(d)
}

test_that("provisioning requirement strings cover core/network/full (29-30)", {
  expect_equal(biblioIntegrator:::.bi_biblium_requirement(),
               "biblium>=2.19.1")
  expect_equal(biblioIntegrator:::.bi_biblium_requirement("network"),
               "biblium[network]>=2.19.1")
  expect_equal(biblioIntegrator:::.bi_biblium_requirement("full", "==2.19.1"),
               "biblium[full]==2.19.1")
  expect_error(biblioIntegrator:::.bi_biblium_requirement("nope"))
  expect_warning(biblioIntegrator:::.bi_biblium_requirement(c("full", "geo")),
                 "redundant")
  # validacao de extras acontece antes de exigir reticulate (offline)
  expect_error(install_biblium_backend(extras = "nope"))
})

test_that("managed-venv opt-out blocks provisioning with guidance (29)", {
  old <- Sys.getenv("RETICULATE_USE_MANAGED_VENV", unset = NA)
  on.exit(if (is.na(old)) Sys.unsetenv("RETICULATE_USE_MANAGED_VENV")
          else Sys.setenv(RETICULATE_USE_MANAGED_VENV = old))
  Sys.setenv(RETICULATE_USE_MANAGED_VENV = "no")
  expect_true(biblioIntegrator:::.bi_managed_venv_optout())
  expect_error(biblium_require_backend(), "RETICULATE_USE_MANAGED_VENV")
  expect_error(biblium_require_backend(extras = "network"),
               "install_biblium_backend")
})

test_that("NUL bytes are stripped from raw/list/frame inputs (30)", {
  strip <- biblioIntegrator:::.bi_strip_nul
  expect_equal(strip(as.raw(c(97, 0, 98, 0))), "ab")
  expect_equal(strip(list(a = as.raw(c(120, 0, 121)), b = 1:2)),
               list(a = "xy", b = 1:2))
  d <- data.frame(txt = factor(c("a", "b")), n = 1:2)
  expect_equal(strip(d)$txt, c("a", "b"))
  expect_equal(strip("plain"), "plain")
})

test_that("nine 2.19 wrappers shape mocked bridge results (31-39)", {
  x <- .bi_corpus_refs()
  g <- ifelse(x$works$year < 2022, "early", "late")
  fx <- list(
    citation_css = list(
      summary = data.frame(Year = 2020L, beta1 = 20),
      classes = data.frame(Title = x$works$title, Year = x$works$year,
                           `Cited by` = x$works$cited_by_count,
                           `CSS Class` = "fairly cited", check.names = FALSE)),
    percentile_indicators = list(table = data.frame(
      `Source title` = "Soil Science", P = 2L, MNCS = 1.2,
      `PP(top 10%)` = 50, `PP(top 1%)` = 0, check.names = FALSE)),
    reference_age = list(
      by_year = data.frame(Year = 2020L, `Price index` = 40,
                           `Citing half-life` = 6, check.names = FALSE),
      overall = list(price_index = 40, citing_half_life = 6),
      per_doc = data.frame(Title = x$works$title, `Price index` = 50,
                           check.names = FALSE)),
    concentration = list(
      table = data.frame(Item = "Silva A", Value = 4),
      stats = list(gini = 0.3, theil = 0.2, hhi = 0.1),
      lorenz = data.frame(x = c(0, 1), y = c(0, 1))),
    rpys_patterns = list(
      rpys = data.frame(Year = 2018L, Citations = 12L),
      patterns = data.frame(Reference = "Smith 2018", Pattern = "Hot Paper"),
      summary = data.frame(Pattern = "Hot Paper", N = 1L),
      timeseries = data.frame(Reference = "Smith 2018", Year = 2020L)),
    dual_map = list(
      flows = data.frame(`Citing area` = "Agricultural and Biological Sciences",
                         `Cited area` = "Environmental Science", Flow = 2.5,
                         check.names = FALSE),
      matrix = data.frame(`Citing area` = "Agricultural and Biological Sciences",
                          `Environmental Science` = 2.5, check.names = FALSE),
      summary = data.frame(`Citing area` = "Agricultural and Biological Sciences",
                           Outflow = 2.5, check.names = FALSE),
      stats = list(coverage_docs = 0.5, coverage_refs = 0.4)),
    extract_terms = list(
      terms = data.frame(Term = "soil carbon", Occurrences = 5L,
                         Relevance = 0.9),
      term_list = "soil carbon",
      cooccurrence = data.frame(Term = "soil carbon", `soil carbon` = 5L,
                                check.names = FALSE)),
    methods_text = list(text = "Bibliographic records were retrieved ..."),
    association_tests = list(
      method_used = "associate_author_keywords (permutation inference)",
      permutations = 99L, chi_square = 12.3, p_value = 0.01,
      cramers_v = 0.4, cramers_v_p = 0.02,
      observed = data.frame(group = c("early", "late"), silicon = c(3, 1)),
      residuals_p_adjusted = data.frame(group = c("early", "late"),
                                        silicon = c(0.03, 0.03)),
      extra = list(disjoint = TRUE))
  )
  mb <- .bi_mock_bridge(fx)
  testthat::local_mocked_bindings(.bi_bridge_call = mb$mock,
                                  .package = "biblioIntegrator")

  css <- biblium_citation_css(x, by_year = TRUE, min_year_size = 2)
  expect_s3_class(css, "biblio_citation_css")
  expect_equal(nrow(css$classes), nrow(x$works))
  expect_true("work_id" %in% names(css$classes))

  pct <- biblium_percentile_indicators(x)
  expect_s3_class(pct, "biblio_percentile_indicators")
  expect_true(all(c("MNCS", "PP(top 10%)", "PP(top 1%)") %in% names(pct$table)))
  # entidade "source" vira a coluna Scopus que o biblium 2.19 procura
  expect_equal(mb$calls$log[[2]]$args[[2]], "Source title")

  age <- biblium_reference_age(x)
  expect_s3_class(age, "biblio_reference_age")
  expect_equal(age$overall$price_index, 40)
  expect_true("work_id" %in% names(age$per_doc))

  conc <- biblium_concentration(x, value = "citations")
  expect_s3_class(conc, "biblio_concentration")
  expect_equal(conc$stats$gini, 0.3)
  expect_equal(mb$calls$log[[4]]$args[[3]], "Cited by")

  rp <- biblium_rpys_patterns(x, min_citations = 2)
  expect_s3_class(rp, "biblio_rpys_patterns")
  expect_equal(rp$patterns$Pattern, "Hot Paper")

  dm <- biblium_dual_map(x)
  expect_s3_class(dm, "biblio_dual_map")
  expect_equal(rownames(dm$matrix), "Agricultural and Biological Sciences")
  expect_equal(dm$stats$coverage_docs, 0.5)

  et <- biblium_extract_terms(x, fields = "title", min_occurrences = 1)
  expect_s3_class(et, "biblio_extract_terms")
  expect_equal(et$term_list, "soil carbon")
  expect_equal(rownames(et$cooccurrence), "soil carbon")

  mt <- biblium_methods_text(x, analyses = "citation_css")
  expect_s3_class(mt, "biblio_methods_text")
  expect_output(print(mt), "Bibliographic records")

  at <- biblium_association_tests(x, g, permutations = 99, seed = 1)
  expect_s3_class(at, "biblio_association_tests")
  expect_equal(at$p_value, 0.01)
  expect_equal(rownames(at$observed), c("early", "late"))
  expect_match(at$method_used, "permutation")
})

test_that("wrapper input validation fires before any backend use (31-39)", {
  x <- as_biblio_project(example_biblio())  # sem referencias nem abstracts
  expect_error(biblium_citation_css(x, n_classes = 1), "n_classes")
  expect_error(biblium_percentile_indicators(x, thresholds = c(10, 100)),
               "thresholds")
  expect_error(biblium_reference_age(x), "references")
  expect_error(biblium_rpys_patterns(x), "references")
  expect_error(biblium_dual_map(x), "references")
  expect_error(biblium_extract_terms(x, fields = "abstract"), "No text")
  expect_error(biblium_extract_terms(x, fields = "title", share = 2), "share")
  expect_error(biblium_methods_text(x, analyses = "nope"), "Unknown analyses")
  expect_error(biblium_association_tests(x, rep(c("a", "b"), 6),
                                         permutations = 0), "permutations")
})

test_that("dual-map with no mapped flows warns and keeps coverage stats", {
  x <- .bi_corpus_refs()
  mb <- .bi_mock_bridge(list(dual_map = list(
    flows = data.frame(), matrix = data.frame(), summary = data.frame(),
    stats = list(coverage_docs = 0, coverage_refs = 0))))
  testthat::local_mocked_bindings(.bi_bridge_call = mb$mock,
                                  .package = "biblioIntegrator")
  expect_warning(dm <- biblium_dual_map(x), "ASJC")
  expect_equal(dm$stats$coverage_docs, 0)
})

# --- backend real (pulado sem biblium; exercitado no PC) -------------------
test_that("2.19 wrappers run against a real biblium backend", {
  skip_if_no_biblium()
  x <- .bi_corpus_refs()
  css <- biblium_citation_css(x)
  expect_s3_class(css, "biblio_citation_css")
  expect_equal(nrow(css$classes), nrow(x$works))

  pct <- biblium_percentile_indicators(x)
  expect_true(all(c("P", "MNCS", "PP(top 10%)", "PP(top 1%)") %in%
                    names(pct$table)))

  age <- biblium_reference_age(x)
  expect_true(is.finite(age$overall$price_index))
  expect_true(is.finite(age$overall$citing_half_life))

  conc <- biblium_concentration(x)
  expect_true(conc$stats$gini >= 0 && conc$stats$gini <= 1)
  expect_true(nrow(conc$lorenz) >= 2)

  rp <- biblium_rpys_patterns(x, min_citations = 2)
  expect_s3_class(rp, "biblio_rpys_patterns")

  dm <- suppressWarnings(biblium_dual_map(x, min_flow = 0))
  expect_s3_class(dm, "biblio_dual_map")
  expect_true(!is.null(dm$stats$coverage_docs))

  et <- biblium_extract_terms(x, fields = "title", min_occurrences = 1)
  expect_true(nrow(et$terms) >= 1)

  mt <- biblium_methods_text(x, analyses = "citation_css")
  expect_true(nzchar(mt$text))

  g <- ifelse(x$works$year < 2022, "early", "late")
  at <- biblium_association_tests(x, g, permutations = 99, seed = 1)
  expect_true(is.finite(at$chi_square))
  expect_true(at$p_value >= 0 && at$p_value <= 1)
  expect_true(nzchar(at$method_used))
})
