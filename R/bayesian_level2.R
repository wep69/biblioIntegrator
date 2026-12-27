## Pendencias declaradas da Fase F: item 67 (biblio_bayes_citations via
## brms/cmdstanr) e forma completa do item 68 (Rbeast/mcp). Motores
## pesados apenas em Suggests, via requireNamespace(), com erro claro
## se ausentes -- nada e aproximado em R. No ambiente de validacao
## desta fase brms/cmdstanr/Rbeast/mcp NAO estao instalados: os
## wrappers, a validacao de entradas e os erros claros sao testados
## aqui; a validacao numerica real (ajuste MCMC / BEAST / mcp) fica
## pendente para o PC do usuario, declarado no NEWS e nos Rd.

.bi_level2_missing <- function(pkgs, what, install_hint) {
  missing <- pkgs[!vapply(pkgs, requireNamespace, logical(1L),
                          quietly = TRUE)]
  if (length(missing))
    stop("Package(s) not installed: ",
         paste0("`", missing, "`", collapse = ", "),
         ". ", what, " is a level-2 optional Suggests engine; ",
         install_hint,
         " Nothing was approximated in R (level-1 alternatives: ",
         "biblio_bayes_shrinkage(), biblio_bayes_glmmtmb(), ",
         "biblio_bayes_changepoint()).", call. = FALSE)
  invisible(TRUE)
}

## Especificacoes dos priors padrao a partir da tabela de
## brms::get_prior(): somente classes/dpars presentes no modelo.
## Funcao pura (testavel sem brms instalado).
.bi_brms_prior_specs <- function(gp) {
  wanted <- list(b = "normal(0, 2.5)",
                 Intercept = "student_t(3, 0, 2.5)",
                 sd = "exponential(1)")
  rows <- list()
  for (cl in names(wanted)) {
    dpars <- unique(gp$dpar[gp$class == cl])
    for (dp in dpars)
      rows[[length(rows) + 1L]] <- data.frame(
        prior = wanted[[cl]], class = cl, dpar = dp,
        stringsAsFactors = FALSE)
  }
  if (!length(rows))
    return(data.frame(prior = character(), class = character(),
                      dpar = character(), stringsAsFactors = FALSE))
  do.call(rbind, rows)
}

#' Full Bayesian citation model via brms/Stan (item 67, level 2)
#'
#' Joint posterior for hurdle citation models fitted with
#' `brms` (Suggests) on a Stan back-end (`cmdstanr` by default;
#' `rstan`/`tmbstan` selectable). Families: `"hurdle_nbinom2"`
#' (hurdle Negative Binomial), `"hurdle_lognormal"` (hurdle
#' lognormal, for positive citation counts modelled on the log scale
#' -- zeros enter only through the hurdle part, declared) and
#' `"hurdle_beta_binomial"` (beta-binomial with hurdle, for
#' proportions with structural zeros; response must be
#' `cbind(successes, failures)`). Crossed random effects such as
#' `(1 | journal) + (1 | country) + (1 | year)` go in `formula`
#' (and `hu_formula` for the hurdle part).
#'
#' Declared weakly-informative default priors on bibliometric scales
#' (overridable via `priors`, a `brms` prior object): slopes
#' `normal(0, 2.5)`, intercept `student_t(3, 0, 2.5)`, random-effect
#' SDs `exponential(1)`. The result reports posterior median/mean/SD,
#' HDIs, probability of direction, R-hat and bulk ESS per term
#' (convergence diagnostics from the fit), and posterior predictive
#' checks actually computed from replicated data: observed vs
#' replicated proportion of zeros and extreme quantiles (90/95/99%).
#' `rope_pct` is not reported here; use [biblio_bayes_decide()] on
#' the draws for ROPE/HDI decisions.
#'
#' **Validation status and known limitation (declared):** the
#' default priors and real MCMC sampling were validated on Windows
#' (R 4.6.2, brms + cmdstanr): in all three hurdle families the
#' prior error did not recur and sampling ran to completion.
#' However, assembling the result can load the `rstan` namespace
#' even with `backend = "cmdstanr"`; on a machine where the `rstan`
#' DLL fails to load (observed on that Windows/R 4.6.2 setup), the
#' function therefore fails *after* sampling, while building the
#' result. Until that extraction avoids `rstan`, a working `rstan`
#' installation is effectively required even for the cmdstanr
#' back-end. The wrapper never falls back to a level-1
#' approximation silently.
#' @param formula Model formula (brms syntax, random effects allowed).
#' @param data Data frame with the model variables.
#' @param family Hurdle family (see Details).
#' @param hu_formula Optional hurdle-part formula; default `~1`.
#' @param priors Optional `brms` priors; default declared above.
#' @param backend Stan back-end passed to `brms::brm()`.
#' @param chains,iter,warmup,seed MCMC controls passed to `brms::brm()`.
#' @param conf HDI levels.
#' @param ... Further arguments to `brms::brm()`.
#' @return A `biblio_bayes_citations` object: `estimates` (term,
#'   posterior mean/median/SD, HDIs, `pd`, `rhat`, `ess_bulk`),
#'   `draws` matrix, `ppc` (zero proportion and extreme quantiles,
#'   observed vs replicated), the fitted `model`, and `config`
#'   declaring priors/back-end/limitations.
#' @export
#' @examples
#' d <- data.frame(citations = c(0, 3, 12, 0, 25, 8),
#'                 journal = rep(c("A", "B"), each = 3))
#' ## Without brms/cmdstanr this stops with a clear error (declared):
#' tryCatch(
#'   biblio_bayes_citations(citations ~ 1 + (1 | journal), d),
#'   error = function(e) conditionMessage(e))
biblio_bayes_citations <- function(
    formula, data,
    family = c("hurdle_nbinom2", "hurdle_lognormal",
               "hurdle_beta_binomial"),
    hu_formula = NULL, priors = NULL,
    backend = c("cmdstanr", "rstan", "tmbstan"),
    chains = 4L, iter = 2000L, warmup = 1000L, seed = NULL,
    conf = c(0.90, 0.95), ...) {
  family <- match.arg(family); backend <- match.arg(backend)
  conf <- .bi_bayes_check_conf(conf)
  if (!inherits(formula, "formula"))
    stop("`formula` must be a formula.", call. = FALSE)
  if (!is.data.frame(data) || !nrow(data))
    stop("`data` must be a non-empty data frame.", call. = FALSE)
  vars <- all.vars(formula)
  absent <- setdiff(vars, names(data))
  if (length(absent))
    stop("Variable(s) not in `data`: ",
         paste(absent, collapse = ", "), ".", call. = FALSE)
  resp <- vars[1L]
  y <- data[[resp]]
  if (family != "hurdle_beta_binomial") {
    if (!is.numeric(y) || any(!is.finite(y)) || any(y < 0))
      stop("Response `", resp, "` must be finite non-negative counts ",
           "for family = \"", family, "\".", call. = FALSE)
    if (family == "hurdle_nbinom2" && any(y != round(y)))
      stop("family = \"hurdle_nbinom2\" needs integer counts.",
           call. = FALSE)
  }
  if (chains < 1L || iter <= warmup || warmup < 0L)
    stop("Need chains >= 1 and iter > warmup >= 0.", call. = FALSE)
  .bi_level2_missing(
    c("brms", backend),
    "biblio_bayes_citations()",
    paste0("Install with install.packages(\"brms\") and a Stan ",
           "back-end (cmdstanr + CmdStan, or rstan/tmbstan)."))
  fam <- switch(family,
    hurdle_nbinom2 = brms::hurdle_negbinomial(),
    hurdle_lognormal = brms::hurdle_lognormal(),
    hurdle_beta_binomial = brms::hurdle_beta_binomial())
  if (is.null(hu_formula)) hu_formula <- ~1
  full_formula <- brms::bf(formula, hu = hu_formula)
  if (is.null(priors)) {
    ## Priors padrao SOMENTE para classes/dpars que existem no modelo
    ## (validacao PC Fase H: prior de classe ausente -- ex. "sd" sem
    ## efeito aleatorio, ou Intercept/b sem dpar em familia hurdle --
    ## faz o brms abortar com "priors do not correspond to any model
    ## parameter"). get_prior() enumera os parametros reais.
    gp <- brms::get_prior(full_formula, data = data, family = fam)
    specs <- .bi_brms_prior_specs(gp)
    ## set_prior() e a forma programatica; prior() usa NSE e
    ## capturaria os nomes das variaveis (validado com brms real).
    priors <- do.call(c, lapply(seq_len(nrow(specs)), function(i)
      if (nzchar(specs$dpar[i]))
        brms::set_prior(specs$prior[i], class = specs$class[i],
                        dpar = specs$dpar[i])
      else brms::set_prior(specs$prior[i], class = specs$class[i])))
    prior_note <- paste0("declared defaults applied only to ",
                         "parameters present in the model (via ",
                         "brms::get_prior, per dpar): b ~ ",
                         "normal(0, 2.5); Intercept ~ ",
                         "student_t(3, 0, 2.5); sd ~ exponential(1)")
  } else prior_note <- "user-supplied brms priors"
  model <- brms::brm(full_formula, data = data, family = fam,
                     prior = priors, backend = backend,
                     chains = chains, iter = iter, warmup = warmup,
                     seed = seed, ...)
  draws_df <- brms::as_draws_df(model)
  keep <- grep("^(b_|sd_|hu_|shape|sigma)", names(draws_df),
               value = TRUE)
  if (!length(keep)) keep <- setdiff(names(draws_df),
                                     c(".chain", ".iteration", ".draw"))
  draws <- as.matrix(draws_df[, keep, drop = FALSE])
  summ <- brms::posterior_summary(model)
  estimates <- data.frame(
    term = colnames(draws),
    posterior_mean = colMeans(draws),
    posterior_median = apply(draws, 2L, stats::median),
    posterior_sd = apply(draws, 2L, stats::sd),
    pd = apply(draws, 2L, function(v)
      max(mean(v > 0), mean(v < 0))),
    row.names = NULL, stringsAsFactors = FALSE)
  for (cf in conf) {
    lab <- sprintf("%02d", round(100 * cf))
    hd <- apply(draws, 2L, .bi_hdi, conf = cf)
    estimates[[paste0("hdi", lab, "_lo")]] <- hd[1L, ]
    estimates[[paste0("hdi", lab, "_hi")]] <- hd[2L, ]
  }
  ## diagnosticos de convergencia do proprio ajuste (nunca inventados)
  diag_cols <- intersect(c("Rhat", "Bulk_ESS"), colnames(summ))
  estimates$rhat <- if ("Rhat" %in% diag_cols)
    summ[match(estimates$term, rownames(summ)), "Rhat"] else NA_real_
  estimates$ess_bulk <- if ("Bulk_ESS" %in% diag_cols)
    summ[match(estimates$term, rownames(summ)), "Bulk_ESS"] else NA_real_
  ## PPC: zeros e quantis extremos, replicado vs observado
  yrep <- brms::posterior_predict(model)
  ppc_stat <- function(v) c(prop_zero = mean(v == 0),
                            q90 = unname(stats::quantile(v, 0.90)),
                            q95 = unname(stats::quantile(v, 0.95)),
                            q99 = unname(stats::quantile(v, 0.99)))
  obs <- if (is.numeric(y)) ppc_stat(y) else rep(NA_real_, 4L)
  rep_stats <- t(apply(yrep, 1L, ppc_stat))
  ppc <- data.frame(
    statistic = names(obs), observed = unname(obs),
    replicated_median = apply(rep_stats, 2L, stats::median),
    replicated_lo = apply(rep_stats, 2L, stats::quantile, 0.025,
                          names = FALSE),
    replicated_hi = apply(rep_stats, 2L, stats::quantile, 0.975,
                          names = FALSE),
    row.names = NULL, stringsAsFactors = FALSE)
  structure(list(
    estimates = estimates, draws = draws, ppc = ppc, model = model,
    family = family,
    method = paste0("full Bayesian hurdle model via brms/", backend,
                    " (level 2)"),
    config = list(level = 2L, backend = backend, chains = chains,
                  iter = iter, warmup = warmup, seed = seed,
                  conf = conf, priors = prior_note,
                  limitation = paste0(
                    "Level 2: MCMC posterior conditional on the ",
                    "declared priors and hurdle family; check R-hat/",
                    "ESS and the PPC table before reporting. ",
                    "Wrapper pending real-fit validation where ",
                    "brms/Stan are installed."))),
    class = "biblio_bayes_citations")
}

#' Print a biblio_bayes_citations object
#' @param x A `biblio_bayes_citations` object.
#' @param ... Unused.
#' @return `x`, invisibly.
#' @export
print.biblio_bayes_citations <- function(x, ...) {
  cat("<biblio_bayes_citations level 2>", x$method, "\n")
  print(x$estimates, row.names = FALSE)
  cat("Posterior predictive checks:\n")
  print(x$ppc, row.names = FALSE)
  invisible(x)
}

#' Summarize a biblio_bayes_citations object
#' @param object A `biblio_bayes_citations` object.
#' @param ... Unused.
#' @return The estimates data frame (invisibly).
#' @export
summary.biblio_bayes_citations <- function(object, ...) {
  print(object)
  cat("Note:", object$config$limitation, "\n")
  invisible(object$estimates)
}

#' Multiple changepoints / trend decomposition via Rbeast or mcp
#' (item 68, full form, level 2)
#'
#' Level-2 complement of [biblio_bayes_changepoint()] (level 1: at
#' most one Poisson changepoint, exact grid). `engine = "Rbeast"`
#' calls `Rbeast::beast()` (Bayesian ensemble trend/seasonality
#' decomposition with changepoint probabilities) on the annual
#' series; `engine = "mcp"` fits a piecewise model with
#' `mcp::mcp()` (default two segments with separate intercepts, i.e.
#' one changepoint with full MCMC; supply `model` for more segments
#' or slopes). Both engines are Suggests-only.
#'
#' **Validation status (declared):** `Rbeast`/`mcp` were not
#' available in the environment where this wrapper was written, so
#' input validation and the clear missing-engine error are tested,
#' but a real fit is **pending validation on a machine with the
#' engine installed**. Extraction of changepoint probabilities is
#' guarded: if the fitted object's structure does not expose them,
#' the raw fit is returned with `changepoint = NULL` and a warning --
#' probabilities are never fabricated. The wrapper never falls back
#' to the level-1 grid silently.
#' @param x Annual counts: numeric vector, data frame with
#'   `year`/`count`, or `biblio_project` (as in
#'   [biblio_bayes_changepoint()]).
#' @param years Optional year labels for numeric `x`.
#' @param engine `"Rbeast"` or `"mcp"`.
#' @param model Optional `mcp` model list (engine `"mcp"` only).
#' @param seed Optional seed passed to the engine when supported.
#' @param ... Further arguments to the engine.
#' @return A `biblio_bayes_changepoint_full` object: `changepoint`
#'   table (year, probability) or `NULL` (declared), the raw `fit`,
#'   `years`/`counts`, and `config` with the declared limitation.
#' @export
#' @examples
#' counts <- c(8, 9, 11, 10, 24, 27, 25, 29, 26, 28)
#' ## Without Rbeast/mcp this stops with a clear error (declared):
#' tryCatch(
#'   biblio_bayes_changepoint_full(counts, years = 2016:2025),
#'   error = function(e) conditionMessage(e))
biblio_bayes_changepoint_full <- function(
    x, years = NULL, engine = c("Rbeast", "mcp"), model = NULL,
    seed = NULL, ...) {
  engine <- match.arg(engine)
  if (inherits(x, "biblio_project")) {
    yy <- x$works$year; yy <- yy[is.finite(yy)]
    if (!length(yy)) stop("No finite years in x$works.", call. = FALSE)
    years <- seq(min(yy), max(yy))
    counts <- as.numeric(table(factor(yy, levels = years)))
  } else if (is.data.frame(x)) {
    if (!all(c("year", "count") %in% names(x)))
      stop("Data-frame `x` needs `year` and `count` columns.",
           call. = FALSE)
    o <- order(x$year); years <- x$year[o]
    counts <- as.numeric(x$count[o])
  } else {
    counts <- as.numeric(x)
    if (is.null(years)) years <- seq_along(counts)
  }
  if (length(counts) != length(years) || length(counts) < 6L ||
      any(!is.finite(counts)) || any(counts < 0) ||
      any(diff(years) <= 0))
    stop("Need >= 6 finite non-negative counts with increasing years.",
         call. = FALSE)
  .bi_level2_missing(
    engine, "biblio_bayes_changepoint_full()",
    paste0("Install with install.packages(\"", engine, "\")."))
  cp_table <- NULL
  if (engine == "Rbeast") {
    fit <- Rbeast::beast(counts, season = "none", ...)
    ## Rbeast expõe probabilidades de changepoint de tendência em
    ## fit$trend$cpPr (versões recentes); extração guardada.
    cp_pr <- tryCatch(fit$trend$cpPr, error = function(e) NULL)
    if (!is.null(cp_pr) && length(cp_pr) == length(counts)) {
      cp_table <- data.frame(year = years,
                             probability = as.numeric(cp_pr),
                             stringsAsFactors = FALSE)
    } else {
      warning("Rbeast fit did not expose trend changepoint ",
              "probabilities at fit$trend$cpPr; returning the raw ",
              "fit with changepoint = NULL (nothing fabricated). ",
              "Pending validation with Rbeast installed.",
              call. = FALSE)
    }
  } else {
    d <- data.frame(year = years, count = counts)
    if (is.null(model))
      model <- list(count ~ 1, ~ 1)
    ## mcp exige par_x nomeando a variavel do eixo (default "x");
    ## sem isso aborta (validacao PC Fase H). Respeita par_x do usuario.
    dots <- list(...)
    if (is.null(dots$par_x)) dots$par_x <- "year"
    fit <- do.call(mcp::mcp, c(list(model, data = d), dots))
    cp_draws <- tryCatch({
      mp <- fit$mcmc_post
      if (is.data.frame(mp) || is.matrix(mp)) mp[, "cp_1"]
      else if (is.list(mp) && length(mp))
        unlist(lapply(mp, function(z)
          if (is.data.frame(z) || is.matrix(z)) z[, "cp_1"] else z$cp_1))
      else mp$cp_1
    }, error = function(e) NULL)
    if (!is.null(cp_draws) && length(cp_draws)) {
      tab <- table(round(cp_draws))
      cp_table <- data.frame(
        year = as.numeric(names(tab)),
        probability = as.numeric(tab) / sum(tab),
        stringsAsFactors = FALSE)
    } else {
      warning("mcp fit did not expose cp_1 draws; returning the raw ",
              "fit with changepoint = NULL (nothing fabricated). ",
              "Pending validation with mcp installed.", call. = FALSE)
    }
  }
  structure(list(
    changepoint = cp_table, fit = fit, years = years, counts = counts,
    config = list(level = 2L, engine = engine, seed = seed,
                  limitation = paste0(
                    "Level 2 via ", engine, " (Suggests). Wrapper ",
                    "pending real-fit validation where ", engine,
                    " is installed; changepoint probabilities are ",
                    "reported only when the engine exposes them."))),
    class = "biblio_bayes_changepoint_full")
}

#' Print a biblio_bayes_changepoint_full object
#' @param x A `biblio_bayes_changepoint_full` object.
#' @param ... Unused.
#' @return `x`, invisibly.
#' @export
print.biblio_bayes_changepoint_full <- function(x, ...) {
  cat("<biblio_bayes_changepoint_full level 2> engine:",
      x$config$engine, "\n")
  if (!is.null(x$changepoint)) print(x$changepoint, row.names = FALSE)
  else cat("changepoint probabilities not exposed by the engine fit ",
           "(see config$limitation)\n", sep = "")
  invisible(x)
}
