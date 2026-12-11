#!/usr/bin/env bash
# Download Dataset A (airway, GSE52778: 4 cell lines x untreated/Dex) from ENA and check every md5.
#
# Usage (from the repo root):
#   bash scripts/fetch_dataset_a.sh --dry-run           # list URLs, sizes and free disk; download nothing
#   bash scripts/fetch_dataset_a.sh                     # download the _1/_2 pairs (16 files, 21.72 GB)
#   bash scripts/fetch_dataset_a.sh --with-unpaired     # also the 4 <run>.fastq.gz files (20 files, 25.02 GB)
#   bash scripts/fetch_dataset_a.sh --outdir DIR        # default: data/raw/airway
#
# The file list, sizes and md5s in this script are copied from docs/data_inventory.md (ENA filereport for
# PRJNA229998, checked 2026-12-10). The script needs no network for --dry-run.
# Pairs only by default: the samplesheet has fastq_1/fastq_2 only, so the unpaired files are not used.
#
# Download: wget -c into <file>.part (so a stopped run resumes), then size and md5 are checked and
# only then is the file renamed to <file>. Files that are already there are md5-checked and skipped.
# Tools: bash, wget, md5sum, awk, df (all standard on Ubuntu).
set -euo pipefail

OUTDIR=data/raw/airway
DRY_RUN=0
WITH_UNPAIRED=0
BASE=https://ftp.sra.ebi.ac.uk/vol1/fastq
RETRY="--retry-connrefused --tries=20 --waitretry=10 --timeout=60"   # EBI refuses connections at random

usage() { sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run)        DRY_RUN=1 ;;
    --with-unpaired)  WITH_UNPAIRED=1 ;;
    --outdir)         [ $# -ge 2 ] || { echo "--outdir needs a folder" >&2; exit 2; }; OUTDIR=$2; shift ;;
    -h|--help)        usage; exit 0 ;;
    *)                echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
  esac
  shift
done

# run  file  bytes  md5   (ENA, 2026-12-10)
MANIFEST="\
SRR1039508 SRR1039508_1.fastq.gz 1243786980 d57df747bc142e9850074d512ab9d6db
SRR1039508 SRR1039508_2.fastq.gz 1230997455 3331c6a9e0183ff9d398a3292dd45f66
SRR1039509 SRR1039509_1.fastq.gz 1144872640 49400c5685f36f830a277a59004b119d
SRR1039509 SRR1039509_2.fastq.gz 1152074727 ab4410a432cc18c1b9f10f93634e5310
SRR1039512 SRR1039512_1.fastq.gz 1592766115 a35f30576f25ea548c7b3a28895a81cf
SRR1039512 SRR1039512_2.fastq.gz 1588864003 83bbe3c587d9477938826ea19c53a281
SRR1039513 SRR1039513.fastq.gz 1453190296 b3073b5b057f24208ac1853fdd4b5875
SRR1039513 SRR1039513_1.fastq.gz 918567614 945cb34259d6dbf0362fe9018f769de4
SRR1039513 SRR1039513_2.fastq.gz 921283600 ecb43490d03c9b325352e70488d58611
SRR1039516 SRR1039516.fastq.gz 151357429 8f97b3dc8170ecd6fffb39101c3e5bf5
SRR1039516 SRR1039516_1.fastq.gz 1478023204 2c4d2ba3b812f14bce25966c98b5b5df
SRR1039516 SRR1039516_2.fastq.gz 1481099287 8599c02799338b9514e8d0077a8409e4
SRR1039517 SRR1039517_1.fastq.gz 2034416969 1f2796f07033ec3bfab0981bd0674bb9
SRR1039517 SRR1039517_2.fastq.gz 2029298187 008ba2b3b589d553e3e9f8890d5481c2
SRR1039520 SRR1039520.fastq.gz 727117482 d8251c87ba3c803d4344c2b24c77b19d
SRR1039520 SRR1039520_1.fastq.gz 1162698060 ca8e0014e7ba56982adc37439cea0755
SRR1039520 SRR1039520_2.fastq.gz 1164935922 62838f21e66ec78030b51ee6019420ef
SRR1039521 SRR1039521.fastq.gz 967918863 637e08d030778c6581731647f3c3d8cc
SRR1039521 SRR1039521_1.fastq.gz 1289159510 4be82ad33d7d4990bed3c4bc701dc070
SRR1039521 SRR1039521_2.fastq.gz 1290887405 435aa5e48ba77e4c42218930a0be0de1"

# Guard against a typo in the list: totals must match docs/data_inventory.md.
ALL_BYTES=$(awk '{s += $3} END {printf "%.0f", s}' <<< "$MANIFEST")
PAIR_BYTES=$(awk '$2 ~ /_[12]\.fastq\.gz$/ {s += $3} END {printf "%.0f", s}' <<< "$MANIFEST")
[ "$(wc -l <<< "$MANIFEST")" -eq 20 ] || { echo "manifest must list 20 files" >&2; exit 1; }
[ "$ALL_BYTES" = 25023315748 ]  || { echo "manifest total $ALL_BYTES != 25023315748 bytes" >&2; exit 1; }
[ "$PAIR_BYTES" = 21723731678 ] || { echo "manifest pairs $PAIR_BYTES != 21723731678 bytes" >&2; exit 1; }

# Files to fetch: pairs only, unless --with-unpaired.
if [ "$WITH_UNPAIRED" -eq 1 ]; then
  LIST=$MANIFEST
else
  LIST=$(awk '$2 ~ /_[12]\.fastq\.gz$/' <<< "$MANIFEST")
fi

# ENA path: vol1/fastq/<first 6 chars>/00<last digit>/<run>/<file> (for 10-character run IDs).
url_of() { local run=$1 file=$2; echo "$BASE/${run:0:6}/00${run: -1}/$run/$file"; }
gb()     { awk -v b="$1" 'BEGIN {printf "%.2f GB", b / 1e9}'; }

# Bytes still needed = files not yet complete in OUTDIR (a .part file still counts in full: safe side).
NEED=0; N_FILES=0; N_DONE=0; TOTAL=0
while read -r run file bytes md5; do
  N_FILES=$((N_FILES + 1)); TOTAL=$((TOTAL + bytes))
  if [ -f "$OUTDIR/$file" ]; then N_DONE=$((N_DONE + 1)); else NEED=$((NEED + bytes)); fi
done <<< "$LIST"

# Free space on the disk that holds OUTDIR (or its nearest existing parent).
d=$OUTDIR; while [ ! -d "$d" ]; do d=$(dirname "$d"); done
FREE=$(( $(df -Pk "$d" | awk 'NR == 2 {print $4}') * 1024 ))

echo "Dataset A (airway): $N_FILES files, $(gb "$TOTAL") ($TOTAL bytes) -> $OUTDIR"
[ "$WITH_UNPAIRED" -eq 1 ] && echo "Including the 4 unpaired <run>.fastq.gz files." \
                           || echo "Pairs only (_1/_2). Add --with-unpaired for the 4 unpaired files (+$(gb $((ALL_BYTES - PAIR_BYTES))))."
echo "Already present: $N_DONE files. Still to download: $(gb "$NEED"). Free on disk: $(gb "$FREE")."

if [ "$DRY_RUN" -eq 1 ]; then
  echo
  printf '%-13s %14s  %s\n' "run" "bytes" "url"
  while read -r run file bytes md5; do
    printf '%-13s %14s  %s\n' "$run" "$bytes" "$(url_of "$run" "$file")"
  done <<< "$LIST"
  echo
  echo "Dry run: nothing downloaded."
  [ "$FREE" -ge "$NEED" ] || echo "WARNING: not enough free disk for the download." >&2
  exit 0
fi

[ "$FREE" -ge "$NEED" ] || { echo "Not enough free disk: need $(gb "$NEED"), have $(gb "$FREE")." >&2; exit 1; }
for tool in wget md5sum; do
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

i=0
while read -r run file bytes md5; do
  i=$((i + 1))
  dest="$OUTDIR/$file"
  if [ -f "$dest" ]; then
    check "$dest" "$bytes" "$md5" \
      || { echo "Existing $dest is wrong. Move it away and run again." >&2; exit 1; }
    echo "[$i/$N_FILES] $file: already here, md5 OK"
    continue
  fi
  echo "[$i/$N_FILES] $file ($(gb "$bytes"))"
  wget -c -nv $RETRY -O "$dest.part" "$(url_of "$run" "$file")" < /dev/null
  check "$dest.part" "$bytes" "$md5" \
    || { echo "Download of $file is wrong. Delete $dest.part and run again." >&2; exit 1; }
  mv "$dest.part" "$dest"
  echo "[$i/$N_FILES] $file: md5 OK"
done <<< "$LIST"

# One md5 list for the folder, so anyone can re-check later with: (cd DIR && md5sum -c md5sums.txt)
awk '{print $4 "  " $2}' <<< "$LIST" > "$OUTDIR/md5sums.txt"
echo "Done: $N_FILES files in $OUTDIR, all md5s match ENA."
