#!/usr/bin/env python3
"""Join FASTA files (gzip or plain) into one gzip FASTA, and check that no name is used twice.

Used by PREPARE_REFERENCE to add extra sequences (for example the SARS-CoV-2 genome) to the
host transcripts before the Salmon index is built. Order is kept: file 1 first, then file 2.

A sequence name is the header up to the first space, cut at the first '|' (what Salmon keeps
with --gencode). Two sequences with the same name would be merged in quant.sf, so that stops
the run with exit code 1.

The output is gzip with no file name and time 0 in its header, so the same input always gives
the same md5. One line per input goes to stdout: file, sequences. Standard library only.
"""

import argparse
import gzip
import sys

__version__ = "1.0.0"


def open_bytes(path):
    """Open a FASTA file as bytes, gzip or plain (checked by the gzip magic bytes)."""
    with open(path, "rb") as handle:
        magic = handle.read(2)
    return gzip.open(path, "rb") if magic == b"\x1f\x8b" else open(path, "rb")


def seq_name(header):
    """b'>ENST1.1|ENSG1.1|... text' -> 'ENST1.1'; b'>NC_045512.2 Severe ...' -> 'NC_045512.2'."""
    fields = header[1:].split()
    return fields[0].split(b"|")[0].decode() if fields else ""


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("fasta", nargs="+", help="FASTA files to join, in this order (gzip or plain)")
    parser.add_argument("--output", required=True, help="output FASTA, gzip (e.g. transcripts_plus_viral.fa.gz)")
    parser.add_argument("--version", action="version", version=f"%(prog)s {__version__}")
    args = parser.parse_args(argv)

    seen = {}
    with open(args.output, "wb") as raw, gzip.GzipFile(filename="", mode="wb", fileobj=raw, mtime=0) as out:
        for path in args.fasta:
            n = 0
            with open_bytes(path) as handle:
                for line in handle:
                    if line.startswith(b">"):
                        name = seq_name(line)
                        if not name:
                            sys.exit(f"ERROR: {path}: empty sequence name in header {line.strip()!r}")
                        if name in seen:
                            sys.exit(f"ERROR: sequence name {name} is in {seen[name]} and in {path}")
                        seen[name] = path
                        n += 1
                    out.write(line if line.endswith(b"\n") else line + b"\n")
            if n == 0:
                sys.exit(f"ERROR: {path}: no FASTA records")
            print(f"{path}\t{n}")
    print(f"{args.output}\t{len(seen)}")


if __name__ == "__main__":
    main()
