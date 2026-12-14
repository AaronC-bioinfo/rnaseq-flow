#!/usr/bin/env bash
# M4-T08: run OUR tximport and DESeq2 steps on nf-core/rnaseq 3.28.0's Salmon output,
# then compare with our Dataset A results (analysis/validation/nfcore_compare.R).
#
# Run from the repo root, after the nf-core run (results_nfcore/) and our test_full run (results/):
#   bash analysis/validation/nfcore_compare.sh
#
# Steps (all in our pinned shared R image, the one TXIMPORT and DESEQ2_DE use):
#   1. bin/tximport.R  on results_nfcore/salmon/<sample>/quant.sf (8 folders), with the
#      tx2gene table of our run (made by TX2GENE from the same GENCODE 50 GTF).
#   2. bin/deseq2_de.R with the test_full settings: samplesheet_airway.csv (condition, donor),
#      contrasts_test.yml (dex_vs_untreated), design '~ donor + condition', alpha 0.05,
#      lfc_threshold 0, default pre-filter (>= 10 counts in >= 4 samples).
#   3. nfcore_compare.R writes the tables and plot to analysis/validation/output/.
# The step 1-2 outputs go to results_nfcore/rnaseq-flow_de/ (git-ignored, large); the folder
# is emptied first, so every run repeats everything from quant.sf.
set -euo pipefail

if [[ ! -f main.nf || ! -d results_nfcore/salmon ]]; then
    echo "Run this from the rnaseq-flow repo root, after the nf-core run." >&2
    exit 1
fi
REPO=$(pwd)
IMAGE=community.wave.seqera.io/library/bioconductor-deseq2_bioconductor-apeglm_bioconductor-fgsea_bioconductor-tximport_pruned:303a4f7245d45901@sha256:dad57d36113d07851506a5f07bd0bd0fbfeee1a7ef290320b52881b36bdf6a5c
DE=results_nfcore/rnaseq-flow_de

# Mount the repo at the same path, run as me, work from the repo root.
R=(docker run --rm -u "$(id -u):$(id -g)" -v "$REPO:$REPO" -w "$REPO" "$IMAGE")

rm -rf "$DE"
mkdir -p "$DE"

echo "1/3 tximport (our bin/tximport.R) on nf-core's quant.sf"
"${R[@]}" Rscript bin/tximport.R \
    --tx2gene results/tximport/tx2gene.tsv \
    --outdir "$DE" \
    results_nfcore/salmon/SRR1039508 results_nfcore/salmon/SRR1039509 \
    results_nfcore/salmon/SRR1039512 results_nfcore/salmon/SRR1039513 \
    results_nfcore/salmon/SRR1039516 results_nfcore/salmon/SRR1039517 \
    results_nfcore/salmon/SRR1039520 results_nfcore/salmon/SRR1039521

echo "2/3 DESeq2 (our bin/deseq2_de.R), test_full settings"
"${R[@]}" Rscript bin/deseq2_de.R \
    --txi "$DE/tximport.rds" \
    --samplesheet assets/samplesheet_airway.csv \
    --contrasts assets/contrasts_test.yml \
    --gene_names results/tximport/tx2gene.tsv \
    --design '~ donor + condition' \
    --alpha 0.05 \
    --lfc_threshold 0 \
    --outdir "$DE"

echo "3/3 compare with results/deseq2"
"${R[@]}" Rscript analysis/validation/nfcore_compare.R \
    --ours results/deseq2/dex_vs_untreated.deseq2_results.tsv \
    --nfcore "$DE/dex_vs_untreated.deseq2_results.tsv" \
    --ours_salmon results/salmon \
    --nfcore_salmon results_nfcore/salmon \
    --nfcore_mqc results_nfcore/multiqc/multiqc_report_data/multiqc_general_stats.txt \
    --outdir analysis/validation/output
