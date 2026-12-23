#!/usr/bin/env Rscript
# Headline figure for the README: Dataset A volcano plot with the 7 known
# glucocorticoid (dexamethasone) response genes labelled, plus a small top-genes table.
#
# Input : the DESeq2 table of the laptop Dataset A run (test_full profile, no decoys)
# Output: <outdir>/volcano_dataset_a.png and <outdir>/top_genes_dataset_a.tsv
#
# Run from the repo root in the pipeline's pinned R image (ggplot2 4.0.5, see docs/containers.md):
#   docker run --rm -u $(id -u):$(id -g) -v "$PWD":"$PWD" -w "$PWD" \
#     community.wave.seqera.io/library/bioconductor-deseq2_bioconductor-apeglm_bioconductor-fgsea_bioconductor-tximport_pruned:303a4f7245d45901@sha256:dad57d36113d07851506a5f07bd0bd0fbfeee1a7ef290320b52881b36bdf6a5c \
#     Rscript analysis/showcase/volcano_dataset_a.R \
#       --results results/deseq2/dex_vs_untreated.deseq2_results.tsv --outdir results_showcase

suppressPackageStartupMessages(library(ggplot2))

args <- commandArgs(trailingOnly = TRUE)
get_arg <- function(name, default = NULL) {
    i <- match(name, args)
    if (is.na(i)) return(default)
    args[i + 1]
}
results_file <- get_arg("--results", "results/deseq2/dex_vs_untreated.deseq2_results.tsv")
outdir       <- get_arg("--outdir", "results_showcase")
alpha        <- 0.05
dir.create(outdir, showWarnings = FALSE, recursive = TRUE)

res <- read.delim(results_file, check.names = FALSE, stringsAsFactors = FALSE)
res <- res[!is.na(res$padj), ]   # genes without a padj (independent filtering) are not plotted

res$neglog10 <- -log10(res$padj)
res$group <- ifelse(res$padj < alpha & res$log2FoldChange > 0, "up",
             ifelse(res$padj < alpha & res$log2FoldChange < 0, "down", "not significant"))
n_up   <- sum(res$group == "up")
n_down <- sum(res$group == "down")

# Known glucocorticoid response genes, with a fixed label offset each (no ggrepel in the
# pinned image, and fixed offsets give the same picture every time).
known <- data.frame(
    gene_name = c("ZBTB16", "DUSP1", "PER1", "KLF15", "CRISPLD2", "FKBP5", "TSC22D3"),
    dx        = c(-1.6,     -2.4,    -2.6,   1.8,     -2.6,       1.9,     2.0),
    dy        = c(-8,        10,      6,     6,        6,         4,       -2)
)
lab <- merge(res, known, by = "gene_name")
stopifnot(nrow(lab) == nrow(known))

colours <- c("up" = "#B2182B", "down" = "#2166AC", "not significant" = "grey70")

p <- ggplot(res, aes(log2FoldChange, neglog10)) +
    geom_point(aes(colour = group), size = 0.9, alpha = 0.6) +
    geom_hline(yintercept = -log10(alpha), linetype = "dashed", colour = "grey40", linewidth = 0.4) +
    geom_segment(data = lab, aes(xend = log2FoldChange + dx, yend = neglog10 + dy),
                 colour = "black", linewidth = 0.4) +
    geom_point(data = lab, shape = 21, size = 2.6, fill = "#B2182B", colour = "black", stroke = 0.7) +
    geom_label(data = lab, aes(x = log2FoldChange + dx, y = neglog10 + dy, label = gene_name),
               size = 4.6, fontface = "italic", linewidth = 0.3, fill = "white") +
    scale_colour_manual(
        values = colours,
        breaks = c("up", "down", "not significant"),
        labels = c(paste0("up (", format(n_up, big.mark = ","), ")"),
                   paste0("down (", format(n_down, big.mark = ","), ")"),
                   "not significant")) +
    labs(title = "Dexamethasone vs untreated, airway smooth muscle cells (8 samples)",
         subtitle = paste0("DESeq2 ~ donor + condition; padj < ", alpha, "; labelled: known glucocorticoid response genes"),
         x = expression(log[2]~fold~change~(dex / untreated)),
         y = expression(-log[10]~adjusted~p),
         colour = NULL) +
    theme_bw(base_size = 15) +
    theme(legend.position = "top", plot.title = element_text(size = 15, face = "bold"),
          plot.subtitle = element_text(size = 11.5), panel.grid.minor = element_blank()) +
    guides(colour = guide_legend(override.aes = list(size = 3, alpha = 1)))

ggsave(file.path(outdir, "volcano_dataset_a.png"), p, width = 10, height = 7, dpi = 150)

# Top 20 genes by padj, plus the 7 known genes wherever they rank
ord <- res[order(res$padj, -abs(res$log2FoldChange)), ]
ord$rank_by_padj <- seq_len(nrow(ord))
ord$known_gc_gene <- ord$gene_name %in% known$gene_name
top <- ord[ord$rank_by_padj <= 20 | ord$known_gc_gene,
           c("rank_by_padj", "gene_id", "gene_name", "baseMean", "log2FoldChange",
             "log2FoldChange_shrunk", "padj", "known_gc_gene")]
top$baseMean <- round(top$baseMean, 1)
top$log2FoldChange <- round(top$log2FoldChange, 3)
top$log2FoldChange_shrunk <- round(top$log2FoldChange_shrunk, 3)
top$padj <- signif(top$padj, 3)
write.table(top, file.path(outdir, "top_genes_dataset_a.tsv"), sep = "\t", quote = FALSE, row.names = FALSE)

cat("genes with padj:", nrow(res), " up:", n_up, " down:", n_down, "\n")
