"""Minimal, stable bridge from biblioIntegrator to Biblium 2.19.

Every function returns plain dicts of DataFrames/scalars for reticulate.
Methods added in biblium 2.19 are looked up at call time: when the
installed biblium does not provide one, the bridge raises a clear
RuntimeError naming the method and the installed version instead of
approximating the result (graceful degradation, never invented output).
"""
from __future__ import annotations
import pandas as pd
import numpy as np


def _strip_nul_value(v):
    if isinstance(v, (bytes, bytearray)):
        return bytes(v).replace(b"\x00", b"").decode("utf-8", "replace")
    if isinstance(v, str):
        return v.replace("\x00", "")
    return v


def _to_frame(x):
    df = x.copy() if isinstance(x, pd.DataFrame) else pd.DataFrame(x)
    # Biblium diversity expects "Sources"; to_biblium() historically emitted
    # "Source". Keep both names in sync instead of failing on either.
    if "Sources" not in df.columns and "Source" in df.columns:
        df["Sources"] = df["Source"]
    if "Source" not in df.columns and "Sources" in df.columns:
        df["Source"] = df["Sources"]
    # Biblium 2.19 indicators/dual-map look up the Scopus name "Source title".
    if "Source title" not in df.columns and "Source" in df.columns:
        df["Source title"] = df["Source"]
    # Higienizacao (item 30): bytes NUL em resumos com codificacao corrompida
    # quebram a conversao reticulate; categorias pandas viram texto comum.
    for col in df.columns:
        s = df[col]
        if isinstance(s.dtype, pd.CategoricalDtype):
            df[col] = s.astype(object)
            s = df[col]
        if s.dtype == object:
            df[col] = s.map(_strip_nul_value)
    return df


def _biblium_version():
    try:
        import biblium
        return str(getattr(biblium, "__version__", "unknown"))
    except Exception:
        return "unknown"


def _require_method(obj, name, since="2.19"):
    """Return obj.<name> or raise a clear, actionable error."""
    meth = getattr(obj, name, None)
    if meth is None or not callable(meth):
        raise RuntimeError(
            "%s.%s is not available in biblium %s (added in biblium %s). "
            "Upgrade with biblium_require_backend() or "
            "install_biblium_backend(version='2.19.1'); no result was "
            "approximated." % (type(obj).__name__, name,
                               _biblium_version(), since))
    return meth


def _quiet(fn, *args, **kwargs):
    """Run fn swallowing stdout diagnostics (stderr still reaches R)."""
    import contextlib
    import io
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        return fn(*args, **kwargs)


def _stats(records):
    """BiblioStats over the harmonized frame, without disk output."""
    from biblium import BiblioStats
    df = _to_frame(records)
    for col in ("Year", "Cited by"):
        if col in df.columns:
            df[col] = pd.to_numeric(df[col], errors="coerce")
    bib = _quiet(BiblioStats, df=df, db="", res_folder=None,
                 preprocess_level=0)
    # methods_text() nomeia a fonte a partir de bib.db; "" geraria
    # "retrieved from , comprising..." e um nome de base seria inventado
    if not getattr(bib, "db", ""):
        bib.db = "the biblioIntegrator corpus"
    return bib


def _frame(x):
    if x is None:
        return pd.DataFrame()
    if isinstance(x, pd.DataFrame):
        return x.reset_index(drop=True)
    return pd.DataFrame(x)


def _labelled(x):
    """DataFrame whose index carries labels: index becomes first column."""
    if x is None:
        return pd.DataFrame()
    if isinstance(x, pd.DataFrame):
        return x.reset_index()
    return pd.DataFrame(x)


def _clean_id(v):
    if v is None:
        return None
    try:
        if isinstance(v, float) and np.isnan(v):
            return None
    except Exception:
        pass
    s = str(v).strip()
    return s if s and s.lower() not in {"nan", "none", "na"} else None


def compare_groups(records, group_matrix, entity="keyword", permutations=999, random_state=None):
    from biblium.bibgroup import BiblioGroup

    df = _to_frame(records)
    gm = _to_frame(group_matrix)
    gm.index = df.index
    bg = BiblioGroup(
        df=df,
        db="",
        group_desc=gm,
        res_folder=None,
        preprocess_level=0,
        force_type="binary",
    )
    common = dict(
        include_stats=("chi2",),
        min_freq=1,
        filename=None,
        inference="both",
        n_permutations=int(permutations),
        random_state=None if random_state is None else int(random_state),
        permutation_tests=("chi2", "residuals"),
        multiple_testing="bh",
    )
    if entity == "keyword":
        bg.associate_author_keywords(**common)
        rel = bg.author_keywords_associations
        cont = bg.author_keywords_contingency
    elif entity == "author":
        bg.associate_authors(**common)
        rel = bg.authors_associations
        cont = bg.authors_contingency
    else:
        raise ValueError("entity must be 'keyword' or 'author'")

    if rel is None:
        raise ValueError("Biblium selected no entities for the requested analysis")
    obs = np.asarray(cont, dtype=float)
    n = obs.sum()
    expected = np.outer(obs.sum(axis=1), obs.sum(axis=0)) / n if n else np.zeros_like(obs)
    rowp = obs.sum(axis=1) / n if n else np.zeros(obs.shape[0])
    colp = obs.sum(axis=0) / n if n else np.zeros(obs.shape[1])
    den = np.sqrt(expected * np.outer(1-rowp, 1-colp)) if n else np.ones_like(obs)
    stdres = np.divide(obs-expected, den, out=np.zeros_like(obs), where=den>0)
    chi = float(getattr(rel, "permutation_chi2", np.nansum(np.divide((obs-expected)**2, expected, out=np.zeros_like(obs), where=expected>0))))
    denom = n * max(1, min(obs.shape[0]-1, obs.shape[1]-1)) if n else np.nan
    v = float(np.sqrt(chi / denom)) if denom and np.isfinite(denom) else np.nan
    perm_res = getattr(rel, "permutation_residuals", None)
    perm_padj = getattr(rel, "permutation_residuals_p_adj", None)
    return {
        "observed": pd.DataFrame(obs, index=cont.index, columns=cont.columns),
        "expected": pd.DataFrame(expected, index=cont.index, columns=cont.columns),
        "residuals": pd.DataFrame(stdres, index=cont.index, columns=cont.columns),
        "permutation_residuals": perm_res,
        "permutation_residuals_p_adj": perm_padj,
        "chi_square": chi,
        "p_value": float(getattr(rel, "permutation_chi2_p", np.nan)),
        "cramers_v": v,
        "permutations": int(getattr(rel, "permutation_n", permutations)),
        "seed": getattr(rel, "permutation_seed", random_state),
        "disjoint": bool(getattr(rel, "permutation_disjoint", False)),
    }


_BIBLIUM_ENTITIES = {"author": "Authors", "keyword": "Author Keywords", "source": "Sources"}


def _diversity_entity(entity):
    return _BIBLIUM_ENTITIES.get(entity, entity)


def diversity_overall(records, entity="keyword"):
    from biblium.diversity import compute_research_diversity

    df = _to_frame(records)
    res = compute_research_diversity(df, entities=[_diversity_entity(entity)])
    return {"indices": res.to_dataframe(), "summary": res.summary()}


def diversity_temporal(records, entity="keyword", min_items_per_year=5):
    from biblium.diversity import compute_temporal_diversity

    df = _to_frame(records)
    res = compute_temporal_diversity(df, entity=_diversity_entity(entity),
                                     min_items_per_year=int(min_items_per_year))
    return {"series": res.to_dataframe(), "trend": list(res.get_trend())}


def diversity_group(records, group_matrix, entity="keyword"):
    from biblium.diversity import compute_research_diversity

    df = _to_frame(records)
    gm = _to_frame(group_matrix)
    ent = _diversity_entity(entity)
    out = []
    for g in gm.columns:
        sub = df[gm[g].astype(bool).to_numpy()]
        if len(sub) == 0:
            continue
        r = compute_research_diversity(sub, entities=[ent]).to_dataframe()
        r.insert(0, "Group", g)
        out.append(r)
    return {"indices": pd.concat(out, ignore_index=True) if out else pd.DataFrame()}


def representation_year(observed_years, observed_counts, start_year, end_year,
                        threshold=1.0, reference_years=None, reference_counts=None):
    from biblium.representation import compute_relative_representation, fetch_openalex_yearly_counts
    import contextlib
    import io

    obs = pd.DataFrame({"Year": pd.to_numeric(list(observed_years), errors="coerce").astype(int),
                        "Count": list(observed_counts)})
    if reference_years is None:
        ref = fetch_openalex_yearly_counts(start_year=int(start_year), end_year=int(end_year))
    else:
        ref = pd.DataFrame({"Year": pd.to_numeric(list(reference_years), errors="coerce").astype(int),
                            "Count": list(reference_counts)})
    # compute_* imprime diagnosticos no stdout; so o stderr vira warning no R
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        out = compute_relative_representation(obs, ref, category_col="Year",
                                              threshold=float(threshold))
    return {"table": out, "reference": ref[["Year", "Count"]]}


def _plain(o):
    import dataclasses
    import numpy as np

    if dataclasses.is_dataclass(o):
        return {k: _plain(v) for k, v in dataclasses.asdict(o).items()}
    if isinstance(o, dict):
        return {k: _plain(v) for k, v in o.items()}
    if isinstance(o, (list, tuple)):
        return [_plain(v) for v in o]
    if isinstance(o, np.ndarray):
        return [_plain(v) for v in o.tolist()]
    if isinstance(o, pd.Series):
        return {str(k): _plain(v) for k, v in o.items()}
    if isinstance(o, (np.integer,)):
        return int(o)
    if isinstance(o, (np.floating,)):
        return float(o)
    if isinstance(o, (np.bool_,)):
        return bool(o)
    return o


def compare_means(values, groups, alpha=0.05):
    from biblium.compare_means import compare_means as _cm

    df = pd.DataFrame({"value": list(values), "group": list(groups)})
    res = _cm(df, dependent_var="value", grouping_var="group",
              alpha=float(alpha), verbose=False)
    desc = [_plain(res.overall_descriptives)]
    desc += [dict(d) for d in _plain(res.group_descriptives)]
    norm = [dict(group=g, **_plain(t)) for g, t in _plain(res.normality_tests).items()]
    tests = [_plain(res.parametric_test), _plain(res.nonparametric_test)]
    return {
        "n_groups": int(res.n_groups),
        "n_total": int(res.n_total),
        "recommended_test": res.recommended_test,
        "interpretation": res.interpretation,
        "assumptions_met": bool(res.assumptions_met),
        "descriptives": pd.DataFrame(desc),
        "normality": pd.DataFrame(norm),
        "homogeneity": _plain(res.homogeneity_test),
        "tests": pd.DataFrame([t for t in tests if t]),
        "post_hoc_method": res.post_hoc_method,
        "posthoc": pd.DataFrame(_plain(res.post_hoc_results)),
    }


def main_path(cited_ids, citing_ids, node_ids=None, node_years=None, node_titles=None,
              method="SPC"):
    import networkx as nx
    from biblium.main_path import compute_main_path_analysis

    G = nx.DiGraph()
    edges = []
    for a, b in zip(list(cited_ids), list(citing_ids)):
        a, b = _clean_id(a), _clean_id(b)
        if a is not None and b is not None:
            edges.append((a, b))
    if not edges:
        raise ValueError("main_path needs at least one edge with complete endpoints")
    G.add_edges_from(edges)
    nd = None
    if node_ids is not None:
        nd = {}
        for i, y, t in zip(list(node_ids), list(node_years), list(node_titles)):
            nid = _clean_id(i)
            if nid is None:
                continue
            try:
                year = None if y is None or (isinstance(y, float) and np.isnan(y)) else int(y)
            except (TypeError, ValueError):
                year = None
            nd[nid] = {"year": year, "title": "" if t is None else str(t)}
    res = compute_main_path_analysis(G, method=method, node_data=nd, verbose=False)
    ew = [{"from": str(a), "to": str(b), "weight": float(w)}
          for (a, b), w in res.edge_weights.items()]
    nw = [{"node": str(k), "weight": float(v)} for k, v in res.node_weights.items()]
    docs = [{"node_id": n, **(nd.get(n, {}) if nd else {})} for n in res.global_main_path]
    return {
        "n_nodes": int(res.n_nodes),
        "n_edges": int(res.n_edges),
        "n_sources": int(res.n_sources),
        "n_sinks": int(res.n_sinks),
        "global_main_path": [str(n) for n in res.global_main_path],
        "forward_main_path": [str(n) for n in res.forward_main_path],
        "backward_main_path": [str(n) for n in res.backward_main_path],
        "key_routes": [" > ".join(str(n) for n in r) for r in res.key_routes],
        "path_length": int(res.path_length),
        "path_documents": pd.DataFrame(docs) if docs else pd.DataFrame(),
        "weight_method": res.weight_method,
        "edge_weights": pd.DataFrame(ew) if ew else pd.DataFrame(),
        "node_weights": pd.DataFrame(nw) if nw else pd.DataFrame(),
        "statistics": _plain(res.statistics),
    }


def crosstab(row_values, col_values, alpha=0.05):
    from biblium.crosstabs import compute_crosstab

    pairs = [(_clean_id(r), _clean_id(c)) for r, c in zip(list(row_values), list(col_values))]
    pairs = [(r, c) for r, c in pairs if r is not None and c is not None]
    if len({r for r, _ in pairs}) < 2 or len({c for _, c in pairs}) < 2:
        raise ValueError("crosstab needs at least two non-missing levels in row and col")
    df = pd.DataFrame({"row": [r for r, _ in pairs], "col": [c for _, c in pairs]})
    res = compute_crosstab(df, row_var="row", col_var="col",
                           alpha=float(alpha), verbose=False)
    return {
        "n_rows": int(res.n_rows),
        "n_cols": int(res.n_cols),
        "n_total": int(res.n_total),
        "is_2x2": bool(res.is_2x2),
        "observed": res.observed.reset_index(),
        "expected": res.expected.reset_index(),
        "residuals": res.residuals.reset_index(),
        "chi_squared": _plain(res.chi_squared),
        "fisher": _plain(res.fisher) if res.fisher is not None else None,
        "effect_size": _plain(res.effect_size),
        "interpretation": res.interpretation,
    }


def correlate(values, names, method="pearson", alpha=0.05):
    from biblium.correlation import compute_correlation

    df = pd.DataFrame({str(k): list(v) for k, v in zip(names, values)})
    res = compute_correlation(df, variables=[str(k) for k in names],
                              method=method, alpha=float(alpha), verbose=False)
    return {
        "method": res.method_name,
        "n_significant": int(res.n_significant),
        "n_total_pairs": int(res.n_total_pairs),
        "corr_matrix": res.corr_matrix,
        "p_matrix": res.p_matrix,
        "pairs": pd.DataFrame(_plain(res.pairs)) if res.pairs else pd.DataFrame(),
    }


def citation_patterns(titles, years, citations, dois, use_openalex=True,
                      max_papers=500, min_age=3):
    from biblium.citation_patterns import analyze_citation_patterns

    df = pd.DataFrame({
        "Title": list(titles),
        "Year": list(years),
        "Cited by": list(citations),
        "DOI": list(dois),
    })
    res = analyze_citation_patterns(df, use_openalex=bool(use_openalex),
                                    max_papers=int(max_papers),
                                    min_age=int(min_age), verbose=False)
    return {
        "data_source": res.data_source,
        "n_papers": int(res.n_papers),
        "n_analyzed": int(res.n_analyzed),
        "trajectories": res.to_dataframe(),
        "summary": res.get_pattern_summary(),
    }


def rao_stirling(counts, names):
    from biblium.reference_diversity import compute_rao_stirling

    dist = {str(k): int(v) for k, v in zip(names, counts)}
    return {"rao_stirling": float(compute_rao_stirling(dist, None))}


def geo_countries(titles, years, cited, countries, keywords, authors):
    from biblium.addons.geographic_analysis import analyze_countries

    df = pd.DataFrame({
        "Title": list(titles),
        "Year": list(years),
        "Cited by": list(cited),
        "Country": list(countries),
        "Author Keywords": list(keywords),
        "Authors": list(authors),
    })
    metrics, table = analyze_countries(df, country_col="Country", citations_col="Cited by",
                                       year_col="Year", keywords_col="Author Keywords",
                                       authors_col="Authors", verbose=False)
    return {"n_countries": len(metrics), "table": table}


def topic_models(texts, n_topics=None, max_topics=10, model="LDA"):
    from biblium.utilsbib_modules.topic_modeling import (
        topic_modeling, get_topic_summary, compute_topic_coherence)

    df = pd.DataFrame({"text": list(texts)})
    kw = dict(model_type=model, max_topics=int(max_topics))
    if n_topics is not None:
        kw["n_topics"] = int(n_topics)
    weights_df, topics_df = topic_modeling(df, text_column="text", **kw)
    # biblium 2.19 rotula topicos como "Topic 1", mas get_topic_summary()/
    # compute_topic_coherence() fazem int(topic): normalizar para o inteiro
    # final preserva o calculo do biblium sem aproximar nada
    if "Topic" in topics_df.columns:
        import re as _re
        def _tid(v):
            m = _re.search(r"(\d+)\s*$", str(v))
            return int(m.group(1)) if m else v
        topics_df = topics_df.copy()
        topics_df["Topic"] = topics_df["Topic"].map(_tid)
    summary = get_topic_summary(topics_df)
    coher = compute_topic_coherence(df, text_column="text", topics_df=topics_df)
    rows = []
    for tid, terms in summary.items():
        rows.append({"topic": int(tid), "terms": "; ".join(terms),
                     "coherence": float(coher.get(tid, float("nan")))})
    return {"topics": topics_df, "weights": weights_df, "summary": pd.DataFrame(rows)}
def disruption(citing_ids, cited_ids, focal_ids, focal_refs):
    from biblium.disruption import compute_disruption_for_paper

    network = {}
    cited_by = {}
    for a, b in zip(list(citing_ids), list(cited_ids)):
        network.setdefault(str(a), set()).add(str(b))
        cited_by.setdefault(str(b), set()).add(str(a))
    rows = []
    for f, refs in zip(list(focal_ids), list(focal_refs)):
        f = str(f)
        r = compute_disruption_for_paper(f, set(map(str, list(refs))),
                                         set(cited_by.get(f, ())), network, cited_by)
        rows.append({"focal_id": f, "N_i": int(r["n_i"]), "N_j": int(r["n_j"]),
                     "N_k": int(r["n_k"]), "disruption": float(r["cd_index"]),
                     "interpretation": r["interpretation"]})
    return {"table": pd.DataFrame(rows)}


def sdg_labels(titles, abstracts, text="abstract"):
    from biblium.sdg_identifier import identify_sdgs
    import contextlib
    import io

    df = pd.DataFrame({"Title": list(titles), "Abstract": list(abstracts)})
    col = "Abstract" if text == "abstract" else "Title"
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        res = identify_sdgs(df, text_column=col,
                            return_perspectives=False, return_dimensions=False)
    keep = [c for c in res.columns if c.startswith("SDG")]
    out = res[keep].copy()
    out.insert(0, "n_sdgs", out.sum(axis=1).astype(int))
    return {"sdg": out}


def classify_groups(records, group_matrix):
    from biblium.bibclass import BiblioGroupClassifier

    df = _to_frame(records)
    gm = _to_frame(group_matrix)
    gm.index = df.index
    clf = BiblioGroupClassifier(df=df, db="", group_desc=gm, res_folder=None,
                                preprocess_level=0, force_type="binary",
                                text_columns=["Title"])
    clf.prepare_features(features_columns=["Year"])
    import warnings
    with warnings.catch_warnings():
        warnings.simplefilter("ignore")
        perf = clf.classify_groups(method="cross_validation", multilabel=False)
    rows = []
    for grp, models in perf.items():
        for model, metrics in models.items():
            row = {"group": str(grp), "model": str(model)}
            row.update(_plain(metrics))
            rows.append(row)
    return {"performance": pd.DataFrame(rows) if rows else pd.DataFrame()}


# ---------------------------------------------------------------------------
# Fase C (itens 31-39): indicadores biblium 2.19 via BiblioStats
# Assinaturas conferidas no wheel biblium 2.19.1 (bibstats.py,
# extensions_219.py, indicators.py, dual_map.py, term_extraction.py).
# ---------------------------------------------------------------------------

def bridge_info():
    """Installed biblium version and which 2.19 methods it provides."""
    from biblium import BiblioStats
    names = ["citation_css", "percentile_indicators", "reference_age",
             "concentration", "rpys_patterns", "dual_map", "extract_terms",
             "methods_text"]
    info = {"biblium_version": _biblium_version()}
    for n in names:
        info[n] = bool(callable(getattr(BiblioStats, n, None)))
    try:
        from biblium import BiblioGroupAnalysis
        info["association_tests"] = bool(
            callable(getattr(BiblioGroupAnalysis, "association_tests", None)))
    except Exception:
        info["association_tests"] = False
    return info


def citation_css(records, by_year=False, n_classes=4, min_year_size=10):
    bib = _stats(records)
    summary = _quiet(_require_method(bib, "citation_css"),
                     by_year=bool(by_year), n_classes=int(n_classes),
                     min_year_size=int(min_year_size), plot=False)
    classes = pd.DataFrame({
        "Title": bib.df.get("Title", pd.Series([""] * len(bib.df))),
        "Year": bib.df.get("Year"),
        "Cited by": bib.df.get("Cited by"),
        "CSS Class": bib.df.get("CSS Class"),
    })
    return {"summary": _frame(summary), "classes": _frame(classes)}


def percentile_indicators(records, entity="Source title", min_docs=1,
                          top_n=50, thresholds=(10.0, 1.0)):
    bib = _stats(records)
    thr = tuple(float(t) for t in thresholds)
    sort_by = "PP(top %g%%)" % thr[0] if thr else "P"
    table = _quiet(_require_method(bib, "percentile_indicators"),
                   entity=entity, min_docs=int(min_docs),
                   top_n=None if top_n is None else int(top_n),
                   thresholds=thr, sort_by=sort_by)
    return {"table": _frame(table)}


def reference_age(records, price_window=5):
    bib = _stats(records)
    by_year = _quiet(_require_method(bib, "reference_age"),
                     references_col="References",
                     price_window=int(price_window),
                     add_to_df=True, plot=False)
    overall = _plain(getattr(bib, "reference_age_stats", {}) or {})
    cols = [c for c in ("N refs", "N refs with year", "Mean ref age",
                        "Median ref age", "Price index", "Max ref age")
            if c in bib.df.columns]
    per_doc = bib.df[cols].copy() if cols else pd.DataFrame()
    if "Title" in bib.df.columns:
        per_doc.insert(0, "Title", bib.df["Title"].values)
    return {"by_year": _frame(by_year), "overall": overall,
            "per_doc": _frame(per_doc)}


def concentration(records, entity="Authors", value_col=None):
    bib = _stats(records)
    table = _quiet(_require_method(bib, "concentration"),
                   entity=entity, value_col=value_col, plot=False)
    stats_all = getattr(bib, "concentration_stats", {}) or {}
    # a chave e a coluna resolvida pelo biblium; com uma so analise, e unica
    stats = {}
    for v in stats_all.values():
        stats = dict(v)
    lx = stats.pop("lorenz_x", [])
    ly = stats.pop("lorenz_y", [])
    lorenz = pd.DataFrame({"x": list(lx), "y": list(ly)})
    return {"table": _frame(table), "stats": _plain(stats),
            "lorenz": lorenz}


def rpys_patterns(records, min_citations=3, median_mode="centered",
                  median_window=5):
    bib = _stats(records)
    patterns = _quiet(_require_method(bib, "rpys_patterns"),
                      references_col="References",
                      min_citations=int(min_citations),
                      median_mode=str(median_mode),
                      median_window=int(median_window), plot=False)
    return {
        "rpys": _frame(getattr(bib, "rpys_ext_df", None)),
        "patterns": _frame(patterns),
        "summary": _frame(getattr(bib, "reference_pattern_summary_df", None)),
        "timeseries": _frame(getattr(bib, "reference_timeseries_df", None)),
    }


def dual_map(records, level="Area", fractional=True, min_flow=1):
    bib = _stats(records)
    flows = _quiet(_require_method(bib, "dual_map"),
                   level=str(level), fractional=bool(fractional),
                   min_flow=float(min_flow), references_col="References",
                   plot=False)
    stats = dict(getattr(bib, "dual_map_stats", {}) or {})
    for k in ("citing_totals", "cited_totals"):
        if k in stats:
            stats[k] = _plain(stats[k])
    return {
        "flows": _frame(flows),
        "matrix": _labelled(getattr(bib, "dual_map_matrix_df", None)),
        "summary": _frame(getattr(bib, "dual_map_summary_df", None)),
        "stats": _plain(stats),
    }


def extract_terms(records, columns=("Title", "Abstract"), max_len=3,
                  min_occurrences=2, share=0.6):
    bib = _stats(records)
    cols = tuple(str(c) for c in columns)
    scores = _quiet(_require_method(bib, "extract_terms"),
                    columns=cols, max_len=int(max_len),
                    min_occurrences=int(min_occurrences),
                    share=float(share), add_column=False, plot=False)
    return {
        "terms": _frame(scores),
        "term_list": [str(t) for t in (getattr(bib, "term_list", []) or [])],
        "cooccurrence": _labelled(getattr(bib, "term_cooccurrence_df", None)),
    }


_METHODS_ANALYSES = {
    "citation_css": lambda bib: bib.citation_css(plot=False),
    "percentile_indicators": lambda bib: bib.percentile_indicators(
        entity="Source title", min_docs=1),
    "reference_age": lambda bib: bib.reference_age(plot=False),
    "concentration": lambda bib: bib.concentration(entity="Authors",
                                                   plot=False),
    "rpys_patterns": lambda bib: bib.rpys_patterns(plot=False),
    "dual_map": lambda bib: bib.dual_map(plot=False),
    "extract_terms": lambda bib: bib.extract_terms(min_occurrences=2,
                                                   add_column=False,
                                                   plot=False),
}


def methods_text(records, language="en", include_references=True,
                 analyses=None):
    bib = _stats(records)
    for name in (analyses or []):
        fn = _METHODS_ANALYSES.get(str(name))
        if fn is None:
            raise ValueError("unknown analysis for methods_text: %r" % (name,))
        _require_method(bib, str(name))
        _quiet(fn, bib)
    text = _quiet(_require_method(bib, "methods_text"),
                  language=str(language),
                  include_references=bool(include_references))
    return {"text": str(text)}


def association_tests(records, group_matrix, entity="keyword",
                      permutations=999, random_state=None):
    """Permutation association tests (item 39).

    biblium 2.19.1 advertises BiblioGroupAnalysis.association_tests(
    permutations=999) in its README, but the published wheel does not
    implement it (verified 2026-12-26). Prefer it when present; otherwise
    use the equivalent permutation inference of associate_author_keywords/
    associate_authors (inference="both") and say so in method_used.
    """
    from biblium.bibgroup import BiblioGroup

    df = _to_frame(records)
    gm = _to_frame(group_matrix)
    gm.index = df.index
    bg = _quiet(BiblioGroup, df=df, db="", group_desc=gm, res_folder=None,
                preprocess_level=0, force_type="binary")

    native = getattr(bg, "association_tests", None)
    if callable(native):
        res = _quiet(native, permutations=int(permutations))
        extra = None
        if isinstance(res, pd.DataFrame):
            extra = {"table": _frame(res)}
            res = {}
        elif isinstance(res, dict):
            extra = {"raw_keys": [str(k) for k in res.keys()]}
        else:
            extra = {"raw_type": type(res).__name__}
            res = {}
        get = (lambda k, d=None: res.get(k, d)) if isinstance(res, dict) \
            else (lambda k, d=None: getattr(res, k, d))
        return {
            "method_used": "BiblioGroupAnalysis.association_tests",
            "permutations": int(get("permutations", permutations)),
            "chi_square": float(get("chi_square", get("chi2", np.nan))),
            "p_value": float(get("p_value", get("p", np.nan))),
            "cramers_v": float(get("cramers_v", np.nan)),
            "cramers_v_p": float(get("cramers_v_p", np.nan)),
            "observed": pd.DataFrame(),
            "residuals_p_adjusted": None,
            "extra": extra,
        }

    common = dict(
        include_stats=("chi2",),
        min_freq=1,
        filename=None,
        inference="both",
        n_permutations=int(permutations),
        random_state=None if random_state is None else int(random_state),
        permutation_tests=("chi2", "cramers_v", "residuals"),
        multiple_testing="bh",
    )
    if entity == "keyword":
        _quiet(bg.associate_author_keywords, **common)
        rel, cont = bg.author_keywords_associations, \
            bg.author_keywords_contingency
        used = "associate_author_keywords"
    elif entity == "author":
        _quiet(bg.associate_authors, **common)
        rel, cont = bg.authors_associations, bg.authors_contingency
        used = "associate_authors"
    else:
        raise ValueError("entity must be 'keyword' or 'author'")
    if rel is None:
        raise ValueError("Biblium selected no entities for the requested "
                         "analysis")
    obs = pd.DataFrame(np.asarray(cont, dtype=float),
                       index=cont.index, columns=cont.columns)
    padj = getattr(rel, "permutation_residuals_p_adj", None)
    return {
        "method_used": "%s (permutation inference; association_tests absent "
                       "in biblium %s)" % (used, _biblium_version()),
        "permutations": int(getattr(rel, "permutation_n", permutations)),
        "chi_square": float(getattr(rel, "permutation_chi2", np.nan)),
        "p_value": float(getattr(rel, "permutation_chi2_p", np.nan)),
        "cramers_v": float(getattr(rel, "permutation_cramers_v", np.nan)),
        "cramers_v_p": float(getattr(rel, "permutation_cramers_v_p", np.nan)),
        "observed": _labelled(obs),
        "residuals_p_adjusted": _labelled(padj) if padj is not None else None,
        "extra": {"disjoint": bool(getattr(rel, "permutation_disjoint",
                                           False)),
                  "seed": getattr(rel, "permutation_seed", random_state)},
    }
