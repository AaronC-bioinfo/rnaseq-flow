#!/usr/bin/env Rscript
# Secondary check of the Dataset A run (M4-T08): compare our DESeq2 results for dex vs
# untreated with the same DESeq2 step run on nf-core/rnaseq 3.28.0's Salmon quantifications.
#
# nfcore_compare.sh makes the nf-core side first: nf-core's per-sample quant.sf files go
# through OUR bin/tximport.R and bin/deseq2_de.R, in our pinned R image, with the test_full
# settings. So the only differences left are upstream of tximport (fastp options, Salmon
# version and quant options); nf-core's own merged tables and DESeq2 output are not used.
#
# Targets were written down BEFORE the comparison was run (docs/validation.md, section 2):
#   1. Spearman rho of log2FoldChange > 0.98, genes with baseMean > 10 in both.
#   2. FKBP5, TSC22D3, DUSP1, KLF15, PER1, ZBTB16, CRISPLD2 significant (padj < 0.05) and up in both.
#   3. Jaccard index of the padj < 0.05 sets (genes with padj in both) >= 0.85.
#
# Base R only (the shared R image has no jsonlite). Run through nfcore_compare.sh, or:
#   Rscript analysis/validation/nfcore_compare.R \
#       --ours results/deseq2/dex_vs_untreated.deseq2_results.tsv \
#       --nfcore results_nfcore/rnaseq-flow_de/dex_vs_untreated.deseq2_results.tsv \
#       --ours_salmon results/salmon --nfcore_salmon results_nfcore/salmon \
#       --nfcore_mqc results_nfcore/multiqc/multiqc_report_data/multiqc_general_stats.txt \
#       --outdir analysis/validation/output

# --- arguments ------------------------------------------------------------------------
args <- commandArgs(trailingOnly = TRUE)
opts <- list(ours = "results/deseq2/dex_vs_untreated.deseq2_results.tsv",
             nfcore = "results_nfcore/rnaseq-flow_de/dex_vs_untreated.deseq2_results.tsv",
             ours_salmon = "results/salmon",
             nfcore_salmon = "results_nfcore/salmon",
             nfcore_mqc = "results_nfcore/multiqc/multiqc_report_data/multiqc_general_stats.txt",
             outdir = "analysis/validation/output",
             alpha = 0.05, basemean_min = 10, rho_target = 0.98, jaccard_target = 0.85)
i <- 1
while (i <= length(args)) {
    key <- sub("^--", "", args[i])
    if (!key %in% names(opts) || i == length(args)) stop("unknown or incomplete option: ", args[i])
    opts[[key]] <- if (is.numeric(opts[[key]])) as.numeric(args[i + 1]) else args[i + 1]
    i <- i + 2
}
known_genes <- c("FKBP5", "TSC22D3", "DUSP1", "KLF15", "PER1", "ZBTB16", "CRISPLD2")
cols <- c("gene_id", "gene_name", "baseMean", "log2FoldChange", "padj")

# --- 1. both result tables, matched on the full GENCODE gene ID (with version) ----------
read_res <- function(f) {
    r <- read.delim(f, check.names = FALSE, stringsAsFactors = FALSE)[, cols]
    stopifnot(!anyDuplicated(r$gene_id))
    # rank = position when all tested genes are sorted by padj (NA last)
    r$rank <- rank(ifelse(is.na(r$padj), Inf, r$padj), ties.method = "min")
    r
}
ours <- read_res(opts$ours)
nfc <- read_res(opts$nfcore)
m <- merge(ours, nfc, by = c("gene_id", "gene_name"), suffixes = c("_ours", "_nfcore"))
expr <- m[m$baseMean_ours > opts$basemean_min & m$baseMean_nfcore > opts$basemean_min, ]

rho <- cor(expr$log2FoldChange_ours, expr$log2FoldChange_nfcore, method = "spearman")
pearson <- cor(expr$log2FoldChange_ours, expr$log2FoldChange_nfcore, method = "pearson")
rho_basemean <- cor(expr$baseMean_ours, expr$baseMean_nfcore, method = "spearman")

# --- 2. significant sets (genes with padj in both) -------------------------------------
both <- m[!is.na(m$padj_ours) & !is.na(m$padj_nfcore), ]
sig_o <- both$gene_id[both$padj_ours < opts$alpha]
sig_n <- both$gene_id[both$padj_nfcore < opts$alpha]
shared <- intersect(sig_o, sig_n)
jaccard <- length(shared) / length(union(sig_o, sig_n))
sb <- both[both$gene_id %in% shared, ]
same_sign_n <- sum(sign(sb$log2FoldChange_ours) == sign(sb$log2FoldChange_nfcore))

# --- 3. known genes -------------------------------------------------------------------
kg <- do.call(rbind, lapply(known_genes, function(g) {
    o <- ours[ours$gene_name == g, ][1, ]
    n <- nfc[nfc$gene_id == o$gene_id, ][1, ]
    data.frame(gene_name = g, gene_id = o$gene_id,
               log2FC_ours = round(o$log2FoldChange, 2), padj_ours = signif(o$padj, 3), rank_ours = o$rank,
               log2FC_nfcore = round(n$log2FoldChange, 2), padj_nfcore = signif(n$padj, 3), rank_nfcore = n$rank,
               up_both = isTRUE(o$log2FoldChange > 0) && isTRUE(n$log2FoldChange > 0),
               significant_both = isTRUE(o$padj < opts$alpha) && isTRUE(n$padj < opts$alpha))
}))
kg_pass <- sum(kg$up_both & kg$significant_both)

# --- 4. the 10 genes with the largest log2FC difference (baseMean > 10 in both) --------
expr$diff <- expr$log2FoldChange_ours - expr$log2FoldChange_nfcore
top <- expr[order(-abs(expr$diff), expr$gene_id), ][1:10, ]
top <- data.frame(gene_id = top$gene_id, gene_name = top$gene_name,
                  baseMean_ours = round(top$baseMean_ours, 1), baseMean_nfcore = round(top$baseMean_nfcore, 1),
                  log2FC_ours = round(top$log2FoldChange_ours, 2), log2FC_nfcore = round(top$log2FoldChange_nfcore, 2),
                  difference = round(top$diff, 2),
                  padj_ours = signif(top$padj_ours, 3), padj_nfcore = signif(top$padj_nfcore, 3))

# --- 5. per-sample Salmon QC: mapping rate and library type ---------------------------
# A tiny reader for one top-level field of Salmon's flat JSON files (no jsonlite here).
json_field <- function(file, field) {
    line <- grep(sprintf('^\\s*"%s"\\s*:', field), readLines(file, warn = FALSE), value = TRUE)[1]
    gsub('^\\s*"[^"]+"\\s*:\\s*"?|"?\\s*,?\\s*$', "", line)
}
salmon_qc <- function(dir, s) {
    c(mapped = as.numeric(json_field(file.path(dir, s, "aux_info", "meta_info.json"), "percent_mapped")),
      libtype = json_field(file.path(dir, s, "lib_format_counts.json"), "expected_format"),
      bias = as.numeric(json_field(file.path(dir, s, "lib_format_counts.json"), "strand_mapping_bias")))
}
mqc <- read.delim(opts$nfcore_mqc, check.names = FALSE, stringsAsFactors = FALSE)
samples <- sort(list.dirs(opts$ours_salmon, full.names = FALSE, recursive = FALSE))
qc <- do.call(rbind, lapply(samples, function(s) {
    o <- salmon_qc(opts$ours_salmon, s)
    n <- salmon_qc(opts$nfcore_salmon, s)
    q <- mqc[mqc$Sample == s, ]
    data.frame(sample = s,
               mapping_rate_ours = round(as.numeric(o[["mapped"]]), 2),
               mapping_rate_nfcore = round(as.numeric(n[["mapped"]]), 2),
               mapping_rate_nfcore_multiqc = round(q[["salmon-percent_mapped"]], 2),
               libtype_ours = o[["libtype"]], libtype_nfcore = n[["libtype"]],
               libtype_nfcore_multiqc = q[["salmon-library_types"]],
               strand_bias_ours = round(as.numeric(o[["bias"]]), 3),
               strand_bias_nfcore = round(as.numeric(n[["bias"]]), 3))
}))

# --- 6. write -------------------------------------------------------------------------
dir.create(opts$outdir, showWarnings = FALSE, recursive = TRUE)
summary <- data.frame(
    metric = c("genes_ours_tested", "genes_nfcore_tested", "genes_matched_full_id",
               "genes_only_ours", "genes_only_nfcore", "genes_matched_basemean_gt_10",
               "spearman_rho_log2fc", "pearson_r_log2fc", "spearman_rho_basemean",
               "target1_rho_gt", "target1_met",
               "known_genes_sig_and_up_both", "target2_met",
               "genes_padj_in_both", "sig_ours", "sig_nfcore", "sig_shared", "jaccard_sig",
               "target3_jaccard_ge", "target3_met",
               "sig_shared_same_direction", "sig_shared_same_direction_fraction"),
    value = c(nrow(ours), nrow(nfc), nrow(m),
              sum(!ours$gene_id %in% nfc$gene_id), sum(!nfc$gene_id %in% ours$gene_id), nrow(expr),
              round(rho, 4), round(pearson, 4), round(rho_basemean, 4),
              opts$rho_target, rho > opts$rho_target,
              paste0(kg_pass, "/", nrow(kg)), kg_pass == nrow(kg),
              nrow(both), length(sig_o), length(sig_n), length(shared), round(jaccard, 4),
              opts$jaccard_target, jaccard >= opts$jaccard_target,
              paste0(same_sign_n, "/", length(shared)), round(same_sign_n / length(shared), 4)))
w <- function(x, f) write.table(x, file.path(opts$outdir, f), sep = "\t", quote = FALSE, row.names = FALSE)
w(summary, "nfcore_compare_summary.tsv")
w(kg, "nfcore_compare_known_genes.tsv")
w(top, "nfcore_compare_top_diff.tsv")
w(qc, "nfcore_compare_qc.tsv")

png(file.path(opts$outdir, "nfcore_compare_log2fc.png"), width = 1400, height = 1400, res = 200)
plot(expr$log2FoldChange_nfcore, expr$log2FoldChange_ours, pch = 16, cex = 0.3, col = "#00000040",
     xlab = "log2FC dex vs untreated, nf-core/rnaseq 3.28.0 Salmon -> our tximport + DESeq2",
     ylab = "log2FC dex vs untreated, rnaseq-flow",
     main = sprintf("%d genes, baseMean > %g in both: Spearman rho = %.3f", nrow(expr), opts$basemean_min, rho),
     cex.lab = 0.8)
abline(0, 1, col = "red")
kp <- expr[expr$gene_name %in% known_genes, ]
points(kp$log2FoldChange_nfcore, kp$log2FoldChange_ours, pch = 16, col = "red")
text(kp$log2FoldChange_nfcore, kp$log2FoldChange_ours, kp$gene_name, pos = 4, cex = 0.7, col = "red")
invisible(dev.off())

print(summary, row.names = FALSE)
print(kg, row.names = FALSE)
print(top, row.names = FALSE)
print(qc, row.names = FALSE)
cat(sprintf("R %s\n", getRversion()))
