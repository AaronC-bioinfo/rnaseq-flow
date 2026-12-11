#!/usr/bin/env python3
"""Make a transcript -> gene table (tx2gene) from a GENCODE transcripts FASTA.

GENCODE transcript headers have 9 fields separated by '|':

    >ENST00000357266.9|ENSG00000096060.17|OTTHUMG...|OTTHUMT...|FKBP5-201|FKBP5|3792|protein_coding|
     1 transcript_id   2 gene_id          3 Havana gene 4 Havana tx 5 tx name 6 gene name 7 length 8 biotype

Salmon indexed with --gencode cuts the name at the first '|', so quant.sf holds field 1
(with its version, e.g. ENST00000357266.9). The table keeps field 1 unchanged so its
transcript IDs match quant.sf exactly, and tximport can sum transcripts into genes.

Output: TSV with a header line and columns transcript_id, gene_id, gene_name,
one row per transcript, in FASTA order. Only the Python standard library is used.
"""

import argparse
import gzip
import sys

__version__ = "1.0.0"

MIN_FIELDS = 6  # transcript_id ... gene_name
MISSING = {"", "-"}


def open_text(path):
    """Open a FASTA file as text, gzip or plain (checked by the gzip magic bytes)."""
    with open(path, "rb") as handle:
        magic = handle.read(2)
    if magic == b"\x1f\x8b":
        return gzip.open(path, "rt")
    return open(path, "rt")


def parse_header(line, line_no):
    """Return (transcript_id, gene_id, gene_name) from one GENCODE header line."""
    name = line[1:].strip().split()[0] if line[1:].strip() else ""
    fields = name.split("|")
    if len(fields) < MIN_FIELDS or fields[0] in MISSING or fields[1] in MISSING:
        sys.exit(
            f"ERROR: line {line_no}: not a GENCODE header "
            f"(expected >transcript_id|gene_id|...|gene_name|...): {line.strip()[:120]}"
        )
    tx_id, gene_id, gene_name = fields[0], fields[1], fields[5]
    if gene_name in MISSING:
        gene_name = gene_id
    return tx_id, gene_id, gene_name


def make_tx2gene(fasta, out):
    """Read headers from fasta, write the table to out. Returns (n_transcripts, n_genes)."""
    seen = {}
    rows = []
    with open_text(fasta) as handle:
        for line_no, line in enumerate(handle, start=1):
            if not line.startswith(">"):
                continue
            tx_id, gene_id, gene_name = parse_header(line, line_no)
            if tx_id in seen:
                if seen[tx_id] != gene_id:
                    sys.exit(
                        f"ERROR: line {line_no}: transcript {tx_id} is listed for two genes "
                        f"({seen[tx_id]} and {gene_id})"
                    )
                continue  # same transcript twice, same gene: keep the first row
            seen[tx_id] = gene_id
            rows.append((tx_id, gene_id, gene_name))
    if not rows:
        sys.exit(f"ERROR: no FASTA headers found in {fasta}")
    with open(out, "wt") as handle:
        handle.write("transcript_id\tgene_id\tgene_name\n")
        for row in rows:
            handle.write("\t".join(row) + "\n")
    return len(rows), len(set(seen.values()))


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Make a transcript -> gene table (tx2gene.tsv) from a GENCODE transcripts FASTA."
    )
    parser.add_argument("fasta", help="GENCODE transcripts FASTA (.fa or .fa.gz)")
    parser.add_argument(
        "-o", "--output", default="tx2gene.tsv", help="output TSV (default: tx2gene.tsv)"
    )
    parser.add_argument("--version", action="version", version=f"%(prog)s {__version__}")
    args = parser.parse_args(argv)
    n_tx, n_genes = make_tx2gene(args.fasta, args.output)
    print(f"{n_tx} transcripts, {n_genes} genes -> {args.output}", file=sys.stderr)


if __name__ == "__main__":
    main()
