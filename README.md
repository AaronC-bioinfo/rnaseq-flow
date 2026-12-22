# rnaseq-flow

[![CI](https://github.com/AaronC-bioinfo/rnaseq-flow/actions/workflows/ci.yml/badge.svg)](https://github.com/AaronC-bioinfo/rnaseq-flow/actions/workflows/ci.yml)

A small, containerized, tested Nextflow DSL2 pipeline for bulk RNA-seq:
FastQC → fastp → Salmon → tximport → DESeq2 → fgsea → one HTML report.

**Why it exists next to nf-core/rnaseq:** it is not a replacement. It is a pipeline I wrote
and can explain line by line, with known-answer biology checked in CI:
on the airway test data (4 samples, dexamethasone vs untreated) the pipeline test fails
unless FKBP5, a classic glucocorticoid target, goes up with dex. Today it is the top gene
(log2 fold change 3.22, padj 7.8e-13).

**Tested on:** every push runs `nextflow lint` and all nf-tests (modules, subworkflows, full pipeline) in Docker
on two Nextflow versions: 26.04.0 (the oldest the pipeline allows) and 26.10.7.

**Status:** work in progress. M2 done (QC + quantification: FastQC, fastp, Salmon, MultiQC).
M3 done (gene level, differential expression, pathways: tximport, DESeq2 with apeglm, fgsea on the MSigDB Hallmark sets, HTML report),
tested end to end on the test profile. M4 done (full airway run on the laptop, checked against the airway package and nf-core/rnaseq:
[validation](docs/validation.md)). M5 done (same pipeline on Google Cloud Batch with a decoy-aware index, $0.58 for 8 samples:
[cost and runtime](docs/cost_and_runtime.md)). M6 next (release v1.0.0).

**Docs:** [output files](docs/output.md) · [containers](docs/containers.md)

## License
MIT — see [LICENSE](LICENSE).
