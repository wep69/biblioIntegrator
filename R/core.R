# Internal helpers ---------------------------------------------------------
.bi_norm_doi <- function(x) {
  x <- tolower(trimws(as.character(x)))
  x <- sub("^https?://(dx\\.)?doi\\.org/", "", x)
  x <- sub("^doi:\\s*", "", x)
  x[is.na(x)] <- ""
  x
}
# identificador estavel derivado do conteudo. O hash anterior era uma soma
# ponderada por posicao (linear), que colidia em titulos com molde fixo: quatro
# pares de obras distintas do corpus simulado recebiam o mesmo work_id. O
# xxhash64 tem colisao desprezivel e a construcao do projeto ainda confere
# duplicatas (ver as_biblio_project).
.bi_id <- function(prefix, x) {
  x <- as.character(x); x[is.na(x)] <- ""
  vapply(x, function(z)
    paste0(prefix, digest::digest(z, algo = "xxhash64", serialize = FALSE)),
    character(1), USE.NAMES = FALSE)
}
# lista padrao de palavras funcionais do ingles usada pela contagem de termos.
# Fica em funcao propria para que `stopwords` do usuario seja ACRESCENTADO a ela
# (antes, informar stopwords descartava a lista padrao inteira).
.bi_stopwords <- function() {
  c("and","the","for","with","under","of","in","to","on","at","by","from","as",
    "a","an","is","are","was","were","be","been","that","this","these","those",
    "it","its","into","between","among","over","after","before","using","used")
}
.bi_split <- function(x) {
  if (length(x) == 0L || is.na(x) || !nzchar(trimws(x))) return(character())
  y <- trimws(unlist(strsplit(as.character(x), "[;|]")))
  unique(y[nzchar(y)])
}
.bi_cols <- function(d, candidates, default = NA_character_) {
  hit <- candidates[candidates %in% tolower(names(d))][1]
  if (is.na(hit)) return(rep(default, nrow(d)))
  d[[which(tolower(names(d)) == hit)[1]]]
}
.bi_coalesce_cols <- function(d, candidates, default = "") {
  # Harmonizacao com fallback por linha: a primeira coluna candidata com
  # valor nao ausente/vazio vence (ex.: title vazio cai para TI, abstract
  # vazio cai para AB). Antes so a primeira coluna existente era usada.
  n <- nrow(d); out <- rep(default, n); lower <- tolower(names(d))
  for (cand in candidates) {
    j <- match(cand, lower); if (is.na(j)) next
    v <- as.character(d[[j]]); v[is.na(v)] <- ""
    cur <- out; cur[is.na(cur)] <- ""
    take <- !nzchar(trimws(cur)) & nzchar(trimws(v)); out[take] <- v[take]
  }
  out
}
.bi_as_numeric <- function(v) {
  # factor vira rotulo (nunca codigo interno); texto com separador de milhar ok
  if (is.factor(v)) v <- as.character(v)
  if (is.character(v)) v <- gsub(",", "", trimws(v), fixed = TRUE)
  suppressWarnings(as.numeric(v))
}
.bi_as_integer <- function(v) suppressWarnings(as.integer(.bi_as_numeric(v)))
.bi_project <- function(works, authorships=data.frame(), authors=data.frame(), keywords=data.frame(), references=data.frame(), provenance=data.frame()) {
  structure(list(works=works, authorships=authorships, authors=authors, keywords=keywords,
                 references=references, provenance=provenance), class="biblio_project")
}
.bi_add_provenance <- function(x, operation, details="") {
  row <- data.frame(timestamp=as.character(Sys.time()), operation=operation, details=as.character(details), stringsAsFactors=FALSE)
  x$provenance <- if (nrow(x$provenance)) rbind(x$provenance,row) else row
  x
}
.bi_membership <- function(groups, n) {
  if (is.factor(groups) || is.character(groups)) {
    if (anyNA(groups))
      stop("`groups` contem valores ausentes; trate os casos sem grupo antes de agrupar.",
           call.=FALSE)
    f <- factor(as.character(groups))
    if (nlevels(f) < 2L)
      stop("`groups` precisa de pelo menos dois niveis para formar grupos (recebi ",
           nlevels(f), ").", call.=FALSE)
    m <- stats::model.matrix(~0 + f)
    colnames(m) <- levels(f)  # nomes limpos, e nao "factor(groups)2020-2025"
    return(m)
  }
  if (is.data.frame(groups) || is.matrix(groups)) {
    m <- as.matrix(groups); storage.mode(m) <- "numeric"; return((m>0)*1)
  }
  stop("`groups` must be a factor/character vector or a membership matrix.", call.=FALSE)
}
.bi_entity_matrix <- function(x, entity=c("keyword","author")) {
  entity <- match.arg(entity); n <- nrow(x$works); ids <- x$works$work_id
  tab <- if (entity=="keyword") x$keywords else x$authorships
  nm <- if (entity=="keyword") "keyword" else "author_id"
  if (!nrow(tab)) return(matrix(0,n,0,dimnames=list(ids,character())))
  vals <- sort(unique(as.character(tab[[nm]])))
  m <- matrix(0,n,length(vals),dimnames=list(ids,vals)); ii <- match(tab$work_id,ids); jj <- match(tab[[nm]],vals)
  ok <- !is.na(ii)&!is.na(jj); m[cbind(ii[ok],jj[ok])] <- 1; m
}
# guarda de gerador aleatorio: captura/restaura .Random.seed do usuário (A5)
.bi_rng_get <- function() {
  if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE))
    list(had = TRUE, old = get(".Random.seed", envir = .GlobalEnv, inherits = FALSE))
  else list(had = FALSE, old = NULL)
}
.bi_rng_set <- function(state) {
  if (state$had) assign(".Random.seed", state$old, envir = .GlobalEnv)
  else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE))
    rm(list = ".Random.seed", envir = .GlobalEnv)
  invisible(NULL)
}

#' Example bibliographic corpus
#'
#' Returns a small agronomy-oriented corpus used in examples and tests.
#' @return A data frame.
#' @export
#' @examples
#' d <- example_biblio(); head(d)
#' nrow(example_biblio())
#' names(example_biblio())
example_biblio <- function() {
  data.frame(
    title=c("Silicon and salinity tolerance in rice","Soil carbon under cover crops","Remote sensing of soybean nitrogen","Silicon nutrition in maize drought","Cover crops and soil aggregation","Machine learning for crop yield","Salinity responses of wheat","Soil microbiome under rotation","UAV phenotyping of soybean","Meta-analysis of silicon stress","Nitrogen use efficiency in maize","Climate-smart soil management"),
    year=c(2018,2019,2020,2021,2022,2023,2017,2020,2024,2025,2022,2024),
    doi=paste0("10.1000/agri.",1:12),
    authors=c("Silva A; Pereira W","Martins B; Costa C","Lima D; Pereira W","Silva A; Gomez E","Martins B; Lima D","Costa C; Rao F","Gomez E; Silva A","Rao F; Martins B","Lima D; Costa C","Pereira W; Silva A","Rao F; Gomez E","Martins B; Pereira W"),
    keywords=c("silicon; salinity; rice","soil carbon; cover crops","remote sensing; soybean; nitrogen","silicon; drought; maize","cover crops; aggregation; soil","machine learning; yield","salinity; wheat","soil microbiome; rotation","UAV; soybean; phenotyping","silicon; meta-analysis; stress","nitrogen; maize; efficiency","climate-smart; soil; management"),
    citations=c(42,35,28,31,22,18,55,26,12,9,17,14),
    source=c("Field Crops","Soil Science","Remote Sensing","Plant Nutrition","Soil Science","Agricultural Systems","Plant Stress","Soil Biology","Precision Agriculture","Agronomy Reviews","Crop Science","Sustainable Agriculture"), stringsAsFactors=FALSE)
}

#' Construct a bibliometric project
#'
#' Harmonizes a bibliographic data frame into relational tables while retaining provenance.
#' @param x Data frame or existing `biblio_project`.
#' @param source Source label recorded in provenance.
#' @return A `biblio_project`.
#' @export
#' @examples
#' x <- as_biblio_project(example_biblio())
#' x2 <- as_biblio_project(head(example_biblio(), 5), source="demo")
#' inherits(as_biblio_project(x), "biblio_project")
as_biblio_project <- function(x, source="user") {
  if (inherits(x,"biblio_project")) return(x)
  if (!is.data.frame(x)) stop("`x` must be a data frame or biblio_project.", call.=FALSE)
  title <- .bi_coalesce_cols(x,c("title","ti","document_title"))
  year <- .bi_as_integer(.bi_coalesce_cols(x,c("year","py","publication_year")))
  doi <- .bi_norm_doi(.bi_coalesce_cols(x,c("doi","di")))
  wid <- .bi_coalesce_cols(x,c("work_id","id","eid","ut"))
  miss <- is.na(wid)|!nzchar(wid); wid[miss] <- .bi_id("W",paste(title[miss],year[miss],doi[miss]))
  # defesa em profundidade: mesmo com hash de colisao desprezivel, identificadores
  # repetidos sao detectados na construcao e desambiguados com aviso. Antes, uma
  # colisao silenciosa inflava todo merge por work_id (853 -> 871 vinculos).
  if (anyDuplicated(wid)) {
    dups <- unique(wid[duplicated(wid)])
    for (d in dups) {
      k <- which(wid == d)
      wid[k[-1]] <- paste0(wid[k[-1]], "-", seq_along(k[-1]))
    }
    warning("Identificadores work_id colidiram em ", length(dups),
            " caso(s); as ocorrencias repetidas receberam sufixo numerico.",
            call.=FALSE)
  }
  affiliations <- .bi_coalesce_cols(x,c("affiliations","affiliation","c1","addresses","address","rp","institutions","institution"))
  works <- data.frame(work_id=wid,title=title,year=year,doi=doi,
                      source=.bi_coalesce_cols(x,c("source","journal","so","source_title","publication_name")),
                      cited_by_count=.bi_as_numeric(.bi_coalesce_cols(x,c("cited_by_count","citations","tc"))),
                      abstract=.bi_coalesce_cols(x,c("abstract","ab","abstract_text")),
                      affiliations=affiliations, stringsAsFactors=FALSE)
  works$cited_by_count[is.na(works$cited_by_count)] <- 0
  ar <- .bi_coalesce_cols(x,c("authors","author","au","author_names")); auth=list(); aut=list()
  for(i in seq_len(nrow(x))) { a <- .bi_split(ar[i]); if(length(a)){ aid=.bi_id("A",a); auth[[length(auth)+1L]]=data.frame(work_id=wid[i],author_id=aid,stringsAsFactors=FALSE); aut[[length(aut)+1L]]=data.frame(author_id=aid,display_name=a,stringsAsFactors=FALSE)}}
  authorships <- if(length(auth)) unique(do.call(rbind,auth)) else data.frame(work_id=character(),author_id=character())
  authors <- if(length(aut)) unique(do.call(rbind,aut)) else data.frame(author_id=character(),display_name=character())
  kr <- .bi_coalesce_cols(x,c("keywords","de","author_keywords")); kw=list()
  for(i in seq_len(nrow(x))) { k=.bi_split(kr[i]); if(length(k)) kw[[length(kw)+1L]]=data.frame(work_id=wid[i],keyword=tolower(k),stringsAsFactors=FALSE) }
  keywords <- if(length(kw)) unique(do.call(rbind,kw)) else data.frame(work_id=character(),keyword=character())
  # referencias citadas preservadas (CR/references/...): DOI que casa com uma
  # obra do corpus vira o work_id dela; o restante fica como texto citado.
  rr <- .bi_coalesce_cols(x,c("references","cited_references","cr","reference_list","reference"))
  refs=list()
  for(i in seq_len(nrow(x))) { r <- .bi_split(rr[i]); if(length(r)) {
    m <- match(.bi_norm_doi(r), doi); cited <- ifelse(is.na(m), r, wid[m])
    refs[[length(refs)+1L]] <- data.frame(citing_id=wid[i],cited_id=cited,stringsAsFactors=FALSE) } }
  references <- if(length(refs)) unique(do.call(rbind,refs)) else data.frame(citing_id=character(),cited_id=character(),stringsAsFactors=FALSE)
  p <- .bi_project(works,authorships,authors,keywords,references,data.frame())
  .bi_add_provenance(p,"as_biblio_project",paste0("source=",source,"; n=",nrow(works)))
}

#' Print a bibliometric project
#' @param x A `biblio_project`.
#' @param ... Unused.
#' @return `x`, invisibly.
#' @export
print.biblio_project <- function(x, ...) { cat("<biblio_project>",nrow(x$works),"works;",nrow(x$authors),"authors;",nrow(x$keywords),"work-keyword links\n"); invisible(x) }

#' Inspect the provenance log
#' @param x A `biblio_project`.
#' @return A data frame.
#' @export
#' @examples
#' audit_biblio(as_biblio_project(example_biblio()))
#' nrow(audit_biblio(as_biblio_project(head(example_biblio()))))
#' names(audit_biblio(as_biblio_project(example_biblio())))
audit_biblio <- function(x) { stopifnot(inherits(x,"biblio_project")); x$provenance }

#' Import a bibliographic file
#' @param path CSV, TSV, JSON, RIS, BibTeX, or database export.
#' @param dbsource Optional source for `bibliometrix::convert2df()`.
#' @param format Optional format for `bibliometrix::convert2df()`.
#' @return A `biblio_project`.
#' @export
#' @examples
#' f <- tempfile(fileext = ".csv")
#' utils::write.csv(example_biblio(), f, row.names = FALSE)
#' biblio_import(f)
#' f2 <- tempfile(fileext=".json"); jsonlite::write_json(example_biblio(),f2); biblio_import(f2)
#' biblio_import(f, dbsource="auto")
biblio_import <- function(path, dbsource=NULL, format=NULL) {
  ext <- tolower(tools::file_ext(path))
  if(ext %in% c("csv","tsv")) d <- utils::read.table(path,header=TRUE,sep=if(ext=="tsv") "\t" else ",",quote='"',comment.char="",check.names=FALSE)
  else if(ext=="json") d <- as.data.frame(jsonlite::read_json(path,simplifyVector=TRUE))
  else if(requireNamespace("bibliometrix",quietly=TRUE)) {
    ds <- if(is.null(dbsource)||identical(dbsource,"auto")) "wos" else dbsource; fm <- if(is.null(format)) ext else format
    d <- bibliometrix::convert2df(path,dbsource=ds,format=fm)
  } else stop("For this file type install 'bibliometrix', or provide CSV/TSV/JSON.",call.=FALSE)
  as_biblio_project(d,source=basename(path))
}

.bi_cache_on <- function() isTRUE(getOption("biblioIntegrator.cache",TRUE))

#' Configure package options
#'
#' Central registry: `biblioIntegrator.python` (backend executable),
#' `biblioIntegrator.email` (contact email for NCBI E-utilities; the
#' OpenAlex `mailto` polite pool is deprecated and ignored),
#' `biblioIntegrator.cache` (master disk-cache switch, default `TRUE`).
#' Honored by the OpenAlex benchmark, country enrichment and PubMed caches.
#' @param ... Named values to set; empty call lists the current settings.
#' @return The settings list, invisibly after setting.
#' @export
#' @examples
#' biblio_config()
#' biblio_config(biblioIntegrator.cache=FALSE)
#' biblio_config(biblioIntegrator.cache=TRUE)
biblio_config <- function(...) {
  dots=list(...)
  if(!length(dots)) return(list(python=getOption("biblioIntegrator.python"),email=getOption("biblioIntegrator.email"),cache=.bi_cache_on()))
  allowed=c("biblioIntegrator.python","biblioIntegrator.email","biblioIntegrator.cache")
  nm=names(dots); if(is.null(nm)||any(!nzchar(nm)))stop("All arguments must be named.",call.=FALSE)
  bad=setdiff(nm,allowed); if(length(bad))stop("Unknown options: ",paste(bad,collapse=", "),call.=FALSE)
  if("biblioIntegrator.cache"%in%nm)dots[["biblioIntegrator.cache"]]=isTRUE(dots[["biblioIntegrator.cache"]])
  do.call(options,dots); invisible(biblio_config())
}

# NCBI E-utilities (PubMed) ------------------------------------------------
#
# `tool` e `email` identificam o cliente (exigencia do NCBI); `api_key`
# (ambiente `NCBI_API_KEY`) eleva o limite de 3 para 10 pedidos/s. A chave
# viaja como parametro de query exigido pelo servico, mas nunca entra em
# mensagens de erro, proveniencia ou nome/conteudo do cache. Os campos
# `count`/`retmax`/`retstart` do JSON chegam como strings e sao convertidos
# para inteiro antes de qualquer calculo (item 26).

.bi_eutils <- function(endpoint, query, tool, email, api_key, max_retries) {
  q <- c(list(db = "pubmed"), query, list(tool = tool, retmode = "json"))
  if (!is.null(email)) q$email <- email
  if (!is.null(api_key)) q$api_key <- api_key
  req <- .bi_req(paste0("https://eutils.ncbi.nlm.nih.gov/entrez/eutils/",
                        endpoint), query = q)
  .bi_http_get_json(req, max_retries = max_retries,
                    context = "NCBI E-utilities")
}

# Um esearch normalizado: inteiros, PMIDs como texto, erro embutido (o NCBI
# devolve HTTP 200 com `error` no JSON, ex.: teto de 9.999) e rate limit.
.bi_esearch <- function(query, retmax, retstart, tool, email, api_key,
                        max_retries, mindate = NULL, maxdate = NULL) {
  q <- list(term = query, retmax = as.integer(retmax),
            retstart = as.integer(retstart))
  if (!is.null(mindate)) {
    q$datetype <- "pdat"
    q$mindate <- format(mindate, "%Y/%m/%d")
    q$maxdate <- format(maxdate, "%Y/%m/%d")
  }
  js <- .bi_eutils("esearch.fcgi", q, tool, email, api_key, max_retries)
  res <- js$esearchresult
  if (is.null(res))
    stop("NCBI E-utilities returned no esearchresult.", call. = FALSE)
  err <- res$error %||% res$ERROR
  if (!is.null(err) && length(err) && nzchar(as.character(err)[1L])) {
    return(list(count = NA_integer_, retmax = NA_integer_,
                retstart = NA_integer_, ids = character(),
                error = .bi_scrub_secrets(as.character(err)[1L]),
                rate_limit = attr(js, "rate_limit")))
  }
  count <- .bi_as_integer(res$count)
  if (length(count) == 0L || is.na(count))
    stop("NCBI E-utilities returned a non-integer `count`.", call. = FALSE)
  ids <- as.character(unlist(res$idlist, use.names = FALSE))
  ids <- ids[!is.na(ids) & nzchar(ids)]
  list(count = count,
       retmax = .bi_as_integer(res$retmax),
       retstart = .bi_as_integer(res$retstart),
       ids = ids, error = NULL, rate_limit = attr(js, "rate_limit"))
}

# Particao recursiva por janela de datas de publicacao para contornar o teto
# rigido de 9.999 registros do ESearch (`retstart <= 9998`). Janelas sao
# visitadas da mais recente para a mais antiga ate atingir `retmax`; uma
# janela de um unico dia ainda acima do teto e truncada com aviso e a
# reconciliacao final denuncia a diferenca.
.bi_pubmed_partition <- function(query, retmax, tool, email, api_key,
                                 max_retries, mindate, maxdate, state) {
  if (length(state$ids) >= retmax) return(invisible(NULL))
  probe <- .bi_esearch(query, 0L, 0L, tool, email, api_key, max_retries,
                       mindate, maxdate)
  state$rate_limit <- probe$rate_limit
  if (!is.null(probe$error)) {
    state$errors <- c(state$errors, probe$error)
    return(invisible(NULL))
  }
  if (probe$count == 0L) return(invisible(NULL))
  if (probe$count <= 9999L) {
    want <- min(probe$count, retmax - length(state$ids))
    page <- .bi_esearch(query, want, 0L, tool, email, api_key, max_retries,
                        mindate, maxdate)
    state$rate_limit <- page$rate_limit
    state$partitions <- state$partitions + 1L
    if (!is.null(page$error)) {
      state$errors <- c(state$errors, page$error)
      return(invisible(NULL))
    }
    state$ids <- c(state$ids, setdiff(page$ids, state$ids))
    return(invisible(NULL))
  }
  if (mindate >= maxdate) {
    warning("PubMed window ", format(mindate), " alone exceeds 9,999 ",
            "records (", probe$count, "); keeping the first 9,999.",
            call. = FALSE)
    page <- .bi_esearch(query, 9999L, 0L, tool, email, api_key, max_retries,
                        mindate, maxdate)
    state$partitions <- state$partitions + 1L
    if (is.null(page$error))
      state$ids <- utils::head(c(state$ids, setdiff(page$ids, state$ids)),
                               retmax)
    return(invisible(NULL))
  }
  mid <- mindate + floor(as.numeric(maxdate - mindate) / 2)
  .bi_pubmed_partition(query, retmax, tool, email, api_key, max_retries,
                       mid + 1L, maxdate, state)
  .bi_pubmed_partition(query, retmax, tool, email, api_key, max_retries,
                       mindate, mid, state)
  invisible(NULL)
}

.bi_pubmed_authors <- function(a) {
  if (is.data.frame(a)) {
    if (!"name" %in% names(a)) return("")
    return(paste(a$name, collapse = "; "))
  }
  if (!length(a)) return("")
  paste(vapply(a, function(z) {
    n <- tryCatch(z[["name"]], error = function(e) NULL)
    if (is.null(n) || length(n) == 0L) "" else as.character(n)[1L]
  }, character(1L)), collapse = "; ")
}

.bi_pubmed_doi <- function(r) {
  aids <- r$articleids
  if (length(aids)) {
    for (a in aids) {
      if (identical(tolower(as.character(a$idtype %||% "")[1L]), "doi")) {
        v <- as.character(a$value %||% "")[1L]
        if (nzchar(v)) return(v)
      }
    }
  }
  a <- as.character(r$elocationid %||% "")[1L]
  m <- regmatches(a, regexpr("10\\.[0-9]{4,}/[^ ]+", a))
  if (length(m) && nzchar(m)) m else ""
}

#' Import PubMed records via NCBI E-utilities
#'
#' Searches (`esearch`) and summarizes (`esummary`, in chunks of 200 PMIDs)
#' without extra packages. PubMed carries no citation counts (`citations`
#' is 0 = unknown) and no author keywords. COBISS is not supported
#' (documented wontfix: no demand and no stable public JSON API for the
#' needed fields).
#'
#' NCBI asks every client to identify itself with `tool` and `email`; a
#' free `api_key` (or the `NCBI_API_KEY` environment variable) raises the
#' limit from 3 to 10 requests/second. The key is never logged, cached or
#' recorded in provenance. Rate-limit headers
#' (`X-Ratelimit-Limit`/`X-Ratelimit-Remaining`) are captured and HTTP 429
#' responses are retried with backoff honoring `Retry-After`.
#'
#' ESearch has a hard ceiling of 9,999 records per query window. When more
#' than 9,999 records are requested, the search is partitioned recursively
#' into publication-date windows (`mindate`/`maxdate`, `datetype = "pdat"`,
#' most recent first, so partitioned retrieval is date-ordered rather than
#' relevance-ordered) and the unique PMIDs are reconciled against the
#' reported `count`; any shortfall is warned about, never silent.
#' @param query PubMed query (Entrez syntax).
#' @param retmax Maximum records.
#' @param email Optional contact email for NCBI; defaults to the
#'   `biblioIntegrator.email` option when set.
#' @param use_cache Logical: reuse the on-disk query cache.
#' @param tool Client name sent to NCBI.
#' @param api_key NCBI API key; defaults to the `NCBI_API_KEY` environment
#'   variable. Empty means unauthenticated (3 requests/second).
#' @param max_retries Retries on HTTP 429 and transient 5xx.
#' @return A `biblio_project` with source `"pubmed:<query>"` and an additive
#'   `works$pmid` column.
#' @export
#' @examples
#' \dontrun{
#' biblio_import_pubmed("aspirin[Title]",retmax=3)
#' }
biblio_import_pubmed <- function(query, retmax = 100L, email = NULL,
                                 use_cache = TRUE,
                                 tool = "biblioIntegrator",
                                 api_key = Sys.getenv("NCBI_API_KEY"),
                                 max_retries = 3L) {
  if (!is.character(query) || length(query) != 1L || !nzchar(trimws(query)))
    stop("`query` must be a non-empty PubMed query.", call. = FALSE)
  retmax <- suppressWarnings(as.integer(retmax)[1L])
  if (is.na(retmax) || retmax < 1L)
    stop("`retmax` must be >= 1.", call. = FALSE)
  tool <- .bi_secret(tool)
  if (is.null(tool)) stop("`tool` must be a non-empty client name.",
                          call. = FALSE)
  if (is.null(email)) email <- getOption("biblioIntegrator.email", NULL)
  email <- .bi_secret(email)
  key <- .bi_secret(api_key)
  # v2: resultados particionados nao podem reusar cache truncado da v1;
  # email/chave fora da chave do cache
  cache_key <- paste0("pm2_", digest::digest(paste(query, retmax),
                                             algo = "xxhash64"), ".json")
  cp <- file.path(tools::R_user_dir("biblioIntegrator", "cache"), cache_key)
  provenance_details <- NULL
  if (isTRUE(use_cache) && .bi_cache_on() && file.exists(cp)) {
    d <- as.data.frame(jsonlite::read_json(cp, simplifyVector = TRUE),
                       check.names = FALSE)
    provenance_details <- "cache=hit"
  } else {
    first <- .bi_esearch(query, min(retmax, 9999L), 0L, tool, email, key,
                         max_retries)
    if (!is.null(first$error) && retmax <= 9999L)
      stop("NCBI E-utilities esearch error: ", first$error, call. = FALSE)
    count <- first$count
    ids <- first$ids
    partitions <- 1L
    rate_limit <- first$rate_limit
    if (!is.null(first$error) || (retmax > 9999L && count > 9999L)) {
      state <- new.env(parent = emptyenv())
      state$ids <- character(); state$partitions <- 0L
      state$errors <- character(); state$rate_limit <- rate_limit
      .bi_pubmed_partition(query, retmax, tool, email, key, max_retries,
                           as.Date("1800-01-01"), Sys.Date() + 366L, state)
      ids <- state$ids
      partitions <- state$partitions
      rate_limit <- state$rate_limit
      if (!length(ids) && length(state$errors))
        stop("NCBI E-utilities esearch error: ", state$errors[1L],
             call. = FALSE)
      # reconciliacao: PMIDs unicos contra o count total reportado
      expected <- if (is.na(count)) length(unique(ids)) else min(count, retmax)
      if (length(unique(ids)) != expected)
        warning("PubMed reconciliation: expected ", expected,
                " unique PMIDs (count = ", count, ", retmax = ", retmax,
                ") but partitioned retrieval returned ",
                length(unique(ids)), ". Records without a publication ",
                "date in range, or a single day above 9,999, can cause ",
                "this shortfall.", call. = FALSE)
    }
    ids <- unique(ids)
    if (length(ids) > retmax) ids <- ids[seq_len(retmax)]
    if (!length(ids)) stop("No PubMed records for query.", call. = FALSE)
    if (!is.na(count) && count > retmax)
      warning("PubMed reports ", count, " hits; keeping the first ",
              retmax, ".", call. = FALSE)
    chunks <- split(ids, ceiling(seq_along(ids) / 200L))
    recs <- list()
    for (chunk in chunks) {
      js <- .bi_eutils("esummary.fcgi",
                       list(id = paste(chunk, collapse = ",")),
                       tool, email, key, max_retries)
      rate_limit <- attr(js, "rate_limit")
      result <- js$result
      if (is.null(result))
        stop("NCBI E-utilities returned no esummary result.", call. = FALSE)
      for (pmid in chunk) {
        r <- result[[pmid]]
        if (!is.null(r)) recs[[pmid]] <- r
      }
    }
    if (!length(recs)) stop("No PubMed records for query.", call. = FALSE)
    g <- function(r, f) {
      v <- r[[f]]
      if (is.null(v) || length(v) == 0L) "" else as.character(v)[1L]
    }
    pmids <- names(recs)
    d <- data.frame(
      pmid = pmids,
      title = vapply(recs, g, character(1L), f = "title"),
      year = suppressWarnings(as.integer(substr(
        vapply(recs, function(r) {
          v <- g(r, "pubdate"); if (nzchar(v)) v else g(r, "sortpubdate")
        }, character(1L)), 1L, 4L))),
      doi = vapply(recs, .bi_pubmed_doi, character(1L)),
      authors = vapply(recs, function(r)
        .bi_pubmed_authors(r$authors %||% list()), character(1L)),
      keywords = "", citations = 0,
      source = vapply(recs, g, character(1L), f = "source"),
      abstract = "", stringsAsFactors = FALSE, check.names = FALSE)
    if (isTRUE(.bi_cache_on())) {
      dir.create(dirname(cp), recursive = TRUE, showWarnings = FALSE)
      jsonlite::write_json(d, cp, auto_unbox = TRUE)
    }
    provenance_details <- paste0(
      "count=", count, "; retrieved=", nrow(d), "; partitions=",
      partitions, "; api_key=", if (is.null(key)) "absent" else "present")
    if (!is.null(rate_limit) && is.finite(rate_limit$remaining))
      provenance_details <- paste0(provenance_details,
                                   "; ratelimit_remaining=",
                                   format(rate_limit$remaining))
  }
  x <- as_biblio_project(d, source = paste0("pubmed:", query))
  if ("pmid" %in% names(d)) x$works$pmid <- as.character(d$pmid)
  if (!is.null(provenance_details))
    x <- .bi_add_provenance(x, "biblio_import_pubmed", provenance_details)
  x
}

#' Convert to bibliometrix field-tag data
#' @param x A `biblio_project`.
#' @return A data frame compatible with common `bibliometrix` workflows.
#' @export
#' @examples
#' to_bibliometrix(as_biblio_project(example_biblio()))
#' nrow(to_bibliometrix(as_biblio_project(head(example_biblio()))))
#' names(to_bibliometrix(as_biblio_project(example_biblio())))
to_bibliometrix <- function(x) {
  w=x$works
  grp <- function(vals, ids) { if (!length(vals)) return(rep("", nrow(w)))
    v=tapply(vals, ids, paste, collapse=";"); out=unname(v[w$work_id]); out[is.na(out)]=""; as.character(out) }
  au=grp(x$authors$display_name[match(x$authorships$author_id,x$authors$author_id)], x$authorships$work_id)
  kw=grp(x$keywords$keyword, x$keywords$work_id)
  cr=if (!is.null(x$references) && nrow(x$references)) grp(x$references$cited_id, x$references$citing_id) else rep("",nrow(w))
  chr <- function(v) { v=as.character(v %||% rep("",nrow(w))); v[is.na(v)]=""; v }
  data.frame(TI=chr(w$title),PY=.bi_as_integer(w$year),DI=chr(w$doi),SO=chr(w$source),
             TC=.bi_as_numeric(w$cited_by_count),AU=au,DE=kw,
             AB=chr(w$abstract),CR=cr,C1=chr(w$affiliations),UT=chr(w$work_id),
             stringsAsFactors=FALSE)
}

#' Diagnose corpus quality
#' @param x A `biblio_project`.
#' @return A data frame of checks and counts.
#' @export
#' @examples
#' biblio_health(as_biblio_project(example_biblio()))
#' biblio_health(as_biblio_project(head(example_biblio())))
#' subset(biblio_health(as_biblio_project(example_biblio())), n>0)
biblio_health <- function(x) {
  # sem esta validacao, um data.frame devolvia as seis verificacoes zeradas, isto
  # e, um atestado de limpeza para entrada que nem e projeto (x$works e NULL)
  if (!inherits(x, "biblio_project"))
    stop("`x` must be a biblio_project; use as_biblio_project() first.", call.=FALSE)
  w=x$works; data.frame(check=c("missing_title","missing_year","missing_doi","duplicate_doi","duplicate_title_year","negative_citations"),
    n=c(sum(!nzchar(trimws(w$title))),sum(is.na(w$year)),sum(!nzchar(w$doi)),sum(duplicated(w$doi)&nzchar(w$doi)),sum(duplicated(paste(tolower(w$title),w$year))),sum(w$cited_by_count<0,na.rm=TRUE)),stringsAsFactors=FALSE)
}

#' Deduplicate bibliographic records
#'
#' A chave de comparacao e o DOI quando ele existe e o par titulo-ano
#' normalizado quando ele falta. Como consequencia, um registro SEM DOI nao e
#' reconhecido como duplicata do seu gemeo que TEM DOI; esse caso residual precisa
#' de decisao manual (recuperar o DOI na base de origem, excluir o registro ou
#' registrar a decisao na proveniencia).
#' @param x A `biblio_project`.
#' @param method `"doi_title_year"` (exact DOI or normalized title-year key) or
#'   `"fuzzy"` (exact pass plus Jaro-Winkler title match within year).
#' @param threshold Maximum Jaro-Winkler distance for fuzzy pairs.
#' @return A deduplicated `biblio_project` with a log attribute.
#' @export
#' @examples
#' x <- as_biblio_project(rbind(example_biblio(),example_biblio()[1,])); deduplicate_biblio(x)
#' nrow(deduplicate_biblio(x)$works)
#' attr(deduplicate_biblio(x),"dedup_log")
#' d <- example_biblio(); d$title[2] <- gsub("Soil","Soill",d$title[2])
#' d$doi[2] <- "10/x/fake"
#' if (requireNamespace("stringdist", quietly=TRUE)) nrow(deduplicate_biblio(as_biblio_project(d),"fuzzy")$works)
deduplicate_biblio <- function(x, method=c("doi_title_year","fuzzy"),threshold=0.10) {
  # match.arg: um metodo nao implementado precisa PARAR, e nao ser aceito e
  # ignorado (era o caso antes: method="title" devolvia o mesmo resultado)
  method=match.arg(method)
  w=x$works; key=ifelse(nzchar(w$doi),paste0("doi:",w$doi),paste0("ty:",tolower(gsub("[^[:alnum:]]","",w$title)),":",w$year)); keep=!duplicated(key)
  removed=w[!keep,c("work_id","title","doi"),drop=FALSE]; removed$match=rep("exact",nrow(removed))
  if(identical(method,"fuzzy")) {
    if(!requireNamespace("stringdist",quietly=TRUE))stop("Install 'stringdist' for fuzzy matching.",call.=FALSE)
    norm=tolower(gsub("[^[:alnum:]]","",w$title)); extra=logical(nrow(w))
    for(y in unique(w$year[keep])) {
      ii=which(keep&w$year%in%y); if(length(ii)<2L)next
      m=stringdist::stringdistmatrix(norm[ii],method="jw",p=0.1)
      drop=unique(which(upper.tri(m)&m<=threshold,arr.ind=TRUE)[,2L])
      if(length(drop))extra[ii[drop]]=TRUE
    }
    if(any(extra)) { removed=rbind(removed,data.frame(work_id=w$work_id[extra],title=w$title[extra],doi=w$doi[extra],match="fuzzy",stringsAsFactors=FALSE)); keep=keep&!extra }
  }
  ids=w$work_id[keep]
  x$works=w[keep,,drop=FALSE]; x$authorships=x$authorships[x$authorships$work_id%in%ids,,drop=FALSE]; x$keywords=x$keywords[x$keywords$work_id%in%ids,,drop=FALSE]
  x=.bi_add_provenance(x,"deduplicate_biblio",paste0("removed=",nrow(removed))); attr(x,"dedup_log")=removed; x
}

#' Compare coverage across bibliographic sources
#' @param ... Data frames or `biblio_project` objects.
#' @return A list with coverage and pairwise overlap.
#' @export
#' @examples
#' compare_sources(example_biblio(), head(example_biblio(),8))
#' compare_sources(as_biblio_project(example_biblio()), example_biblio()[5:12,])
#' compare_sources(A=example_biblio(), B=example_biblio()[1:6,])
compare_sources <- function(...) {
  z=list(...); if(is.null(names(z))||any(names(z)=="")) names(z)=paste0("source",seq_along(z))
  keys=lapply(z,function(a){ if(inherits(a,"biblio_project")) w=a$works else w=as_biblio_project(a)$works; ifelse(nzchar(w$doi),paste0("doi:",w$doi),paste0("ty:",tolower(w$title),":",w$year))})
  coverage=data.frame(source=names(keys),records=vapply(keys,length,integer(1)),unique=vapply(keys,function(k)sum(!duplicated(k)),integer(1)))
  # com uma unica base nao existe par para comparar: devolve cobertura e uma
  # tabela de sobreposicao vazia (antes, combn(1, 2) parava com "n < m")
  if (length(keys) < 2L) return(list(coverage=coverage,overlap=data.frame()))
  cmb=utils::combn(seq_along(keys),2); overlap=if(ncol(cmb)) data.frame(source1=names(keys)[cmb[1,]],source2=names(keys)[cmb[2,]],intersection=vapply(seq_len(ncol(cmb)),function(i)length(intersect(keys[[cmb[1,i]]],keys[[cmb[2,i]]])),integer(1))) else data.frame()
  list(coverage=coverage,overlap=overlap)
}

#' Descriptive bibliometric summary
#' @param x A `biblio_project`.
#' @return A list of summary tables.
#' @export
#' @examples
#' describe_biblio(as_biblio_project(example_biblio()))
#' describe_biblio(as_biblio_project(head(example_biblio())))$annual
#' describe_biblio(as_biblio_project(example_biblio()))$top_sources
describe_biblio <- function(x) {
  w=x$works; annual=stats::aggregate(list(documents=w$work_id,citations=w$cited_by_count),list(year=w$year),function(v)if(is.character(v))length(v) else sum(v,na.rm=TRUE))
  top_sources=sort(table(w$source),decreasing=TRUE); top_keywords=sort(table(x$keywords$keyword),decreasing=TRUE)
  list(n_documents=nrow(w),years=range(w$year,na.rm=TRUE),total_citations=sum(w$cited_by_count,na.rm=TRUE),annual=annual,top_sources=top_sources,top_keywords=top_keywords)
}

#' Author-level bibliometric metrics
#' @param x A `biblio_project`.
#' @return Author publication, citation, h-index, g-index and m-index metrics.
#' @export
#' @examples
#' biblio_metrics(as_biblio_project(example_biblio()))
#' head(biblio_metrics(as_biblio_project(example_biblio())),3)
#' subset(biblio_metrics(as_biblio_project(example_biblio())), documents>=2)
biblio_metrics <- function(x) {
  a=merge(x$authorships,x$works[,c("work_id","year","cited_by_count")],by="work_id"); a=merge(a,x$authors,by="author_id"); sp=split(a,a$author_id)
  out=lapply(sp,function(d){ cits=sort(d$cited_by_count,decreasing=TRUE); h=max(c(0,which(cits>=seq_along(cits)))); g=max(c(0,which(cumsum(cits)>=seq_along(cits)^2))); yrs=max(d$year,na.rm=TRUE)-min(d$year,na.rm=TRUE)+1; data.frame(author=d$display_name[1],documents=nrow(d),citations=sum(cits),h_index=h,g_index=g,m_index=h/yrs)})
  do.call(rbind,out)
}

#' Field/year normalized citations
#' @param x A `biblio_project`.
#' @param strata Character columns in `works` defining comparable strata.
#' @return Work-level normalized citation scores.
#' @export
#' @examples
#' normalized_citations(as_biblio_project(example_biblio()))
#' head(normalized_citations(as_biblio_project(example_biblio())),4)
#' mean(normalized_citations(as_biblio_project(example_biblio()))$normalized,na.rm=TRUE)
normalized_citations <- function(x, strata="year") {
  w=x$works; g=interaction(w[,strata,drop=FALSE],drop=TRUE); mu=stats::ave(w$cited_by_count,g,FUN=function(z)mean(z,na.rm=TRUE)); data.frame(work_id=w$work_id,citations=w$cited_by_count,expected=mu,normalized=ifelse(mu>0,w$cited_by_count/mu,NA_real_))
}

#' Citation velocity
#'
#' A idade usada no denominador e `pmax(1, current_year - year + 1)`, isto e,
#' conta o ano de publicacao como o primeiro ano de exposicao. A convencao
#' (`+ 1`) esta declarada aqui porque muda a velocidade das obras recentes em
#' relacao a formula `current_year - year`.
#' @param x A `biblio_project`.
#' @param current_year Reference year.
#' @return Work-level citations per year.
#' @export
#' @examples
#' citation_velocity(as_biblio_project(example_biblio()))
#' head(citation_velocity(as_biblio_project(example_biblio())),3)
#' summary(citation_velocity(as_biblio_project(example_biblio()))$velocity)
citation_velocity <- function(x,current_year=as.integer(format(Sys.Date(),"%Y"))) { w=x$works; age=pmax(1,current_year-w$year+1); data.frame(work_id=w$work_id,year=w$year,citations=w$cited_by_count,velocity=w$cited_by_count/age) }
