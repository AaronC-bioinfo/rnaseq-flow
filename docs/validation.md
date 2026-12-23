# rnaseq-flow — validation

## 1. Dataset A against the Bioconductor `airway` package (M4-T07)

**Question:** does the full laptop run on Dataset A (8 airway samples, Himes et al. 2014, GSE52778)
give the same dexamethasone response as the reference counts that ship with the Bioconductor
[`airway`](https://bioconductor.org/packages/airway/) package?

### Targets (written down before the comparison was run)

| # | Check | Pass mark |
|---|---|---|
| 1 | Spearman ρ of log2FoldChange, genes with baseMean > 10 in both analyses | **ρ > 0.9** |
| 2 | Known glucocorticoid-response genes (FKBP5, TSC22D3, DUSP1, KLF15, PER1, ZBTB16, CRISPLD2) | significant (padj < 0.05) and up in both |
| – | Jaccard index of the significant gene sets (padj < 0.05) | reported, no pass mark |

The two analyses differ on purpose in everything upstream of DESeq2, so ρ = 1 is not expected:

| | rnaseq-flow (`results/`) | `airway` package |
|---|---|---|
| Reads | 8 runs, `_1/_2` pairs only (from ENA), trimmed by fastp | same 8 runs, paired-end, untrimmed |
| Reference | GENCODE 50 (Ensembl 116, GRCh38), transcripts only, no decoys | Ensembl 75 (GRCh37.p13) |
| Quantification | Salmon (selective alignment) → tximport, gene-length offsets | STAR → `summarizeOverlaps(mode = "Union", singleEnd = FALSE, ignore.strand = TRUE, fragments = TRUE)` gene counts, as the airway vignette states |
| Model | DESeq2 `~ donor + condition`, Wald test | DESeq2 `~ cell + dex`, Wald test (same model) |
| Pre-filter | ≥ 10 counts in ≥ 4 samples | the same, re-applied here |

### Method (`analysis/validation/airway_compare.R`)
1. Read `results/deseq2/dex_vs_untreated.deseq2_results.tsv` and strip the version from the gene ID
   (`ENSG00000109906.17` → `ENSG00000109906`).
2. Load `data(airway)`, set `untrt` as reference, apply the same pre-filter as `bin/deseq2_de.R`,
   run `DESeq()` with `~ cell + dex` and take `results(name = "dex_trt_vs_untrt", alpha = 0.05)`.
3. Match genes on the Ensembl ID without version. Compare unshrunken log2FoldChange.
4. Significant sets are compared only on genes that have a padj in both analyses.

Run it (pinned image, see [containers.md](containers.md#validation-image)):

```bash
docker run --rm -u $(id -u):$(id -g) -v "$PWD":"$PWD" -w "$PWD" \
  community.wave.seqera.io/library/bioconductor-deseq2_bioconductor-airway:fc5e92fdfa686572@sha256:8f3cddd1516867e4ca11fb360d5c2aeca7fd939c66ffeba490c6b0fd69bfc4b8 \
  Rscript analysis/validation/airway_compare.R \
    --results results/deseq2/dex_vs_untreated.deseq2_results.tsv \
    --outdir analysis/validation/output
```

Run on 2026-12-12 with R 4.5.3, DESeq2 1.50.2, airway 1.30.0, on the `results/` of the M4-T06 laptop run
(exit 0, 39 tasks, 1h03m). Outputs: `analysis/validation/output/airway_compare_summary.tsv`,
`airway_compare_known_genes.tsv`, `airway_compare_log2fc.png`.

### Results

**Both targets are met.**

| Check | Result | Target | Pass |
|---|---|---|---|
| Spearman ρ of log2FC (13,897 genes, baseMean > 10 in both) | **0.927** | > 0.9 | yes |
| Known genes significant and up in both | **7/7** | 7/7 | yes |
| Jaccard index of significant sets (padj < 0.05, 13,581 genes with padj in both) | **0.737** | reported only | – |

Gene counts

| | Number |
|---|---|
| Genes tested by rnaseq-flow (after pre-filter) | 17,624 |
| Genes in the airway object / tested after the same pre-filter | 63,677 / 16,139 |
| Genes matched on Ensembl ID (no version) | 14,054 |
| … with baseMean > 10 in both | 13,897 |
| … with padj in both | 13,581 |

Other agreement measures (same 13,897 genes unless stated)

| Measure | Value |
|---|---|
| Pearson r of log2FC | 0.932 |
| Spearman ρ of baseMean | 0.959 |
| Significant in rnaseq-flow / airway / both (on the 13,581 genes) | 3,548 / 3,853 / 3,140 |
| Genes significant in both that go the same direction | 99.97 % (1 gene of 3,140 differs) |

Known glucocorticoid-response genes (rank = position when all tested genes are sorted by padj)

| Gene | log2FC ours | padj ours | rank ours | log2FC airway | padj airway | rank airway |
|---|---|---|---|---|---|---|
| ZBTB16 | 6.08 | 4.5e-155 | 1 | 7.35 | 2.7e-40 | 72 |
| DUSP1 | 2.96 | 1.7e-126 | 3 | 2.94 | 1.3e-124 | 3 |
| PER1 | 3.05 | 9.2e-78 | 15 | 3.19 | 1.9e-81 | 13 |
| KLF15 | 4.47 | 3.5e-69 | 20 | 4.46 | 7.8e-78 | 16 |
| CRISPLD2 | 2.60 | 3.7e-39 | 69 | 2.63 | 1.6e-45 | 58 |
| FKBP5 | 4.00 | 9.1e-28 | 135 | 4.04 | 7.4e-26 | 144 |
| TSC22D3 | 3.20 | 1.8e-18 | 239 | 3.19 | 3.2e-19 | 247 |

![log2FC rnaseq-flow vs airway](../analysis/validation/output/airway_compare_log2fc.png)

### What this means
- The two analyses share only the reads and the DESeq2 model; aligner, counting, genome build and annotation
  (12 years and 41 Ensembl releases apart) all differ. They still agree closely on fold changes (ρ 0.927) and on which genes change.
- 6 of 7 known genes have almost the same log2FC (within 0.15) and a similar rank.
- ZBTB16 is the exception: it is up in both and the most significant gene in ours, but its log2FC is 6.08 here
  vs 7.35 in airway. ZBTB16 is barely expressed in untreated cells (14–63 normalized counts here, vs 1,029–2,759
  with dex), so its fold change rests on a few counts in the reference group and moves with how those few reads are assigned. Not checked further here.
- The genes significant in only one analysis are where small count differences push padj across 0.05;
  the significant-in-both set agrees on direction for 3,139 of 3,140 genes.
- The comparison against nf-core/rnaseq is section 2 (M4-T08).

## 2. Dataset A against nf-core/rnaseq 3.28.0 (M4-T08, secondary check)

**Question:** does our wiring match nf-core/rnaseq's Salmon mode (`--skip_alignment --pseudo_aligner salmon`)
on the same reads and the same reference? Both sides use Salmon, so this checks the wiring
(trimming, Salmon options, tximport, DESeq2 set-up), not the biology; section 1 covers the biology.

### Targets (written down before the comparison was run)

| # | Check | Pass mark |
|---|---|---|
| 1 | Spearman ρ of log2FoldChange, genes with baseMean > 10 in both | **ρ > 0.98** |
| 2 | Known glucocorticoid-response genes (FKBP5, TSC22D3, DUSP1, KLF15, PER1, ZBTB16, CRISPLD2) | significant (padj < 0.05) and up in both, **7/7** |
| 3 | Jaccard index of the significant gene sets (padj < 0.05, genes with padj in both) | **≥ 0.85** |

### Method
**nf-core run.** nf-core/rnaseq 3.28.0 (commit f24c6c0e94), `-profile docker`, run by hand on the laptop on
2026-12-13 (75 tasks, last attempt finished normally) with the files in `analysis/validation/nfcore/`:
the same 8 FASTQ pairs (`samplesheet_nfcore.csv`, strandedness `auto`), the same reference
(`gencode.v50.transcripts.chr.fa.gz` + `gencode.v50.annotation.gtf.gz`, `--gencode`, no genome, so a
transcriptome-only index with no decoys, like ours), `--trimmer fastp --skip_alignment --pseudo_aligner salmon`,
`--extra_salmon_index_args '--ramLimit 5'` and tasks capped at 8 CPUs / 6 GB (`nfcore_laptop.config`).
`run_nfcore.sh` starts Nextflow from `analysis/validation/nfcore/` so our own `nextflow.config` is not
merged into nf-core's. `--gene_bed` (made by `make_gene_bed.sh`) skips EAUTILS_GTF2BED, which ran out of
memory twice; the BED only feeds RSeQC, which does not run with `--skip_alignment`.
After the 2026-12-13 run, the absolute paths in `samplesheet_nfcore.csv` and `nfcore_params.yaml` were made relative to
`analysis/validation/nfcore/` (checked with `run_nfcore.sh -preview`); nothing else changed.

**Same DE step on both sides** (`analysis/validation/nfcore_compare.sh`). nf-core's per-sample
`results_nfcore/salmon/<sample>/quant.sf` go through **our** `bin/tximport.R` and `bin/deseq2_de.R`, unchanged,
in our pinned R image (the TXIMPORT / DESEQ2_DE image, R 4.5.3, DESeq2 1.50.2), with the test_full settings:
our tx2gene table (same GTF), `~ donor + condition`, contrast `dex_vs_untreated`, alpha 0.05, lfc threshold 0,
pre-filter ≥ 10 counts in ≥ 4 samples. nf-core's own merged tables and DESeq2 QC are not used. So everything
from tximport on is identical, and only the steps up to Salmon differ:

| | rnaseq-flow (`results/`) | nf-core/rnaseq 3.28.0 (`results_nfcore/`) |
|---|---|---|
| fastp | 1.4.0: `--detect_adapter_for_pe --cut_front --cut_tail` | 1.4.0: `--detect_adapter_for_pe` (no sliding-window quality trimming) |
| Salmon index | 2.12.0: `-k 31 --gencode --ramLimit 5`, no decoys | 2.11.0: `-k 31 --gencode --ramLimit 5`, no decoys |
| Salmon quant | 2.12.0: `--libType A --validateMappings --gcBias --seqBias` | 2.11.0: `--libType=IU` (set after its own strandedness check on a subsample), `--geneMap`, no bias correction |
| Transcripts quantified | 642,692 | 642,692 (the same set) |

(`--validateMappings` is Salmon's default since 1.0, so it is not a real difference.) Commands from the
`.command.sh` files in `work/` and `work_nfcore/` for SRR1039508; versions from each run's versions file.

**Comparison** (`analysis/validation/nfcore_compare.R`): genes matched on the full GENCODE gene ID with
version; unshrunken log2FoldChange; ρ on genes with baseMean > 10 in both; significant sets compared only on
genes with a padj in both; rank = position by padj among all tested genes.

```bash
bash analysis/validation/nfcore_compare.sh   # from the repo root, after both runs
```

Outputs in `analysis/validation/output/`: `nfcore_compare_summary.tsv`, `nfcore_compare_known_genes.tsv`,
`nfcore_compare_top_diff.tsv`, `nfcore_compare_qc.tsv`, `nfcore_compare_log2fc.png`. A second run from
`quant.sf` gave byte-identical outputs (all 5 files and all 10 tximport / DESeq2 tables).

### Results

**All three targets are met; target 1 only just.**

| # | Check | Result | Target | Pass |
|---|---|---|---|---|
| 1 | Spearman ρ of log2FC (17,038 genes, baseMean > 10 in both) | **0.9804** | > 0.98 | yes (narrow) |
| 2 | Known genes significant and up in both | **7/7** | 7/7 | yes |
| 3 | Jaccard index of significant sets (15,894 genes with padj in both) | **0.878** | ≥ 0.85 | yes |

Gene counts

| | Number |
|---|---|
| Genes after tximport, both sides (same IDs, same order) | 78,292 |
| Genes tested (after pre-filter), ours / nf-core | 17,624 / 17,562 |
| Matched on full GENCODE ID | 17,446 (178 only ours, 116 only nf-core: pre-filter edge, not ID mismatches) |
| … with baseMean > 10 in both | 17,038 |
| … with padj in both | 15,894 |

Other agreement measures

| Measure | Value |
|---|---|
| Pearson r of log2FC (17,038 genes) | 0.961 |
| Spearman ρ of baseMean (17,038 genes) | 0.9994 |
| Significant ours / nf-core / both (15,894 genes) | 3,758 / 3,575 / 3,428 |
| Genes significant in both that go the same direction | 3,428 / 3,428 (100 %) |

Known glucocorticoid-response genes

| Gene | log2FC ours | padj ours | rank ours | log2FC nf-core | padj nf-core | rank nf-core |
|---|---|---|---|---|---|---|
| ZBTB16 | 6.08 | 4.5e-155 | 1 | 6.12 | 1.5e-159 | 1 |
| DUSP1 | 2.96 | 1.7e-126 | 3 | 2.97 | 1.1e-124 | 2 |
| PER1 | 3.05 | 9.2e-78 | 15 | 2.95 | 2.6e-76 | 16 |
| KLF15 | 4.47 | 3.5e-69 | 20 | 4.50 | 6.8e-81 | 15 |
| CRISPLD2 | 2.60 | 3.7e-39 | 69 | 2.61 | 1.4e-42 | 55 |
| FKBP5 | 4.00 | 9.1e-28 | 135 | 4.03 | 7.8e-26 | 134 |
| TSC22D3 | 3.20 | 1.8e-18 | 239 | 3.20 | 6.9e-18 | 245 |

The 10 genes with the largest log2FC difference (baseMean > 10 in both)

| Gene | baseMean ours / nf-core | log2FC ours | log2FC nf-core | Difference | padj ours | padj nf-core |
|---|---|---|---|---|---|---|
| ENSG00000285238.2 | 82.2 / 93.6 | −10.92 | −0.30 | −10.62 | 0.0069 | 0.96 |
| ENSG00000244255.5 | 18.1 / 35.1 | −6.06 | 0.76 | −6.82 | 0.20 | 0.81 |
| FOXD1-AS1 | 15.9 / 52.9 | 6.14 | 0.50 | 5.63 | 0.010 | 0.28 |
| IMPDH1P10 | 12.8 / 24.2 | −3.11 | 0.79 | −3.90 | NA | 0.42 |
| ITPRIPL2-AS1 | 51.6 / 96.0 | −3.58 | 0.27 | −3.85 | 0.20 | 0.69 |
| ENSG00000271741.1 | 29.4 / 56.7 | 4.18 | 0.63 | 3.55 | 0.39 | 0.41 |
| HERC3 (ENSG00000287542.1) | 26.9 / 34.2 | −3.09 | 0.45 | −3.54 | 0.23 | 0.92 |
| ENSG00000288927.3 | 67.6 / 49.3 | −1.16 | −4.66 | 3.49 | 0.59 | 0.046 |
| ENSG00000263620.1 | 36.4 / 24.1 | −0.56 | −3.40 | 2.84 | 0.40 | 0.11 |
| ZNF542P | 39.1 / 52.4 | −3.67 | −0.86 | −2.81 | 0.12 | 0.089 |

Per-sample Salmon QC (mapping rate from `aux_info/meta_info.json`; nf-core's values are the same in its
MultiQC `multiqc_general_stats.txt`; library type = the format Salmon detected / was given)

| Sample | Mapping % ours | Mapping % nf-core | Library type ours / nf-core | Strand bias ours / nf-core |
|---|---|---|---|---|
| SRR1039508 | 95.75 | 95.88 | IU / IU | 0.499 / 0.499 |
| SRR1039509 | 95.42 | 95.63 | IU / IU | 0.499 / 0.499 |
| SRR1039512 | 96.19 | 96.31 | IU / IU | 0.501 / 0.501 |
| SRR1039513 | 96.63 | 96.83 | IU / IU | 0.500 / 0.500 |
| SRR1039516 | 95.83 | 96.01 | IU / IU | 0.500 / 0.500 |
| SRR1039517 | 96.10 | 96.28 | IU / IU | 0.500 / 0.500 |
| SRR1039520 | 96.08 | 96.26 | IU / IU | 0.501 / 0.501 |
| SRR1039521 | 96.35 | 96.58 | IU / IU | 0.501 / 0.501 |

![log2FC rnaseq-flow vs nf-core/rnaseq](../analysis/validation/output/nfcore_compare_log2fc.png)

### What this means
- The wiring matches: same transcripts quantified, same 78,292 genes, the same library type (unstranded, IU)
  found in every sample, baseMean almost identical (ρ 0.9994), the 7 known genes within 0.1 log2FC
  with similar ranks, and no gene significant in both that goes opposite ways.
- Target 1 passes by a hair (0.9804 vs 0.98) and Pearson r is lower (0.961). Both come from a small
  number of low-to-moderate count genes. In the top-difference genes one run has 0 counts in some samples where the
  other has tens (e.g. ENSG00000285238: ours 97, 0, 243, 0, 126, 0, 0, 143; nf-core 103, 46, 254, 42, 130, 0, 0, 152),
  so the unshrunken log2FC jumps. This looks like Salmon's EM moving ambiguous reads between similar transcripts
  of different genes, which is sensitive to the bias models and the Salmon version.
- Three things differ upstream and were not separated here (that would need extra Salmon runs):
  Salmon 2.12.0 vs 2.11.0; our `--gcBias --seqBias` (nf-core uses none); our fastp `--cut_front --cut_tail`.
  nf-core's slightly higher mapping rates (+0.12 to +0.23 points) fit its lighter trimming, but this was not tested.
- The genes significant in only one run (330 ours, 147 nf-core) are where these small count differences push
  padj across 0.05; the Jaccard (0.878) is well above the airway comparison (0.737), as expected for Salmon vs Salmon.
