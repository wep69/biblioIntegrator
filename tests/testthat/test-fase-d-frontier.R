# Fase D (itens 44, 46-54): cientometria de fronteira nativa.
# Verdade plantada por funcao; tudo offline e deterministico.

.bi_frontier_corpus <- function(citations, year = 2020L, authors = NULL,
                                sources = NULL) {
  n <- length(citations)
  d <- data.frame(
    title = paste("Work", seq_len(n)), year = rep(year, length.out = n),
    doi = paste0("10.1000/frontier.", seq_len(n)),
    authors = if (is.null(authors)) rep("Solo A", n) else authors,
    keywords = rep("alpha; beta", n), citations = citations,
    source = if (is.null(sources)) rep("Journal", n) else sources,
    stringsAsFactors = FALSE)
  as_biblio_project(d)
}

test_that("reconcile_pids funde ORCID duplicado e sinaliza sem PID (46)", {
  x <- .bi_frontier_corpus(c(10, 20, 30),
                           authors = c("Silva A", "Silva, A.", "Costa C"))
  ids <- x$authors$author_id[match(c("Silva A", "Silva, A."),
                                   x$authors$display_name)]
  r <- reconcile_pids(x, author_pids = data.frame(
    author_id = ids, orcid = "https://orcid.org/0000-0002-1825-0097"))
  expect_equal(nrow(r$authors), 2L)
  merged <- r$authors[r$authors$has_pid, ]
  expect_equal(merged$n_merged, 2L)
  expect_equal(merged$orcid, "0000-0002-1825-0097")
  expect_false(r$authors$has_pid[r$authors$display_name == "Costa C"])
  # authorships remapeadas: as duas obras de Silva apontam ao canonico
  expect_equal(sum(r$project$authorships$author_id == merged$author_id), 2L)
  s <- stats::setNames(r$summary$value, r$summary$metric)
  expect_equal(s[["authors_merged_away"]], 1)
  expect_equal(s[["authors_without_orcid"]], 1)
  # ORCID malformado nao funde e avisa
  expect_warning(
    reconcile_pids(x, author_pids = data.frame(
      author_id = ids, orcid = "not-an-orcid")),
    "malformed")
})

test_that("reconcile_pids consolida afiliacoes por ROR (46)", {
  x <- .bi_frontier_corpus(c(1, 2))
  x$works$affiliations <- c("Univ A", "University A")
  r <- reconcile_pids(x, affiliation_pids = data.frame(
    affiliation = c("Univ A", "University A"),
    ror = "https://ror.org/012345678", ror_name = "University A"))
  expect_equal(nrow(r$affiliations), 1L)
  expect_true(r$affiliations$has_pid)
  expect_equal(r$affiliations$n_variants, 2L)
  expect_equal(r$affiliations$n_works, 2L)
  expect_true(all(r$project$works$ror_ids == "012345678"))
  s <- stats::setNames(r$summary$value, r$summary$metric)
  expect_equal(s[["affiliations_without_ror"]], 0)
})

test_that("leiden_indicators: MNCS conhecido e PP com empates soma p*N (47)", {
  # estrato unico, N=10, media=10: MNCS = citacoes/10
  x <- .bi_frontier_corpus(c(100, rep(0, 9)))
  r <- leiden_indicators(x, strata = NULL, percentiles = 0.10)
  expect_equal(r$works$mncs[1], 10)
  expect_equal(sum(r$works$pp_top_10), 1)  # p*N = 1
  expect_equal(r$works$pp_top_10[1], 1)
  # empate total: todos repartem, soma continua p*N
  x2 <- .bi_frontier_corpus(rep(5, 10))
  r2 <- leiden_indicators(x2, strata = NULL,
                          percentiles = c(0.01, 0.10, 0.20))
  expect_equal(sum(r2$works$pp_top_1), 0.1)
  expect_equal(sum(r2$works$pp_top_10), 1)
  expect_equal(sum(r2$works$pp_top_20), 2)
  expect_true(all(r2$works$pp_top_10 == 0.1))
  # empate parcial na fronteira: citacoes 10,10,10,0,... corte 10% de 10 = 1
  # repartido entre os tres empatados no topo
  x3 <- .bi_frontier_corpus(c(10, 10, 10, rep(0, 7)))
  r3 <- leiden_indicators(x3, strata = NULL, percentiles = 0.10)
  expect_equal(r3$works$pp_top_10[1:3], rep(1 / 3, 3))
  expect_equal(sum(r3$works$pp_top_10), 1)
})

test_that("leiden_indicators: fracionario 1/k e autocitacao no corpus (47)", {
  x <- .bi_frontier_corpus(c(40, 10),
                           authors = c("A One; B Two", "A One"))
  g <- leiden_indicators(x, by = "author", fractional = "author",
                         strata = NULL)$groups
  a <- g[g$label == "A One", ]
  expect_equal(a$weight, 1.5)            # 1/2 + 1
  expect_equal(a$citations, 0.5 * 40 + 10)
  # autocitacao identificavel: obra 2 cita obra 1, mesmo autor
  x$references <- data.frame(citing_id = x$works$work_id[2],
                             cited_id = x$works$work_id[1])
  r <- leiden_indicators(x, strata = NULL, exclude_self_citations = TRUE)
  expect_equal(r$works$self_citations_identified, c(1L, 0L))
  expect_equal(r$works$citations_used, c(39, 10))
  expect_error(leiden_indicators(x, fractional = "country"), "country")
})

test_that("disruption_suite: Ni/Nj/Nk plantados, DI5, DInoR, dual (48)", {
  # focal f com referencias r1..r6
  # i1,i2 citam so f (Ni=2); j1 cita f + 1 ref; j2 cita f + 6 refs (Nj=2)
  # k1 cita 1 ref; k2 cita 6 refs, sem f (Nk=2)
  edges <- rbind(
    data.frame(citing_id = "f", cited_id = paste0("r", 1:6)),
    data.frame(citing_id = c("i1", "i2", "j1", "j2"), cited_id = "f"),
    data.frame(citing_id = "j1", cited_id = "r1"),
    data.frame(citing_id = "j2", cited_id = paste0("r", 1:6)),
    data.frame(citing_id = "k1", cited_id = "r1"),
    data.frame(citing_id = "k2", cited_id = paste0("r", 1:6)))
  r <- disruption_suite("f", citation_edges = edges)
  expect_equal(c(r$N_i, r$N_j, r$N_k), c(2L, 2L, 2L))
  expect_equal(r$DI1, 0)
  expect_equal(r$DInoR, 0)
  expect_equal(r$DI_star, 1 / 3)
  expect_equal(r$DI_hash, 1 / 3)
  expect_equal(r$DI1, r$DI_star - r$DI_hash)
  expect_true(r$dual)                       # ambos >= 0.25
  expect_equal(r$classification, "dual")
  # DI5: limiar 5 acoplamentos -> Ni5=3 (i1,i2,j1), Nj5=1 (j2), Nk5=1 (k2)
  expect_equal(c(r$N_i5, r$N_j5, r$N_k5), c(3L, 1L, 1L))
  expect_equal(r$DI5, (3 - 1) / 5)
  # sem citantes: NA, nunca 0/1 espurio
  expect_warning(r0 <- disruption_suite("zzz", citation_edges = edges),
                 "NA")
  expect_true(is.na(r0$DI1))
  # projeto: mesma conta via x$references
  x <- .bi_frontier_corpus(rep(1, 3))
  x$references <- data.frame(citing_id = x$works$work_id[2:3],
                             cited_id = x$works$work_id[1])
  x$references <- rbind(x$references, data.frame(
    citing_id = x$works$work_id[1], cited_id = "external-ref"))
  rp <- disruption_suite(x, focal_ids = x$works$work_id[1])
  expect_equal(rp$DI1, 1)                   # Ni=2, Nj=Nk=0
  expect_equal(rp$classification, "disruptive")
})

test_that("disruption_audit: resolvidas, janela, tipos, alertas (49)", {
  x <- .bi_frontier_corpus(rep(1, 4), year = c(2010, 2015, 2020, 2025))
  ids <- x$works$work_id
  x$references <- data.frame(
    citing_id = c(ids[3], ids[4], ids[4]),
    cited_id = c(ids[1], ids[2], "unresolved-ref"))
  a <- disruption_audit(x, min_window = 5, current_year = 2026)
  expect_equal(a$summary$n_reference_edges, 3L)
  expect_equal(a$summary$share_resolved, 2 / 3)
  # idades resolvidas: 2020-2010=10, 2025-2015=10
  expect_equal(a$summary$median_reference_age, 10)
  expect_equal(a$summary$share_window_ok, 0.75)  # 2025 tem janela 1
  expect_true(any(grepl("document-type", a$alerts)))
  expect_true(any(grepl("window", a$alerts)))
  expect_null(a$document_types)
  x$works$document_type <- c("article", "article", "review", "article")
  a2 <- disruption_audit(x, current_year = 2026)
  expect_equal(a2$document_types$n[a2$document_types$document_type == "review"], 1L)
  # corpus sem referencias: alerta explicito
  a3 <- disruption_audit(.bi_frontier_corpus(1:3), current_year = 2026)
  expect_true(any(grepl("No reference edges", a3$alerts)))
})

test_that("interdisciplinarity_div: disparidade conhecida (50)", {
  # uniforme declarado: Delta = Simpson = 1 - 3*(1/3)^2 = 2/3; D = 3
  r <- interdisciplinarity_div(c(a = 10, b = 10, c = 10),
                               total_categories = 10)
  expect_equal(r$rao_stirling, 2 / 3)
  expect_equal(r$true_diversity, 3)
  expect_equal(r$variety, 0.3)
  expect_equal(r$balance, 1)               # contagens iguais: Gini 0
  expect_equal(r$mean_disparity, 1)
  expect_equal(r$DIV, 0.3)
  expect_equal(r$DIV_star, 3)              # N * DIV
  # disparidade plantada: d_ab=0, d_ac=d_bc=1, p iguais
  d <- matrix(c(0, 0, 1, 0, 0, 1, 1, 1, 0), 3,
              dimnames = list(c("a", "b", "c"), c("a", "b", "c")))
  r2 <- interdisciplinarity_div(c(a = 5, b = 5, c = 5), disparity = d)
  # Delta = 2*(1/9)*0 + 2*(1/9)*1 + 2*(1/9)*1 = 4/9
  expect_equal(r2$rao_stirling, 4 / 9)
  expect_equal(r2$true_diversity, 1 / (1 - 4 / 9))
  expect_equal(r2$mean_disparity, 2 / 3)   # (0+1+1)/3 pares
  # desequilibrio: Gini de c(30,0->fora,10)... usados c(30,10): G=0.25
  r3 <- interdisciplinarity_div(c(a = 30, b = 10))
  expect_equal(r3$gini, 0.25)
  expect_equal(r3$balance, 0.75)
  # projeto por ano
  rp <- interdisciplinarity_div(as_biblio_project(example_biblio()),
                                by = "year")
  expect_true(all(rp$rao_stirling >= 0 & rp$rao_stirling < 1))
})

test_that("sleeping_beauties: B alto dormente, baixo imediata (51)", {
  h <- data.frame(
    id = rep(c("dormant", "immediate"), each = 12),
    year = rep(2000:2011, 2),
    citations = c(rep(0, 9), 5, 40, 35,
                  40, 30, 20, 10, 5, 3, 2, 1, 1, 0, 0, 0))
  r <- sleeping_beauties(h)
  dorm <- r[r$id == "dormant", ]; imm <- r[r$id == "immediate", ]
  expect_gt(dorm$beauty_B, 50)
  expect_equal(imm$beauty_B, 0)            # pico em t=0
  expect_equal(dorm$peak_year, 2010L)
  expect_equal(dorm$prince_year, 2010L)    # maior salto: 5 -> 40
  expect_equal(dorm$prince_jump, 35)
  expect_true(dorm$awakening_year >= 2008 && dorm$awakening_year <= 2010)
  expect_equal(dorm$profile, "Delayed Rise No Decline")
  expect_equal(imm$profile, "Early Rise Rapid Decline")
  # matriz anos x obras devolve o mesmo B
  m <- matrix(h$citations, nrow = 12,
              dimnames = list(2000:2011, c("dormant", "immediate")))
  expect_equal(sleeping_beauties(m)$beauty_B, r$beauty_B)
  # linear: B = 0 (propriedade de Ke et al.)
  lin <- data.frame(id = "lin", year = 2000:2010, citations = 0:10)
  expect_equal(sleeping_beauties(lin)$beauty_B, 0)
})

test_that("thematic_strategic_map: quadrante plantado de Callon (52)", {
  # cluster A: a1-a2 sempre juntos (densidade alta), sem ligacao externa
  # cluster B: b1-b2 juntos e ligados a C; cluster C: c1 sozinho ligado a B
  d <- data.frame(
    title = paste("W", 1:8), year = 2020, doi = paste0("10.1/", 1:8),
    authors = "Solo A",
    keywords = c("a1; a2", "a1; a2", "a1; a2", "a1; a2",
                 "b1; b2; c1", "b1; b2; c1", "b1; c1", "b2; c1"),
    citations = 1, source = "J", stringsAsFactors = FALSE)
  x <- as_biblio_project(d)
  cl <- c(a1 = "A", a2 = "A", b1 = "B", b2 = "B", c1 = "C")
  r <- thematic_strategic_map(x, clusters = cl)
  A <- r[r$cluster == "A", ]; B <- r[r$cluster == "B", ]
  Cc <- r[r$cluster == "C", ]
  # e_a1a2 = 4^2/(4*4) = 1 -> densidade = 100*1/2 = 50; centralidade 0
  expect_equal(A$density, 50)
  expect_equal(A$centrality, 0)
  expect_equal(A$quadrant, "niche")        # baixa centralidade, alta densidade
  expect_gt(B$centrality, A$centrality)
  expect_equal(Cc$density, 0)              # cluster unitario: sem pares
  expect_true(all(r$quadrant %in% c("motor", "basic", "niche",
                                    "emerging_or_declining")))
  # default louvain roda e cobre as palavras
  r2 <- thematic_strategic_map(as_biblio_project(example_biblio()))
  expect_true(nrow(r2) >= 1 && all(r2$centrality >= 0))
})

test_that("biblio_checklist: status com evidencia, nao-transcricao (53)", {
  r <- biblio_checklist(as_biblio_project(example_biblio()))
  expect_true(all(r$status %in% c("pass", "warn", "fail", "not_assessable")))
  expect_true(any(r$status == "not_assessable"))
  expect_equal(r$status[r$item_id == "G01"], "pass")   # 12 obras
  expect_equal(r$status[r$item_id == "G16"], "fail")   # sem referencias
  expect_true(all(nzchar(r$evidence)))
  expect_equal(sum(attr(r, "summary")), nrow(r))
})

test_that("biblio_methods_text: rascunho nativo en/pt com contagens (54)", {
  x <- as_biblio_project(example_biblio())
  en <- biblio_methods_text(x)
  expect_s3_class(en, "biblio_methods_text")
  expect_equal(en$engine, "native")
  expect_match(en$text, "12 works")
  expect_match(en$text, "biblioIntegrator")
  expect_match(en$text, "\\[database", fixed = FALSE)  # placeholder, nao inventa
  pt <- biblio_methods_text(x, language = "pt")
  expect_match(pt$text, "12 trabalhos")
  expect_output(print(en), "12 works")
})

test_that("network_communities: leiden modularity/CPM, default intacto (44)", {
  g <- bibliographic_network(as_biblio_project(example_biblio()),
                             "coauthor", engine = "native")
  base <- network_communities(g)
  expect_equal(base, network_communities(g, "louvain"))
  lei <- network_communities(g, "leiden")
  expect_equal(sort(lei$node), sort(base$node))
  cpm <- network_communities(g, "leiden", objective_function = "CPM",
                             resolution = 0.1)
  expect_equal(nrow(cpm), igraph::vcount(g))
  expect_true(all(cpm$community >= 1))
  expect_warning(network_communities(g, "louvain", resolution = 2),
                 "leiden")
  expect_error(network_communities(g, "leiden", resolution = -1),
               "resolution")
})
