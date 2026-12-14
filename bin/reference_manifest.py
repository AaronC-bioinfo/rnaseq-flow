#!/usr/bin/env python3
"""Write reference_manifest.json: where a Salmon index came from and how it was built.

For every reference file: its role, file name, source (URL or path as given to the pipeline),
size in bytes, md5 and number of FASTA records. For the index: the Salmon version, k-mer size,
number of references and decoys and Salmon's sequence/name hashes (from info.json), and the
build command (a text file SALMON_INDEX writes; unknown for a prebuilt index).

    reference_manifest.py --index salmon --output reference_manifest.json \\
        --build-command salmon_index_command.txt \\
        --file 'transcripts=transcripts.fa.gz=https://.../transcripts.fa.gz' \\
        --file 'genome=genome.fa.gz=gs://bucket/genome.fa.gz' \\
        --index-source 'built by PREPARE_REFERENCE' --pipeline 'rnaseq-flow 0.1.0dev'

--file is ROLE=STAGED_FILE=SOURCE (split at the first two '=', so a URL may contain '=').
Keys are written sorted, so the same inputs give the same file apart from "created".
Standard library only.
"""

import argparse
import datetime
import gzip
import hashlib
import json
import os
import sys

__version__ = "1.0.0"


def md5_and_records(path):
    """md5 of the file bytes, and the number of '>' header lines in the (unzipped) text."""
    md5 = hashlib.md5()
    with open(path, "rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            md5.update(block)
    with open(path, "rb") as handle:
        gz = handle.read(2) == b"\x1f\x8b"
    records = 0
    with (gzip.open(path, "rb") if gz else open(path, "rb")) as handle:
        for line in handle:
            if line.startswith(b">"):
                records += 1
    return md5.hexdigest(), records


def read_json(path):
    if not os.path.exists(path):
        return {}
    with open(path) as handle:
        return json.load(handle)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--index", required=True, help="Salmon index folder (has info.json)")
    parser.add_argument("--index-source", default="", help="where the index came from (path, or 'built by ...')")
    parser.add_argument("--build-command", default="", help="text file with the salmon index command (not known for a prebuilt index)")
    parser.add_argument("--file", action="append", default=[], metavar="ROLE=FILE=SOURCE")
    parser.add_argument("--pipeline", default="", help="pipeline name and version")
    parser.add_argument("--output", required=True)
    parser.add_argument("--version", action="version", version=f"%(prog)s {__version__}")
    args = parser.parse_args(argv)

    info = read_json(os.path.join(args.index, "info.json"))
    if not info:
        sys.exit(f"ERROR: {args.index}/info.json not found: is this a Salmon index?")
    cmd = None
    if args.build_command:
        with open(args.build_command) as handle:
            cmd = handle.read().strip() or None

    files = []
    for item in args.file:
        parts = item.split("=", 2)
        if len(parts) != 3 or not parts[0] or not parts[1]:
            sys.exit(f"ERROR: --file must be ROLE=FILE=SOURCE, got {item!r}")
        role, staged, source = parts
        md5, records = md5_and_records(staged)
        files.append({
            "role": role,
            "file": os.path.basename(staged),
            "source": source,
            "bytes": os.path.getsize(staged),
            "md5": md5,
            "records": records,
        })

    num_decoys = int(info.get("num_decoys", 0))
    manifest = {
        "name": "rnaseq-flow Salmon reference",
        "pipeline": args.pipeline,
        "created": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "decoys": num_decoys > 0,
        "index_type": "decoy-aware (genome decoys)" if num_decoys > 0 else "transcriptome only (no decoys)",
        "files": files,
        "salmon_index": {
            "source": args.index_source,
            "salmon_version": info.get("salmon_version"),
            "k": info.get("k"),
            "num_refs": info.get("num_refs"),
            "num_decoys": num_decoys,
            # Salmon's own hashes of the indexed sequences and names: two indexes with the
            # same hashes hold the same references, whatever their file names.
            "seq_hash": info.get("seq_hash"),
            "name_hash": info.get("name_hash"),
            "decoy_seq_hash": info.get("decoy_seq_hash"),
            "build_command": cmd,
        },
    }
    with open(args.output, "w") as out:
        json.dump(manifest, out, indent=2, sort_keys=True)
        out.write("\n")


if __name__ == "__main__":
    main()
