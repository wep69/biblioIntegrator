#!/usr/bin/env python3
"""Generate the biblioIntegrator 0.5.0 cheatsheet (English, palette A).

Signatures and titles are taken verbatim from the package help pages
(man/*.Rd in the source tree); only whitespace is normalized for line
wrapping. Coverage is counted against NAMESPACE: every export() must be
placed exactly once, and coverage_map.csv records section/page/column
for each of the 127 exported functions.

Usage:
    python3 generate_cheatsheet.py [--source PATH_TO_PACKAGE] [--out DIR]

Defaults: source = <biblioIntegrator>/working (relative to this file),
out = the directory containing this script.
"""
import argparse
import csv
import re
import sys
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch, Rectangle
from PIL import ImageFont

# ---------------------------------------------------------------- palette A
NAVY = "#10243E"
BLUE = "#2563EB"
SKY = "#38BDF8"
CREAM = "#F4F1E8"
GOLD = "#D9A441"
INK = "#16283F"        # body text (navy-derived)
MUTED = "#4A5A6E"      # titles / secondary text
CARD = "#FFFFFF"
CARD_EDGE = "#D8DEE8"
SIG_BG = "#EEF3FB"     # pale blue wash behind signatures

SANS = "DejaVu Sans"
MONO = "DejaVu Sans Mono"

# ------------------------------------------------------------------- groups
# Thematic sections, in reading order. Every export appears exactly once;
# the script fails loudly if NAMESPACE and this table disagree.
SECTIONS = [
    ("1 · Import, harmonization & project", [
        "biblio_import", "biblio_import_pubmed", "as_biblio_project",
        "example_biblio", "biblio_health", "deduplicate_biblio",
        "reconcile_pids", "describe_biblio", "audit_biblio", "biblio_config",
        "form_groups", "form_plan", "validate_plan", "run_plan",
        "biblio_store", "biblio_load", "biblio_query", "export_biblio",
        "export_vosviewer", "to_bibliometrix", "to_biblium",
    ]),
    ("2 · Open APIs & geography", [
        "fetch_openalex", "fetch_opencitations", "enrich_countries",
    ]),
    ("3 · Metrics, groups & comparison", [
        "biblio_metrics", "leiden_indicators", "normalized_citations",
        "citation_trajectory", "citation_velocity", "compare_groups",
        "compare_sources", "sensitivity_analysis", "association_residuals",
        "group_ca", "group_mca", "reference_diversity",
        "interdisciplinarity_div", "thematic_strategic_map",
    ]),
    ("4 · Frontier scientometrics", [
        "disruption_index", "disruption_suite", "disruption_audit",
        "validate_disruption", "rpys", "sleeping_beauties",
    ]),
    ("5 · Networks", [
        "bibliographic_network", "network_centrality", "network_communities",
        "network_stability", "biblio_network_stability",
    ]),
    ("6 · Bootstrap & permutation", [
        "biblio_boot", "biblio_boot_impact", "biblio_boot_percentiles",
        "biblio_boot_author", "biblio_boot_disruption", "biblio_boot_diversity",
        "biblio_perm_groups",
    ]),
    ("7 · Bayesian models", [
        "biblio_bayes_shrinkage", "biblio_bayes_glmmtmb",
        "biblio_bayes_citations", "biblio_bayes_changepoint",
        "biblio_bayes_changepoint_full", "biblio_bayes_compare",
        "biblio_bayes_decide", "biblio_bayes_sensitivity",
    ]),
    ("8 · Biblium backend (Python)", [
        "biblium_compare_groups", "biblium_compare_means",
        "biblium_association_tests", "biblium_crosstab", "biblium_correlate",
        "biblium_classify_groups", "biblium_diversity", "biblium_concentration",
        "biblium_percentile_indicators", "biblium_citation_css",
        "biblium_citation_patterns", "biblium_reference_age",
        "biblium_representativeness", "biblium_geo", "biblium_dual_map",
        "biblium_main_path", "biblium_extract_terms", "biblium_topics",
        "biblium_sdg", "biblium_rpys_patterns", "biblium_methods_text",
    ]),
    ("9 · Temporal & text", [
        "temporal_growth", "trend_topics", "term_frequency", "tfidf_terms",
        "concept_ngrams", "concept_cooccurrence",
    ]),
    ("10 · LLM & semantic search", [
        "llm_configure", "llm_get_config", "llm_status", "llm_summarize",
        "llm_classify", "llm_topic_discovery", "llm_gap_analysis",
        "llm_query_expand", "llm_citation_context", "semantic_search",
    ]),
    ("11 · Reporting, plots & app", [
        "biblio_report", "biblio_methods_text", "biblio_checklist",
        "biblio_table", "theme_biblio_pub", "biblio_save_figure",
        "biblio_plot_annual", "biblio_plot_sources", "biblio_plot_terms",
        "biblio_plot_citations", "biblio_plot_trajectory",
        "biblio_plot_stability", "biblio_plot_shrinkage",
        "biblio_plot_strategic", "biblio_plot_disruption", "biblio_plot_rpys",
        "biblio_plot_network_stability", "biblio_plot_prisma_global",
        "biblio_app",
    ]),
    ("12 · Backends & validation", [
        "backend_status", "biblium_backend_status", "biblium_require_backend",
        "install_biblium_backend", "enable_python_backend",
        "python_backend_status", "validate_biblium",
    ]),
]

# ---------------------------------------------------------------- Rd parsing
def rd_section(text, name):
    """Return the brace-balanced body of \\name{...} (first occurrence)."""
    m = re.search(r"\\" + name + r"\s*\{", text)
    if not m:
        return ""
    i, depth, j = m.end(), 1, m.end()
    while j < len(text) and depth:
        if text[j] == "\\" and j + 1 < len(text) and text[j + 1] in "{}%\\":
            j += 2
            continue
        if text[j] == "{":
            depth += 1
        elif text[j] == "}":
            depth -= 1
        j += 1
    return text[i:j - 1]


def rd_unescape(s):
    """Render Rd escapes as they appear in the help page (\\% -> %)."""
    return s.replace("\\%", "%").replace("\\{", "{").replace("\\}", "}")


def load_package(source):
    ns = (source / "NAMESPACE").read_text(encoding="utf-8")
    exports = re.findall(r"^export\(([^)]+)\)", ns, re.M)
    desc = (source / "DESCRIPTION").read_text(encoding="utf-8")
    version = re.search(r"^Version:\s*(\S+)", desc, re.M).group(1)
    license_ = re.search(r"^License:\s*(.+)$", desc, re.M).group(1).strip()

    docs = {}
    for rd in sorted((source / "man").glob("*.Rd")):
        text = rd.read_text(encoding="utf-8", errors="replace")
        title = re.sub(r"\s+", " ", rd_unescape(rd_section(text, "title"))).strip()
        usage = re.sub(r"\s+", " ", rd_unescape(rd_section(text, "usage"))).strip()
        for alias in re.findall(r"\\alias\{([^}]+)\}", text):
            docs.setdefault(alias.strip(), (rd.name, title, usage))
    return exports, version, license_, docs


# ------------------------------------------------------------------- layout
PAGE_W, PAGE_H = 297.0, 210.0          # A4 landscape, mm
MARGIN = 9.0
GUTTER = 5.0
COL_W = (PAGE_W - 2 * MARGIN - 2 * GUTTER) / 3
COL_X = [MARGIN + i * (COL_W + GUTTER) for i in range(3)]
TOP_P1 = PAGE_H - 40.0                 # below the page-1 banner
TOP_PN = PAGE_H - 16.0                 # below the slim running header
BOTTOM = 11.0                          # above the footer

NAME_PT, TITLE_PT, SIG_PT = 8.6, 7.4, 6.9
LINE = 3.38                            # mm per text line
PAD = 1.9                              # card inner padding, mm
MM_PER_PT = 25.4 / 72.0

_font_cache = {}


def text_width_mm(s, pt, bold=False, mono=False):
    """Width of s at pt points, measured with the real DejaVu metrics."""
    if mono:
        return len(s) * 0.602 * pt * MM_PER_PT  # DejaVu Sans Mono advance
    key = (pt, bold)
    if key not in _font_cache:
        path = "/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf" % (
            "-Bold" if bold else "")
        _font_cache[key] = ImageFont.truetype(path, int(pt * 4))
    return _font_cache[key].getlength(s) / 4 * MM_PER_PT


def wrap_words(s, pt, width_mm, bold=False):
    lines, cur = [], ""
    for word in s.split():
        trial = word if not cur else cur + " " + word
        if text_width_mm(trial, pt, bold) <= width_mm or not cur:
            cur = trial
        else:
            lines.append(cur)
            cur = word
    if cur:
        lines.append(cur)
    return lines


def wrap_signature(sig, width_mm):
    """Wrap a signature verbatim: only line breaks are added, breaking
    after commas / opening parens / spaces. No character is changed."""
    max_chars = int(width_mm / (0.602 * SIG_PT * MM_PER_PT))
    lines, cur = [], ""
    # tokens keep their trailing separator so rejoining is lossless
    tokens = re.findall(r"[^,(\s]+(?:,|\(|\s)?|,\s?|\(\s?|\s+", sig)
    for tok in tokens:
        if len(cur) + len(tok) <= max_chars or not cur.strip():
            cur += tok
        else:
            lines.append(cur.rstrip())
            cur = "    " + tok.lstrip()  # hanging indent for continuations
    if cur.strip():
        lines.append(cur.rstrip())
    return lines


class Card:
    def __init__(self, name, title, sig):
        self.name, self.title, self.sig = name, title, sig
        inner = COL_W - 2 * PAD
        self.title_lines = wrap_words(title, TITLE_PT, inner)
        self.sig_lines = wrap_signature(sig, inner - 1.6)
        self.height = (PAD + 3.7                                  # name line
                       + len(self.title_lines) * LINE
                       + 1.1                                      # gap
                       + len(self.sig_lines) * LINE + 1.4         # sig wash
                       + PAD - 0.8)


def layout(entries):
    """Flow section headers + cards down 3 columns, then new pages.
    Returns placements: list of (kind, payload, page, col, y_top)."""
    placements = []
    page, col = 1, 0
    y = TOP_P1

    def advance(needed):
        nonlocal page, col, y
        if y - needed < BOTTOM:
            col += 1
            if col > 2:
                col, page = 0, page + 1
                y = TOP_PN
            else:
                y = TOP_P1 if page == 1 else TOP_PN

    for section, cards in entries:
        advance(8.0 + cards[0].height + 1.5)  # keep header with first card
        placements.append(("section", (section, len(cards)), page, col, y))
        y -= 8.0
        for card in cards:
            advance(card.height + 1.5)
            placements.append(("card", card, page, col, y))
            card.page, card.col = page, col
            y -= card.height + 1.5
        y -= 1.2  # breathing room between sections
    return placements, page


# ------------------------------------------------------------------ drawing
def new_page():
    fig = plt.figure(figsize=(PAGE_W / 25.4, PAGE_H / 25.4))
    ax = fig.add_axes([0, 0, 1, 1])
    ax.set_xlim(0, PAGE_W)
    ax.set_ylim(0, PAGE_H)
    ax.axis("off")
    ax.add_patch(Rectangle((0, 0), PAGE_W, PAGE_H, fc=CREAM, ec="none"))
    return fig, ax


def draw_banner(ax, version, n_exports, license_):
    ax.add_patch(Rectangle((0, PAGE_H - 33), PAGE_W, 33, fc=NAVY, ec="none"))
    ax.add_patch(Rectangle((0, PAGE_H - 34.2), PAGE_W, 1.2, fc=GOLD, ec="none"))
    # palette dots
    for i, c in enumerate([BLUE, SKY, CREAM, GOLD]):
        ax.add_patch(plt.Circle((PAGE_W - 34 + i * 7, PAGE_H - 10), 2.4,
                                fc=c, ec="none"))
    ax.text(MARGIN, PAGE_H - 13.5, "biblioIntegrator", fontsize=25,
            fontfamily=SANS, fontweight="bold", color="white", va="center")
    ax.text(MARGIN + text_width_mm("biblioIntegrator", 25, bold=True) + 4,
            PAGE_H - 13.5, version, fontsize=13,
            fontfamily=MONO, color=SKY, va="center")
    ax.text(MARGIN, PAGE_H - 21.5,
            "Harmonized, comparative and network-based bibliometric analysis — cheatsheet",
            fontsize=10.5, fontfamily=SANS, color=CREAM, va="center")
    ax.text(MARGIN, PAGE_H - 27.5,
            f"{n_exports} exported functions · signatures & titles verbatim from man/*.Rd",
            fontsize=7.8, fontfamily=SANS, color="#B9C9DE", va="center")
    # workflow chips
    steps = ["Import", "Harmonize", "Compare", "Map networks",
             "Quantify uncertainty", "Report"]
    x = PAGE_W - MARGIN
    for step in reversed(steps):
        w = text_width_mm(step, 7.6, bold=True) + 6
        x -= w
        ax.add_patch(FancyBboxPatch((x, PAGE_H - 30.6), w - 1.6, 5.6,
                                    boxstyle="round,pad=0,rounding_size=1.4",
                                    fc=BLUE, ec="none"))
        ax.text(x + (w - 1.6) / 2, PAGE_H - 27.8, step, fontsize=7.6,
                fontfamily=SANS, fontweight="bold", color="white",
                ha="center", va="center")
        x -= 1.6


def draw_running_header(ax, version, page, n_pages):
    ax.add_patch(Rectangle((0, PAGE_H - 11), PAGE_W, 11, fc=NAVY, ec="none"))
    ax.add_patch(Rectangle((0, PAGE_H - 11.9), PAGE_W, 0.9, fc=GOLD, ec="none"))
    ax.text(MARGIN, PAGE_H - 5.5, f"biblioIntegrator {version} — cheatsheet",
            fontsize=10, fontfamily=SANS, fontweight="bold", color="white",
            va="center")
    ax.text(PAGE_W - MARGIN, PAGE_H - 5.5, f"page {page} of {n_pages}",
            fontsize=8, fontfamily=SANS, color=SKY, ha="right", va="center")


def draw_footer(ax, page, n_pages, license_):
    ax.text(MARGIN, 6.2,
            f"biblioIntegrator is {license_}. Signatures verbatim from the Rd help pages (whitespace only re-wrapped). "
            "Optional backends (Biblium, brms/cmdstanr, Rbeast, mcp, gt, flextable, LLM providers) are Suggests.",
            fontsize=6.8, fontfamily=SANS, color=MUTED, va="center")
    ax.text(PAGE_W - MARGIN, 6.2, f"{page} / {n_pages}", fontsize=7.5,
            fontfamily=MONO, color=MUTED, ha="right", va="center")


def draw_section(ax, label, count, col, y_top):
    x = COL_X[col]
    ax.add_patch(FancyBboxPatch((x, y_top - 6.6), COL_W, 6.6,
                                boxstyle="round,pad=0,rounding_size=1.2",
                                fc=BLUE, ec="none"))
    ax.add_patch(Rectangle((x, y_top - 6.6), 1.6, 6.6, fc=GOLD, ec="none"))
    ax.text(x + 3.6, y_top - 3.3, label, fontsize=8.8, fontfamily=SANS,
            fontweight="bold", color="white", va="center")
    ax.text(x + COL_W - 2.6, y_top - 3.3, str(count), fontsize=8.8,
            fontfamily=MONO, fontweight="bold", color=CREAM,
            ha="right", va="center")


def draw_card(ax, card, col, y_top):
    x = COL_X[col]
    y_bot = y_top - card.height
    ax.add_patch(FancyBboxPatch((x, y_bot), COL_W, card.height,
                                boxstyle="round,pad=0,rounding_size=1.4",
                                fc=CARD, ec=CARD_EDGE, lw=0.7))
    ax.add_patch(Rectangle((x, y_bot + 1.4), 1.1, card.height - 2.8,
                           fc=SKY, ec="none"))
    ty = y_top - PAD - 1.9
    ax.text(x + PAD + 0.8, ty, card.name, fontsize=NAME_PT, fontfamily=MONO,
            fontweight="bold", color=NAVY, va="center")
    ty -= 3.7
    for line in card.title_lines:
        ax.text(x + PAD + 0.8, ty, line, fontsize=TITLE_PT, fontfamily=SANS,
                color=MUTED, va="center")
        ty -= LINE
    ty -= 0.4
    sig_h = len(card.sig_lines) * LINE + 1.4
    ax.add_patch(FancyBboxPatch((x + PAD, ty - sig_h + 2.4),
                                COL_W - 2 * PAD, sig_h,
                                boxstyle="round,pad=0,rounding_size=1.0",
                                fc=SIG_BG, ec="none"))
    sy = ty + 0.5
    for line in card.sig_lines:
        ax.text(x + PAD + 1.6, sy, line, fontsize=SIG_PT, fontfamily=MONO,
                color=INK, va="center")
        sy -= LINE


# ---------------------------------------------------------------------- main
def main():
    here = Path(__file__).resolve().parent
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--source", type=Path,
                    default=here.parents[3] / "working",
                    help="package source tree (NAMESPACE + man/)")
    ap.add_argument("--out", type=Path, default=here,
                    help="output directory for PDF + coverage_map.csv")
    args = ap.parse_args()
    source, out = args.source, args.out
    out.mkdir(parents=True, exist_ok=True)

    exports, version, license_, docs = load_package(source)

    placed = [name for _, names in SECTIONS for name in names]
    assert len(placed) == len(set(placed)), "duplicate name in SECTIONS"
    missing = sorted(set(exports) - set(placed))
    extra = sorted(set(placed) - set(exports))
    assert not missing and not extra, f"missing={missing} extra={extra}"
    no_doc = [n for n in exports if n not in docs or not docs[n][2]]
    assert not no_doc, f"exports without Rd usage: {no_doc}"

    entries, meta = [], {}
    for section, names in SECTIONS:
        cards = []
        for name in names:
            rd_file, title, usage = docs[name]
            assert name + "(" in usage.replace(" ", ""), \
                f"usage in {rd_file} does not contain {name}(...): {usage}"
            card = Card(name, title, usage)
            card.section, card.rd_file = section, rd_file
            cards.append(card)
            meta[name] = card
        entries.append((section, cards))

    placements, n_pages = layout(entries)

    pdf_path = out / "biblioIntegrator-cheatsheet.pdf"
    from matplotlib.backends.backend_pdf import PdfPages
    with PdfPages(pdf_path) as pdf:
        for page in range(1, n_pages + 1):
            fig, ax = new_page()
            if page == 1:
                draw_banner(ax, version, len(exports), license_)
            else:
                draw_running_header(ax, version, page, n_pages)
            draw_footer(ax, page, n_pages, license_)
            for kind, payload, p, col, y_top in placements:
                if p != page:
                    continue
                if kind == "section":
                    draw_section(ax, payload[0], payload[1], col, y_top)
                else:
                    draw_card(ax, payload, col, y_top)
            pdf.savefig(fig)
            plt.close(fig)

    csv_path = out / "coverage_map.csv"
    with open(csv_path, "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["export", "section", "page", "column", "rd_file",
                    "title", "signature"])
        for name in exports:  # NAMESPACE order
            c = meta[name]
            w.writerow([name, c.section, c.page, c.col + 1, c.rd_file,
                        c.title, c.sig])

    covered = sum(1 for n in exports if n in meta)
    print(f"biblioIntegrator {version}: coverage {covered}/{len(exports)} "
          f"exports, {n_pages} pages")
    print(f"  PDF : {pdf_path}")
    print(f"  CSV : {csv_path}")
    if covered != len(exports):
        sys.exit(1)


if __name__ == "__main__":
    main()
