#!/usr/bin/env bash
# Rebuild the tiny test data for rnaseq-flow (blueprint §11).
# Run from the repo root:  bash tests/make_test_data.sh
# Tools (conda env "rnaseq-testdata"):
#   mamba create -n rnaseq-testdata -c conda-forge -c bioconda \
#     salmon=2.12.0 seqkit=2.14.0 seqtk=1.5 sra-tools=3.4.1 pigz
# Large intermediate files go to data/ (ignored by Git). Only tests/data/ is committed.
set -euo pipefail

RUNS="SRR1039508 SRR1039509 SRR1039512 SRR1039513"     # airway: 2 donors x untreated/dex
THREADS=8
RETRY="--retry-connrefused --tries=20 --waitretry=10"   # EBI refuses connections at random
GENCODE=https://ftp.ebi.ac.uk/pub/databases/gencode/Gencode_human/release_50

mkdir -p data/sra data/raw data/tmp data/ref

# 1) Reads: NCBI SRA copy on S3 (EBI ran at ~21 KB/s from the build machine).
#    Skipped for runs that are already unpacked.
for r in $RUNS; do
  if [ ! -f "data/raw/${r}_1.fastq.gz" ]; then
    wget -c -nv $RETRY -O "data/sra/${r}.sra" "https://sra-pub-run-odp.s3.amazonaws.com/sra/${r}/${r}"
    vdb-validate "data/sra/${r}.sra"
    fasterq-dump --split-3 --threads "$THREADS" --temp data/tmp --outdir data/raw "data/sra/${r}.sra"
    rm -f "data/raw/${r}.fastq"                         # reads without a mate: not used
    pigz -p "$THREADS" "data/raw/${r}_1.fastq" "data/raw/${r}_2.fastq"
  fi
done

# 2) Reference: GENCODE 50 transcripts + GTF from EBI; chr22 genome from UCSC hg38
#    (same GRCh38 sequence and the same "chr22" name; UCSC is much faster from here).
wget -c -nv $RETRY -P data/ref "$GENCODE/MD5SUMS" \
  "$GENCODE/gencode.v50.transcripts.fa.gz" "$GENCODE/gencode.v50.annotation.gtf.gz"
(cd data/ref && md5sum -c --ignore-missing MD5SUMS)
wget -c -nv $RETRY -P data/ref https://hgdownload.soe.ucsc.edu/goldenPath/hg38/chromosomes/chr22.fa.gz
len=$(seqkit fx2tab -n -l data/ref/chr22.fa.gz | awk '{print $2}')
[ "$len" -eq 50818468 ] || { echo "chr22 is $len bp, expected 50818468 (GRCh38)" >&2; exit 1; }

# 3) Mini reference: chr22 transcripts + transcripts of 6 dex marker genes (none on chr22),
#    a 5 Mb slice of chr22 as decoy. Original GENCODE headers kept, so --gencode is tested too.
#    GENCODE 50 gives 15,195 transcripts; Salmon drops exact-duplicate sequences.
M=data/ref/mini
mkdir -p "$M"
zcat data/ref/gencode.v50.annotation.gtf.gz \
  | awk -F'\t' -v m='^(FKBP5|TSC22D3|DUSP1|KLF15|PER1|CRISPLD2)$' '
      $3 == "transcript" {
        match($9, /transcript_id "[^"]+"/); tid   = substr($9, RSTART+15, RLENGTH-16)
        match($9, /gene_name "[^"]+"/);     gname = substr($9, RSTART+11, RLENGTH-12)
        if ($1 == "chr22" || gname ~ m) print tid "\t" gname "\t" $1
      }' > "$M/selected.tsv"
cut -f1 "$M/selected.tsv" > "$M/tx_ids.txt"
seqkit grep --id-regexp '^([^|]+)\|' -f "$M/tx_ids.txt" \
  data/ref/gencode.v50.transcripts.fa.gz -o "$M/transcripts.fa.gz"
n_ids=$(wc -l < "$M/tx_ids.txt")
n_seq=$(seqkit stats -T "$M/transcripts.fa.gz" | awk 'NR==2 {print $4}')
[ "$n_ids" -eq "$n_seq" ] || { echo "asked for $n_ids transcripts, got $n_seq" >&2; exit 1; }
# Decoy = chr22:30,000,001-35,000,000: 0% N, gene-rich, away from the centromere and the 22q11
# repeats. Whole chr22 was 11.8 MB zipped; this slice is ~1.6 MB, so all test data stays under ~30 MB.
DECOY=chr22_30000001_35000000
seqkit subseq -r 30000001:35000000 data/ref/chr22.fa.gz | seqkit seq -u \
  | seqkit replace -p '.*' -r "$DECOY" -o "$M/decoy.fa.gz"             # UCSC soft-masks repeats
cat "$M/transcripts.fa.gz" "$M/decoy.fa.gz" > "$M/gentrome.fa.gz"      # decoy must come last
echo "$DECOY" > "$M/decoys.txt"
salmon index -t "$M/gentrome.fa.gz" -d "$M/decoys.txt" --gencode -k 31 -p "$THREADS" -i "$M/salmon_index"
# 4) Test reads: quantify each full run against the mini index, keep only the pairs that
#    mapped, then take 50,000 pairs at random with seed 42. Salmon 2.12 lists only fully
#    unmapped pairs (code "u"); half-mapped pairs count as mapped and are kept on purpose.
#    Both mate files keep the same names in the same order, so one seed keeps pairs together.
#    Headers are cut to the read ID (@SRR….N) and the + line is left bare: ~20% smaller zipped.
#    Skipped for runs whose test reads already exist. Big intermediates are deleted per run.
N_PAIRS=50000
T=data/work/test_reads
mkdir -p "$T"
for r in $RUNS; do
  [ -f "$T/${r}_2.fastq.gz" ] && continue
  Q=data/work/quant_full/$r
  W=data/work/filter/$r
  rm -rf "$Q"; mkdir -p "$W"
  salmon quant -i "$M/salmon_index" -l A \
    -1 "data/raw/${r}_1.fastq.gz" -2 "data/raw/${r}_2.fastq.gz" \
    -p "$THREADS" --writeUnmappedNames -o "$Q"
  zcat "data/raw/${r}_1.fastq.gz" | awk 'NR % 4 == 1 {print substr($1, 2)}' | LC_ALL=C sort > "$W/all_names.txt"
  cut -d' ' -f1 "$Q/aux_info/unmapped_names.txt" | LC_ALL=C sort > "$W/unmapped_names.txt"
  LC_ALL=C comm -23 "$W/all_names.txt" "$W/unmapped_names.txt" > "$W/mapped_names.txt"
  n_all=$(wc -l < "$W/all_names.txt"); n_un=$(wc -l < "$W/unmapped_names.txt"); n_map=$(wc -l < "$W/mapped_names.txt")
  [ $((n_un + n_map)) -eq "$n_all" ] || { echo "$r: $n_un unmapped + $n_map mapped != $n_all reads" >&2; exit 1; }
  for m in 1 2; do
    seqkit grep -f "$W/mapped_names.txt" "data/raw/${r}_${m}.fastq.gz" \
      | seqtk sample -s42 - "$N_PAIRS" \
      | awk 'NR % 4 == 1 {print $1; next} NR % 4 == 3 {print "+"; next} {print}' \
      | gzip -n > "$T/${r}_${m}.fastq.gz"
  done
  cmp <(seqkit seq -n -i "$T/${r}_1.fastq.gz") <(seqkit seq -n -i "$T/${r}_2.fastq.gz") \
    || { echo "$r: mate files out of sync" >&2; exit 1; }
  n=$(seqkit stats -T "$T/${r}_1.fastq.gz" | awk 'NR==2 {print $4}')
  [ "$n" -eq "$N_PAIRS" ] || { echo "$r: got $n pairs, expected $N_PAIRS" >&2; exit 1; }
  rm -rf "$W" "$Q/aux_info/unmapped_names.txt"
done
seqkit stats "$T"/*.fastq.gz

# 5) Copy the finished test set into tests/data/ (the only test data committed to Git).
#    Reads are renamed _1/_2 -> _R1/_R2 to match the samplesheets in assets/ and tests/samplesheets/.
mkdir -p tests/data/ref
for f in "$T"/*_1.fastq.gz; do
  r=$(basename "$f" _1.fastq.gz)
  cp "$f" "tests/data/${r}_R1.fastq.gz"
  cp "$T/${r}_2.fastq.gz" "tests/data/${r}_R2.fastq.gz"
done
cp "$M/transcripts.fa.gz" "$M/decoy.fa.gz" tests/data/ref/
du -sh tests/data

echo "Test data ready."
