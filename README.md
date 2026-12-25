# rnaseq-flow

A small, containerized, tested Nextflow DSL2 pipeline for bulk RNA-seq, from FASTQ files to differential expression, pathways and one HTML report.

[![CI](https://github.com/AaronC-bioinfo/rnaseq-flow/actions/workflows/ci.yml/badge.svg)](https://github.com/AaronC-bioinfo/rnaseq-flow/actions/workflows/ci.yml)
[![Nextflow](https://img.shields.io/badge/nextflow-%E2%89%A526.04.0-23aa62.svg)](https://www.nextflow.io/)
[![nf-test](https://img.shields.io/badge/tested_with-nf--test-337ab7.svg)](https://www.nf-test.com/)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.25637642.svg)](https://doi.org/10.5281/zenodo.25637642)

An independent portfolio project on public data. It is not an nf-core pipeline, and it is not used in production or for clinical work.
Every push runs `nextflow lint` and all nf-tests (modules, subworkflows, full pipeline) in Docker on Nextflow 26.04.0 and 26.10.7.

![Volcano plot of Dataset A, dexamethasone vs untreated, with 7 known glucocorticoid genes labelled](results_showcase/volcano_dataset_a.png)

**Finding:** in airway smooth muscle cells (8 samples, 4 donors), dexamethasone changes 3,759 genes (padj < 0.05; 2,057 up, 1,702 down),
and all 7 known glucocorticoid response genes go up; ZBTB16 has the smallest adjusted p-value (log2 fold change 6.08, padj 4.5e-155).
*Figure: laptop run of Dataset A on 2026-12-12 (`-profile test_full,docker`, Salmon index of transcripts only, **no decoys**).
Made by [`analysis/showcase/volcano_dataset_a.R`](analysis/showcase/volcano_dataset_a.R); top genes in
[`results_showcase/top_genes_dataset_a.tsv`](results_showcase/top_genes_dataset_a.tsv).*

[Full Dataset A report](https://aaronc-bioinfo.github.io/rnaseq-flow/) (made with 0.1.0dev, before v1.0.0).

## Why it exists next to nf-core/rnaseq

It is not a replacement. It is a pipeline I wrote
and can explain line by line, with known-answer biology checked in CI:
on the airway test data (4 samples, dexamethasone vs untreated) the pipeline test fails
unless FKBP5, a classic glucocorticoid target, goes up with dex. Today it is the top gene
(log2 fold change 3.22, padj 7.8e-13).

## Quick start

You need: [Nextflow](https://www.nextflow.io/docs/latest/install.html) 26.04.0 or newer and [Docker](https://docs.docker.com/get-docker/).

```bash
nextflow run AaronC-bioinfo/rnaseq-flow -profile test,docker
```

- Nextflow fetches the pipeline from GitHub, and the test reads (4 airway samples, subsampled)
  are downloaded from this repo on GitHub. Everything goes to `results/` in the folder you run it from.
  From an empty folder on the development laptop it ran 24 tasks in 1m 36s (2026-12-22).
- Open `results/report/report.html` to see the whole run on one page.

To read or change the code, clone it and run it from the clone (this also needs [Git](https://git-scm.com/)):

```bash
git clone https://github.com/AaronC-bioinfo/rnaseq-flow.git
cd rnaseq-flow
nextflow run . -profile test,docker
```

## Pipeline

```mermaid
flowchart TD
    SS[samplesheet.csv] --> IC[INPUT_CHECK<br/>nf-schema]
    IC --> FQR[FASTQC_RAW]
    IC --> FP[FASTP<br/>trimming]
    FP --> FQT[FASTQC_TRIMMED]
    REF[transcripts FASTA<br/>+ optional genome as decoys] --> SI[SALMON_INDEX]
    PRE[--salmon_index<br/>prebuilt index] -.-> SQ
    SI --> RM[REFERENCE_MANIFEST]
    SI --> SQ[SALMON_QUANT]
    FP --> SQ
    FQR --> MQ[MULTIQC]
    FP --> MQ
    FQT --> MQ
    SQ --> MQ
    REF --> TG[TX2GENE]
    SQ --> TX[TXIMPORT<br/>gene counts]
    TG --> TX
    TX --> DE[DESEQ2_DE<br/>+ apeglm]
    DE --> GS[FGSEA<br/>Hallmark sets]
    DE --> RP[REPORT<br/>report.html]
    GS --> RP
    FP --> RP
    SQ --> RP
```

Every step runs in its own container, pinned by `@sha256:` digest ([docs/containers.md](docs/containers.md)).

## Usage

```bash
nextflow run . -profile docker \
    --input samplesheet.csv \
    --transcript_fasta gencode.v50.transcripts.fa.gz \
    --genome_fasta GRCh38.primary_assembly.genome.fa.gz \
    --contrasts contrasts.yml --design '~ donor + condition' \
    --outdir results
```

**Samplesheet** (CSV, one row per sample, paired-end reads only; checked against [`assets/schema_input.json`](assets/schema_input.json)):

| Column | What it holds |
|---|---|
| `sample` | sample name: letters, digits, `.`, `_` and `-` only |
| `fastq_1`, `fastq_2` | read 1 and read 2 FASTQ, ending in `.fastq.gz` or `.fq.gz` |
| `strandedness` | `auto` (Salmon detects it), `forward`, `reverse` or `unstranded`; sets Salmon's `--libType` (`A`, `ISF`, `ISR`, `IU`) |
| `condition` | the group to compare (at least 2 levels); letters, digits, `_` and `.` only |
| `donor` | donor or batch, for paired designs; letters, digits, `_` and `.` only |

Example: [`assets/samplesheet_test.csv`](assets/samplesheet_test.csv).
The design and the contrasts are checked against the samplesheet before any step runs.

**Resources.** Outside the `test` profile a step can ask for up to **4 CPUs and 6 GB of memory**
(the caps in [`conf/base.config`](conf/base.config); `test_full` allows 8 CPUs). Nextflow lowers bigger requests to these caps.
On a smaller machine, lower the caps with your own config file and pass it with `-c`:

```groovy
// small.config
process.resourceLimits = [cpus: 2, memory: 4.GB, time: 24.h]
```

```bash
nextflow run . -profile docker -c small.config --input samplesheet.csv ...
```

**Key parameters** (all of them, with checks: [`nextflow_schema.json`](nextflow_schema.json)):

| Parameter | Default | What it does |
|---|---|---|
| `--input` | — | the samplesheet |
| `--outdir` | `results` | where results go |
| `--transcript_fasta` | — | transcripts FASTA (GENCODE) |
| `--genome_fasta` | none | genome FASTA, used as Salmon decoys; leave out for a transcripts-only index |
| `--salmon_index` | none | a prebuilt Salmon index folder: skips the index build |
| `--contrasts` | none | YAML of comparisons ([example](assets/contrasts_test.yml)); without it the run stops after gene counts |
| `--design` | `~ condition` | DESeq2 design formula over samplesheet columns |
| `--alpha` | `0.05` | FDR level |
| `--gene_sets` | Hallmark v2026.2 in `assets/` | GMT file for fgsea |
| `--min_pass_reads`, `--min_mapping_rate` | `0.70`, `0.50` | soft QC gates: a warning per sample, not a failure |
| `--report_genes` | none | genes to label on the report's volcano plot |

**Profiles** (combine with a comma; put the executor profile last):

| Profile | What it is | Run for real? |
|---|---|---|
| `docker` | each step in its Docker container | yes |
| `test` | small test data in the repo | yes, in CI on every push |
| `test_full` | Dataset A (8 airway samples) on a laptop; turns on Nextflow data lineage | yes (the lineage setting came later, so the past runs have no lineage records) |
| `gcp_batch` | Google Cloud Batch, spot VMs | yes: Dataset A once, plus small smoke tests |
| `singularity` | each step in a Singularity / Apptainer container | **never run** |
| `slurm` | a Slurm cluster (use with `singularity`) | **never run** |

## Outputs

QC reports, Salmon quantification, gene counts, DESeq2 tables, fgsea tables, one HTML report and `pipeline_info/`
(execution report, timeline, trace, software versions, parameters). Every file is described in [docs/output.md](docs/output.md).

## Validation

Dataset A = the airway study (Himes et al. 2014, GSE52778): 8 samples, 4 donors, dexamethasone vs untreated.
Pass marks were written down before each comparison was run. Details: [docs/validation.md](docs/validation.md).

**1. Against the Bioconductor `airway` package (independent method).** Different aligner (STAR vs Salmon), counting,
genome build and annotation; the same reads and the same DESeq2 model.

| Check | Result | Pass mark |
|---|---|---|
| Spearman ρ of log2 fold change (13,897 genes) | **0.927** | > 0.9: pass |
| Known glucocorticoid genes significant and up in both | **7/7** | 7/7: pass |
| Jaccard of significant gene sets (padj < 0.05) | **0.737** | none set |
| Significant in both that go the same way | 3,139 of 3,140 | — |

Weak spots: the Jaccard is only 0.737 (3,548 significant here, 3,853 in airway, 3,140 in both), and
ZBTB16's fold change is 6.08 here vs 7.35 in airway, probably because it has very few counts in untreated cells (not proven).

**2. Against nf-core/rnaseq 3.28.0 (wiring check, Salmon vs Salmon).** nf-core's Salmon output went through
this pipeline's own tximport and DESeq2 steps, so this checks the steps up to Salmon, not the biology.

| Check | Result | Pass mark |
|---|---|---|
| Spearman ρ of log2 fold change (17,038 genes) | **0.9804** | > 0.98: pass, only just |
| Known glucocorticoid genes significant and up in both | **7/7** | 7/7: pass |
| Jaccard of significant gene sets | **0.878** | ≥ 0.85: pass |
| Significant in both that go the same way | 3,428 of 3,428 | — |

Weak spots: ρ passes by a hair and Pearson r is lower (0.961). A few low-count genes move a lot between the runs;
Salmon version (2.12.0 vs 2.11.0), bias correction and trimming differ and were not tested one by one.

## Runtime and cost

Dataset A (8 samples, 21.72 GB of FASTQ), one run each. Details: [docs/cost_and_runtime.md](docs/cost_and_runtime.md).

| | Laptop (`test_full,docker`) | Google Cloud Batch (`test_full,gcp_batch`) | Slurm |
|---|---|---|---|
| Salmon index | transcripts only (no decoys) | transcripts + genome decoys | — |
| Tasks | 39 | 40 | — |
| Wall time | 1h 2m 37s | 2h 24m 55s | not run |
| CPU hours used | 4.4 | 13.2 | — |
| Cost | no cloud bill | $0.58 (about $0.07 per sample), spot VMs, before credits | — |

- Not a pure speed test: the two runs used different indexes.
- Batch was slower for two reasons: tasks waited for machines (a project limit of 16 vCPUs refused 112 VM requests), and the tasks themselves ran 3.2x longer in total, partly because of the larger decoy index.
- The decoy index changed little: 3,525 genes significant in both runs (Jaccard 0.885), 7/7 known genes up in both.

## Limitations and next steps

- **Paired-end reads only.**
- **One dataset so far** (airway), one run per setup; no repeats.
- **No decoys on the laptop:** a decoy-aware human index needed 17 GiB of memory on Batch, more than the ~7.5 GB the laptop gives WSL.
- **Slurm and Singularity profiles exist but were never run.**
- The gene sets are human (MSigDB Hallmark, gene symbols).
- Next: a second dataset (v1.1.0).

## Citations and licence

- To cite the pipeline: [10.5281/zenodo.25637642](https://doi.org/10.5281/zenodo.25637642) (all versions), or [10.5281/zenodo.25637643](https://doi.org/10.5281/zenodo.25637643) for v1.0.0.
- Tools, data and gene sets to cite: [CITATIONS.md](CITATIONS.md). Changes: [CHANGELOG.md](CHANGELOG.md).
- MSigDB Hallmark gene sets: CC BY 4.0 ([terms](https://www.gsea-msigdb.org/gsea/msigdb_license_terms.jsp)).
- Code: MIT, see [LICENSE](LICENSE).
