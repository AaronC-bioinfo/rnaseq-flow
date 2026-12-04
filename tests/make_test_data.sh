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
#    chr22 genome as decoy. Original GENCODE headers kept, so --gencode is tested too.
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
seqkit seq -u data/ref/chr22.fa.gz -o "$M/chr22_decoy.fa.gz"              # UCSC soft-masks repeats
cat "$M/transcripts.fa.gz" "$M/chr22_decoy.fa.gz" > "$M/gentrome.fa.gz"   # decoy must come last
echo chr22 > "$M/decoys.txt"
salmon index -t "$M/gentrome.fa.gz" -d "$M/decoys.txt" --gencode -k 31 -p "$THREADS" -i "$M/salmon_index"
# 4) Keep mapped pairs, subsample to 50k pairs (seed 42)                     -- next

echo "Test data ready."
