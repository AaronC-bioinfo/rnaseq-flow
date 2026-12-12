#!/usr/bin/env bash
# Prepare the laptop reference for Dataset A: GENCODE 50 transcripts + GTF, transcriptome only (no decoys).
#
# Usage (from the repo root):
#   bash scripts/prepare_reference_laptop.sh --dry-run     # list URLs, sizes and what is already there
#   bash scripts/prepare_reference_laptop.sh               # download what is missing, check, filter, write manifest
#   bash scripts/prepare_reference_laptop.sh --outdir DIR  # default: data/ref
#
# Steps:
#   1. Download gencode.v50.transcripts.fa.gz and gencode.v50.annotation.gtf.gz from EBI (307 MB in total)
#      with wget -c into <file>.part; size and md5 are checked before the file is renamed. Files already
#      there (e.g. from tests/make_test_data.sh) are md5-checked and not downloaded again.
#   2. Write gencode.v50.transcripts.chr.fa.gz: only the transcripts that are in the GTF (the reference
#      chromosomes). The full FASTA also has transcripts of patch/haplotype/scaffold genes with their own
#      gene IDs; in the index they would take reads from the main copy of the gene and they have no GTF entry.
#   3. Write reference_manifest.json (release, URLs, bytes, md5s, counts, "decoys": false).
# Tools: bash, wget, md5sum, awk, gzip, stat, df (all standard on Ubuntu).
set -euo pipefail

OUTDIR=data/ref
DRY_RUN=0
RELEASE=50
ENSEMBL=116
BASE=https://ftp.ebi.ac.uk/pub/databases/gencode/Gencode_human/release_$RELEASE
RETRY="--retry-connrefused --tries=20 --waitretry=10 --timeout=60"   # EBI refuses connections at random

usage() { sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --outdir)  [ $# -ge 2 ] || { echo "--outdir needs a folder" >&2; exit 2; }; OUTDIR=$2; shift ;;
    -h|--help) usage; exit 0 ;;
    *)         echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
  esac
  shift
done

# file  bytes  md5   (md5 from GENCODE release_50/MD5SUMS; bytes from the download of 2026-12-03)
TX=gencode.v$RELEASE.transcripts.fa.gz
GTF=gencode.v$RELEASE.annotation.gtf.gz
TX_BYTES=183554921;  TX_MD5=4d5bd41b247480e12c0b370490f52ddd
GTF_BYTES=124527720; GTF_MD5=2d273848c6068682fabea72fae4896a9
TX_CHR=gencode.v$RELEASE.transcripts.chr.fa.gz        # made here: transcripts on the reference chromosomes
MANIFEST=reference_manifest.json

gb() { awk -v b="$1" 'BEGIN {printf "%.2f GB", b / 1e9}'; }

NEED=0
[ -f "$OUTDIR/$TX" ]  || NEED=$((NEED + TX_BYTES))
[ -f "$OUTDIR/$GTF" ] || NEED=$((NEED + GTF_BYTES))
d=$OUTDIR; while [ ! -d "$d" ]; do d=$(dirname "$d"); done
FREE=$(( $(df -Pk "$d" | awk 'NR == 2 {print $4}') * 1024 ))

echo "GENCODE $RELEASE (Ensembl $ENSEMBL, GRCh38), transcriptome only, no decoys -> $OUTDIR"
echo "Source files: $(gb $((TX_BYTES + GTF_BYTES))). Still to download: $(gb "$NEED"). Free on disk: $(gb "$FREE")."

if [ "$DRY_RUN" -eq 1 ]; then
  echo
  printf '%-40s %12s  %s\n' "file" "bytes" "url"
  printf '%-40s %12s  %s\n' "$TX"  "$TX_BYTES"  "$BASE/$TX"
  printf '%-40s %12s  %s\n' "$GTF" "$GTF_BYTES" "$BASE/$GTF"
  echo
  echo "Dry run: nothing downloaded or written."
  exit 0
fi

[ "$FREE" -ge $((NEED + 400000000)) ] || { echo "Not enough free disk in $OUTDIR." >&2; exit 1; }
for tool in wget md5sum awk gzip; do
  command -v "$tool" > /dev/null || { echo "$tool is not installed" >&2; exit 1; }
done
mkdir -p "$OUTDIR"

check() {   # check <path> <bytes> <md5>: size first (fast), then md5
  local path=$1 bytes=$2 md5=$3 size sum
  size=$(stat -c %s "$path")
  [ "$size" -eq "$bytes" ] || { echo "$path: $size bytes, expected $bytes" >&2; return 1; }
  sum=$(md5sum "$path" | cut -d' ' -f1)
  [ "$sum" = "$md5" ] || { echo "$path: md5 $sum, expected $md5" >&2; return 1; }
}

fetch() {   # fetch <file> <bytes> <md5>
  local file=$1 bytes=$2 md5=$3 dest="$OUTDIR/$1"
  if [ -f "$dest" ]; then
    check "$dest" "$bytes" "$md5" || { echo "Existing $dest is wrong. Move it away and run again." >&2; exit 1; }
    echo "$file: already here, md5 OK"
    return
  fi
  echo "$file ($(gb "$bytes")): downloading"
  wget -c -nv $RETRY -O "$dest.part" "$BASE/$file" < /dev/null
  check "$dest.part" "$bytes" "$md5" || { echo "Download of $file is wrong. Delete $dest.part and run again." >&2; exit 1; }
  mv "$dest.part" "$dest"
  echo "$file: md5 OK"
}

# 1) Source files
fetch "$TX"  "$TX_BYTES"  "$TX_MD5"
fetch "$GTF" "$GTF_BYTES" "$GTF_MD5"

# 2) Counts in the GTF, and the transcript IDs it has
N_GTF_GENES=$(zcat "$OUTDIR/$GTF" | awk -F'\t' '$3 == "gene"' | wc -l)
N_GTF_TX=$(zcat "$OUTDIR/$GTF" | awk -F'\t' '$3 == "transcript"' | wc -l)

# Keep a FASTA record only if its transcript ID (header field 1) is a GTF transcript.
# gzip -n leaves out the time stamp, so the same input always gives the same md5.
TMP="$OUTDIR/$TX_CHR.part"
awk -v gtf="$OUTDIR/$GTF" '
  BEGIN {
    cmd = "zcat \"" gtf "\""
    while ((cmd | getline line) > 0) {
      split(line, c, "\t")
      if (c[3] == "transcript" && match(c[9], /transcript_id "[^"]+"/)) keep[substr(c[9], RSTART + 15, RLENGTH - 16)] = 1
    }
    close(cmd)
  }
  /^>/ { split(substr($0, 2), h, "|"); ok = (h[1] in keep); n_all++; if (ok) n_kept++ }
  ok
  END { print n_all, n_kept > "/dev/stderr" }
' <(zcat "$OUTDIR/$TX") 2> "$OUTDIR/.counts" | gzip -n -6 > "$TMP"
read -r N_FA_TX N_CHR_TX < "$OUTDIR/.counts"
rm -f "$OUTDIR/.counts"

[ "$N_CHR_TX" -eq "$N_GTF_TX" ] \
  || { echo "kept $N_CHR_TX transcripts, but the GTF has $N_GTF_TX: some GTF transcripts are missing from the FASTA" >&2; exit 1; }
N_CHR_GENES=$(zcat "$TMP" | awk '/^>/ {split($0, h, "|"); g[h[2]] = 1} END {print length(g)}')
mv "$TMP" "$OUTDIR/$TX_CHR"
CHR_BYTES=$(stat -c %s "$OUTDIR/$TX_CHR")
CHR_MD5=$(md5sum "$OUTDIR/$TX_CHR" | cut -d' ' -f1)
echo "$TX_CHR: $N_CHR_TX of $N_FA_TX transcripts ($((N_FA_TX - N_CHR_TX)) patch/haplotype/scaffold transcripts left out), $N_CHR_GENES genes"

# 3) Manifest
COMMIT=$(git rev-parse --short HEAD 2> /dev/null || echo unknown)
cat > "$OUTDIR/$MANIFEST.part" << EOF
{
  "name": "rnaseq-flow laptop reference (transcriptome only)",
  "created": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "script": "scripts/prepare_reference_laptop.sh",
  "git_commit": "$COMMIT",
  "provider": "GENCODE",
  "release": "$RELEASE",
  "ensembl_release": "$ENSEMBL",
  "genome": "GRCh38",
  "base_url": "$BASE",
  "decoys": false,
  "note": "No decoys: Salmon results from this reference must be labelled 'no decoys'.",
  "salmon_index_input": "$TX_CHR",
  "files": [
    {"file": "$TX", "role": "source transcripts (all)", "url": "$BASE/$TX", "bytes": $TX_BYTES, "md5": "$TX_MD5", "transcripts": $N_FA_TX},
    {"file": "$GTF", "role": "source annotation (reference chromosomes)", "url": "$BASE/$GTF", "bytes": $GTF_BYTES, "md5": "$GTF_MD5", "genes": $N_GTF_GENES, "transcripts": $N_GTF_TX},
    {"file": "$TX_CHR", "role": "index input: transcripts that are in the GTF", "derived_from": "$TX", "bytes": $CHR_BYTES, "md5": "$CHR_MD5", "genes": $N_CHR_GENES, "transcripts": $N_CHR_TX}
  ]
}
EOF
mv "$OUTDIR/$MANIFEST.part" "$OUTDIR/$MANIFEST"
echo "Done: $OUTDIR/$MANIFEST"
