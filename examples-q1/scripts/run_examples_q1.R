#!/usr/bin/env Rscript
## biblioIntegrator 0.5.0 -- six README examples, Q1 tables/figures (EN, palette A)
## Reproduce: Rscript scripts/run_examples_q1.R   (from staging/examples-q1/)
## Palette A: navy #10243E, blue #2563EB, sky #38BDF8, cream #F4F1E8, gold #D9A441
.libPaths(c(file.path(getwd(), "rlib"), .libPaths()))
suppressMessages({library(biblioIntegrator); library(ggplot2); library(grid)})
options(stringsAsFactors = FALSE)
NAVY <- "#10243E"; BLUE <- "#2563EB"; SKY <- "#38BDF8"; CREAM <- "#F4F1E8"; GOLD <- "#D9A441"
stopifnot(as.character(packageVersion("biblioIntegrator")) == "0.5.0")
dir.create("tables", showWarnings = FALSE); dir.create("figures", showWarnings = FALSE)
dir.create("verification", showWarnings = FALSE)

theme_q1 <- function(base = 11) theme_minimal(base_size = base, base_family = "sans") +
  theme(text = element_text(colour = NAVY),
        plot.title = element_text(face = "bold", size = base + 2, colour = NAVY, hjust = 0),
        plot.subtitle = element_text(size = base - 1, colour = "#44546A", hjust = 0),
        plot.caption = element_text(size = base - 2.5, colour = "#5A6B80", hjust = 0),
        axis.title = element_text(face = "bold", size = base - 0.5),
        axis.text = element_text(colour = NAVY, size = base - 1),
        panel.grid.major = element_line(colour = "#E3E8EF", linewidth = 0.35),
        panel.grid.minor = element_blank(),
        panel.background = element_rect(fill = "white", colour = NA),
        plot.background = element_rect(fill = "white", colour = NA),
        legend.title = element_text(face = "bold", size = base - 1),
        legend.text = element_text(size = base - 1),
        legend.position = "bottom",
        strip.text = element_text(face = "bold", colour = NAVY),
        plot.margin = margin(10, 14, 10, 10))
save_fig <- function(p, stem, w = 7.2, h = 4.6) {
  ggsave(file.path("figures", paste0(stem, ".png")), p, width = w, height = h, dpi = 400, bg = "white")
  ggsave(file.path("figures", paste0(stem, ".pdf")), p, width = w, height = h, device = cairo_pdf, bg = "white")
  ggsave(file.path("figures", paste0(stem, ".svg")), p, width = w, height = h, device = svglite::svglite, bg = "white")
  cat("figure:", stem, "\n")
}
fmt <- function(z, d = 3) formatC(z, format = "f", digits = d)
checks <- list()
check <- function(id, observed, expected, tol = 5e-4) {
  observed <- as.numeric(observed); expected <- as.numeric(expected)
  ok <- length(observed) == length(expected) && all(abs(observed - expected) <= tol)
  checks[[length(checks) + 1]] <<- data.frame(check = id, n_values = length(expected),
    max_abs_diff = if (length(observed) == length(expected)) max(abs(observed - expected)) else NA,
    status = if (ok) "PASS" else "FAIL")
  if (!ok) warning("CHECK FAILED: ", id)
  invisible(ok)
}

## ---------- table writers: CSV / Markdown / LaTeX booktabs / PDF ----------
tex_escape <- function(s) { s <- gsub("\\\\", "\\\\textbackslash{}", s); s <- gsub("%", "\\\\%", s)
  s <- gsub("&", "\\\\&", s); s <- gsub("_", "\\\\_", s); s <- gsub("#", "\\\\#", s); s }
wrap_text <- function(s, width) { # width in characters, returns lines
  unlist(lapply(strsplit(s, "\n", fixed = TRUE)[[1]], function(part)
    if (nchar(part) <= width) part else strwrap(part, width = width)))
}
table_pdf <- function(disp, caption, note, file, align, col_w = NULL, wrap_chars = NULL) {
  nc <- ncol(disp); nr <- nrow(disp)
  headers <- names(disp)
  if (is.null(wrap_chars)) wrap_chars <- rep(Inf, nc)
  cells <- lapply(seq_len(nc), function(j) lapply(as.character(disp[[j]]),
    function(s) if (is.finite(wrap_chars[j])) wrap_text(s, wrap_chars[j]) else s))
  head_lines <- lapply(seq_len(nc), function(j)
    if (is.finite(wrap_chars[j])) wrap_text(headers[j], wrap_chars[j]) else headers[j])
  fs <- 9.5
  measure <- function(lines, bold = FALSE) max(sapply(lines, function(s)
    stringWidth(s) |> convertUnit("inches", valueOnly = TRUE))) # placeholder, replaced below
  # measure with grid text grobs at font size fs
  tw <- function(s, bold = FALSE) convertWidth(stringWidth(s), "inches", valueOnly = TRUE) *
    (fs / 12) * ifelse(bold, 1.06, 1)
  if (is.null(col_w)) {
    col_w <- sapply(seq_len(nc), function(j) max(tw(head_lines[[j]], TRUE),
      max(sapply(cells[[j]], function(l) max(tw(l)))))) + 0.22
    col_w <- pmax(col_w, 0.62)
  }
  W <- sum(col_w) + 0.5
  row_lines <- sapply(seq_len(nr), function(i) max(sapply(cells, function(col) length(col[[i]]))))
  head_n <- max(sapply(head_lines, length))
  lh <- 0.185; cap_lines <- wrap_text(caption, floor(W * 11)); note_lines <- wrap_text(paste0("Note. ", note), floor(W * 12.5))
  H <- 0.35 + length(cap_lines) * 0.21 + 0.12 + head_n * lh + sum(row_lines) * lh +
       0.16 + length(note_lines) * 0.165 + 0.3
  cairo_pdf(file, width = W, height = H, family = "serif")
  grid.newpage(); pushViewport(viewport(x = 0.25, y = 0.15, width = W - 0.5, height = H - 0.3,
                                        just = c("left", "bottom"), default.units = "inches"))
  y <- H - 0.45
  for (ln in cap_lines) { grid.text(ln, x = 0, y = y, just = c("left", "top"), default.units = "inches",
    gp = gpar(fontsize = 11, fontface = "bold", col = NAVY, fontfamily = "serif")); y <- y - 0.21 }
  y <- y - 0.08; top <- y
  grid.lines(x = c(0, sum(col_w)), y = c(top, top), default.units = "inches",
             gp = gpar(col = NAVY, lwd = 1.6))
  xs <- cumsum(c(0, col_w))
  draw_row <- function(lines_list, y_top, bold = FALSE) {
    n <- max(sapply(lines_list, length))
    for (j in seq_len(nc)) {
      xx <- switch(align[j], l = xs[j] + 0.07, r = xs[j + 1] - 0.07, c = (xs[j] + xs[j + 1]) / 2)
      jj <- switch(align[j], l = "left", r = "right", c = "centre")
      for (k in seq_along(lines_list[[j]]))
        grid.text(lines_list[[j]][k], x = xx, y = y_top - 0.045 - (k - 1) * lh,
                  just = c(jj, "top"), default.units = "inches",
                  gp = gpar(fontsize = fs, fontface = if (bold) "bold" else "plain",
                            col = NAVY, fontfamily = "serif"))
    }
    y_top - n * lh - 0.03
  }
  y <- draw_row(head_lines, top, bold = TRUE)
  grid.lines(x = c(0, sum(col_w)), y = c(y + 0.015, y + 0.015), default.units = "inches",
             gp = gpar(col = NAVY, lwd = 0.8))
  for (i in seq_len(nr)) y <- draw_row(lapply(cells, function(col) col[[i]]), y)
  grid.lines(x = c(0, sum(col_w)), y = c(y + 0.02, y + 0.02), default.units = "inches",
             gp = gpar(col = NAVY, lwd = 1.6))
  y <- y - 0.06
  for (ln in note_lines) { grid.text(ln, x = 0, y = y, just = c("left", "top"), default.units = "inches",
    gp = gpar(fontsize = 8.5, col = "#44546A", fontfamily = "serif")); y <- y - 0.165 }
  popViewport(); dev.off()
}
write_table <- function(raw, disp, stem, caption, note, align, label,
                        col_w = NULL, wrap_chars = NULL) {
  write.csv(raw, file.path("tables", paste0(stem, ".csv")), row.names = FALSE)
  md <- c(paste0("**", caption, "**"), "",
          paste0("| ", paste(names(disp), collapse = " | "), " |"),
          paste0("|", paste(ifelse(align == "l", ":---", ifelse(align == "r", "---:", ":---:")), collapse = "|"), "|"),
          apply(disp, 1, function(r) paste0("| ", paste(gsub("\n", "<br>", r), collapse = " | "), " |")),
          "", paste0("*Note.* ", note))
  writeLines(md, file.path("tables", paste0(stem, ".md")))
  tex <- c("\\begin{table}[htbp]", "\\centering", paste0("\\caption{", tex_escape(sub("^Table [0-9a-z]+\\. ", "", caption)), "}"),
           paste0("\\label{", label, "}"), paste0("\\begin{tabular}{", paste(align, collapse = ""), "}"),
           "\\toprule", paste0(paste(tex_escape(names(disp)), collapse = " & "), " \\\\"),
           "\\midrule",
           apply(disp, 1, function(r) paste0(paste(tex_escape(gsub("\n", " ", r)), collapse = " & "), " \\\\")),
           "\\bottomrule", "\\end{tabular}", "\\par\\vspace{2pt}",
           paste0("{\\footnotesize \\textit{Note.} ", tex_escape(note), "}"), "\\end{table}")
  writeLines(tex, file.path("tables", paste0(stem, ".tex")))
  table_pdf(disp, caption, note, file.path("tables", paste0(stem, ".pdf")), align, col_w, wrap_chars)
  cat("table:", stem, "\n")
}

## ================= Example 1 =================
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
top5 <- head(m, 5)
li <- leiden_indicators(x, by = "source")
li_tab <- li$groups[, c("group","n_works","citations","mncs","pp_top_10","pp_top_20")]
p_pkg1 <- biblio_plot_trajectory(x)  # package plot executed as in README

check("Ex1 author metrics (README)", c(top5$documents, top5$citations, top5$h_index, top5$g_index, top5$m_index),
      c(30,37,27,36,33, 544,583,521,546,519, 16,15,14,13,13, 22,22,22,22,21, 1.6,1.5,1.4,1.3,1.3))
check("Ex1 author order", match(top5$author, c("Gomez E","Costa C","Lima D","Pereira W","Rao F")), 1:5)
check("Ex1 Leiden (README)", c(li_tab$n_works, li_tab$citations, li_tab$mncs, li_tab$pp_top_10, li_tab$pp_top_20),
      c(33,31,29,27, 519,415,563,353, 1.022,0.869,1.214,0.893, 0.109,0.071,0.117,0.104, 0.156,0.155,0.267,0.235))

write_table(
  data.frame(author = top5$author, documents = top5$documents, citations = top5$citations,
             h_index = top5$h_index, g_index = top5$g_index, m_index = round(top5$m_index, 3)),
  data.frame(Author = top5$author, Documents = top5$documents, Citations = top5$citations,
             "h-index" = top5$h_index, "g-index" = top5$g_index, "m-index" = fmt(top5$m_index, 1),
             check.names = FALSE),
  "table01a_author_metrics",
  "Table 1a. Author metrics in the simulated corpus (top five by h-index)",
  "Simulated corpus of 120 works (seed 42; 2015-2024). Authors ranked by h-index, then citations. The m-index is the h-index divided by academic age in years.",
  c("l","r","r","r","r","r"), "tab:author-metrics")

write_table(
  data.frame(source = li_tab$group, n_works = li_tab$n_works, citations = li_tab$citations,
             mncs = round(li_tab$mncs, 3), pp_top_10 = round(li_tab$pp_top_10, 3),
             pp_top_20 = round(li_tab$pp_top_20, 3)),
  data.frame(Source = li_tab$group, Works = li_tab$n_works, Citations = li_tab$citations,
             MNCS = fmt(li_tab$mncs), "PP(top 10%)" = fmt(li_tab$pp_top_10),
             "PP(top 20%)" = fmt(li_tab$pp_top_20), check.names = FALSE),
  "table01b_leiden_indicators",
  "Table 1b. Leiden indicators by source in the simulated corpus",
  "MNCS = mean normalized citation score, normalized within publication-year strata of the corpus itself; PP(top 10%) and PP(top 20%) are the proportions of works in the top 10% and 20% most cited, with fractional tie credit. Values are only as representative as the corpus.",
  c("l","r","r","r","r","r"), "tab:leiden")

traj <- p_pkg1$data
traj$panel <- factor(traj$panel, levels = c("Documents", "Citations"))
fig1 <- ggplot(traj, aes(year, value)) +
  geom_col(data = subset(traj, panel == "Documents"), fill = BLUE, width = 0.68) +
  geom_col(data = subset(traj, panel == "Citations"), fill = SKY, width = 0.68) +
  geom_line(data = subset(traj, panel == "Citations"), colour = GOLD, linewidth = 0.9) +
  geom_point(data = subset(traj, panel == "Citations"), colour = NAVY, fill = GOLD,
             shape = 21, size = 2.4, stroke = 0.7) +
  geom_text(aes(label = value), vjust = -0.45, size = 3, colour = NAVY) +
  facet_wrap(~panel, ncol = 1, scales = "free_y",
             labeller = as_labeller(c(Documents = "A. Documents per year",
                                      Citations = "B. Citations per year"))) +
  scale_x_continuous(breaks = 2015:2024) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.16))) +
  labs(title = "Annual production and citations (simulated corpus)",
       subtitle = sprintf("120 works, 2015-2024 (seed 42); %s citations in total",
                          format(sum(traj$value[traj$panel == "Citations"]), big.mark = ",")),
       x = "Publication year", y = "Count") + theme_q1()
save_fig(fig1, "figure01_trajectory", 7.2, 5.2)

## ================= Example 2 =================
b <- biblio_boot_impact(x, by = "source", B = 499, seed = 7)
est <- b$estimates[grepl("::mncs$", b$estimates$term), ]
est <- est[order(est$term), ]
p_pkg2 <- biblio_plot_stability(b)
check("Ex2 bootstrap MNCS (README)", c(est$estimate, est$se, est$ci90_lo, est$ci90_hi, est$ci95_lo, est$ci95_hi),
      c(0.893,1.214,0.869,1.022, 0.122,0.120,0.097,0.106, 0.687,1.005,0.739,0.866,
        1.089,1.380,1.047,1.192, 0.661,0.979,0.689,0.830, 1.136,1.451,1.084,1.244))
src <- sub("::mncs$", "", est$term)
write_table(
  data.frame(source = src, estimate = round(est$estimate, 3), se = round(est$se, 3),
             ci90_lo = round(est$ci90_lo, 3), ci90_hi = round(est$ci90_hi, 3),
             ci95_lo = round(est$ci95_lo, 3), ci95_hi = round(est$ci95_hi, 3)),
  data.frame(Source = src, "MNCS estimate" = fmt(est$estimate), SE = fmt(est$se),
             "90% CI lower" = fmt(est$ci90_lo), "90% CI upper" = fmt(est$ci90_hi),
             "95% CI lower" = fmt(est$ci95_lo), "95% CI upper" = fmt(est$ci95_hi),
             check.names = FALSE),
  "table02_bootstrap_mncs",
  "Table 2. Bootstrap uncertainty for normalized impact (MNCS) by source",
  "Percentile bootstrap intervals from B = 499 resamples (seed 7). MNCS = 1 is the corpus average within publication-year strata. No source is clearly separated from 1 at the 95% level.",
  c("l","r","r","r","r","r","r"), "tab:bootstrap-mncs")

est_plot <- est[order(est$estimate), ]; est_plot$source <- factor(sub("::mncs$", "", est_plot$term),
  levels = sub("::mncs$", "", est_plot$term))
fig2 <- ggplot(est_plot, aes(estimate, source)) +
  geom_vline(xintercept = 1, colour = GOLD, linetype = "dashed", linewidth = 0.9) +
  geom_errorbarh(aes(xmin = ci95_lo, xmax = ci95_hi), height = 0.16, colour = SKY, linewidth = 1.1) +
  geom_errorbarh(aes(xmin = ci90_lo, xmax = ci90_hi), height = 0, colour = BLUE, linewidth = 3.2) +
  geom_point(shape = 21, size = 3.6, fill = NAVY, colour = "white", stroke = 0.8) +
  geom_text(aes(x = 1.56, label = sprintf("%.3f [%.3f, %.3f]", estimate, ci95_lo, ci95_hi)),
            hjust = 0, size = 3.4, colour = NAVY) +
  annotate("text", x = 1, y = 4.42, label = "Corpus average (MNCS = 1)", colour = "#9A7422",
           size = 3.3, fontface = "italic") +
  scale_x_continuous(limits = c(0.58, 1.98), breaks = seq(0.6, 1.5, 0.2)) +
  labs(title = "Bootstrap stability of normalized impact (MNCS)",
       subtitle = "Point estimates with 90% (thick) and 95% (thin) percentile intervals; B = 499, seed 7",
       x = "Mean normalized citation score (MNCS)", y = NULL,
       caption = "Labels at right: estimate [95% CI].") + theme_q1()
save_fig(fig2, "figure02_bootstrap_stability", 7.2, 4.3)

## ================= Example 3 =================
set.seed(1)
dd <- data.frame(journal = rep(c("A","B","C","small"), c(200,200,200,5)),
  top10 = c(rbinom(200,1,0.30), rbinom(200,1,0.10), rbinom(200,1,0.18), c(1,1,0,1,0)))
fit <- biblio_bayes_shrinkage(dd, "journal", "beta_binomial", value = "top10", seed = 42)
fe <- fit$estimates
p_pkg3 <- biblio_plot_shrinkage(fit, rope = c(0.15, 0.25))
check("Ex3 shrinkage (README)", c(fe$n, fe$raw, fe$posterior_median, fe$weight_on_raw, fe$hdi95_lo, fe$hdi95_hi),
      c(200,200,200,5, 0.310,0.115,0.210,0.600, 0.304,0.124,0.212,0.350,
        0.944,0.944,0.944,0.296, 0.243,0.077,0.157,0.133, 0.369,0.171,0.267,0.702))
write_table(
  data.frame(group = fe$group, n = fe$n, raw = round(fe$raw, 3),
             posterior_median = round(fe$posterior_median, 3),
             weight_on_raw = round(fe$weight_on_raw, 3),
             hdi95_lo = round(fe$hdi95_lo, 3), hdi95_hi = round(fe$hdi95_hi, 3)),
  data.frame(Group = fe$group, n = fe$n, "Raw rate" = fmt(fe$raw),
             "Posterior median" = fmt(fe$posterior_median),
             "Weight on raw" = fmt(fe$weight_on_raw),
             "95% HDI lower" = fmt(fe$hdi95_lo), "95% HDI upper" = fmt(fe$hdi95_hi),
             check.names = FALSE),
  "table03_bayes_shrinkage",
  "Table 3. Bayesian shrinkage (partial pooling, level 1) of top-10% rates",
  "Beta-binomial conjugate posteriors in pure R (declared level 1: no Stan/brms/HMC; seed 42). The small group (n = 5) is shrunk from a raw rate of 0.600 towards the pooled mean, with a wide 95% highest-density interval (HDI) declaring its uncertainty.",
  c("l","r","r","r","r","r","r"), "tab:shrinkage")

fe_plot <- fe; fe_plot$y_num <- match(fe$group, c("small","C","B","A"))
fig3 <- ggplot(fe_plot, aes(y = y_num)) +
  annotate("rect", xmin = 0.15, xmax = 0.25, ymin = -Inf, ymax = Inf, fill = CREAM) +
  geom_vline(xintercept = c(0.15, 0.25), colour = GOLD, linetype = "dotted", linewidth = 0.8) +
  geom_segment(data = subset(fe_plot, group == "small"), inherit.aes = FALSE,
               aes(x = raw, xend = posterior_median, y = 1.32, yend = 1.32),
               arrow = arrow(length = unit(0.16, "cm"), type = "closed"),
               colour = GOLD, linewidth = 1.1) +
  annotate("text", x = 0.475, y = 1.45, label = "shrinkage", colour = "#9A7422",
           size = 3.3, fontface = "italic") +
  geom_errorbarh(aes(xmin = hdi95_lo, xmax = hdi95_hi), height = 0.14, colour = BLUE, linewidth = 1.1) +
  scale_y_continuous(breaks = 1:4, labels = c("small","C","B","A"), limits = c(0.35, 4.65)) +
  geom_point(aes(x = raw, colour = "Raw rate"), shape = 21, size = 3.6, fill = "white", stroke = 1.1) +
  geom_point(aes(x = posterior_median, colour = "Posterior median"), shape = 21, size = 3.8,
             fill = NAVY, stroke = 0.8) +
  annotate("text", x = 0.20, y = 4.42, label = "ROPE 0.15-0.25", colour = "#9A7422",
           size = 3.3, fontface = "italic") +
  scale_colour_manual(values = c("Raw rate" = GOLD, "Posterior median" = NAVY), name = NULL) +
  guides(colour = guide_legend(override.aes = list(size = 3.2))) +
  scale_x_continuous(limits = c(0, 0.78), breaks = seq(0, 0.7, 0.1)) +
  labs(title = "Shrinkage of top-10% rates towards the pooled mean",
       subtitle = "Posterior medians with 95% HDIs; arrow shows shrinkage of the small group (level-1 beta-binomial)",
       x = "Proportion in the top 10%", y = "Journal group") + theme_q1()
save_fig(fig3, "figure03_shrinkage", 7.2, 4.3)

## ================= Example 4 =================
mk <- function(f, ni, nj, nk) data.frame(
  citing_id = c(paste0(f,"i",seq_len(ni)), paste0(f,"j",seq_len(nj)), paste0(f,"k",seq_len(nk))),
  cited_id  = c(rep(f, ni + nj), rep(paste0(f,"R"), nk)))
edges <- rbind(mk("F1",9,2,3), mk("F2",2,8,4), mk("F3",5,5,5),
  data.frame(citing_id = c(paste0("F1j",1:2), paste0("F2j",1:8), paste0("F3j",1:5)),
             cited_id  = c(rep("F1R",2), rep("F2R",8), rep("F3R",5))))
fr <- data.frame(citing_id = c("F1","F2","F3"), cited_id = c("F1R","F2R","F3R"))
ds <- disruption_suite(citation_edges = edges, focal_references = fr)
p_pkg4 <- biblio_plot_disruption(ds)
check("Ex4 disruption (README)", c(ds$N_i, ds$N_j, ds$N_k, ds$DI1, ds$DI_star, ds$DI_hash),
      c(9,2,5, 2,8,5, 3,4,5, 0.500,-0.429,0.000, 0.643,0.143,0.333, 0.143,0.571,0.333))
check("Ex4 classification", match(ds$classification, c("disruptive","consolidating","dual")), 1:3)
write_table(
  data.frame(focal_id = ds$focal_id, N_i = ds$N_i, N_j = ds$N_j, N_k = ds$N_k,
             DI1 = round(ds$DI1, 3), DI_star = round(ds$DI_star, 3), DI_hash = round(ds$DI_hash, 3),
             classification = ds$classification),
  data.frame("Focal work" = ds$focal_id, "N(i)" = ds$N_i, "N(j)" = ds$N_j, "N(k)" = ds$N_k,
             DI1 = fmt(ds$DI1), "DI*" = fmt(ds$DI_star), "DI#" = fmt(ds$DI_hash),
             Classification = ds$classification, check.names = FALSE),
  "table04_disruption",
  "Table 4. Disruption indices on a synthetic citation network",
  "N(i) cites the focal work only, N(j) cites both the focal work and its references, and N(k) cites the references only. DI1 ranges from -1 (consolidating) to 1 (disruptive); DI* and DI# are bounded variants reported by disruption_suite().",
  c("l","r","r","r","r","r","r","l"), "tab:disruption")

ds_plot <- ds
fig4a <- ggplot(ds_plot, aes(DI1, DI_star, colour = classification)) +
  geom_hline(yintercept = 0.5, colour = "#C9D4E2", linetype = "dashed") +
  geom_vline(xintercept = 0, colour = "#C9D4E2", linetype = "dashed") +
  geom_point(size = 4.2) +
  geom_text(aes(label = focal_id), vjust = -1.1, size = 3.8, fontface = "bold", colour = NAVY) +
  scale_colour_manual(values = c(disruptive = BLUE, consolidating = GOLD, dual = SKY),
                      name = NULL) +
  scale_x_continuous(limits = c(-0.62, 0.68)) + scale_y_continuous(limits = c(0, 0.78)) +
  labs(title = "A. Disruption biplot", x = "DI1", y = "DI*") + theme_q1() +
  theme(legend.position = "bottom")
long4 <- rbind(data.frame(focal = ds$focal_id, type = "N(i)", n = ds$N_i),
               data.frame(focal = ds$focal_id, type = "N(j)", n = ds$N_j),
               data.frame(focal = ds$focal_id, type = "N(k)", n = ds$N_k))
long4$type <- factor(long4$type, levels = c("N(i)","N(j)","N(k)"))
fig4b <- ggplot(long4, aes(focal, n, fill = type)) +
  geom_col(width = 0.58, colour = "white", linewidth = 0.5) +
  geom_text(aes(label = n), position = position_stack(vjust = 0.5), size = 3.4,
            colour = "white", fontface = "bold") +
  scale_fill_manual(values = c(BLUE, GOLD, SKY), name = NULL) +
  labs(title = "B. Citing-work composition", x = "Focal work", y = "Citing works",
       caption = "N(i) focal only; N(j) focal + references;\nN(k) references only.") +
  theme_q1() + theme(legend.position = "bottom")
fig4 <- cowplot_patch <- NULL
# combine without extra packages: use gridExtra (available) via arrangeGrob
fig4 <- gridExtra::arrangeGrob(fig4a, fig4b, ncol = 2,
  top = grid::textGrob("Disruption suite on a synthetic citation network",
    x = 0.02, hjust = 0, gp = grid::gpar(fontsize = 13, fontface = "bold", col = NAVY)))
save_fig(fig4, "figure04_disruption", 7.2, 4.8)

## ================= Example 5 =================
xe <- as_biblio_project(example_biblio())
sm <- thematic_strategic_map(xe)
p_pkg5 <- biblio_plot_strategic(sm)
g <- bibliographic_network(xe, type = "coauthor")
com <- network_communities(g, method = "leiden")
cen <- network_centrality(g)
tab <- merge(com, cen, by = "node")
tab$author <- xe$authors$display_name[match(tab$node, xe$authors$author_id)]
tab <- tab[order(tab$community, -tab$degree), ]
check("Ex5 strategic map (README)", c(sm$cluster, sm$n_works, sm$centrality, sm$density),
      c(4,3,1,2,5,6, 3,2,4,3,1,1, 12.5,7.5,5.0,0.0,0.0,0.0, 43.75,62.50,52.78,62.50,50.00,50.00), tol = 0.01)
check("Ex5 co-authorship (README)", c(tab$community, tab$degree, tab$betweenness, tab$pagerank),
      c(1,1,1,2,2,2,2, 3,2,2,4,3,3,3, 0.278,0.122,0.200,0.122,0.122,0.056,0.033,
        0.161,0.127,0.162,0.165,0.129,0.127,0.129))
quad_label <- c(basic = "Basic", motor = "Motor", niche = "Niche",
                emerging_or_declining = "Emerging or declining")
write_table(
  data.frame(cluster = sm$cluster, keywords = sm$keywords, n_works = sm$n_works,
             centrality = round(sm$centrality, 2), density = round(sm$density, 2),
             quadrant = sm$quadrant),
  data.frame(Cluster = sm$cluster, Keywords = sm$keywords, Works = sm$n_works,
             Centrality = fmt(sm$centrality, 2), Density = fmt(sm$density, 2),
             Quadrant = unname(quad_label[sm$quadrant]), check.names = FALSE),
  "table05a_strategic_map",
  "Table 5a. Callon strategic map of keyword clusters (example corpus)",
  "Centrality measures external cohesion and density internal cohesion (Callon). Quadrants: motor (high centrality, high density), basic (high centrality, low density), niche (low centrality, high density), and emerging or declining (low, low). Example corpus: 12 works.",
  c("r","l","r","r","r","l"), "tab:strategic-map",
  wrap_chars = c(Inf, 42, Inf, Inf, Inf, 16))
write_table(
  data.frame(author = tab$author, community = tab$community, degree = tab$degree,
             betweenness = round(tab$betweenness, 3), pagerank = round(tab$pagerank, 3)),
  data.frame(Author = tab$author, Community = tab$community, Degree = tab$degree,
             Betweenness = fmt(tab$betweenness), PageRank = fmt(tab$pagerank), check.names = FALSE),
  "table05b_coauthorship_network",
  "Table 5b. Co-authorship network: Leiden communities and centrality (example corpus)",
  "Undirected co-authorship network of the 12-work example corpus (7 authors, 10 edges). Communities by the Leiden algorithm; degree counts distinct co-authors; betweenness and PageRank are standard network centralities.",
  c("l","r","r","r","r"), "tab:coauthorship")

sm_plot <- sm
sm_plot$quadrant_lab <- unname(quad_label[sm$quadrant])
sm_plot$x_disp <- sm_plot$centrality + ifelse(sm_plot$cluster == 5, -0.45,
                                       ifelse(sm_plot$cluster == 6, 0.45, 0))
sm_plot$short <- sapply(strsplit(sm$keywords, "; "), function(k) paste(head(k, 2), collapse = "; "))
mx <- median(sm$centrality); my <- median(sm$density)
fig5a <- ggplot(sm_plot, aes(x_disp, density)) +
  annotate("rect", xmin = mx, xmax = Inf, ymin = my, ymax = Inf, fill = SKY, alpha = 0.14) +
  annotate("rect", xmin = -Inf, xmax = mx, ymin = my, ymax = Inf, fill = CREAM) +
  geom_vline(xintercept = mx, colour = "#C9D4E2", linetype = "dashed") +
  geom_hline(yintercept = my, colour = "#C9D4E2", linetype = "dashed") +
  annotate("text", x = 13.4, y = 65.5, label = "MOTOR", fontface = "bold", colour = BLUE, size = 3.4, hjust = 1) +
  annotate("text", x = -2.6, y = 67.8, label = "NICHE", fontface = "bold", colour = "#9A7422", size = 3.4, hjust = 0) +
  annotate("text", x = 14.2, y = 39.2, label = "BASIC", fontface = "bold", colour = "#9A7422", size = 3.4, hjust = 1) +
  annotate("text", x = -2.6, y = 39.2, label = "EMERGING OR\nDECLINING", fontface = "bold",
           colour = "#5A6B80", size = 3.2, hjust = 0) +
  geom_point(aes(size = n_works, fill = quadrant_lab), shape = 21, colour = NAVY, stroke = 0.7, alpha = 0.92) +
  geom_text(data = subset(sm_plot, cluster == 2), aes(label = "C2: aggregation;\nclimate-smart"),
            vjust = -0.9, size = 3.1, colour = NAVY, lineheight = 0.95) +
  geom_text(data = subset(sm_plot, cluster == 3), aes(label = "C3: phenotyping; remote sensing"),
            vjust = -1.6, size = 3.1, colour = NAVY) +
  geom_text(data = subset(sm_plot, cluster == 1), aes(label = "C1: meta-analysis; rice"),
            vjust = -1.9, size = 3.1, colour = NAVY) +
  geom_text(data = subset(sm_plot, cluster == 4), aes(label = "C4: drought; efficiency"),
            vjust = -1.7, size = 3.1, colour = NAVY) +
  geom_text(data = subset(sm_plot, cluster == 5), aes(x = x_disp - 0.15, label = "C5: machine\nlearning; yield"),
            hjust = 1, vjust = 1.5, size = 3.1, colour = NAVY, lineheight = 0.95) +
  geom_text(data = subset(sm_plot, cluster == 6), aes(x = x_disp + 0.35, label = "C6: rotation;\nsoil microbiome"),
            hjust = 0, vjust = 1.5, size = 3.1, colour = NAVY, lineheight = 0.95) +
  scale_fill_manual(values = c(Motor = BLUE, Basic = GOLD, Niche = SKY,
                               "Emerging or declining" = "#B9C6D6"), guide = "none") +
  scale_size_continuous(range = c(4, 9), breaks = 1:4, name = "Works") +
  scale_x_continuous(limits = c(-2.8, 14.6)) + scale_y_continuous(limits = c(38, 68.5)) +
  labs(title = "Callon strategic diagram (example corpus)",
       subtitle = "Keyword clusters by centrality and density; bubble size = works; dashed lines are medians",
       x = "Centrality (external cohesion)", y = "Density (internal cohesion)",
       caption = "Clusters 5 and 6 both lie at (0, 50) and are offset horizontally for visibility only.") +
  theme_q1()
save_fig(fig5a, "figure05a_strategic_map", 7.2, 5.0)

set.seed(11)
lay <- igraph::layout_with_fr(g)
verts <- data.frame(node = igraph::V(g)$name, x = lay[, 1], y = lay[, 2])
verts <- merge(verts, tab[, c("node","author","community","degree","pagerank")], by = "node")
edf <- igraph::as_data_frame(g, "edges")
edf$x <- verts$x[match(edf$from, verts$node)]; edf$y <- verts$y[match(edf$from, verts$node)]
edf$xend <- verts$x[match(edf$to, verts$node)]; edf$yend <- verts$y[match(edf$to, verts$node)]
fig5b <- ggplot() +
  geom_segment(data = edf, aes(x, y, xend = xend, yend = yend, linewidth = weight),
               colour = "#9FB6CC", alpha = 0.85) +
  geom_point(data = verts, aes(x, y, size = degree, fill = factor(community)),
             shape = 21, colour = NAVY, stroke = 0.8) +
  geom_text(data = verts, aes(x, y, label = author), vjust = -1.25, size = 3.6,
            fontface = "bold", colour = NAVY) +
  scale_fill_manual(values = c("1" = BLUE, "2" = GOLD), name = "Leiden community") +
  scale_size_continuous(range = c(5, 10), breaks = 2:4, name = "Degree") +
  scale_linewidth_continuous(range = c(0.6, 1.8), breaks = 1:2, name = "Joint works") +
  labs(title = "Co-authorship network (example corpus)",
       subtitle = "7 authors, 10 edges; node size = degree, edge width = joint works",
       x = NULL, y = NULL) +
  scale_x_continuous(expand = expansion(mult = 0.16)) +
  scale_y_continuous(expand = expansion(mult = 0.20)) +
  theme_q1() + theme(axis.text = element_blank(), axis.ticks = element_blank(),
                     panel.grid.major = element_blank(), panel.grid.minor = element_blank())
save_fig(fig5b, "figure05b_coauthorship_network", 7.2, 5.0)

## ================= Example 6 =================
bt <- biblio_table(head(m, 5), engine = "data", style = "qss",
                   caption = "Author metrics (simulated corpus)")
chk <- biblio_checklist(xe)
status_counts <- table(status = chk$status)
sc <- data.frame(status = names(status_counts), freq = as.integer(status_counts))
check("Ex6 editorial table (README)", c(as.numeric(bt$documents), as.numeric(bt$citations),
      as.numeric(bt$h_index), as.numeric(bt$g_index), as.numeric(bt$m_index)),
      c(30,37,27,36,33, 544,583,521,546,519, 16,15,14,13,13, 22,22,22,22,21, 1.6,1.5,1.4,1.3,1.3))
check("Ex6 checklist counts (README)",
      sc$freq[match(c("fail","not_assessable","pass","warn"), sc$status)], c(5, 6, 12, 4))
write_table(
  data.frame(author = bt$author, documents = as.numeric(bt$documents),
             citations = as.numeric(bt$citations), h_index = as.numeric(bt$h_index),
             g_index = as.numeric(bt$g_index), m_index = as.numeric(bt$m_index)),
  data.frame(Author = bt$author, Documents = bt$documents, Citations = bt$citations,
             "h-index" = bt$h_index, "g-index" = bt$g_index, "m-index" = bt$m_index,
             check.names = FALSE),
  "table06a_editorial_table",
  "Table 6a. Editorial table from biblio_table() (style \"qss\", engine \"data\")",
  "Formatted display table returned by biblio_table(engine = \"data\", style = \"qss\") for the top five authors of Table 1a; booktabs styles \"qss\"/\"apa7\"/\"elsevier\"/\"springer\" are available, and tinytable/gt/flextable engines render the table when installed.",
  c("l","r","r","r","r","r"), "tab:editorial-table")
status_lab <- c(pass = "Pass", warn = "Warn", fail = "Fail", not_assessable = "Not assessable")
sc_plot <- sc[match(c("pass","warn","fail","not_assessable"), sc$status), ]
sc_plot$label <- unname(status_lab[sc_plot$status])
sc_plot$share <- sc_plot$freq / sum(sc_plot$freq)
write_table(
  data.frame(status = sc_plot$status, items = sc_plot$freq, share = round(sc_plot$share, 3)),
  data.frame(Status = sc_plot$label, Items = sc_plot$freq,
             "Share of items" = fmt(sc_plot$share), check.names = FALSE),
  "table06b_reporting_checklist",
  "Table 6b. Reporting-checklist outcome for the example corpus",
  sprintf("biblio_checklist() applied to the 12-work example corpus (%d items). \"Not assessable\" items lack the metadata needed for assessment in the example data and are not failures.", sum(sc_plot$freq)),
  c("l","r","r"), "tab:checklist")
sc_plot$label <- factor(sc_plot$label, levels = rev(sc_plot$label))
fig6 <- ggplot(sc_plot, aes(freq, label, fill = label)) +
  geom_col(width = 0.58) +
  geom_text(aes(label = sprintf("%d  (%.1f%%)", freq, 100 * share)), hjust = -0.12,
            size = 3.8, fontface = "bold", colour = NAVY) +
  scale_fill_manual(values = c(Pass = BLUE, Warn = GOLD, Fail = NAVY,
                               "Not assessable" = SKY), guide = "none") +
  scale_x_continuous(limits = c(0, max(sc_plot$freq) * 1.32), breaks = seq(0, 12, 2)) +
  labs(title = "Reporting-checklist outcome (example corpus)",
       subtitle = sprintf("biblio_checklist() on 12 works; %d items in total", sum(sc_plot$freq)),
       x = "Checklist items", y = NULL) + theme_q1()
save_fig(fig6, "figure06_reporting_checklist", 7.2, 4.1)

## ================= verification + index =================
chk_df <- do.call(rbind, checks)
write.csv(chk_df, "verification/verification-checks.csv", row.names = FALSE)
stopifnot(all(chk_df$status == "PASS"))
writeLines(capture.output(sessionInfo()), "verification/session-info.txt")
fig_files <- list.files("figures", full.names = TRUE)
tab_files <- list.files("tables", full.names = TRUE)
manifest <- data.frame(file = c(fig_files, tab_files),
                       bytes = file.info(c(fig_files, tab_files))$size,
                       md5 = unname(tools::md5sum(c(fig_files, tab_files))))
write.csv(manifest, "verification/file-manifest.csv", row.names = FALSE)
cat(sprintf("ALL CHECKS PASS (%d checks, %d values)\n", nrow(chk_df), sum(chk_df$n_values)))
print(chk_df)
