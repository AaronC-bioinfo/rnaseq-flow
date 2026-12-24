#!/usr/bin/env Rscript
# Differential expression with DESeq2 from a tximport object.
#
# Run `deseq2_de.R --help` for usage. Only base R, DESeq2, apeglm, yaml, ggplot2 and
# pheatmap are used (no optparse: the shared R image does not have it).

usage <- "Usage: deseq2_de.R --txi TXIMPORT.rds --samplesheet SHEET.csv --contrasts CONTRASTS.yml
                   --design '~ donor + condition' [options]

Differential expression with DESeq2 from tximport gene counts (countsFromAbundance = \"no\").

Required
  --txi FILE            tximport list saved as RDS (tximport.rds from TXIMPORT)
  --samplesheet FILE    CSV with a 'sample' column and one column per covariate;
                        every sample in the RDS must be in it (extra rows are ignored)
  --contrasts FILE      YAML with a 'contrasts' list; each item has id, variable, target, reference
  --design FORMULA      DESeq2 design, e.g. '~ donor + condition'; every variable must be a
                        samplesheet column (treated as a factor)

Options
  --gene_names FILE     TSV with columns gene_id and gene_name (e.g. the TX2GENE table);
                        without it gene_name is left empty
  --alpha NUM           FDR level for padj and for the summary counts (default 0.05)
  --lfc_threshold NUM   test |log2FC| > NUM instead of log2FC != 0 (default 0)
  --min_count NUM       pre-filter: keep genes with at least NUM counts in at least n samples,
                        n = the smallest group of any contrast variable (default 10)
  --outdir DIR          where to write the outputs (default: .)
  -h, --help            show this help and exit
  --version             show the script, DESeq2 and apeglm versions and exit

Outputs
  <id>.deseq2_results.tsv   one per contrast, sorted by padj: gene_id, gene_name, baseMean,
                            log2FoldChange, lfcSE, stat (Wald, unshrunken), log2FoldChange_shrunk,
                            lfcSE_shrunk (apeglm), pvalue, padj (BH; from the unshrunken test)
  deseq2_summary.tsv        per contrast: genes tested, up and down at padj < alpha
  normalized_counts.tsv     counts divided by DESeq2 size/normalization factors
  vst_counts.tsv            variance-stabilized values (blind = TRUE), used for PCA and distances
  pca.tsv                   PC1 and PC2 per sample (top 500 most variable genes), with covariates
  pca_<variable>.png        PCA coloured by each design variable
  sample_distances.tsv      Euclidean distances between samples on the VST values
  sample_distances.png      heatmap of those distances
  deseq2_dds.rds            the fitted DESeqDataSet
"

script_version <- "1.1.0"

stop_quietly <- function(msg) {
    cat("ERROR: ", msg, "\n\n", usage, sep = "", file = stderr())
    quit(save = "no", status = 1)
}

parse_args <- function(args) {
    opts <- list(txi = NULL, samplesheet = NULL, contrasts = NULL, design = NULL,
                 gene_names = NULL, alpha = "0.05", lfc_threshold = "0", min_count = "10",
                 outdir = ".")
    i <- 1
    while (i <= length(args)) {
        a <- args[[i]]
        if (a %in% c("-h", "--help")) {
            cat(usage)
            quit(save = "no", status = 0)
        } else if (a == "--version") {
            cat("deseq2_de.R", script_version,
                "DESeq2", as.character(packageVersion("DESeq2")),
                "apeglm", as.character(packageVersion("apeglm")), "\n")
            quit(save = "no", status = 0)
        } else if (sub("^--", "", a) %in% names(opts) && startsWith(a, "--")) {
            if (i == length(args)) stop_quietly(paste(a, "needs a value"))
            opts[[sub("^--", "", a)]] <- args[[i + 1]]
            i <- i + 1
        } else {
            stop_quietly(paste("unknown argument", a))
        }
        i <- i + 1
    }
    for (req in c("txi", "samplesheet", "contrasts", "design")) {
        if (is.null(opts[[req]])) stop_quietly(paste0("--", req, " is required"))
    }
    for (num in c("alpha", "lfc_threshold", "min_count")) {
        v <- suppressWarnings(as.numeric(opts[[num]]))
        if (is.na(v) || v < 0) stop_quietly(paste0("--", num, " must be a number >= 0"))
        opts[[num]] <- v
    }
    if (opts$alpha <= 0 || opts$alpha >= 1) stop_quietly("--alpha must be between 0 and 1")
    opts
}

opts <- parse_args(commandArgs(trailingOnly = TRUE))

suppressPackageStartupMessages({
    library(DESeq2)
    library(apeglm)
    library(yaml)
    library(ggplot2)
    library(pheatmap)
})

# --- inputs ---------------------------------------------------------------------------
for (f in c(opts$txi, opts$samplesheet, opts$contrasts, opts$gene_names)) {
    if (!file.exists(f)) stop_quietly(paste("file not found:", f))
}

txi <- readRDS(opts$txi)
if (!all(c("counts", "abundance", "length") %in% names(txi))) {
    stop_quietly(paste(opts$txi, "is not a tximport list (needs counts, abundance, length)"))
}
if (!identical(txi$countsFromAbundance, "no")) {
    stop_quietly("the tximport object must use countsFromAbundance = \"no\" (tximport.rds, not the length-scaled one)")
}
samples <- colnames(txi$counts)

sheet <- read.csv(opts$samplesheet, colClasses = "character", check.names = FALSE)
if (!"sample" %in% names(sheet)) stop_quietly("the samplesheet needs a 'sample' column")
missing_samples <- setdiff(samples, sheet$sample)
if (length(missing_samples)) {
    stop_quietly(paste("samples in the tximport object but not in the samplesheet:",
                       paste(missing_samples, collapse = ", ")))
}
if (anyDuplicated(sheet$sample)) stop_quietly("the samplesheet has duplicate sample names")
coldata <- sheet[match(samples, sheet$sample), , drop = FALSE]
rownames(coldata) <- coldata$sample

design <- tryCatch(as.formula(opts$design), error = function(e) NULL)
if (is.null(design) || length(design) != 2) {
    stop_quietly(paste0("--design must be a one-sided formula like '~ donor + condition', got '",
                        opts$design, "'"))
}
design_vars <- all.vars(design)
if (!length(design_vars)) stop_quietly("the design has no variables")
not_columns <- setdiff(design_vars, names(coldata))
if (length(not_columns)) {
    stop_quietly(paste("design variables not in the samplesheet:", paste(not_columns, collapse = ", ")))
}
for (v in design_vars) {
    coldata[[v]] <- factor(coldata[[v]])
    if (nlevels(coldata[[v]]) < 2) stop_quietly(paste0("design variable '", v, "' has only one level"))
    # DESeq2 makes coefficient names with make.names ("dex-high" -> "dex.high"), so two
    # levels that differ only in such characters would get the same coefficient.
    clash <- levels(coldata[[v]])[duplicated(make.names(levels(coldata[[v]]))) |
                                  duplicated(make.names(levels(coldata[[v]])), fromLast = TRUE)]
    if (length(clash)) {
        stop_quietly(paste0("design variable '", v, "': levels ", paste(clash, collapse = ", "),
                            " get the same DESeq2 coefficient name; rename them"))
    }
}

# Every scalar is read as the text written in the file: YAML 1.1 would otherwise turn
# yes / no into TRUE / FALSE, 007 into 7 and 1.10 into 1.1, and those are not the levels.
as_text <- function(x) x
text_types <- c("int", "int#oct", "int#hex", "int#base60", "int#na", "float", "float#fix",
                "float#exp", "float#base60", "float#inf", "float#neginf", "float#nan", "float#na",
                "bool#yes", "bool#no", "bool#na", "null")
contrasts <- yaml::read_yaml(opts$contrasts,
                             handlers = setNames(rep(list(as_text), length(text_types)), text_types))$contrasts
if (!length(contrasts)) stop_quietly(paste(opts$contrasts, "has no 'contrasts' list"))
for (k in seq_along(contrasts)) {
    ct <- contrasts[[k]]
    need <- c("id", "variable", "target", "reference")
    if (!all(need %in% names(ct))) {
        stop_quietly(paste0("contrast ", k, " needs ", paste(need, collapse = ", ")))
    }
    ct <- lapply(ct[need], as.character)
    if (!grepl("^[A-Za-z0-9_.-]+$", ct$id)) stop_quietly(paste0("contrast id '", ct$id, "' has bad characters"))
    if (!ct$variable %in% design_vars) {
        stop_quietly(paste0("contrast '", ct$id, "': variable '", ct$variable, "' is not in the design"))
    }
    lv <- levels(coldata[[ct$variable]])
    for (side in c("target", "reference")) {
        if (!ct[[side]] %in% lv) {
            stop_quietly(paste0("contrast '", ct$id, "': ", side, " '", ct[[side]], "' is not a level of '",
                                ct$variable, "' (levels: ", paste(lv, collapse = ", "), ")"))
        }
    }
    if (ct$target == ct$reference) stop_quietly(paste0("contrast '", ct$id, "': target equals reference"))
    contrasts[[k]] <- ct
}
ids <- vapply(contrasts, `[[`, "", "id")
if (anyDuplicated(ids)) stop_quietly("contrast ids must be unique")

gene_names <- NULL
if (!is.null(opts$gene_names)) {
    gn <- read.delim(opts$gene_names, colClasses = "character", check.names = FALSE)
    if (!all(c("gene_id", "gene_name") %in% names(gn))) {
        stop_quietly("--gene_names needs columns gene_id and gene_name")
    }
    gn <- gn[!duplicated(gn$gene_id), ]
    gene_names <- setNames(gn$gene_name, gn$gene_id)
}
name_of <- function(ids) {
    if (is.null(gene_names)) return(rep("", length(ids)))
    out <- unname(gene_names[ids])
    out[is.na(out)] <- ""
    out
}

# --- DESeq2 ---------------------------------------------------------------------------
# DESeqDataSetFromTximport rounds the estimated counts and uses the average transcript
# lengths as gene-specific offsets (normalization factors).
dds <- suppressMessages(DESeqDataSetFromTximport(txi, colData = coldata, design = design))

# Pre-filter: a gene must reach min_count in at least as many samples as the smallest group
# of any contrast variable, so a gene expressed only in one group can still be kept.
contrast_vars <- unique(vapply(contrasts, `[[`, "", "variable"))
n_min <- min(vapply(contrast_vars, function(v) min(table(coldata[[v]])), 0))
keep <- rowSums(counts(dds) >= opts$min_count) >= n_min
message(sprintf("pre-filter: %d of %d genes have >= %g counts in >= %d samples",
                sum(keep), length(keep), opts$min_count, n_min))
if (sum(keep) < 2) stop_quietly("fewer than 2 genes pass the pre-filter")
dds <- dds[keep, ]

dds <- DESeq(dds, quiet = TRUE)

dir.create(opts$outdir, showWarnings = FALSE, recursive = TRUE)
out <- function(f) file.path(opts$outdir, f)
write_tsv <- function(df, f) write.table(df, out(f), sep = "\t", quote = FALSE, row.names = FALSE)
gene_table <- function(mat) {
    mat <- mat[order(rownames(mat)), , drop = FALSE]
    data.frame(gene_id = rownames(mat), gene_name = name_of(rownames(mat)), mat,
               check.names = FALSE, stringsAsFactors = FALSE)
}

# --- one table per contrast -----------------------------------------------------------
# apeglm shrinks a model coefficient, so the variable is re-levelled to the contrast's
# reference and only the Wald test is refitted (size factors and dispersions do not depend
# on the level order). p-values and padj come from the unshrunken test; the shrunken log2FC
# is for ranking and plots.
summary_rows <- list()
for (ct in contrasts) {
    d <- dds
    d[[ct$variable]] <- relevel(d[[ct$variable]], ref = ct$reference)
    d <- nbinomWaldTest(d, quiet = TRUE)
    # The name DESeq2 gives the coefficient: make.names turns characters that R does not
    # allow in names into "." (condition "dex-high" -> condition_dex.high_vs_untreated).
    coef <- make.names(paste0(ct$variable, "_", ct$target, "_vs_", ct$reference))
    if (!coef %in% resultsNames(d)) {
        stop_quietly(paste0("contrast '", ct$id, "': coefficient ", coef, " not found; DESeq2 has ",
                            paste(resultsNames(d), collapse = ", ")))
    }
    res <- results(d, name = coef, alpha = opts$alpha, lfcThreshold = opts$lfc_threshold)
    shr <- suppressMessages(lfcShrink(d, coef = coef, type = "apeglm", quiet = TRUE))
    tab <- data.frame(
        gene_id               = rownames(res),
        gene_name             = name_of(rownames(res)),
        baseMean              = res$baseMean,
        log2FoldChange        = res$log2FoldChange,
        lfcSE                 = res$lfcSE,
        stat                  = res$stat,
        log2FoldChange_shrunk = shr[rownames(res), "log2FoldChange"],
        lfcSE_shrunk          = shr[rownames(res), "lfcSE"],
        pvalue                = res$pvalue,
        padj                  = res$padj,
        stringsAsFactors = FALSE
    )
    tab <- tab[order(tab$padj, tab$pvalue, tab$gene_id, na.last = TRUE), ]
    write_tsv(tab, paste0(ct$id, ".deseq2_results.tsv"))
    sig <- !is.na(tab$padj) & tab$padj < opts$alpha
    summary_rows[[ct$id]] <- data.frame(
        contrast = ct$id, variable = ct$variable, target = ct$target, reference = ct$reference,
        design = paste(deparse(design), collapse = ""), alpha = opts$alpha,
        lfc_threshold = opts$lfc_threshold, genes_in = length(keep), genes_tested = nrow(tab),
        genes_with_padj = sum(!is.na(tab$padj)),
        up = sum(sig & tab$log2FoldChange > 0), down = sum(sig & tab$log2FoldChange < 0)
    )
    message(sprintf("%s: %d up, %d down at padj < %g", ct$id,
                    summary_rows[[ct$id]]$up, summary_rows[[ct$id]]$down, opts$alpha))
}
write_tsv(do.call(rbind, summary_rows), "deseq2_summary.tsv")

write_tsv(gene_table(counts(dds, normalized = TRUE)), "normalized_counts.tsv")
saveRDS(dds, out("deseq2_dds.rds"))

# --- QC: VST, PCA, sample distances ---------------------------------------------------
# blind = TRUE: the transformation does not use the design, so the QC view is unbiased.
# vst() fits on a 1000-gene subset; with fewer genes (test data) use the full version.
vsd <- if (nrow(dds) >= 1000) vst(dds, blind = TRUE) else varianceStabilizingTransformation(dds, blind = TRUE)
vmat <- assay(vsd)
write_tsv(gene_table(vmat), "vst_counts.tsv")

ntop <- min(500, nrow(vmat))
top <- order(apply(vmat, 1, var), decreasing = TRUE)[seq_len(ntop)]
pca <- prcomp(t(vmat[top, , drop = FALSE]))
pct <- round(100 * pca$sdev^2 / sum(pca$sdev^2), 1)
pca_df <- data.frame(sample = colnames(vmat), coldata[colnames(vmat), design_vars, drop = FALSE],
                     PC1 = pca$x[, 1], PC2 = pca$x[, 2],
                     PC1_percent_variance = pct[1], PC2_percent_variance = pct[2],
                     check.names = FALSE, stringsAsFactors = FALSE)
write_tsv(pca_df, "pca.tsv")
for (v in design_vars) {
    p <- ggplot(pca_df, aes(PC1, PC2, colour = .data[[v]])) +
        geom_point(size = 3) +
        geom_text(aes(label = sample), size = 2.5, vjust = -1, show.legend = FALSE) +
        scale_x_continuous(expand = expansion(mult = 0.2)) +
        scale_y_continuous(expand = expansion(mult = 0.2)) +
        labs(x = paste0("PC1 (", pct[1], "%)"), y = paste0("PC2 (", pct[2], "%)"),
             title = paste("PCA of VST values, top", ntop, "genes"), colour = v) +
        theme_bw()
    ggsave(out(paste0("pca_", v, ".png")), p, width = 6, height = 5, dpi = 150)
}

dmat <- as.matrix(dist(t(vmat)))
write_tsv(data.frame(sample = rownames(dmat), dmat, check.names = FALSE), "sample_distances.tsv")
png(out("sample_distances.png"), width = 7, height = 6, units = "in", res = 150, type = "cairo")
pheatmap(dmat, clustering_distance_rows = dist(t(vmat)), clustering_distance_cols = dist(t(vmat)),
         annotation_col = as.data.frame(coldata[, design_vars, drop = FALSE]),
         main = "Sample-to-sample distances (VST)")
invisible(dev.off())
