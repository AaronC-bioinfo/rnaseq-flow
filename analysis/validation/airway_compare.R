#!/usr/bin/env Rscript
# Validation of the Dataset A run (M4-T07): compare our DESeq2 results for dex vs untreated
# with the same analysis on the counts shipped in the Bioconductor `airway` package
# (Himes et al. 2014; STAR/featureCounts-like gene counts on Ensembl 75 / GRCh37).
#
# Targets were written down BEFORE looking at the comparison (see docs/validation.md):
#   1. Spearman rho of log2FoldChange > 0.9 for genes with baseMean > 10 in both analyses.
#   2. All known glucocorticoid-response genes are significant (padj < 0.05) and go the
#      same direction (up) in both.
# The Jaccard index of the significant sets is reported, without a pass mark.
#
# Run it from the repo root in the pinned image (docs/validation.md has the exact command):
#   Rscript analysis/validation/airway_compare.R \
#       --results results/deseq2/dex_vs_untreated.deseq2_results.tsv \
#       --outdir  analysis/validation/output

suppressPackageStartupMessages({
    library(DESeq2)
    library(airway)
})

# --- arguments ------------------------------------------------------------------------
args <- commandArgs(trailingOnly = TRUE)
opts <- list(results = "results/deseq2/dex_vs_untreated.deseq2_results.tsv",
             outdir = "analysis/validation/output",
             alpha = 0.05, min_count = 10, basemean_min = 10, rho_target = 0.9)
i <- 1
while (i <= length(args)) {
    key <- sub("^--", "", args[i])
    if (!key %in% names(opts) || i == length(args)) stop("usage: airway_compare.R --results FILE --outdir DIR")
    opts[[key]] <- if (is.numeric(opts[[key]])) as.numeric(args[i + 1]) else args[i + 1]
    i <- i + 2
}
known_genes <- c("FKBP5", "TSC22D3", "DUSP1", "KLF15", "PER1", "ZBTB16", "CRISPLD2")

# --- 1. our results -------------------------------------------------------------------
ours <- read.delim(opts$results, check.names = FALSE, stringsAsFactors = FALSE)
ours$ensembl <- sub("\\..*$", "", ours$gene_id)            # ENSG00000109906.17 -> ENSG00000109906
stopifnot(!anyDuplicated(ours$ensembl))

# --- 2. the airway package, same design and same pre-filter as bin/deseq2_de.R --------
data("airway", package = "airway")
se <- airway
se$dex <- relevel(se$dex, ref = "untrt")
dds <- DESeqDataSet(se, design = ~ cell + dex)
n_min <- min(table(se$dex))                                 # 4: the smaller dex group
keep <- rowSums(counts(dds) >= opts$min_count) >= n_min
genes_in_airway <- nrow(dds)
dds <- DESeq(dds[keep, ], quiet = TRUE)
res <- results(dds, name = "dex_trt_vs_untrt", alpha = opts$alpha)
ref <- data.frame(ensembl = rownames(res), baseMean = res$baseMean,
                  log2FoldChange = res$log2FoldChange, pvalue = res$pvalue, padj = res$padj,
                  stringsAsFactors = FALSE)

# --- 3. match on Ensembl ID without version -------------------------------------------
m <- merge(ours[, c("ensembl", "gene_name", "baseMean", "log2FoldChange", "padj")], ref,
           by = "ensembl", suffixes = c("_ours", "_airway"))
expr <- m[m$baseMean_ours > opts$basemean_min & m$baseMean_airway > opts$basemean_min, ]

rho <- cor(expr$log2FoldChange_ours, expr$log2FoldChange_airway, method = "spearman")
pearson <- cor(expr$log2FoldChange_ours, expr$log2FoldChange_airway, method = "pearson")
rho_basemean <- cor(expr$baseMean_ours, expr$baseMean_airway, method = "spearman")

# --- 4. significant sets (genes tested in both, padj not NA in both) -------------------
both <- m[!is.na(m$padj_ours) & !is.na(m$padj_airway), ]
sig_o <- both$ensembl[both$padj_ours < opts$alpha]
sig_a <- both$ensembl[both$padj_airway < opts$alpha]
shared <- intersect(sig_o, sig_a)
jaccard <- length(shared) / length(union(sig_o, sig_a))
sb <- both[both$ensembl %in% shared, ]
same_sign <- mean(sign(sb$log2FoldChange_ours) == sign(sb$log2FoldChange_airway))

# --- 5. known genes: rank by padj and direction in each analysis ----------------------
rank_of <- function(padj) rank(ifelse(is.na(padj), Inf, padj), ties.method = "min")
ours$rank <- rank_of(ours$padj)
ref$rank <- rank_of(ref$padj)
kg <- do.call(rbind, lapply(known_genes, function(g) {
    o <- ours[ours$gene_name == g, ][1, ]
    a <- ref[ref$ensembl == o$ensembl, ][1, ]
    data.frame(gene_name = g, ensembl = o$ensembl,
               log2FC_ours = round(o$log2FoldChange, 2), padj_ours = signif(o$padj, 3), rank_ours = o$rank,
               log2FC_airway = round(a$log2FoldChange, 2), padj_airway = signif(a$padj, 3), rank_airway = a$rank,
               same_direction = sign(o$log2FoldChange) == sign(a$log2FoldChange),
               significant_both = isTRUE(o$padj < opts$alpha) && isTRUE(a$padj < opts$alpha))
}))

# --- 6. write -------------------------------------------------------------------------
dir.create(opts$outdir, showWarnings = FALSE, recursive = TRUE)
summary <- data.frame(
    metric = c("genes_ours_tested", "genes_airway_in", "genes_airway_tested", "genes_matched",
               "genes_matched_basemean_gt_10", "spearman_rho_log2fc", "pearson_r_log2fc",
               "spearman_rho_basemean", "rho_target", "rho_target_met",
               "genes_padj_in_both", "sig_ours", "sig_airway", "sig_shared", "jaccard_sig",
               "sig_shared_same_direction", "known_genes_sig_same_direction"),
    value = c(nrow(ours), genes_in_airway, nrow(ref), nrow(m), nrow(expr),
              round(rho, 4), round(pearson, 4), round(rho_basemean, 4), opts$rho_target,
              rho > opts$rho_target, nrow(both), length(sig_o), length(sig_a), length(shared),
              round(jaccard, 4), round(same_sign, 4),
              paste0(sum(kg$same_direction & kg$significant_both), "/", nrow(kg))))
write.table(summary, file.path(opts$outdir, "airway_compare_summary.tsv"), sep = "\t", quote = FALSE, row.names = FALSE)
write.table(kg, file.path(opts$outdir, "airway_compare_known_genes.tsv"), sep = "\t", quote = FALSE, row.names = FALSE)

png(file.path(opts$outdir, "airway_compare_log2fc.png"), width = 1400, height = 1400, res = 200)
plot(expr$log2FoldChange_airway, expr$log2FoldChange_ours, pch = 16, cex = 0.3, col = "#00000040",
     xlab = "log2FC dex vs untreated, airway package (Ensembl 75 counts)",
     ylab = "log2FC dex vs untreated, rnaseq-flow (Salmon, GENCODE 50)",
     main = sprintf("%d genes, baseMean > %g in both: Spearman rho = %.3f", nrow(expr), opts$basemean_min, rho))
abline(0, 1, col = "red")
kp <- expr[expr$gene_name %in% known_genes, ]
points(kp$log2FoldChange_airway, kp$log2FoldChange_ours, pch = 16, col = "red")
text(kp$log2FoldChange_airway, kp$log2FoldChange_ours, kp$gene_name, pos = 4, cex = 0.7, col = "red")
invisible(dev.off())

print(summary, row.names = FALSE)
print(kg, row.names = FALSE)
cat(sprintf("R %s, DESeq2 %s, airway %s\n", getRversion(), packageVersion("DESeq2"), packageVersion("airway")))
