#!/usr/bin/env bash
# Download the SARS-CoV-2 reference genome NC_045512.2 (Wuhan-Hu-1) from NCBI and check it.
#
# Usage (from the repo root):
#   bash scripts/fetch_sars_cov2.sh                  # writes tests/data/ref/sars_cov2.fa.gz
#   bash scripts/fetch_sars_cov2.sh --outdir DIR     # writes DIR/sars_cov2.fa.gz
#   bash scripts/fetch_sars_cov2.sh --dry-run        # print the URL and checks; download nothing
#
# Used as --viral_fasta: PREPARE_REFERENCE adds it to the transcripts as one extra "transcript",
# so Salmon can count reads from the virus (total viral fraction only, blueprint §10.10).
# The record is pinned by its version (.2): 1 sequence, 29,903 bp, md5 of the FASTA text below.
# The result is written with gzip -n (no name, no time stamp), so every run gives the same md5.
# Tools: bash, curl, md5sum, grep, tr, wc, gzip.
set -euo pipefail

OUTDIR=tests/data/ref
DRY_RUN=0
ACC=NC_045512.2
URL="https://eutils.ncbi.nlm.nih.gov/entrez/eutils/efetch.fcgi?db=nuccore&id=${ACC}&rettype=fasta&retmode=text"
MD5=863ee5dba1da0ca3f87783782284d489    # FASTA text from NCBI efetch, checked 2026-12-13
LENGTH=29903

usage() { sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --outdir)  OUTDIR="${2:?--outdir needs a folder}"; shift ;;
    -h|--help) usage; exit 0 ;;
    *)         echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

OUT="$OUTDIR/sars_cov2.fa.gz"
if [ "$DRY_RUN" -eq 1 ]; then
  echo "URL:    $URL"
  echo "Checks: 1 sequence named $ACC, $LENGTH bp, md5 $MD5"
  echo "Output: $OUT"
  exit 0
fi

mkdir -p "$OUTDIR"
TMP="$OUT.part.fa"
curl -sS --fail --retry 5 -o "$TMP" "$URL"

got_md5=$(md5sum "$TMP" | cut -d' ' -f1)
n_seq=$(grep -c '^>' "$TMP")
name=$(grep -m1 '^>' "$TMP" | sed -e 's/^>//' -e 's/[[:space:]].*//')
len=$(grep -v '^>' "$TMP" | tr -d '\n' | wc -c)
[ "$got_md5" = "$MD5" ] || { echo "md5 is $got_md5, expected $MD5" >&2; exit 1; }
[ "$n_seq" -eq 1 ]      || { echo "$n_seq sequences, expected 1" >&2; exit 1; }
[ "$name" = "$ACC" ]    || { echo "sequence is $name, expected $ACC" >&2; exit 1; }
[ "$len" -eq "$LENGTH" ] || { echo "$len bp, expected $LENGTH" >&2; exit 1; }

gzip -n -c "$TMP" > "$OUT"
rm -f "$TMP"
echo "$OUT: $ACC, $len bp, md5 (gz) $(md5sum "$OUT" | cut -d' ' -f1)"
