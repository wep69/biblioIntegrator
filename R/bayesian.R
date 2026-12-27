## Fase F (itens 64-66, 68-70): modulo bayesian nivel 1.
## Nivel 1 = conjugado / grid exato em R puro, declarado como tal.
## Nao ha Stan/brms/HMC/NUTS aqui: as amostras sao iid da posterior
## conjugada exata (ou do grid exato de changepoint), condicionais aos
## hiperparametros (estimados por Empirical Bayes ou fixados pelo
## usuario). A incerteza dos hiperparametros NAO e propagada -- essa e
## a limitacao central do nivel 1 e fica declarada em cada Rd/NEWS.
## Motores pesados (brms/cmdstanr, item 67) e Rbeast/mcp (item 68,
## forma completa) ficam para a fase de nivel 2; glmmTMB (item 66) e
## apenas Suggests, acessado via requireNamespace(), e o seu ajuste e
## frequentista (Laplace/BLUP), nao uma posterior bayesiana.

## --- helpers internos ---------------------------------------------------

## HDI (highest density interval) empirico: menor intervalo contendo
## ceil(conf * n) amostras ordenadas. Definicao compativel com
## bayestestR::hdi() para amostras univariadas.
.bi_hdi <- function(draws, conf) {
  d <- sort(draws[is.finite(draws)])
  n <- length(d)
  if (!n) return(c(NA_real_, NA_real_))
  k <- max(1L, ceiling(conf * n))
  if (k >= n) return(c(d[1L], d[n]))
  widths <- d[(k + 1L):n] - d[1L:(n - k)]
  i <- which.min(widths)
  c(d[i], d[i + k])
}

.bi_eti <- function(draws, conf) {
  a <- (1 - conf) / 2
  as.numeric(stats::quantile(draws, c(a, 1 - a), names = FALSE,
                             type = 7, na.rm = TRUE))
}

.bi_bayes_check_conf <- function(conf) {
  if (!length(conf) || any(!is.finite(conf)) || any(conf <= 0 | conf >= 1))
    stop("`conf` must contain levels in (0, 1), e.g. c(0.90, 0.95).",
         call. = FALSE)
  sort(unique(conf))
}

.bi_bayes_check_rope <- function(rope) {
  if (is.null(rope)) return(NULL)
  if (length(rope) != 2L || any(!is.finite(rope)) || rope[1L] >= rope[2L])
    stop("`rope` must be c(lower, upper) with lower < upper.",
         call. = FALSE)
  as.numeric(rope)
}

## Priors fixos padrao declarados (hyper = "fixed", prior = NULL).
.bi_bayes_default_prior <- function(family) {
  switch(family,
         beta_binomial = c(a = 1, b = 1),
         gamma_poisson = c(shape = 1, rate = 0.1),
         normal_normal = c(mu = 0, tau = 2.5))
}

.bi_bayes_validate_prior <- function(prior, family) {
  need <- switch(family,
                 beta_binomial = c("a", "b"),
                 gamma_poisson = c("shape", "rate"),
                 normal_normal = c("mu", "tau"))
  if (is.null(prior)) return(.bi_bayes_default_prior(family))
  if (!is.numeric(prior) || is.null(names(prior)) ||
      !all(need %in% names(prior)))
    stop("`prior` for family \"", family, "\" must be a named numeric ",
         "vector with elements: ", paste(need, collapse = ", "), ".",
         call. = FALSE)
  prior <- prior[need]
  if (any(!is.finite(prior)))
    stop("`prior` elements must be finite.", call. = FALSE)
  positive <- setdiff(need, "mu")
  if (any(prior[positive] <= 0))
    stop("`prior` elements ", paste(positive, collapse = ", "),
         " must be > 0.", call. = FALSE)
  prior
}

## Hiperparametros: integracao por grid (nivel 1). Em vez de plugar o
## MLE marginal (Empirical Bayes pontual, que subcobre -- ver NEWS
## 0.4.0.9006), a posterior de cada grupo integra sobre um grid de
## hiperparametros ponderado pela verossimilhanca marginal exata e um
## hiperprior fraco declarado (uniforme na localizacao e em tau,
## log-uniforme na concentracao/forma, dentro dos limites do grid;
## limites escolhidos para nao favorecer encolhimento excessivo --
## ver calibracao no NEWS). Continua
## nivel 1: grid deterministico em R puro, sem MCMC; a incerteza de
## sigma (normal_normal) e do proprio grid nao e propagada.
.bi_bayes_eb_grid <- function(family, agg) {
  if (nrow(agg) < 3L) return(NULL)
  cells <- switch(family,
    beta_binomial = {
      mu <- seq(0.01, 0.99, length.out = 99L)
      kappa <- exp(seq(log(0.5), log(100), length.out = 60L))
      gr <- expand.grid(mu = mu, kappa = kappa)
      a <- gr$mu * gr$kappa; b <- (1 - gr$mu) * gr$kappa
      ll <- rowSums(lbeta(outer(a, agg$total, `+`),
                          outer(b, agg$n - agg$total, `+`))) -
        nrow(agg) * lbeta(a, b)
      data.frame(a = a, b = b, loglik = ll)
    },
    gamma_poisson = {
      m0 <- sum(agg$total) / sum(agg$n)
      if (!is.finite(m0) || m0 <= 0) m0 <- 1
      m <- exp(seq(log(m0 / 20), log(m0 * 20), length.out = 81L))
      shape <- exp(seq(log(0.05), log(100), length.out = 60L))
      gr <- expand.grid(m = m, shape = shape)
      rate <- gr$shape / gr$m
      ll <- rowSums(stats::dnbinom(
        matrix(agg$total, nrow = nrow(gr), ncol = nrow(agg),
               byrow = TRUE),
        size = gr$shape, mu = outer(gr$m, agg$n), log = TRUE))
      data.frame(shape = gr$shape, rate = rate, loglik = ll)
    },
    normal_normal = {
      mu0 <- mean(agg$raw)
      scale <- max(stats::sd(agg$raw),
                   sqrt(agg$sigma2[1L] / mean(agg$n)), 0.1)
      mu <- seq(mu0 - 3 * scale, mu0 + 3 * scale, length.out = 81L)
      tau <- seq(0.001 * scale, 5 * scale, length.out = 60L)
      gr <- expand.grid(mu = mu, tau = tau)
      v <- outer(gr$tau^2, agg$sigma2 / agg$n, `+`)
      ll <- rowSums(stats::dnorm(
        matrix(agg$raw, nrow = nrow(gr), ncol = nrow(agg),
               byrow = TRUE),
        mean = gr$mu, sd = sqrt(v), log = TRUE))
      data.frame(mu = gr$mu, tau = gr$tau, loglik = ll)
    })
  if (!any(is.finite(cells$loglik))) return(NULL)
  w <- exp(cells$loglik - max(cells$loglik[is.finite(cells$loglik)]))
  w[!is.finite(w)] <- 0
  cells$weight <- w / sum(w)
  cells
}

.bi_weighted_median <- function(v, w) {
  o <- order(v); cw <- cumsum(w[o])
  v[o][which(cw >= 0.5)[1L]]
}

.bi_bayes_object <- function(estimates, draws, family, method, priors,
                             config, extra = list()) {
  structure(c(list(estimates = estimates, draws = draws, family = family,
                   method = method, priors = priors, config = config),
              extra),
            class = "biblio_bayes")
}

#' Print a biblio_bayes object
#' @param x A `biblio_bayes` object.
#' @param ... Unused.
#' @return `x`, invisibly.
#' @export
print.biblio_bayes <- function(x, ...) {
  cat("<biblio_bayes level 1>", x$method, "\n")
  cat("family:", x$family,
      "| hyperprior:", paste(sprintf("%s=%.4g", names(x$priors),
                                     x$priors), collapse = ", "),
      "|", x$config$hyper, "\n")
  print(x$estimates, row.names = FALSE)
  invisible(x)
}

#' Summarize a biblio_bayes object
#' @param object A `biblio_bayes` object.
#' @param ... Unused.
#' @return The estimates data frame (invisibly), after printing the
#'   object with its declared level-1 method and priors.
#' @export
summary.biblio_bayes <- function(object, ...) {
  print(object)
  cat("Note:", object$config$limitation, "\n")
  invisible(object$estimates)
}

#' Plot posterior shrinkage intervals (base graphics)
#'
#' Caterpillar plot: raw group estimate (open circle), posterior median
#' (filled circle) and the widest HDI in the object, per group. This is
#' the base-graphics precursor of the editorial
#' `biblio_plot_shrinkage()` (item 77, tables/figures phase); no extra
#' dependency.
#' @param x A `biblio_bayes` object from [biblio_bayes_shrinkage()].
#' @param ... Passed to [graphics::plot()].
#' @return `x`, invisibly.
#' @export
plot.biblio_bayes <- function(x, ...) {
  e <- x$estimates
  if (!all(c("raw", "posterior_median") %in% names(e)))
    stop("plot method needs a shrinkage object with raw/posterior ",
         "estimates.", call. = FALSE)
  lo_cols <- grep("^hdi[0-9]+_lo$", names(e), value = TRUE)
  if (!length(lo_cols)) stop("No HDI columns to plot.", call. = FALSE)
  k <- lo_cols[length(lo_cols)]
  lo <- e[[k]]; hi <- e[[sub("_lo$", "_hi", k)]]
  ok <- is.finite(e$raw) & is.finite(lo) & is.finite(hi)
  e <- e[ok, , drop = FALSE]; lo <- lo[ok]; hi <- hi[ok]
  if (!nrow(e)) stop("No finite estimates to plot.", call. = FALSE)
  graphics::plot(e$posterior_median, seq_len(nrow(e)),
                 xlim = range(c(lo, hi, e$raw, e$posterior_median)),
                 yaxt = "n", ylab = "", xlab = "estimate",
                 main = paste0("shrinkage (", x$family, ", level 1)"),
                 pch = 19, ...)
  graphics::axis(2, at = seq_len(nrow(e)), labels = e$group, las = 1)
  graphics::segments(lo, seq_len(nrow(e)), hi, seq_len(nrow(e)))
  graphics::points(e$raw, seq_len(nrow(e)), pch = 1)
  graphics::points(e$posterior_median, seq_len(nrow(e)), pch = 19)
  invisible(x)
}

#' Level-1 Bayesian shrinkage / partial pooling (item 65)
#'
#' Conjugate partial pooling in pure R (**level 1**, declared): exact
#' conjugate posteriors, with iid posterior draws. This is **not**
#' Stan/brms/HMC/NUTS and there is no MCMC sampler: with
#' `hyper = "empirical_bayes"` (default; James-Stein-style partial
#' pooling) hyperparameters are **integrated over a deterministic
#' grid** weighted by the exact marginal likelihood and a declared
#' weak hyperprior (uniform location and tau, log-uniform
#' concentration/shape; beta-binomial concentration capped at 100),
#' instead of being plugged in at the marginal MLE -- plug-in
#' Empirical Bayes undercovered badly in calibration (HDI95 coverage
#' 0.76 for normal-normal at n = 5 and 0.86 for beta-binomial at
#' n = 10 per group) and grid integration is the
#' declared level-1 fix. With `hyper = "fixed"` hyperparameters are
#' fixed by the user or by the declared defaults below. Remaining
#' declared limitations: grid bounds/discretization, the
#' normal-normal within-group SD is plugged in (pooled estimate, no
#' posterior), and a group that is extreme relative to the others
#' (exchangeability violated) is still over-shrunk -- calibration
#' numbers are in the NEWS entry for 0.4.0.9006 (see also
#' [biblio_bayes_sensitivity()]).
#'
#' Three families, one row of `x` per work (or any unit):
#' \describe{
#'   \item{`"beta_binomial"`}{`value` is 0/1 (e.g. PP(top 10%)
#'     indicator, open access, international collaboration). Prior
#'     `Beta(a, b)` on the group proportion; posterior
#'     `Beta(a + successes, b + n - successes)`. Declared fixed
#'     default prior: `c(a = 1, b = 1)` (uniform).}
#'   \item{`"gamma_poisson"`}{`value` is a count (e.g. citations per
#'     work). Prior `Gamma(shape, rate)` on the group rate per work;
#'     the marginal is Negative Binomial. Posterior
#'     `Gamma(shape + total, rate + n)`. Declared fixed default
#'     prior: `c(shape = 1, rate = 0.1)` (prior mean 10 citations per
#'     work, prior SD 10 -- weakly informative on citation scales).}
#'   \item{`"normal_normal"`}{`value` is numeric, typically
#'     `log(citations + 1)` via `transform = "log1p"` (estimates then
#'     stay on the log scale, declared in `config$scale`). Prior
#'     `Normal(mu, tau)` on group means, common within-group variance
#'     estimated by pooling (declared; not given a posterior).
#'     Declared fixed default prior: `c(mu = 0, tau = 2.5)`.}
#' }
#' With `hyper = "empirical_bayes"` and fewer than 3 groups the
#' declared fixed default prior is used instead and
#' `config$hyper_note` says so -- the fallback is never silent. The
#' reported `priors` under grid integration are posterior medians of
#' the hyperparameters.
#'
#' Calibration under known truth (300 replicates per scenario, 30
#' groups, seed 20261226, 2000 draws; NEWS 0.4.0.9006): HDI95 coverage
#' with grid-integrated Empirical Bayes was 0.92/0.94/0.94
#' (beta-binomial, n = 10/50/200 per group, truth Beta(3, 7)),
#' 0.947 at every n = 5/20/100 (gamma-Poisson, truth
#' Gamma(4, rate 0.4)) and 0.93/0.94/0.95 (normal-normal,
#' n = 5/20/100, truth N(2, 0.5^2), sigma = 1) -- mild undercoverage
#' at the smallest n, declared. A single extreme group (p = 0.9,
#' n = 10, among twenty p = 0.3 groups) had coverage 0.00: partial
#' pooling cannot rescue a non-exchangeable group, and its HDI must
#' not be read at face value. Fixed declared priors, single group,
#' 1000 replicates: HDI95 coverage 0.93 (Beta(1, 1), p = 0.3,
#' n = 50), 0.94 (Gamma(1, 0.1), lambda = 8, n = 20) and 0.92
#' (N(0, 2.5^2), theta = 1.5, n = 20, sigma plugged in).
#'
#' `rope` is an optional region of practical equivalence
#' `c(lower, upper)` on the estimate scale; the resulting `rope_pct`
#' column is the **proportion** of posterior draws inside the ROPE, on
#' the 0--1 scale (multiply by 100 for percent) -- the same convention
#' as [biblio_bayes_decide()].
#'
#' @param x A `biblio_project` (its `works` table is used) or a data
#'   frame with one row per work/unit.
#' @param group Name of the grouping column (journal, country,
#'   institution, ...).
#' @param family Conjugate family (see Details).
#' @param value Name of the value column. For a `biblio_project`,
#'   `"cited_by_count"` is the citation count.
#' @param transform `"none"` (default) or `"log1p"` (only meaningful
#'   for `"normal_normal"`; rejected for the other families).
#' @param hyper `"empirical_bayes"` (default) or `"fixed"`.
#' @param prior Named numeric prior (see Details for the declared
#'   defaults). With `hyper = "empirical_bayes"` a supplied `prior`
#'   overrides the estimated hyperparameters and is reported as fixed.
#' @param n_draws Number of iid posterior draws per group (>= 500).
#' @param seed Explicit seed, or `NULL`. The user's RNG state is
#'   preserved either way.
#' @param conf HDI levels, default `c(0.90, 0.95)`.
#' @param rope Optional `c(lower, upper)` ROPE (see Details).
#' @return A `biblio_bayes` object: `estimates` (group, n, raw,
#'   posterior mean/median/SD, `weight_on_raw` shrinkage weight, HDI
#'   columns per `conf`, optional `rope_pct` proportion 0--1),
#'   `draws` matrix (draws x groups), `priors` actually used,
#'   `family`, `method` and `config` metadata including the declared
#'   level-1 limitation.
#' @export
#' @examples
#' set.seed(1)
#' d <- data.frame(
#'   journal = rep(c("A", "B", "C", "small"), c(200, 200, 200, 5)),
#'   top10 = c(rbinom(200, 1, 0.30), rbinom(200, 1, 0.10),
#'             rbinom(200, 1, 0.18), c(1, 1, 0, 1, 0)),
#'   citations = c(rpois(200, 25), rpois(200, 6), rpois(200, 12),
#'                 rpois(5, 40)))
#' fit <- biblio_bayes_shrinkage(d, "journal", "beta_binomial",
#'                               value = "top10", seed = 42)
#' fit$estimates
#' biblio_bayes_shrinkage(d, "journal", "gamma_poisson",
#'                        value = "citations", seed = 42)$estimates
#' biblio_bayes_shrinkage(d, "journal", "normal_normal",
#'                        value = "citations", transform = "log1p",
#'                        seed = 42)$estimates
biblio_bayes_shrinkage <- function(x, group,
                                   family = c("beta_binomial",
                                              "gamma_poisson",
                                              "normal_normal"),
                                   value = "cited_by_count",
                                   transform = c("none", "log1p"),
                                   hyper = c("empirical_bayes", "fixed"),
                                   prior = NULL, n_draws = 4000L,
                                   seed = NULL, conf = c(0.90, 0.95),
                                   rope = NULL) {
  family <- match.arg(family); transform <- match.arg(transform)
  hyper <- match.arg(hyper)
  conf <- .bi_bayes_check_conf(conf)
  rope <- .bi_bayes_check_rope(rope)
  if (length(n_draws) != 1L || !is.finite(n_draws) || n_draws < 500)
    stop("`n_draws` must be a single number >= 500.", call. = FALSE)
  n_draws <- as.integer(n_draws)
  if (transform == "log1p" && family != "normal_normal")
    stop("`transform = \"log1p\"` only applies to ",
         "family = \"normal_normal\".", call. = FALSE)
  d <- if (inherits(x, "biblio_project")) x$works else x
  if (!is.data.frame(d))
    stop("`x` must be a biblio_project or a data frame.", call. = FALSE)
  if (!group %in% names(d))
    stop("`group` must name a column of the data.", call. = FALSE)
  if (!value %in% names(d))
    stop("`value` must name a column of the data.", call. = FALSE)
  g <- as.character(d[[group]])
  v <- d[[value]]
  if (is.logical(v)) v <- as.numeric(v)
  v <- as.numeric(v)
  ok <- !is.na(g) & nzchar(g) & is.finite(v)
  if (sum(ok) < 2L) stop("Fewer than 2 usable rows.", call. = FALSE)
  g <- g[ok]; v <- v[ok]
  if (family == "beta_binomial" && any(!v %in% c(0, 1)))
    stop("family = \"beta_binomial\" needs a 0/1 (or logical) `value`.",
         call. = FALSE)
  if (family == "gamma_poisson" && any(v < 0))
    stop("family = \"gamma_poisson\" needs non-negative counts.",
         call. = FALSE)
  if (transform == "log1p") {
    if (any(v <= -1)) stop("`transform = \"log1p\"` needs values > -1.",
                           call. = FALSE)
    v <- log1p(v)
  }
  groups <- sort(unique(g))
  agg <- do.call(rbind, lapply(groups, function(gr) {
    vv <- v[g == gr]
    data.frame(group = gr, n = length(vv), total = sum(vv),
               raw = mean(vv),
               within_ss = sum((vv - mean(vv))^2),
               stringsAsFactors = FALSE)
  }))
  rownames(agg) <- NULL
  ## variancia intra-grupo agrupada (normal_normal), declarada
  df_within <- sum(agg$n - 1L)
  sigma2 <- if (df_within > 0L) sum(agg$within_ss) / df_within
            else stats::var(v)
  if (!is.finite(sigma2) || sigma2 <= 0) sigma2 <- stats::var(v)
  if (!is.finite(sigma2) || sigma2 <= 0)
    stop("Within-group variance is zero; nothing to pool.", call. = FALSE)
  agg$sigma2 <- sigma2
  ## prior / hiperparametros
  grid <- NULL
  if (!is.null(prior)) {
    priors <- .bi_bayes_validate_prior(prior, family)
    hyper_used <- "fixed (user-supplied prior)"
    hyper_note <- "hyperparameters fixed by the user via `prior`"
  } else if (hyper == "fixed") {
    priors <- .bi_bayes_default_prior(family)
    hyper_used <- "fixed (declared default prior)"
    hyper_note <- "declared weakly-informative default prior; see ?biblio_bayes_shrinkage"
  } else {
    grid <- .bi_bayes_eb_grid(family, agg)
    if (is.null(grid)) {
      priors <- .bi_bayes_default_prior(family)
      hyper_used <- "fixed (declared default prior, EB fallback)"
      hyper_note <- paste0("fewer than 3 groups (or degenerate marginal ",
                           "likelihood): Empirical Bayes hyperparameters ",
                           "not identifiable; declared fixed default ",
                           "prior used")
    } else {
      param_names <- setdiff(names(grid), c("loglik", "weight"))
      priors <- vapply(param_names, function(nm)
        .bi_weighted_median(grid[[nm]], grid$weight), numeric(1L))
      hyper_used <- "empirical_bayes (grid-integrated)"
      hyper_note <- paste0("hyperparameters integrated over a grid ",
                           "weighted by the exact marginal likelihood ",
                           "and a declared weak hyperprior (uniform ",
                           "location/tau, log-uniform concentration/shape); ",
                           "`priors` reports posterior medians")
    }
  }
  ## posterior conjugada por grupo + amostras iid (com grid, cada
  ## amostra sorteia primeiro uma celula de hiperparametros)
  if (!is.null(seed)) {
    sr <- .bi_rng_get(); on.exit(.bi_rng_set(sr), add = TRUE)
    set.seed(seed)
  }
  cell <- if (!is.null(grid))
    sample.int(nrow(grid), n_draws, replace = TRUE, prob = grid$weight)
  hyper_draws <- if (!is.null(grid)) grid[cell, , drop = FALSE] else NULL
  post <- lapply(seq_len(nrow(agg)), function(i) {
    n <- agg$n[i]; total <- agg$total[i]
    if (!is.null(grid)) {
      draws <- switch(family,
        beta_binomial = stats::rbeta(n_draws, hyper_draws$a + total,
                                     hyper_draws$b + n - total),
        gamma_poisson = stats::rgamma(n_draws,
                                      shape = hyper_draws$shape + total,
                                      rate = hyper_draws$rate + n),
        normal_normal = {
          prec <- n / sigma2 + 1 / hyper_draws$tau^2
          m <- (n * agg$raw[i] / sigma2 +
                hyper_draws$mu / hyper_draws$tau^2) / prec
          stats::rnorm(n_draws, mean = m, sd = sqrt(1 / prec))
        })
    } else {
      draws <- switch(family,
        beta_binomial = stats::rbeta(n_draws, priors[["a"]] + total,
                                     priors[["b"]] + n - total),
        gamma_poisson = stats::rgamma(n_draws,
                                      shape = priors[["shape"]] + total,
                                      rate = priors[["rate"]] + n),
        normal_normal = {
          prec <- n / sigma2 + 1 / priors[["tau"]]^2
          m <- (n * agg$raw[i] / sigma2 +
                priors[["mu"]] / priors[["tau"]]^2) / prec
          stats::rnorm(n_draws, mean = m, sd = sqrt(1 / prec))
        })
    }
    weight <- switch(family,
      beta_binomial = n / (n + priors[["a"]] + priors[["b"]]),
      gamma_poisson = n / (n + priors[["rate"]]),
      normal_normal = (n / sigma2) / (n / sigma2 + 1 / priors[["tau"]]^2))
    list(draws = draws, weight = weight)
  })
  draws <- do.call(cbind, lapply(post, `[[`, "draws"))
  colnames(draws) <- agg$group
  estimates <- data.frame(
    group = agg$group, n = agg$n, raw = agg$raw,
    posterior_mean = colMeans(draws),
    posterior_median = apply(draws, 2L, stats::median),
    posterior_sd = apply(draws, 2L, stats::sd),
    weight_on_raw = vapply(post, `[[`, numeric(1L), "weight"),
    stringsAsFactors = FALSE)
  for (cf in conf) {
    lab <- sprintf("%02d", round(100 * cf))
    hd <- apply(draws, 2L, .bi_hdi, conf = cf)
    estimates[[paste0("hdi", lab, "_lo")]] <- hd[1L, ]
    estimates[[paste0("hdi", lab, "_hi")]] <- hd[2L, ]
  }
  if (!is.null(rope))
    estimates$rope_pct <- colMeans(draws >= rope[1L] & draws <= rope[2L])
  rownames(estimates) <- NULL
  .bi_bayes_object(
    estimates, draws, family,
    method = paste0("conjugate ", family, " partial pooling (level 1, ",
                    "exact posterior conditional on hyperparameters; ",
                    "no MCMC/Stan/brms)"),
    priors = priors,
    config = list(level = 1L, hyper = hyper_used, hyper_note = hyper_note,
                  seed = seed, n_draws = n_draws, conf = conf,
                  rope = rope,
                  scale = if (transform == "log1p")
                    "log1p(value)" else "value",
                  sigma = if (family == "normal_normal") sqrt(sigma2)
                          else NULL,
                  limitation = paste0(
                    "Level 1: hyperparameters are grid-integrated ",
                    "(Empirical Bayes) or fixed; grid bounds, the ",
                    "plugged-in within-group SD (normal_normal) and ",
                    "non-exchangeable extreme groups can still make ",
                    "HDIs undercover. Full posterior inference is ",
                    "the level-2 phase (brms/Stan).")))
}

#' Prior-sensitivity analysis for level-1 shrinkage
#'
#' Refits [biblio_bayes_shrinkage()] under named prior scenarios and
#' reports how much each group's posterior median and HDI width move
#' relative to the Empirical Bayes baseline. Default scenarios are
#' declared per family: the EB baseline, the declared weak fixed prior
#' and a strong fixed prior (beta-binomial `c(a = 10, b = 10)`;
#' gamma-Poisson `c(shape = 10, rate = 1)`, same prior mean 10 with
#' 10x the weight; normal-normal `c(mu = 0, tau = 0.5)`). Supply
#' `priors` as a named list of prior vectors to use custom scenarios
#' instead (the EB baseline is always included). A result that moves
#' materially across scenarios is prior-driven and must be reported as
#' such -- that is the point of this function.
#' @param x,group,family,value,transform See [biblio_bayes_shrinkage()].
#' @param priors Optional named list of fixed-prior scenarios.
#' @param seed,n_draws,conf See [biblio_bayes_shrinkage()]; the widest
#'   `conf` level is used for the reported HDI width.
#' @return A data frame (class `biblio_bayes_sensitivity`): scenario,
#'   group, n, raw, posterior_median, hdi_width, shift_vs_eb (median
#'   minus EB-baseline median).
#' @export
#' @examples
#' set.seed(1)
#' d <- data.frame(journal = rep(c("A", "B", "small"), c(200, 200, 5)),
#'                 top10 = c(rbinom(200, 1, 0.3), rbinom(200, 1, 0.1),
#'                           c(1, 1, 0, 1, 0)))
#' biblio_bayes_sensitivity(d, "journal", "beta_binomial",
#'                          value = "top10", seed = 42)
biblio_bayes_sensitivity <- function(x, group,
                                     family = c("beta_binomial",
                                                "gamma_poisson",
                                                "normal_normal"),
                                     value = "cited_by_count",
                                     transform = c("none", "log1p"),
                                     priors = NULL, seed = NULL,
                                     n_draws = 4000L,
                                     conf = c(0.90, 0.95)) {
  family <- match.arg(family); transform <- match.arg(transform)
  if (is.null(priors)) {
    strong <- switch(family,
                     beta_binomial = c(a = 10, b = 10),
                     gamma_poisson = c(shape = 10, rate = 1),
                     normal_normal = c(mu = 0, tau = 0.5))
    priors <- list(weak_fixed = .bi_bayes_default_prior(family),
                   strong_fixed = strong)
  }
  if (!is.list(priors) || is.null(names(priors)) ||
      any(!nzchar(names(priors))))
    stop("`priors` must be a named list of prior vectors.",
         call. = FALSE)
  fits <- list(empirical_bayes = biblio_bayes_shrinkage(
    x, group, family, value = value, transform = transform,
    hyper = "empirical_bayes", seed = seed, n_draws = n_draws,
    conf = conf))
  for (nm in names(priors))
    fits[[nm]] <- biblio_bayes_shrinkage(
      x, group, family, value = value, transform = transform,
      hyper = "fixed", prior = priors[[nm]], seed = seed,
      n_draws = n_draws, conf = conf)
  lab <- sprintf("%02d", round(100 * max(conf)))
  base <- fits$empirical_bayes$estimates
  base_med <- stats::setNames(base$posterior_median, base$group)
  out <- do.call(rbind, lapply(names(fits), function(nm) {
    e <- fits[[nm]]$estimates
    data.frame(scenario = nm, group = e$group, n = e$n, raw = e$raw,
               posterior_median = e$posterior_median,
               hdi_width = e[[paste0("hdi", lab, "_hi")]] -
                 e[[paste0("hdi", lab, "_lo")]],
               shift_vs_eb = e$posterior_median -
                 unname(base_med[e$group]),
               stringsAsFactors = FALSE)
  }))
  rownames(out) <- NULL
  structure(out, class = c("biblio_bayes_sensitivity", "data.frame"))
}

#' Optional multilevel GLMM via glmmTMB (item 66, level 1)
#'
#' Thin, honest wrapper over `glmmTMB::glmmTMB()` (Suggests only,
#' reached via `requireNamespace()`; never an Import, never vendored)
#' for crossed random-effects count models such as
#' `citations ~ year + (1 | journal) + (1 | country) + (1 | year_f)`.
#' **This is not Bayesian posterior inference**: glmmTMB fits by
#' Laplace approximation (frequentist); random-effect conditional modes
#' (BLUPs) give Empirical-Bayes-like shrinkage, and the reported
#' intervals are Wald confidence intervals, labelled `ci95`, never
#' HDIs. There are no posterior draws. It is the level-1 multilevel
#' approximation; the full Bayesian hurdle model is item 67
#' (brms/Stan, level-2 phase). If `glmmTMB` is not installed the
#' function errors with installation guidance instead of approximating
#' anything in R.
#' @param formula Model formula, passed to `glmmTMB::glmmTMB()`
#'   (random effects included, e.g. `(1 | journal)`).
#' @param data Data frame.
#' @param family `"hurdle_nbinom2"` (default: zero-inflation
#'   `ziformula = ~1` plus truncated Negative Binomial for positive
#'   counts -- the hurdle form), `"nbinom2"` or `"poisson"`.
#' @param ziformula Zero-inflation formula; default `~1` for the hurdle
#'   family and `~0` otherwise. Supplying it overrides the default.
#' @param ... Passed to `glmmTMB::glmmTMB()`.
#' @return A `biblio_bayes_glmmtmb` object: `estimates` (component,
#'   term, estimate, SE, Wald `ci95_lo/hi`, z, p), `random_sd`
#'   (random-effect SDs), `aic`, the fitted `model`, and `config`
#'   declaring the frequentist/Laplace nature of the fit.
#' @export
#' @examples
#' if (requireNamespace("glmmTMB", quietly = TRUE)) {
#'   set.seed(1)
#'   d <- data.frame(citations = rnbinom(300, mu = 8, size = 1.5),
#'                   journal = rep(letters[1:10], each = 30),
#'                   year_c = rnorm(300))
#'   biblio_bayes_glmmtmb(citations ~ year_c + (1 | journal), d)
#' }
biblio_bayes_glmmtmb <- function(formula, data,
                                 family = c("hurdle_nbinom2", "nbinom2",
                                            "poisson"),
                                 ziformula = NULL, ...) {
  family <- match.arg(family)
  if (!requireNamespace("glmmTMB", quietly = TRUE))
    stop("Package `glmmTMB` is not installed. It is an optional ",
         "Suggests engine for this level-1 wrapper; install it with ",
         "install.packages(\"glmmTMB\") to use ",
         "biblio_bayes_glmmtmb(). Nothing was approximated in R.",
         call. = FALSE)
  if (!inherits(formula, "formula"))
    stop("`formula` must be a formula.", call. = FALSE)
  if (!is.data.frame(data) || !nrow(data))
    stop("`data` must be a non-empty data frame.", call. = FALSE)
  fam <- switch(family,
                hurdle_nbinom2 = glmmTMB::truncated_nbinom2(),
                nbinom2 = glmmTMB::nbinom2(),
                poisson = stats::poisson())
  if (is.null(ziformula))
    ziformula <- if (family == "hurdle_nbinom2") ~1 else ~0
  model <- glmmTMB::glmmTMB(formula, data = data, family = fam,
                            ziformula = ziformula, ...)
  co <- summary(model)$coefficients
  rows <- lapply(names(co), function(comp) {
    m <- co[[comp]]
    if (is.null(m) || !nrow(m)) return(NULL)
    data.frame(component = comp, term = rownames(m),
               estimate = m[, "Estimate"], se = m[, "Std. Error"],
               ci95_lo = m[, "Estimate"] - 1.96 * m[, "Std. Error"],
               ci95_hi = m[, "Estimate"] + 1.96 * m[, "Std. Error"],
               z = m[, "z value"], p_value = m[, "Pr(>|z|)"],
               row.names = NULL, stringsAsFactors = FALSE)
  })
  estimates <- do.call(rbind, rows); rownames(estimates) <- NULL
  vc <- glmmTMB::VarCorr(model)$cond
  random_sd <- if (length(vc)) {
    do.call(rbind, lapply(names(vc), function(nm) {
      s <- attr(vc[[nm]], "stddev")
      data.frame(group = nm, term = names(s), sd = unname(s),
                 row.names = NULL, stringsAsFactors = FALSE)
    }))
  } else data.frame(group = character(), term = character(),
                    sd = numeric(), stringsAsFactors = FALSE)
  structure(list(estimates = estimates, random_sd = random_sd,
                 aic = stats::AIC(model), model = model,
                 config = list(
                   level = 1L, engine = "glmmTMB (Suggests)",
                   family = family,
                   limitation = paste0(
                     "Frequentist Laplace approximation with BLUP ",
                     "shrinkage -- not a Bayesian posterior, no draws, ",
                     "Wald intervals only. Full Bayesian hurdle ",
                     "inference is item 67 (level 2, brms/Stan)."))),
            class = "biblio_bayes_glmmtmb")
}

#' Print a biblio_bayes_glmmtmb object
#' @param x A `biblio_bayes_glmmtmb` object.
#' @param ... Unused.
#' @return `x`, invisibly.
#' @export
print.biblio_bayes_glmmtmb <- function(x, ...) {
  cat("<biblio_bayes_glmmtmb level 1>", x$config$family,
      "| glmmTMB Laplace (frequentist, not a posterior) | AIC =",
      round(x$aic, 1), "\n")
  print(x$estimates, row.names = FALSE)
  if (nrow(x$random_sd)) {
    cat("Random-effect SDs:\n"); print(x$random_sd, row.names = FALSE)
  }
  invisible(x)
}

#' Level-1 Bayesian changepoint for annual production (item 68)
#'
#' Exact grid posterior for **at most one** changepoint in a Poisson
#' production series (**level 1**, declared): segment rates get a
#' conjugate `Gamma(shape, rate)` prior, each candidate changepoint
#' position (and the no-change model) is scored by its exact marginal
#' likelihood, and posterior draws sample the position from that grid
#' and the segment rates from their conjugate posteriors. This is not
#' `Rbeast`/`mcp` and fits no trend/seasonality/overdispersion --
#' multiple changepoints and overdispersed (Negative Binomial)
#' production are level-2 material, declared here rather than
#' approximated silently. It still replaces the homogeneous average
#' rate reading of [biblio_metrics()] with posterior probabilities of
#' *when* production changed and by how much (`rate_ratio`).
#'
#' Declared default priors: `prior_rate = c(shape = 1, rate = 0.1)`
#' (prior mean 10 works/year, SD 10) for each segment rate;
#' `prior_no_change = 0.5` puts half the prior mass on no change and
#' spreads the other half uniformly over candidate positions (each
#' segment at least `min_segment` years). Raising `prior_no_change`
#' monotonically raises the posterior probability of no change -- the
#' prior-sensitivity direction to report.
#' Calibration (300 replicates, seed 20261226): with a planted change
#' 10 -> 20 works/year at position 11 of 20, HDI95 coverage was 0.97
#' for the after-rate and 0.94 for the rate ratio, mean posterior
#' probability 0.88 on positions within +-1 of the truth and 0.005 on
#' no change; under a constant rate 15, mean P(no change) was 0.81
#' (above 0.5 in 96% of replicates).
#' @param x Annual counts: a numeric vector, a data frame with
#'   `year`/`count` columns, or a `biblio_project` (annual production
#'   from `works$year`, zero-filled between min and max year).
#' @param years Optional year labels for a numeric `x` (default
#'   `1:length(x)`); must be increasing.
#' @param prior_rate Named `c(shape, rate)` Gamma prior per segment.
#' @param prior_no_change Prior probability of no changepoint, in
#'   (0, 1); default 0.5 (declared).
#' @param min_segment Minimum years per segment (>= 2).
#' @param n_draws,seed,conf See [biblio_bayes_shrinkage()].
#' @return A `biblio_bayes` object with `estimates` for `rate_before`,
#'   `rate_after` and `rate_ratio` (posterior mean/median/SD + HDIs;
#'   under no-change draws before = after), `changepoint` table
#'   (position, year, posterior probability, including the no-change
#'   row), `p_no_change`, `draws` and declared priors/config.
#' @export
#' @examples
#' counts <- c(8, 9, 11, 10, 9, 12, 10, 9, 11, 10,
#'             24, 27, 25, 29, 26, 28, 25, 27, 30, 26)
#' fit <- biblio_bayes_changepoint(counts, years = 2006:2025, seed = 42)
#' fit$p_no_change
#' fit$estimates
#' head(fit$changepoint[order(-fit$changepoint$probability), ])
biblio_bayes_changepoint <- function(x, years = NULL,
                                     prior_rate = c(shape = 1,
                                                    rate = 0.1),
                                     prior_no_change = 0.5,
                                     min_segment = 3L,
                                     n_draws = 4000L, seed = NULL,
                                     conf = c(0.90, 0.95)) {
  conf <- .bi_bayes_check_conf(conf)
  if (length(n_draws) != 1L || !is.finite(n_draws) || n_draws < 500)
    stop("`n_draws` must be a single number >= 500.", call. = FALSE)
  n_draws <- as.integer(n_draws)
  if (length(prior_no_change) != 1L || !is.finite(prior_no_change) ||
      prior_no_change <= 0 || prior_no_change >= 1)
    stop("`prior_no_change` must lie in (0, 1).", call. = FALSE)
  if (!is.numeric(prior_rate) ||
      !all(c("shape", "rate") %in% names(prior_rate)) ||
      any(prior_rate[c("shape", "rate")] <= 0) ||
      any(!is.finite(prior_rate[c("shape", "rate")])))
    stop("`prior_rate` must be c(shape = >0, rate = >0).", call. = FALSE)
  shape0 <- unname(prior_rate[["shape"]]); rate0 <- unname(prior_rate[["rate"]])
  if (inherits(x, "biblio_project")) {
    yy <- x$works$year; yy <- yy[is.finite(yy)]
    if (!length(yy)) stop("No finite years in x$works.", call. = FALSE)
    years <- seq(min(yy), max(yy))
    counts <- as.numeric(table(factor(yy, levels = years)))
  } else if (is.data.frame(x)) {
    if (!all(c("year", "count") %in% names(x)))
      stop("Data-frame `x` needs `year` and `count` columns.",
           call. = FALSE)
    o <- order(x$year); years <- x$year[o]; counts <- as.numeric(x$count[o])
  } else {
    counts <- as.numeric(x)
    if (is.null(years)) years <- seq_along(counts)
  }
  if (length(counts) != length(years) || any(!is.finite(counts)) ||
      any(counts < 0) || any(diff(years) <= 0))
    stop("`counts`/`years` must be finite, non-negative counts with ",
         "increasing years.", call. = FALSE)
  Tt <- length(counts)
  min_segment <- as.integer(min_segment)
  if (min_segment < 2L || Tt < 2L * min_segment)
    stop("Need at least 2 * min_segment years (min_segment >= 2).",
         call. = FALSE)
  ## log marginal de um segmento Poisson-Gamma (constantes fatoriais
  ## incluidas; cancelam entre modelos mas mantem a escala honesta)
  log_marg <- function(seg) {
    n <- length(seg); s <- sum(seg)
    lgamma(shape0 + s) - lgamma(shape0) +
      shape0 * log(rate0) - (shape0 + s) * log(rate0 + n) -
      sum(lgamma(seg + 1))
  }
  cand <- seq.int(min_segment + 1L, Tt - min_segment + 1L)
  ## cand = primeiro indice do novo regime
  loglik_cp <- vapply(cand, function(k)
    log_marg(counts[seq_len(k - 1L)]) + log_marg(counts[k:Tt]),
    numeric(1L))
  loglik_nc <- log_marg(counts)
  log_post <- c(no_change = log(prior_no_change) + loglik_nc,
                stats::setNames(log((1 - prior_no_change) /
                                    length(cand)) + loglik_cp,
                                as.character(cand)))
  w <- exp(log_post - max(log_post)); w <- w / sum(w)
  p_no_change <- unname(w[["no_change"]])
  cp_table <- data.frame(
    position = c(NA_integer_, cand),
    year = c(NA, years[cand]),
    probability = unname(w),
    model = c("no_change", rep("changepoint", length(cand))),
    stringsAsFactors = FALSE)
  if (!is.null(seed)) {
    sr <- .bi_rng_get(); on.exit(.bi_rng_set(sr), add = TRUE)
    set.seed(seed)
  }
  draw_model <- sample.int(length(w), n_draws, replace = TRUE, prob = w)
  rate_before <- rate_after <- numeric(n_draws)
  for (j in seq_along(w)) {
    sel <- draw_model == j
    if (!any(sel)) next
    if (j == 1L) {
      r <- stats::rgamma(sum(sel), shape = shape0 + sum(counts),
                         rate = rate0 + Tt)
      rate_before[sel] <- r; rate_after[sel] <- r
    } else {
      k <- cand[j - 1L]
      rate_before[sel] <- stats::rgamma(
        sum(sel), shape = shape0 + sum(counts[seq_len(k - 1L)]),
        rate = rate0 + k - 1L)
      rate_after[sel] <- stats::rgamma(
        sum(sel), shape = shape0 + sum(counts[k:Tt]),
        rate = rate0 + Tt - k + 1L)
    }
  }
  draws <- cbind(rate_before = rate_before, rate_after = rate_after,
                 rate_ratio = rate_after / rate_before)
  estimates <- data.frame(
    term = colnames(draws), posterior_mean = colMeans(draws),
    posterior_median = apply(draws, 2L, stats::median),
    posterior_sd = apply(draws, 2L, stats::sd),
    row.names = NULL, stringsAsFactors = FALSE)
  for (cf in conf) {
    lab <- sprintf("%02d", round(100 * cf))
    hd <- apply(draws, 2L, .bi_hdi, conf = cf)
    estimates[[paste0("hdi", lab, "_lo")]] <- hd[1L, ]
    estimates[[paste0("hdi", lab, "_hi")]] <- hd[2L, ]
  }
  .bi_bayes_object(
    estimates, draws, family = "poisson_changepoint_grid",
    method = paste0("exact grid posterior, at most one Poisson ",
                    "changepoint (level 1; not Rbeast/mcp, no trend/",
                    "seasonality/overdispersion)"),
    priors = c(shape = shape0, rate = rate0,
               prior_no_change = prior_no_change),
    config = list(level = 1L, hyper = "fixed (declared priors)",
                  seed = seed, n_draws = n_draws, conf = conf,
                  years = years, counts = counts,
                  min_segment = min_segment,
                  limitation = paste0(
                    "Level 1: at most one changepoint, Poisson counts ",
                    "(no overdispersion, trend or seasonality). ",
                    "Multiple changepoints are level-2 material ",
                    "(Rbeast/mcp).")),
    extra = list(changepoint = cp_table, p_no_change = p_no_change))
}

.bi_bayes_draws_matrix <- function(x, arg = "x") {
  if (inherits(x, "biblio_bayes")) return(x$draws)
  if (is.numeric(x) && is.null(dim(x)))
    return(matrix(x, ncol = 1L, dimnames = list(NULL, "theta")))
  if (is.list(x) && length(x) && all(vapply(x, is.numeric, logical(1L)))) {
    lens <- lengths(x)
    if (length(unique(lens)) != 1L)
      stop("All draw vectors in `", arg, "` must have the same length.",
           call. = FALSE)
    m <- do.call(cbind, x)
    if (is.null(colnames(m)))
      colnames(m) <- paste0("theta", seq_len(ncol(m)))
    return(m)
  }
  if (is.matrix(x) && is.numeric(x)) {
    if (is.null(colnames(x)))
      colnames(x) <- paste0("theta", seq_len(ncol(x)))
    return(x)
  }
  if (is.data.frame(x) && all(vapply(x, is.numeric, logical(1L))))
    return(as.matrix(x))
  stop("`", arg, "` must be a biblio_bayes object, a numeric draw ",
       "vector, a named list of draw vectors, or a numeric matrix/",
       "data frame of draws (columns = parameters).", call. = FALSE)
}

#' Pairwise posterior comparisons (item 69, level 1)
#'
#' Pairwise differences between group posteriors from
#' [biblio_bayes_shrinkage()] (or any named list/matrix of posterior
#' draws): median difference, HDI, probability that A exceeds B, and
#' the ROPE proportion of the difference. Definitions (HDI, pd, ROPE
#' proportion) follow the `bayestestR` conventions but are computed
#' natively in pure R -- `bayestestR` is not a dependency. Declared
#' level-1 caveat: group posteriors are treated as independent
#' conditional on each draw's hyperparameters (draws are paired by
#' index, so shared hyperparameter draws are honoured under grid
#' integration); `prob_a_gt_b` can still be overconfident when
#' groups are few or non-exchangeable.
#' `rope_pct` is a **proportion on the 0--1 scale** (multiply by 100
#' for percent).
#' @param x A `biblio_bayes` object or named list/matrix of draws.
#' @param rope `c(lower, upper)` ROPE for the difference; default
#'   `c(-0.1, 0.1)` on the estimate scale -- declare a substantively
#'   justified ROPE for reporting.
#' @param conf HDI level, default 0.95.
#' @return A data frame (class `biblio_bayes_compare`): group_a,
#'   group_b, median_diff, hdi_lo, hdi_hi, prob_a_gt_b, rope_pct
#'   (proportion 0--1).
#' @export
#' @examples
#' set.seed(1)
#' d <- data.frame(journal = rep(c("A", "B"), each = 200),
#'                 top10 = c(rbinom(200, 1, 0.35), rbinom(200, 1, 0.10)))
#' fit <- biblio_bayes_shrinkage(d, "journal", "beta_binomial",
#'                               value = "top10", seed = 42)
#' biblio_bayes_compare(fit, rope = c(-0.05, 0.05))
biblio_bayes_compare <- function(x, rope = c(-0.1, 0.1), conf = 0.95) {
  rope <- .bi_bayes_check_rope(rope)
  if (length(conf) != 1L) stop("`conf` must be a single level.",
                               call. = FALSE)
  conf <- .bi_bayes_check_conf(conf)
  draws <- .bi_bayes_draws_matrix(x)
  if (ncol(draws) < 2L)
    stop("Need at least 2 groups/parameters to compare.", call. = FALSE)
  pairs <- utils::combn(colnames(draws), 2L, simplify = FALSE)
  out <- do.call(rbind, lapply(pairs, function(pr) {
    diff <- draws[, pr[1L]] - draws[, pr[2L]]
    hd <- .bi_hdi(diff, conf)
    data.frame(group_a = pr[1L], group_b = pr[2L],
               median_diff = stats::median(diff),
               hdi_lo = hd[1L], hdi_hi = hd[2L],
               prob_a_gt_b = mean(diff > 0),
               rope_pct = mean(diff >= rope[1L] & diff <= rope[2L]),
               stringsAsFactors = FALSE)
  }))
  rownames(out) <- NULL
  structure(out, class = c("biblio_bayes_compare", "data.frame"),
            rope = rope, conf = conf)
}

#' Non-dichotomous Bayesian decision summary (item 70, level 1)
#'
#' Reports, per parameter, the full non-dichotomous summary instead of
#' a single reject/accept rule: HDI (89% by default, following the
#' `bayestestR` convention; set `ci = 0.95` for the classic Kruschke
#' reading) **and** ETI at the same level, probability of direction
#' `pd` (proportion of the posterior on the dominant side of `null`,
#' 0.5--1), the ROPE summary over the **full** posterior
#' (`rope_pct` = proportion of draws inside the ROPE, **0--1 scale**,
#' multiply by 100 for percent; decision thresholds 0.975/0.025 as in
#' `bayestestR::rope(ci = 1)`), the HDI-vs-ROPE Kruschke decision, and
#' optionally a Bayes factor. Definitions follow `bayestestR`
#' conventions, computed natively; `bayestestR` is not a dependency.
#'
#' `bf10` is only computed when the prior is supplied -- a Bayes factor
#' without a declared prior would be fabricated. Supply either
#' `prior = c(mean = , sd = )` (normal prior; Savage-Dickey density
#' ratio at `null`, posterior density by Gaussian KDE with declared
#' bandwidth in the result attributes) or `prior_draws` (KDE on both
#' sides). Savage-Dickey/KDE Bayes factors are prior- and
#' bandwidth-sensitive: report the prior alongside any BF, and prefer
#' the HDI/ROPE/pd reading when they disagree (that safeguard against
#' the isolated HDI+ROPE rule is the point of item 70).
#' @param x A `biblio_bayes` object, numeric draw vector, named list
#'   of draw vectors, or numeric matrix/data frame of draws.
#' @param rope `c(lower, upper)` ROPE around `null`; default
#'   `c(-0.1, 0.1)` -- declare a substantively justified ROPE.
#' @param ci Credible level for HDI/ETI, default 0.89.
#' @param null Null value for `pd`/BF, default 0.
#' @param prior Optional named `c(mean, sd)` normal prior for `bf10`.
#' @param prior_draws Optional numeric vector of prior draws for
#'   `bf10` (alternative to `prior`).
#' @return A data frame (class `biblio_bayes_decide`): term, median,
#'   mean, sd, hdi_lo/hi, eti_lo/hi, pd, direction, rope_pct
#'   (proportion 0--1), hdi_decision (`"accept_null"`,
#'   `"reject_null"` or `"undecided"`), rope_decision (0.975/0.025
#'   thresholds on the full posterior) and `bf10` (`NA` without a
#'   declared prior).
#' @export
#' @examples
#' set.seed(1)
#' biblio_bayes_decide(rnorm(4000, mean = 0.6, sd = 0.2),
#'                     rope = c(-0.1, 0.1),
#'                     prior = c(mean = 0, sd = 1))
#' biblio_bayes_decide(rnorm(4000, mean = 0.01, sd = 0.03),
#'                     rope = c(-0.1, 0.1))
biblio_bayes_decide <- function(x, rope = c(-0.1, 0.1), ci = 0.89,
                                null = 0, prior = NULL,
                                prior_draws = NULL) {
  rope <- .bi_bayes_check_rope(rope)
  if (length(ci) != 1L) stop("`ci` must be a single level.",
                             call. = FALSE)
  ci <- .bi_bayes_check_conf(ci)
  if (length(null) != 1L || !is.finite(null))
    stop("`null` must be a single finite number.", call. = FALSE)
  if (!is.null(prior) && !is.null(prior_draws))
    stop("Supply only one of `prior` and `prior_draws`.", call. = FALSE)
  prior_density <- NULL; bf_note <- "bf10 needs a declared prior (prior/prior_draws); not fabricated"
  if (!is.null(prior)) {
    if (!is.numeric(prior) || !all(c("mean", "sd") %in% names(prior)) ||
        prior[["sd"]] <= 0 || any(!is.finite(prior[c("mean", "sd")])))
      stop("`prior` must be c(mean = , sd = >0).", call. = FALSE)
    prior_density <- stats::dnorm(null, prior[["mean"]], prior[["sd"]])
    bf_note <- "Savage-Dickey at null; normal prior density exact, posterior density by Gaussian KDE (bw.nrd0)"
  } else if (!is.null(prior_draws)) {
    if (!is.numeric(prior_draws) || length(prior_draws) < 100L)
      stop("`prior_draws` must be a numeric vector of >= 100 draws.",
           call. = FALSE)
    kd <- stats::density(prior_draws)
    prior_density <- stats::approx(kd$x, kd$y, xout = null,
                                   rule = 2)$y
    bf_note <- "Savage-Dickey at null; prior and posterior densities by Gaussian KDE (bw.nrd0)"
  }
  draws <- .bi_bayes_draws_matrix(x)
  out <- do.call(rbind, lapply(colnames(draws), function(nm) {
    d <- draws[, nm]; d <- d[is.finite(d)]
    hd <- .bi_hdi(d, ci); et <- .bi_eti(d, ci)
    p_pos <- mean(d > null); p_neg <- mean(d < null)
    rope_pct <- mean(d >= rope[1L] & d <= rope[2L])
    hdi_decision <- if (hd[1L] >= rope[1L] && hd[2L] <= rope[2L])
      "accept_null"
    else if (hd[2L] < rope[1L] || hd[1L] > rope[2L]) "reject_null"
    else "undecided"
    rope_decision <- if (rope_pct >= 0.975) "accept_null"
      else if (rope_pct <= 0.025) "reject_null" else "undecided"
    bf10 <- NA_real_
    if (!is.null(prior_density) && prior_density > 0) {
      kd <- stats::density(d)
      post_density <- stats::approx(kd$x, kd$y, xout = null, rule = 2)$y
      if (is.finite(post_density) && post_density > 0)
        bf10 <- prior_density / post_density
    }
    data.frame(term = nm, median = stats::median(d), mean = mean(d),
               sd = stats::sd(d), hdi_lo = hd[1L], hdi_hi = hd[2L],
               eti_lo = et[1L], eti_hi = et[2L],
               pd = max(p_pos, p_neg),
               direction = if (p_pos >= p_neg) "positive" else "negative",
               rope_pct = rope_pct, hdi_decision = hdi_decision,
               rope_decision = rope_decision, bf10 = bf10,
               stringsAsFactors = FALSE)
  }))
  rownames(out) <- NULL
  structure(out, class = c("biblio_bayes_decide", "data.frame"),
            rope = rope, ci = ci, null = null, bf_note = bf_note)
}
