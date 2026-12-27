# ROR API v2 (reconciliacao opcional de afiliacoes, item 28) ----------------
#
# A v1 da ROR foi descontinuada em dez/2025. A correspondencia de strings de
# afiliacao usa `GET https://api.ror.org/v2/organizations?affiliation=...`,
# que devolve itens com `score`/`chosen`/`matching_type` e a organizacao
# (`id`, `names`, `locations[].geonames_details.country_code`). Resultados
# ficam em cache de memoria (sessao) e, quando permitido, em CSV local.

.bi_ror_env <- new.env(parent = emptyenv())

.bi_ror_cache_clear <- function() {
  rm(list = ls(.bi_ror_env), envir = .bi_ror_env)
  invisible(NULL)
}

.bi_ror_key <- function(affiliation)
  tolower(trimws(gsub("\\s+", " ", as.character(affiliation)[1L])))

.bi_ror_parse <- function(js, min_score = 0.8) {
  empty <- list(ror_id = NA_character_, ror_name = NA_character_,
                country = NA_character_, score = NA_real_)
  items <- js$items
  if (is.null(items) || !length(items)) return(empty)
  # affiliation matching: item$organization; busca simples: item e a org
  orgs <- lapply(items, function(it)
    if (!is.null(it$organization)) it$organization else it)
  scores <- vapply(items, function(it) {
    s <- suppressWarnings(as.numeric(it$score %||% NA_real_))[1L]
    if (is.na(s)) 1 else s  # busca sem score: ordem da API decide
  }, numeric(1L))
  chosen <- vapply(items, function(it) isTRUE(it$chosen), logical(1L))
  pick <- if (any(chosen)) which(chosen)[1L] else which.max(scores)
  if (!any(chosen) && scores[pick] < min_score) return(empty)
  org <- orgs[[pick]]
  nm <- NA_character_
  if (length(org$names)) {
    vals <- vapply(org$names, function(z)
      as.character(z$value %||% "")[1L], character(1L))
    types <- lapply(org$names, function(z)
      as.character(unlist(z$types, use.names = FALSE)))
    is_display <- vapply(types, function(t) "ror_display" %in% t, logical(1L))
    nm <- if (any(is_display)) vals[which(is_display)[1L]] else vals[1L]
    if (!nzchar(nm)) nm <- NA_character_
  }
  countries <- character()
  if (length(org$locations)) {
    countries <- vapply(org$locations, function(loc) {
      v <- loc$geonames_details$country_code %||% loc$country_code %||% ""
      as.character(v)[1L]
    }, character(1L))
    countries <- unique(countries[nzchar(countries)])
  }
  list(ror_id = if (!is.null(org$id)) as.character(org$id)[1L]
                else NA_character_,
       ror_name = nm,
       country = if (length(countries)) paste(countries, collapse = "; ")
                 else NA_character_,
       score = scores[pick])
}

# Resolve uma afiliacao contra a ROR v2, com cache memoria + arquivo.
# Falhas de rede/API devolvem NA (o fallback OpenAlex permanece), com aviso.
.bi_ror_lookup <- function(affiliation, cache_file = NULL,
                           max_retries = 3L) {
  key <- .bi_ror_key(affiliation)
  if (exists(key, envir = .bi_ror_env, inherits = FALSE))
    return(get(key, envir = .bi_ror_env, inherits = FALSE))
  if (!is.null(cache_file) && file.exists(cache_file)) {
    cached <- tryCatch(utils::read.csv(cache_file, check.names = FALSE,
                                       stringsAsFactors = FALSE),
                       error = function(e) NULL)
    if (!is.null(cached) && "affiliation" %in% names(cached)) {
      i <- match(key, tolower(trimws(gsub(
        "\\s+", " ", as.character(cached$affiliation)))))
      if (!is.na(i)) {
        out <- list(ror_id = as.character(cached$ror_id[i]),
                    ror_name = as.character(cached$ror_name[i]),
                    country = as.character(cached$country[i]),
                    score = suppressWarnings(as.numeric(cached$score[i])))
        assign(key, out, envir = .bi_ror_env)
        return(out)
      }
    }
  }
  req <- .bi_req("https://api.ror.org/v2/organizations",
                 query = list(affiliation = affiliation))
  js <- tryCatch(.bi_http_get_json(req, max_retries = max_retries,
                                   context = "ROR API"),
                 error = function(e) e)
  if (inherits(js, "error")) {
    warning("ROR lookup failed for affiliation '", affiliation, "': ",
            .bi_scrub_secrets(conditionMessage(js)),
            " Keeping the OpenAlex country fallback.", call. = FALSE)
    out <- list(ror_id = NA_character_, ror_name = NA_character_,
                country = NA_character_, score = NA_real_)
  } else {
    out <- .bi_ror_parse(js)
  }
  assign(key, out, envir = .bi_ror_env)
  if (!is.null(cache_file)) {
    dir.create(dirname(cache_file), recursive = TRUE, showWarnings = FALSE)
    row <- data.frame(affiliation = affiliation, ror_id = out$ror_id,
                      ror_name = out$ror_name, country = out$country,
                      score = out$score, stringsAsFactors = FALSE)
    old <- if (file.exists(cache_file))
      tryCatch(utils::read.csv(cache_file, check.names = FALSE,
                               stringsAsFactors = FALSE),
               error = function(e) NULL) else NULL
    all <- if (!is.null(old) && nrow(old)) rbind(old, row) else row
    tryCatch(utils::write.csv(all, cache_file, row.names = FALSE),
             error = function(e) NULL)
  }
  out
}

#' Enrich works with author countries from OpenAlex
#'
#' Looks up each DOI once (cached on disk) and records the authors'
#' countries. Prerequisite for [biblium_geo()].
#'
#' With `use_ror = TRUE` (opt-in; default off, so the OpenAlex DOI lookup
#' above is unchanged), affiliation strings in `works$affiliations` are
#' additionally reconciled against the ROR API v2 affiliation-matching
#' endpoint, with an in-memory cache plus a local CSV cache
#' (`ror_cache`, or the package cache directory when caching is on).
#' ROR results only fill `works$country` where OpenAlex found nothing;
#' they never overwrite it. The retired ROR v1 is not used.
#' @param x A `biblio_project`.
#' @param use_cache Logical: reuse the on-disk cache.
#' @param email Deprecated and ignored by OpenAlex since February 2026;
#'   kept for backward compatibility and not sent.
#' @param use_ror Logical: also reconcile `works$affiliations` against
#'   the ROR API v2 (opt-in).
#' @param ror_cache Optional path for the ROR CSV cache. Defaults to the
#'   package cache directory when `use_cache` and the master cache switch
#'   are on; otherwise memory-only.
#' @param api_key OpenAlex API key; defaults to the `OPENALEX_API_KEY`
#'   environment variable. Never logged or stored.
#' @param max_retries Retries on HTTP 429 and transient 5xx.
#' @return The project with `works$country` added (`"; "`-joined, `NA`
#'   when unknown). With `use_ror = TRUE`, `works$ror_id`,
#'   `works$ror_name` and `works$ror_country` are added as well.
#' @export
#' @examples
#' \dontrun{
#' x <- as_biblio_project(example_biblio())
#' enrich_countries(x)
#' }
enrich_countries <- function(x, use_cache = TRUE, email = NULL,
                             use_ror = FALSE, ror_cache = NULL,
                             api_key = Sys.getenv("OPENALEX_API_KEY"),
                             max_retries = 3L) {
  x <- as_biblio_project(x); w <- x$works
  if (!is.null(email))
    warning("`email` is deprecated and ignored by OpenAlex since ",
            "February 2026; use `api_key` / OPENALEX_API_KEY instead. ",
            "The address was not sent.", call. = FALSE)
  key <- .bi_secret(api_key)
  headers <- if (!is.null(key))
    list(Authorization = paste("Bearer", key)) else list()
  cp <- file.path(tools::R_user_dir("biblioIntegrator", "cache"),
                  "oa_countries.csv")
  cache <- if (isTRUE(use_cache) && .bi_cache_on() && file.exists(cp))
    utils::read.csv(cp, check.names = FALSE, stringsAsFactors = FALSE)
  else data.frame(doi = character(), country = character(),
                  check.names = FALSE, stringsAsFactors = FALSE)
  need <- unique(w$doi[!is.na(w$doi) & nzchar(w$doi)])
  m <- match(need, cache$doi)
  hit <- !is.na(m) & !is.na(cache$country[m]) & nzchar(cache$country[m])
  need <- need[!hit]
  for (d in need) {
    req <- .bi_req(paste0("https://api.openalex.org/works/https://doi.org/",
                          d),
                   headers = headers, redact = "Authorization")
    js <- tryCatch(.bi_http_get_json(req, max_retries = max_retries,
                                     context = "OpenAlex"),
                   error = function(e) NULL)
    co <- NA_character_
    if (!is.null(js) && length(js$authorships)) {
      cc <- unique(unlist(lapply(js$authorships, function(q) {
        c(as.character(unlist(q$countries, use.names = FALSE)),
          vapply(q$institutions %||% list(), function(inst)
            as.character(inst$country_code %||% "")[1L], character(1L)))
      }), use.names = FALSE))
      cc <- cc[!is.na(cc) & nzchar(cc)]
      if (length(cc)) co <- paste(cc, collapse = "; ")
    }
    cache <- rbind(cache, data.frame(doi = d, country = co,
                                     check.names = FALSE,
                                     stringsAsFactors = FALSE))
  }
  if (length(need) && .bi_cache_on()) {
    dir.create(dirname(cp), recursive = TRUE, showWarnings = FALSE)
    utils::write.csv(cache, cp, row.names = FALSE)
  }
  x$works$country <- cache$country[match(w$doi, cache$doi)]

  if (isTRUE(use_ror)) {
    affiliations <- if ("affiliations" %in% names(w))
      as.character(w$affiliations) else rep("", nrow(w))
    affiliations[is.na(affiliations)] <- ""
    cache_file <- ror_cache
    if (is.null(cache_file) && isTRUE(use_cache) && .bi_cache_on())
      cache_file <- file.path(tools::R_user_dir("biblioIntegrator", "cache"),
                              "ror_affiliations.csv")
    per_work <- lapply(affiliations, function(a)
      trimws(unlist(strsplit(a, "[;|]"))))
    uniq <- unique(unlist(per_work, use.names = FALSE))
    uniq <- uniq[!is.na(uniq) & nzchar(uniq)]
    if (!length(uniq)) {
      warning("`use_ror = TRUE` but `works$affiliations` is empty; ",
              "ROR reconciliation skipped.", call. = FALSE)
      x$works$ror_id <- rep(NA_character_, nrow(w))
      x$works$ror_name <- rep(NA_character_, nrow(w))
      x$works$ror_country <- rep(NA_character_, nrow(w))
    } else {
      resolved <- stats::setNames(
        lapply(uniq, .bi_ror_lookup, cache_file = cache_file,
               max_retries = max_retries), uniq)
      join_field <- function(field) vapply(per_work, function(parts) {
        vals <- vapply(parts[nzchar(parts)], function(p) {
          v <- resolved[[p]][[field]]
          if (is.null(v) || is.na(v)) "" else as.character(v)
        }, character(1L))
        out <- .bi_join_unique(vals)
        if (nzchar(out)) out else NA_character_
      }, character(1L))
      x$works$ror_id <- join_field("ror_id")
      x$works$ror_name <- join_field("ror_name")
      x$works$ror_country <- join_field("country")
      fill <- (is.na(x$works$country) | !nzchar(x$works$country)) &
        !is.na(x$works$ror_country)
      x$works$country[fill] <- x$works$ror_country[fill]
    }
    x <- .bi_add_provenance(
      x, "enrich_countries_ror",
      paste0("affiliations=", length(uniq), "; matched=",
             sum(!is.na(x$works$ror_id))))
  }
  x
}


#' Geographic analysis with Biblium 2.19
#'
#' Country output, collaborations and trends over enriched data. Requires
#' `works$country`: run [enrich_countries()] first.
#' @param x A `biblio_project` with `works$country`.
#' @param python Optional Python executable.
#' @return A `biblio_geo` list with the country table.
#' @export
#' @examples
#' \dontrun{
#' x <- as_biblio_project(example_biblio())
#' biblium_geo(x)
#' }
biblium_geo <- function(x,python=NULL) {
  x=as_biblio_project(x); w=x$works
  if(!"country"%in%names(w)||all(is.na(w$country))) stop("No country data: run enrich_countries() first.",call.=FALSE)
  tb=to_biblium(x)
  ans=.bi_bridge_call("geo_countries",list(tb$Title,tb$Year,w$cited_by_count,w$country,tb$`Author Keywords`,tb$Authors),python=python)
  structure(list(engine="biblium",n_countries=as.integer(ans$n_countries),
    table=.bi_pyframe(ans$table)),class="biblio_geo")
}
