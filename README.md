# biblioIntegrator

<!-- badges: start -->
[![R-CMD-check](https://github.com/wep69/biblioIntegrator/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/wep69/biblioIntegrator/actions/workflows/R-CMD-check.yaml)
[![pkgdown](https://github.com/wep69/biblioIntegrator/actions/workflows/pkgdown.yaml/badge.svg)](https://wep69.github.io/biblioIntegrator/)
[![Lifecycle: stable](https://img.shields.io/badge/lifecycle-stable-brightgreen.svg)](https://lifecycle.r-lib.org/articles/stages.html#stable)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
<!-- badges: end -->

**biblioIntegrator** 0.5.0 provides a reproducible R-first workflow for
importing, harmonizing, auditing, comparing, mapping and interpreting
bibliographic data: comparative inference for user-defined groups, network
analysis, temporal and text summaries, provenance tracking, open scholarly
APIs (OpenAlex, OpenCitations, PubMed, ROR), bootstrap uncertainty,
level-1 Bayesian partial pooling, frontier scientometrics (Leiden
indicators, disruption, Rao-Stirling diversity, sleeping beauties, Callon
strategic maps), editorial tables/figures, and optional backends for
'bibliometrix', 'biblionetwork', Apache Arrow, DuckDB and Python 'Biblium'
(2.19). Optional LLM integration enables semantic search, topic discovery,
summarization, gap analysis, query expansion and thematic classification via
'Ollama', 'Google Gemini', 'OpenAI', 'Anthropic' or 'Hugging Face'.

Core methods work entirely in R (127 exported functions). Optional engines
are detected at run time, live in `Suggests`, and are never required for
core use; when an optional engine is missing the function stops with a
clear error -- results are never approximated silently.

## Installation

Install the released version from GitHub (repository `wep69/biblioIntegrator`,
as in the badges above):

```r
# install.packages("remotes")
remotes::install_github("wep69/biblioIntegrator")

# Full install with vignettes
remotes::install_github("wep69/biblioIntegrator", build_vignettes = TRUE)
```

## Examples

All examples below were executed for this README (R 4.6.2, seeds fixed);
tables are the real outputs, rounded to 3 decimals, and figures are the
real plots saved in `man/figures/` (PNG and SVG).

### 1. Simulated corpus, author metrics and Leiden indicators

```r
library(biblioIntegrator)
set.seed(42); n <- 120
d <- data.frame(
  title = paste("Work", 1:n), year = sample(2015:2024, n, TRUE),
  doi = paste0("10.1000/sim.", 1:n),
  authors = replicate(n, paste(sample(c("Silva A","Pereira W","Martins B","Costa C",
    "Lima D","Rao F","Gomez E","Souza G"), sample(1:3, 1)), collapse = "; ")),
  keywords = replicate(n, paste(sample(c("silicon","salinity","soil carbon",
    "cover crops","soybean","nitrogen","drought","microbiome"), 3), collapse = "; ")),
  citations = rnbinom(n, size = 2, mu = 18),
  source = sample(c("Field Crops","Soil Science","Plant Stress","Agronomy Reviews"), n, TRUE),
  stringsAsFactors = FALSE)
x <- as_biblio_project(d)
m <- biblio_metrics(x); m <- m[order(-m$h_index, -m$citations), ]
head(m, 5)
li <- leiden_indicators(x, by = "source")
li$groups[, c("group","n_works","citations","mncs","pp_top_10","pp_top_20")]
biblio_plot_trajectory(x)
```

|author    | documents| citations| h_index| g_index| m_index|
|:---------|---------:|---------:|-------:|-------:|-------:|
|Gomez E   |        30|       544|      16|      22|     1.6|
|Costa C   |        37|       583|      15|      22|     1.5|
|Lima D    |        27|       521|      14|      22|     1.4|
|Pereira W |        36|       546|      13|      22|     1.3|
|Rao F     |        33|       519|      13|      21|     1.3|

|group            | n_works| citations|  mncs| pp_top_10| pp_top_20|
|:----------------|-------:|---------:|-----:|---------:|---------:|
|Soil Science     |      33|       519| 1.022|     0.109|     0.156|
|Plant Stress     |      31|       415| 0.869|     0.071|     0.155|
|Field Crops      |      29|       563| 1.214|     0.117|     0.267|
|Agronomy Reviews |      27|       353| 0.893|     0.104|     0.235|

![Annual production and citations trajectory](man/figures/readme-trajectory.png)

MNCS is normalized within publication-year strata of the corpus itself, so
it is only as representative as the corpus; PP(top 10%) credits sum to
exactly `0.10 * N` per stratum (fractional tie credit).

### 2. Bootstrap uncertainty for normalized impact

```r
b <- biblio_boot_impact(x, by = "source", B = 499, seed = 7)
est <- b$estimates[grepl("::mncs$", b$estimates$term), ]
est[, c("term","estimate","se","ci90_lo","ci90_hi","ci95_lo","ci95_hi")]
biblio_plot_stability(b)
```

|term                   | estimate|    se| ci90_lo| ci90_hi| ci95_lo| ci95_hi|
|:----------------------|--------:|-----:|-------:|-------:|-------:|-------:|
|Agronomy Reviews::mncs |    0.893| 0.122|   0.687|   1.089|   0.661|   1.136|
|Field Crops::mncs      |    1.214| 0.120|   1.005|   1.380|   0.979|   1.451|
|Plant Stress::mncs     |    0.869| 0.097|   0.739|   1.047|   0.689|   1.084|
|Soil Science::mncs     |    1.022| 0.106|   0.866|   1.192|   0.830|   1.244|

![Bootstrap stability intervals](man/figures/readme-stability.png)

### 3. Bayesian shrinkage / partial pooling (level 1)

Conjugate posteriors in pure R (declared level 1: no Stan/brms/HMC).
A small group with an extreme raw rate is shrunk towards the pooled mean,
with a wide HDI declaring its uncertainty.

```r
set.seed(1)
dd <- data.frame(journal = rep(c("A","B","C","small"), c(200,200,200,5)),
  top10 = c(rbinom(200,1,0.30), rbinom(200,1,0.10), rbinom(200,1,0.18), c(1,1,0,1,0)))
fit <- biblio_bayes_shrinkage(dd, "journal", "beta_binomial", value = "top10", seed = 42)
fit$estimates[, c("group","n","raw","posterior_median","weight_on_raw","hdi95_lo","hdi95_hi")]
biblio_plot_shrinkage(fit, rope = c(0.15, 0.25))
```

|group |   n|   raw| posterior_median| weight_on_raw| hdi95_lo| hdi95_hi|
|:-----|---:|-----:|----------------:|-------------:|--------:|--------:|
|A     | 200| 0.310|            0.304|         0.944|    0.243|    0.369|
|B     | 200| 0.115|            0.124|         0.944|    0.077|    0.171|
|C     | 200| 0.210|            0.212|         0.944|    0.157|    0.267|
|small |   5| 0.600|            0.350|         0.296|    0.133|    0.702|

![Shrinkage caterpillar](man/figures/readme-shrinkage.png)

### 4. Disruption suite on a synthetic citation network

```r
mk <- function(f, ni, nj, nk) data.frame(
  citing_id = c(paste0(f,"i",seq_len(ni)), paste0(f,"j",seq_len(nj)), paste0(f,"k",seq_len(nk))),
  cited_id  = c(rep(f, ni + nj), rep(paste0(f,"R"), nk)))
edges <- rbind(mk("F1",9,2,3), mk("F2",2,8,4), mk("F3",5,5,5),
  data.frame(citing_id = c(paste0("F1j",1:2), paste0("F2j",1:8), paste0("F3j",1:5)),
             cited_id  = c(rep("F1R",2), rep("F2R",8), rep("F3R",5))))
fr <- data.frame(citing_id = c("F1","F2","F3"), cited_id = c("F1R","F2R","F3R"))
ds <- disruption_suite(citation_edges = edges, focal_references = fr)
ds[, c("focal_id","N_i","N_j","N_k","DI1","DI_star","DI_hash","classification")]
biblio_plot_disruption(ds)
```

|focal_id | N_i| N_j| N_k|    DI1| DI_star| DI_hash|classification |
|:--------|---:|---:|---:|------:|-------:|-------:|:--------------|
|F1       |   9|   2|   3|  0.500|   0.643|   0.143|disruptive     |
|F2       |   2|   8|   4| -0.429|   0.143|   0.571|consolidating  |
|F3       |   5|   5|   5|  0.000|   0.333|   0.333|dual           |

![Disruption biplot](man/figures/readme-disruption.png)

### 5. Strategic map and co-authorship network (Leiden communities)

```r
xe <- as_biblio_project(example_biblio())
sm <- thematic_strategic_map(xe)
sm[, c("cluster","keywords","n_works","centrality","density","quadrant")]
biblio_plot_strategic(sm)

g <- bibliographic_network(xe, type = "coauthor")
com <- network_communities(g, method = "leiden")
cen <- network_centrality(g)
tab <- merge(com, cen, by = "node")
tab$author <- xe$authors$display_name[match(tab$node, xe$authors$author_id)]
tab[order(tab$community, -tab$degree),
    c("author","community","degree","betweenness","pagerank")]
```

| cluster|keywords                                                               | n_works| centrality| density|quadrant              |
|-------:|:----------------------------------------------------------------------|-------:|----------:|-------:|:---------------------|
|       4|drought; efficiency; maize; nitrogen                                   |       3|       12.5|   43.75|basic                 |
|       3|phenotyping; remote sensing; soybean; uav                              |       2|        7.5|   62.50|motor                 |
|       1|meta-analysis; rice; salinity; silicon; stress; wheat                  |       4|        5.0|   52.78|motor                 |
|       2|aggregation; climate-smart; cover crops; management; soil; soil carbon |       3|        0.0|   62.50|niche                 |
|       5|machine learning; yield                                                |       1|        0.0|   50.00|emerging_or_declining |
|       6|rotation; soil microbiome                                              |       1|        0.0|   50.00|emerging_or_declining |

![Callon strategic diagram](man/figures/readme-strategic.png)

|author    | community| degree| betweenness| pagerank|
|:---------|---------:|------:|-----------:|--------:|
|Pereira W |         1|      3|       0.278|    0.161|
|Gomez E   |         1|      2|       0.122|    0.127|
|Silva A   |         1|      2|       0.200|    0.162|
|Martins B |         2|      4|       0.122|    0.165|
|Rao F     |         2|      3|       0.122|    0.129|
|Lima D    |         2|      3|       0.056|    0.127|
|Costa C   |         2|      3|       0.033|    0.129|

### 6. Editorial table and reporting checklist

`biblio_table(engine = "data")` needs no extra package and returns the
formatted display table (booktabs styles `"qss"`/`"apa7"`/`"elsevier"`/
`"springer"`; `tinytable`/`gt`/`flextable` engines render it when installed).

```r
biblio_table(head(m, 5), engine = "data", style = "qss",
             caption = "Author metrics (simulated corpus)")
chk <- biblio_checklist(xe)
table(status = chk$status)
```

|author    |documents |citations |h_index |g_index |m_index |
|:---------|:---------|:---------|:-------|:-------|:-------|
|Gomez E   |30        |544.00    |16.00   |22.00   |1.60    |
|Costa C   |37        |583.00    |15.00   |22.00   |1.50    |
|Lima D    |27        |521.00    |14.00   |22.00   |1.40    |
|Pereira W |36        |546.00    |13.00   |22.00   |1.30    |
|Rao F     |33        |519.00    |13.00   |21.00   |1.30    |

|status         | Freq|
|:--------------|----:|
|fail           |    5|
|not_assessable |    6|
|pass           |   12|
|warn           |    4|

## Optional backends

| Backend | Purpose | Install |
|---|---|---|
| **Biblium** (Python >= 2.19.1) | Advanced group comparison, CSS, dual map, SDG | `biblioIntegrator::biblium_require_backend()` or `install_biblium_backend()` |
| **biblionetwork** | Large-scale network construction | `install.packages("biblionetwork")` |
| **Arrow / DuckDB** | Columnar storage / SQL queries | `install.packages(c("arrow","duckdb"))` |
| **brms/cmdstanr, Rbeast, mcp** | Level-2 Bayesian / changepoint engines | see `?biblio_bayes_citations` |
| **tinytable / gt / flextable** | Editorial table rendering | see `?biblio_table` |
| **LLM providers** | Semantic search, topics, summaries | `llm_configure()` (keys via environment, never returned) |

API keys are read from the environment (`OPENALEX_API_KEY`,
`OPENCITATIONS_TOKEN`, `NCBI_API_KEY`) and never enter error messages,
provenance or caches.

## Limitations (declared)

- BCa bootstrap intervals undercover under strong skew (95% BCa covered
  0.84 at n = 30, sdlog 1.2 in calibration simulations); prefer the
  delete-d stability intervals or `transform = "log"` for heavily skewed
  counts. See `NEWS.md`.
- Bayesian partial pooling cannot rescue a non-exchangeable group: an
  extreme small group among typical groups had HDI coverage 0.00 in
  calibration. Level-1 Bayes is conjugate/grid based, not MCMC.
- `biblium_association_tests()`: the published Biblium 2.19.1 wheel does
  not implement the advertised `association_tests()` method; the bridge
  falls back, declared in `method_used`, to Biblium's own permutation
  inference.
- Level-2 engines (`brms`/`cmdstanr`, `Rbeast`, `mcp`) and the `gt`/
  `flextable` table engines were not exercised in the 0.5.0 consolidation
  environment (not installed there); validation on a machine with them
  installed is pending. `tinytable` rendering was validated for real.
- Corpus-internal normalization (MNCS/PP) is only as representative as
  the corpus itself.

## Documentation

Full documentation is available at <https://wep69.github.io/biblioIntegrator/>.
A cheatsheet of all 127 exported functions ships in
`inst/cheatsheets/biblioIntegrator-cheatsheet.pdf`
(`system.file("cheatsheets", "biblioIntegrator-cheatsheet.pdf", package = "biblioIntegrator")`).

- **Dense infographics (English):** a 20-panel visual reference covering all
  127 exported functions (each function on exactly one panel) ships in
  `inst/infographics/image-en/` — individual PNG panels, a single 20-page
  atlas PDF (`biblioIntegrator-infographics-en-0.5.0-atlas.pdf`) and an
  `index.md` mapping every panel to the functions it covers. Figures marked
  "Schematic — illustrative, not results" are illustrative; numeric figures
  come from the executed examples above and are labelled with their corpus
  (simulated, synthetic or example) on the panel.
- **Q1 examples:** the six usage examples above, executed with publication
  tables (booktabs) and figures, are in `examples-q1/` with a reproducible
  script.

## Tutorials

Two self-contained tutorials ship in the repository, both generated from Quarto
sources with executable code and rendered outputs:

| Tutorial | Audience | Contents |
|---|---|---|
| [`tutorial-agronomia/`](tutorial-agronomia/) | Doutorandos em Agronomia | 12 módulos, 52 figuras, 117 tabelas, 24 tarefas e 24 gabaritos; três corpora (didático, simulado com verdades plantadas e real por API); validação cruzada com Python Biblium; uso de LLM |
| [`tutorial/`](tutorial/) | Usuários e mantenedores | Roteiro operacional auditado, com relatório de achados ao autor do pacote |

Cada pasta traz o `.qmd`, as saídas HTML e PDF, os scripts de montagem e a
pasta `_auditoria/` com os verificadores que fundamentam as afirmações do texto.

## Citation

If you use biblioIntegrator in your research, please cite:

```r
citation("biblioIntegrator")
```

## License

MIT
