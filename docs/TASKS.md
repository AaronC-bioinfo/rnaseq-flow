# rnaseq-flow — task list

The build agent works through this file from top to bottom, one task per run.
Rules: [docs/AGENT_RULES.md](AGENT_RULES.md). Plan: the P1 blueprint (local only).

**Status marks**
- `- [ ]` not done · `- [x]` done (add the short hash of the commit before it) · `- [!]` BLOCKED (reason on the same line)
- `(needs Aaron)` in a title = the agent must not try it. It marks it `[!]` right away and stops.
- Fix tasks for a red CI go at the very top, as `FIX-01`, `FIX-02`, …

**Done before this file existed:** M0 (environment), M1 (skeleton, test data, CI), and in M2:
the FASTQC module, docker profile, FASTQC nf-test, and CI running every nf-test in Docker (up to 4906da0).

---

- [x] **FIX-02** — Remote run fails: `nextflow run AaronC-bioinfo/rnaseq-flow -profile test,docker` from an empty folder stops at the samplesheet check (found 2026-12-22 on dd70bdc) (after 29b1ad7)
  - Goal: `assets/samplesheet_test.csv` has repo-relative FASTQ paths (`tests/data/...`); nf-schema checks them against the launch folder, so the test profile only works when run from the repo root. Make the test profile work from any folder (for example a test samplesheet with FASTQ URLs pinned to a commit, as nf-core does) without breaking the local nf-tests, then change the README Quick start back to the remote command.
  - Files: `assets/samplesheet_test.csv` and/or `conf/test.config`, `tests/` (+ snapshots if they change), `README.md`
  - Done when: `nextflow lint . && nf-test test tests --profile docker`, and after the push, `nextflow run AaronC-bioinfo/rnaseq-flow -r main -latest -profile test,docker` succeeds from an empty folder
- [x] **FIX-01** — CAT_FASTA duplicate-name test fails on Nextflow 26.04.0 (CI run 49214928216) (after 2718141)
  - Goal: the test 'same sequence name twice - fails' in `modules/local/cat_fasta/tests/main.nf.test` gives the same file (`sars_cov2.fa.gz`) twice. Nextflow 26.04.0 stops at staging ("input file name collision -- ... input/sars_cov2.fa.gz") before `cat_fasta.py` runs, so `errorReport` does not contain 'sequence name NC_045512.2 is in'. 26.10.7 stages it and passes. Make the duplicate-name check reachable on both versions (for example stage inputs as `input?/*` so each file gets its own folder, or give the test two differently named files with the same record) and keep the assertion on the script's own message.
  - Files: `modules/local/cat_fasta/main.nf` and/or `modules/local/cat_fasta/tests/main.nf.test` (+ snapshot if it changes)
  - Done when: `nextflow lint . && nf-test test modules/local/cat_fasta subworkflows/local/prepare_reference --profile docker` and the pushed CI run is green on both Nextflow versions

## M2 — QC + quantification
Done when FASTQC, FASTP, SALMON_INDEX (small), SALMON_QUANT and MULTIQC run on the test profile, each with an nf-test.

- [x] **M2-T01** — FASTP module (after 6b180d2)
  - Goal: `modules/local/fastp` trims paired reads with `--detect_adapter_for_pe` and quality trimming, writes trimmed reads, `--json`, `--html` and the log. Container pinned by digest (newest fastp on Bioconda). Version goes to the `versions` topic, like FASTQC.
  - Files: `modules/local/fastp/main.nf`, `environment.yml`, `tests/main.nf.test`, `tests/main.nf.test.snap`
  - Done when: `nextflow lint . && nf-test test modules/local/fastp --profile docker`
- [x] **M2-T02** — Resource labels and retry (after 5526f4a)
  - Goal: `conf/base.config` with the four labels from the blueprint (§6), retry on exit 137/140/143 with memory growing per attempt, and `process.resourceLimits` capped at what this 16 GB laptop can give (so `process_high` does not crash the local executor). Give FASTQC `process_low` and FASTP `process_medium`.
  - Files: `conf/base.config`, `nextflow.config`, `modules/local/fastqc/main.nf`, `modules/local/fastp/main.nf`
  - Done when: `nextflow lint . && nf-test test modules --profile docker`
- [x] **M2-T03** — SALMON_INDEX module (after 017d4da)
  - Goal: build a decoy-aware index from a transcripts FASTA + genome FASTA (gentrome, `decoys.txt`, `-k 31`). Pin the Salmon version (open question from P1-09). Test on `tests/data/ref/`.
  - Files: `modules/local/salmon/index/` (main.nf, environment.yml, tests/)
  - Done when: `nextflow lint . && nf-test test modules/local/salmon/index --profile docker`
- [x] **M2-T04** — SALMON_QUANT module (after 1346ef6)
  - Goal: `--libType A --validateMappings --gcBias --seqBias`; outputs the quant folder (`quant.sf`, `lib_format_counts.json`, `meta_info.json`). The test builds the index in a `setup` block. Snapshot only stable things (file names, detected library type, row count), since quant values can shift with threads.
  - Files: `modules/local/salmon/quant/` (main.nf, environment.yml, tests/)
  - Done when: `nextflow lint . && nf-test test modules/local/salmon/quant --profile docker`
- [x] **M2-T05** — MULTIQC module (after b68b5e6)
  - Goal: one MultiQC report from all QC files, with `assets/multiqc_config.yml` (section order, sample names).
  - Files: `modules/local/multiqc/` (main.nf, environment.yml, tests/), `assets/multiqc_config.yml`
  - Done when: `nextflow lint . && nf-test test modules/local/multiqc --profile docker`
- [x] **M2-T06** — INPUT_CHECK subworkflow (after 3c7b090)
  - Goal: move the samplesheet check out of `main.nf` into `subworkflows/local/input_check`, same behaviour. The existing samplesheet tests must still pass unchanged.
  - Files: `subworkflows/local/input_check/main.nf`, `main.nf`
  - Done when: `nextflow lint . && nf-test test tests --profile docker`
- [x] **M2-T07** — Test profile (after 7e8cda4)
  - Goal: `conf/test.config` + a `test` profile that points at `assets/samplesheet_test.csv` and `tests/data/ref/`, with small resource limits.
  - Files: `conf/test.config`, `nextflow.config`
  - Done when: `nextflow lint . && nextflow config -profile test,docker . | grep -q input`
- [x] **M2-T08** — Wire QC + quant into main.nf (after 393cc60)
  - Goal: INPUT_CHECK → FASTQC (raw) → FASTP → FASTQC (trimmed) → SALMON_INDEX → SALMON_QUANT → MULTIQC. Choose one way to publish outputs (workflow `output {}` block or `publishDir`) and write down why. Warn (not fail) if FASTP keeps < `params.min_pass_reads` (0.70) or mapping rate < `params.min_mapping_rate` (0.50).
  - Files: `main.nf`, `nextflow.config`
  - Done when: `nextflow lint . && nextflow run . -profile test,docker --outdir results && test -f results/multiqc/multiqc_report.html`
- [x] **M2-T09** — Pipeline info and software versions (after 742c19e)
  - Goal: every run writes `pipeline_info/` (execution report, timeline, trace, DAG, params JSON) and a `software_versions.yml` collected from the `versions` topic.
  - Files: `nextflow.config`, `main.nf`
  - Done when: `nextflow run . -profile test,docker --outdir results && test -s results/pipeline_info/software_versions.yml`
- [x] **M2-T10** — Pipeline test for M2 (after 74a5452)
  - Goal: a `nextflow_pipeline` test with `-profile test,docker`: MultiQC report exists, 4 quant folders exist, every sample's mapping rate is above 50%.
  - Files: `tests/main.nf.test` (or a new `tests/pipeline.nf.test`), snapshot
  - Done when: `nf-test test tests modules --profile docker`
- [x] **M2-T11** — Docs for M2 (after 8c82373)
  - Goal: `docs/output.md` (one section per module: FastQC, fastp, Salmon, MultiQC, pipeline_info), `docs/containers.md` (tool, version, image digest), README status "M2 done, M3 next".
  - Files: `docs/output.md`, `docs/containers.md`, `README.md`
  - Done when: `grep -q fastp docs/output.md && grep -q sha256 docs/containers.md`

## M3 — Gene level + differential expression
Done when TXIMPORT, DESEQ2_DE and FGSEA run and the pipeline test is green, including the FKBP5 known-answer check.

- [x] **M3-T01** — R container and Hallmark gene sets (after 4dbc4ca)
  - Goal: (decided by Aaron) request a Seqera Containers build (allowed) of bioconductor-deseq2, bioconductor-apeglm, bioconductor-fgsea, bioconductor-tximport, r-yaml, r-ggplot2, r-pheatmap (no tximeta, no msigdbr). Pin the result by `@sha256` digest and record tool versions and digest in `docs/containers.md`. Gene sets: download the MSigDB Hallmark human gene-symbol GMT once and save it in `assets/` (version in the file name); note its version, source URL, md5 and licence in `docs/containers.md`. No gene-set download at run time.
  - Files: `modules/local/deseq2/environment.yml` (shared env notes), `assets/h.all.<version>.Hs.symbols.gmt`, `docs/containers.md`
  - Done when: `docker run --rm <image@digest> Rscript -e 'suppressMessages({library(DESeq2);library(apeglm);library(fgsea);library(tximport);library(yaml);library(ggplot2);library(pheatmap)})'` and `md5sum assets/h.all.*.gmt` matches `docs/containers.md`
- [x] **M3-T02** — tx2gene table (after e36fcdd)
  - Goal: inspect the headers of `tests/data/ref/transcripts.fa.gz` first, then write `bin/make_tx2gene.py` (transcript → gene_id, gene_name) and a module that runs it. Record the header format in the notebook.
  - Files: `bin/make_tx2gene.py`, `modules/local/tx2gene/`
  - Done when: `nextflow lint . && nf-test test modules/local/tx2gene --profile docker`
- [x] **M3-T03** — TXIMPORT module (after 684f133)
  - Goal: `bin/tximport.R` (with `--help`): gene counts (`countsFromAbundance = "no"`), gene TPM, length-scaled counts, saved as TSV + RDS.
  - Files: `bin/tximport.R`, `modules/local/tximport/`
  - Done when: `nextflow lint . && nf-test test modules/local/tximport --profile docker`
- [x] **M3-T04** — DESEQ2_DE module (after 730979e)
  - Goal: `bin/deseq2_de.R`: pre-filter, `DESeq()`, `lfcShrink(type="apeglm")` for effect sizes with unshrunken p-values, BH with `alpha`, VST → PCA and sample-distance heatmap, one table per contrast (blueprint §10.7 columns). Params: `design`, `contrasts` (YAML), `alpha`, `lfc_threshold`.
  - Files: `bin/deseq2_de.R`, `modules/local/deseq2/`, `assets/contrasts_test.yml`
  - Done when: `nextflow lint . && nf-test test modules/local/deseq2 --profile docker`
- [x] **M3-T05** — FGSEA module (after b029cdd)
  - Goal: `bin/fgsea.R`: rank by Wald `stat`, Hallmark sets read from the pinned GMT in `assets/` (`fgsea::gmtPathways`, no msigdbr, no internet), fixed seed, NES/padj/leading edge table, top up/down plot per contrast.
  - Files: `bin/fgsea.R`, `modules/local/fgsea/`
  - Done when: `nextflow lint . && nf-test test modules/local/fgsea --profile docker`
- [x] **M3-T06** — Parameter schema (after ea3a091)
  - Goal: `nextflow_schema.json` for all params; validate at start with nf-schema `validateParameters()`. Add one negative test (a bad param fails with a clear message).
  - Files: `nextflow_schema.json`, `main.nf`, `tests/`
  - Done when: `nextflow lint . && nf-test test tests --profile docker`
- [x] **M3-T07** — QUANT_AND_DE subworkflow (after 39cef22)
  - Goal: `subworkflows/local/quant_and_de` (TX2GENE → TXIMPORT → DESEQ2_DE → FGSEA) wired into `main.nf`, with a `nextflow_workflow` nf-test.
  - Files: `subworkflows/local/quant_and_de/`, `main.nf`
  - Done when: `nextflow lint . && nf-test test subworkflows --profile docker`
- [x] **M3-T08** — Known-answer assertion (after ca6322d)
  - Goal: the pipeline test checks that FKBP5 has a positive log2 fold change for dex vs untreated, and that the DE table has at least one row.
  - Files: `tests/main.nf.test` (or `tests/pipeline.nf.test`)
  - Done when: `nf-test test tests --profile docker`
- [x] **M3-T09** — HTML report (after d926f9f)
  - Goal: REPORT module (Quarto or RMarkdown, pick one and say why): design, QC summary, PCA, DE summary, volcano with known genes labelled, top pathways, software versions, command line.
  - Files: `modules/local/report/`, `assets/report.qmd` (or .Rmd)
  - Done when: `nextflow run . -profile test,docker --outdir results && test -s results/report/report.html`
- [x] **M3-T10** — CI matrix and honest README (after 87b658b)
  - Goal: CI runs on Nextflow 26.04 (min) and 26.10.7 (each with checksum). README: the FKBP5 known-answer sentence is now true; status "M3 done". `docs/output.md` covers the new outputs.
  - Files: `.github/workflows/ci.yml`, `README.md`, `docs/output.md`
  - Done when: `nextflow lint . && nf-test test tests modules subworkflows --profile docker` and the pushed CI run is green

## M4 — Dataset A full run (laptop)
- [x] **M4-T01** — Data inventory (after 3d76d01)
  - Goal: from `data/airway_runs.tsv` (ENA file report), write `docs/data_inventory.md`: the 8 runs, read counts, FASTQ bytes, total GB. Check the numbers against a fresh ENA query.
  - Files: `docs/data_inventory.md`
  - Done when: `grep -q SRR1039521 docs/data_inventory.md`
- [x] **M4-T02** — Fetch script for Dataset A (after 7c82b40)
  - Goal: `scripts/fetch_dataset_a.sh`: downloads the 8 runs from ENA into `data/raw/airway/` and checks md5s. Write and dry-run only (`--dry-run` lists URLs and total size). Do not download.
  - Files: `scripts/fetch_dataset_a.sh`
  - Done when: `bash scripts/fetch_dataset_a.sh --dry-run`
- [x] **M4-T03** — Download Dataset A (needs Aaron) — done by Aaron 2026-12-11: 16 files, 21.72 GB, all md5 OK
  - Goal: run the fetch script (more than 5 GB).
- [x] **M4-T04** — Laptop reference (transcriptome only) (after 1498829)
  - Goal: `scripts/prepare_reference_laptop.sh`: GENCODE transcripts + GTF (pinned release, md5s) into `data/ref/`, plus `reference_manifest.json`. Stop and mark BLOCKED if the download is over 5 GB.
  - Files: `scripts/prepare_reference_laptop.sh`
  - Done when: `test -s data/ref/reference_manifest.json`
- [x] **M4-T05** — Dataset A config and samplesheet (after 5945518)
  - Goal: `conf/test_full.config` + `assets/samplesheet_airway.csv` (conditions and donors from ENA `sample_title` + GEO), transcriptome-only index, results labelled "no decoys".
  - Files: `conf/test_full.config`, `assets/samplesheet_airway.csv`, `nextflow.config`
  - Done when: `nextflow lint . && nextflow config -profile test_full,docker . > /dev/null`
- [x] **M4-T06** — Full Dataset A run (needs Aaron) — done by Aaron 2026-12-12: exit 0, 39 tasks, 1h03m
  - Goal: hours-long run on the laptop; start it by hand in tmux.
- [x] **M4-T07** — Validation against the `airway` package (after 5b47bde)
  - Goal: `analysis/validation/airway_compare.R`: same design `~ cell + dex` on the airway counts, match Ensembl IDs without version, Spearman ρ (target written down before looking: ρ > 0.9 for baseMean > 10), Jaccard of significant sets, known genes with rank and direction. Write `docs/validation.md`.
  - Files: `analysis/validation/`, `docs/validation.md`
  - Done when: `grep -qi spearman docs/validation.md`
- [x] **M4-T08** — nf-core/rnaseq secondary check (needs Aaron) — done 2026-12-13: nf-core/rnaseq 3.28.0 Salmon mode run by Aaron; its quant.sf through our tximport + DESeq2; all 3 targets met: Spearman ρ of log2FC 0.9804 (> 0.98, 17,038 genes), 7/7 known genes significant and up in both, Jaccard 0.878 (≥ 0.85); 3,428/3,428 shared significant genes agree on direction; see `docs/validation.md` section 2
  - Goal: long run of nf-core/rnaseq (pinned, Salmon mode); then add the comparison to `docs/validation.md`.

## M5 — Portability proof (Google Cloud)
- [x] **M5-T01** — PREPARE_REFERENCE subworkflow (after 4d4e62f)
  - Goal: full decoy-aware reference build as a subworkflow (download, gentrome, decoys, optional SARS-CoV-2, manifest), `--salmon_index` to skip it. Test on the mini reference only.
  - Files: `subworkflows/local/prepare_reference/`, `main.nf`
  - Done when: `nextflow lint . && nf-test test subworkflows --profile docker`
- [x] **M5-T02** — Cloud and HPC profiles (after 0054e16)
  - Goal: `conf/gcp_batch.config`, `conf/slurm.config`, `singularity` profile. Config only, no cloud calls.
  - Files: `conf/`, `nextflow.config`
  - Done when: `nextflow lint . && nextflow config -profile gcp_batch . > /dev/null && nextflow config -profile slurm,singularity . > /dev/null`
- [x] **M5-T03** — Google Cloud account, budget alert, runs (needs Aaron)
  - Goal: full index build, Dataset A on Batch, optional Slurm-on-GCP run.
  - Setup done 2026-12-14: project, $10 budget alert, Batch/Compute/Storage/Logging APIs, us-central1 bucket with a 7-day work/ cleanup rule, service account roles, `export NXF_CLOUDINFO_ENABLED=false` (Cloud Info machine selection is deprecated; Google Batch picks the machine). Project ID and bucket name stay out of Git.
  - Smoke-test cost 2026-12-14 (Billing → Reports, filter label `run`): smoke-test $0.01, smoke-test-2 $0.02, all paid by free-trial credit. Nearly all of it is spot E2 vCPU + RAM; boot disks, the 200 GB pd-standard scratch disk, external IPs and network were each < $0.01. Not in these numbers: bucket storage (no `run` label) and Network Intelligence Center (~$0.14 shown in the month's report, 100% discounted, counts every VM-hour).
  - Portability check 2026-12-14: `-profile docker,test` on the laptop (24 tasks, 1m 22s) vs `-profile gcp_batch,test` on Batch (smoke-test-2, 11m 44s for the 11 new tasks with -resume): all 6 `deseq2/*.tsv` outputs byte-identical (`cmp`), params.json differs only in `outdir`.
  - Inputs in the bucket 2026-12-21: `ref/` GRCh38 primary-assembly genome (845,635,028 bytes) and GENCODE v50 transcripts (208,192,467 bytes); `raw/airway/` 16 Dataset A FASTQs (21,723,731,678 bytes, 6m 42s upload). md5 verified: transcripts and FASTQs against the laptop copies, genome against the GENCODE release_50 MD5SUMS.
  - Dataset A on Batch 2026-12-21: 40/40 tasks, 2h 24m 55s, 17.3 CPU hours requested (13.2 used), no retries or spot preemptions.
  - Decoy-aware index 2026-12-21: 15m 26s, peak 17.0 GiB of 32 GiB, spot e2-standard-16, saved in `ref/salmon_2.12.0_gencode_v50_decoy/` (9 files, 10,499,912,813 bytes, crc32c verified).
  - Decoys vs no decoys 2026-12-22: mapping rate 1.10 to 1.43 points lower; padj < 0.05 genes 3,748 vs 3,759, 3,525 shared, Jaccard 0.885, same direction 100%; Spearman log2FC 0.972; 7/7 known genes up.
  - ZBTB16 2026-12-22: log2FC 7.47 with decoys vs 6.08 without (airway package 7.35): consistent with stray genomic reads in the untreated samples, not proven.
  - Limit found 2026-12-22: CPUS-ALL-REGIONS = 16 vCPUs, 112 refused VM requests, so waiting for quota lengthened the run.
  - Cost 2026-12-22 (Billing → Reports, filter label `run=dataset-a`, before credits): $0.58 total, about $0.07 per sample, all paid by free-trial credit. Spot E2 vCPU 27.3 core-hours $0.36; spot E2 RAM 109.2 GiB-hours $0.19; balanced disk 0.17 GiB-months $0.02; external IPs 4.06 hours $0.01; standard disk, network and OS licence each < $0.01. Not in it: bucket storage (no `run` label). Optional Slurm run: skipped.
- [x] **M5-T04** — Cost and runtime write-up (after 58298df)
  - Goal: `docs/cost_and_runtime.md` from real numbers Aaron gives (laptop vs Batch vs Slurm; decoy vs no decoy). If the numbers are not in the repo yet: BLOCKED (needs Aaron).
  - Files: `docs/cost_and_runtime.md`
  - Done when: `test -s docs/cost_and_runtime.md`

## M6 — Release v1.0.0
- [x] **M6-T01** — Project hygiene files (after dd70bdc)
  - Goal: `CHANGELOG.md`, `CITATIONS.md` (every tool + datasets + MSigDB terms), `.pre-commit-config.yaml`, `lineage.enabled` for showcase runs.
  - Files: `CHANGELOG.md`, `CITATIONS.md`, `.pre-commit-config.yaml`, `nextflow.config`
  - Done when: `test -s CHANGELOG.md && test -s CITATIONS.md && nextflow lint .`
- [x] **M6-T02** — Final README (after c2b8631)
  - Goal: README in the blueprint §15 order, headline figure in `results_showcase/`, numbers only from real runs.
  - Files: `README.md`, `results_showcase/`
  - Done when: `grep -q "Quick start" README.md`
- [x] **M6-T03** — GitHub Pages report, tag v1.0.0, Zenodo DOI (needs Aaron)

## M7 — Dataset B study → v1.1.0
- [ ] **M7-T01** — Dataset B samplesheet
  - Goal: the 36 runs (6 series × 3 infected + 3 mock) from ENA + GEO, MOI and layout checked per sample; `docs/data_inventory.md` updated. No download.
  - Files: `assets/samplesheet_covid.csv`, `docs/data_inventory.md`
  - Done when: `test $(tail -n +2 assets/samplesheet_covid.csv | wc -l) -eq 36`
- [ ] **M7-T02** — VIRAL_LOAD module
  - Goal: `bin/viral_load.py`: total SARS-CoV-2 read fraction per sample (no per-ORF numbers); viral features removed before DESeq2.
  - Files: `bin/viral_load.py`, `modules/local/viral_load/`
  - Done when: `nextflow lint . && nf-test test modules/local/viral_load --profile docker`
- [ ] **M7-T03** — Interaction model and confound text
  - Goal: per-series contrasts + `~ ace2 * infection` within A549 in `assets/contrasts_covid.yml`; the report states the ACE2/MOI/batch confound.
  - Files: `assets/contrasts_covid.yml`, `bin/deseq2_de.R`, report template
  - Done when: `nextflow lint . && nf-test test modules/local/deseq2 --profile docker`
- [ ] **M7-T04** — Dataset B cloud run, report, v1.1.0 (needs Aaron)
