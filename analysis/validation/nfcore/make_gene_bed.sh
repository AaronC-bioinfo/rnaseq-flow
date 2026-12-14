#!/usr/bin/env bash
# Build data/ref/gencode.v50.annotation.bed (BED12, plain text) from the GENCODE 50 GTF
# for the nf-core/rnaseq secondary check (M4-T08), passed in as --gene_bed.
#
# Why: without --gene_bed, nf-core makes the BED with EAUTILS_GTF2BED, whose Perl
# script loads the whole GTF into RAM and was killed twice (exit 137) under the
# 6 GB laptop cap. The UCSC tools below do the same job with much less memory.
#
# Run from anywhere:  bash analysis/validation/nfcore/make_gene_bed.sh
#
# Containers (BioContainers on quay.io, pinned by digest; checked 2026-12-13,
# newest tags, built 2026-10-21; amd64-only tags):
#   ucsc-gtftogenepred:502--ha7d8dd5_0-amd64
#     sha256:73cde8a3d437a070a5d0b7212fad18eb6d0ec404b415a01acf78bf08432e44f4
#   ucsc-genepredtobed:502--ha7d8dd5_0-amd64
#     sha256:5175553286a2e62a7dddb7f04ddf766daf2a796bafab686e774ab04090c64a3a
set -euo pipefail

GTF2GP=quay.io/biocontainers/ucsc-gtftogenepred@sha256:73cde8a3d437a070a5d0b7212fad18eb6d0ec404b415a01acf78bf08432e44f4
GP2BED=quay.io/biocontainers/ucsc-genepredtobed@sha256:5175553286a2e62a7dddb7f04ddf766daf2a796bafab686e774ab04090c64a3a

# The repo root is three folders above this script.
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)
REF="$REPO/data/ref"
GTF=gencode.v50.annotation.gtf.gz
BED=gencode.v50.annotation.bed

# Skip all work if the BED is already there and not empty.
if [[ -s "$REF/$BED" ]]; then
    echo "$REF/$BED already exists, nothing to do."
    exit 0
fi
[[ -s "$REF/$GTF" ]] || { echo "Missing $REF/$GTF" >&2; exit 1; }

# Intermediate files get a .tmp name, so a stopped run never leaves a half-made BED
# that the skip check above would trust. They are removed on exit.
trap 'rm -f "$REF/$BED.genePred.tmp" "$REF/$BED.tmp"' EXIT

# Shared docker options: delete the container afterwards, run as me (so the files
# are mine, not root's), and mount data/ref as /ref inside the container.
DOCKER=(docker run --rm -u "$(id -u):$(id -g)" -v "$REF:/ref")

# Step 1: GTF -> genePred. gtfToGenePred reads the .gz directly and writes one line
# per transcript. -genePredExt adds the extended columns (gene name, CDS status,
# exon frames), which genePredToBed needs to read this format.
# After the tool, the container prints its own peak memory (cgroup memory.peak),
# because /usr/bin/time around docker run only measures the docker client.
echo "Step 1/2: gtfToGenePred -genePredExt"
"${DOCKER[@]}" "$GTF2GP" sh -c \
    "gtfToGenePred -genePredExt /ref/$GTF /ref/$BED.genePred.tmp && \
     echo \"  container peak memory: \$((\$(cat /sys/fs/cgroup/memory.peak) / 1048576)) MiB\""

# Step 2: genePred -> BED12. One line per transcript: chrom, start, end, name,
# score, strand, thickStart/End (CDS), colour, exon count, exon sizes, exon starts.
echo "Step 2/2: genePredToBed"
"${DOCKER[@]}" "$GP2BED" sh -c \
    "genePredToBed /ref/$BED.genePred.tmp /ref/$BED.tmp && \
     echo \"  container peak memory: \$((\$(cat /sys/fs/cgroup/memory.peak) / 1048576)) MiB\""

# Step 3: give the finished BED its real name only now that both steps worked.
mv "$REF/$BED.tmp" "$REF/$BED"
echo "Wrote $REF/$BED ($(wc -l < "$REF/$BED") lines)"
