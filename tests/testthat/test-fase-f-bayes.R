## Fase F (itens 64-66, 68-70): bayesiano nivel 1, verdade plantada.

test_that("beta-binomial shrinkage recovers planted proportions", {
  set.seed(7)
  truth <- c(A = 0.30, B = 0.10, C = 0.18)
  d <- data.frame(
    journal = rep(names(truth), each = 400),
    top10 = rbinom(1200, 1, rep(truth, each = 400)))
  d <- rbind(d, data.frame(journal = "small",
                           top10 = c(1, 1, 0, 1, 0)))
  fit <- biblio_bayes_shrinkage(d, "journal", "beta_binomial",
                                value = "top10", seed = 42)
  expect_s3_class(fit, "biblio_bayes")
  expect_equal(fit$config$level, 1L)
  expect_match(fit$method, "no MCMC/Stan/brms")
  e <- fit$estimates
  for (g in names(truth)) {
    row <- e[e$group == g, ]
    expect_lt(row$hdi95_lo, truth[[g]])
    expect_gt(row$hdi95_hi, truth[[g]])
    expect_equal(row$posterior_median, truth[[g]], tolerance = 0.25)
  }
  ## grupo pequeno e encolhido em direcao ao conjunto (raw = 0.6)
  small <- e[e$group == "small", ]
  expect_equal(small$raw, 0.6)
  expect_lt(small$posterior_median, small$raw)
  expect_lt(small$weight_on_raw, e$weight_on_raw[e$group == "A"])
  ## reprodutibilidade com semente
  fit2 <- biblio_bayes_shrinkage(d, "journal", "beta_binomial",
                                 value = "top10", seed = 42)
  expect_identical(fit$draws, fit2$draws)
})

test_that("gamma-Poisson and normal-normal recover planted rates/means", {
  set.seed(11)
  d <- data.frame(
    country = rep(c("BR", "US", "ES"), each = 300),
    citations = c(rpois(300, 25), rpois(300, 6), rpois(300, 12)))
  fg <- biblio_bayes_shrinkage(d, "country", "gamma_poisson",
                               value = "citations", seed = 1)
  e <- fg$estimates
  expect_lt(e$hdi95_lo[e$group == "BR"], 25)
  expect_gt(e$hdi95_hi[e$group == "BR"], 25)
  expect_equal(e$posterior_median[e$group == "US"], 6, tolerance = 0.15)
  fn <- biblio_bayes_shrinkage(d, "country", "normal_normal",
                               value = "citations",
                               transform = "log1p", seed = 1)
  expect_equal(fn$config$scale, "log1p(value)")
  en <- fn$estimates
  ## mediana posterior na escala log perto de log1p da taxa plantada
  expect_equal(en$posterior_median[en$group == "BR"], log1p(25),
               tolerance = 0.1)
  expect_true(all(en$hdi95_lo < en$posterior_median &
                  en$posterior_median < en$hdi95_hi))
})

test_that("fixed priors are explicit and validated; rope_pct is 0-1", {
  d <- data.frame(g = rep(c("A", "B"), each = 100),
                  y = c(rep(1, 30), rep(0, 70), rep(1, 10), rep(0, 90)))
  fit <- biblio_bayes_shrinkage(d, "g", "beta_binomial", value = "y",
                                hyper = "fixed", seed = 3,
                                rope = c(0.25, 0.35))
  expect_equal(unname(fit$priors), c(1, 1))
  expect_true(all(fit$estimates$rope_pct >= 0 &
                  fit$estimates$rope_pct <= 1))
  expect_gt(fit$estimates$rope_pct[fit$estimates$group == "A"],
            fit$estimates$rope_pct[fit$estimates$group == "B"])
  expect_error(biblio_bayes_shrinkage(d, "g", "beta_binomial",
                                      value = "y",
                                      prior = c(x = 1, y = 1)),
               "prior")
  expect_error(biblio_bayes_shrinkage(d, "g", "beta_binomial",
                                      value = "y",
                                      prior = c(a = -1, b = 1)),
               "prior")
  d2 <- data.frame(g = "A", y = c(0, 2, 1))
  expect_error(biblio_bayes_shrinkage(d2, "g", "beta_binomial",
                                      value = "y"), "0/1")
  expect_error(biblio_bayes_shrinkage(d, "g", "gamma_poisson",
                                      value = "y",
                                      transform = "log1p"), "log1p")
})

test_that("seed preserves the user RNG state", {
  d <- data.frame(g = rep(c("A", "B", "C"), each = 50),
                  y = rbinom(150, 1, 0.3))
  set.seed(123); before <- .Random.seed
  invisible(biblio_bayes_shrinkage(d, "g", "beta_binomial", value = "y",
                                   seed = 1))
  expect_identical(.Random.seed, before)
  invisible(biblio_bayes_changepoint(rep(10, 20), seed = 1))
  expect_identical(.Random.seed, before)
})

test_that("prior sensitivity moves small groups in the expected direction", {
  set.seed(5)
  d <- data.frame(journal = rep(c("A", "B", "small"), c(200, 200, 5)),
                  top10 = c(rbinom(200, 1, 0.3), rbinom(200, 1, 0.1),
                            c(1, 1, 0, 1, 0)))
  s <- biblio_bayes_sensitivity(d, "journal", "beta_binomial",
                                value = "top10", seed = 42)
  expect_s3_class(s, "biblio_bayes_sensitivity")
  expect_true(all(c("empirical_bayes", "weak_fixed", "strong_fixed") %in%
                  s$scenario))
  med <- function(sc, g)
    s$posterior_median[s$scenario == sc & s$group == g]
  ## prior forte Beta(10,10) puxa o grupo pequeno (raw 0.6) para 0.5,
  ## mais que o prior fraco Beta(1,1); EB puxa para o conjunto (~0.2)
  expect_lt(med("strong_fixed", "small"), med("weak_fixed", "small"))
  expect_lt(med("empirical_bayes", "small"), med("strong_fixed", "small"))
  expect_true(all(is.finite(s$hdi_width) & s$hdi_width > 0))
})

test_that("changepoint grid recovers a planted change and prior direction", {
  counts <- c(rep(10, 10), rep(30, 10))
  fit <- biblio_bayes_changepoint(counts, years = 2006:2025, seed = 42)
  expect_s3_class(fit, "biblio_bayes")
  expect_lt(fit$p_no_change, 0.01)
  cp <- fit$changepoint
  best <- cp[which.max(cp$probability), ]
  expect_equal(best$position, 11L)
  expect_equal(best$year, 2016)
  e <- fit$estimates
  ratio <- e[e$term == "rate_ratio", ]
  expect_lt(ratio$hdi95_lo, 3)
  expect_gt(ratio$hdi95_hi, 3)
  ## sem mudanca plantada: P(no change) alta
  flat <- biblio_bayes_changepoint(rep(15, 20), seed = 42)
  expect_gt(flat$p_no_change, 0.5)
  ## sensibilidade: prior_no_change maior => P(no change) maior
  weak <- c(rep(10, 10), rep(14, 10))
  p_low <- biblio_bayes_changepoint(weak, prior_no_change = 0.1,
                                    seed = 1)$p_no_change
  p_high <- biblio_bayes_changepoint(weak, prior_no_change = 0.9,
                                     seed = 1)$p_no_change
  expect_gt(p_high, p_low)
  expect_error(biblio_bayes_changepoint(1:5), "min_segment")
  expect_error(biblio_bayes_changepoint(rep(10, 20),
                                        prior_no_change = 1),
               "prior_no_change")
})

test_that("compare and decide are coherent on planted draws", {
  set.seed(2)
  d <- data.frame(journal = rep(c("A", "B"), each = 400),
                  top10 = c(rbinom(400, 1, 0.35), rbinom(400, 1, 0.10)))
  fit <- biblio_bayes_shrinkage(d, "journal", "beta_binomial",
                                value = "top10", seed = 42)
  cmp <- biblio_bayes_compare(fit, rope = c(-0.05, 0.05))
  expect_s3_class(cmp, "biblio_bayes_compare")
  expect_gt(cmp$prob_a_gt_b, 0.99)
  expect_gt(cmp$median_diff, 0.15)
  expect_true(cmp$rope_pct >= 0 && cmp$rope_pct <= 1)
  expect_lt(cmp$rope_pct, 0.025)

  set.seed(1)
  dec <- biblio_bayes_decide(rnorm(4000, mean = 0.6, sd = 0.2),
                             rope = c(-0.1, 0.1),
                             prior = c(mean = 0, sd = 1))
  expect_gt(dec$pd, 0.99)
  expect_equal(dec$direction, "positive")
  expect_lt(dec$rope_pct, 0.025)
  expect_equal(dec$hdi_decision, "reject_null")
  expect_equal(dec$rope_decision, "reject_null")
  expect_true(is.finite(dec$bf10) && dec$bf10 > 3)
  expect_true(dec$hdi_lo <= dec$median && dec$median <= dec$hdi_hi)
  expect_true(dec$eti_lo <= dec$median && dec$median <= dec$eti_hi)

  set.seed(1)
  dec0 <- biblio_bayes_decide(rnorm(4000, mean = 0.01, sd = 0.03),
                              rope = c(-0.1, 0.1))
  expect_gt(dec0$rope_pct, 0.975)
  expect_equal(dec0$hdi_decision, "accept_null")
  expect_equal(dec0$rope_decision, "accept_null")
  ## BF sem prior declarado nao e fabricado
  expect_true(is.na(dec0$bf10))
})

test_that("glmmTMB wrapper is optional, hurdle-shaped and honest", {
  skip_if_not_installed("glmmTMB")
  set.seed(3)
  journal <- rep(letters[1:12], each = 40)
  re <- rep(rnorm(12, 0, 0.4), each = 40)
  mu <- exp(1.8 + re)
  y <- rnbinom(length(mu), mu = mu, size = 1.5)
  y[rbinom(length(y), 1, 0.25) == 1] <- 0
  d <- data.frame(citations = y, journal = journal,
                  year_c = rnorm(length(y)))
  fit <- biblio_bayes_glmmtmb(citations ~ year_c + (1 | journal), d)
  expect_s3_class(fit, "biblio_bayes_glmmtmb")
  expect_true(all(c("cond", "zi") %in% fit$estimates$component))
  expect_true(all(is.finite(fit$estimates$estimate)))
  expect_true(all(fit$estimates$ci95_lo < fit$estimates$ci95_hi))
  expect_true("journal" %in% fit$random_sd$group)
  expect_match(fit$config$limitation, "not a Bayesian posterior")
  expect_false(any(grepl("hdi", names(fit$estimates),
                         ignore.case = TRUE)))
})

test_that("print/summary/plot methods run", {
  set.seed(4)
  d <- data.frame(g = rep(c("A", "B", "C"), each = 100),
                  y = c(rbinom(100, 1, 0.3), rbinom(100, 1, 0.1),
                        rbinom(100, 1, 0.2)))
  fit <- biblio_bayes_shrinkage(d, "g", "beta_binomial", value = "y",
                                seed = 1)
  expect_output(print(fit), "level 1")
  expect_output(summary(fit), "Note:")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  expect_s3_class(plot(fit), "biblio_bayes")
})
