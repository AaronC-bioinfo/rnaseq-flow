#!/usr/bin/env Rscript
# Gene set enrichment (preranked GSEA) with fgsea on DESEQ2_DE result tables.
#
# Run `fgsea.R --help` for usage. Only base R, fgsea and ggplot2 are used (no optparse and
# no msigdbr: gene sets come from a GMT file stored in the repository, never downloaded).

usage <- "Usage: fgsea.R --results A.deseq2_results.tsv[,B.deseq2_results.tsv,...] --gmt SETS.gmt [options]

Preranked gene set enrichment with fgsea (fgseaMultilevel) for each DESeq2 contrast.

Required
  --results FILES   comma-separated DESEQ2_DE tables (<id>.deseq2_results.tsv); each needs the
                    columns gene_name and stat (the unshrunken Wald statistic)
  --gmt FILE        gene sets as GMT with gene symbols (e.g. assets/h.all.v2026.2.Hs.symbols.gmt)

Options
  --min_size NUM    smallest gene set to test, counted after matching to ranked genes (default 15)
  --max_size NUM    largest gene set to test (default 500)
  --alpha NUM       padj level for the summary counts and plot colours (default 0.05)
  --top NUM         sets per direction in the plot (default 10)
  --seed NUM        random seed; fgseaMultilevel samples random gene sets (default 42)
  --outdir DIR      where to write the outputs (default: .)
  -h, --help        show this help and exit
  --version         show the script and fgsea versions and exit

Ranking
  Genes are ranked by the Wald stat (sign = direction, size = evidence). Genes with stat NA or
  no gene_name are dropped; if several genes share a name, the one with the largest |stat| is kept.

Outputs
  <id>.fgsea.tsv      one per contrast, sorted by pval: pathway, size, ES, NES, pval, padj,
                      log2err, leading_edge_size, leading_edge (comma-separated gene names)
  <id>.fgsea.png      NES of the top up and top down sets, coloured by padj < alpha
  fgsea_summary.tsv   per contrast: genes ranked, sets tested, sets up and down at padj < alpha
"

script_version <- "1.0.0"

stop_quietly <- function(msg) {
    cat("ERROR: ", msg, "\n\n", usage, sep = "", file = stderr())
    quit(save = "no", status = 1)
}

parse_args <- function(args) {
    opts <- list(results = NULL, gmt = NULL, min_size = "15", max_size = "500", alpha = "0.05",
                 top = "10", seed = "42", outdir = ".")
    i <- 1
    while (i <= length(args)) {
        a <- args[[i]]
        if (a %in% c("-h", "--help")) {
            cat(usage)
            quit(save = "no", status = 0)
        } else if (a == "--version") {
            cat("fgsea.R", script_version, "fgsea", as.character(packageVersion("fgsea")), "\n")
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
    for (req in c("results", "gmt")) {
        if (is.null(opts[[req]])) stop_quietly(paste0("--", req, " is required"))
    }
    for (num in c("min_size", "max_size", "alpha", "top", "seed")) {
        v <- suppressWarnings(as.numeric(opts[[num]]))
        if (is.na(v) || v < 0) stop_quietly(paste0("--", num, " must be a number >= 0"))
        opts[[num]] <- v
    }
    if (opts$alpha <= 0 || opts$alpha >= 1) stop_quietly("--alpha must be between 0 and 1")
    if (opts$min_size < 1 || opts$max_size < opts$min_size) {
        stop_quietly("--min_size must be >= 1 and --max_size >= --min_size")
    }
    opts$results <- strsplit(opts$results, ",", fixed = TRUE)[[1]]
    opts
}

opts <- parse_args(commandArgs(trailingOnly = TRUE))

suppressPackageStartupMessages({
    library(fgsea)
    library(ggplot2)
})

# --- inputs ---------------------------------------------------------------------------
for (f in c(opts$results, opts$gmt)) {
    if (!file.exists(f)) stop_quietly(paste("file not found:", f))
}
suffix <- "\\.deseq2_results\\.tsv$"
bad <- opts$results[!grepl(suffix, basename(opts$results))]
if (length(bad)) stop_quietly(paste("results files must end in .deseq2_results.tsv:", paste(bad, collapse = ", ")))
ids <- sub(suffix, "", basename(opts$results))
if (anyDuplicated(ids)) stop_quietly("two results files have the same contrast id")
ord <- order(ids)
ids <- ids[ord]
files <- opts$results[ord]

pathways <- gmtPathways(opts$gmt)
if (!length(pathways)) stop_quietly(paste(opts$gmt, "has no gene sets"))
message(sprintf("%s: %d gene sets, %d distinct genes", basename(opts$gmt), length(pathways),
                length(unique(unlist(pathways)))))

dir.create(opts$outdir, showWarnings = FALSE, recursive = TRUE)
out <- function(f) file.path(opts$outdir, f)
write_tsv <- function(df, f) write.table(df, out(f), sep = "\t", quote = FALSE, row.names = FALSE)

# Ranked vector: named by gene symbol (the GMT uses symbols), one value per name.
make_ranks <- function(f) {
    tab <- read.delim(f, colClasses = "character", check.names = FALSE)
    if (!all(c("gene_name", "stat") %in% names(tab))) stop_quietly(paste(f, "needs columns gene_name and stat"))
    stat <- suppressWarnings(as.numeric(tab$stat))
    ok <- !is.na(stat) & tab$gene_name != ""
    tab <- data.frame(gene_name = tab$gene_name[ok], stat = stat[ok], stringsAsFactors = FALSE)
    tab <- tab[order(-abs(tab$stat), tab$gene_name), ]
    n_dup <- sum(duplicated(tab$gene_name))
    tab <- tab[!duplicated(tab$gene_name), ]
    ranks <- setNames(tab$stat, tab$gene_name)
    ranks <- ranks[order(-ranks, names(ranks))]
    list(ranks = ranks, n_dropped = sum(!ok), n_dup = n_dup)
}

empty_table <- data.frame(pathway = character(), size = integer(), ES = numeric(), NES = numeric(),
                          pval = numeric(), padj = numeric(), log2err = numeric(),
                          leading_edge_size = integer(), leading_edge = character())

# --- one enrichment per contrast ------------------------------------------------------
summary_rows <- list()
for (k in seq_along(ids)) {
    id <- ids[[k]]
    r <- make_ranks(files[[k]])
    ranks <- r$ranks
    if (length(ranks) < 2) stop_quietly(paste0(id, ": fewer than 2 genes with a stat and a gene_name"))
    n_tested <- sum(vapply(pathways, function(s) {
        n <- sum(unique(s) %in% names(ranks))
        n >= opts$min_size && n <= opts$max_size
    }, TRUE))

    if (n_tested > 0) {
        # Same seed before every contrast, one process (nproc = 1): the random gene sets that
        # fgseaMultilevel draws are the same on every run, so the p-values are reproducible.
        set.seed(opts$seed)
        res <- fgseaMultilevel(pathways, ranks, minSize = opts$min_size, maxSize = opts$max_size,
                               eps = 0, nproc = 1)
        tab <- data.frame(
            pathway           = res$pathway,
            size              = res$size,
            ES                = res$ES,
            NES               = res$NES,
            pval              = res$pval,
            padj              = res$padj,
            log2err           = res$log2err,
            leading_edge_size = lengths(res$leadingEdge),
            leading_edge      = vapply(res$leadingEdge, paste, "", collapse = ","),
            stringsAsFactors  = FALSE
        )
        tab <- tab[order(tab$pval, tab$pathway, na.last = TRUE), ]
    } else {
        warning(sprintf("%s: no gene set has %g to %g of the %d ranked genes; writing an empty table",
                        id, opts$min_size, opts$max_size, length(ranks)), call. = FALSE)
        tab <- empty_table
    }
    write_tsv(tab, paste0(id, ".fgsea.tsv"))

    sig <- !is.na(tab$padj) & tab$padj < opts$alpha
    summary_rows[[id]] <- data.frame(
        contrast = id, gene_sets = basename(opts$gmt), min_size = opts$min_size,
        max_size = opts$max_size, alpha = opts$alpha, seed = opts$seed,
        genes_ranked = length(ranks), genes_dropped = r$n_dropped, duplicate_names = r$n_dup,
        sets_in_gmt = length(pathways), sets_tested = nrow(tab),
        up = sum(sig & tab$NES > 0), down = sum(sig & tab$NES < 0)
    )
    message(sprintf("%s: %d genes ranked, %d sets tested, %d up and %d down at padj < %g", id,
                    length(ranks), nrow(tab), summary_rows[[id]]$up, summary_rows[[id]]$down, opts$alpha))

    # Plot: the top sets by p-value in each direction, NES as bars.
    up <- head(tab[!is.na(tab$NES) & tab$NES > 0, ], opts$top)
    down <- head(tab[!is.na(tab$NES) & tab$NES < 0, ], opts$top)
    top <- rbind(up, down)
    if (nrow(top)) {
        top$label <- sub("^HALLMARK_", "", top$pathway)
        top$label <- factor(top$label, levels = top$label[order(top$NES)])
        top$significant <- factor(!is.na(top$padj) & top$padj < opts$alpha, levels = c(TRUE, FALSE),
                                  labels = c(paste("padj <", opts$alpha), paste("padj >=", opts$alpha)))
        p <- ggplot(top, aes(x = NES, y = label, fill = significant)) +
            geom_col() +
            geom_vline(xintercept = 0, linewidth = 0.3) +
            scale_fill_manual(values = c("#b2182b", "grey70"), drop = FALSE) +
            labs(x = "Normalized enrichment score (NES)", y = NULL, fill = NULL,
                 title = paste0(id, ": top gene sets (fgsea)"),
                 subtitle = paste0("ranked by Wald stat, ", length(ranks), " genes, ",
                                   nrow(tab), " sets tested")) +
            theme_bw() + theme(legend.position = "bottom")
    } else {
        p <- ggplot() +
            annotate("text", x = 0, y = 0, label = paste0(id, ": no gene set had ", opts$min_size,
                                                          " to ", opts$max_size, " ranked genes")) +
            theme_void()
    }
    ggsave(out(paste0(id, ".fgsea.png")), p, width = 7, height = max(3, 1.5 + 0.3 * nrow(top)), dpi = 150)
}
write_tsv(do.call(rbind, summary_rows), "fgsea_summary.tsv")
