# Transporte HTTP interno --------------------------------------------------
#
# Todas as chamadas as APIs abertas (OpenAlex, OpenCitations, NCBI
# E-utilities e ROR) passam por `.bi_transport()`, uma funcao interna
# injetavel: os testes offline substituem-na com
# `testthat::local_mocked_bindings(.bi_transport = ..., .package =
# "biblioIntegrator")` e exercitam paginacao, HTTP 429 e tetos sem rede
# (item 45; `httptest2` nao esta em Suggests, por isso mocks proprios).
# O contrato do transporte e uma lista com `status` (inteiro), `headers`
# (lista nomeada), `json` (JSON ja parseado com simplifyVector = FALSE, ou
# NULL) e `text` (corpo cru). Chaves de API nunca sao registradas em
# mensagens, proveniencia ou cache: cabecalhos sensiveis vao redigidos no
# objeto httr2 e qualquer texto de erro passa por `.bi_scrub_secrets()`.

`%||%` <- function(x, y) if (is.null(x) || length(x) == 0L) y else x

# Normaliza um segredo opcional: NULL/NA/"" viram NULL (ausente).
.bi_secret <- function(x) {
  if (is.null(x) || length(x) == 0L) return(NULL)
  x <- trimws(as.character(x)[1L])
  if (is.na(x) || !nzchar(x)) NULL else x
}

# Remove credenciais de textos de erro (query strings, Bearer, tokens).
.bi_scrub_secrets <- function(x) {
  x <- as.character(x)
  x <- gsub("(?i)(api_key|apikey|token|authorization|key)=[^&\\s\"']+",
            "\\1=<redacted>", x, perl = TRUE)
  x <- gsub("(?i)Bearer\\s+[^\\s\"']+", "Bearer <redacted>", x, perl = TRUE)
  x
}

.bi_header_val <- function(headers, name) {
  if (is.null(headers) || !length(headers)) return(NULL)
  nm <- tolower(names(headers))
  i <- match(tolower(name), nm)
  if (is.na(i)) return(NULL)
  v <- headers[[i]]
  if (is.null(v) || length(v) == 0L) return(NULL)
  as.character(v)[1L]
}

.bi_num <- function(x) {
  if (is.null(x) || length(x) == 0L) return(NA_real_)
  suppressWarnings(as.numeric(x)[1L])
}

# Retry-After: segundos ou data HTTP. X-RateLimit-Reset: segundos ate o
# reset ou epoch (valores grandes sao tratados como epoch).
.bi_retry_after <- function(headers) {
  ra <- .bi_header_val(headers, "retry-after")
  if (!is.null(ra)) {
    secs <- .bi_num(ra)
    if (is.finite(secs)) return(max(0, secs))
    when <- suppressWarnings(as.POSIXct(ra, format = "%a, %d %b %Y %H:%M:%S",
                                        tz = "GMT"))
    if (!is.na(when))
      return(max(0, as.numeric(difftime(when, Sys.time(), units = "secs"))))
  }
  reset <- .bi_num(.bi_header_val(headers, "x-ratelimit-reset"))
  if (is.finite(reset)) {
    if (reset > 1e9)
      return(max(0, reset - as.numeric(Sys.time())))
    return(max(0, reset))
  }
  NA_real_
}

# Classifica um 429: limite de taxa (retentavel com backoff) versus orcamento
# diario esgotado (retentar e inutil; o chamador deve guardar o cursor e
# retomar depois do reset). Usa corpo e cabecalhos quando presentes.
.bi_rate_info <- function(status, headers, json, text) {
  msg <- ""
  if (is.list(json)) {
    msg <- paste(c(json$error, json$message, json$code, json$detail),
                 collapse = " ")
  }
  if (!nzchar(trimws(msg)) && !is.null(text)) msg <- substr(text, 1L, 500L)
  low <- tolower(msg)
  remaining_usd <- .bi_num(.bi_header_val(headers, "x-ratelimit-remaining-usd"))
  kind <- "rate_limit"
  if (grepl("daily_budget|budget|insufficient|credits? (exhausted|depleted)|balance",
            low) ||
      (is.finite(remaining_usd) && remaining_usd <= 0)) {
    kind <- "daily_budget"
  } else if (grepl("requests_per_second|per second|too many requests", low)) {
    kind <- "requests_per_second"
  }
  list(status = as.integer(status), kind = kind,
       retry_after = .bi_retry_after(headers),
       remaining_usd = remaining_usd,
       cost_usd = .bi_num(.bi_header_val(headers, "x-ratelimit-cost-usd")),
       reset = .bi_header_val(headers, "x-ratelimit-reset"),
       limit = .bi_num(.bi_header_val(headers, "x-ratelimit-limit")),
       remaining = .bi_num(.bi_header_val(headers, "x-ratelimit-remaining")),
       message = .bi_scrub_secrets(trimws(msg)))
}

# Espera entre retentativas. Injetavel nos testes via
# options(biblioIntegrator.http_sleep = function(s) ...) para nao dormir.
.bi_http_sleep <- function(seconds) {
  f <- getOption("biblioIntegrator.http_sleep", NULL)
  if (is.function(f)) f(seconds)
  else if (is.finite(seconds) && seconds > 0) Sys.sleep(seconds)
  invisible(seconds)
}

.bi_transport <- function(req) {
  req <- httr2::req_error(req, is_error = function(resp) FALSE)
  resp <- httr2::req_perform(req)
  text <- tryCatch(httr2::resp_body_string(resp), error = function(e) "")
  json <- tryCatch(jsonlite::fromJSON(text, simplifyVector = FALSE),
                   error = function(e) NULL)
  list(status = as.integer(httr2::resp_status(resp)),
       headers = httr2::resp_headers(resp), json = json, text = text)
}

# Monta um pedido httr2 a partir de query/cabecalhos nomeados (NULLs fora).
# `redact` nomeia cabecalhos cujo valor o httr2 nao imprime nem expoe.
.bi_req <- function(url, query = list(), headers = list(),
                    redact = character()) {
  req <- httr2::request(url)
  query <- query[!vapply(query, is.null, logical(1L))]
  if (length(query))
    req <- do.call(httr2::req_url_query, c(list(req), query))
  headers <- headers[!vapply(headers, is.null, logical(1L))]
  if (length(headers)) {
    args <- c(list(req), headers)
    if (length(redact)) args$.redact <- intersect(redact, names(headers))
    req <- do.call(httr2::req_headers, args)
  }
  req
}

.bi_rate_condition <- function(info, context, resume_cursor = NULL) {
  bits <- character()
  if (is.finite(info$remaining_usd))
    bits <- c(bits, paste0("remaining USD ", format(info$remaining_usd)))
  if (is.finite(info$cost_usd))
    bits <- c(bits, paste0("cost USD ", format(info$cost_usd)))
  if (!is.null(info$reset)) bits <- c(bits, paste0("reset ", info$reset))
  if (is.finite(info$retry_after))
    bits <- c(bits, paste0("retry after ", format(info$retry_after), "s"))
  if (!is.null(resume_cursor))
    bits <- c(bits, paste0("resume cursor: ", resume_cursor))
  msg <- paste0(context, " rate limit (HTTP 429, ", info$kind, ")",
                if (length(bits)) paste0(": ", paste(bits, collapse = "; ")),
                ".")
  structure(list(message = msg, call = NULL, kind = info$kind,
                 status = info$status, rate_limit = info,
                 cursor = resume_cursor),
            class = c("biblio_rate_limit", "error", "condition"))
}

# GET JSON com retry/backoff. 429 de taxa e 502/503/504 retentam ate
# `max_retries` vezes honrando Retry-After (teto de 120s por espera);
# 429 de orcamento diario para de imediato com condicao `biblio_rate_limit`
# carregando o cursor de retomada, quando houver. Devolve o JSON parseado
# com atributos `rate_limit` (ultimos cabecalhos) e `status`.
.bi_http_get_json <- function(req, max_retries = 3L, context = "API",
                              resume_cursor = NULL,
                              allow_status = integer()) {
  max_retries <- max(0L, as.integer(max_retries)[1L])
  if (is.na(max_retries)) max_retries <- 3L
  attempt <- 0L
  repeat {
    attempt <- attempt + 1L
    resp <- tryCatch(.bi_transport(req), error = function(e) e)
    if (inherits(resp, "error")) {
      if (attempt <= max_retries) {
        .bi_http_sleep(min(60, 2^(attempt - 1L)))
        next
      }
      stop(context, " request failed: ",
           .bi_scrub_secrets(conditionMessage(resp)), call. = FALSE)
    }
    status <- as.integer(resp$status)[1L]
    info <- .bi_rate_info(status, resp$headers, resp$json, resp$text)
    if (identical(status, 429L)) {
      if (identical(info$kind, "daily_budget") || attempt > max_retries)
        stop(.bi_rate_condition(info, context, resume_cursor))
      wait <- if (is.finite(info$retry_after)) info$retry_after
              else min(60, 2^(attempt - 1L))
      .bi_http_sleep(min(120, wait))
      next
    }
    if (status %in% c(502L, 503L, 504L) && attempt <= max_retries) {
      .bi_http_sleep(min(60, 2^(attempt - 1L)))
      next
    }
    if (status >= 400L && !(status %in% allow_status)) {
      detail <- if (nzchar(info$message))
        paste0(": ", substr(info$message, 1L, 300L)) else ""
      stop(context, " request failed (HTTP ", status, ")", detail, ".",
           call. = FALSE)
    }
    if (is.null(resp$json) && status < 400L &&
        nzchar(trimws(resp$text %||% "")))
      stop(context, " returned a non-JSON response (HTTP ", status, ").",
           call. = FALSE)
    out <- resp$json
    if (is.null(out)) out <- list()
    attr(out, "rate_limit") <- info
    attr(out, "status") <- status
    return(out)
  }
}

.bi_join_unique <- function(x, sep = "; ") {
  x <- trimws(as.character(unlist(x, use.names = FALSE)))
  x <- unique(x[!is.na(x) & nzchar(x)])
  if (length(x)) paste(x, collapse = sep) else ""
}

.bi_orcid_clean <- function(x) {
  x <- trimws(as.character(unlist(x, use.names = FALSE)))
  x <- sub("^https?://orcid\\.org/", "", x)
  x[is.na(x)] <- ""
  x
}

# OpenAlex -----------------------------------------------------------------

.bi_openalex_authorships <- function(a) {
  au <- a$authorships
  if (is.null(au) || !length(au)) return(list())
  if (is.data.frame(au)) return(lapply(seq_len(nrow(au)),
                                       function(i) as.list(au[i, ])))
  au
}

# Uma obra OpenAlex -> linha harmonizavel + campos aditivos (SDG/ORCID).
# O campo legado do classificador Aurora nunca e lido: so
# `sustainable_development_goals` (item 21).
.bi_openalex_row <- function(a) {
  auth <- .bi_openalex_authorships(a)
  get_author <- function(q, field) {
    v <- q$author[[field]]
    if (is.null(v) || length(v) == 0L) "" else as.character(v)[1L]
  }
  names_ <- vapply(auth, get_author, character(1L), field = "display_name")
  author_orcids <- .bi_orcid_clean(vapply(auth, get_author, character(1L),
                                          field = "orcid"))
  raw_orcids <- .bi_orcid_clean(vapply(auth, function(q) {
    v <- q$raw_orcid
    if (is.null(v) || length(v) == 0L) "" else as.character(v)[1L]
  }, character(1L)))
  observed <- .bi_orcid_clean(c(
    a$observed_orcids,
    unlist(lapply(auth, function(q) c(q$observed_orcids,
                                      q$author$observed_orcids)),
           use.names = FALSE)))
  sdgs <- a$sustainable_development_goals
  sdg_names <- character()
  if (length(sdgs)) {
    sdg_names <- vapply(sdgs, function(q) {
      v <- q$display_name %||% q$id %||% ""
      as.character(v)[1L]
    }, character(1L))
  }
  kw <- a$keywords
  kw_names <- if (length(kw)) vapply(kw, function(q) {
    v <- q$display_name %||% ""
    as.character(v)[1L]
  }, character(1L)) else character()
  source <- ""
  if (!is.null(a$primary_location$source))
    source <- as.character(a$primary_location$source$display_name %||% "")[1L]
  list(
    row = data.frame(
      work_id = as.character(a$id %||% "")[1L],
      title = as.character(a$title %||% "")[1L],
      year = suppressWarnings(as.integer(a$publication_year %||% NA)),
      doi = as.character(a$doi %||% "")[1L],
      authors = paste(names_[nzchar(names_)], collapse = ";"),
      keywords = paste(kw_names[nzchar(kw_names)], collapse = ";"),
      citations = suppressWarnings(as.numeric(a$cited_by_count %||% 0))[1L],
      source = source, stringsAsFactors = FALSE),
    sustainable_development_goals = .bi_join_unique(sdg_names),
    author_orcids = .bi_join_unique(author_orcids),
    raw_orcids = .bi_join_unique(raw_orcids),
    observed_orcids = .bi_join_unique(observed),
    author_names = names_, author_orcid_by_name = author_orcids,
    raw_orcid_by_name = raw_orcids,
    observed_by_name = lapply(auth, function(q)
      .bi_join_unique(.bi_orcid_clean(c(q$observed_orcids,
                                        q$author$observed_orcids)))))
}

#' Fetch works from OpenAlex
#'
#' Searches the OpenAlex works endpoint with cursor pagination
#' (`cursor=*`, then `meta$next_cursor`) until `n` records are collected,
#' so requests above one page (and above 10,000 records) work. `per_page`
#' is capped at 100, the current API maximum.
#'
#' Since February 2026 the OpenAlex API expects an API key in production
#' and the old `mailto` polite pool is deprecated and ignored: `mailto` is
#' kept only for backward compatibility, warns when supplied, and is not
#' sent. Pass `api_key` or set the `OPENALEX_API_KEY` environment variable;
#' the key travels in the `Authorization: Bearer` header (redacted in
#' printed requests) and is never logged or stored. On HTTP 429 a
#' per-second rate limit is retried with exponential backoff honoring
#' `Retry-After`; a daily-budget limit (`X-RateLimit-Remaining-USD` at
#' zero, or a `daily_budget` error) stops immediately with a
#' `biblio_rate_limit` condition carrying the resume cursor.
#'
#' This package makes no use of the legacy `/relationships/` filters, so
#' there is nothing to migrate: any future link filtering should use
#' `/link-types/` (`link_type`), as legacy support ends 2027-03-01. The
#' retired Aurora SDG field is never read; goals come from
#' `sustainable_development_goals`.
#'
#' @param query Search string.
#' @param n Maximum records requested.
#' @param mailto Deprecated and ignored since February 2026; kept for
#'   backward compatibility and not sent to the API.
#' @param api_key OpenAlex API key. Defaults to the `OPENALEX_API_KEY`
#'   environment variable; empty means unauthenticated.
#' @param per_page Page size, capped at 100.
#' @param max_retries Retries on HTTP 429 (rate) and transient 5xx.
#' @return A `biblio_project`. Besides the harmonized columns, `works`
#'   gains `sustainable_development_goals`, `author_orcids`, `raw_orcids`
#'   and `observed_orcids` (`"; "`-joined, `""` when absent);
#'   `authors$orcid` and `authorships$raw_orcid` /
#'   `authorships$observed_orcids` are added when authorships exist. No
#'   existing column is removed.
#' @export
#' @examples
#' \dontrun{
#' fetch_openalex("silicon salinity plants",n=10)
#' fetch_openalex("soil carbon cover crops",n=5)
#' x <- fetch_openalex("soybean remote sensing",n=3); x$works
#' }
fetch_openalex <- function(query, n = 25, mailto = NULL,
                           api_key = Sys.getenv("OPENALEX_API_KEY"),
                           per_page = 100L, max_retries = 3L) {
  # validacao de entrada: n = 0 chegava a API e voltava HTTP 400, e consulta
  # vazia devolvia obras do acervo inteiro sem aviso
  if (!is.character(query) || length(query) != 1L || !nzchar(trimws(query)))
    stop("`query` must be a non-empty search string.", call. = FALSE)
  if (!is.numeric(n) || length(n) != 1L || is.na(n) || !is.finite(n) || n < 1)
    stop("`n` must be a positive number of records.", call. = FALSE)
  n <- as.integer(n)
  if (!is.null(mailto))
    warning("`mailto` is deprecated and ignored by OpenAlex since ",
            "February 2026; use `api_key` / OPENALEX_API_KEY instead. ",
            "The address was not sent.", call. = FALSE)
  per_page <- suppressWarnings(as.integer(per_page)[1L])
  if (is.na(per_page) || per_page < 1L)
    stop("`per_page` must be a positive integer.", call. = FALSE)
  per_page <- min(per_page, 100L)
  key <- .bi_secret(api_key)
  headers <- if (!is.null(key))
    list(Authorization = paste("Bearer", key)) else list()

  collected <- list()
  seen <- character()
  cursor <- "*"
  pages <- 0L
  last_rate <- NULL
  while (length(collected) < n && !is.null(cursor) && nzchar(cursor)) {
    want <- min(per_page, n - length(collected))
    req <- .bi_req("https://api.openalex.org/works",
                   query = list(search = query, per_page = want,
                                cursor = cursor),
                   headers = headers, redact = "Authorization")
    js <- .bi_http_get_json(req, max_retries = max_retries,
                            context = "OpenAlex", resume_cursor = cursor)
    last_rate <- attr(js, "rate_limit")
    pages <- pages + 1L
    results <- js$results
    if (is.null(results) || !length(results)) break
    for (a in results) {
      id <- as.character(a$id %||% "")[1L]
      if (nzchar(id) && id %in% seen) next
      if (nzchar(id)) seen <- c(seen, id)
      collected[[length(collected) + 1L]] <- a
      if (length(collected) >= n) break
    }
    next_cursor <- js$meta$next_cursor
    if (is.null(next_cursor) || length(next_cursor) == 0L ||
        is.na(next_cursor) || !nzchar(as.character(next_cursor)) ||
        identical(as.character(next_cursor), cursor)) break
    cursor <- as.character(next_cursor)
  }

  empty_extra <- c("sustainable_development_goals", "author_orcids",
                   "raw_orcids", "observed_orcids")
  if (!length(collected)) {
    x <- as_biblio_project(data.frame())
    for (nm in empty_extra) x$works[[nm]] <- character()
    return(x)
  }
  parsed <- lapply(collected, .bi_openalex_row)
  d <- do.call(rbind, lapply(parsed, `[[`, "row"))
  x <- as_biblio_project(d, source = "OpenAlex")
  # campos aditivos alinhados por linha (a harmonizacao nao os conhece)
  for (nm in empty_extra)
    x$works[[nm]] <- vapply(parsed, function(p) p[[nm]], character(1L))
  if (nrow(x$authors)) {
    orcid_by_name <- character()
    for (p in parsed) {
      ok <- nzchar(p$author_names) & nzchar(p$author_orcid_by_name)
      if (any(ok)) {
        add <- p$author_orcid_by_name[ok]
        names(add) <- p$author_names[ok]
        orcid_by_name <- c(orcid_by_name,
                           add[!names(add) %in% names(orcid_by_name)])
      }
    }
    hit <- unname(orcid_by_name[x$authors$display_name])
    hit[is.na(hit)] <- ""
    x$authors$orcid <- hit
  }
  if (nrow(x$authorships)) {
    raw <- character(nrow(x$authorships))
    obs <- character(nrow(x$authorships))
    author_name <- x$authors$display_name[
      match(x$authorships$author_id, x$authors$author_id)]
    for (i in seq_len(nrow(x$works))) {
      p <- parsed[[i]]
      rows <- which(x$authorships$work_id == x$works$work_id[i])
      for (r in rows) {
        j <- match(author_name[r], p$author_names)
        if (!is.na(j)) {
          raw[r] <- p$raw_orcid_by_name[j]
          obs[r] <- p$observed_by_name[[j]]
        }
      }
    }
    x$authorships$raw_orcid <- raw
    x$authorships$observed_orcids <- obs
  }
  details <- paste0("query=", query, "; n=", nrow(x$works), "; pages=",
                    pages, "; api_key=", if (is.null(key)) "absent"
                    else "present")
  if (!is.null(last_rate) && is.finite(last_rate$remaining_usd))
    details <- paste0(details, "; ratelimit_remaining_usd=",
                      format(last_rate$remaining_usd))
  .bi_add_provenance(x, "fetch_openalex", details)
}

# OpenCitations ------------------------------------------------------------

.bi_oc_env <- new.env(parent = emptyenv())
.bi_oc_env$last <- NULL

# OpenCitations Index API v2: 180 pedidos/minuto por IP (3/s).
.bi_oc_throttle <- function(min_interval = 1 / 3) {
  now <- Sys.time()
  if (!is.null(.bi_oc_env$last)) {
    elapsed <- as.numeric(difftime(now, .bi_oc_env$last, units = "secs"))
    if (is.finite(elapsed) && elapsed < min_interval)
      .bi_http_sleep(min_interval - elapsed)
  }
  .bi_oc_env$last <- Sys.time()
  invisible(NULL)
}

#' Normaliza um identificador para o PID exigido pela API do OpenCitations
#'
#' A API v2 espera o PID completo (`doi:10.xxxx/...`). Um DOI nu era recusado
#' com HTTP 400; a funcao acrescenta o prefixo e remove URLs do doi.org.
#' @param identifier Identificador informado pelo usuario.
#' @return Identificador no formato `doi:...`.
#' @noRd
.oc_pid <- function(identifier) {
  id <- trimws(as.character(identifier)[1L])
  if (is.na(id) || !nzchar(id)) stop("identifier is empty.", call. = FALSE)
  id <- sub("^https?://(dx\\.)?doi\\.org/", "", id)
  if (!grepl(":", id, fixed = TRUE)) id <- paste0("doi:", id)
  utils::URLencode(id, reserved = FALSE)
}

.bi_records_frame <- function(records) {
  if (is.null(records) || !length(records)) return(data.frame())
  if (is.data.frame(records)) return(records)
  cols <- unique(unlist(lapply(records, names), use.names = FALSE))
  if (!length(cols)) return(data.frame())
  rows <- lapply(records, function(r) {
    vals <- lapply(cols, function(cl) {
      v <- r[[cl]]
      if (is.null(v) || length(v) == 0L) NA_character_
      else if (length(v) == 1L && is.atomic(v)) as.character(v)
      else paste(as.character(unlist(v, use.names = FALSE)), collapse = "; ")
    })
    stats::setNames(as.data.frame(vals, stringsAsFactors = FALSE,
                                  check.names = FALSE), cols)
  })
  do.call(rbind, rows)
}

#' Fetch OpenCitations Index relations
#'
#' Uses the OpenCitations Index API v2
#' (`https://api.opencitations.net/index/v2/...`). An optional free token
#' (argument `token` or the `OPENCITATIONS_TOKEN` environment variable) is
#' sent in the `authorization` header and never logged. Requests are
#' throttled to the published 180/minute per IP and HTTP 429 responses are
#' retried with backoff. An identifier with no known relations (empty
#' response or HTTP 404) yields an empty data frame with a warning.
#' @param identifier DOI or supported persistent identifier.
#' @param direction `"citations"` or `"references"`.
#' @param token Optional OpenCitations token; defaults to the
#'   `OPENCITATIONS_TOKEN` environment variable.
#' @param max_retries Retries on HTTP 429 and transient 5xx.
#' @return A data frame returned by the OpenCitations API, with a
#'   `rate_limit` attribute carrying the last rate-limit headers.
#' @export
#' @examples
#' \dontrun{
#' fetch_opencitations("10.1038/nature12373")
#' fetch_opencitations("10.1038/nature12373",direction="references")
#' head(fetch_opencitations("10.1038/nature12373"))
#' }
fetch_opencitations <- function(identifier,
                                direction = c("citations", "references"),
                                token = Sys.getenv("OPENCITATIONS_TOKEN"),
                                max_retries = 3L) {
  direction <- match.arg(direction)
  id <- .oc_pid(identifier)
  tok <- .bi_secret(token)
  headers <- if (!is.null(tok)) list(authorization = tok) else list()
  req <- .bi_req(paste0("https://api.opencitations.net/index/v2/",
                        direction, "/", id),
                 headers = headers, redact = "authorization")
  .bi_oc_throttle()
  js <- .bi_http_get_json(req, max_retries = max_retries,
                          context = "OpenCitations", allow_status = 404L)
  status <- attr(js, "status")
  out <- .bi_records_frame(js)
  if (identical(as.integer(status), 404L) || !nrow(out))
    warning("OpenCitations returned no ", direction, " for this identifier.",
            call. = FALSE)
  attr(out, "rate_limit") <- attr(js, "rate_limit")
  out
}
