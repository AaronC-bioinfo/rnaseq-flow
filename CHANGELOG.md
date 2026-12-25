# Changelog

All notable changes to rnaseq-flow are written down here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- The Zenodo DOI for all versions, 10.5281/zenodo.25637642, in the README, `CITATION.cff` and `nextflow.config`.

## [1.0.0] - 2026-12-25

### Added
- Pipeline: FastQC (raw and trimmed reads) → fastp → Salmon (index + quant) → MultiQC → tximport → DESeq2 (with apeglm shrinkage) → fgsea (MSigDB Hallmark) → one HTML report.
- Samplesheet check with nf-schema 3.1.0: missing files, duplicate sample IDs and a single condition stop the run before any process starts.
- Parameter check at start (`nextflow_schema.json`).
- `PREPARE_REFERENCE` subworkflow: builds a decoy-aware Salmon index (transcripts + genome as decoys) and a reference manifest; `--salmon_index` reuses a prebuilt index.
- Soft QC gates: a warning per sample when fastp keeps too few reads or Salmon maps too few.
- Every process runs in a container pinned by `@sha256:` digest (BioContainers, Seqera Containers, rocker); see `docs/containers.md`.
- Hallmark gene sets stored in the repo (`assets/`), so no download at run time.
- `pipeline_info/` on every run: execution report, timeline, trace, DAG, `software_versions.yml`, `params.json`.
- Profiles: `docker`, `singularity`, `test`, `test_full` (Dataset A, laptop), `gcp_batch` (Google Cloud Batch, spot VMs, cost labels), `slurm`.
- Data lineage (`lineage.enabled`) turned on in the `test_full` showcase profile.
- Small test data in `tests/data/` (4 airway samples, mini decoy-aware reference), rebuilt by `tests/make_test_data.sh`.
- nf-tests with snapshots for every module, the `PREPARE_REFERENCE` and `QUANT_AND_DE` subworkflows and the whole pipeline (including the samplesheet checks); the pipeline test fails unless FKBP5 goes up with dexamethasone.
- GitHub Actions CI: `nextflow lint` and all nf-tests in Docker on Nextflow 26.04.0 and 26.10.7.
- Dataset A (airway, 8 samples) scripts: `scripts/fetch_dataset_a.sh`, `scripts/prepare_reference_laptop.sh`.
- Validation against the Bioconductor `airway` package and against nf-core/rnaseq 3.28.0 (`docs/validation.md`).
- Dataset A run on Google Cloud Batch with a decoy-aware index; time and cost write-up (`docs/cost_and_runtime.md`).
- Docs: `docs/output.md`, `docs/containers.md`, `docs/data_inventory.md`, `docs/validation.md`, `docs/cost_and_runtime.md`.
- `CHANGELOG.md`, `CITATIONS.md`, `.pre-commit-config.yaml`, and a headline figure in `results_showcase/`.
- The full Dataset A report on GitHub Pages: https://aaronc-bioinfo.github.io/rnaseq-flow/ (made with 0.1.0dev).
- `CITATION.cff`: how to cite the pipeline.

### Changed
- `SALMON_INDEX` on Google Batch gets an attached 200 GB pd-standard disk for its scratch folder.
- Google Batch runs at most 8 jobs at a time (`queueSize = 8`).
- Raw FastQC reports are named by sample: `fastqc/raw/<sample>_{1,2}_fastqc.*` (they were named after the FASTQ file). Trimmed names are unchanged.
- Samplesheet: `sample` may contain only letters, digits, `.`, `_` and `-`; `condition` and `donor` only letters, digits, `_` and `.`.
- `--alpha` must be below 1 (it could be 1, which `deseq2_de.R` refused only after quantification).
- `--contrasts` and `--design` are checked against the samplesheet before any process runs, with the same messages as `deseq2_de.R`.
- The `strandedness` column now sets Salmon's `--libType` (`auto` → `A`, `forward` → `ISF`, `reverse` → `ISR`, `unstranded` → `IU`); `auto` runs the same command as before, but `-resume` of an older run runs `SALMON_QUANT` again once (Nextflow hashes the process code).
- README: the resource caps (4 CPUs, 6 GB per step outside `test`) and how to lower them with `-c`.
- The HTML report no longer uses MathJax, so a new report loads nothing from the web.

### Fixed
- `nextflow run AaronC-bioinfo/rnaseq-flow -profile test,docker` now works from any folder: the test profile reads a samplesheet whose FASTQs are GitHub URLs pinned to one commit, and CI runs it from an empty folder (FIX-02).
- `CAT_FASTA` stages each input in its own folder, so two inputs with the same file name no longer stop Nextflow 26.04.0 (FIX-01).
- `SALMON_INDEX` on Google Batch no longer binds `/tmp` twice ("Duplicate mount point" in Docker).
- Two samples whose FASTQs have the same file name in different folders no longer overwrite each other's FastQC reports, and MultiQC keeps both.
- A `condition` or `donor` level with a dash (`dex-high`) no longer fails in `DESEQ2_DE` ("coefficient … not found"): the schema stops it, and `deseq2_de.R` uses the coefficient name DESeq2 makes.
- Contrast values `yes` / `no` (and numbers such as `1.10`) are read as the text in the file, not as `TRUE` / `FALSE` or `1.1`.
- `--salmon_index` pointing at a folder without `info.json` stops with a clear message instead of a Java error.
- The `strandedness` column was checked but never used: every sample ran with `--libType A`.
- The report lists `--report_genes` names that are not in the results (they were skipped without a word).
- CITATIONS.md: the Bioconda paper's authors as Crossref lists them.
