# rnaseq-flow — output

This page lists every file the pipeline writes into `--outdir` (default `results/`) and how to read it.
All paths are set in one place: the `output {}` block at the end of `main.nf`.
Files are **copied** there (not symlinked), so they survive deleting the `work/` folder.

Status: covers M2 (QC + quantification) and M3 (gene level, differential expression, pathways, HTML report).

```
results/
├── fastqc/
│   ├── raw/            FastQC on the raw reads
│   └── trimmed/        FastQC on the reads after fastp
├── fastp/              trimming reports
├── reference/          reference_manifest.json: where the Salmon index came from
├── salmon/             one quantification folder per sample
├── multiqc/            one QC report for all samples
├── tximport/           transcript → gene table, gene counts, TPM, lengths
├── deseq2/             differential expression: one table per contrast, PCA, sample distances   (only with --contrasts)
├── fgsea/              Hallmark pathway enrichment, one table + plot per contrast               (only with --contrasts)
├── report/             report.html: the whole run on one page                                  (only with --contrasts)
└── pipeline_info/      how the run was made
```

Not published on purpose: the trimmed FASTQ files and the Salmon index.
They are large and can be rebuilt from the inputs. They stay in `work/` until it is cleaned.

Without `--contrasts` there is nothing to compare, so the run stops after `tximport/`
(with a warning) and `deseq2/`, `fgsea/` and `report/` are not written.

The example numbers below come from the test profile (`-profile test,docker`):
4 airway samples, 50,000 read pairs each, mini decoy-aware reference.

---

## FastQC

Read quality checks: per-base quality, GC content, duplication, adapter content, overrepresented sequences.
FastQC runs **twice**: once on the raw reads and once on the reads fastp made, so you can see what trimming changed.

| Path | What it is |
|---|---|
| `fastqc/raw/<sample>_{1,2}_fastqc.html` | report for each raw FASTQ file (open in a browser) |
| `fastqc/raw/<sample>_{1,2}_fastqc.zip` | the same results as text tables (MultiQC reads these) |
| `fastqc/trimmed/<sample>_{1,2}.fastp_fastqc.html` | report for each trimmed FASTQ file |
| `fastqc/trimmed/<sample>_{1,2}.fastp_fastqc.zip` | text tables for the trimmed files |

How to read it: FastQC flags (pass / warn / fail) are tuned for genomic DNA.
For RNA-seq, "fail" on *per base sequence content* (random-hexamer priming bias at the read start) and on
*sequence duplication* (highly expressed genes give many identical reads) is normal.
Look at per-base quality and adapter content instead.

The reports are named by the `sample` column, not by the FASTQ file name: inside the task each read is
linked to `<sample>_1` / `<sample>_2` before FastQC runs. So two samples whose FASTQs have the same name
in different folders (`sampleA/reads_R1.fastq.gz`, `sampleB/reads_R1.fastq.gz`) keep separate reports.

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

## Reference

The `PREPARE_REFERENCE` subworkflow builds the Salmon index (`SALMON_INDEX`: gentrome +
`decoys.txt` when `--genome_fasta` is given, else transcripts only, "no decoys") or takes a
prebuilt one from `--salmon_index` (no build). Reference inputs may be local files or URLs
(`https://`, `ftp://`, `gs://`, `s3://`): Nextflow downloads them when a task needs them.
The index itself is not published.

| Path | What it is |
|---|---|
| `reference/reference_manifest.json` | provenance of the index: for each input file its role (`transcripts`, `genome`, `viral`), source as given, bytes, md5 and number of FASTA records; for the index the Salmon version, `k`, `num_refs`, `num_decoys`, Salmon's `seq_hash` / `name_hash`, the exact `salmon index` command (null for a prebuilt index), and `decoys` / `index_type` |

How to read it: `decoys: false` means every Salmon result of this run is "no decoys".
Two manifests with the same `seq_hash` and `name_hash` describe indexes of the same sequences.
On the test profile: transcripts 15,195 records (md5 `b20ec992…`), genome 1 record (the chr22 slice),
`num_refs` 15,187 (9 duplicate transcripts collapsed, plus 1 decoy), `num_decoys` 1.

The subworkflow can also add extra sequences (for example SARS-CoV-2 NC_045512.2, fetched by
`scripts/fetch_sars_cov2.sh`) after the transcripts, with `CAT_FASTA`. The pipeline does not use
this yet: it comes with the viral-load step for Dataset B (M7).

## Salmon

Transcript-level quantification with selective alignment against a **decoy-aware** index
(transcripts + the genome as decoys, `-k 31`, GENCODE names cut at the first `|`).
Quantification settings: `--libType` from the samplesheet's `strandedness` column (`auto` → `A`, Salmon detects
the library type; `forward` → `ISF`; `reverse` → `ISR`; `unstranded` → `IU`), `--validateMappings`, `--gcBias`, `--seqBias`.

| Path | What it is |
|---|---|
| `salmon/<sample>/quant.sf` | one row per transcript: `Name`, `Length`, `EffectiveLength`, `TPM`, `NumReads`. This is the input for tximport (see below). |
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
and FastQC rows by sample and read (`SRR1039508_1`, `SRR1039508_2`; raw and trimmed each in their own section).
The report has no local paths or run time in it, so it looks the same wherever it is made.

## tximport

Salmon counts **transcripts**; DESeq2 works on **genes**. tximport adds up the transcripts of each gene.
First `bin/make_tx2gene.py` (process TX2GENE) reads the GENCODE headers of the same transcripts FASTA
the Salmon index was built from, so the transcript IDs match `quant.sf` exactly.
Then `bin/tximport.R` (process TXIMPORT) reads every sample's `quant.sf` in one task.

| Path | What it is |
|---|---|
| `tximport/tx2gene.tsv` | `transcript_id`, `gene_id`, `gene_name` (versioned GENCODE IDs) |
| `tximport/gene_counts.tsv` | estimated read counts per gene (`countsFromAbundance = "no"`): `gene_id`, `gene_name`, one column per sample. Not whole numbers. |
| `tximport/gene_tpm.tsv` | TPM per gene (transcripts per million): compare genes **within** a sample |
| `tximport/gene_counts_length_scaled.tsv` | counts rescaled by TPM × library size (`lengthScaledTPM`): for tools that cannot use gene-length offsets |
| `tximport/gene_lengths.tsv` | average transcript length per gene and sample (DESeq2 uses it as an offset) |
| `tximport/tximport.rds` | the tximport list in R (`counts`, `abundance`, `length`); DESEQ2_DE reads this |
| `tximport/tximport_length_scaled.rds` | the same for the length-scaled counts |

How to read it: genes are keyed by `gene_id`, not by name, because a few names belong to more than one ID.
On the test data 15,195 transcripts give 1,750 genes, and FKBP5 already rises clearly in the dex samples.

## DESeq2

Differential expression with DESeq2 (`bin/deseq2_de.R`, process DESEQ2_DE).
Settings: `--design` (default `~ condition`; test profile `~ donor + condition`),
`--contrasts` (a YAML file: `id`, `variable`, `target`, `reference`; example `assets/contrasts_test.yml`),
`--alpha` (default 0.05) and `--lfc_threshold` (default 0).
Pre-filter first: a gene is kept only if it has at least 10 counts in at least as many samples as the smallest group.
p-values come from the Wald test on the **unshrunken** fold changes; the shrunken fold change
(`lfcShrink`, apeglm) is added for ranking and plotting, because it pulls noisy, low-count genes towards 0.

| Path | What it is |
|---|---|
| `deseq2/<contrast>.deseq2_results.tsv` | one row per tested gene, smallest `padj` first: `gene_id`, `gene_name`, `baseMean`, `log2FoldChange`, `lfcSE`, `stat`, `log2FoldChange_shrunk`, `lfcSE_shrunk`, `pvalue`, `padj` |
| `deseq2/deseq2_summary.tsv` | one row per contrast: design, alpha, genes in / tested / with `padj`, number up and down at `padj < alpha` |
| `deseq2/normalized_counts.tsv` | counts divided by the DESeq2 size factors (genes after the pre-filter) |
| `deseq2/vst_counts.tsv` | variance-stabilised counts (blind VST): use these for PCA, heatmaps and clustering, not for testing |
| `deseq2/pca.tsv` | PC1 and PC2 per sample with the design variables and the % variance of each PC |
| `deseq2/pca_<variable>.png` | the PCA plot, coloured by each design variable (e.g. `pca_condition.png`, `pca_donor.png`) |
| `deseq2/sample_distances.tsv`, `sample_distances.png` | Euclidean distances between samples on the VST counts, as a table and a heatmap |
| `deseq2/deseq2_dds.rds` | the fitted `DESeqDataSet`, to explore further in R |

How to read it: `log2FoldChange` is target vs reference (here dex vs untreated): +1 = twice as much with dex.
A gene counts as changed when `padj < alpha`. `padj` is `NA` when DESeq2 filtered the gene out
(independent filtering or an outlier).
On the test data (4 samples, `~ donor + condition`) 442 of 1,750 genes pass the pre-filter, 5 are up and 1 is down.
**Known answer:** FKBP5 is the top gene, log2FC 3.22, padj 7.8e-13, followed by TSC22D3, DUSP1 and KLF15,
all classic glucocorticoid targets. The pipeline test fails if FKBP5 is not up.

## fgsea

Pathway enrichment for each contrast with fgsea (`bin/fgsea.R`, process FGSEA).
Genes are ranked by the DESeq2 Wald `stat` (sign = direction, size = evidence).
Gene sets are the MSigDB Hallmark sets (`--gene_sets`, default `assets/h.all.v2026.2.Hs.symbols.gmt`,
stored in the repo, so nothing is downloaded at run time).
Settings: `--fgsea_min_size` (default 15; test profile 5, the mini reference is too small for 15)
and `--fgsea_max_size` (default 500). The seed is fixed (42), so two runs give the same table.

| Path | What it is |
|---|---|
| `fgsea/<contrast>.fgsea.tsv` | one row per tested set, smallest `pval` first: `pathway`, `size`, `ES`, `NES`, `pval`, `padj`, `log2err`, `leading_edge_size`, `leading_edge` |
| `fgsea/<contrast>.fgsea.png` | the top sets going up and down, by NES |
| `fgsea/fgsea_summary.tsv` | one row per contrast: genes ranked, sets in the GMT, sets tested, number up and down at `padj < 0.05` |

How to read it: `NES` > 0 means the set's genes sit near the top of the ranking (up in the target),
`NES` < 0 near the bottom (down). The `leading_edge` genes drive the score.
On the test data 12 of the 50 Hallmark sets are big enough to test; HALLMARK_P53_PATHWAY (padj 0.002)
and HALLMARK_APOPTOSIS (padj 0.03) are down with dex.

## report

One self-contained HTML page (`assets/report.Rmd`, rendered with RMarkdown, process REPORT).
Open it first: it shows the run from design to pathways and links nothing outside itself.

| Path | What it is |
|---|---|
| `report/report.html` | run name, Nextflow version and command line; samplesheet; design and contrasts; QC table (fastp reads kept, Q30, Salmon mapping rate and library type, with LOW flags at the soft gates); PCA; DESeq2 summary; a volcano plot per contrast with known genes labelled; top 15 genes; top 10 fgsea sets; all software versions |

`--report_genes` (comma-separated gene names) chooses the labelled genes on the volcano;
the test profile labels FKBP5, TSC22D3, DUSP1, KLF15, PER1 and ZBTB16.
Not set = the 10 genes with the smallest `padj`.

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
DESEQ2_DE:
  bioconductor-apeglm: "1.32.0"
  bioconductor-deseq2: "1.50.2"
  r-base: "4.5.3"
FASTP:
  fastp: "1.4.0"
FASTQC_RAW:
  fastqc: "0.12.1"
FASTQC_TRIMMED:
  fastqc: "0.12.1"
FGSEA:
  bioconductor-fgsea: "1.36.2"
  r-base: "4.5.3"
MULTIQC:
  multiqc: "1.35"
REPORT:
  r-base: "4.5.3"
  r-rmarkdown: "2.31"
SALMON_INDEX:
  salmon: "2.12.0"
SALMON_QUANT:
  salmon: "2.12.0"
TX2GENE:
  python: "3.14.3"
TXIMPORT:
  bioconductor-tximport: "1.38.2"
  r-base: "4.5.3"
Workflow:
  Nextflow: "26.10.7"
  rnaseq-flow: "0.1.0dev"
```
