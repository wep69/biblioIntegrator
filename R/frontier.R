# Fase D (itens 46-54 da auditoria): cientometria de fronteira, nativa.
#
# Convencoes declaradas deste arquivo:
# - nenhuma funcao acessa a rede; reconciliacao de PIDs e local (o ROR v2
#   online ja vive em enrich_countries());
# - o item 49 entra como disruption_audit() porque validate_disruption()
#   ja existe (validacao cruzada nativo x biblium, em R/python.R);
# - toda formula nao trivial e declarada na ajuda da funcao, com as
#   limitacoes operacionais ao lado, e nao apenas citada por nome.

.bi_frontier_project <- function(x, arg = "x") {
  if (!inherits(x, "biblio_project"))
    stop("`", arg, "` must be a biblio_project; use as_biblio_project() first.",
         call. = FALSE)
  x
}

# PID limpo: remove prefixo de URL, espacos; vazio/NA vira NA.
.bi_pid_clean <- function(v, host) {
  v <- trimws(as.character(v))
  v <- sub(paste0("^https?://", host, "/"), "", v)
  v[!nzchar(v)] <- NA_character_
  v
}

.bi_orcid_valid <- function(v)
  !is.na(v) & grepl("^[0-9]{4}-[0-9]{4}-[0-9]{4}-[0-9]{3}[0-9X]$", v)

# ROR ID: 9 caracteres, comeca com 0, base32 sem vogais ambiguas na pratica;
# aqui so o formato grosseiro e conferido (sem rede nao ha como validar mais).
.bi_ror_valid <- function(v)
  !is.na(v) & grepl("^0[a-z0-9]{8}$", v)

.bi_split_multi <- function(v) {
  v <- as.character(v); v[is.na(v)] <- ""
  lapply(strsplit(v, "[;|]"), function(z) {
    z <- trimws(z); unique(z[nzchar(z)])
  })
}

# Gini de contagens nao negativas (0 = igualdade perfeita). Um unico valor
# tem Gini 0 por definicao operacional aqui.
.bi_gini_counts <- function(v) {
  v <- sort(as.numeric(v)); n <- length(v); s <- sum(v)
  if (!n || s <= 0) return(NA_real_)
  if (n == 1L) return(0)
  sum((2 * seq_len(n) - n - 1) * v) / (n * s)
}

#' Reconcile author and affiliation persistent identifiers (local)
#'
#' Consolidates authors that share an ORCID iD and affiliations that share a
#' ROR ID, remapping `authorships$author_id` to a single canonical ID per
#' ORCID. This is a **local, declared reconciliation**: no network lookup is
#' performed (online ROR v2 matching already lives in [enrich_countries()]
#' with `use_ror = TRUE`), and records without a persistent identifier (PID)
#' are flagged, never guessed or merged by name similarity.
#'
#' ORCID sources, in order: the `author_pids` mapping (a data frame with
#' `author_id` + `orcid`, or `display_name` + `orcid`), then an existing
#' `x$authors$orcid` column (e.g. from [fetch_openalex()]). ROR sources:
#' the `affiliation_pids` mapping (`affiliation` + `ror`/`ror_id`, with an
#' optional `ror_name` canonical label), then `x$works$ror_id` paired with
#' `x$works$affiliations`. Affiliation strings are split on `;`/`|`.
#' Malformed PIDs (ORCID not matching `dddd-dddd-dddd-dddX`, ROR not
#' matching `0xxxxxxxx`) are flagged in `pid_valid`/`ror_valid`, warned
#' about, and treated as missing for merging. If one `author_id` maps to
#' several distinct ORCIDs, the first is kept and a warning is issued.
#' The canonical `author_id` of an ORCID group is its first ID in
#' `x$authors` order; merged IDs are listed in `merged_ids`.
#'
#' @param x A `biblio_project`.
#' @param author_pids Optional data frame mapping authors to ORCIDs.
#' @param affiliation_pids Optional data frame mapping affiliations to ROR IDs.
#' @return A list with `project` (the reconciled `biblio_project`, with
#'   provenance recorded and additive `works$ror_ids`), `authors` (one row
#'   per consolidated author, with `orcid`, `has_pid`, `pid_valid`,
#'   `n_merged`, `merged_ids`), `affiliations` (one row per consolidated
#'   affiliation, with `ror`, `has_pid`, `ror_valid`, `n_works`,
#'   `variants`), and `summary` (metric/value data frame, including the
#'   counts and shares of records **without** a PID).
#' @export
#' @examples
#' x <- as_biblio_project(example_biblio())
#' ids <- x$authors$author_id[1:2]
#' reconcile_pids(x, author_pids = data.frame(
#'   author_id = ids, orcid = "0000-0002-1825-0097"))$summary
#' reconcile_pids(x)$authors
reconcile_pids <- function(x, author_pids = NULL, affiliation_pids = NULL) {
  x <- .bi_frontier_project(x)
  authors <- x$authors
  if (!all(c("author_id", "display_name") %in% names(authors)))
    stop("`x$authors` must have columns 'author_id' and 'display_name'.",
         call. = FALSE)
  authors$author_id <- as.character(authors$author_id)
  authors$display_name <- as.character(authors$display_name)

  ## --- ORCID por autor -------------------------------------------------
  orcid <- rep(NA_character_, nrow(authors))
  if ("orcid" %in% names(authors))
    orcid <- .bi_pid_clean(authors$orcid, "orcid\\.org")
  if (!is.null(author_pids)) {
    if (!is.data.frame(author_pids))
      stop("`author_pids` must be a data frame.", call. = FALSE)
    pid_col <- intersect(c("orcid", "orcid_id", "pid"), names(author_pids))[1L]
    if (is.na(pid_col))
      stop("`author_pids` needs an 'orcid' column.", call. = FALSE)
    vals <- .bi_pid_clean(author_pids[[pid_col]], "orcid\\.org")
    if ("author_id" %in% names(author_pids)) {
      key <- as.character(author_pids$author_id)
      idx <- match(key, authors$author_id)
    } else if ("display_name" %in% names(author_pids)) {
      key <- as.character(author_pids$display_name)
      idx <- match(key, authors$display_name)
    } else {
      stop("`author_pids` needs an 'author_id' or 'display_name' column.",
           call. = FALSE)
    }
    unknown <- is.na(idx) & !is.na(vals)
    if (any(unknown))
      warning(sum(unknown), " `author_pids` row(s) match no author in `x`; ",
              "ignored.", call. = FALSE)
    for (i in which(!is.na(idx) & !is.na(vals))) {
      j <- idx[i]
      if (!is.na(orcid[j]) && orcid[j] != vals[i])
        warning("author_id '", authors$author_id[j], "' maps to several ",
                "ORCIDs; keeping the first ('", orcid[j], "').", call. = FALSE)
      else orcid[j] <- vals[i]
    }
  }
  pid_valid <- .bi_orcid_valid(orcid)
  if (any(!is.na(orcid) & !pid_valid))
    warning(sum(!is.na(orcid) & !pid_valid),
            " ORCID value(s) are malformed and were treated as missing ",
            "for merging (see `pid_valid`).", call. = FALSE)
  merge_key <- ifelse(pid_valid, orcid, NA_character_)

  canonical <- authors$author_id
  for (oc in unique(merge_key[!is.na(merge_key)])) {
    rows <- which(merge_key == oc)
    canonical[rows] <- authors$author_id[rows[1L]]
  }
  n_merged <- as.integer(table(factor(canonical,
                                      levels = unique(canonical)))[unique(canonical)])
  keep <- !duplicated(canonical)
  merged_ids <- vapply(unique(canonical), function(cid)
    paste(authors$author_id[canonical == cid], collapse = ";"), character(1L))
  authors_out <- authors[keep, , drop = FALSE]
  authors_out$orcid <- orcid[keep]
  authors_out$has_pid <- pid_valid[keep]
  authors_out$pid_valid <- pid_valid[keep]
  authors_out$n_merged <- n_merged
  authors_out$merged_ids <- unname(merged_ids)
  rownames(authors_out) <- NULL

  project <- x
  project$authors <- authors_out
  if (nrow(project$authorships)) {
    remap <- stats::setNames(canonical, authors$author_id)
    hit <- project$authorships$author_id %in% names(remap)
    project$authorships$author_id[hit] <-
      unname(remap[as.character(project$authorships$author_id[hit])])
    project$authorships <- unique(project$authorships)
    rownames(project$authorships) <- NULL
  }

  ## --- ROR por afiliacao ----------------------------------------------
  aff_lists <- if ("affiliations" %in% names(x$works))
    .bi_split_multi(x$works$affiliations) else replicate(nrow(x$works), character(), simplify = FALSE)
  aff_all <- unique(unlist(aff_lists, use.names = FALSE) %||% character())
  ror <- stats::setNames(rep(NA_character_, length(aff_all)), aff_all)
  ror_name <- stats::setNames(rep(NA_character_, length(aff_all)), aff_all)
  if ("ror_id" %in% names(x$works)) {
    w_ror <- .bi_pid_clean(x$works$ror_id, "ror\\.org")
    for (i in seq_len(nrow(x$works))) {
      if (is.na(w_ror[i]) || length(aff_lists[[i]]) != 1L) next
      ror[aff_lists[[i]]] <- w_ror[i]
      if ("ror_name" %in% names(x$works) && nzchar(as.character(x$works$ror_name[i]) %||% ""))
        ror_name[aff_lists[[i]]] <- as.character(x$works$ror_name[i])
    }
  }
  if (!is.null(affiliation_pids)) {
    if (!is.data.frame(affiliation_pids) ||
        !"affiliation" %in% names(affiliation_pids))
      stop("`affiliation_pids` must be a data frame with an 'affiliation' ",
           "column.", call. = FALSE)
    pid_col <- intersect(c("ror", "ror_id", "pid"), names(affiliation_pids))[1L]
    if (is.na(pid_col))
      stop("`affiliation_pids` needs a 'ror' (or 'ror_id') column.",
           call. = FALSE)
    vals <- .bi_pid_clean(affiliation_pids[[pid_col]], "ror\\.org")
    keys <- as.character(affiliation_pids$affiliation)
    extra <- setdiff(keys[!is.na(vals)], aff_all)
    if (length(extra)) {
      ror <- c(ror, stats::setNames(rep(NA_character_, length(extra)), extra))
      ror_name <- c(ror_name, stats::setNames(rep(NA_character_, length(extra)), extra))
      aff_all <- c(aff_all, extra)
    }
    for (i in seq_along(keys)) {
      if (is.na(vals[i])) next
      if (!is.na(ror[keys[i]]) && ror[keys[i]] != vals[i])
        warning("affiliation '", keys[i], "' maps to several ROR IDs; ",
                "keeping the first.", call. = FALSE)
      else ror[keys[i]] <- vals[i]
      if ("ror_name" %in% names(affiliation_pids) &&
          nzchar(as.character(affiliation_pids$ror_name[i]) %||% ""))
        ror_name[keys[i]] <- as.character(affiliation_pids$ror_name[i])
    }
  }
  ror_valid <- .bi_ror_valid(unname(ror))
  names(ror_valid) <- aff_all
  if (any(!is.na(ror) & !ror_valid))
    warning(sum(!is.na(ror) & !ror_valid),
            " ROR value(s) are malformed and were treated as missing ",
            "for merging (see `ror_valid`).", call. = FALSE)
  aff_key <- ifelse(ror_valid, unname(ror), NA_character_)
  names(aff_key) <- aff_all
  group_id <- ifelse(is.na(aff_key), paste0("name:", aff_all),
                     paste0("ror:", aff_key))
  aff_rows <- lapply(unique(group_id), function(g) {
    members <- aff_all[group_id == g]
    canonical_name <- ror_name[members]
    canonical_name <- canonical_name[!is.na(canonical_name) & nzchar(canonical_name)]
    data.frame(
      affiliation = if (length(canonical_name)) canonical_name[1L] else members[1L],
      ror = if (is.na(aff_key[members[1L]])) NA_character_ else aff_key[members[1L]],
      has_pid = !is.na(aff_key[members[1L]]),
      ror_valid = isTRUE(ror_valid[members[1L]]),
      n_variants = length(members),
      variants = paste(members, collapse = ";"),
      n_works = sum(vapply(aff_lists, function(z) any(z %in% members), logical(1L))),
      stringsAsFactors = FALSE)
  })
  affiliations_out <- if (length(aff_rows)) do.call(rbind, aff_rows) else
    data.frame(affiliation = character(), ror = character(),
               has_pid = logical(), ror_valid = logical(),
               n_variants = integer(), variants = character(),
               n_works = integer(), stringsAsFactors = FALSE)
  rownames(affiliations_out) <- NULL

  ## works$ror_ids aditivo (nunca sobrescreve ror_id existente)
  project$works$ror_ids <- vapply(aff_lists, function(z) {
    v <- aff_key[z]; v <- unique(v[!is.na(v)])
    if (length(v)) paste(v, collapse = ";") else NA_character_
  }, character(1L))

  n_auth_before <- nrow(authors); n_auth_after <- nrow(authors_out)
  summary <- data.frame(
    metric = c("authors_before", "authors_after", "authors_merged_away",
               "authors_with_orcid", "authors_without_orcid",
               "share_authors_with_orcid",
               "affiliations_before", "affiliations_after",
               "affiliations_with_ror", "affiliations_without_ror",
               "share_affiliations_with_ror", "works_without_ror"),
    value = c(n_auth_before, n_auth_after, n_auth_before - n_auth_after,
              sum(authors_out$has_pid), sum(!authors_out$has_pid),
              if (n_auth_after) mean(authors_out$has_pid) else NA_real_,
              length(aff_all), nrow(affiliations_out),
              sum(affiliations_out$has_pid), sum(!affiliations_out$has_pid),
              if (nrow(affiliations_out)) mean(affiliations_out$has_pid) else NA_real_,
              sum(is.na(project$works$ror_ids))),
    stringsAsFactors = FALSE)
  project <- .bi_add_provenance(
    project, "reconcile_pids",
    paste0("authors ", n_auth_before, "->", n_auth_after,
           "; with_orcid=", sum(authors_out$has_pid),
           "; affiliations_with_ror=", sum(affiliations_out$has_pid),
           "; local, no network"))
  list(project = project, authors = authors_out,
       affiliations = affiliations_out, summary = summary)
}

# Credito fracionario PP(top p) dentro de um estrato: ordenando as citacoes
# em ordem decrescente, o grupo de empate que cruza o corte k = p*N reparte
# o credito restante igualmente, de modo que sum(credito) == p*N exatamente
# (Waltman & Schreiber, 2013). Grupos acima do corte recebem 1, abaixo 0.
.bi_pp_credit <- function(citations, p) {
  n <- length(citations); credit <- numeric(n)
  if (!n) return(credit)
  k <- p * n
  ord <- order(citations, decreasing = TRUE)
  sorted <- citations[ord]
  bounds <- rle(sorted)
  ends <- cumsum(bounds$lengths); starts <- ends - bounds$lengths
  share <- pmin(1, pmax(0, (k - starts) / bounds$lengths))
  credit[ord] <- rep(share, bounds$lengths)
  credit
}

.bi_pp_name <- function(p)
  paste0("pp_top_", gsub(".", "_", format(p * 100, trim = TRUE,
                                          scientific = FALSE), fixed = TRUE))

# Entidades por obra para contagem fracionaria / agrupamento.
.bi_work_entities <- function(x, entity) {
  w <- x$works
  if (entity == "author") {
    if (!nrow(x$authorships)) return(replicate(nrow(w), character(), simplify = FALSE))
    sp <- split(as.character(x$authorships$author_id),
                as.character(x$authorships$work_id))
    out <- sp[w$work_id]; out[vapply(out, is.null, logical(1L))] <- list(character())
    return(lapply(out, unique))
  }
  if (entity == "institution") {
    if ("ror_ids" %in% names(w) && any(!is.na(w$ror_ids)))
      return(.bi_split_multi(ifelse(is.na(w$ror_ids), "", w$ror_ids)))
    if ("ror_id" %in% names(w) && any(!is.na(w$ror_id)))
      return(.bi_split_multi(ifelse(is.na(w$ror_id), "", w$ror_id)))
    if ("affiliations" %in% names(w)) return(.bi_split_multi(w$affiliations))
    stop("fractional/by = 'institution' needs works$affiliations ",
         "(or ror_id/ror_ids).", call. = FALSE)
  }
  if (entity == "country") {
    if (!"country" %in% names(w) || all(is.na(w$country) | !nzchar(as.character(w$country))))
      stop("fractional/by = 'country' needs works$country; ",
           "run enrich_countries() first.", call. = FALSE)
    return(.bi_split_multi(ifelse(is.na(w$country), "", w$country)))
  }
  stop("Unknown entity '", entity, "'.", call. = FALSE)
}

#' Leiden-style normalized citation indicators (MNCS and PP(top x%))
#'
#' Native implementation of the CWTS Leiden indicators. For each work,
#' `mncs = citations / mean(citations in its stratum)` (strata default to
#' publication year; add a field column to `strata` for field/year
#' normalization -- the corpus itself is the reference set, so MNCS is only
#' as representative as the corpus). `pp_top_*` is the fractional
#' top-percentile credit of Waltman & Schreiber (2013): within a stratum of
#' size `N`, works are ranked by citations and the tie group crossing the
#' cut `p*N` splits the remaining credit equally, so the credits in a
#' stratum always sum to exactly `p*N`. Group PP values are weighted means
#' of the work credits (proportions in \[0, 1\]; multiply by 100 for the
#' usual percentage reading).
#'
#' `fractional` sets the attribution weight of a work: `"none"` gives weight
#' 1 to every group the work belongs to (full counting); `"author"`,
#' `"institution"` or `"country"` give `1/k`, where `k` is the number of
#' distinct authors/institutions/countries on the work (institutions come
#' from `ror_ids`/`ror_id` when present, else the `affiliations` strings;
#' countries need `works$country`, see [enrich_countries()]). Works with no
#' entity of the chosen kind get weight `NA` and drop out of group means,
#' with a warning. If `fractional` names a different entity than `by`, the
#' `1/k` work weight is still applied to each group row -- declared here
#' because that combination is rarely what is intended.
#'
#' `exclude_self_citations = TRUE` subtracts, from `cited_by_count`, the
#' self-citations **identifiable inside the corpus**: reference edges
#' `citing -> cited` where both works are in `x` and share at least one
#' `author_id`. Citations from outside the corpus cannot be classified, so
#' this is a lower-bound correction, and it assumes those in-corpus edges
#' are included in `cited_by_count`.
#'
#' @param x A `biblio_project`.
#' @param by `NULL` (work level + overall summary), a column of `x$works`
#'   (e.g. `"source"`), or `"author"`, `"institution"` or `"country"`.
#' @param strata Character vector of `x$works` columns defining the
#'   normalization strata, or `NULL` for a single stratum.
#' @param percentiles Top fractions, e.g. `c(0.01, 0.05, 0.10, 0.20)`.
#' @param fractional Attribution counting: `"none"`, `"author"`,
#'   `"institution"` or `"country"`.
#' @param exclude_self_citations Subtract in-corpus identifiable
#'   self-citations before computing the indicators.
#' @return A list with `works` (work-level citations used, expected stratum
#'   mean, `mncs`, `pp_top_*` credits, attribution `weight`), `summary`
#'   (one-row corpus summary) and `groups` (group aggregates when `by` is
#'   given, else `NULL`).
#' @export
#' @examples
#' x <- as_biblio_project(example_biblio())
#' leiden_indicators(x)$summary
#' leiden_indicators(x, by = "author", fractional = "author")$groups
#' leiden_indicators(x, by = "source")$groups
leiden_indicators <- function(x, by = NULL, strata = "year",
                              percentiles = c(0.01, 0.05, 0.10, 0.20),
                              fractional = c("none", "author", "institution",
                                             "country"),
                              exclude_self_citations = FALSE) {
  x <- .bi_frontier_project(x)
  fractional <- match.arg(fractional)
  w <- x$works
  if (!nrow(w)) stop("`x$works` is empty.", call. = FALSE)
  if (!length(percentiles) || any(!is.finite(percentiles)) ||
      any(percentiles <= 0 | percentiles >= 1))
    stop("`percentiles` must lie in (0, 1).", call. = FALSE)
  if (!is.null(strata) && !all(strata %in% names(w)))
    stop("`strata` must name columns of x$works.", call. = FALSE)

  citations <- as.numeric(w$cited_by_count)
  citations[is.na(citations)] <- 0
  self_cites <- integer(nrow(w))
  if (isTRUE(exclude_self_citations)) {
    refs <- x$references
    if (!is.null(refs) && nrow(refs) &&
        all(c("citing_id", "cited_id") %in% names(refs)) &&
        nrow(x$authorships)) {
      authors_of <- split(as.character(x$authorships$author_id),
                          as.character(x$authorships$work_id))
      edges <- unique(refs[refs$citing_id %in% w$work_id &
                             refs$cited_id %in% w$work_id &
                             refs$citing_id != refs$cited_id, , drop = FALSE])
      if (nrow(edges)) {
        is_self <- vapply(seq_len(nrow(edges)), function(i) {
          a <- authors_of[[as.character(edges$citing_id[i])]]
          b <- authors_of[[as.character(edges$cited_id[i])]]
          length(intersect(a %||% character(), b %||% character())) > 0L
        }, logical(1L))
        tab <- table(factor(edges$cited_id[is_self], levels = w$work_id))
        self_cites <- as.integer(tab)
      }
    } else {
      warning("exclude_self_citations = TRUE but no in-corpus reference ",
              "edges/authorships identify self-citations; counts unchanged.",
              call. = FALSE)
    }
  }
  used <- pmax(0, citations - self_cites)

  stratum <- if (is.null(strata)) factor(rep("all", nrow(w)))
             else interaction(w[, strata, drop = FALSE], drop = TRUE,
                              lex.order = TRUE)
  expected <- stats::ave(used, stratum, FUN = function(z) mean(z))
  mncs <- ifelse(expected > 0, used / expected, NA_real_)
  pp <- lapply(percentiles, function(p) {
    credit <- numeric(nrow(w))
    for (idx in split(seq_len(nrow(w)), stratum))
      credit[idx] <- .bi_pp_credit(used[idx], p)
    credit
  })
  names(pp) <- vapply(percentiles, .bi_pp_name, character(1L))

  weight <- rep(1, nrow(w))
  if (fractional != "none") {
    entities <- .bi_work_entities(x, fractional)
    k <- lengths(entities)
    weight <- ifelse(k > 0L, 1 / k, NA_real_)
    if (any(k == 0L))
      warning(sum(k == 0L), " work(s) have no ", fractional,
              "; their fractional weight is NA.", call. = FALSE)
  }

  works_out <- data.frame(work_id = w$work_id, stringsAsFactors = FALSE)
  if (!is.null(strata))
    for (s in strata) works_out[[s]] <- w[[s]]
  works_out$citations <- citations
  works_out$self_citations_identified <- self_cites
  works_out$citations_used <- used
  works_out$expected <- expected
  works_out$mncs <- mncs
  for (nm in names(pp)) works_out[[nm]] <- pp[[nm]]
  works_out$weight <- weight

  wmean <- function(v, wt) {
    ok <- is.finite(v) & is.finite(wt)
    if (!any(ok) || sum(wt[ok]) <= 0) return(NA_real_)
    sum(v[ok] * wt[ok]) / sum(wt[ok])
  }
  summary <- data.frame(
    n_works = nrow(w), n_strata = nlevels(stratum),
    citations = sum(used), self_citations_identified = sum(self_cites),
    mncs = wmean(mncs, rep(1, nrow(w))), stringsAsFactors = FALSE)
  for (nm in names(pp)) summary[[nm]] <- mean(pp[[nm]])

  groups <- NULL
  if (!is.null(by)) {
    if (length(by) != 1L) stop("`by` must be a single value.", call. = FALSE)
    if (by %in% c("author", "institution", "country")) {
      entities <- .bi_work_entities(x, by)
      rows <- lapply(seq_len(nrow(w)), function(i) {
        if (!length(entities[[i]])) return(NULL)
        data.frame(group = entities[[i]], i = i, stringsAsFactors = FALSE)
      })
      long <- do.call(rbind, rows)
      if (is.null(long)) stop("No '", by, "' entities found.", call. = FALSE)
      long$weight <- if (fractional == "none") 1 else weight[long$i]
    } else if (by %in% names(w)) {
      long <- data.frame(group = as.character(w[[by]]), i = seq_len(nrow(w)),
                         weight = weight, stringsAsFactors = FALSE)
      long <- long[!is.na(long$group) & nzchar(long$group), , drop = FALSE]
    } else {
      stop("`by` must be NULL, 'author', 'institution', 'country', or a ",
           "column of x$works.", call. = FALSE)
    }
    label_of <- if (by == "author" && nrow(x$authors))
      stats::setNames(as.character(x$authors$display_name),
                      as.character(x$authors$author_id)) else NULL
    groups <- do.call(rbind, lapply(split(long, long$group), function(d) {
      out <- data.frame(
        group = d$group[1L],
        label = if (!is.null(label_of) && d$group[1L] %in% names(label_of))
          unname(label_of[d$group[1L]]) else d$group[1L],
        n_works = length(unique(d$i)),
        weight = sum(d$weight, na.rm = TRUE),
        citations = sum(d$weight * used[d$i], na.rm = TRUE),
        mncs = wmean(mncs[d$i], d$weight),
        stringsAsFactors = FALSE)
      for (nm in names(pp)) out[[nm]] <- wmean(pp[[nm]][d$i], d$weight)
      out
    }))
    groups <- groups[order(-groups$weight, groups$group), , drop = FALSE]
    rownames(groups) <- NULL
  }
  list(works = works_out, summary = summary, groups = groups)
}

#' Disruption index suite (DI1, DI5, DInoR, DI* and DI#)
#'
#' Computes several disruption variants at once for one or more focal works.
#' For a focal work `f` with reference set `R`, every other work is classed
#' by whether it cites `f` and how many of `R` it cites (bibliographic
#' coupling to the focal references):
#' \itemize{
#'   \item `N_i` (`N_F`): cites `f`, cites none of `R`;
#'   \item `N_j` (`N_B`): cites `f` and at least one of `R`;
#'   \item `N_k` (`N_R`): does not cite `f`, cites at least one of `R`
#'     (the focal work itself is excluded).
#' }
#' The indices are `DI1 = (N_i - N_j) / (N_i + N_j + N_k)` (Funk &
#' Owen-Smith, 2017; identical to [disruption_index()]),
#' `DInoR = (N_i - N_j) / (N_i + N_j)` (the `N_k` term dropped from the
#' denominator), and the two-dimensional decomposition of Leydesdorff et
#' al. (2021), `DI_star = N_i / (N_i + N_j + N_k)` (disruption) and
#' `DI_hash = N_j / (N_i + N_j + N_k)` (consolidation), so that
#' `DI1 = DI_star - DI_hash`. `DI5` repeats the DI1 formula with the
#' coupling threshold raised to `l = 5`: `N_i5` cites `f` and fewer than 5
#' of `R`, `N_j5` cites `f` and at least 5 of `R`, `N_k5` does not cite
#' `f` and cites at least 5 of `R`, and
#' `DI5 = (N_i5 - N_j5) / (N_i5 + N_j5 + N_k5)`.
#'
#' A work is classified `"dual"` when both `DI_star` and `DI_hash` reach
#' `dual_threshold` (default 0.25, an operational cut declared here, not a
#' literature constant): it is simultaneously disruptive and consolidating,
#' which the single DI1 number hides. Otherwise the class is
#' `"disruptive"` (`DI1 > 0`), `"consolidating"` (`DI1 < 0`) or
#' `"neutral"` (`DI1 = 0`). Focal works with no citers, or with no declared
#' references, get `NA` indices (never a spurious 0 or 1) and one aggregated
#' warning. All variants inherit the known limits of the family: they need
#' a resolved citation graph (see [disruption_audit()]), a post-publication
#' window, and they measure citation-pattern discontinuity, not quality.
#'
#' @param x A `biblio_project` (its `references` table is used), or a
#'   character vector of focal IDs when `citation_edges` is supplied.
#' @param focal_ids Focal work IDs; default: works cited inside the corpus
#'   that themselves declare references.
#' @param citation_edges Optional data frame with `citing_id`/`cited_id`
#'   overriding `x$references`.
#' @param focal_references Optional references of the focal works: a data
#'   frame with `citing_id`/`cited_id`, or a named list of ID vectors.
#'   Default: derived from the edge table.
#' @param dual_threshold Minimum `DI_star` and `DI_hash` for the `"dual"`
#'   classification.
#' @return A data frame, one row per focal work, with counts, indices,
#'   `dual` flag and `classification`.
#' @export
#' @examples
#' e <- data.frame(
#'   citing_id = c("a", "b", "b", "c", "f"),
#'   cited_id = c("f", "f", "r1", "r1", "r1"))
#' disruption_suite("f", citation_edges = e)
#' x <- as_biblio_project(example_biblio())
#' x$references <- rbind(
#'   data.frame(citing_id = x$works$work_id[2:5],
#'              cited_id = x$works$work_id[1]),
#'   data.frame(citing_id = x$works$work_id[1], cited_id = "external-ref"))
#' disruption_suite(x)
disruption_suite <- function(x = NULL, focal_ids = NULL,
                             citation_edges = NULL, focal_references = NULL,
                             dual_threshold = 0.25) {
  if (is.character(x) && is.null(focal_ids)) focal_ids <- x
  edges <- citation_edges
  if (is.null(edges) && inherits(x, "biblio_project")) edges <- x$references
  if (is.null(edges) || !is.data.frame(edges) ||
      !all(c("citing_id", "cited_id") %in% names(edges)))
    stop("Supply a biblio_project with references, or `citation_edges` ",
         "with columns 'citing_id' and 'cited_id'.", call. = FALSE)
  edges <- unique(data.frame(citing_id = as.character(edges$citing_id),
                             cited_id = as.character(edges$cited_id),
                             stringsAsFactors = FALSE))
  edges <- edges[!is.na(edges$citing_id) & !is.na(edges$cited_id) &
                   nzchar(edges$citing_id) & nzchar(edges$cited_id), ,
                 drop = FALSE]
  refs_of <- split(edges$cited_id, edges$citing_id)
  if (!is.null(focal_references)) {
    if (is.data.frame(focal_references)) {
      if (!all(c("citing_id", "cited_id") %in% names(focal_references)))
        stop("`focal_references` data frame needs 'citing_id'/'cited_id'.",
             call. = FALSE)
      refs_of <- split(as.character(focal_references$cited_id),
                       as.character(focal_references$citing_id))
    } else if (is.list(focal_references) &&
               !is.null(names(focal_references))) {
      refs_of <- lapply(focal_references, as.character)
    } else {
      stop("`focal_references` must be a data frame or a named list.",
           call. = FALSE)
    }
  }
  if (is.null(focal_ids)) {
    cited <- unique(edges$cited_id)
    focal_ids <- cited[cited %in% names(refs_of)]
    if (inherits(x, "biblio_project"))
      focal_ids <- intersect(focal_ids, as.character(x$works$work_id))
  }
  focal_ids <- as.character(focal_ids)
  if (!length(focal_ids))
    stop("No focal works: supply `focal_ids` or a corpus with internal ",
         "citations and declared references.", call. = FALSE)
  if (length(dual_threshold) != 1L || !is.finite(dual_threshold) ||
      dual_threshold < 0 || dual_threshold > 1)
    stop("`dual_threshold` must lie in [0, 1].", call. = FALSE)

  citers_of <- split(edges$citing_id, edges$cited_id)
  rows <- lapply(focal_ids, function(f) {
    refs <- unique(refs_of[[f]] %||% character())
    refs <- setdiff(refs, f)
    citers_f <- setdiff(unique(citers_of[[f]] %||% character()), f)
    coupling <- integer()
    if (length(refs)) {
      ref_citers <- unlist(citers_of[refs], use.names = FALSE) %||% character()
      ref_citers <- ref_citers[ref_citers != f]  # nao usar setdiff: ele deduplica e mata a contagem de acoplamento
      if (length(ref_citers)) coupling <- table(ref_citers)
    }
    m_of <- function(ids) {
      v <- as.integer(coupling[ids]); v[is.na(v)] <- 0L; v
    }
    m_f <- m_of(citers_f)
    others <- setdiff(names(coupling), citers_f)
    m_o <- m_of(others)
    ni <- sum(m_f < 1L); nj <- sum(m_f >= 1L); nk <- length(others)
    ni5 <- sum(m_f < 5L); nj5 <- sum(m_f >= 5L); nk5 <- sum(m_o >= 5L)
    defined <- length(citers_f) > 0L && length(refs) > 0L
    den <- ni + nj + nk; den5 <- ni5 + nj5 + nk5
    di1 <- if (defined && den > 0) (ni - nj) / den else NA_real_
    di_star <- if (defined && den > 0) ni / den else NA_real_
    di_hash <- if (defined && den > 0) nj / den else NA_real_
    dual <- isTRUE(defined && di_star >= dual_threshold &&
                     di_hash >= dual_threshold)
    data.frame(
      focal_id = f, n_references = length(refs),
      n_citers = length(citers_f),
      N_i = ni, N_j = nj, N_k = nk,
      N_i5 = ni5, N_j5 = nj5, N_k5 = nk5,
      DI1 = di1,
      DI5 = if (defined && den5 > 0) (ni5 - nj5) / den5 else NA_real_,
      DInoR = if (defined && (ni + nj) > 0) (ni - nj) / (ni + nj) else NA_real_,
      DI_star = di_star, DI_hash = di_hash,
      dual = dual,
      classification = if (!defined) NA_character_
        else if (dual) "dual"
        else if (di1 > 0) "disruptive"
        else if (di1 < 0) "consolidating" else "neutral",
      defined = defined, stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows); rownames(out) <- NULL
  if (any(!out$defined))
    warning(sum(!out$defined), " focal work(s) have no citers or no ",
            "declared references; their indices are NA.", call. = FALSE)
  out
}

#' Audit whether a corpus can support disruption indices
#'
#' Item 49 of the audit enters as `disruption_audit()` because
#' [validate_disruption()] already exists with a different job (native vs
#' Biblium cross-validation of the same CD formula). This function audits
#' the **inputs** of any disruption computation on `x`: the share of
#' reference edges resolved inside the corpus (`cited_id` matching a
#' `work_id`), the age distribution of resolved references (citing year
#' minus cited year), the post-publication window available per work
#' (`current_year - year`, against `min_window`, default 5 years as in CD5
#' practice), and the document-type mix when a `type`/`document_type`
#' column exists. Heuristic alerts (declared thresholds, not proofs) flag
#' likely left truncation (few references resolved, so `N_j`/`N_k` are
#' under-counted), too-short windows, negative reference ages (metadata
#' errors) and missing document types (type-based exclusions, e.g. reviews
#' or editorials, then cannot be applied or reported).
#'
#' @param x A `biblio_project`.
#' @param min_window Minimum post-publication window, in years.
#' @param current_year Reference year for the window computation.
#' @return A list with `summary` (one-row data frame), `alerts` (character
#'   vector, empty when nothing fires), `reference_age` (statistic/value
#'   data frame), `document_types` (counts/shares, or `NULL` when no type
#'   column exists) and `by_work` (per-work references, resolved share and
#'   window).
#' @export
#' @examples
#' x <- as_biblio_project(example_biblio())
#' disruption_audit(x, current_year = 2026)$alerts
#' x$references <- data.frame(citing_id = x$works$work_id[3:12],
#'                            cited_id = x$works$work_id[1])
#' disruption_audit(x, current_year = 2026)$summary
disruption_audit <- function(x, min_window = 5,
                             current_year = as.integer(format(Sys.Date(), "%Y"))) {
  x <- .bi_frontier_project(x)
  w <- x$works; refs <- x$references
  if (is.null(refs) || !all(c("citing_id", "cited_id") %in% names(refs)))
    refs <- data.frame(citing_id = character(), cited_id = character(),
                       stringsAsFactors = FALSE)
  refs <- unique(data.frame(citing_id = as.character(refs$citing_id),
                            cited_id = as.character(refs$cited_id),
                            stringsAsFactors = FALSE))
  year_of <- stats::setNames(suppressWarnings(as.numeric(w$year)),
                             as.character(w$work_id))
  resolved <- refs$cited_id %in% w$work_id
  citing_in <- refs$citing_id %in% w$work_id
  ages <- unname(year_of[refs$citing_id[resolved & citing_in]] -
                   year_of[refs$cited_id[resolved & citing_in]])
  ages <- ages[is.finite(ages)]
  window <- current_year - suppressWarnings(as.numeric(w$year))
  frac_resolved <- if (nrow(refs)) mean(resolved) else NA_real_
  share_window_ok <- if (any(is.finite(window)))
    mean(window[is.finite(window)] >= min_window) else NA_real_

  type_col <- intersect(c("document_type", "type", "doc_type"), names(w))[1L]
  document_types <- NULL
  if (!is.na(type_col)) {
    tab <- table(as.character(w[[type_col]]), useNA = "ifany")
    document_types <- data.frame(
      document_type = names(tab), n = as.integer(tab),
      share = as.integer(tab) / sum(tab), stringsAsFactors = FALSE)
  }

  alerts <- character()
  if (!nrow(refs))
    alerts <- c(alerts, paste0(
      "No reference edges at all: disruption indices are undefined on ",
      "this corpus."))
  if (is.finite(frac_resolved) && frac_resolved < 0.5)
    alerts <- c(alerts, sprintf(paste0(
      "Only %.1f%% of reference edges resolve inside the corpus: N_j/N_k ",
      "are severely under-counted (left truncation). Resolve references ",
      "against a wider graph before interpreting DI values."),
      100 * frac_resolved))
  else if (is.finite(frac_resolved) && frac_resolved < 0.8)
    alerts <- c(alerts, sprintf(paste0(
      "%.1f%% of reference edges resolve inside the corpus; unresolved ",
      "references bias DI upward (consolidation is under-counted)."),
      100 * frac_resolved))
  if (is.finite(share_window_ok) && share_window_ok < 0.8)
    alerts <- c(alerts, sprintf(paste0(
      "Only %.1f%% of works have a post-publication window of at least ",
      "%d years (current_year = %d); recent works have immature DI ",
      "values."), 100 * share_window_ok, as.integer(min_window),
      as.integer(current_year)))
  if (length(ages) && any(ages < 0))
    alerts <- c(alerts, sprintf(paste0(
      "%d resolved reference(s) have negative age (cited work younger ",
      "than the citing work): check year metadata."),
      sum(ages < 0)))
  if (is.null(document_types))
    alerts <- c(alerts, paste0(
      "No document-type column (type/document_type): type-based ",
      "exclusions (reviews, editorials, proceedings) cannot be applied ",
      "or reported."))
  if (nrow(refs) && !any(resolved & citing_in))
    alerts <- c(alerts, paste0(
      "No reference edge has both ends inside the corpus: reference ages ",
      "and coupling counts cannot be computed."))

  q <- function(v, p) if (length(v)) unname(stats::quantile(v, p)) else NA_real_
  reference_age <- data.frame(
    statistic = c("n_resolved_with_years", "min", "q1", "median", "mean",
                  "q3", "max", "share_age_le_5", "share_negative"),
    value = c(length(ages), q(ages, 0), q(ages, 0.25), q(ages, 0.5),
              if (length(ages)) mean(ages) else NA_real_, q(ages, 0.75),
              q(ages, 1),
              if (length(ages)) mean(ages <= 5) else NA_real_,
              if (length(ages)) mean(ages < 0) else NA_real_),
    stringsAsFactors = FALSE)
  by_work <- data.frame(
    work_id = w$work_id, year = w$year,
    window_years = window,
    window_ok = is.finite(window) & window >= min_window,
    n_references = as.integer(table(factor(refs$citing_id,
                                           levels = w$work_id))),
    stringsAsFactors = FALSE)
  by_work$n_resolved <- as.integer(table(factor(
    refs$citing_id[resolved], levels = w$work_id)))
  by_work$share_resolved <- ifelse(by_work$n_references > 0,
                                   by_work$n_resolved / by_work$n_references,
                                   NA_real_)
  summary <- data.frame(
    n_works = nrow(w), n_reference_edges = nrow(refs),
    n_resolved = sum(resolved), share_resolved = frac_resolved,
    works_with_references = sum(by_work$n_references > 0),
    mean_references_per_work = if (nrow(w)) nrow(refs) / nrow(w) else NA_real_,
    median_reference_age = q(ages, 0.5),
    min_window = min_window, current_year = current_year,
    share_window_ok = share_window_ok,
    median_window_years = q(window[is.finite(window)], 0.5),
    has_document_types = !is.null(document_types),
    stringsAsFactors = FALSE)
  list(summary = summary, alerts = alerts, reference_age = reference_age,
       document_types = document_types, by_work = by_work)
}

#' Interdisciplinarity as diversity: Rao-Stirling, true diversity and DIV
#'
#' For a distribution of counts over categories (fields, sources, keyword
#' classes, cited categories) with shares `p_i` and a disparity matrix
#' `d_ij` in \[0, 1\] (`d_ii = 0`), this computes:
#' \itemize{
#'   \item Rao-Stirling diversity `Delta = sum_ij p_i p_j d_ij`;
#'   \item true diversity `D = 1 / (1 - Delta)` (Zhang, Rousseau &
#'     Glanzel, 2016), a ratio-scale rescaling of `Delta`;
#'   \item the three Stirling components separately: variety `n / N`
#'     (`n` categories used, `N` available), balance `1 - Gini` of the
#'     used-category counts, and mean disparity
#'     `sum_{i != j} d_ij / (n (n - 1))` over used categories;
#'   \item `DIV = (n / N) * (1 - Gini) * mean_disparity`
#'     (Leydesdorff, Wagner & Bornmann, 2019) and
#'     `DIV_star = n * (1 - Gini) * mean_disparity = N * DIV`, the
#'     Rousseau (2019) variant that needs no fixed `N`.
#' }
#' With the default `disparity = NULL`, disparity is **uniform**
#' (`d_ij = 1` for `i != j`, declared here because it is a strong
#' assumption): `Delta` then equals the Simpson index `1 - sum p_i^2` and
#' mean disparity is 1. Supply a real disparity matrix (e.g. `1 - cosine`
#' between category profiles) for substantive work. A supplied matrix is
#' matched to categories by dimnames when present, symmetrized as
#' `(D + t(D)) / 2` with a warning if asymmetric, and its diagonal is
#' forced to 0.
#'
#' @param counts A named numeric vector of category counts (one unit), a
#'   matrix/data frame with units in rows and categories in columns, or a
#'   `biblio_project` (then categories are the values of `category`).
#' @param x Optional `biblio_project`, alternative to passing it as
#'   `counts`.
#' @param by For a project: optional `x$works` column defining the units
#'   (one row per unit); `NULL` gives one corpus-level row.
#' @param category For a project: `x$works` column whose values are the
#'   categories (default `"source"`).
#' @param disparity Optional square disparity matrix over the categories.
#' @param total_categories `N`, the number of categories available;
#'   default: the number of categories in the input (including zero
#'   counts), so variety is 1 unless a wider classification is declared.
#' @return A data frame, one row per unit, with components and indices.
#' @export
#' @examples
#' interdisciplinarity_div(c(physics = 10, biology = 10, sociology = 10),
#'                        total_categories = 10)
#' d <- matrix(c(0, .2, .9, .2, 0, .8, .9, .8, 0), 3,
#'             dimnames = list(c("a", "b", "c"), c("a", "b", "c")))
#' interdisciplinarity_div(c(a = 5, b = 5, c = 5), disparity = d)
#' interdisciplinarity_div(as_biblio_project(example_biblio()), by = "year")
interdisciplinarity_div <- function(counts = NULL, x = NULL, by = NULL,
                                    category = "source", disparity = NULL,
                                    total_categories = NULL) {
  if (inherits(counts, "biblio_project") && is.null(x)) {
    x <- counts; counts <- NULL
  }
  if (!is.null(x)) {
    x <- .bi_frontier_project(x)
    w <- x$works
    if (!category %in% names(w))
      stop("`category` must name a column of x$works.", call. = FALSE)
    cats <- as.character(w[[category]])
    ok <- !is.na(cats) & nzchar(cats)
    if (!any(ok)) stop("No category values in works$", category, ".",
                        call. = FALSE)
    units <- if (is.null(by)) rep("all", nrow(w)) else {
      if (!by %in% names(w)) stop("`by` must name a column of x$works.",
                                  call. = FALSE)
      as.character(w[[by]])
    }
    ok <- ok & !is.na(units) & nzchar(units)
    tab <- table(units[ok], cats[ok])
    counts <- matrix(as.numeric(tab), nrow = nrow(tab),
                     dimnames = dimnames(tab))
  }
  if (is.null(counts))
    stop("Supply `counts` or a biblio_project via `x`.", call. = FALSE)
  if (is.data.frame(counts)) counts <- as.matrix(counts)
  if (is.numeric(counts) && is.null(dim(counts))) {
    if (is.null(names(counts))) names(counts) <- paste0("cat", seq_along(counts))
    counts <- matrix(counts, nrow = 1L,
                     dimnames = list("all", names(counts)))
  }
  if (!is.matrix(counts) || !is.numeric(counts))
    stop("`counts` must be a numeric vector or matrix.", call. = FALSE)
  if (any(!is.finite(counts)) || any(counts < 0))
    stop("`counts` must be finite and non-negative.", call. = FALSE)
  if (is.null(colnames(counts)))
    colnames(counts) <- paste0("cat", seq_len(ncol(counts)))
  if (is.null(rownames(counts)))
    rownames(counts) <- paste0("unit", seq_len(nrow(counts)))
  categories <- colnames(counts)
  n_cat <- length(categories)
  N <- if (is.null(total_categories)) n_cat else total_categories
  if (length(N) != 1L || !is.finite(N) || N < 1)
    stop("`total_categories` must be a single positive number.", call. = FALSE)

  if (is.null(disparity)) {
    D <- matrix(1, n_cat, n_cat, dimnames = list(categories, categories))
    diag(D) <- 0
  } else {
    D <- as.matrix(disparity)
    if (!is.numeric(D) || nrow(D) != ncol(D))
      stop("`disparity` must be a square numeric matrix.", call. = FALSE)
    if (!is.null(rownames(D)) && all(categories %in% rownames(D)))
      D <- D[categories, categories, drop = FALSE]
    else if (nrow(D) != n_cat)
      stop("`disparity` dimensions do not match the categories.",
           call. = FALSE)
    if (any(!is.finite(D)) || any(D < 0))
      stop("`disparity` must be finite and non-negative.", call. = FALSE)
    if (any(D > 1))
      warning("`disparity` has values above 1; Delta/DIV then leave ",
              "their usual [0, 1] reading.", call. = FALSE)
    if (max(abs(D - t(D))) > 1e-8) {
      warning("`disparity` is asymmetric; symmetrized as (D + t(D)) / 2.",
              call. = FALSE)
      D <- (D + t(D)) / 2
    }
    diag(D) <- 0
  }

  rows <- lapply(seq_len(nrow(counts)), function(i) {
    v <- counts[i, ]; total <- sum(v)
    used <- v > 0; n <- sum(used)
    if (total <= 0 || n == 0L)
      return(data.frame(unit = rownames(counts)[i], total_count = total,
                        n_categories = 0L, total_categories = N,
                        variety = 0, gini = NA_real_, balance = NA_real_,
                        mean_disparity = NA_real_, rao_stirling = NA_real_,
                        true_diversity = NA_real_, DIV = NA_real_,
                        DIV_star = NA_real_, stringsAsFactors = FALSE))
    p <- v / total
    delta <- sum(outer(p, p) * D)
    gini <- .bi_gini_counts(v[used])
    balance <- 1 - gini
    mean_disp <- if (n >= 2L)
      sum(D[used, used, drop = FALSE]) / (n * (n - 1L)) else 0
    data.frame(unit = rownames(counts)[i], total_count = total,
               n_categories = n, total_categories = N,
               variety = n / N, gini = gini, balance = balance,
               mean_disparity = mean_disp, rao_stirling = delta,
               true_diversity = if (delta < 1) 1 / (1 - delta) else Inf,
               DIV = (n / N) * balance * mean_disp,
               DIV_star = n * balance * mean_disp,
               stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows); rownames(out) <- NULL
  out
}

#' Sleeping beauties: beauty coefficient, awakening and trajectory profile
#'
#' For each work, with `c_t` the citations received `t` years after
#' publication (`t = 0` in the publication year) and `t_m` the first year
#' attaining the maximum `c_{t_m}`, the beauty coefficient of Ke et al.
#' (2015) is
#' `B = sum_{t=0}^{t_m} (((c_{t_m} - c_0) / t_m) * t + c_0 - c_t) / max(1, c_t)`,
#' with `B = 0` when `t_m = 0`. `B` is threshold-free: it grows with both
#' the length of the dormant period and the awakening intensity, and is
#' near or below zero for immediate or concave trajectories. Only the
#' history up to the peak enters `B` (a declared property of the original
#' definition). The **awakening year** is operationalized as the year
#' maximizing the gap between the straight line from `(0, c_0)` to
#' `(t_m, c_{t_m})` and the observed `c_t` (the last dormant year before
#' the rise); the **prince year** is the year of the largest one-year
#' citation increase (the catalytic jump), with its size in `prince_jump`.
#' Missing years inside a history are filled with 0 citations.
#'
#' The four trajectory profiles use a declared operational rule (not part
#' of Ke et al.): a rise is *delayed* when `t_m >= 3` and the peak falls in
#' the second half of the observed span, otherwise *early*; post-peak
#' decline compares the mean of the last up-to-3 post-peak years with the
#' peak (ratio `< 0.25` rapid, `0.25-0.75` slow, `>= 0.75` or no post-peak
#' years: no decline). Early/no-decline folds into
#' `"Early Rise Slow Decline"` and delayed/rapid into
#' `"Delayed Rise Slow Decline"`, giving exactly the four requested
#' profiles. Treat profiles as descriptive labels, and `B` as the
#' continuous measure.
#'
#' @param histories Citation histories: a long data frame with columns
#'   `id` (or `work_id`), `year` and `citations` (or `cited_by_count` /
#'   `count`); or a numeric matrix/data frame with years in rows (row
#'   names) and works in columns.
#' @return A data frame sorted by decreasing `beauty_B`, one row per work.
#' @export
#' @examples
#' h <- data.frame(
#'   id = rep(c("dormant", "immediate"), each = 12),
#'   year = rep(2000:2011, 2),
#'   citations = c(rep(0, 9), 5, 40, 35,
#'                40, 30, 20, 10, 5, 3, 2, 1, 1, 0, 0, 0))
#' sleeping_beauties(h)
#' sleeping_beauties(matrix(h$citations, nrow = 12,
#'                          dimnames = list(2000:2011,
#'                                          c("dormant", "immediate"))))
sleeping_beauties <- function(histories) {
  long <- NULL
  if (is.matrix(histories) ||
      (is.data.frame(histories) &&
       !any(c("id", "work_id") %in% names(histories)))) {
    m <- as.matrix(histories)
    if (!is.numeric(m))
      stop("Matrix `histories` must be numeric (years x works).",
           call. = FALSE)
    years <- suppressWarnings(as.integer(rownames(m)))
    if (anyNA(years))
      stop("Matrix `histories` needs years as row names.", call. = FALSE)
    ids <- colnames(m) %||% paste0("work", seq_len(ncol(m)))
    long <- do.call(rbind, lapply(seq_len(ncol(m)), function(j)
      data.frame(id = ids[j], year = years, citations = as.numeric(m[, j]),
                 stringsAsFactors = FALSE)))
  } else if (is.data.frame(histories)) {
    id_col <- intersect(c("id", "work_id"), names(histories))[1L]
    cit_col <- intersect(c("citations", "cited_by_count", "count"),
                         names(histories))[1L]
    if (is.na(id_col) || is.na(cit_col) || !"year" %in% names(histories))
      stop("Long `histories` needs id/work_id, year and citations columns.",
           call. = FALSE)
    long <- data.frame(id = as.character(histories[[id_col]]),
                       year = suppressWarnings(as.integer(histories$year)),
                       citations = suppressWarnings(as.numeric(histories[[cit_col]])),
                       stringsAsFactors = FALSE)
  } else {
    stop("`histories` must be a long data frame or a years x works matrix.",
         call. = FALSE)
  }
  long <- long[is.finite(long$year) & is.finite(long$citations), , drop = FALSE]
  if (!nrow(long)) stop("No usable citation history rows.", call. = FALSE)
  if (any(long$citations < 0))
    stop("Citation counts cannot be negative.", call. = FALSE)
  # anos duplicados da mesma obra somam (declarado)
  long <- stats::aggregate(citations ~ id + year, data = long, sum)

  rows <- lapply(split(long, long$id), function(d) {
    d <- d[order(d$year), , drop = FALSE]
    years <- seq(min(d$year), max(d$year))
    c_t <- numeric(length(years))
    c_t[match(d$year, years)] <- d$citations
    t <- years - years[1L]; span <- max(t)
    t_m <- which.max(c_t) - 1L
    peak <- c_t[t_m + 1L]
    if (t_m == 0L) {
      B <- 0; awakening_t <- 0L
    } else {
      line <- ((peak - c_t[1L]) / t_m) * t + c_t[1L]
      upto <- seq_len(t_m + 1L)
      B <- sum((line[upto] - c_t[upto]) / pmax(1, c_t[upto]))
      awakening_t <- t[upto][which.max(line[upto] - c_t[upto])]
    }
    jumps <- diff(c_t)
    prince_idx <- if (length(jumps)) which.max(jumps) + 1L else 1L
    post <- if (t_m < span) c_t[(t_m + 2L):length(c_t)] else numeric()
    ratio <- if (!length(post) || peak <= 0) 1
             else mean(utils::tail(post, 3L)) / peak
    delayed <- t_m >= 3L && span > 0 && (t_m / span) >= 0.5
    profile <- if (!delayed && ratio < 0.25) "Early Rise Rapid Decline"
      else if (!delayed) "Early Rise Slow Decline"
      else if (ratio >= 0.75) "Delayed Rise No Decline"
      else "Delayed Rise Slow Decline"
    data.frame(id = d$id[1L], pub_year = years[1L],
               last_year = years[length(years)], span_years = span,
               total_citations = sum(c_t),
               peak_year = years[t_m + 1L], peak_citations = peak,
               beauty_B = B,
               awakening_year = years[1L] + awakening_t,
               awakening_t = awakening_t,
               prince_year = years[prince_idx],
               prince_jump = if (length(jumps)) max(jumps) else 0,
               profile = profile, stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows)
  out <- out[order(-out$beauty_B, out$id), , drop = FALSE]
  rownames(out) <- NULL
  out
}

#' Thematic strategic map: Callon centrality and density by keyword cluster
#'
#' Positions keyword clusters on the strategic diagram of Callon et al.
#' (1991), as operationalized by Cobo et al. (2011). With `c_i` the number
#' of works containing keyword `i` and `c_ij` the number containing both,
#' the equivalence index is `e_ij = c_ij^2 / (c_i * c_j)`. For a cluster
#' with `w` keywords, **centrality** (external cohesion, importance for
#' the field) is `10 * sum e_kh` over `k` in the cluster and `h` outside
#' it, and **density** (internal cohesion, development) is
#' `100 * (sum of e_ij over unordered pairs i < j inside the cluster) / w`.
#' Quadrants split at the medians of centrality and density across
#' clusters (`>= median` counts as high): `"motor"` (high/high),
#' `"basic"` (high centrality, low density), `"niche"` (low centrality,
#' high density) and `"emerging_or_declining"` (low/low). With a single
#' cluster the quadrant is uninformative (it is its own median) and a
#' warning says so.
#'
#' @param x A `biblio_project` with keywords.
#' @param clusters `NULL` for Louvain communities of the keyword
#'   co-occurrence network ([network_communities()] on
#'   [bibliographic_network()]; supply clusters explicitly for exact
#'   reproducibility), a data frame with `node`/`keyword` and
#'   `community`/`cluster` columns, or a named vector mapping keyword to
#'   cluster. Keywords absent from `clusters` are dropped with a warning.
#' @return A data frame, one row per cluster, with `cluster`, `keywords`,
#'   `n_keywords`, `n_works`, `centrality`, `density` and `quadrant`;
#'   the medians used are in attributes `centrality_median` and
#'   `density_median`.
#' @export
#' @examples
#' x <- as_biblio_project(example_biblio())
#' thematic_strategic_map(x)
#' kw <- unique(x$keywords$keyword)
#' thematic_strategic_map(x, clusters = stats::setNames(
#'   rep(1:2, length.out = length(kw)), kw))
thematic_strategic_map <- function(x, clusters = NULL) {
  x <- .bi_frontier_project(x)
  kw <- x$keywords
  if (is.null(kw) || !nrow(kw))
    stop("`x$keywords` is empty; the strategic map needs keywords.",
         call. = FALSE)
  kw <- unique(data.frame(work_id = as.character(kw$work_id),
                          keyword = as.character(kw$keyword),
                          stringsAsFactors = FALSE))
  keywords <- sort(unique(kw$keyword))
  if (is.null(clusters)) {
    g <- bibliographic_network(x, "keyword", engine = "native")
    comm <- network_communities(g, method = "louvain")
    cluster_of <- stats::setNames(comm$community, comm$node)
  } else if (is.data.frame(clusters)) {
    node_col <- intersect(c("node", "keyword"), names(clusters))[1L]
    cl_col <- intersect(c("community", "cluster"), names(clusters))[1L]
    if (is.na(node_col) || is.na(cl_col))
      stop("`clusters` data frame needs node/keyword and ",
           "community/cluster columns.", call. = FALSE)
    cluster_of <- stats::setNames(clusters[[cl_col]],
                                  as.character(clusters[[node_col]]))
  } else if (!is.null(names(clusters))) {
    cluster_of <- clusters
  } else {
    stop("`clusters` must be NULL, a data frame, or a named vector.",
         call. = FALSE)
  }
  missing_kw <- setdiff(keywords, names(cluster_of))
  if (length(missing_kw))
    warning(length(missing_kw), " keyword(s) absent from `clusters` were ",
            "dropped.", call. = FALSE)
  keywords <- intersect(keywords, names(cluster_of))
  if (!length(keywords)) stop("No keywords left after matching `clusters`.",
                               call. = FALSE)
  kw <- kw[kw$keyword %in% keywords, , drop = FALSE]

  # matriz obra x palavra e indice de equivalencia
  works <- unique(kw$work_id)
  M <- matrix(0, length(works), length(keywords),
              dimnames = list(works, keywords))
  M[cbind(match(kw$work_id, works), match(kw$keyword, keywords))] <- 1
  freq <- colSums(M)
  cooc <- crossprod(M)
  E <- cooc^2 / outer(freq, freq)
  diag(E) <- 0

  cl <- unname(cluster_of[keywords])
  rows <- lapply(unique(cl), function(g) {
    inside <- which(cl == g); outside <- which(cl != g)
    centrality <- 10 * sum(E[inside, outside, drop = FALSE])
    internal <- if (length(inside) >= 2L)
      sum(E[inside, inside, drop = FALSE]) / 2 else 0
    density <- 100 * internal / length(inside)
    data.frame(cluster = g,
               keywords = paste(keywords[inside], collapse = "; "),
               n_keywords = length(inside),
               n_works = sum(rowSums(M[, inside, drop = FALSE]) > 0),
               centrality = centrality, density = density,
               stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows)
  c_med <- stats::median(out$centrality); d_med <- stats::median(out$density)
  if (nrow(out) == 1L)
    warning("Only one cluster: it is its own median, so the quadrant is ",
            "uninformative.", call. = FALSE)
  out$quadrant <- ifelse(out$centrality >= c_med & out$density >= d_med,
                         "motor",
                  ifelse(out$centrality >= c_med, "basic",
                  ifelse(out$density >= d_med, "niche",
                         "emerging_or_declining")))
  out <- out[order(-out$centrality, -out$density), , drop = FALSE]
  rownames(out) <- NULL
  attr(out, "centrality_median") <- c_med
  attr(out, "density_median") <- d_med
  out
}

#' Reporting checklist audit (GLOBAL/BIBLIO, operationalized)
#'
#' Cross-checks the provenance and metadata actually present in a
#' `biblio_project` against reporting items in the spirit of the GLOBAL
#' guideline and the BIBLIO checklist. This is a **verifiable
#' operationalization, not a transcription** of those documents (which
#' have 28 and 20 items respectively): items that can be checked from the
#' object get `pass`/`warn`/`fail` with the concrete evidence found, and
#' items that live outside the object (screening flow, exclusion criteria,
#' funding, data availability, ...) are returned as `not_assessable` with
#' what the author must supply, instead of being silently assumed.
#' Coverage thresholds are declared operational cuts: at least 80% for
#' `pass`, at least 50% for `warn`, below that `fail` (DOI, authors,
#' keywords, source, abstract, affiliations).
#'
#' @param x A `biblio_project`.
#' @return A data frame with `guideline`, `item_id`, `item`, `status`,
#'   `evidence` and `recommendation`; counts by status are in the
#'   `summary` attribute.
#' @export
#' @examples
#' biblio_checklist(as_biblio_project(example_biblio()))
#' subset(biblio_checklist(as_biblio_project(example_biblio())),
#'        status != "pass")
biblio_checklist <- function(x) {
  x <- .bi_frontier_project(x)
  w <- x$works; prov <- x$provenance
  n <- nrow(w)
  has_prov <- !is.null(prov) && nrow(prov) > 0L &&
    all(c("timestamp", "operation", "details") %in% names(prov))
  prov_text <- if (has_prov)
    paste(prov$operation, prov$details, collapse = " | ") else ""
  share <- function(v) if (n) mean(v) else NA_real_
  nonempty <- function(col) {
    if (!col %in% names(w)) return(rep(FALSE, n))
    v <- as.character(w[[col]]); !is.na(v) & nzchar(trimws(v))
  }
  cov_status <- function(s)
    if (!is.finite(s)) "fail" else if (s >= 0.8) "pass"
    else if (s >= 0.5) "warn" else "fail"
  pct <- function(s) if (is.finite(s)) sprintf("%.0f%%", 100 * s) else "NA"

  doi_s <- share(nonempty("doi")); title_s <- share(nonempty("title"))
  year_s <- share(is.finite(suppressWarnings(as.numeric(w$year))))
  source_s <- share(nonempty("source")); abstract_s <- share(nonempty("abstract"))
  aff_s <- share(nonempty("affiliations"))
  author_works <- if (n && nrow(x$authorships))
    mean(w$work_id %in% x$authorships$work_id) else 0
  keyword_works <- if (n && nrow(x$keywords))
    mean(w$work_id %in% x$keywords$work_id) else 0
  orcid_s <- if ("orcid" %in% names(x$authors) && nrow(x$authors))
    mean(.bi_orcid_valid(.bi_pid_clean(x$authors$orcid, "orcid\\.org"))) else 0
  ror_s <- if ("ror_ids" %in% names(w)) share(!is.na(w$ror_ids))
           else if ("ror_id" %in% names(w)) share(!is.na(w$ror_id)) else 0
  refs <- x$references
  ref_share <- if (!is.null(refs) && nrow(refs))
    mean(refs$cited_id %in% w$work_id) else NA_real_
  years <- suppressWarnings(as.numeric(w$year)); years <- years[is.finite(years)]
  dedup <- grepl("deduplicate", prov_text, ignore.case = TRUE)
  query_recorded <- grepl("source=|query|pubmed:|openalex|opencitations",
                          prov_text, ignore.case = TRUE)
  dates_recorded <- has_prov && any(nzchar(as.character(prov$timestamp)))
  type_present <- any(c("document_type", "type", "doc_type") %in% names(w))
  lang_present <- any(c("language", "lang") %in% names(w))
  cite_present <- "cited_by_count" %in% names(w) &&
    any(suppressWarnings(as.numeric(w$cited_by_count)) > 0, na.rm = TRUE)

  item <- function(guideline, id, label, status, evidence, recommendation)
    data.frame(guideline = guideline, item_id = id, item = label,
               status = status, evidence = evidence,
               recommendation = recommendation, stringsAsFactors = FALSE)
  na_item <- function(guideline, id, label, need)
    item(guideline, id, label, "not_assessable",
         "Not stored in the biblio_project object.", need)

  out <- do.call(rbind, list(
    item("GLOBAL", "G01", "Corpus size reported",
         if (n > 0) "pass" else "fail",
         sprintf("%d works in the project.", n),
         "Report the final corpus size after all exclusions."),
    item("GLOBAL", "G02", "Data source / database identified",
         if (query_recorded) "pass" else if (has_prov) "warn" else "fail",
         if (has_prov) paste0("Provenance: ", substr(prov_text, 1, 160))
         else "No provenance log.",
         "Record database(s) and exact query strings in provenance."),
    item("GLOBAL", "G03", "Retrieval date recorded",
         if (dates_recorded) "pass" else "fail",
         if (dates_recorded)
           paste0("First provenance timestamp: ", prov$timestamp[1L])
         else "No provenance timestamps.",
         "Record the search/retrieval date for every source."),
    item("GLOBAL", "G04", "Publication period covered",
         cov_status(year_s),
         sprintf("Years %s; %s of works have a year.",
                 if (length(years)) paste0(min(years), "-", max(years)) else "unknown",
                 pct(year_s)),
         "State the period and justify its bounds."),
    item("GLOBAL", "G05", "Deduplication performed and logged",
         if (dedup) "pass" else "warn",
         if (dedup) "deduplicate_biblio() in provenance."
         else "No deduplication step in provenance.",
         "Run deduplicate_biblio() (or log the equivalent) and report removals."),
    item("GLOBAL", "G06", "DOI coverage",
         cov_status(doi_s), sprintf("%s of works have a DOI.", pct(doi_s)),
         "Recover missing DOIs or report the gap as a limitation."),
    item("GLOBAL", "G07", "Title completeness",
         cov_status(title_s),
         sprintf("%s of works have a title.", pct(title_s)),
         "Titles drive deduplication and text analyses; complete them."),
    item("GLOBAL", "G08", "Author coverage",
         cov_status(author_works),
         sprintf("%s of works have at least one authorship; %d authors.",
                 pct(author_works), nrow(x$authors)),
         "Report author-name harmonization rules."),
    item("GLOBAL", "G09", "Author persistent identifiers (ORCID)",
         cov_status(orcid_s),
         sprintf("%s of authors carry a valid ORCID.", pct(orcid_s)),
         "Run reconcile_pids() before author-level evaluation (DORA/CoARA)."),
    item("GLOBAL", "G10", "Affiliation coverage",
         cov_status(aff_s),
         sprintf("%s of works have affiliations.", pct(aff_s)),
         "Needed for institution/country analyses."),
    item("GLOBAL", "G11", "Institution persistent identifiers (ROR)",
         cov_status(ror_s),
         sprintf("%s of works carry a ROR ID.", pct(ror_s)),
         "enrich_countries(use_ror = TRUE) + reconcile_pids()."),
    item("GLOBAL", "G12", "Keyword coverage",
         cov_status(keyword_works),
         sprintf("%s of works have keywords; %d work-keyword links.",
                 pct(keyword_works), nrow(x$keywords)),
         "State keyword source (author vs index terms) and cleaning."),
    item("GLOBAL", "G13", "Source (journal) coverage",
         cov_status(source_s),
         sprintf("%s of works have a source.", pct(source_s)),
         "Needed for source-level normalization."),
    item("GLOBAL", "G14", "Abstract coverage",
         cov_status(abstract_s),
         sprintf("%s of works have an abstract.", pct(abstract_s)),
         "Needed for text mining / LLM steps; report the gap."),
    item("GLOBAL", "G15", "Citation counts present",
         if (cite_present) "pass" else "warn",
         if (cite_present) "cited_by_count present with positive values."
         else "cited_by_count absent or all zero (unknown vs uncited).",
         "State the citation source and extraction date; zero may mean unknown."),
    item("GLOBAL", "G16", "Reference lists resolved",
         if (!is.finite(ref_share)) "fail" else cov_status(ref_share),
         if (is.finite(ref_share))
           sprintf("%d reference edges, %s resolved in-corpus.",
                   nrow(refs), pct(ref_share))
         else "No reference edges.",
         "Disruption/co-citation analyses need resolved references; see disruption_audit()."),
    item("GLOBAL", "G17", "Document types available",
         if (type_present) "pass" else "warn",
         if (type_present) "Document-type column present."
         else "No type/document_type column.",
         "Report included document types and any exclusions."),
    item("GLOBAL", "G18", "Language information available",
         if (lang_present) "pass" else "warn",
         if (lang_present) "Language column present."
         else "No language column.",
         "Report language restrictions, if any."),
    item("BIBLIO", "B01", "Provenance / audit trail kept",
         if (has_prov) "pass" else "fail",
         sprintf("%d provenance record(s).", if (has_prov) nrow(prov) else 0L),
         "Keep audit_biblio() output with the study materials."),
    item("BIBLIO", "B02", "Software and versions citable",
         "pass",
         sprintf("biblioIntegrator %s on %s.",
                 as.character(utils::packageVersion("biblioIntegrator")),
                 R.version.string),
         "Cite software versions; biblio_methods_text() drafts this."),
    item("BIBLIO", "B03", "Indicator formulas declared",
         "warn",
         "Formulas live in function help, not in the object.",
         "Name each indicator variant and formula in Methods (e.g. DI1 vs DI5, PP tie handling)."),
    na_item("GLOBAL", "G19", "Eligibility / inclusion criteria",
            "State criteria in Methods; they are not stored in the object."),
    na_item("GLOBAL", "G20", "Screening flow (records in/out per stage)",
            "Report a flow diagram/counts; screening is not stored in the object."),
    na_item("BIBLIO", "B04", "Search strategy peer review / validation",
            "Describe validation of the query (e.g. seed articles retrieved)."),
    na_item("BIBLIO", "B05", "Data and code availability",
            "Deposit corpus snapshot + analysis code with a DOI."),
    na_item("BIBLIO", "B06", "Funding and conflicts of interest",
            "Declare funding/conflicts in the manuscript."),
    na_item("BIBLIO", "B07", "Limitations of the database coverage",
            "Discuss database biases for the field/region/language.")
  ))
  rownames(out) <- NULL
  attr(out, "summary") <- table(factor(
    out$status, levels = c("pass", "warn", "fail", "not_assessable")))
  out
}

#' Draft a reproducible Methods section from a biblio_project (native)
#'
#' Assembles a native (no Python/Biblium needed; compare
#' [biblium_methods_text()]) Methods draft from what the object actually
#' contains: corpus size, period, sources, authors, keywords, references,
#' DOI coverage, deduplication and other provenance steps, and software
#' citations with versions. Anything the object does not know -- database,
#' exact query, retrieval date, eligibility criteria -- is left as a
#' bracketed placeholder for the author, never invented. The result is a
#' draft to edit, in English or Portuguese, returned as a
#' `biblio_methods_text` object (printing shows the text).
#'
#' @param x A `biblio_project`.
#' @param language `"en"` or `"pt"`.
#' @return A `biblio_methods_text` list with `engine = "native"`,
#'   `language`, `text` and the `counts` used.
#' @export
#' @examples
#' x <- as_biblio_project(example_biblio())
#' biblio_methods_text(x)
#' biblio_methods_text(x, language = "pt")$text
biblio_methods_text <- function(x, language = c("en", "pt")) {
  language <- match.arg(language)
  x <- .bi_frontier_project(x)
  w <- x$works; prov <- x$provenance
  years <- suppressWarnings(as.numeric(w$year)); years <- years[is.finite(years)]
  period <- if (length(years)) paste0(min(years), "-", max(years)) else "[period]"
  doi_share <- if (nrow(w))
    mean(!is.na(w$doi) & nzchar(trimws(as.character(w$doi)))) else NA_real_
  ops <- if (!is.null(prov) && nrow(prov))
    unique(as.character(prov$operation)) else character()
  dedup <- any(grepl("deduplicate", ops, ignore.case = TRUE))
  sources <- sort(unique(as.character(w$source)))
  sources <- sources[!is.na(sources) & nzchar(sources)]
  counts <- list(
    n_works = nrow(w), n_authors = nrow(x$authors),
    n_sources = length(sources),
    n_keyword_links = nrow(x$keywords),
    n_keywords = length(unique(x$keywords$keyword)),
    n_references = if (is.null(x$references)) 0L else nrow(x$references),
    period = period, doi_share = doi_share,
    provenance_operations = ops)
  pkg_v <- as.character(utils::packageVersion("biblioIntegrator"))
  igraph_v <- as.character(utils::packageVersion("igraph"))
  pct <- function(s) if (is.finite(s)) sprintf("%.0f%%", 100 * s) else "[?]"

  if (language == "en") {
    text <- paste0(
      "Bibliographic records were retrieved from [database(s)] on ",
      "[retrieval date] using the query [exact query string], covering ",
      "the period ", period, ". After [eligibility criteria and screening], ",
      "the final corpus comprised ", counts$n_works, " works from ",
      counts$n_sources, " sources, authored by ", counts$n_authors,
      " authors, with ", counts$n_keywords, " distinct keywords (",
      counts$n_keyword_links, " work-keyword links) and ",
      counts$n_references, " cited-reference links; ", pct(doi_share),
      " of the works carried a DOI. ",
      if (dedup) paste0("Duplicate records were removed with ",
                        "deduplicate_biblio() (exact DOI or normalized ",
                        "title-year key); the removal log was retained. ")
      else "[Describe deduplication and name harmonization.] ",
      "Analyses were performed in ", R.version.string,
      " with the biblioIntegrator package (version ", pkg_v,
      "; network computations via igraph ", igraph_v, "). ",
      "Indicator definitions, counting schemes (full/fractional) and ",
      "normalization strata are reported with each result; the provenance ",
      "log of the corpus (", length(ops), " recorded operation(s)",
      if (length(ops)) paste0(": ", paste(ops, collapse = ", ")) else "",
      ") is available with the study materials. [Data and code ",
      "availability statement.]")
  } else {
    text <- paste0(
      "Os registros bibliogr\u00e1ficos foram recuperados de [base(s) de ",
      "dados] em [data de recupera\u00e7\u00e3o], com a estrat\u00e9gia de busca ",
      "[estrat\u00e9gia exata], cobrindo o per\u00edodo de ", period, ". Ap\u00f3s ",
      "[crit\u00e9rios de elegibilidade e triagem], o corpus final reuniu ",
      counts$n_works, " trabalhos de ", counts$n_sources, " fontes, de ",
      counts$n_authors, " autores, com ", counts$n_keywords,
      " palavras-chave distintas (", counts$n_keyword_links,
      " v\u00ednculos trabalho-palavra-chave) e ", counts$n_references,
      " v\u00ednculos de refer\u00eancias citadas; ", pct(doi_share),
      " dos trabalhos tinham DOI. ",
      if (dedup) paste0("Registros duplicados foram removidos com ",
                        "deduplicate_biblio() (DOI exato ou chave ",
                        "t\u00edtulo-ano normalizada); o registro de remo\u00e7\u00f5es ",
                        "foi preservado. ")
      else "[Descrever deduplica\u00e7\u00e3o e harmoniza\u00e7\u00e3o de nomes.] ",
      "As an\u00e1lises foram realizadas no ", R.version.string,
      ", com o pacote biblioIntegrator (vers\u00e3o ", pkg_v,
      "; redes via igraph ", igraph_v, "). ",
      "As defini\u00e7\u00f5es dos indicadores, os esquemas de contagem ",
      "(integral/fracion\u00e1ria) e os estratos de normaliza\u00e7\u00e3o s\u00e3o ",
      "reportados junto a cada resultado; o registro de proven\u00eancia do ",
      "corpus (", length(ops), " opera\u00e7\u00e3o(\u00f5es) registrada(s)",
      if (length(ops)) paste0(": ", paste(ops, collapse = ", ")) else "",
      ") est\u00e1 dispon\u00edvel com os materiais do estudo. [Declara\u00e7\u00e3o de ",
      "disponibilidade de dados e c\u00f3digo.]")
  }
  structure(list(engine = "native", language = language, text = text,
                 counts = counts),
            class = "biblio_methods_text")
}
