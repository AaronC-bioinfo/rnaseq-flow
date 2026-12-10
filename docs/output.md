# rnaseq-flow — output

This page lists every file the pipeline writes into `--outdir` (default `results/`) and how to read it.
All paths are set in one place: the `output {}` block at the end of `main.nf`.
Files are **copied** there (not symlinked), so they survive deleting the `work/` folder.

Status: covers M2 (QC + quantification). Gene-level counts, DESeq2 and fgsea outputs come in M3.

```
results/
├── fastqc/
│   ├── raw/            FastQC on the raw reads
│   └── trimmed/        FastQC on the reads after fastp
├── fastp/              trimming reports
├── salmon/             one quantification folder per sample
├── multiqc/            one QC report for all samples
└── pipeline_info/      how the run was made
```

Not published on purpose: the trimmed FASTQ files and the Salmon index.
They are large and can be rebuilt from the inputs. They stay in `work/` until it is cleaned.

The example numbers below come from the test profile (`-profile test,docker`):
4 airway samples, 50,000 read pairs each, mini decoy-aware reference.

---

## FastQC

Read quality checks: per-base quality, GC content, duplication, adapter content, overrepresented sequences.
FastQC runs **twice**: once on the raw reads and once on the reads fastp made, so you can see what trimming changed.

| Path | What it is |
|---|---|
| `fastqc/raw/<sample>_R{1,2}_fastqc.html` | report for each raw FASTQ file (open in a browser) |
| `fastqc/raw/<sample>_R{1,2}_fastqc.zip` | the same results as text tables (MultiQC reads these) |
| `fastqc/trimmed/<sample>_{1,2}.fastp_fastqc.html` | report for each trimmed FASTQ file |
| `fastqc/trimmed/<sample>_{1,2}.fastp_fastqc.zip` | text tables for the trimmed files |

How to read it: FastQC flags (pass / warn / fail) are tuned for genomic DNA.
For RNA-seq, "fail" on *per base sequence content* (random-hexamer priming bias at the read start) and on
*sequence duplication* (highly expressed genes give many identical reads) is normal.
Look at per-base quality and adapter content instead.

## fastp

Adapter and quality trimming of paired reads.
Settings: `--detect_adapter_for_pe` (adapters found from the overlap of R1 and R2) and
`--cut_front --cut_tail` (sliding-window quality trimming from both ends, window 4, mean Q20).

| Path | What it is |
|---|---|
| `fastp/<sample>.fastp.html` | before/after report for one sample |
| `fastp/<sample>.fastp.json` | the same numbers as JSON (MultiQC and the QC gate read this) |
| `fastp/<sample>.fastp.log` | what fastp printed while it ran |

Soft QC gate: if fastp keeps fewer reads than `--min_pass_reads` (default 0.70 = 70%),
the run prints a warning for that sample. It does not stop the run.
On the test data fastp keeps 98.6–99.4% of reads.

## Salmon

Transcript-level quantification with selective alignment against a **decoy-aware** index
(transcripts + the genome as decoys, `-k 31`, GENCODE names cut at the first `|`).
Quantification settings: `--libType A` (library type detected automatically), `--validateMappings`, `--gcBias`, `--seqBias`.

| Path | What it is |
|---|---|
| `salmon/<sample>/quant.sf` | one row per transcript: `Name`, `Length`, `EffectiveLength`, `TPM`, `NumReads`. This is the input for tximeta/tximport (M3). |
| `salmon/<sample>/lib_format_counts.json` | the detected library type (`expected_format`) and how many fragments agreed with it |
| `salmon/<sample>/aux_info/meta_info.json` | run summary: `percent_mapped`, `num_processed`, `num_mapped`, Salmon version |
| `salmon/<sample>/aux_info/` (other files) | fragment-length distribution (`fld.gz`) and the bias models (`*_bias*.gz`, `*_seq.gz`, `*_gc.gz`) |
| `salmon/<sample>/cmd_info.json` | the exact Salmon command |
| `salmon/<sample>/libParams/`, `logs/` | library parameters and the Salmon log |

How to read it: `percent_mapped` is the share of fragments Salmon placed on a transcript.
Soft QC gate: below `--min_mapping_rate` (default 0.50 = 50%) the run prints a warning for that sample.
On the test data every sample maps 99.3–99.7% and the detected library type is `IU`
(inward-facing mates, unstranded), which matches the airway library prep.

## MultiQC

One HTML report that collects FastQC (raw), fastp, FastQC (trimmed) and Salmon for every sample,
in pipeline order. Settings live in `assets/multiqc_config.yml`.

| Path | What it is |
|---|---|
| `multiqc/multiqc_report.html` | the report: start here when you look at a run |
| `multiqc/multiqc_report_data/multiqc_general_stats.txt` | the "General Statistics" table as TSV, one row per sample or FASTQ file |
| `multiqc/multiqc_report_data/multiqc_fastp.txt`, `multiqc_salmon.txt`, `multiqc_fastqc_fastqc_raw.txt`, `multiqc_fastqc_fastqc_trimmed.txt` | the per-tool tables as TSV |
| `multiqc/multiqc_report_data/*_plot.txt` | the data behind each plot |
| `multiqc/multiqc_report_data/multiqc.log` | MultiQC's own log |

Sample names: `.fastp` is stripped, so fastp and Salmon rows are named by sample (`SRR1039508`)
and FastQC rows by file (`SRR1039508_R1` raw, `SRR1039508_1` trimmed).
The report has no local paths or run time in it, so it looks the same wherever it is made.

## pipeline_info

A record of how the run was made. Written on every run; file names are fixed and the next run overwrites them.

| Path | What it is | Written by |
|---|---|---|
| `pipeline_info/software_versions.yml` | the version of every tool, per process, plus Nextflow and rnaseq-flow, collected from the `versions` topic | `main.nf` |
| `pipeline_info/params.json` | every parameter this run used | `main.nf` |
| `pipeline_info/execution_report.html` | CPU, memory and time used per task | Nextflow (`report`) |
| `pipeline_info/execution_timeline.html` | when each task started and ended | Nextflow (`timeline`) |
| `pipeline_info/execution_trace.txt` | one row per task: status, exit code, duration, peak memory (TSV) | Nextflow (`trace`) |
| `pipeline_info/pipeline_dag.html` | the pipeline graph (Mermaid, opens in a browser) | Nextflow (`dag`) |

Example `software_versions.yml` from the test profile:

```yaml
FASTP:
  fastp: "1.4.0"
FASTQC_RAW:
  fastqc: "0.12.1"
FASTQC_TRIMMED:
  fastqc: "0.12.1"
MULTIQC:
  multiqc: "1.35"
SALMON_INDEX:
  salmon: "2.12.0"
SALMON_QUANT:
  salmon: "2.12.0"
Workflow:
  Nextflow: "26.10.7"
  rnaseq-flow: "0.1.0dev"
```
