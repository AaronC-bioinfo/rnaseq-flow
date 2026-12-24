# Cost and runtime: Dataset A on the laptop and on Google Cloud Batch

Dataset A = the airway study (8 samples, 16 paired-end FASTQs, 21.72 GB), run end to end
with `-profile test_full`. Both runs used Nextflow 26.10.7 and Salmon 2.12.0.

## Summary

- **Cost on Google Cloud: $0.58 for the whole run, about $0.07 per sample** (before credits; paid by free-trial credit).
  95% of it is spot VM CPU and memory.
- **Batch took 2h 24m 55s, the laptop 1h 2m 37s** (Batch 2.3× slower in wall time).
  This is not a pure speed test: the two runs used different Salmon indexes (Batch had decoys).
- **Most of the Batch time was waiting, not computing:** 75% of all task time was spent not computing, mostly waiting for a VM.
  A project-wide limit of 16 vCPUs (CPUS-ALL-REGIONS) refused 112 VM requests.
- **The main biological result held:** 3,525 genes significant in both runs (Jaccard 0.885), 100% same direction, 7/7 known dex genes up.
  234 genes were significant only on the laptop and 223 only on Batch.

## Laptop vs Batch

| | Laptop | Google Cloud Batch |
|---|---|---|
| Date | 2026-12-12 | 2026-12-21 |
| Profile | `test_full,docker` | `test_full,gcp_batch` |
| Machine | Intel Core Ultra 7 155H, WSL2 (22 CPUs, ~7.5 GB RAM); the run is capped at 8 CPUs and 6 GB per task | Spot VMs, one per task: 23 × e2-standard-2, 16 × e2-standard-8, 1 × e2-standard-16 |
| Salmon index | transcripts only (no decoys) | transcripts + GRCh38 primary assembly as decoys |
| Tasks | 39, all completed | 40, all completed (the extra one is REFERENCE_MANIFEST) |
| Retries / spot preemptions | 0 / — | 0 / 0 |
| Wall time | **1h 2m 37s** | **2h 24m 55s** |
| Tasks' own run time, added up | 1h 1m 59s | 3h 19m 34s |
| Most tasks running at the same time | 1 | 4 |
| CPU hours requested (Nextflow report) | 4.9 | 17.3 |
| CPU hours actually used (run time × %CPU) | 4.4 | 13.2 |
| vCPU hours billed | — | 27.3 |
| Cost | no cloud bill (electricity not measured) | **$0.58** before credits |

Sources: Batch: `execution_report.html` and `execution_trace.txt` of its run. Laptop: `nextflow log` (the run history
and task cache), saved as `results/pipeline_info/trace_rebuilt_from_cache.tsv`. Machine types from the
Compute Engine audit log; billing from Billing → Reports.
The laptop run's own execution report, timeline, trace and DAG were overwritten on 2026-12-22 by a later
`nextflow run . --help` in the same folder, so its numbers now come from Nextflow's run history and task cache.

## Cost breakdown (Batch run)

Billing → Reports, read 2026-12-22, filter label `run = dataset-a`, costs before credits.
All of it was paid by free-trial credit.

| Item | Usage | Cost | Share of $0.58 |
|---|---|---|---|
| Spot E2 vCPU | 27.3 vCPU-hours | $0.36 | 62% |
| Spot E2 RAM | 109.2 GiB-hours | $0.19 | 33% |
| Balanced (boot) disk | 0.17 GiB-months | $0.02 | 3% |
| External IP addresses | 4.06 hours | $0.01 | 2% |
| Standard disk, network, OS licence | — | under $0.01 each | — |
| **Total** | | **$0.58** | |

- **Cost per sample: $0.58 / 8 = $0.0725, about 7 cents.**
  This includes the one-time decoy index build. The billing numbers here are not split by step,
  so the cost per sample without the index build is not known.
- Rates these numbers imply: $0.0132 per vCPU-hour and $0.0017 per GiB-hour.
  RAM-hours / vCPU-hours = 109.2 / 27.3 = 4.0 GiB per vCPU, which is the e2-standard shape.
- **Why 27.3 vCPU-hours were billed when Nextflow requested 17.3:**
  - Google bills the whole VM. A 6-CPU task ran on an e2-standard-8 and the 12-CPU index build on an e2-standard-16.
  - The VM is also billed while it boots and copies files, not only while the task runs.
  - Machine vCPUs × task run time = 22.5 vCPU-hours. That leaves 4.8 vCPU-hours billed outside the tasks' own run time.
- Smoke tests earlier (M5-T03): $0.01 and $0.02. Cloud total so far: $0.61, all paid by credit.

## Time and peak memory per process

Run time = the task's own run time (`realtime`), added up over all tasks of the process.
Peak memory = the highest peak RSS of any task of the process.

| Process | Tasks | Laptop run time | Batch run time | Batch / laptop | Laptop longest task | Batch longest task | Laptop peak memory | Batch peak memory |
|---|---|---|---|---|---|---|---|---|
| FASTQC_RAW | 8 | 9m 17s | 28m 46s | 3.1× | 1m 39s | 5m 4s | 0.52 GiB | 0.54 GiB |
| FASTP | 8 | 5m 19s | 13m 5s | 2.5× | 50s | 2m 14s | 1.22 GiB | 1.23 GiB |
| FASTQC_TRIMMED | 8 | 9m 17s | 28m 55s | 3.1× | 1m 39s | 5m 29s | 0.58 GiB | 0.59 GiB |
| SALMON_INDEX | 1 | 36s | 15m 26s | not comparable (different index) | 36s | 15m 26s | 3.67 GiB | 16.99 GiB |
| SALMON_QUANT | 8 | 36m 20s | 1h 49m 21s | 3.0× | 5m 15s | 15m 21s | 5.14 GiB | 11.88 GiB |
| REFERENCE_MANIFEST | 1 on Batch | — | 1m 11s | — | — | 1m 11s | — | 0.03 GiB |
| TX2GENE | 1 | 6s | 17s | | | | 0.19 GiB | 0.19 GiB |
| TXIMPORT | 1 | 35s | 1m 9s | | | | 0.92 GiB | 0.94 GiB |
| MULTIQC | 1 | 4s | 27s | | | | 0.24 GiB | 0.18 GiB |
| DESEQ2_DE | 1 | 19s | 40s | | | | 1.00 GiB | 0.98 GiB |
| FGSEA | 1 | 3s | 6s | | | | 0.27 GiB | 0.33 GiB |
| REPORT | 1 | 3s | 10s | | | | 0.24 GiB | 0.36 GiB |
| **All** | 39 / 40 | **1h 1m 59s** | **3h 19m 34s** | **3.2×** | | | | |

- The decoy index made the Salmon steps bigger: the index build needed 17 GiB instead of 3.7 GiB,
  and quantification needed 11.9 GiB instead of 5.1 GiB. A decoy index does not fit the laptop (~7.5 GB RAM in WSL).
- FastQC and fastp do the same work in both runs, and they were still 2.5–3.1× slower on Batch.
  So the slower tasks are not only due to the index. The trace cannot tell how much comes from slower CPUs
  and how much from reading files through the bucket mount (Cloud Storage FUSE).

## Why Batch was slower in wall time

**1. Tasks waited a long time for a VM.** For each task Nextflow records `duration` (from submit to end)
and `realtime` (the task's own run time). The difference is the time spent not computing.

| Batch, all 40 tasks added up | Time | Share |
|---|---|---|
| Computing (`realtime`) | 3h 19m 34s | 25.4% |
| Not computing (`duration − realtime`): queue wait + VM start-up + staging | 9h 45m 5s | 74.6% |
| Total (`duration`) | 13h 4m 39s | 100% |

- Not-computing time per task: shortest 57s, median 1m 47s, longest 1h 13m 4s.
- 26 of the 40 tasks spent under 3 minutes not computing. **11 tasks spent over 10 minutes** (4 FASTP, 3 FASTQC_RAW,
  3 SALMON_QUANT, TX2GENE), up to 1h 13m. All 11 were submitted between 23:33 and 00:20 UTC.
- **What the trace cannot split:** queue wait vs VM start-up vs file staging. On Batch, Nextflow's `start` time
  is when it polls the job and sees it running, which is up to 36 s after the task's own clock started. So the
  "start" mark is not a clean border. The tasks that had no quota wait show what start-up + staging + polling
  cost together: about 1–2 minutes per task.
- Exception: SALMON_INDEX ended 8m 4s after its own run time. That is probably the copy of the 10.5 GB index
  back to the bucket, but the trace does not show it.

**Estimate from the bill: how much of the waiting had no VM at all.** The bill gives a second clock.
- External IP hours = 4.06 (the OS licence line: 4.07). Each VM had exactly one external IP: the audit log shows all
  152 VM create requests asked for one (`ONE_TO_ONE_NAT`), and only the 40 that succeeded made a VM.
  So 4.06 hours ≈ the total lifetime of the 40 VMs.
- VM lifetime − task run time = 4.06 h − 3h 19m 34s = **about 44 min** of start-up, staging and shutdown
  over 40 VMs, **about 1.1 min per VM** (OS licence hours give 44.6 min, 1.1 min per VM).
- So **about 9h of the 9h 45m not computing had no VM yet** (9h 1m, 92%). Most of that is waiting for quota;
  it also includes normal Batch scheduling and Nextflow polling.
- This is an estimate: billed hours are rounded, and it assumes the IP was billed for exactly the VM's lifetime.

**2. The project-wide CPU limit.**
- Google Cloud quota **CPUS-ALL-REGIONS = 16 vCPUs** for the whole project. The regional quota (200 CPUs in us-central1)
  and `queueSize = 8` were never the limit.
- The audit log shows **112 refused VM requests** (`QUOTA_EXCEEDED` on CPUS-ALL-REGIONS-per-project) between 23:34 and 00:58 UTC.
  Batch retried by itself: 152 VM create operations, 40 succeeded.
- Nextflow saw at most 16 VM vCPUs and at most 4 tasks running at once. While the index build held its
  16-vCPU VM, nothing else could start. Later only two e2-standard-8 tasks fit at a time.
- On average Batch ran 1.4 tasks at once (task run time added up / wall time = 3h 19m 34s / 2h 24m 55s).

**3. The tasks themselves ran slower** (3.2× added up, see the table above).

**The laptop**, for comparison, ran one task at a time (6 GB per task on ~7.5 GB RAM).
Its task run times add up to 99% of its wall time: almost no waiting.

## Decoys vs no decoys

Batch used a decoy-aware index (transcripts + whole genome), the laptop a transcripts-only index.
The inputs and statistics were the same: the same 16 FASTQs (md5 checked), design `~ donor + condition`, alpha 0.05.

| Measure | Laptop (no decoys) | Batch (decoys) |
|---|---|---|
| Salmon mapping rate | 95.42–96.63% | 94.17–95.47% |
| Mapping rate difference (Batch − laptop) | | −1.25 points on average (−1.43 to −1.10), lower in all 8 samples |
| Genes tested by DESeq2 | 17,624 | 16,081 |
| Genes with padj < 0.05 | 3,759 | 3,748 |
| Significant in both | 3,525 | |
| Significant in one run only | 234 | 223 |
| Jaccard (shared / union) | 0.885 | |
| Same direction among shared genes | 3,525 / 3,525 (100%) | |
| Spearman of log2FC, baseMean > 10 in both (n = 15,831) | 0.972 (0.983 with shrunk log2FC) | |

Known dexamethasone (glucocorticoid) response genes. All 7 are up and padj < 0.05 in both runs:

| Gene | log2FC laptop | log2FC Batch | padj laptop | padj Batch |
|---|---|---|---|---|
| FKBP5 | 4.00 | 4.03 | 9.1e-28 | 5.2e-27 |
| TSC22D3 | 3.20 | 3.17 | 1.8e-18 | 1.1e-18 |
| DUSP1 | 2.96 | 2.96 | 1.7e-126 | 6.9e-130 |
| KLF15 | 4.47 | 4.45 | 3.5e-69 | 2.1e-67 |
| PER1 | 3.05 | 3.08 | 9.2e-78 | 1.3e-66 |
| ZBTB16 | 6.08 | 7.47 | 4.5e-155 | 5.1e-50 |
| CRISPLD2 | 2.60 | 2.63 | 3.7e-39 | 6.7e-41 |

- Lower mapping rate is the expected effect of decoys: Salmon drops a read that fits the genome better than any transcript.
- ZBTB16 is the one marker that moved (airway package: 7.35). Its untreated samples lost a few reads to the decoys,
  and with such low baseline counts that changes the fold change a lot. This fits stray genomic reads, but it is not proven.
- Details: `docs/validation.md` and the M5-T03 notes in `docs/TASKS.md`.

## Limits of this comparison

- **Two different indexes.** Batch built and used a decoy-aware index, the laptop a transcripts-only one.
  So this is not a pure laptop-vs-cloud speed test. The pipeline code also differed a little: the Batch run had the
  PREPARE_REFERENCE subworkflow (one extra task, REFERENCE_MANIFEST).
- **One run each.** No repeats, so there is no spread for any time or cost.
- **Spot prices change.** The same run on another day can cost more or less.
- **Bucket storage is not in the $0.58.** It has no `run` label.
- **The bill may still change.** It was read on 2026-12-22, one day after the run. Late charges can still arrive.
- **Slurm was not run.** `conf/slurm.config` exists but has no measured run, so there are no Slurm numbers.
- The 16-vCPU limit made Batch wait. With a higher quota the wall time would be shorter, but that was not measured.

## How to reproduce

Replace `<project-id>` and `<bucket>` with your own. Keep them out of Git.

**Laptop** (from the repo root, in tmux):

```bash
bash scripts/fetch_dataset_a.sh            # 16 FASTQs, 21.72 GB, md5 checked
bash scripts/prepare_reference_laptop.sh   # GENCODE 50 transcripts + GTF
nextflow run . -profile test_full,docker --outdir results
```

**Google Cloud Batch:**

1. Upload the inputs to the bucket (same region as the VMs, us-central1):
   `gs://<bucket>/raw/airway/` (16 FASTQs), `gs://<bucket>/ref/` (GENCODE v50 transcripts and the GRCh38 primary assembly genome).
2. Make a samplesheet like `assets/samplesheet_airway.csv`, with `gs://<bucket>/raw/airway/...` FASTQ paths.
3. Run:

```bash
export GOOGLE_CLOUD_PROJECT=<project-id>
export NXF_CLOUDINFO_ENABLED=false   # let Google Batch pick the machine
export RUN_LABEL=dataset-a           # cost label, used to filter the bill
nextflow run . -profile test_full,gcp_batch \
    -work-dir gs://<bucket>/work \
    --outdir gs://<bucket>/results/dataset-a \
    --input <samplesheet_with_gs_paths.csv> \
    --transcript_fasta gs://<bucket>/ref/gencode.v50.transcripts.chr.fa.gz \
    --genome_fasta gs://<bucket>/ref/GRCh38.primary_assembly.genome.fa.gz
```

- To skip the index build next time, add `--salmon_index gs://<bucket>/ref/salmon_2.12.0_gencode_v50_decoy`.
- Times and memory: `pipeline_info/execution_report.html` and `execution_trace.txt` in the output folder.
- Cost: Billing → Reports, filter label `run = dataset-a`, show costs before credits. Wait a day or two for late charges.
- For more parallel work, ask Google for a higher **CPUS-ALL-REGIONS** quota first.
