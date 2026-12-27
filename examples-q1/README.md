# biblioIntegrator 0.5.0 — Six README examples: Q1 tables and figures (English)

Executed outputs for the six worked examples in the `biblioIntegrator` 0.5.0
README, restyled to journal (Q1) standard in palette A. Every number was
produced by running the package code exactly as written in the README
(fixed seeds) and then checked value-by-value against the tables printed in
the README. Nothing here has been published; this folder is a staging area.

## Palette A and output formats

| Role | Colour |
|---|---|
| Navy (text, emphasis) | `#10243E` |
| Blue (primary series) | `#2563EB` |
| Sky (secondary series) | `#38BDF8` |
| Cream (bands, shading) | `#F4F1E8` |
| Gold (reference lines, highlights) | `#D9A441` |

- **Tables** (`tables/`): 9 tables, each as booktabs **PDF**, **LaTeX**
  (`.tex`, requires `\usepackage{booktabs}`), **CSV** (numeric values as
  displayed) and **Markdown** (`.md`). Captions and notes are embedded in
  every format.
- **Figures** (`figures/`): 7 figures, each as **PNG at 400 dpi**
  (2,880 px wide), vector **PDF** and **SVG**. Figure captions are given
  below and can be copied into a manuscript.
- **Code** (`scripts/run_examples_q1.R`): one self-contained script that
  re-runs all six examples, rebuilds every table and figure, and re-checks
  all numbers against the README (it stops with an error if any check fails).
- **Verification** (`verification/`): `verification-checks.csv`,
  `session-info.txt`, `file-manifest.csv` (file sizes and MD5 sums).

### Reproduce

```sh
cd staging/examples-q1
Rscript scripts/run_examples_q1.R
```

The script loads `biblioIntegrator` 0.5.0 from the local `rlib/` folder and
needs `ggplot2`, `svglite` and `gridExtra`. Reference run: R 4.6.2,
ggplot2 4.0.5 (see `verification/session-info.txt`).

## Verification against the README

All 11 checks pass (200 compared values). The largest absolute difference
from the printed README values is 0.0022, which is exactly the rounding of
the README itself (e.g. strategic-map density 52.777… printed as 52.78);
every other value matches the README to its printed precision (3 decimals,
2 for the strategic map). The package plot functions used in the README
(`biblio_plot_trajectory()`, `biblio_plot_stability()`,
`biblio_plot_shrinkage()`, `biblio_plot_disruption()`,
`biblio_plot_strategic()`) were also executed; the figures below are
redrawn from the same computed objects in palette A, with direct labels and
uncertainty intervals added where the README plot did not show them.

## Example 1 — Simulated corpus, author metrics and Leiden indicators

Simulated corpus of 120 works (seed 42; 2015–2024; 1,850 citations),
`as_biblio_project()`, `biblio_metrics()`, `leiden_indicators(by = "source")`.

- **Table 1a** (`table01a_author_metrics`): top five authors by h-index.
  Gomez E leads on h-index (16) although Costa C has more documents (37)
  and citations (583) — the ranking is by h-index, then citations.
- **Table 1b** (`table01b_leiden_indicators`): Leiden indicators by source.
  Field Crops has the highest MNCS (1.214) and PP(top 10%) (0.117);
  Plant Stress the lowest MNCS (0.869). MNCS is normalized within
  publication-year strata of the corpus itself, so it is only as
  representative as the corpus; PP(top 10%) credits sum to exactly
  0.10 × N per stratum (fractional tie credit).
- **Figure 1** (`figure01_trajectory`): *Annual production and citations in
  the simulated corpus.* (A) Documents per year (7–15). (B) Citations per
  year; the 2024 peak (313) reflects the simulated citation counts, not a
  real citation window — in real data, recent years are right-censored.

## Example 2 — Bootstrap uncertainty for normalized impact

`biblio_boot_impact(x, by = "source", B = 499, seed = 7)`, MNCS terms only.

- **Table 2** (`table02_bootstrap_mncs`): MNCS estimates with bootstrap
  standard errors and 90%/95% percentile intervals.
- **Figure 2** (`figure02_bootstrap_stability`): *Bootstrap stability of
  normalized impact (MNCS) by source.* Point estimates with 90% (thick) and
  95% (thin) percentile intervals; the dashed line is the corpus average
  (MNCS = 1). Every 95% interval crosses 1, so no source is clearly
  separated from the corpus average — the ranking in Table 1b should not be
  over-interpreted at this corpus size. Declared limitation (README): BCa
  intervals undercover under strong skew; these are percentile intervals.

## Example 3 — Bayesian shrinkage / partial pooling (level 1)

`biblio_bayes_shrinkage(dd, "journal", "beta_binomial", value = "top10",
seed = 42)` on three groups of n = 200 and one small group of n = 5.
Conjugate posteriors in pure R (declared level 1: no Stan/brms/HMC).

- **Table 3** (`table03_bayes_shrinkage`): raw rates, posterior medians,
  weight on the raw rate, and 95% highest-density intervals (HDIs).
- **Figure 3** (`figure03_shrinkage`): *Shrinkage of top-10% rates towards
  the pooled mean.* Open circles are raw rates, filled circles posterior
  medians, bars 95% HDIs, and the cream band is the region of practical
  equivalence (ROPE, 0.15–0.25). The small group's extreme raw rate (0.600)
  is shrunk to 0.350 with a wide HDI (0.133–0.702) that declares its
  uncertainty; the large groups barely move (weight on raw = 0.944).
  Declared limitation (README): partial pooling cannot rescue a
  non-exchangeable group — an extreme small group among typical groups had
  HDI coverage 0.00 in calibration simulations.

## Example 4 — Disruption suite on a synthetic citation network

`disruption_suite()` on a hand-built citation network with three focal
works (F1, F2, F3), each with one reference.

- **Table 4** (`table04_disruption`): N(i) cites the focal work only,
  N(j) cites both the focal work and its references, N(k) cites the
  references only; DI1, DI* and DI# with the resulting classification.
- **Figure 4** (`figure04_disruption`): *Disruption suite on a synthetic
  citation network.* (A) DI1 against DI*: F1 is disruptive (DI1 = 0.500),
  F2 consolidating (DI1 = −0.429) and F3 dual (DI1 = 0.000). (B) The
  citing-work composition behind each index — the classification follows
  directly from the balance of N(i), N(j) and N(k).

## Example 5 — Strategic map and co-authorship network (Leiden communities)

`thematic_strategic_map()` and `bibliographic_network(type = "coauthor")`
with `network_communities(method = "leiden")` and `network_centrality()`
on the 12-work example corpus (`example_biblio()`).

- **Table 5a** (`table05a_strategic_map`): six keyword clusters with
  centrality (external cohesion), density (internal cohesion) and Callon
  quadrant. Two motor themes (C3 phenotyping/remote sensing; C1
  meta-analysis/silicon), one basic theme (C4 drought/nitrogen), one niche
  theme (C2 soil carbon/cover crops) and two emerging-or-declining themes
  (C5, C6).
- **Figure 5a** (`figure05a_strategic_map`): *Callon strategic diagram.*
  Bubble size is the number of works; dashed lines are the medians.
  Clusters 5 and 6 both lie at (0, 50) and are offset horizontally for
  visibility only (declared in the figure caption).
- **Table 5b** (`table05b_coauthorship_network`): Leiden communities and
  centrality for the 7 authors. Martins B has the highest degree (4);
  Pereira W the highest betweenness (0.278), i.e. the main bridge between
  the two communities.
- **Figure 5b** (`figure05b_coauthorship_network`): *Co-authorship
  network.* Node size is degree, node colour the Leiden community, and
  edge width the number of joint works (Silva A–Gomez E and
  Silva A–Pereira W have two joint works each). Layout is a
  Fruchterman–Reingold placement (seed 11) and carries no quantitative
  meaning beyond adjacency.

## Example 6 — Editorial table and reporting checklist

`biblio_table(engine = "data", style = "qss")` and `biblio_checklist()`.
The `"data"` engine needs no extra package and returns the formatted
display table; booktabs styles `"qss"`/`"apa7"`/`"elsevier"`/`"springer"`
are available, and `tinytable`/`gt`/`flextable` engines render it when
installed.

- **Table 6a** (`table06a_editorial_table`): the editorial table exactly as
  returned by `biblio_table()` for the top five authors of Table 1a
  (two-decimal formatting is the function's own).
- **Table 6b** (`table06b_reporting_checklist`): checklist outcome for the
  12-work example corpus — 12 pass, 4 warn, 5 fail and 6 not assessable
  out of 27 items. "Not assessable" items lack the metadata needed for
  assessment in the example data and are not failures.
- **Figure 6** (`figure06_reporting_checklist`): *Reporting-checklist
  outcome for the example corpus*, with counts and shares of the 27 items.
  (The README shows no figure for this example; this panel is added so
  that every example has a figure.)

## Inventory

| Example | Tables | Figures |
|---|---|---|
| 1. Corpus, metrics, Leiden | 1a author metrics; 1b Leiden indicators | 1 trajectory |
| 2. Bootstrap impact | 2 bootstrap MNCS | 2 stability forest plot |
| 3. Bayesian shrinkage | 3 shrinkage | 3 caterpillar with ROPE |
| 4. Disruption suite | 4 disruption indices | 4 biplot + composition |
| 5. Strategic map, network | 5a strategic map; 5b co-authorship | 5a strategic diagram; 5b network |
| 6. Editorial table, checklist | 6a editorial table; 6b checklist | 6 checklist outcome |

File stems: `table01a_author_metrics`, `table01b_leiden_indicators`,
`table02_bootstrap_mncs`, `table03_bayes_shrinkage`, `table04_disruption`,
`table05a_strategic_map`, `table05b_coauthorship_network`,
`table06a_editorial_table`, `table06b_reporting_checklist`;
`figure01_trajectory`, `figure02_bootstrap_stability`, `figure03_shrinkage`,
`figure04_disruption`, `figure05a_strategic_map`,
`figure05b_coauthorship_network`, `figure06_reporting_checklist`.

## Declared limitations carried over from the README

- Corpus-internal normalization (MNCS/PP) is only as representative as the
  corpus itself.
- BCa bootstrap intervals undercover under strong skew (95% BCa covered
  0.84 at n = 30, sdlog 1.2 in calibration simulations).
- Level-1 Bayes is conjugate/grid based, not MCMC, and cannot rescue a
  non-exchangeable group (HDI coverage 0.00 in calibration).
- Examples 1–4 use simulated/synthetic data and Examples 5–6 the 12-work
  example corpus; they demonstrate the workflow and must not be cited as
  empirical findings.
