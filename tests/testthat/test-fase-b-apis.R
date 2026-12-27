# Fase B (itens 18-28, 45): APIs abertas 2025-2026, 100% offline.
# O transporte interno `.bi_transport` e substituido por mocks proprios
# (httptest2 nao esta em Suggests); nenhuma chamada de rede acontece aqui.

.bi_resp <- function(status = 200L, json = list(), headers = list()) {
  list(status = as.integer(status), headers = headers, json = json,
       text = "")
}
.bi_query <- function(req) {
  q <- sub("^[^?]*\\?", "", req$url)
  if (identical(q, req$url)) return(list())
  parts <- strsplit(q, "&", fixed = TRUE)[[1L]]
  out <- list()
  for (p in parts) {
    kv <- strsplit(p, "=", fixed = TRUE)[[1L]]
    out[[utils::URLdecode(kv[1L])]] <-
      if (length(kv) > 1L) utils::URLdecode(paste(kv[-1L], collapse = "="))
      else ""
  }
  out
}
.bi_local_opts <- function(...) {
  old <- options(...)
  pf <- parent.frame()
  pf$.bi_old_opts <- old
  do.call("on.exit", list(quote(options(.bi_old_opts)), add = TRUE),
          envir = pf)
  invisible(old)
}
.bi_work <- function(id, title = paste("Work", id)) {
  list(id = paste0("https://openalex.org/W", id), title = title,
       publication_year = 2024L, doi = paste0("https://doi.org/10.1000/x", id),
       cited_by_count = 3L,
       primary_location = list(source = list(display_name = "Journal")),
       keywords = list(list(display_name = "soil")),
       authorships = list(list(
         author = list(display_name = "Silva A",
                       orcid = "https://orcid.org/0000-0002-1825-0097"),
         raw_orcid = "0000-0002-1825-0097",
         observed_orcids = list("0000-0002-1825-0097"))),
       sustainable_development_goals = list(
         list(id = "https://metadata.un.org/sdg/13",
              display_name = "Climate Action")),
       # campo legado Aurora: nunca deve ser lido
       aurora_sdg = list(list(display_name = "LEGACY SHOULD NOT APPEAR")))
}

test_that("fetch_openalex paginates by cursor, caps per_page at 100, sends key header", {
  .bi_local_opts(biblioIntegrator.http_sleep = function(s) NULL)
  calls <- list()
  mock <- function(req) {
    q <- .bi_query(req)
    calls[[length(calls) + 1L]] <<- list(query = q, headers = names(req$headers),
                                         url = req$url)
    if (identical(q$cursor, "*")) {
      .bi_resp(json = list(
        meta = list(next_cursor = "cur2"),
        results = lapply(1:100, .bi_work)))
    } else {
      .bi_resp(json = list(meta = list(next_cursor = NULL),
                           results = lapply(101:105, .bi_work)))
    }
  }
  testthat::local_mocked_bindings(.bi_transport = mock,
                                  .package = "biblioIntegrator")
  x <- fetch_openalex("soil carbon", n = 105, api_key = "SECRET-KEY",
                      per_page = 200L)
  expect_equal(nrow(x$works), 105L)
  expect_equal(length(calls), 2L)
  expect_equal(calls[[1L]]$query$per_page, "100")
  expect_equal(calls[[1L]]$query$cursor, "*")
  expect_equal(calls[[2L]]$query$cursor, "cur2")
  expect_equal(calls[[2L]]$query$per_page, "5")
  expect_true("Authorization" %in% calls[[1L]]$headers)
  expect_false(any(grepl("SECRET-KEY", vapply(calls, `[[`, "", "url"))))
  expect_false(any(grepl("SECRET-KEY", x$provenance$details)))
})

test_that("fetch_openalex exposes SDG and ORCID fields additively; mailto warns and is not sent", {
  calls <- list()
  mock <- function(req) {
    calls[[length(calls) + 1L]] <<- req$url
    .bi_resp(json = list(meta = list(next_cursor = NULL),
                         results = list(.bi_work(1L))))
  }
  testthat::local_mocked_bindings(.bi_transport = mock,
                                  .package = "biblioIntegrator")
  expect_warning(
    x <- fetch_openalex("soil", n = 1, mailto = "a@b.org", api_key = ""),
    "deprecated and ignored")
  expect_false(any(grepl("mailto", calls)))
  expect_true(all(c("work_id", "title", "year", "doi", "source",
                    "cited_by_count", "sustainable_development_goals",
                    "author_orcids", "raw_orcids", "observed_orcids") %in%
                    names(x$works)))
  expect_equal(x$works$sustainable_development_goals, "Climate Action")
  expect_equal(x$works$author_orcids, "0000-0002-1825-0097")
  expect_equal(x$works$raw_orcids, "0000-0002-1825-0097")
  expect_equal(x$works$observed_orcids, "0000-0002-1825-0097")
  expect_equal(x$authors$orcid, "0000-0002-1825-0097")
  expect_equal(x$authorships$raw_orcid, "0000-0002-1825-0097")
})

test_that("fetch_openalex retries a per-second 429 honoring Retry-After", {
  sleeps <- numeric()
  .bi_local_opts(biblioIntegrator.http_sleep = function(s)
    sleeps <<- c(sleeps, s))
  n_calls <- 0L
  mock <- function(req) {
    n_calls <<- n_calls + 1L
    if (n_calls == 1L) {
      .bi_resp(429L, json = list(error = "requests_per_second"),
               headers = list("retry-after" = "2",
                              "x-ratelimit-remaining-usd" = "0.99"))
    } else {
      .bi_resp(json = list(meta = list(next_cursor = NULL),
                           results = list(.bi_work(7L))))
    }
  }
  testthat::local_mocked_bindings(.bi_transport = mock,
                                  .package = "biblioIntegrator")
  x <- fetch_openalex("soil", n = 1, api_key = "k")
  expect_equal(nrow(x$works), 1L)
  expect_equal(n_calls, 2L)
  expect_equal(sleeps, 2)
})

test_that("fetch_openalex stops on daily-budget 429 with resume cursor, no retry, no key leak", {
  .bi_local_opts(biblioIntegrator.http_sleep = function(s)
    stop("must not sleep on budget exhaustion"))
  n_calls <- 0L
  mock <- function(req) {
    n_calls <<- n_calls + 1L
    .bi_resp(429L, json = list(error = "daily_budget"),
             headers = list("x-ratelimit-remaining-usd" = "0",
                            "x-ratelimit-cost-usd" = "0.001",
                            "x-ratelimit-reset" = "3600"))
  }
  testthat::local_mocked_bindings(.bi_transport = mock,
                                  .package = "biblioIntegrator")
  err <- tryCatch(fetch_openalex("soil", n = 5, api_key = "SECRET-KEY"),
                  error = function(e) e)
  expect_s3_class(err, "biblio_rate_limit")
  expect_equal(err$kind, "daily_budget")
  expect_equal(err$cursor, "*")
  expect_equal(n_calls, 1L)
  expect_false(grepl("SECRET-KEY", conditionMessage(err), fixed = TRUE))
})

test_that("API errors scrub credentials echoed by the server", {
  mock <- function(req) .bi_resp(
    400L, json = list(error = "bad api_key=SECRET-KEY Bearer SECRET-KEY"))
  testthat::local_mocked_bindings(.bi_transport = mock,
                                  .package = "biblioIntegrator")
  err <- tryCatch(fetch_openalex("soil", n = 1, api_key = "SECRET-KEY"),
                  error = function(e) e)
  expect_false(grepl("SECRET-KEY", conditionMessage(err), fixed = TRUE))
})

test_that("fetch_opencitations sends token header, parses records, warns on empty", {
  .bi_local_opts(biblioIntegrator.http_sleep = function(s) NULL)
  oc_env <- getFromNamespace(".bi_oc_env", "biblioIntegrator")
  oc_env$last <- NULL
  seen <- list()
  mock <- function(req) {
    seen[[length(seen) + 1L]] <<- list(url = req$url,
                                       headers = names(req$headers))
    if (grepl("references", req$url)) return(.bi_resp(404L, json = list()))
    .bi_resp(json = list(list(citing = "doi:10.1/a", cited = "doi:10.1/b"),
                         list(citing = "doi:10.1/c", cited = "doi:10.1/b")))
  }
  testthat::local_mocked_bindings(.bi_transport = mock,
                                  .package = "biblioIntegrator")
  out <- fetch_opencitations("10.1/b", token = "OC-TOKEN")
  expect_equal(nrow(out), 2L)
  expect_true(grepl("index/v2/citations/doi:10.1/b", seen[[1L]]$url,
                    fixed = TRUE))
  expect_true("authorization" %in% seen[[1L]]$headers)
  expect_false(grepl("OC-TOKEN", seen[[1L]]$url, fixed = TRUE))
  expect_warning(fetch_opencitations("10.1/b", direction = "references",
                                     token = ""),
                 "no references")
})

test_that("biblio_import_pubmed sends tool/email/api_key, coerces integers, maps DOI/PMID", {
  .bi_local_opts(biblioIntegrator.cache = FALSE,
                 biblioIntegrator.http_sleep = function(s) NULL)
  calls <- list()
  mock <- function(req) {
    q <- .bi_query(req)
    calls[[length(calls) + 1L]] <<- list(url = req$url, query = q)
    if (grepl("esearch", req$url)) {
      .bi_resp(json = list(esearchresult = list(
        count = "5", retmax = "2", retstart = "0",
        idlist = list("111", "222"))),
        headers = list("x-ratelimit-limit" = "10",
                       "x-ratelimit-remaining" = "9"))
    } else {
      rec <- function(pmid, doi) list(
        uid = pmid, title = paste("Paper", pmid), pubdate = "2023 Jan",
        source = "J Test", authors = list(list(name = "Silva A")),
        articleids = list(list(idtype = "pubmed", value = pmid),
                          list(idtype = "doi", value = doi)))
      .bi_resp(json = list(result = list(uids = list("111", "222"),
                                         "111" = rec("111", "10.1000/a"),
                                         "222" = rec("222", "10.1000/b"))))
    }
  }
  testthat::local_mocked_bindings(.bi_transport = mock,
                                  .package = "biblioIntegrator")
  expect_warning(
    x <- biblio_import_pubmed("aspirin[Title]", retmax = 2L,
                              email = "a@b.org", tool = "mytool",
                              api_key = "NCBI-SECRET", use_cache = FALSE),
    "reports 5 hits")
  q <- calls[[1L]]$query
  expect_equal(q$tool, "mytool")
  expect_equal(q$email, "a@b.org")
  expect_equal(q$api_key, "NCBI-SECRET")
  expect_equal(q$retmax, "2")
  expect_equal(x$works$pmid, c("111", "222"))
  expect_equal(x$works$doi, c("10.1000/a", "10.1000/b"))
  expect_equal(x$works$year, c(2023L, 2023L))
  expect_false(any(grepl("NCBI-SECRET", x$provenance$details)))
})

test_that("biblio_import_pubmed partitions by date above 9,999 and reconciles PMIDs", {
  .bi_local_opts(biblioIntegrator.cache = FALSE,
                 biblioIntegrator.http_sleep = function(s) NULL)
  total <- 10001L
  dates <- as.Date("2010-01-01") + floor((seq_len(total) - 1) / total * 3650)
  esearch_queries <- list()
  mock <- function(req) {
    q <- .bi_query(req)
    if (grepl("esearch", req$url)) {
      esearch_queries[[length(esearch_queries) + 1L]] <<- q
      retmax <- as.integer(q$retmax); retstart <- as.integer(q$retstart)
      if (retmax > 9999L || retstart > 9998L) {
        return(.bi_resp(json = list(esearchresult = list(
          error = "retstart cannot be larger than 9998"))))
      }
      ids <- seq_len(total)
      if (!is.null(q$mindate)) {
        lo <- as.Date(q$mindate, format = "%Y/%m/%d")
        hi <- as.Date(q$maxdate, format = "%Y/%m/%d")
        ids <- ids[dates >= lo & dates <= hi]
      }
      page <- if (retmax == 0L) integer()
              else ids[seq_len(min(retmax, length(ids)))]
      .bi_resp(json = list(esearchresult = list(
        count = as.character(length(ids)),
        retmax = as.character(retmax), retstart = as.character(retstart),
        idlist = as.list(as.character(page)))))
    } else {
      pmids <- strsplit(q$id, ",", fixed = TRUE)[[1L]]
      result <- list(uids = as.list(pmids))
      for (pmid in pmids) {
        result[[pmid]] <- list(
          uid = pmid, title = paste("Paper", pmid), pubdate = "2015 Jan",
          source = "J Test", authors = list(list(name = "Silva A")),
          articleids = list(list(idtype = "doi",
                                 value = paste0("10.1000/", pmid))))
      }
      .bi_resp(json = list(result = result))
    }
  }
  testthat::local_mocked_bindings(.bi_transport = mock,
                                  .package = "biblioIntegrator")
  # sem aviso de reconciliacao: PMIDs unicos == count == retmax
  x <- biblio_import_pubmed("soil", retmax = total, use_cache = FALSE,
                            api_key = "")
  expect_equal(nrow(x$works), total)
  expect_equal(length(unique(x$works$pmid)), total)
  expect_true(any(vapply(esearch_queries, function(q)
    identical(q$datetype, "pdat"), logical(1L))))
  expect_true(all(vapply(esearch_queries, function(q)
    as.integer(q$retmax) <= 9999L && as.integer(q$retstart) <= 9998L,
    logical(1L))))
  expect_true(any(grepl("partitions=", x$provenance$details) &
                    !grepl("partitions=1;", x$provenance$details)))
})

test_that("enrich_countries default keeps OpenAlex fallback and adds no ROR columns", {
  .bi_local_opts(biblioIntegrator.cache = FALSE,
                 biblioIntegrator.http_sleep = function(s) NULL)
  urls <- character()
  mock <- function(req) {
    urls <<- c(urls, req$url)
    if (grepl("ror.org", req$url)) stop("ROR must not be called by default")
    .bi_resp(json = list(authorships = list(list(countries = list("BR")))))
  }
  testthat::local_mocked_bindings(.bi_transport = mock,
                                  .package = "biblioIntegrator")
  d <- data.frame(title = "T", year = 2024L, doi = "10.1000/a",
                  authors = "Silva A", affiliations = "Universidade X, Brazil",
                  stringsAsFactors = FALSE)
  x <- enrich_countries(as_biblio_project(d), use_cache = FALSE,
                        api_key = "")
  expect_equal(x$works$country, "BR")
  expect_false("ror_id" %in% names(x$works))
})

test_that("enrich_countries use_ror reconciles affiliations via ROR v2 with cache", {
  .bi_local_opts(biblioIntegrator.cache = FALSE,
                 biblioIntegrator.http_sleep = function(s) NULL)
  biblioIntegrator:::.bi_ror_cache_clear()
  on.exit(biblioIntegrator:::.bi_ror_cache_clear(), add = TRUE)
  ror_calls <- 0L
  mock <- function(req) {
    if (grepl("api.ror.org/v2/organizations", req$url, fixed = TRUE)) {
      ror_calls <<- ror_calls + 1L
      q <- .bi_query(req)
      expect_true(nzchar(q$affiliation))
      return(.bi_resp(json = list(
        number_of_results = 1L,
        items = list(list(
          score = 0.98, chosen = TRUE, matching_type = "EXACT",
          organization = list(
            id = "https://ror.org/012345678",
            names = list(list(value = "Universidade Federal da Paraiba",
                              types = list("ror_display"))),
            locations = list(list(geonames_details =
                                    list(country_code = "BR")))))))))
    }
    stop("OpenAlex must not be called when the work has no DOI")
  }
  testthat::local_mocked_bindings(.bi_transport = mock,
                                  .package = "biblioIntegrator")
  d <- data.frame(
    title = "T", year = 2024L, doi = "", authors = "Silva A",
    affiliations = "Universidade Federal da Paraiba, Areia, Brazil",
    stringsAsFactors = FALSE)
  cache_file <- tempfile(fileext = ".csv")
  x <- enrich_countries(as_biblio_project(d), use_cache = FALSE,
                        use_ror = TRUE, ror_cache = cache_file,
                        api_key = "")
  expect_equal(x$works$country, "BR")
  expect_equal(x$works$ror_id, "https://ror.org/012345678")
  expect_equal(x$works$ror_name, "Universidade Federal da Paraiba")
  expect_equal(x$works$ror_country, "BR")
  expect_true(file.exists(cache_file))
  expect_equal(ror_calls, 1L)
  # cache de memoria: segunda chamada nao bate na API
  enrich_countries(as_biblio_project(d), use_cache = FALSE, use_ror = TRUE,
                   ror_cache = cache_file, api_key = "")
  expect_equal(ror_calls, 1L)
  # cache em arquivo: memoria limpa, ainda sem chamada
  biblioIntegrator:::.bi_ror_cache_clear()
  enrich_countries(as_biblio_project(d), use_cache = FALSE, use_ror = TRUE,
                   ror_cache = cache_file, api_key = "")
  expect_equal(ror_calls, 1L)
})

test_that("ROR failure and low-score match keep the fallback (NA, warned)", {
  .bi_local_opts(biblioIntegrator.cache = FALSE,
                 biblioIntegrator.http_sleep = function(s) NULL)
  biblioIntegrator:::.bi_ror_cache_clear()
  on.exit(biblioIntegrator:::.bi_ror_cache_clear(), add = TRUE)
  mock <- function(req) {
    q <- .bi_query(req)
    if (grepl("Nowhere", q$affiliation)) return(.bi_resp(500L, json = list()))
    .bi_resp(json = list(items = list(list(
      score = 0.4, chosen = FALSE,
      organization = list(id = "https://ror.org/999999999",
                          names = list(list(value = "Wrong U",
                                            types = list("ror_display"))),
                          locations = list(list(geonames_details =
                                                  list(country_code = "US"))))))))
  }
  testthat::local_mocked_bindings(.bi_transport = mock,
                                  .package = "biblioIntegrator")
  d <- data.frame(title = c("A", "B"), year = 2024L, doi = "",
                  authors = "Silva A",
                  affiliations = c("Nowhere Institute", "Ambiguous College"),
                  stringsAsFactors = FALSE)
  expect_warning(
    x <- enrich_countries(as_biblio_project(d), use_cache = FALSE,
                          use_ror = TRUE,
                          ror_cache = tempfile(fileext = ".csv"),
                          api_key = ""),
    "ROR lookup failed")
  expect_true(all(is.na(x$works$country)))
  expect_true(all(is.na(x$works$ror_id)))
})

test_that("new API arguments have environment-variable defaults", {
  expect_equal(deparse(formals(fetch_openalex)$api_key),
               "Sys.getenv(\"OPENALEX_API_KEY\")")
  expect_equal(deparse(formals(biblio_import_pubmed)$api_key),
               "Sys.getenv(\"NCBI_API_KEY\")")
  expect_equal(deparse(formals(fetch_opencitations)$token),
               "Sys.getenv(\"OPENCITATIONS_TOKEN\")")
  expect_equal(deparse(formals(enrich_countries)$api_key),
               "Sys.getenv(\"OPENALEX_API_KEY\")")
  expect_false(formals(enrich_countries)$use_ror)
})
