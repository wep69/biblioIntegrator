# biblioIntegrator 0.5.0 — Dense infographics (English)

20 portrait panels (1024 × 1536 px each) plus a single 20-page atlas PDF,
in palette A (deep navy `#10243E`, blue `#2563EB`, sky `#38BDF8`, warm paper
`#F4F1E8`, gold `#D9A441`).

**Coverage: 127/127 exported functions.** Every named export in the package
`NAMESPACE` appears on exactly one panel (script-checked against
`NAMESPACE`: 127 exports, 127 panel placements, none missing, none
duplicated as a principal placement, none invented). The 15 S3 methods
(`autoplot`/`plot`/`print`/`summary`) may be named on panels as methods and
are not counted in the 127.

**Schematic figures are declared as such.** Any figure that is illustrative
rather than computed carries the seal **"Schematic — illustrative, not
results"** on the panel itself; the principal schematic panels are 02, 04,
05, 06 and 14–18 (workflows, backends and the optional LLM layer), and any
sealed mini-figure elsewhere is likewise illustrative. Numeric figures
without that seal come from the executed README examples and are labelled
on the panel with their corpus (simulated, synthetic or example corpus) —
they are teaching examples, not research findings. Declared limitations
(e.g. BCa undercoverage under strong skew; partial pooling cannot rescue a
non-exchangeable group; optional engines are detected at run time and never
required for core use) are stated on the relevant panels.

Install (GitHub, not CRAN): `remotes::install_github("wep69/biblioIntegrator")`
— MIT, R >= 4.2.0.
Documentation: <https://wep69.github.io/biblioIntegrator/>
Citation: `citation("biblioIntegrator")`.

Atlas: [biblioIntegrator-infographics-en-0.5.0-atlas.pdf](biblioIntegrator-infographics-en-0.5.0-atlas.pdf)
(20 pages, one panel per page, in panel order).

| Panel | Title (PNG) | Functions | Figure type | Exported functions covered |
|---|---|---:|---|---|
| 01 | [One project object for the whole corpus](biblioIntegrator-01-project-object.png) | 5 | Diagram (no results data) | `as_biblio_project()`, `example_biblio()`, `biblio_config()`, `backend_status()`, `describe_biblio()` |
| 02 | [Import files and open scholarly APIs](biblioIntegrator-02-import-apis.png) | 7 | Schematic (sealed on panel) | `biblio_import()`, `biblio_import_pubmed()`, `fetch_openalex()`, `fetch_opencitations()`, `enrich_countries()`, `reconcile_pids()`, `llm_query_expand()` |
| 03 | [Audit, health, deduplication, checklist](biblioIntegrator-03-audit-health-checklist.png) | 5 | Executed/example data, labelled on panel | `audit_biblio()`, `biblio_health()`, `deduplicate_biblio()`, `compare_sources()`, `biblio_checklist()` |
| 04 | [Store, query, export, interoperate](biblioIntegrator-04-store-query-export.png) | 7 | Schematic (sealed on panel) | `biblio_store()`, `biblio_load()`, `biblio_query()`, `export_biblio()`, `export_vosviewer()`, `to_bibliometrix()`, `to_biblium()` |
| 05 | [Plans, app, report and Methods text](biblioIntegrator-05-plans-app-report-methods.png) | 6 | Schematic (sealed on panel) | `form_plan()`, `validate_plan()`, `run_plan()`, `biblio_app()`, `biblio_report()`, `biblio_methods_text()` |
| 06 | [Compare user-defined groups (native R)](biblioIntegrator-06-compare-groups.png) | 6 | Schematic (sealed on panel) | `form_groups()`, `compare_groups()`, `association_residuals()`, `sensitivity_analysis()`, `group_ca()`, `group_mca()` |
| 07 | [Author metrics and Leiden-normalized impact](biblioIntegrator-07-author-metrics-leiden-impact.png) | 6 | Executed/example data, labelled on panel | `biblio_metrics()`, `leiden_indicators()`, `normalized_citations()`, `biblium_percentile_indicators()`, `biblium_citation_css()`, `biblium_concentration()` |
| 08 | [Disruption, diversity and sleeping beauties](biblioIntegrator-08-disruption-diversity-sleeping-beauties.png) | 7 | Executed/example data, labelled on panel | `disruption_index()`, `disruption_suite()`, `disruption_audit()`, `validate_disruption()`, `interdisciplinarity_div()`, `reference_diversity()`, `sleeping_beauties()` |
| 09 | [Time: growth, velocity, RPYS, trends](biblioIntegrator-09-time-growth-velocity-rpys-trends.png) | 5 | Executed/example data, labelled on panel | `temporal_growth()`, `citation_velocity()`, `citation_trajectory()`, `rpys()`, `trend_topics()` |
| 10 | [Text, concepts, strategic map, semantic search](biblioIntegrator-10-text-concepts-strategic-map-semantic-search.png) | 6 | Executed/example data, labelled on panel | `term_frequency()`, `concept_ngrams()`, `concept_cooccurrence()`, `tfidf_terms()`, `thematic_strategic_map()`, `semantic_search()` |
| 11 | [Bibliographic networks and communities](biblioIntegrator-11-networks-communities.png) | 4 | Executed/example data, labelled on panel | `bibliographic_network()`, `network_centrality()`, `network_communities()`, `network_stability()` |
| 12 | [Bootstrap uncertainty and permutation tests](biblioIntegrator-12-bootstrap-permutation.png) | 8 | Executed/example data, labelled on panel | `biblio_boot()`, `biblio_boot_impact()`, `biblio_boot_percentiles()`, `biblio_boot_author()`, `biblio_boot_disruption()`, `biblio_boot_diversity()`, `biblio_network_stability()`, `biblio_perm_groups()` |
| 13 | [Bayesian partial pooling, changepoints, level-2 engines](biblioIntegrator-13-bayesian-partial-pooling.png) | 8 | Executed/example data, labelled on panel | `biblio_bayes_shrinkage()`, `biblio_bayes_sensitivity()`, `biblio_bayes_compare()`, `biblio_bayes_decide()`, `biblio_bayes_changepoint()`, `biblio_bayes_glmmtmb()`, `biblio_bayes_citations()`, `biblio_bayes_changepoint_full()` |
| 14 | [Optional LLM layer (providers, never required)](biblioIntegrator-14-optional-llm-layer.png) | 8 | Schematic (sealed on panel) | `llm_configure()`, `llm_get_config()`, `llm_status()`, `llm_classify()`, `llm_summarize()`, `llm_topic_discovery()`, `llm_gap_analysis()`, `llm_citation_context()` |
| 15 | [Python Biblium backend: provision and validate](biblioIntegrator-15-python-biblium-backend.png) | 6 | Schematic (sealed on panel) | `biblium_require_backend()`, `install_biblium_backend()`, `enable_python_backend()`, `biblium_backend_status()`, `python_backend_status()`, `validate_biblium()` |
| 16 | [Biblium group inference](biblioIntegrator-16-biblium-group-inference.png) | 6 | Schematic (sealed on panel) | `biblium_compare_groups()`, `biblium_compare_means()`, `biblium_association_tests()`, `biblium_classify_groups()`, `biblium_crosstab()`, `biblium_correlate()` |
| 17 | [Biblium citation, geography and representation](biblioIntegrator-17-biblium-citation-geography-representation.png) | 7 | Schematic (sealed on panel) | `biblium_citation_patterns()`, `biblium_reference_age()`, `biblium_rpys_patterns()`, `biblium_diversity()`, `biblium_geo()`, `biblium_representativeness()`, `biblium_dual_map()` |
| 18 | [Biblium terms, topics, SDG, main path, methods](biblioIntegrator-18-biblium-terms-topics-sdg-main-path-methods.png) | 5 | Schematic (sealed on panel) | `biblium_extract_terms()`, `biblium_topics()`, `biblium_sdg()`, `biblium_main_path()`, `biblium_methods_text()` |
| 19 | [Editorial tables and base-graphics plots](biblioIntegrator-19-editorial-tables-base-graphics.png) | 7 | Executed/example data, labelled on panel | `biblio_table()`, `theme_biblio_pub()`, `biblio_save_figure()`, `biblio_plot_annual()`, `biblio_plot_citations()`, `biblio_plot_sources()`, `biblio_plot_terms()` |
| 20 | [Publication figures that carry their data](biblioIntegrator-20-publication-figures-carry-data.png) | 8 | Executed/example data, labelled on panel | `biblio_plot_trajectory()`, `biblio_plot_shrinkage()`, `biblio_plot_stability()`, `biblio_plot_disruption()`, `biblio_plot_strategic()`, `biblio_plot_rpys()`, `biblio_plot_network_stability()`, `biblio_plot_prisma_global()` |

Total: 20 panels, 127/127 exported functions.
