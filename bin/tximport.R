#!/usr/bin/env Rscript
# Sum Salmon transcript estimates into gene-level tables with tximport.
#
# Run `tximport.R --help` for usage. Only base R and tximport are used (no optparse,
# no readr, no jsonlite: the shared R image does not have them).

usage <- "Usage: tximport.R --tx2gene TX2GENE.tsv [--outdir DIR] QUANT_DIR [QUANT_DIR ...]

Sum Salmon transcript-level estimates into gene-level tables with tximport.

Arguments
  QUANT_DIR        one Salmon output folder per sample (holds quant.sf).
                   The folder name is the sample name.
  --tx2gene FILE   TSV with a header line and columns transcript_id, gene_id, gene_name
                   (made by make_tx2gene.py). Transcript IDs must match quant.sf.
  --outdir DIR     where to write the outputs (default: .)
  -h, --help       show this help and exit
  --version        show the script and tximport versions and exit

Outputs (rows = genes sorted by gene_id; columns gene_id, gene_name, then one per sample)
  gene_counts.tsv                estimated counts, countsFromAbundance = \"no\"
                                 (the input DESeq2 wants, with gene lengths as offsets)
  gene_tpm.tsv                   abundance in TPM
  gene_counts_length_scaled.tsv  counts from TPM scaled by library size and mean gene length
                                 (countsFromAbundance = \"lengthScaledTPM\"; for plots and tools
                                 that cannot use length offsets)
  gene_lengths.tsv               average transcript length per gene and sample
  tximport.rds                   the tximport list (counts, abundance, length,
                                 countsFromAbundance = \"no\"), for DESeqDataSetFromTximport()
  tximport_length_scaled.rds     the same with countsFromAbundance = \"lengthScaledTPM\"
"

script_version <- "1.0.0"

stop_quietly <- function(msg) {
    cat("ERROR: ", msg, "\n\n", usage, sep = "", file = stderr())
    quit(save = "no", status = 1)
}

parse_args <- function(args) {
    opts <- list(tx2gene = NULL, outdir = ".", quant_dirs = character())
    i <- 1
    while (i <= length(args)) {
        a <- args[[i]]
        if (a %in% c("-h", "--help")) {
            cat(usage)
            quit(save = "no", status = 0)
        } else if (a == "--version") {
            cat("tximport.R", script_version, "tximport",
                as.character(packageVersion("tximport")), "\n")
            quit(save = "no", status = 0)
        } else if (a %in% c("--tx2gene", "--outdir")) {
            if (i == length(args)) stop_quietly(paste(a, "needs a value"))
            opts[[sub("^--", "", a)]] <- args[[i + 1]]
            i <- i + 1
        } else if (startsWith(a, "-")) {
            stop_quietly(paste("unknown option", a))
        } else {
            opts$quant_dirs <- c(opts$quant_dirs, a)
        }
        i <- i + 1
    }
    if (is.null(opts$tx2gene)) stop_quietly("--tx2gene is required")
    if (length(opts$quant_dirs) == 0) stop_quietly("give at least one Salmon quant folder")
    opts
}

opts <- parse_args(commandArgs(trailingOnly = TRUE))

suppressPackageStartupMessages(library(tximport))

# --- inputs ---------------------------------------------------------------------------
if (!file.exists(opts$tx2gene)) stop_quietly(paste("tx2gene file not found:", opts$tx2gene))
tx2gene <- read.delim(opts$tx2gene, colClasses = "character", check.names = FALSE)
need <- c("transcript_id", "gene_id", "gene_name")
if (!all(need %in% names(tx2gene))) {
    stop_quietly(paste0("tx2gene needs columns ", paste(need, collapse = ", "),
                        "; found ", paste(names(tx2gene), collapse = ", ")))
}

# Sample name = folder name. Sorted, so the column order never depends on staging order.
quant_dirs <- sort(sub("/+$", "", opts$quant_dirs))
samples <- basename(quant_dirs)
if (anyDuplicated(samples)) stop_quietly("two quant folders have the same name")
files <- file.path(quant_dirs, "quant.sf")
missing <- files[!file.exists(files)]
if (length(missing)) stop_quietly(paste("quant.sf not found:", paste(missing, collapse = ", ")))
names(files) <- samples

# Every transcript Salmon quantified must be in tx2gene; otherwise its reads would be
# dropped without notice. (tx2gene may list more: Salmon collapses identical sequences.)
quant_ids <- read.delim(files[[1]], colClasses = c(Name = "character"))$Name
not_in_table <- setdiff(quant_ids, tx2gene$transcript_id)
if (length(not_in_table)) {
    stop_quietly(paste0(length(not_in_table), " transcripts in ", files[[1]],
                        " are not in the tx2gene table, e.g. ", not_in_table[[1]],
                        " (were both made from the same transcripts FASTA?)"))
}

# --- tximport -------------------------------------------------------------------------
# type = "salmon": read Name / EffectiveLength / TPM / NumReads from quant.sf.
# dropInfReps = TRUE: no bootstrap replicates are made (and jsonlite is not in the image).
run_tximport <- function(cfa) {
    tximport(files, type = "salmon", tx2gene = tx2gene[, c("transcript_id", "gene_id")],
             countsFromAbundance = cfa, dropInfReps = TRUE)
}
txi    <- run_tximport("no")
txi_ls <- run_tximport("lengthScaledTPM")

# --- outputs --------------------------------------------------------------------------
gene_names <- tx2gene[!duplicated(tx2gene$gene_id), c("gene_id", "gene_name")]
gene_names <- setNames(gene_names$gene_name, gene_names$gene_id)

write_table <- function(mat, file) {
    mat <- mat[order(rownames(mat)), , drop = FALSE]
    out <- data.frame(gene_id = rownames(mat), gene_name = unname(gene_names[rownames(mat)]),
                      mat, check.names = FALSE, stringsAsFactors = FALSE)
    write.table(out, file.path(opts$outdir, file), sep = "\t", quote = FALSE, row.names = FALSE)
}

dir.create(opts$outdir, showWarnings = FALSE, recursive = TRUE)
write_table(txi$counts,    "gene_counts.tsv")
write_table(txi$abundance, "gene_tpm.tsv")
write_table(txi_ls$counts, "gene_counts_length_scaled.tsv")
write_table(txi$length,    "gene_lengths.tsv")
saveRDS(txi,    file.path(opts$outdir, "tximport.rds"))
saveRDS(txi_ls, file.path(opts$outdir, "tximport_length_scaled.rds"))

message(sprintf("%d samples, %d transcripts -> %d genes", length(samples),
                length(quant_ids), nrow(txi$counts)))
