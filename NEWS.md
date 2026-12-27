# biblioIntegrator 0.5.0

Consolidation release. The development series 0.4.0.9001-0.4.0.9007
(Phases A-G) is consolidated as 0.5.0 with no API change relative to
0.4.0.9007 (127 exports, 15 S3 methods; formals verified identical):
only the version, this NEWS section, `inst/CITATION`, the executed
README examples/figures and the bundled cheatsheet
(`inst/cheatsheets/biblioIntegrator-cheatsheet.pdf`) are new.

* Pre-publication PC-validation fixes (Windows, real brms/mcp):
  `biblio_bayes_citations()` default priors are now built from
  `brms::get_prior()` and applied only to classes/dpars present in
  the model (a prior for an absent class, e.g. `sd` without random
  effects, made brms abort); `biblio_bayes_changepoint_full()`
  now passes `par_x = "year"` to `mcp::mcp()` (its default `"x"`
  aborted). A third PC failure (ragg graphics API mismatch) was an
  environment issue on that machine, not the package.
* Phase A (0.4.0.9001, corrections and security): Markdown/YAML
  escaping in `biblio_report()`; validated Python bridge path and
  interpreter selection with clear errors instead of silent `try()`;
  `NA`/empty endpoints dropped with warning in
  `biblium_main_path()`/`biblium_crosstab()`; `run_plan(strict =
  FALSE)` isolates blocks with `tryCatch`; quoted/normalized
  VOSviewer export and complete `to_bibliometrix()`/`to_biblium()`
  fields; per-row harmonization fallbacks preserving references and
  affiliations; networks preserve isolated nodes; LLM API keys are
  never returned (`has_api_key` mask) and the Gemini key travels in
  a header, not the URL.
* Phase B (0.4.0.9002, bibliometric APIs 2025-2026):
  `fetch_openalex()` with `OPENALEX_API_KEY` bearer auth (redacted),
  deprecated `mailto`, cursor pagination past one page, 429 backoff
  and a `biblio_rate_limit` condition with resume cursor on daily
  budget exhaustion; `fetch_opencitations()` optional
  `OPENCITATIONS_TOKEN`, throttling and backoff;
  `biblio_import_pubmed()` `tool`/`email`/`NCBI_API_KEY`
  identification, integer coercion and recursive date partitioning
  past the 9,999 ESearch ceiling with count reconciliation;
  `enrich_countries()` opt-in ROR API v2 reconciliation
  (`use_ror = TRUE`). All covered by offline tests through an
  injectable transport; no network in tests; keys never enter error
  messages, provenance or caches.
* Phase C (0.4.0.9003, Biblium 2.19 bridge + reticulate/uv):
  opt-in provisioning via `biblium_require_backend()`
  (`reticulate::py_require("biblium>=2.19.1")`, extras included;
  `RETICULATE_USE_MANAGED_VENV="no"` opts out with guidance);
  `reticulate (>= 1.45)` in Suggests; nine new wrappers
  (`biblium_citation_css()`, `biblium_percentile_indicators()`,
  `biblium_reference_age()`, `biblium_concentration()`,
  `biblium_rpys_patterns()`, `biblium_dual_map()`,
  `biblium_extract_terms()`, `biblium_methods_text()`,
  `biblium_association_tests()`), each validating inputs in R and
  degrading with a clear error when the installed Biblium lacks the
  method -- results are never approximated in R. Verified end to end
  against a real Biblium 2.19.1.
* Phase D (0.4.0.9004, frontier scientometrics): nine native
  functions -- `reconcile_pids()`, `leiden_indicators()` (MNCS and
  PP(top x%) with fractional tie credit summing to exactly `p*N`),
  `disruption_suite()` (DI1/DI5/DInoR/DI*/DI#), `disruption_audit()`,
  `interdisciplinarity_div()` (Rao-Stirling/DIV), `sleeping_beauties()`,
  `thematic_strategic_map()` (Callon centrality/density),
  `biblio_checklist()` (GLOBAL/BIBLIO as a verifiable
  operationalization) and `biblio_methods_text()` (en/pt). Leiden
  community detection in `network_communities(method = "leiden")`
  with modularity/CPM objective and resolution; defaults unchanged.
* Phase E (0.4.0.9005, bootstrap uncertainty): native resampling
  module in pure R (the `boot` package is not required):
  `biblio_boot()` (BCa with jackknife acceleration, percentile,
  stratified, cluster, delete-d jackknife/subsample Leiden-style
  stability intervals, explicit seeds preserving the user RNG state),
  `biblio_boot_impact()`, `biblio_boot_percentiles()`,
  `biblio_boot_author()`, `biblio_boot_disruption()`,
  `biblio_boot_diversity()`, `biblio_network_stability()` and
  `biblio_perm_groups()` (permutation tests with Holm adjustment).
* Phase F (0.4.0.9006, Bayesian level 1): conjugate partial pooling
  in pure R, declared level 1 (no Stan/brms/HMC/NUTS, no MCMC):
  `biblio_bayes_shrinkage()` (Beta-Binomial, Gamma-Poisson,
  Normal-Normal; grid-integrated Empirical Bayes by default),
  `biblio_bayes_sensitivity()`, `biblio_bayes_glmmtmb()` (declared
  frequentist Laplace/BLUP wrapper), `biblio_bayes_changepoint()`
  (exact grid posterior, at most one Poisson changepoint),
  `biblio_bayes_compare()` and `biblio_bayes_decide()` (HDI/ETI, pd,
  full-posterior ROPE; `rope_pct` is a 0-1 proportion; `bf10` only
  with a declared prior).
* Phase G (0.4.0.9007, editorial tables/figures + level-2
  pendencies): `biblio_table()` S3 generic with `tinytable`/`gt`/
  `flextable`/`data` engines and booktabs journal styles;
  `theme_biblio_pub()`, `biblio_save_figure()` (real column widths,
  dpi minima by artwork kind) and publication figures
  (`biblio_plot_trajectory()`, `biblio_plot_shrinkage()`,
  `biblio_plot_stability()`, `biblio_plot_disruption()`,
  `biblio_plot_strategic()`, `biblio_plot_rpys()`,
  `biblio_plot_network_stability()`, `biblio_plot_prisma_global()`),
  each storing its plotted data in `attr(, "biblio_data")`;
  `autoplot()` methods for `biblio_boot`/`biblio_bayes`; defensive
  base-graphics plots; `biblio_app()` bslib card layout with classic
  fallback. Level-2 wrappers `biblio_bayes_citations()` (brms
  hurdle models) and `biblio_bayes_changepoint_full()`
  (Rbeast/mcp), Suggests only, clear errors when absent, nothing
  approximated.

Declared limitations of 0.5.0:

* BCa intervals undercover under strong skew: in the Phase E
  coverage simulation (400 replicates, B = 999), BCa 95% for the
  mean of lognormal citation-like counts covered 0.84 (n = 30,
  sdlog 1.2) and 0.89 (n = 100, sdlog 1.2) against a nominal 0.95;
  `transform = "log"` improves this (0.91 at n = 30) without fully
  restoring nominal coverage. Prefer the delete-d stability
  intervals or the log transform for heavily skewed counts.
* Bayesian partial pooling cannot rescue a non-exchangeable group:
  in the Phase F calibration, one extreme group (p = 0.9, n = 10,
  among twenty p = 0.3 groups) had HDI90/HDI95 coverage 0.00/0.00
  while typical groups overcovered. Mild HDI undercoverage at the
  smallest group sizes is also declared in the Phase F entry below.
* `biblium_association_tests()`: Biblium 2.19.1 advertises
  `BiblioGroupAnalysis.association_tests()` in its README, but the
  published wheel does not implement it (verified 2026-12-26). The
  bridge calls it when present and otherwise falls back, declared
  in `method_used`, to Biblium's own permutation inference.
* Level-2 engines were not exercised in the consolidation
  environment, but were then validated on a Windows PC (R 4.6.2):
  clean install, the full test suite, the Biblium bridge, tables,
  report/vignette rendering and live OpenAlex/PubMed/ROR calls
  passed, as did `biblio_bayes_changepoint_full()` (mcp, planted
  2019 change recovered) after the `par_x` fix above.
  `tinytable` rendering was validated against a real tinytable
  0.20.0.
* Known limitation of `biblio_bayes_citations()`, validated on
  that PC: the default priors and real MCMC sampling work (all
  three hurdle families sampled to completion with
  `backend = "cmdstanr"`), but assembling the result can load the
  `rstan` namespace even with the cmdstanr back-end. Where the
  `rstan` DLL fails to load (observed on Windows/R 4.6.2), the
  function fails after sampling, while building the result. Until
  that extraction avoids `rstan`, a working `rstan` installation
  is effectively required even for `backend = "cmdstanr"`.
* An old LLM API key that appeared in a shipped tutorial HTML was
  removed in Phase A; that key must still be rotated by the package
  author (its value is not recorded here).

# biblioIntegrator 0.4.0.9007 (Fase G: tabelas/figuras + pendencias da Fase F)

* Editorial tables (items 71-73): new S3 generic `biblio_table()`
  with engines `"tinytable"` (default; light Suggests engine,
  HTML/LaTeX/Typst/Markdown/DOCX/PNG/PDF via `tinytable::save_tt()`),
  `"gt"` (HTML/Excel-oriented), `"flextable"` (DOCX/APA 7) and
  `"data"` (no extra package: formatted display data frame with the
  numeric source table, caption, notes and style in attributes --
  the exportable form). Styles `"qss"`/`"apa7"`/`"elsevier"`/
  `"springer"` are all booktabs: no vertical rules, three horizontal
  rules, no colour, compact uncertainty (`1.42 [1.28; 1.57]`) and
  automatic footnotes with abbreviations, N and the estimator.
  Methods for `biblio_boot`, `biblio_bayes`, `biblio_bayes_glmmtmb`,
  `biblio_bayes_citations`, `biblio_group_comparison`,
  `biblio_project`, igraph networks (centrality table) and plain
  data frames -- which is how `biblio_metrics()` and
  `biblio_checklist()` output enters, since those functions return
  unclassed data frames and no `biblio_metrics`/`biblio_network`
  class was created retroactively (existing API intact). Missing
  engines stop with a clear error; nothing is approximated.
  Validated against a real tinytable 0.20.0 (Markdown and LaTeX
  output inspected); `gt`/`flextable` were not installed in the
  validation environment, so their wrappers are covered by
  clear-error tests only and real rendering is pending on a machine
  with them installed.
* Editorial figures (items 74-83, ggplot2 in Suggests, never
  Imports): `theme_biblio_pub()` (QSS/Elsevier/Springer/APA 7
  profiles, `linewidth` for ggplot2 4.0+, Okabe-Ito colourblind-safe
  palette or `"bw"`), `biblio_save_figure()` (PDF/EPS/SVG vector or
  TIFF/PNG raster at real column widths 3.3/5/7 in, dpi minima
  enforced by artwork kind -- 300 halftone, 500 line+halftone, 1000
  bitmap line art -- QSS 7 x 10 in ceiling and >10 MB file warnings),
  `biblio_plot_trajectory()` (documents/citations in separate
  panels, never dual axes; modal changepoint + P(no change) from a
  `biblio_bayes_changepoint()` object when supplied),
  `biblio_plot_shrinkage()` (raw vs posterior caterpillar with HDI
  and optional ROPE band), `biblio_plot_stability()` (Leiden-style
  dot-whisker), `biblio_plot_disruption()` (DI* x DI# biplot by the
  object's own classification), `biblio_plot_strategic()` (Callon
  four-quadrant diagram), `biblio_plot_rpys()` (RPYS deviation bars
  with optional sleeping-beauty awakening rug -- visual articulation
  only), `biblio_plot_network_stability()` (stability curves plus
  community-size topology panel via patchwork when `graph` is
  supplied; stability panel alone, declared in the caption,
  otherwise) and `biblio_plot_prisma_global()` (flow boxes only from
  recorded provenance/counts; unrecorded screening stages are shown
  as "not recorded in object", never invented). Every figure reads
  real values from its object and stores the plotted data in
  `attr(, "biblio_data")` for verification. `autoplot()` methods for
  `biblio_boot` and `biblio_bayes` (Phase E/F pendencies) delegate
  to the stability/shrinkage/trajectory figures.
* Item 13: the four existing base-graphics `biblio_plot_*()`
  functions are now defensive (missing columns, empty corpora,
  invalid `top_n` stop clearly) with the Okabe-Ito colour instead of
  a fixed hex; their formals are byte-identical to before, so
  theme/title/scale control and calibrated export live in the new
  functions above rather than in new arguments.
* Item 84: `biblio_app()` refactored to a `bslib` card layout
  (responsive sidebar + card tabs) when `bslib` (Suggests) is
  available, with the classic Shiny navbar as a declared fallback.
  Reactive filters (`top_n`, year range, keyword substring), an
  uncertainty tab computing `biblio_boot_impact()` intervals only on
  demand, direct downloads of the calibrated trajectory figure
  (PNG 300 dpi), the formatted annual table (CSV) and the report,
  and clean session shutdown. Formals unchanged (`data = NULL`);
  construction and server outputs are covered by `shiny::testServer`
  tests; interactive browser use was not exercised here.
* Phase F pendencies (level 2, Suggests only, clear errors when
  absent, nothing approximated): `biblio_bayes_citations()` (item
  67) wraps `brms` hurdle Negative Binomial / hurdle lognormal /
  hurdle beta-binomial models with crossed random effects, declared
  weakly-informative default priors (slopes normal(0, 2.5),
  intercept student_t(3, 0, 2.5), SDs exponential(1)), HDI/pd/R-hat/
  ESS reporting and posterior predictive checks (zero proportion,
  90/95/99% quantiles, observed vs replicated);
  `biblio_bayes_changepoint_full()` (item 68, full form) wraps
  `Rbeast::beast()` / `mcp::mcp()` for multiple changepoints and
  trend decomposition, extracting changepoint probabilities only
  when the engine exposes them (otherwise the raw fit is returned
  with `changepoint = NULL` and a warning -- never fabricated).
  `brms`/`cmdstanr`/`Rbeast`/`mcp` were not installed in the
  validation environment: input validation and missing-engine
  errors are tested here, and real MCMC/BEAST/mcp fits are pending
  validation on the user's PC. New Suggests: brms, bslib, cmdstanr,
  flextable, gt, mcp, Rbeast, svglite, tinytable. No new Imports;
  existing API unchanged (formals of the 114 pre-Phase-G exports
  verified identical); 13 new exports (127 total).

# biblioIntegrator 0.4.0.9006 (Fase F: modulo bayesian nivel 1)

* New level-1 Bayesian module `R/bayesian.R` (items 64-66, 68-70),
  pure R, no new Imports, existing API unchanged (formals of the 108
  pre-Phase-F exports verified identical). Level 1 is declared as
  such everywhere: conjugate posteriors and exact grids with iid
  draws -- no Stan/brms/HMC/NUTS and no MCMC sampler. Item 67
  (`biblio_bayes_citations()` via brms/cmdstanr) and the full
  Rbeast/mcp form of item 68 are level-2 material and stay for the
  next phase; nothing here approximates them silently.
  `biblio_bayes_shrinkage()` does partial pooling in three conjugate
  families -- Beta-Binomial (PP(top 10%), open access, collaboration),
  Gamma-Poisson/Negative Binomial marginal (citation rates) and
  Normal-Normal on `log(citations + 1)` -- with hyperparameters either
  integrated over a deterministic grid weighted by the exact marginal
  likelihood and a declared weak hyperprior (Empirical Bayes, default)
  or fixed via explicit priors with declared defaults
  (Beta(1, 1); Gamma(shape 1, rate 0.1), prior mean 10; N(0, 2.5^2)).
  Plug-in marginal-MLE Empirical Bayes was tried first and rejected:
  it undercovered (HDI95 0.76 normal-normal at n = 5, 0.86
  beta-binomial at n = 10 per group), so grid integration is the
  shipped level-1 method. `biblio_bayes_sensitivity()` refits under
  EB / weak-fixed / strong-fixed (or user) prior scenarios and reports
  median shifts. `biblio_bayes_glmmtmb()` (item 66) is an optional
  Suggests wrapper over glmmTMB hurdle Negative Binomial crossed
  random effects, declared frequentist Laplace/BLUP -- Wald intervals
  labelled `ci95`, never HDIs, no posterior draws.
  `biblio_bayes_changepoint()` (item 68, level-1 form) is an exact
  grid posterior for at most one Poisson changepoint in annual
  production (declared priors: Gamma(1, 0.1) segment rates,
  P(no change) = 0.5; no trend/seasonality/overdispersion).
  `biblio_bayes_compare()` (item 69) and `biblio_bayes_decide()`
  (item 70) report pairwise differences and the non-dichotomous
  summary (HDI 89% by default + ETI, pd, full-posterior ROPE with
  0.975/0.025 thresholds, HDI-vs-ROPE decision) following bayestestR
  definitions computed natively (bayestestR is not a dependency);
  `rope_pct` is a proportion on the 0-1 scale (x100 for percent).
  `bf10` (Savage-Dickey) is only computed with a declared prior --
  never fabricated. Class `biblio_bayes` with print/summary/plot
  (caterpillar) methods; `biblio_table()` methods arrive with the
  tables phase (item 72).
* Calibration under known truth (seed 20261226, 2000 draws;
  script/table kept with the phase records): grid-integrated EB,
  300 replicates, 30 groups -- HDI95 coverage 0.92/0.94/0.94
  (beta-binomial n = 10/50/200, truth Beta(3, 7); HDI90
  0.86/0.89/0.90), 0.947 at n = 5/20/100 (gamma-Poisson, truth
  Gamma(4, rate 0.4); HDI90 0.89-0.90), 0.93/0.94/0.95
  (normal-normal n = 5/20/100, truth N(2, 0.5^2), sigma = 1; HDI90
  0.86/0.89/0.89) -- mild undercoverage at the smallest n, declared.
  One extreme group (p = 0.9, n = 10, among twenty p = 0.3 groups)
  had HDI90/HDI95 coverage 0.00/0.00 while the typical groups
  overcovered (0.97/0.99): partial pooling cannot rescue a
  non-exchangeable group. Fixed declared priors, single group,
  1000 replicates: HDI95 0.93 (Beta(1, 1), p = 0.3, n = 50), 0.94
  (Gamma(1, 0.1), lambda = 8, n = 20), 0.92 (N(0, 2.5^2),
  theta = 1.5, n = 20, sigma plugged in). Changepoint, 300
  replicates: planted 10 -> 20 at position 11 of 20 gave HDI95
  coverage 0.97 (after-rate) and 0.94 (rate ratio), mean
  P(position within +-1) 0.88 and mean P(no change) 0.005; constant
  rate 15 gave mean P(no change) 0.81 (> 0.5 in 96% of replicates).

# biblioIntegrator 0.4.0.9005 (Fase E: modulo boot -- incerteza)

* New native resampling module `R/bootstrap.R` (items 55-63), pure R,
  no new Imports (the `boot` package is not required), existing API
  unchanged: `biblio_boot()` engine (BCa with jackknife acceleration,
  percentile, stratified, cluster, delete-d jackknife/subsample with
  Leiden-style stability intervals, explicit seeds preserving the user
  RNG state, optional Unix parallelism with identical results), class
  `biblio_boot` (estimate, empirical SE, estimated bias, 90/95%
  intervals, configuration metadata; `print`/`summary`/`plot` methods;
  `biblio_table()`/`autoplot()` methods arrive with the tables phase),
  `biblio_boot_impact()` (MNCS/FWCI/geometric mean, stratum means
  recomputed per replicate), `biblio_boot_percentiles()` (PP(top x%)
  with tie credit re-split per replicate, OA rate),
  `biblio_boot_author()` (h/g/e by subsampling, declared downward
  bias), `biblio_boot_disruption()` (citer bootstrap plus separate
  reference-removal sensitivity), `biblio_boot_diversity()`
  (multinomial Rao-Stirling/DIV/Shannon, rare-category diagnostic),
  `biblio_network_stability()` (progressive subsampling, Spearman rank
  stability and community ARI) and `biblio_perm_groups()` (Monte Carlo
  permutation tests with Holm adjustment).
* Coverage simulation under known truth (400 replicates, B = 999,
  declared): BCa 95% for the mean of lognormal citation-like counts
  covered 0.91 (n = 30, sdlog 0.8), 0.92 (n = 100, sdlog 0.8), 0.84
  (n = 30, sdlog 1.2) and 0.89 (n = 100, sdlog 1.2) -- undercoverage
  under strong skew; the new `transform = "log"` option improves it
  (0.91 at n = 30, sdlog 1.2) without fully restoring nominal
  coverage. Proportion (p = 0.3): 0.97/0.96 (n = 50/200).
  Stratified-bootstrap MNCS intervals were conservative (coverage
  1.00 at n = 200/800, 200 replicates, B = 499).

# biblioIntegrator 0.4.0.9004 (Fase D: cientometria de fronteira)

* Nine new native functions (items 46-54), no new Imports, existing API
  unchanged (formals of the 91 pre-Phase-D exports verified identical,
  except `network_communities()` below):
  `reconcile_pids()` (local ORCID/ROR consolidation with explicit
  no-PID flags; no network -- online ROR v2 stays in
  `enrich_countries()`), `leiden_indicators()` (MNCS and PP(top 1/5/10/20%)
  with fractional tie credit summing to exactly `p*N` per stratum,
  fractional counting 1/k by author/institution/country, and optional
  exclusion of in-corpus identifiable self-citations),
  `disruption_suite()` (DI1, DI5 with coupling threshold l = 5, DInoR,
  and the Leydesdorff et al. (2021) DI*/DI# decomposition with a declared
  "dual" classification), `disruption_audit()` (item 49 under this name
  because `validate_disruption()` already cross-validates native vs
  Biblium; audits resolved-reference share, reference ages,
  post-publication window and document types, with truncation alerts),
  `interdisciplinarity_div()` (Rao-Stirling Delta, true diversity
  1/(1-Delta), variety/balance/disparity components, DIV and DIV*),
  `sleeping_beauties()` (Ke et al. (2015) beauty coefficient B, awakening
  and prince years, four declared trajectory profiles),
  `thematic_strategic_map()` (Callon centrality/density over keyword
  co-occurrence, median quadrants), `biblio_checklist()` (GLOBAL/BIBLIO
  items as a verifiable operationalization from provenance/metadata --
  not a transcription; non-verifiable items are `not_assessable`), and
  `biblio_methods_text()` (native en/pt Methods draft with counts,
  provenance and software citations; unknowns stay as placeholders).
* Item 44: `network_communities()` gains `method = "leiden"` with
  `objective_function = c("modularity", "CPM")` and `resolution`
  (defaults preserve current behaviour; CPM avoids the modularity
  resolution limit). Supplying the new arguments with another method
  warns and ignores them.

# biblioIntegrator 0.4.0.9003 (Fase C: ponte biblium 2.19 + reticulate/uv)

* Provisioning (item 29): new opt-in `biblium_require_backend()` declares
  `reticulate::py_require("biblium>=2.19.1", python_version = ">=3.10")`
  (extras included, e.g. `biblium[network]>=2.19.1`,
  `biblium[full]>=2.19.1`), so reticulate's uv back-end builds an ephemeral
  environment on first Python use. Nothing is provisioned at load time; the
  declaration can also be triggered by
  `options(biblioIntegrator.biblium_require = TRUE)` or
  `BIBLIOINTEGRATOR_BIBLIUM_REQUIRE=1`. `RETICULATE_USE_MANAGED_VENV="no"`
  opts out with guidance instead of provisioning. The classic
  `install_biblium_backend()` virtualenv flow is unchanged except its
  default `version` is now `"2.19.1"` and `extras` also accepts `"full"`.
* Compatibility (item 30): `reticulate (>= 1.45)` in Suggests (pandas 3.0,
  direct `pd.Categorical` conversion); NUL bytes in corrupted abstracts are
  stripped in R (raw input) and in the Python bridge; pandas categoricals
  arrive as character; one-column frames stay data frames.
  `biblium_backend_status()` gains additive `reticulate_version` and
  `managed_venv_optout` fields. No new Imports; reticulate/biblium remain
  optional Suggests reached via `requireNamespace()`.
* Nine new Biblium 2.19 wrappers (items 31-39), all validating inputs in R
  before touching the backend and degrading with a clear error (method +
  installed version) when an older biblium lacks the method -- results are
  never approximated in R:
  `biblium_citation_css()` (Characteristic Scores and Scales),
  `biblium_percentile_indicators()` (PP(top 10%), PP(top 1%), MNCS),
  `biblium_reference_age()` (Price index, citing half-life),
  `biblium_concentration()` (Lorenz/Gini/Theil),
  `biblium_rpys_patterns()` (RPYS + hot papers/sleeping beauties),
  `biblium_dual_map()` (ASJC dual-map overlay with coverage stats),
  `biblium_extract_terms()` (VOSviewer-style terms),
  `biblium_methods_text()` (automatic Methods paragraph; can run named
  2.19 analyses first so the text describes real computations), and
  `biblium_association_tests()` (permutation association tests,
  `permutations = 999` by default). Note: biblium 2.19.1 advertises
  `BiblioGroupAnalysis.association_tests()` in its README but the published
  wheel does not implement it (verified 2026-12-26); the bridge calls it
  when present and otherwise transparently falls back to Biblium's own
  permutation inference in `associate_author_keywords()` /
  `associate_authors()`, reporting which ran in `method_used`.
* The Python bridge (`inst/python/biblium_bridge.py`) targets biblium 2.19,
  syncs the `Source`/`Sources`/`Source title` column names, and suppresses
  Biblium stdout diagnostics (stderr still surfaces as R warnings).
  Existing exported API is unchanged (formals verified against 0.4.0.9002;
  the single deliberate change is the `install_biblium_backend()` version
  default above).
* Verified against a real biblium 2.19.1 (Python 3.12, reticulate 1.48):
  all nine new wrappers and the previous Biblium engines pass end to end.
  Two 2.19 breakages found and fixed in the bridge: `biblium_topics()`
  (Biblium labels topics `"Topic 1"` but its summary/coherence helpers call
  `int(topic)`; the bridge normalizes the label first) and interpreter
  selection (a venv `python` path is now selected with
  `reticulate::use_virtualenv()`, since `use_python()` resolves the venv
  symlink to the system Python and loses its site-packages).

# biblioIntegrator 0.4.0.9002 (Fase B: APIs bibliometricas 2025-2026)

* `fetch_openalex()`: `api_key` argument defaulting to `OPENALEX_API_KEY`,
  sent as a redacted `Authorization: Bearer` header; `mailto` is kept for
  compatibility but deprecated, warned about and no longer sent (OpenAlex
  retired the polite pool in February 2026). `per_page` is capped at 100
  and results are paginated by cursor until `n` records, so requests above
  one page work. HTTP 429 per-second limits retry with backoff honoring
  `Retry-After`; daily-budget exhaustion stops with a `biblio_rate_limit`
  condition carrying the resume cursor and the `X-RateLimit-*` values.
  Additive fields only: `works$sustainable_development_goals` (the retired
  Aurora field is never read), `works$author_orcids`/`raw_orcids`/
  `observed_orcids`, `authors$orcid`, `authorships$raw_orcid`/
  `observed_orcids`. No `/relationships/` filters were in use, so nothing
  needed migrating to `/link-types/`; this is documented in the help.
* `fetch_opencitations()`: stays on Index API v2, gains an optional
  `token` (`OPENCITATIONS_TOKEN`) sent in the `authorization` header,
  throttling to 180 requests/minute, 429 backoff, and an empty data frame
  with a warning for identifiers with no known relations.
* `biblio_import_pubmed()`: `tool`/`email` identification plus `api_key`
  (`NCBI_API_KEY`, 3 to 10 requests/second); `count`/`retmax`/`retstart`
  are coerced to integer before any arithmetic; requests above the 9,999
  ESearch ceiling are partitioned recursively into publication-date
  windows with unique-PMID reconciliation against `count` (shortfalls
  warn, never pass silently); `esummary` runs in chunks of 200 PMIDs;
  additive `works$pmid`. The on-disk cache key moved to a `pm2_` prefix so
  truncated pre-partition caches are not reused. Keys never enter error
  messages, provenance or the cache.
* `enrich_countries()`: default OpenAlex DOI lookup unchanged (`email`
  deprecated/ignored, `api_key`/`OPENALEX_API_KEY` added). New opt-in
  `use_ror = TRUE` reconciles `works$affiliations` against the ROR API v2
  affiliation-matching endpoint with in-memory plus local CSV cache,
  adding `works$ror_id`/`ror_name`/`ror_country` and filling `country`
  only where OpenAlex found nothing.
* Offline tests for all of the above via an injectable internal transport
  (`.bi_transport`, mocked with `testthat::local_mocked_bindings`):
  cursor pagination, per-page cap, 429 rate vs budget, the PubMed 9,999
  ceiling with date partitioning and reconciliation, and ROR matching
  with cache. No network in tests; no new Imports.

# biblioIntegrator 0.4.0.9001 (Fase A: correcoes e seguranca)

* `biblio_report()`: corpus data and title are Markdown-escaped in tables and
  headings (a hostile title/term can no longer inject an executable Rmd chunk
  or YAML keys), the temporary `.Rmd` is unlinked on exit, rendering uses an
  empty environment, and `winslash` is consistently `"/"`.
* Python backend: bridge path from `system.file()` is validated; selecting a
  different Python after reticulate already initialized another interpreter is
  a clear error (no silent `try()`), and the status cache is invalidated by
  `enable_python_backend()`/`install_biblium_backend()` and on interpreter
  mismatch. `backend_status()` and Markdown reports no longer initialize
  Python as a side effect; status examples are `\dontrun`.
* `biblium_main_path()`/`biblium_crosstab()` drop `NA`/empty endpoints and
  categories with a warning, in R and in the Python bridge.
* `run_plan(strict = FALSE)` isolates every block with `tryCatch` (native and
  Biblium), skipping failures with a warning; `strict = TRUE` still stops.
* Exporters: `export_vosviewer()` quotes text fields and normalizes embedded
  tabs/newlines; `to_bibliometrix()` adds `AB`, `CR`, `C1`, `UT`;
  `to_biblium()` adds `Sources` (Biblium diversity name, alongside `Source`),
  `Abstract`, `DOI`, `Cited by`, `Affiliations`, `References`, with type
  coercion. No existing field was removed.
* Harmonization falls back per row (`title` -> `TI`, `abstract` -> `AB`, and
  the other field aliases); `as_biblio_project()` preserves cited references
  (`CR`/`references`) and affiliations (`C1`/`affiliations`) and no longer
  turns factor year/citations into level codes.
* Networks preserve isolated nodes (solo authors, unique keywords, works
  without references, edges below `min_weight`); igraph calls use current
  snake_case accessors internally.
* LLM API keys are never returned by `llm_configure()`/`llm_get_config()`
  (masked copy with `has_api_key`) and the Gemini key travels in the
  `x-goog-api-key` header, not in the URL. A literal-looking key found in a
  shipped tutorial HTML was removed; rotate that key.
* README quick start harmonizes the example corpus with
  `as_biblio_project()`; `.Rbuildignore` covers `tools/` and loose vignette
  files; vignette packages are declared in `Suggests`.

# biblioIntegrator 0.4.0 (in development)

* New Biblium engines (optional Python backend, `biblium >= 2.16`):
  - `biblium_diversity()`: Shannon, Simpson and Gini indices over authors,
    keywords or sources, overall, per year or per group.
  - `biblium_representativeness()`: corpus year distribution vs the global
    OpenAlex benchmark in percentage points, with on-disk reference cache.
  - `biblium_main_path()`: SPC/SPLC/SPNP main paths over the citation network.
  - `biblium_compare_means()`: automatic test selection (t/Welch/Mann-Whitney,
    ANOVA/Welch-ANOVA/Kruskal-Wallis with post-hoc), assumption checks and
    effect sizes.
  - All Python calls share `.bi_bridge_call()`, which re-emits Python stderr
    as R warnings; `to_biblium()` gains the `Source` column.
* Unified plan: `form_plan()` accepts the `diversity`, `representation`,
  `mainpath` and `means` blocks plus a `strict` switch (skip unavailable
  backends with a warning instead of stopping); `biblio_report()` mirrors an
  executed `biblio_run`; `backend_status()` also reports `biblium` and `llm`.
* New vignette `v11-biblium-engines.Rmd`.
* Wave 2: `biblium_crosstab()` (chi-squared/Fisher/effects),
  `biblium_correlate()` (Pearson/Spearman/Kendall with p-values),
  `biblium_citation_patterns()` (estimated offline or live OpenAlex histories),
  native `concept_ngrams()`/`concept_cooccurrence()`/`reference_diversity()`
  (Rao-Stirling audited against Biblium), `validate_disruption()` (native x
  Biblium CD agreement), plan blocks `crosstab`/`patterns`/`concepts`.
* Fixed `disruption_index()` excluding the focal work itself from N_k (B16).
* Wave 4 (all native R): `biblio_import_pubmed()` (NCBI E-utilities, cached);
  `deduplicate_biblio(method="fuzzy")` (Jaro-Winkler within year, auditable log);
  `biblio_plot_annual()/terms()/sources()/citations()` (base graphics);
  `biblio_config()` registry with master `biblioIntegrator.cache` switch;
  COBISS documented as wontfix.
* Wave 3: `install_biblium_backend(extras=)` for Biblium extras;
  `biblium_sdg()` (Scopus-query SDG flags); `biblium_classify_groups()`
  (TF-IDF + scikit-learn cross-validation per group); `enrich_countries()` +
  `biblium_geo()` (OpenAlex country enrichment, cached); `biblium_topics()`
  (LDA/NMF tier-2, outside the default plan blocks).

# biblioIntegrator 0.3.0

* Fixed issues reported by the audited tutorial (`tutorial/RELATORIO-AO-AUTOR.md`):
  - LLM backend no longer passes `seed` to `ellmer::chat_ollama()`, which
    rejected the argument and broke every LLM function when `ellmer` was
    installed.
  - `fetch_opencitations()` normalizes identifiers to the `doi:` PID form
    required by the OpenCitations v2 API (previously returned HTTP 400).
  - `biblio_store(overwrite = FALSE)` now refuses to write over an existing
    path instead of silently replacing it.
  - `disruption_index()` validates `citing_id`/`cited_id` columns instead of
    silently returning `NA` counts.
  - Stochastic functions (`compare_groups()`, `network_stability()`,
    `sensitivity_analysis()`, `run_plan()`) restore the caller's
    `.Random.seed` after honoring the `seed` argument.
  - `run_plan()`/`validate_plan()` error message mentions the expected
    argument order.
  - `tfidf_terms(group =)` accepts any column of `x$works` as stratum.
  - `biblium_backend_status()` caches its result per session (invalidated by
    `install_biblium_backend()` and `enable_python_backend()`).
* Added optional LLM integration for semantic bibliometric analysis.
* New functions: semantic_search(), llm_topic_discovery(), llm_summarize(),
  llm_gap_analysis(), llm_query_expand(), llm_classify(), llm_citation_context().
* Supported LLM providers: Ollama (local, free), Google Gemini (free tier),
  OpenAI, Anthropic, Hugging Face.
* New llm_configure() for provider setup, llm_status() for diagnostics.
* Added ellmer as optional dependency for unified LLM API access.
* Expanded all 10 vignettes to comprehensive tutorials (17,657 lines total).
* Added v10-llm-integration.Rmd vignette for LLM-powered analysis.

# biblioIntegrator 0.2.0

* Added executable Biblium backend discovery and group-analysis bridge.
* Added biblionetwork engine for large bibliographic networks.
* Added Arrow/DuckDB storage and query backends.
* Expanded automated report and interactive Shiny application.
* Added release-grade validation workflow for immutable source tarballs.
