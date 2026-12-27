#' Optional backend status
#'
#' @return A data frame indicating installed scalable backends.
#' @export
#' @examples
#' \donttest{
#' backend_status()
#' subset(backend_status(), available)
#' backend_status()$backend
#' }
backend_status <- function() {
  pk <- c("biblionetwork","arrow","duckdb","DBI","bibliometrix","openalexR")
  base=data.frame(backend=pk,available=vapply(pk,requireNamespace,logical(1),quietly=TRUE),stringsAsFactors=FALSE)
  extra=data.frame(backend=c("biblium","llm"),
    available=c(isTRUE(tryCatch(.bi_biblium_available_no_init(),error=function(e)FALSE)),
                isTRUE(tryCatch(suppressMessages(llm_status(verbose=FALSE)),error=function(e)FALSE))),
    stringsAsFactors=FALSE)
  rbind(base,extra)
}

.bi_edges_native <- function(x,type) {
  if(type=="coauthor") {
    a=x$authorships; if(!nrow(a)) return(data.frame(from=character(),to=character(),weight=numeric()))
    # o par e ordenado de forma canonica (pmin/pmax): sem isso o mesmo par de
    # autores aparecia duas vezes, uma em cada sentido, e o grau maximo podia
    # exceder o numero de vertices menos um
    z=split(a$author_id,a$work_id); out=lapply(z,function(v){v=unique(v); if(length(v)<2)return(NULL); c=utils::combn(v,2); data.frame(from=pmin(c[1,],c[2,]),to=pmax(c[1,],c[2,]),weight=1)})
  } else if(type=="keyword") {
    a=x$keywords; z=split(a$keyword,a$work_id); out=lapply(z,function(v){v=unique(v); if(length(v)<2)return(NULL); c=utils::combn(v,2); data.frame(from=pmin(c[1,],c[2,]),to=pmax(c[1,],c[2,]),weight=1)})
  } else if(type=="citation") {
    # rede de citacao e direcionada: a ordem citante -> citado e preservada.
    # Acervo sem referencias devolve tabela vazia (antes, weight=1 com zero linhas
    # em from/to gerava "arguments imply differing number of rows: 0, 1").
    r=x$references; if(!nrow(r) || !all(c("citing_id","cited_id")%in%names(r))) return(data.frame(from=character(),to=character(),weight=numeric())); out=list(data.frame(from=r$citing_id,to=r$cited_id,weight=rep(1,nrow(r))))
  } else stop("Unsupported network type.",call.=FALSE)
  out=Filter(Negate(is.null),out); if(!length(out))return(data.frame(from=character(),to=character(),weight=numeric()))
  d=do.call(rbind,out); stats::aggregate(weight~from+to,d,sum)
}

#' Build a bibliographic network
#'
#' @param x A `biblio_project`.
#' @param type `"coauthor"`, `"keyword"`, or `"citation"`.
#' @param engine `"native"`, `"biblionetwork"`, or `"auto"`.
#' @param min_weight Minimum edge weight retained.
#' @param counting Counting scheme for biblionetwork coauthorship.
#' @return An igraph object with an `engine` attribute.
#' @export
#' @examples
#' x <- as_biblio_project(example_biblio()); bibliographic_network(x,"coauthor")
#' bibliographic_network(x,"keyword",min_weight=1)
#' if (requireNamespace("biblionetwork", quietly = TRUE)) {
#'   bibliographic_network(x, "coauthor", engine = "biblionetwork")
#' }
bibliographic_network <- function(x,type=c("coauthor","keyword","citation"),engine=c("auto","native","biblionetwork"),min_weight=1,counting=c("full_counting","fractional_counting","fractional_counting_refined")) {
  type=match.arg(type); engine=match.arg(engine); counting=match.arg(counting)
  use_bn=(engine=="biblionetwork" || (engine=="auto"&&type=="coauthor"&&requireNamespace("biblionetwork",quietly=TRUE)))
  if(use_bn && type!="coauthor") { if(engine=="biblionetwork") stop("The biblionetwork engine is currently exposed for coauthorship networks.",call.=FALSE); use_bn=FALSE }
  if(use_bn) {
    if(!requireNamespace("biblionetwork",quietly=TRUE)) stop("Install 'biblionetwork'.",call.=FALSE)
    dt=data.frame(author=x$authorships$author_id,article=x$authorships$work_id,stringsAsFactors=FALSE)
    e=as.data.frame(biblionetwork::coauth_network(dt,authors="author",articles="article",method=counting))[,c("from","to","weight"),drop=FALSE]; eng="biblionetwork"
  } else { e=.bi_edges_native(x,type); eng="native" }
  e=e[is.finite(e$weight)&e$weight>=min_weight,,drop=FALSE]
  # nos isolados preservados: todo autor/palavra/obra do corpus e vertice,
  # mesmo sem aresta (autor solo, palavra unica, obra sem referencias) ou
  # com arestas abaixo de min_weight
  verts=switch(type,
    coauthor=unique(as.character(x$authorships$author_id)),
    keyword=unique(as.character(x$keywords$keyword)),
    citation=unique(c(as.character(x$works$work_id),
                      as.character(x$references$citing_id),
                      as.character(x$references$cited_id))))
  verts=verts[!is.na(verts)&nzchar(verts)]
  verts=unique(c(verts,as.character(e$from),as.character(e$to)))
  g=if(length(verts)) igraph::graph_from_data_frame(e,directed=(type=="citation"),
        vertices=data.frame(name=verts,stringsAsFactors=FALSE))
    else igraph::make_empty_graph(n=0,directed=(type=="citation"))
  attr(g,"engine")=eng; g
}

#' Network centrality table
#' @param graph An igraph object.
#' @return A data frame of degree, strength, betweenness and PageRank.
#' @export
#' @examples
#' g <- bibliographic_network(as_biblio_project(example_biblio()),"coauthor"); network_centrality(g)
#' head(network_centrality(g),3)
#' network_centrality(bibliographic_network(as_biblio_project(example_biblio()),"keyword"))
network_centrality <- function(graph) {
  if (!igraph::vcount(graph))
    return(data.frame(node=character(),degree=numeric(),strength=numeric(),
                      betweenness=numeric(),pagerank=numeric(),stringsAsFactors=FALSE))
  w=igraph::edge_attr(graph,"weight"); if(is.null(w)) w=rep(1,igraph::ecount(graph))
  bet=igraph::betweenness(graph,weights=1/pmax(w,.Machine$double.eps),normalized=TRUE)
  bet[!is.finite(bet)]=0  # nos isolados: betweenness 0, nao NaN
  data.frame(node=igraph::vertex_attr(graph,"name"),degree=igraph::degree(graph),
             strength=igraph::strength(graph,weights=w),betweenness=bet,
             pagerank=igraph::page_rank(graph,weights=w)$vector,
             stringsAsFactors=FALSE,row.names=NULL)
}

#' Detect network communities
#'
#' `method = "leiden"` exposes [igraph::cluster_leiden()] with its
#' `objective_function` (`"modularity"`, the default, or `"CPM"`, the
#' constant Potts model) and `resolution`. CPM with a suitable resolution
#' avoids the resolution limit of classical modularity (small communities
#' merged into larger ones); its resolution is on the scale of the edge
#' weights (for unweighted graphs, values in (0, 1) are typical), whereas
#' modularity resolution 1 is the classical Louvain/Leiden default and
#' larger values give smaller communities. `objective_function` and
#' `resolution` only apply to `"leiden"`; supplying them with another
#' method warns and ignores them. Existing defaults are unchanged:
#' `network_communities(g)` is still Louvain.
#' @param graph Undirected igraph network.
#' @param method `"louvain"`, `"walktrap"`, `"label_prop"`, or `"leiden"`.
#' @param objective_function Leiden objective: `"modularity"` or `"CPM"`.
#' @param resolution Leiden resolution parameter (positive).
#' @return A data frame with node membership.
#' @export
#' @examples
#' g <- bibliographic_network(as_biblio_project(example_biblio()),"coauthor"); network_communities(g)
#' network_communities(g,"walktrap")
#' network_communities(g,"label_prop")
#' network_communities(g,"leiden")
#' network_communities(g,"leiden",objective_function="CPM",resolution=0.1)
network_communities <- function(graph,method=c("louvain","walktrap","label_prop","leiden"),
                                objective_function=c("modularity","CPM"),
                                resolution=1) {
  supplied_leiden_args=!missing(objective_function)||!missing(resolution)
  method=match.arg(method); objective_function=match.arg(objective_function)
  if(method!="leiden"&&supplied_leiden_args)
    warning("`objective_function` and `resolution` only apply to method = \"leiden\"; ignored.",call.=FALSE)
  if(method=="leiden"&&(length(resolution)!=1L||!is.finite(resolution)||resolution<=0))
    stop("`resolution` must be a single positive number.",call.=FALSE)
  if(!igraph::vcount(graph)) return(data.frame(node=character(),community=integer(),stringsAsFactors=FALSE))
  if(igraph::is_directed(graph)) graph=igraph::as_undirected(graph,mode="collapse",edge.attr.comb=list(weight="sum"))
  cl=switch(method,louvain=igraph::cluster_louvain(graph),walktrap=igraph::cluster_walktrap(graph),label_prop=igraph::cluster_label_prop(graph),
            leiden=igraph::cluster_leiden(graph,objective_function=objective_function,resolution=resolution))
  data.frame(node=names(igraph::membership(cl)),community=as.integer(igraph::membership(cl)),stringsAsFactors=FALSE)
}

#' Bootstrap/subsampling stability of node centrality
#' @param x A `biblio_project`.
#' @param type Network type.
#' @param B Number of subsamples.
#' @param fraction Fraction of works retained per subsample.
#' @param seed Random seed.
#' @param engine Engine used to rebuild each replicate: `"auto"` (default, o
#'   mesmo da rede publicada), `"native"` ou `"biblionetwork"`.
#' @param measure Medida de centralidade ranqueada: `"degree"` (default),
#'   `"strength"`, `"betweenness"` ou `"pagerank"`.
#' @return Node-wise mean and SD of the centrality ranks.
#' @export
#' @examples
#' x <- as_biblio_project(example_biblio()); network_stability(x,B=10,seed=1)
#' network_stability(x,type="keyword",B=8,fraction=.8,seed=2)
#' network_stability(x,B=6,seed=3,measure="strength")
#' head(network_stability(x,B=6,seed=3),3)
network_stability <- function(x,type=c("coauthor","keyword"),B=100,fraction=.8,seed=NULL,
                              engine=c("auto","native","biblionetwork"),
                              measure=c("degree","strength","betweenness","pagerank")) {
  type=match.arg(type); engine=match.arg(engine); measure=match.arg(measure)
  sr=.bi_rng_get(); on.exit(.bi_rng_set(sr),add=TRUE); if(!is.null(seed))set.seed(seed); ids=x$works$work_id; keepn=max(2,floor(length(ids)*fraction)); ranks=list()
  # o motor e a medida precisam ser os MESMOS da rede publicada: antes as replicas
  # eram reconstruidas com engine="native" e ranqueadas por grau, o que media a
  # estabilidade de outra rede (Spearman -0,99 contra o grau do motor nativo)
  for(b in seq_len(B)){ k=sample(ids,keepn); y=x; y$works=x$works[x$works$work_id%in%k,,drop=FALSE]; y$authorships=x$authorships[x$authorships$work_id%in%k,,drop=FALSE]; y$keywords=x$keywords[x$keywords$work_id%in%k,,drop=FALSE]; g=bibliographic_network(y,type,engine=engine); if(igraph::vcount(g)){ cen=network_centrality(g); v=cen[[measure]]; ranks[[b]]=data.frame(node=cen$node,rank=rank(-v,ties.method="average")) }}
  a=do.call(rbind,ranks); if(is.null(a))return(data.frame()); m=stats::aggregate(rank~node,a,function(z)c(mean=mean(z),sd=stats::sd(z),n=length(z))); data.frame(node=m$node,mean_rank=m$rank[,"mean"],sd_rank=m$rank[,"sd"],replicates=m$rank[,"n"],engine=engine,measure=measure,row.names=NULL)
}

#' Store a bibliometric project using Arrow or DuckDB
#' @param x A `biblio_project`.
#' @param path Directory (Arrow) or database file (DuckDB).
#' @param engine Storage engine.
#' @param overwrite Replace existing output; when `FALSE` (default), an existing `path` raises an error.
#' @return Normalized output path, invisibly.
#' @export
#' @examples
#' \donttest{
#' x <- as_biblio_project(example_biblio())
#' if (requireNamespace("arrow", quietly = TRUE)) {
#'   p <- tempfile()
#'   biblio_store(x, p, "arrow")
#'   biblio_load(p, "arrow")
#' }
#' if (requireNamespace("duckdb", quietly = TRUE) &&
#'     requireNamespace("DBI", quietly = TRUE)) {
#'   p <- tempfile(fileext = ".duckdb")
#'   biblio_store(x, p, "duckdb")
#'   biblio_load(p, "duckdb")
#' }
#' if (requireNamespace("arrow", quietly = TRUE)) {
#'   p <- tempfile()
#'   biblio_store(x, p, "arrow", overwrite = TRUE)
#' }
#' }
biblio_store <- function(x,path,engine=c("arrow","duckdb"),overwrite=FALSE) {
  engine=match.arg(engine); if(!overwrite&&(dir.exists(path)||file.exists(path))) stop("path exists; use overwrite=TRUE",call.=FALSE); tabs=c("works","authors","authorships","keywords","references","provenance")
  if(engine=="arrow") {
    if(!requireNamespace("arrow",quietly=TRUE)) stop("Install 'arrow'.",call.=FALSE); if(dir.exists(path)&&overwrite)unlink(path,recursive=TRUE); dir.create(path,recursive=TRUE,showWarnings=FALSE)
    for(n in tabs) arrow::write_parquet(x[[n]],file.path(path,paste0(n,".parquet")))
  } else {
    if(!requireNamespace("duckdb",quietly=TRUE)||!requireNamespace("DBI",quietly=TRUE)) stop("Install 'duckdb' and 'DBI'.",call.=FALSE); if(file.exists(path)&&overwrite)unlink(path)
    con=DBI::dbConnect(duckdb::duckdb(),dbdir=path); on.exit(DBI::dbDisconnect(con,shutdown=TRUE),add=TRUE); for(n in tabs)DBI::dbWriteTable(con,n,x[[n]],overwrite=TRUE)
  }
  invisible(normalizePath(path,winslash="/",mustWork=FALSE))
}

#' Load a stored bibliometric project
#' @param path Directory or DuckDB file.
#' @param engine Storage engine.
#' @return A `biblio_project`.
#' @export
#' @examples
#' \donttest{
#' x <- as_biblio_project(example_biblio())
#' if(requireNamespace("arrow",quietly=TRUE)){p<-tempfile();biblio_store(x,p);biblio_load(p)}
#' if (requireNamespace("duckdb", quietly = TRUE) &&
#'     requireNamespace("DBI", quietly = TRUE)) {
#'   p <- tempfile(fileext = ".duckdb")
#'   biblio_store(x, p, "duckdb")
#'   biblio_load(p, "duckdb")
#' }
#' if (requireNamespace("arrow", quietly = TRUE)) {
#'   p <- tempfile()
#'   biblio_store(x, p)
#'   nrow(biblio_load(p)$works)
#' }
#' }
biblio_load <- function(path,engine=c("arrow","duckdb")) {
  engine=match.arg(engine); tabs=c("works","authors","authorships","keywords","references","provenance"); z=list()
  if(engine=="arrow") { if(!requireNamespace("arrow",quietly=TRUE))stop("Install 'arrow'.",call.=FALSE); for(n in tabs)z[[n]]=as.data.frame(arrow::read_parquet(file.path(path,paste0(n,".parquet")))) }
  else { if(!requireNamespace("duckdb",quietly=TRUE)||!requireNamespace("DBI",quietly=TRUE))stop("Install 'duckdb' and 'DBI'.",call.=FALSE); con=DBI::dbConnect(duckdb::duckdb(),dbdir=path,read_only=TRUE); on.exit(DBI::dbDisconnect(con,shutdown=TRUE),add=TRUE); for(n in tabs)z[[n]]=DBI::dbReadTable(con,n) }
  structure(z,class="biblio_project")
}

#' Query a DuckDB bibliometric store
#' @param path DuckDB database file.
#' @param sql SQL query.
#' @return A data frame.
#' @export
#' @examples
#' \donttest{
#' if (requireNamespace("duckdb", quietly = TRUE) &&
#'     requireNamespace("DBI", quietly = TRUE)) {
#'   x <- as_biblio_project(example_biblio())
#'   p <- tempfile(fileext = ".duckdb")
#'   biblio_store(x, p, "duckdb")
#'   biblio_query(p, "SELECT year, COUNT(*) AS n FROM works GROUP BY year")
#' }
#' if (requireNamespace("duckdb", quietly = TRUE) &&
#'     requireNamespace("DBI", quietly = TRUE)) {
#'   x <- as_biblio_project(example_biblio())
#'   p <- tempfile(fileext = ".duckdb")
#'   biblio_store(x, p, "duckdb")
#'   biblio_query(p, "SELECT * FROM works LIMIT 2")
#' }
#' if (requireNamespace("duckdb", quietly = TRUE) &&
#'     requireNamespace("DBI", quietly = TRUE)) {
#'   x <- as_biblio_project(example_biblio())
#'   p <- tempfile(fileext = ".duckdb")
#'   biblio_store(x, p, "duckdb")
#'   nrow(biblio_query(p, "SELECT * FROM keywords"))
#' }
#' }
biblio_query <- function(path,sql) {
  if(!requireNamespace("duckdb",quietly=TRUE)||!requireNamespace("DBI",quietly=TRUE))stop("Install 'duckdb' and 'DBI'.",call.=FALSE)
  # `path` precisa ser o arquivo DuckDB gravado por biblio_store(engine="duckdb").
  # Um diretorio Arrow entregue aqui vazava um erro de baixo nivel do DuckDB
  # ({"exception_type":"IO", ... "Acesso negado"}); a mensagem abaixo orienta.
  if (dir.exists(path))
    stop("`path` is a directory (Arrow storage?). biblio_query() reads a DuckDB file; ",
         "use biblio_load(path, \"arrow\") or biblio_store(x, <file>, \"duckdb\").", call.=FALSE)
  if (!file.exists(path))
    stop("`path` does not exist: ", path, call.=FALSE)
  con=DBI::dbConnect(duckdb::duckdb(),dbdir=path,read_only=TRUE); on.exit(DBI::dbDisconnect(con,shutdown=TRUE),add=TRUE); DBI::dbGetQuery(con,sql)
}
