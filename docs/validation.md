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
- Not done here: the comparison against nf-core/rnaseq (M4-T08, needs Aaron).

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
To be filled in.

### Results
To be filled in.
