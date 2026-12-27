## Fase E (itens 55-63): modulo boot, verdade plantada.

test_that("biblio_boot BCa recovers a known mean and is reproducible", {
  set.seed(11); y <- rnorm(120, mean = 10, sd = 2)
  b1 <- biblio_boot(function(i) c(m = mean(y[i])), 120, B = 999, seed = 42)
  b2 <- biblio_boot(function(i) c(m = mean(y[i])), 120, B = 999, seed = 42)
  expect_s3_class(b1, "biblio_boot")
  expect_equal(b1$estimates$estimate, mean(y))
  expect_identical(b1$replicates, b2$replicates)
  expect_lt(b1$estimates$ci95_lo, 10)
  expect_gt(b1$estimates$ci95_hi, 10)
  expect_equal(b1$estimates$interval_method, "BCa")
  ## SE empirico perto do teorico sd/sqrt(n)
  expect_equal(b1$estimates$se, sd(y) / sqrt(120), tolerance = 0.25)
})

test_that("seed does not disturb the user RNG state", {
  set.seed(123); before <- .Random.seed
  invisible(biblio_boot(function(i) c(m = mean(i)), 30, B = 99, seed = 1))
  expect_identical(.Random.seed, before)
})

test_that("engines stratified/cluster/delete-d run and label intervals", {
  set.seed(3); y <- rpois(60, 8); st <- rep(1:3, each = 20)
  bs <- biblio_boot(function(i) c(m = mean(y[i])), 60, B = 199,
                    engine = "stratified", strata = st, seed = 1)
  expect_equal(bs$estimates$interval_method, "percentile")
  bc <- biblio_boot(function(i) c(m = mean(y[i])), 60, B = 199,
                    engine = "cluster", cluster = st, seed = 1)
  expect_true(is.finite(bc$estimates$se))
  bd <- biblio_boot(function(i) c(m = mean(y[i])), 60, B = 199,
                    engine = "jackknife_delete_d", fraction = 0.9, seed = 1)
  expect_match(bd$estimates$interval_method, "stability")
  expect_error(biblio_boot(function(i) c(m = 1), 60, B = 10), "B")
  expect_error(biblio_boot(function(i) c(m = 1), 60, B = 99,
                           engine = "stratified"), "strata")
})

test_that("impact/percentile wrappers recompute strata and ties", {
  x <- as_biblio_project(example_biblio())
  bi <- biblio_boot_impact(x, B = 199, seed = 1)
  expect_true(all(c("mncs", "geomean_norm") %in% bi$estimates$term))
  expect_equal(bi$estimates$estimate[bi$estimates$term == "mncs"],
               leiden_indicators(x)$summary$mncs, tolerance = 1e-8)
  bp <- biblio_boot_percentiles(x, B = 199, seed = 1)
  expect_true(all(c("pp_top_10", "pp_top_1") %in% bp$estimates$term))
  ## PP medio do corpus = p por construcao (credito fracionario)
  expect_equal(bp$estimates$estimate[bp$estimates$term == "pp_top_10"],
               0.10, tolerance = 1e-8)
  x$works$oa <- as.integer(x$works$year >= 2021)
  bo <- biblio_boot_percentiles(x, oa_column = "oa", B = 199, seed = 1)
  expect_equal(bo$estimates$estimate[bo$estimates$term == "oa_rate"],
               mean(x$works$oa))
})

test_that("author h/g/e subsampling with planted citations", {
  d <- data.frame(
    title = paste0("t", 1:12), year = 2015:2026,
    doi = paste0("10.0/", 1:12), authors = "Silva A",
    keywords = "k", citations = c(50, 40, 30, 20, 10, 5, 4, 3, 2, 1, 0, 0),
    source = "J", stringsAsFactors = FALSE)
  x <- as_biblio_project(d)
  expect_warning(b <- biblio_boot_author(x, B = 199, seed = 1), "ORCID")
  e <- b$estimates
  expect_equal(e$estimate[grepl("h_index", e$term)], 5)
  expect_equal(e$estimate[grepl("g_index", e$term)], 12)
  ## subsample h/g cannot exceed the full-sample index: the stability
  ## interval sits at or below the estimate (declared downward bias)
  hg <- e[grepl("h_index|g_index", e$term), ]
  expect_true(all(hg$ci95_hi <= hg$estimate + 1e-9))
  expect_true(all(e$ci95_lo <= e$ci95_hi))
})

test_that("disruption bootstrap keeps sensitivity separate", {
  e <- data.frame(citing_id = c("a", "b", "b", "c", "d", "e", "f"),
                  cited_id = c("f", "f", "r1", "r1", "f", "r1", "r1"))
  b <- biblio_boot_disruption(focal_ids = "f", citation_edges = e,
                              B = 199, seed = 1)
  expect_true("f::DI1" %in% b$estimates$term)
  expect_true(!is.null(b$reference_sensitivity))
  expect_equal(b$estimates$estimate[b$estimates$term == "f::DI1"],
               disruption_suite("f", citation_edges = e)$DI1)
})

test_that("diversity multinomial bootstrap and rare categories", {
  b <- biblio_boot_diversity(c(a = 40, b = 35, c = 25, d = 2),
                             B = 499, seed = 1)
  expect_true("all::rao_stirling" %in% b$estimates$term)
  expect_true("d" %in% b$rare_categories$category)
  est <- b$estimates$estimate[b$estimates$term == "all::shannon"]
  p <- c(40, 35, 25, 2) / 102
  expect_equal(est, -sum(p * log(p)), tolerance = 1e-8)
})

test_that("network stability returns spearman and ARI terms", {
  x <- as_biblio_project(example_biblio())
  b <- biblio_network_stability(x, fractions = c(0.7, 0.9), B = 19,
                                seed = 1)
  expect_true(all(c("0.7::spearman_rank", "0.9::community_ari") %in%
                    b$estimates$term))
  expect_true(all(b$replicates >= -1 & b$replicates <= 1, na.rm = TRUE))
})

test_that("permutation tests detect planted group difference", {
  set.seed(5)
  d <- data.frame(title = paste0("t", 1:60), year = 2020,
                  doi = paste0("10.0/", 1:60), authors = "Silva A",
                  keywords = rep(c("alpha", "beta"), each = 30),
                  citations = c(rpois(30, 30), rpois(30, 5)),
                  source = "J", stringsAsFactors = FALSE)
  x <- as_biblio_project(d)
  g <- rep(c("hi", "lo"), each = 30)
  p1 <- biblio_perm_groups(x, g, value = "cited_by_count", R = 999,
                           seed = 1)
  expect_lt(p1$p_value[1], 0.01)
  expect_true("p_holm" %in% names(p1))
  p2 <- biblio_perm_groups(x, g, entity = "keyword", R = 999, seed = 1)
  expect_lt(p2$p_value[1], 0.01)
  ## sem diferenca: p nao deve ser extremo
  set.seed(6); d$citations <- rpois(60, 10)
  p3 <- biblio_perm_groups(as_biblio_project(d), g,
                           value = "cited_by_count", R = 999, seed = 1)
  expect_gt(p3$p_value[1], 0.01)
})

test_that("print/summary/plot methods work", {
  b <- biblio_boot(function(i) c(m = mean(i)), 40, B = 99, seed = 1)
  expect_output(print(b), "biblio_boot")
  expect_output(summary(b), "biblio_boot")
  pdf(NULL); expect_invisible(plot(b)); dev.off()
})
