## Fase E (itens 55-63): modulo boot -- incerteza e robustez.
## Implementacao propria em R puro (sem Imports novos; o pacote `boot`
## nao e necessario). Intervalos BCa com aceleracao jackknife, percentil,
## delete-d jackknife/subamostragem (intervalos de estabilidade estilo
## Leiden), bootstrap estratificado e por cluster. Sementes sempre
## explicitas e o estado do RNG do usuario e preservado.

.bi_boot_check_B <- function(B) {
  if (length(B) != 1L || !is.finite(B) || B < 50)
    stop("`B` must be a single number >= 50 (use >= 999 for reporting).",
         call. = FALSE)
  as.integer(B)
}

## Gera B vetores de indices de reamostragem sobre 1..n.
## engine: "bca"/"percentile" (bootstrap classico, com reposicao),
## "stratified" (com reposicao dentro de estratos), "cluster" (reamostra
## clusters inteiros), "subsample"/"jackknife_delete_d" (sem reposicao,
## retendo `fraction` das observacoes -- delete-(1-fraction) jackknife).
.bi_resample_indices <- function(n, B, engine, strata = NULL,
                                 cluster = NULL, fraction = 0.9) {
  if (engine %in% c("subsample", "jackknife_delete_d")) {
    if (length(fraction) != 1L || !is.finite(fraction) ||
        fraction <= 0 || fraction >= 1)
      stop("`fraction` (retained share) must lie in (0, 1).", call. = FALSE)
    m <- max(2L, floor(fraction * n))
    return(replicate(B, sort(sample.int(n, m)), simplify = FALSE))
  }
  if (engine == "stratified") {
    if (is.null(strata) || length(strata) != n)
      stop("`engine = \"stratified\"` needs `strata` of length n.",
           call. = FALSE)
    groups <- split(seq_len(n), strata)
    return(replicate(B, unlist(lapply(groups, function(g)
      sample(g, length(g), replace = TRUE)), use.names = FALSE),
      simplify = FALSE))
  }
  if (engine == "cluster") {
    if (is.null(cluster) || length(cluster) != n)
      stop("`engine = \"cluster\"` needs `cluster` of length n.",
           call. = FALSE)
    groups <- split(seq_len(n), cluster)
    k <- length(groups)
    if (k < 2L) stop("Need at least 2 clusters.", call. = FALSE)
    return(replicate(B, unlist(groups[sample.int(k, k, replace = TRUE)],
                               use.names = FALSE), simplify = FALSE))
  }
  replicate(B, sample.int(n, n, replace = TRUE), simplify = FALSE)
}

## Intervalos a partir das replicas. Para bootstrap (com reposicao):
## percentil e BCa (aceleracao via jackknife leave-one-out fornecido).
## Para delete-d/subamostragem: intervalo de estabilidade = percentis da
## distribuicao das replicas (leitura Leiden), e SE reescalado pela
## formula delete-d: sqrt(((n-m)/m) * B/(B-1) * var) -- declarado.
.bi_boot_intervals <- function(estimate, reps, conf, engine, n = NULL,
                               fraction = NULL, jack = NULL) {
  reps <- reps[is.finite(reps)]
  B <- length(reps)
  if (!B || !is.finite(estimate))
    return(list(se = NA_real_, bias = NA_real_,
                lo = rep(NA_real_, length(conf)),
                hi = rep(NA_real_, length(conf)), method = "none"))
  bias <- mean(reps) - estimate
  if (engine %in% c("subsample", "jackknife_delete_d")) {
    m <- max(2L, floor(fraction * n))
    se <- sqrt(max(0, (n - m) / m) * stats::var(reps))
    qs <- lapply(conf, function(cf) {
      a <- (1 - cf) / 2
      stats::quantile(reps, c(a, 1 - a), names = FALSE, type = 7)
    })
    return(list(se = se, bias = bias,
                lo = vapply(qs, `[`, numeric(1L), 1L),
                hi = vapply(qs, `[`, numeric(1L), 2L),
                method = "stability (delete-d percentile)"))
  }
  se <- stats::sd(reps)
  if (engine == "bca" && !is.null(jack) && length(jack) >= 3L &&
      all(is.finite(jack))) {
    prop <- mean(reps < estimate)
    prop <- min(max(prop, 1 / (2 * B)), 1 - 1 / (2 * B))
    z0 <- stats::qnorm(prop)
    d <- mean(jack) - jack
    denom <- 6 * (sum(d^2))^1.5
    acc <- if (denom > 0) sum(d^3) / denom else 0
    qs <- lapply(conf, function(cf) {
      a <- (1 - cf) / 2
      z <- stats::qnorm(c(a, 1 - a))
      adj <- stats::pnorm(z0 + (z0 + z) / (1 - acc * (z0 + z)))
      adj <- pmin(pmax(adj, 0), 1)
      stats::quantile(reps, adj, names = FALSE, type = 7)
    })
    return(list(se = se, bias = bias,
                lo = vapply(qs, `[`, numeric(1L), 1L),
                hi = vapply(qs, `[`, numeric(1L), 2L), method = "BCa"))
  }
  qs <- lapply(conf, function(cf) {
    a <- (1 - cf) / 2
    stats::quantile(reps, c(a, 1 - a), names = FALSE, type = 7)
  })
  list(se = se, bias = bias,
       lo = vapply(qs, `[`, numeric(1L), 1L),
       hi = vapply(qs, `[`, numeric(1L), 2L), method = "percentile")
}

.bi_boot_object <- function(estimate, replicates, engine, B, seed, conf,
                            n, fraction = NULL, jack = NULL,
                            statistic_label = "", extra = list()) {
  terms <- names(estimate)
  if (is.null(terms)) terms <- paste0("theta", seq_along(estimate))
  replicates <- as.matrix(replicates)
  colnames(replicates) <- terms
  rows <- lapply(seq_along(estimate), function(j) {
    iv <- .bi_boot_intervals(estimate[j], replicates[, j], conf, engine,
                             n = n, fraction = fraction,
                             jack = if (is.null(jack)) NULL else jack[, j])
    row <- data.frame(term = terms[j], estimate = unname(estimate[j]),
                      se = iv$se, bias = iv$bias,
                      n_replicates = sum(is.finite(replicates[, j])),
                      interval_method = iv$method,
                      stringsAsFactors = FALSE)
    for (k in seq_along(conf)) {
      lab <- sprintf("%02d", round(100 * conf[k]))
      row[[paste0("ci", lab, "_lo")]] <- iv$lo[k]
      row[[paste0("ci", lab, "_hi")]] <- iv$hi[k]
    }
    row
  })
  estimates <- do.call(rbind, rows); rownames(estimates) <- NULL
  structure(c(list(estimates = estimates,
                   replicates = replicates,
                   config = list(engine = engine, B = B, seed = seed,
                                 conf = conf, n = n, fraction = fraction,
                                 statistic = statistic_label)),
              extra),
            class = "biblio_boot")
}

#' Print a biblio_boot object
#' @param x A `biblio_boot` object.
#' @param ... Unused.
#' @return `x`, invisibly.
#' @export
print.biblio_boot <- function(x, ...) {
  cfg <- x$config
  cat("<biblio_boot>", cfg$statistic, "| engine:", cfg$engine,
      "| B =", cfg$B, "| n =", cfg$n,
      if (!is.null(cfg$seed)) paste0("| seed = ", cfg$seed), "\n")
  print(x$estimates, row.names = FALSE)
  invisible(x)
}

#' Summarize a biblio_boot object
#' @param object A `biblio_boot` object.
#' @param ... Unused.
#' @return The estimates data frame (invisibly), after printing it with
#'   the resampling configuration.
#' @export
summary.biblio_boot <- function(object, ...) {
  print(object)
  invisible(object$estimates)
}

#' Plot bootstrap intervals (base graphics)
#'
#' Dot-whisker plot of the estimates and the widest confidence/stability
#' interval in the object. A `ggplot2` `autoplot()` method and
#' `biblio_table()` method arrive with the tables/figures phase; this
#' base-graphics method has no extra dependency.
#' @param x A `biblio_boot` object.
#' @param ... Passed to [graphics::plot()].
#' @return `x`, invisibly.
#' @export
plot.biblio_boot <- function(x, ...) {
  e <- x$estimates
  lo_cols <- grep("^ci[0-9]+_lo$", names(e), value = TRUE)
  hi_cols <- sub("_lo$", "_hi", lo_cols)
  k <- length(lo_cols)
  lo <- e[[lo_cols[k]]]; hi <- e[[hi_cols[k]]]
  ok <- is.finite(e$estimate) & is.finite(lo) & is.finite(hi)
  e <- e[ok, , drop = FALSE]; lo <- lo[ok]; hi <- hi[ok]
  if (!nrow(e)) stop("No finite estimates/intervals to plot.", call. = FALSE)
  graphics::plot(e$estimate, seq_len(nrow(e)),
                 xlim = range(c(lo, hi, e$estimate)),
                 yaxt = "n", ylab = "", xlab = "estimate",
                 main = x$config$statistic, ...)
  graphics::axis(2, at = seq_len(nrow(e)), labels = e$term, las = 1)
  graphics::segments(lo, seq_len(nrow(e)), hi, seq_len(nrow(e)))
  graphics::points(e$estimate, seq_len(nrow(e)), pch = 19)
  invisible(x)
}

#' Resampling engine for bibliometric statistics (item 55)
#'
#' Flexible native resampling engine (pure R, no new dependency; the
#' `boot` package is not required). `statistic` receives a vector of row
#' indices into `1:n` and must return a named numeric vector; it is
#' evaluated on the full sample and on each resample. Engines:
#' `"bca"` (classical bootstrap with BCa intervals; acceleration from a
#' leave-one-out jackknife, grouped into at most 200 blocks when
#' `n > 200`, declared in the result), `"percentile"`, `"stratified"`
#' (resample within `strata`, percentile intervals), `"cluster"`
#' (resample whole `cluster`s), and `"jackknife_delete_d"` /
#' `"subsample"` (retain `fraction` of the observations without
#' replacement; intervals are Leiden-style stability intervals -- the
#' percentiles of the replicate distribution -- with the delete-d
#' rescaled standard error; these are the recommended engines for
#' threshold statistics and small samples, where the naive bootstrap is
#' not ideal). `seed` is explicit and the user's RNG state is preserved.
#' `cores > 1` uses `parallel::mclapply` on Unix-like systems (ignored
#' with a warning elsewhere); replicate indices are generated before
#' parallel evaluation, so results are identical for any `cores`.
#'
#' Interval coverage was checked by simulation under known truth
#' (400 replicates, `B = 999`; NEWS 0.4.0.9005): BCa 95% intervals for
#' the mean of lognormal citation-like counts covered 0.91 (`n = 30`,
#' sdlog 0.8), 0.92 (`n = 100`, sdlog 0.8), 0.84 (`n = 30`, sdlog 1.2)
#' and 0.89 (`n = 100`, sdlog 1.2) -- undercoverage under strong skew,
#' declared, not hidden; `transform = "log"` improves it (0.91 at
#' `n = 30`, sdlog 1.2) but does not fully restore nominal coverage.
#' For a proportion (`p = 0.3`) BCa covered 0.97/0.96 (`n = 50/200`).
#' Stratified-bootstrap MNCS intervals were conservative (coverage
#' 1.00 at `n = 200/800`, 200 replicates). Read small-sample skewed
#' intervals as stability statements.
#'
#' @param statistic Function of an index vector returning named numeric.
#' @param n Number of observations the indices refer to.
#' @param B Number of replicates (>= 50; >= 999 recommended).
#' @param engine Resampling engine (see Details).
#' @param strata Stratum labels of length `n` (engine `"stratified"`).
#' @param cluster Cluster labels of length `n` (engine `"cluster"`).
#' @param fraction Retained share for delete-d/subsample engines.
#' @param seed Explicit seed, or `NULL`.
#' @param conf Confidence levels for intervals.
#' @param transform `"none"` (default) or `"log"`: intervals computed
#'   on the log scale and back-transformed (estimates/replicates stay
#'   on the original scale; requires positive estimate and replicates).
#'   Recommended for strongly right-skewed positive statistics such as
#'   mean citations, where plain BCa undercovers (see coverage note).
#' @param cores Parallel cores (Unix only).
#' @return A `biblio_boot` object: `estimates` (term, estimate, empirical
#'   SE, estimated bias, intervals per `conf`, interval method),
#'   `replicates` matrix and `config` metadata.
#' @export
#' @examples
#' set.seed(1); cit <- rpois(80, 12)
#' biblio_boot(function(i) c(mean_citations = mean(cit[i])), n = 80,
#'             B = 499, seed = 42)
#' biblio_boot(function(i) c(median_citations = median(cit[i])), n = 80,
#'             B = 499, engine = "jackknife_delete_d", fraction = 0.9,
#'             seed = 42)
biblio_boot <- function(statistic, n, B = 999,
                        engine = c("bca", "percentile", "stratified",
                                   "cluster", "jackknife_delete_d",
                                   "subsample"),
                        strata = NULL, cluster = NULL, fraction = 0.9,
                        seed = NULL, conf = c(0.90, 0.95), cores = 1L,
                        transform = c("none", "log")) {
  engine <- match.arg(engine); transform <- match.arg(transform)
  B <- .bi_boot_check_B(B)
  if (length(n) != 1L || !is.finite(n) || n < 3)
    stop("`n` must be a single number >= 3.", call. = FALSE)
  n <- as.integer(n)
  if (any(conf <= 0 | conf >= 1)) stop("`conf` must lie in (0, 1).",
                                       call. = FALSE)
  sr <- .bi_rng_get(); on.exit(.bi_rng_set(sr), add = TRUE)
  if (!is.null(seed)) set.seed(seed)
  estimate <- statistic(seq_len(n))
  if (!is.numeric(estimate) || !length(estimate))
    stop("`statistic` must return a non-empty numeric vector.",
         call. = FALSE)
  idx <- .bi_resample_indices(n, B, engine, strata, cluster, fraction)
  run <- function(ii) {
    v <- tryCatch(statistic(ii), error = function(e) NULL)
    if (is.null(v) || length(v) != length(estimate))
      return(rep(NA_real_, length(estimate)))
    as.numeric(v)
  }
  reps <- if (cores > 1L && .Platform$OS.type == "unix") {
    parallel::mclapply(idx, run, mc.cores = cores)
  } else {
    if (cores > 1L)
      warning("`cores > 1` needs a Unix-like system; running serially.",
              call. = FALSE)
    lapply(idx, run)
  }
  replicates <- do.call(rbind, reps)
  jack <- NULL; jack_note <- NULL
  if (engine == "bca") {
    blocks <- if (n <= 200L) as.list(seq_len(n))
              else split(sample.int(n), rep(seq_len(200L), length.out = n))
    jack <- do.call(rbind, lapply(blocks, function(drop)
      run(setdiff(seq_len(n), drop))))
    if (n > 200L) jack_note <- "grouped jackknife (200 blocks)"
  }
  if (transform == "log") {
    if (any(estimate <= 0) || any(replicates <= 0, na.rm = TRUE))
      stop("`transform = \"log\"` needs positive estimate/replicates.",
           call. = FALSE)
    out <- .bi_boot_object(log(estimate), log(replicates), engine, B,
                           seed, conf, n,
                           fraction = if (engine %in% c("subsample",
                                                        "jackknife_delete_d"))
                             fraction else NULL,
                           jack = if (is.null(jack)) NULL else log(jack),
                           statistic_label = "custom statistic (log scale)")
    e <- out$estimates
    e$estimate <- exp(e$estimate)
    for (cl in grep("^ci[0-9]+_(lo|hi)$", names(e), value = TRUE))
      e[[cl]] <- exp(e[[cl]])
    e$se <- apply(replicates, 2, stats::sd, na.rm = TRUE)
    e$bias <- colMeans(replicates, na.rm = TRUE) - estimate
    out$estimates <- e; out$replicates <- replicates
    out$config$transform <- "log"
    return(out)
  }
  .bi_boot_object(estimate, replicates, engine, B, seed, conf, n,
                  fraction = if (engine %in% c("subsample",
                                               "jackknife_delete_d"))
                    fraction else NULL,
                  jack = jack, statistic_label = "custom statistic",
                  extra = list(jackknife = jack_note))
}

## --- helpers para os wrappers sobre biblio_project -----------------------

.bi_boot_works <- function(x) {
  x <- .bi_frontier_project(x)
  if (!nrow(x$works)) stop("`x$works` is empty.", call. = FALSE)
  x
}

.bi_subset_project <- function(x, idx) {
  y <- x
  y$works <- x$works[idx, , drop = FALSE]
  keep_ids <- unique(y$works$work_id)
  if (!is.null(y$authorships) && nrow(y$authorships))
    y$authorships <- y$authorships[y$authorships$work_id %in% keep_ids, ,
                                   drop = FALSE]
  if (!is.null(y$keywords) && nrow(y$keywords))
    y$keywords <- y$keywords[y$keywords$work_id %in% keep_ids, ,
                             drop = FALSE]
  y
}

## Estatisticas de impacto/percentil sobre um subconjunto de obras,
## recomputando as medias de estrato e os creditos de empate dentro da
## replica (nunca reutilizando os valores da amostra completa).
.bi_impact_stats <- function(w, idx, stratum_code, group_code = NULL,
                             group_levels = NULL, indicators,
                             percentiles, oa_col) {
  cit <- as.numeric(w$cited_by_count[idx]); cit[is.na(cit)] <- 0
  sc <- stratum_code[idx]
  expected <- stats::ave(cit, sc, FUN = mean)
  mncs <- ifelse(expected > 0, cit / expected, NA_real_)
  pp <- lapply(percentiles, function(p) {
    credit <- numeric(length(cit))
    for (ii in split(seq_along(cit), sc))
      credit[ii] <- .bi_pp_credit(cit[ii], p)
    credit
  })
  names(pp) <- vapply(percentiles, .bi_pp_name, character(1L))
  oa <- if (!is.null(oa_col)) as.numeric(w[[oa_col]][idx]) else NULL
  summarize <- function(sel, prefix) {
    out <- c()
    if ("mncs" %in% indicators) out[paste0(prefix, "mncs")] <-
      mean(mncs[sel], na.rm = TRUE)
    if ("fwci" %in% indicators) out[paste0(prefix, "fwci")] <-
      mean(mncs[sel], na.rm = TRUE)
    if ("geomean" %in% indicators) out[paste0(prefix, "geomean_norm")] <-
      exp(mean(log((cit[sel] + 1) / (expected[sel] + 1))))
    for (nm in names(pp))
      out[paste0(prefix, nm)] <- mean(pp[[nm]][sel])
    if (!is.null(oa)) out[paste0(prefix, "oa_rate")] <- mean(oa[sel],
                                                             na.rm = TRUE)
    out
  }
  out <- summarize(seq_along(cit), "")
  if (!is.null(group_code)) {
    gc <- group_code[idx]
    for (g in group_levels)
      out <- c(out, summarize(which(gc == g), paste0(g, "::")))
  }
  out
}

.bi_stratum_code <- function(w, strata) {
  if (is.null(strata)) return(rep(1L, nrow(w)))
  as.integer(interaction(w[, strata, drop = FALSE], drop = TRUE,
                         lex.order = TRUE))
}

#' Bootstrap uncertainty for normalized impact indicators (item 56)
#'
#' Resamples works (stratified by `strata`, default publication year, so
#' each replicate preserves the stratum composition) and recomputes the
#' stratum reference means inside every replicate. Indicators: MNCS,
#' FWCI (declared identical to MNCS here -- the corpus itself is the
#' reference set, unlike Scopus FWCI), and the normalized geometric mean
#' `exp(mean(log((c + 1) / (expected + 1))))`. With
#' `engine = "jackknife_delete_d"` the intervals are Leiden-style
#' stability intervals (delete-10% by default); with `"bca"`/`"percentile"`
#' they are frequentist bootstrap intervals -- confronting both is the
#' intended use. `by` adds one term set per group (column of `x$works`).
#' @param x A `biblio_project`.
#' @param by Optional grouping column of `x$works`.
#' @param strata Normalization/resampling strata columns, or `NULL`.
#' @param indicators Any of `"mncs"`, `"fwci"`, `"geomean"`.
#' @param B,engine,fraction,seed,conf,cores See [biblio_boot()].
#' @return A `biblio_boot` object.
#' @export
#' @examples
#' x <- as_biblio_project(example_biblio())
#' biblio_boot_impact(x, B = 199, seed = 1)
#' biblio_boot_impact(x, engine = "jackknife_delete_d", B = 199, seed = 1)
biblio_boot_impact <- function(x, by = NULL, strata = "year",
                               indicators = c("mncs", "geomean"),
                               B = 999,
                               engine = c("stratified", "bca", "percentile",
                                          "jackknife_delete_d",
                                          "subsample", "cluster"),
                               fraction = 0.9, seed = NULL,
                               conf = c(0.90, 0.95), cores = 1L) {
  x <- .bi_boot_works(x)
  engine <- match.arg(engine)
  indicators <- match.arg(indicators, c("mncs", "fwci", "geomean"),
                          several.ok = TRUE)
  w <- x$works
  if (!is.null(strata) && !all(strata %in% names(w)))
    stop("`strata` must name columns of x$works.", call. = FALSE)
  if (!is.null(by) && !by %in% names(w))
    stop("`by` must name a column of x$works.", call. = FALSE)
  strata_vec <- .bi_stratum_code(w, strata)
  group_code <- if (is.null(by)) NULL else as.character(w[[by]])
  group_levels <- if (is.null(by)) NULL
                  else sort(unique(group_code[!is.na(group_code) &
                                              nzchar(group_code)]))
  stat <- function(idx) .bi_impact_stats(w, idx, strata_vec, group_code,
                                         group_levels, indicators,
                                         numeric(), NULL)
  out <- biblio_boot(stat, nrow(w), B = B,
                     engine = if (engine == "stratified") "stratified"
                              else engine,
                     strata = strata_vec, fraction = fraction, seed = seed,
                     conf = conf, cores = cores)
  out$config$statistic <- "normalized impact (MNCS/geomean)"
  out
}

#' Bootstrap uncertainty for top-percentile and open-access rates (item 57)
#'
#' PP(top x%) with the fractional tie credit of [leiden_indicators()]
#' recomputed inside every replicate (ties are re-split each time, never
#' frozen from the full sample), plus the open-access rate when an
#' `oa_column` (0/1 or logical) exists in `x$works`. Default engine is
#' the stratified bootstrap; `"jackknife_delete_d"` gives delete-10%
#' stability intervals.
#' @param x A `biblio_project`.
#' @param percentiles Top fractions, e.g. `c(0.10, 0.01)`.
#' @param oa_column Optional 0/1/logical column of `x$works`.
#' @param by,strata,B,engine,fraction,seed,conf,cores See
#'   [biblio_boot_impact()] and [biblio_boot()].
#' @return A `biblio_boot` object.
#' @export
#' @examples
#' x <- as_biblio_project(example_biblio())
#' biblio_boot_percentiles(x, B = 199, seed = 1)
biblio_boot_percentiles <- function(x, percentiles = c(0.10, 0.01),
                                    oa_column = NULL, by = NULL,
                                    strata = "year", B = 999,
                                    engine = c("stratified", "bca",
                                               "percentile",
                                               "jackknife_delete_d",
                                               "subsample", "cluster"),
                                    fraction = 0.9, seed = NULL,
                                    conf = c(0.90, 0.95), cores = 1L) {
  x <- .bi_boot_works(x)
  engine <- match.arg(engine)
  w <- x$works
  if (any(percentiles <= 0 | percentiles >= 1))
    stop("`percentiles` must lie in (0, 1).", call. = FALSE)
  if (!is.null(oa_column) && !oa_column %in% names(w))
    stop("`oa_column` must name a column of x$works.", call. = FALSE)
  if (!is.null(strata) && !all(strata %in% names(w)))
    stop("`strata` must name columns of x$works.", call. = FALSE)
  if (!is.null(by) && !by %in% names(w))
    stop("`by` must name a column of x$works.", call. = FALSE)
  strata_vec <- .bi_stratum_code(w, strata)
  group_code <- if (is.null(by)) NULL else as.character(w[[by]])
  group_levels <- if (is.null(by)) NULL
                  else sort(unique(group_code[!is.na(group_code) &
                                              nzchar(group_code)]))
  stat <- function(idx) .bi_impact_stats(w, idx, strata_vec, group_code,
                                         group_levels, character(),
                                         percentiles, oa_column)
  out <- biblio_boot(stat, nrow(w), B = B, engine = engine,
                     strata = strata_vec, fraction = fraction, seed = seed,
                     conf = conf, cores = cores)
  out$config$statistic <- "PP(top x%) / OA rate"
  out
}

.bi_author_indices <- function(cit) {
  cit <- sort(as.numeric(cit), decreasing = TRUE)
  cit[is.na(cit)] <- 0
  h <- max(c(0L, which(cit >= seq_along(cit))))
  g <- max(c(0L, which(cumsum(cit) >= seq_along(cit)^2)))
  e <- if (h > 0L) sqrt(max(0, sum(cit[seq_len(h)]) - h^2)) else 0
  c(h_index = h, g_index = g, e_index = e)
}

#' Subsampling stability for author h/g/e indices (item 58)
#'
#' h-type indices are threshold statistics: the naive bootstrap is
#' degenerate for them, so this uses m-out-of-n subsampling /
#' delete-d jackknife over the author's works (retaining `fraction`,
#' default 80%) and reports stability intervals. Warns for authors with
#' Note the declared downward bias: a subsample can never have a larger
#' h/g than the full record, so stability intervals sit at or below the
#' full-sample index -- read them as "how much the index drops when 20%
#' of the record is missing", not as a confidence interval for the
#' full-record value. Warns for authors with fewer than 10 works and
#' when no ORCID column identifies the author
#' (name-based `author_id`s may split/merge persons -- reconcile first
#' with [reconcile_pids()]).
#' @param x A `biblio_project`.
#' @param author_id Author(s) to evaluate; `NULL` = all authors with at
#'   least 3 works (declared cap: the 50 most productive).
#' @param B,fraction,seed,conf See [biblio_boot()].
#' @return A `biblio_boot` object with one term set per author.
#' @export
#' @examples
#' x <- as_biblio_project(example_biblio())
#' biblio_boot_author(x, B = 199, seed = 1)
biblio_boot_author <- function(x, author_id = NULL, B = 999,
                               fraction = 0.8, seed = NULL,
                               conf = c(0.90, 0.95)) {
  x <- .bi_boot_works(x)
  B <- .bi_boot_check_B(B)
  if (!nrow(x$authorships))
    stop("`x$authorships` is empty; no authors to evaluate.", call. = FALSE)
  cit_of <- stats::setNames(as.numeric(x$works$cited_by_count),
                            x$works$work_id)
  works_of <- split(as.character(x$authorships$work_id),
                    as.character(x$authorships$author_id))
  if (is.null(author_id)) {
    sizes <- lengths(works_of)
    author_id <- names(sort(sizes[sizes >= 3L], decreasing = TRUE))
    if (length(author_id) > 50L) {
      warning("Capping at the 50 most productive authors; pass ",
              "`author_id` to choose others.", call. = FALSE)
      author_id <- author_id[seq_len(50L)]
    }
  }
  if (!length(author_id))
    stop("No author with >= 3 works; pass `author_id` explicitly.",
         call. = FALSE)
  has_orcid <- any(c("orcid", "author_orcids") %in% names(x$authors)) ||
    "orcid" %in% names(x$authorships)
  if (!has_orcid)
    warning("No ORCID identification found; author_id may split/merge ",
            "persons. Consider reconcile_pids() first.", call. = FALSE)
  sr <- .bi_rng_get(); on.exit(.bi_rng_set(sr), add = TRUE)
  if (!is.null(seed)) set.seed(seed)
  estimates <- c(); reps <- list(); ns <- c()
  for (a in author_id) {
    cit <- unname(cit_of[works_of[[a]]])
    cit <- cit[is.finite(cit)]
    ns[a] <- length(cit)
    if (length(cit) < 10L)
      warning("Author ", a, " has only ", length(cit),
              " work(s); h/g/e stability intervals are fragile.",
              call. = FALSE)
    est <- .bi_author_indices(cit)
    names(est) <- paste0(a, "::", names(est))
    estimates <- c(estimates, est)
    idx <- .bi_resample_indices(length(cit), B, "subsample",
                                fraction = fraction)
    reps[[a]] <- do.call(rbind, lapply(idx, function(ii)
      .bi_author_indices(cit[ii])))
  }
  replicates <- do.call(cbind, reps)
  colnames(replicates) <- names(estimates)
  out <- .bi_boot_object(estimates, replicates, "subsample", B, seed, conf,
                         n = max(ns), fraction = fraction,
                         statistic_label = "author h/g/e (subsample)",
                         extra = list(n_works_by_author = ns))
  out
}

#' Resampling uncertainty for disruption indices (item 59)
#'
#' Two declared sources of uncertainty, kept separate: (i) sampling
#' variability -- citing works are resampled with replacement (duplicate
#' citers enter as distinct copies, so coupling counts are honest) and
#' DI1/DI5/DI*/DI# are recomputed via [disruption_suite()]; (ii)
#' truncation vulnerability -- a `ref_drop` share of each focal work's
#' references is removed at random per replicate (sensitivity, reported
#' in `reference_sensitivity`, not mixed into the bootstrap intervals).
#' @param x A `biblio_project` with `references`, or `NULL` with
#'   `citation_edges`.
#' @param focal_ids Focal works (default: as in [disruption_suite()]).
#' @param citation_edges Optional citing/cited edge data frame.
#' @param ref_drop Share of references dropped in the sensitivity arm.
#' @param B,seed,conf See [biblio_boot()].
#' @return A `biblio_boot` object with `reference_sensitivity` (mean/SD
#'   of each index under reference removal).
#' @export
#' @examples
#' e <- data.frame(citing_id = c("a", "b", "b", "c", "d", "f"),
#'                 cited_id = c("f", "f", "r1", "r1", "f", "r1"))
#' biblio_boot_disruption(focal_ids = "f", citation_edges = e,
#'                        B = 199, seed = 1)
biblio_boot_disruption <- function(x = NULL, focal_ids = NULL,
                                   citation_edges = NULL, ref_drop = 0.2,
                                   B = 999, seed = NULL,
                                   conf = c(0.90, 0.95)) {
  B <- .bi_boot_check_B(B)
  if (is.character(x) && is.null(focal_ids)) focal_ids <- x
  edges <- citation_edges
  if (is.null(edges) && inherits(x, "biblio_project")) edges <- x$references
  if (is.null(edges) || !all(c("citing_id", "cited_id") %in% names(edges)))
    stop("Supply a biblio_project with references, or `citation_edges`.",
         call. = FALSE)
  edges <- unique(data.frame(citing_id = as.character(edges$citing_id),
                             cited_id = as.character(edges$cited_id),
                             stringsAsFactors = FALSE))
  base <- suppressWarnings(disruption_suite(
    x = if (inherits(x, "biblio_project")) x else NULL,
    focal_ids = focal_ids, citation_edges = edges))
  focal_ids <- base$focal_id
  idx_names <- c("DI1", "DI5", "DI_star", "DI_hash")
  estimate <- unlist(lapply(focal_ids, function(f) {
    v <- as.numeric(base[base$focal_id == f, idx_names])
    stats::setNames(v, paste0(f, "::", idx_names))
  }))
  citers <- setdiff(unique(edges$citing_id), focal_ids)
  if (length(citers) < 3L)
    stop("Need at least 3 citing works to resample.", call. = FALSE)
  refs_of <- split(edges$cited_id, edges$citing_id)
  sr <- .bi_rng_get(); on.exit(.bi_rng_set(sr), add = TRUE)
  if (!is.null(seed)) set.seed(seed)
  run_edges <- function(ed) {
    out <- tryCatch(suppressWarnings(disruption_suite(
      focal_ids = focal_ids, citation_edges = ed)),
      error = function(e) NULL)
    if (is.null(out)) return(rep(NA_real_, length(estimate)))
    unlist(lapply(focal_ids, function(f)
      as.numeric(out[out$focal_id == f, idx_names])))
  }
  focal_edges <- edges[edges$citing_id %in% focal_ids, , drop = FALSE]
  replicates <- do.call(rbind, lapply(seq_len(B), function(b) {
    draw <- sample(citers, length(citers), replace = TRUE)
    copies <- lapply(seq_along(draw), function(k) {
      cited <- refs_of[[draw[k]]]
      if (!length(cited)) return(NULL)
      data.frame(citing_id = paste0(draw[k], "#", k), cited_id = cited,
                 stringsAsFactors = FALSE)
    })
    run_edges(rbind(focal_edges, do.call(rbind, copies)))
  }))
  sensitivity <- do.call(rbind, lapply(seq_len(B), function(b) {
    kept <- focal_edges[stats::runif(nrow(focal_edges)) > ref_drop, ,
                        drop = FALSE]
    run_edges(rbind(kept, edges[!edges$citing_id %in% focal_ids, ,
                                drop = FALSE]))
  }))
  sens <- data.frame(term = names(estimate),
                     ref_drop = ref_drop,
                     mean_under_drop = colMeans(sensitivity, na.rm = TRUE),
                     sd_under_drop = apply(sensitivity, 2, stats::sd,
                                           na.rm = TRUE),
                     stringsAsFactors = FALSE)
  .bi_boot_object(estimate, replicates, "percentile", B, seed, conf,
                  n = length(citers),
                  statistic_label = "disruption DI (citer bootstrap)",
                  extra = list(reference_sensitivity = sens))
}

#' Bootstrap uncertainty for diversity indices (item 60)
#'
#' Multinomial bootstrap over category counts (total held fixed):
#' Rao-Stirling Delta, true diversity, DIV/DIV* and Shannon entropy via
#' [interdisciplinarity_div()], recomputed per replicate. Categories
#' with expected count < 5 are flagged in `rare_categories` -- their
#' presence/absence across replicates drives much of the variability.
#' @param counts Named count vector/matrix, or a `biblio_project` (then
#'   `category`/`by` apply, as in [interdisciplinarity_div()]).
#' @param category,by,disparity,total_categories See
#'   [interdisciplinarity_div()].
#' @param B,seed,conf See [biblio_boot()].
#' @return A `biblio_boot` object with `rare_categories`.
#' @export
#' @examples
#' biblio_boot_diversity(c(physics = 40, biology = 35, sociology = 25),
#'                       B = 499, seed = 1)
biblio_boot_diversity <- function(counts, category = "source", by = NULL,
                                  disparity = NULL,
                                  total_categories = NULL, B = 999,
                                  seed = NULL, conf = c(0.90, 0.95)) {
  B <- .bi_boot_check_B(B)
  base <- interdisciplinarity_div(counts, by = by, category = category,
                                  disparity = disparity,
                                  total_categories = total_categories)
  ## recover the count matrix the same way interdisciplinarity_div does
  if (inherits(counts, "biblio_project")) {
    w <- counts$works
    cats <- as.character(w[[category]])
    units <- if (is.null(by)) rep("all", nrow(w)) else as.character(w[[by]])
    ok <- !is.na(cats) & nzchar(cats) & !is.na(units) & nzchar(units)
    tab <- table(units[ok], cats[ok])
    counts <- matrix(as.numeric(tab), nrow = nrow(tab),
                     dimnames = dimnames(tab))
  }
  if (is.data.frame(counts)) counts <- as.matrix(counts)
  if (is.numeric(counts) && is.null(dim(counts)))
    counts <- matrix(counts, nrow = 1L,
                     dimnames = list("all", names(counts) %||%
                                       paste0("cat", seq_along(counts))))
  stat_names <- c("rao_stirling", "true_diversity", "DIV", "DIV_star")
  shannon <- function(v) {
    p <- v[v > 0] / sum(v); -sum(p * log(p))
  }
  estimate <- unlist(lapply(seq_len(nrow(counts)), function(i) {
    v <- as.numeric(base[i, stat_names])
    stats::setNames(c(v, shannon(counts[i, ])),
                    paste0(rownames(counts)[i], "::",
                           c(stat_names, "shannon")))
  }))
  sr <- .bi_rng_get(); on.exit(.bi_rng_set(sr), add = TRUE)
  if (!is.null(seed)) set.seed(seed)
  replicates <- do.call(rbind, lapply(seq_len(B), function(b) {
    draw <- counts
    for (i in seq_len(nrow(counts))) {
      total <- sum(counts[i, ])
      if (total > 0)
        draw[i, ] <- as.numeric(stats::rmultinom(
          1L, total, counts[i, ] / total))
    }
    out <- tryCatch(interdisciplinarity_div(
      draw, disparity = disparity, total_categories = total_categories),
      error = function(e) NULL)
    if (is.null(out)) return(rep(NA_real_, length(estimate)))
    unlist(lapply(seq_len(nrow(counts)), function(i)
      c(as.numeric(out[i, stat_names]), shannon(draw[i, ]))))
  }))
  rare <- do.call(rbind, lapply(seq_len(nrow(counts)), function(i) {
    v <- counts[i, ]
    data.frame(unit = rownames(counts)[i], category = colnames(counts),
               count = as.numeric(v), rare = v < 5,
               stringsAsFactors = FALSE)
  }))
  .bi_boot_object(estimate, replicates, "percentile", B, seed, conf,
                  n = sum(counts),
                  statistic_label = "diversity (multinomial bootstrap)",
                  extra = list(rare_categories = rare[rare$rare, ,
                                                     drop = FALSE]))
}

.bi_ari <- function(a, b) {
  tab <- table(a, b); n <- sum(tab)
  if (n < 2L) return(NA_real_)
  choose2 <- function(v) v * (v - 1) / 2
  index <- sum(choose2(tab))
  expected <- sum(choose2(rowSums(tab))) * sum(choose2(colSums(tab))) /
    choose2(n)
  max_index <- (sum(choose2(rowSums(tab))) +
                sum(choose2(colSums(tab)))) / 2
  if (max_index == expected) return(1)
  (index - expected) / (max_index - expected)
}

#' Network stability under progressive subsampling (item 61)
#'
#' Subsamples works at each share in `fractions`, rebuilds the network
#' with the same engine as the published one, and measures (i) Spearman
#' correlation between replicate and full-sample centrality ranks over
#' common nodes, and (ii) community persistence as the adjusted Rand
#' index (ARI) between replicate and full-sample Louvain memberships
#' over common nodes -- a formal stability reading that does not rely
#' on Jaccard overlap (which misbehaves for small node sets).
#' @param x A `biblio_project`.
#' @param type Network type: `"coauthor"` or `"keyword"`.
#' @param fractions Retained shares of works (progressive).
#' @param B Replicates per fraction.
#' @param measure Centrality measure ranked.
#' @param seed,conf See [biblio_boot()].
#' @return A `biblio_boot` object; terms are `fraction::spearman_rank`
#'   and `fraction::community_ari`, estimates are replicate means.
#' @export
#' @examples
#' x <- as_biblio_project(example_biblio())
#' biblio_network_stability(x, fractions = c(0.7, 0.9), B = 19, seed = 1)
biblio_network_stability <- function(x, type = c("coauthor", "keyword"),
                                     fractions = c(0.5, 0.7, 0.9),
                                     B = 99,
                                     measure = c("degree", "strength",
                                                 "betweenness",
                                                 "pagerank"),
                                     seed = NULL, conf = c(0.90, 0.95)) {
  x <- .bi_boot_works(x)
  type <- match.arg(type); measure <- match.arg(measure)
  if (B < 10) stop("`B` must be >= 10 here.", call. = FALSE)
  if (any(fractions <= 0 | fractions >= 1))
    stop("`fractions` must lie in (0, 1).", call. = FALSE)
  g_full <- bibliographic_network(x, type)
  cen_full <- network_centrality(g_full)
  com_full <- network_communities(g_full)
  rank_full <- stats::setNames(rank(-cen_full[[measure]],
                                    ties.method = "average"),
                               cen_full$node)
  com_map <- stats::setNames(com_full$community, com_full$node)
  sr <- .bi_rng_get(); on.exit(.bi_rng_set(sr), add = TRUE)
  if (!is.null(seed)) set.seed(seed)
  n <- nrow(x$works)
  blocks <- lapply(fractions, function(fr) {
    m <- max(2L, floor(fr * n))
    do.call(rbind, lapply(seq_len(B), function(b) {
      idx <- sort(sample.int(n, m))
      y <- .bi_subset_project(x, idx)
      g <- bibliographic_network(y, type)
      if (!igraph::vcount(g)) return(c(NA_real_, NA_real_))
      cen <- network_centrality(g)
      common <- intersect(cen$node, names(rank_full))
      spear <- if (length(common) >= 3L)
        suppressWarnings(stats::cor(
          rank_full[common],
          rank(-cen[[measure]][match(common, cen$node)],
               ties.method = "average"), method = "spearman"))
        else NA_real_
      com <- network_communities(g)
      common_c <- intersect(com$node, names(com_map))
      ari <- if (length(common_c) >= 3L)
        .bi_ari(com_map[common_c],
                com$community[match(common_c, com$node)]) else NA_real_
      c(spear, ari)
    }))
  })
  replicates <- do.call(cbind, blocks)
  terms <- as.vector(vapply(fractions, function(fr)
    paste0(fr, "::", c("spearman_rank", "community_ari")),
    character(2L)))
  colnames(replicates) <- terms
  estimate <- colMeans(replicates, na.rm = TRUE)
  names(estimate) <- terms
  .bi_boot_object(estimate, replicates, "subsample", B, seed, conf, n = n,
                  fraction = fractions[length(fractions)],
                  statistic_label = paste0(type, " network stability (",
                                           measure, ")"),
                  extra = list(fractions = fractions))
}

#' Monte Carlo permutation tests for group comparisons (item 62)
#'
#' Permutation complement to [compare_groups()] and
#' [association_residuals()]. Two modes: (i) numeric -- `value` names a
#' column of `x$works` (e.g. `"cited_by_count"`); the statistic is the
#' between-group share of variance (eta-squared) for the omnibus test
#' plus pairwise mean differences, labels permuted `R` times;
#' (ii) entity -- `entity = "keyword"`/`"author"`; the statistic is the
#' chi-square of the group x entity table (top `max_entities` entities
#' by frequency, declared), work labels permuted. P-values use the
#' `(1 + exceedances) / (R + 1)` Monte Carlo correction; pairwise/entity
#' families get Holm adjustment. `R >= 999` is enforced for reporting
#' granularity (smaller values warn).
#' @param x A `biblio_project`.
#' @param groups Group label per work (length `nrow(x$works)`).
#' @param value Optional numeric column of `x$works`.
#' @param entity `"keyword"` or `"author"` when `value` is `NULL`.
#' @param max_entities Cap on entities in the chi-square table.
#' @param R Number of permutations.
#' @param seed Explicit seed, or `NULL`.
#' @return A data frame: test, statistic, p_value, p_holm (within
#'   family), R, seed; class `biblio_perm`.
#' @export
#' @examples
#' x <- as_biblio_project(example_biblio())
#' g <- ifelse(x$works$year >= 2021, "recent", "older")
#' biblio_perm_groups(x, g, value = "cited_by_count", R = 999, seed = 1)
#' biblio_perm_groups(x, g, entity = "keyword", R = 999, seed = 1)
biblio_perm_groups <- function(x, groups, value = NULL,
                               entity = c("keyword", "author"),
                               max_entities = 30L, R = 999, seed = NULL) {
  x <- .bi_boot_works(x)
  entity <- match.arg(entity)
  n <- nrow(x$works)
  if (length(groups) != n)
    stop("`groups` must have one label per work.", call. = FALSE)
  groups <- as.character(groups)
  if (anyNA(groups) || length(unique(groups)) < 2L)
    stop("`groups` needs >= 2 non-missing levels.", call. = FALSE)
  if (R < 999)
    warning("`R < 999`: p-value granularity is coarse; use R >= 999 ",
            "for reporting.", call. = FALSE)
  sr <- .bi_rng_get(); on.exit(.bi_rng_set(sr), add = TRUE)
  if (!is.null(seed)) set.seed(seed)
  perm_p <- function(observed, null_stats) {
    (1 + sum(null_stats >= observed, na.rm = TRUE)) /
      (1 + sum(is.finite(null_stats)))
  }
  rows <- list()
  if (!is.null(value)) {
    if (!value %in% names(x$works))
      stop("`value` must name a column of x$works.", call. = FALSE)
    v <- as.numeric(x$works[[value]])
    ok <- is.finite(v); v <- v[ok]; g <- groups[ok]
    eta2 <- function(vv, gg) {
      grand <- mean(vv)
      ss_tot <- sum((vv - grand)^2)
      if (ss_tot <= 0) return(0)
      ss_bet <- sum(tapply(vv, gg, function(z)
        length(z) * (mean(z) - grand)^2))
      ss_bet / ss_tot
    }
    obs <- eta2(v, g)
    null <- replicate(R, eta2(v, sample(g)))
    rows[[length(rows) + 1L]] <- data.frame(
      test = paste0("omnibus eta2 (", value, ")"), statistic = obs,
      p_value = perm_p(obs, null), family = "omnibus",
      stringsAsFactors = FALSE)
    lev <- sort(unique(g))
    if (length(lev) >= 2L) {
      pairs <- utils::combn(lev, 2L, simplify = FALSE)
      pair_rows <- lapply(pairs, function(pr) {
        sel <- g %in% pr
        stat <- function(gg) abs(mean(v[sel][gg == pr[1]]) -
                                 mean(v[sel][gg == pr[2]]))
        o <- stat(g[sel])
        nl <- replicate(R, stat(sample(g[sel])))
        data.frame(test = paste0("mean diff ", pr[1], " vs ", pr[2]),
                   statistic = o, p_value = perm_p(o, nl),
                   family = "pairwise", stringsAsFactors = FALSE)
      })
      rows <- c(rows, pair_rows)
    }
  } else {
    m <- .bi_entity_matrix(x, entity)
    if (!ncol(m)) stop("No ", entity, " entities in the project.",
                       call. = FALSE)
    freq <- colSums(m)
    keep <- order(freq, decreasing = TRUE)[seq_len(min(max_entities,
                                                       ncol(m)))]
    m <- m[, keep, drop = FALSE]
    chi2 <- function(gg) {
      tab <- rowsum(m, gg)
      expected <- outer(rowSums(tab), colSums(tab)) / sum(tab)
      sum((tab - expected)^2 / pmax(expected, .Machine$double.eps))
    }
    obs <- chi2(groups)
    null <- replicate(R, chi2(sample(groups)))
    rows[[length(rows) + 1L]] <- data.frame(
      test = paste0("chi-square ", entity, " x group (top ",
                    ncol(m), " entities)"),
      statistic = obs, p_value = perm_p(obs, null), family = "omnibus",
      stringsAsFactors = FALSE)
  }
  out <- do.call(rbind, rows)
  out$p_holm <- stats::ave(out$p_value, out$family,
                    FUN = function(p) stats::p.adjust(p, "holm"))
  out$R <- R; out$seed <- if (is.null(seed)) NA else seed
  rownames(out) <- NULL
  structure(out, class = c("biblio_perm", "data.frame"))
}
