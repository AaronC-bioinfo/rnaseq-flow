# rnaseq-flow

[![CI](https://github.com/AaronC-bioinfo/rnaseq-flow/actions/workflows/ci.yml/badge.svg)](https://github.com/AaronC-bioinfo/rnaseq-flow/actions/workflows/ci.yml)

A small, containerized, tested Nextflow DSL2 pipeline for bulk RNA-seq:
FastQC → fastp → Salmon → tximeta → DESeq2 → fgsea.

**Why it exists next to nf-core/rnaseq:** it is not a replacement. It is a pipeline I wrote
and can explain line by line, with known-answer biology checked in CI
(for example, FKBP5 must go up with dexamethasone in the airway test data).

**Status:** work in progress. M1 (skeleton, test data, CI) is done; next is M2 (QC + quantification: FastQC, fastp, Salmon, MultiQC).

## License
MIT — see [LICENSE](LICENSE).
