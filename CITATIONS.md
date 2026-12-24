# Citations

If you use rnaseq-flow, please cite the tools and data below. Each DOI was checked on Crossref
(DataCite for Bioconductor and Zenodo DOIs) on 2026-12-22: title, first author and year match.
Tools without a paper are cited by their official page.
Versions are the ones the pipeline runs (see [docs/containers.md](docs/containers.md)).

## Workflow and testing

- **Nextflow** (26.04.0 or newer)
  Di Tommaso P, et al. Nextflow enables reproducible computational workflows. *Nature Biotechnology* 35, 316–319 (2017).
  https://doi.org/10.1038/nbt.3820
- **nf-test**
  Forer L, Schönherr S. Improving the reliability, quality, and maintainability of bioinformatics pipelines with nf-test.
  *GigaScience* 14, giaf130 (2025). https://doi.org/10.1093/gigascience/giaf130
- **nf-schema** (3.1.0): samplesheet and parameter checks. No paper. https://github.com/nextflow-io/nf-schema
- **nf-core** (the pipeline follows some of its conventions; it is not an nf-core pipeline)
  Ewels PA, et al. The nf-core framework for community-curated bioinformatics pipelines.
  *Nature Biotechnology* 38, 276–278 (2020). https://doi.org/10.1038/s41587-020-0439-x

## Tools in the pipeline

- **FastQC** (0.12.1). No paper. Andrews S. FastQC: a quality control tool for high throughput sequence data.
  https://www.bioinformatics.babraham.ac.uk/projects/fastqc/
- **fastp** (1.4.0)
  Chen S, et al. fastp: an ultra-fast all-in-one FASTQ preprocessor. *Bioinformatics* 34(17), i884–i890 (2018).
  https://doi.org/10.1093/bioinformatics/bty560
  Chen S. Ultrafast one-pass FASTQ data preprocessing, quality control, and deduplication using fastp.
  *iMeta* 2(2), e107 (2023). https://doi.org/10.1002/imt2.107
- **Salmon** (2.12.0)
  Patro R, et al. Salmon provides fast and bias-aware quantification of transcript expression.
  *Nature Methods* 14, 417–419 (2017). https://doi.org/10.1038/nmeth.4197
- **Salmon decoy-aware index** (selective alignment with genome decoys)
  Srivastava A, et al. Alignment and mapping methodology influence transcript abundance estimation.
  *Genome Biology* 21, 239 (2020). https://doi.org/10.1186/s13059-020-02151-8
- **MultiQC** (1.35)
  Ewels P, et al. MultiQC: summarize analysis results for multiple tools and samples in a single report.
  *Bioinformatics* 32(19), 3047–3048 (2016). https://doi.org/10.1093/bioinformatics/btw354
- **Python** (3.14.3): `bin/make_tx2gene.py`, `bin/cat_fasta.py`, `bin/reference_manifest.py`. https://www.python.org/

## R and R packages used for the results

- **R** (4.5.3). R Core Team. R: A language and environment for statistical computing. https://www.r-project.org/
- **tximport** (1.38.2)
  Soneson C, Love MI, Robinson MD. Differential analyses for RNA-seq: transcript-level estimates improve gene-level inferences.
  *F1000Research* 4, 1521 (2016, version 2). https://doi.org/10.12688/f1000research.7563.2
- **DESeq2** (1.50.2)
  Love MI, Huber W, Anders S. Moderated estimation of fold change and dispersion for RNA-seq data with DESeq2.
  *Genome Biology* 15, 550 (2014). https://doi.org/10.1186/s13059-014-0550-8
- **apeglm** (1.32.0): log2 fold-change shrinkage
  Zhu A, Ibrahim JG, Love MI. Heavy-tailed prior distributions for sequence count data: removing the noise and
  preserving large differences. *Bioinformatics* 35(12), 2084–2092 (2019). https://doi.org/10.1093/bioinformatics/bty895
- **fgsea** (1.36.2)
  Korotkevich G, et al. Fast gene set enrichment analysis. *bioRxiv* 060012 (2016). https://doi.org/10.1101/060012
- **ggplot2** (4.0.5 in the pipeline R image; 4.0.3 in the report image): plots
  Wickham H. *ggplot2: Elegant Graphics for Data Analysis*. Springer (2016). https://doi.org/10.1007/978-3-319-24277-4
- **pheatmap** (1.0.13): sample-distance heatmap. https://cran.r-project.org/package=pheatmap
- **yaml** (2.3.12): reads the contrasts file. https://cran.r-project.org/package=yaml
- **rmarkdown** (2.31), **knitr** (1.51), **jsonlite** (2.0.0) and **pandoc** (3.13): the HTML report.
  https://cran.r-project.org/package=rmarkdown · https://cran.r-project.org/package=knitr ·
  https://cran.r-project.org/package=jsonlite · https://pandoc.org/

## Gene sets and reference

- **MSigDB Hallmark gene sets** (v2026.2.Hs, stored in `assets/`)
  Liberzon A, et al. The Molecular Signatures Database Hallmark Gene Set Collection.
  *Cell Systems* 1(6), 417–425 (2015). https://doi.org/10.1016/j.cels.2015.12.004
  Subramanian A, et al. Gene set enrichment analysis: a knowledge-based approach for interpreting genome-wide
  expression profiles. *PNAS* 102(43), 15545–15550 (2005). https://doi.org/10.1073/pnas.0506580102
- **MSigDB licence** (read 2026-12-22 at https://www.gsea-msigdb.org/gsea/msigdb_license_terms.jsp):
  MSigDB v6.0 to v7.5.1 and v2022.1 and later are under the
  [Creative Commons Attribution 4.0 International licence](https://creativecommons.org/licenses/by/4.0/),
  copyright Broad Institute, Inc., Massachusetts Institute of Technology, and Regents of the University of California.
  So the gene sets may be shared and reused with attribution (cite the papers above).
  Extra restrictions apply only to some C2 sets (KEGG, BioCarta); the Hallmark (H) collection used here is not among them.
- **GENCODE** (human release 50: transcripts, GTF; GRCh38 primary assembly for the decoys)
  Mudge JM, et al. GENCODE 2025: reference gene annotation for human and mouse.
  *Nucleic Acids Research* 53(D1), D966–D975 (2025). https://doi.org/10.1093/nar/gkae1078
  Release page: https://www.gencodegenes.org/human/release_50.html

## Data

- **Dataset A: airway** (GEO [GSE52778](https://www.ncbi.nlm.nih.gov/geo/query/acc.cgi?acc=GSE52778); the 8 runs SRR1039508–SRR1039521 from ENA)
  Himes BE, et al. RNA-Seq transcriptome profiling identifies CRISPLD2 as a glucocorticoid responsive gene that
  modulates cytokine function in airway smooth muscle cells. *PLoS ONE* 9(6), e99625 (2014).
  https://doi.org/10.1371/journal.pone.0099625
- **airway Bioconductor package** (1.30.0): the independent counts used in `docs/validation.md`
  Love M. airway: RangedSummarizedExperiment for RNA-Seq in airway smooth muscle cells. Bioconductor.
  https://doi.org/10.18129/B9.bioc.airway

## Comparison pipeline

- **nf-core/rnaseq** (3.28.0): secondary check in `docs/validation.md`
  Zenodo record of the nf-core/rnaseq releases: https://doi.org/10.5281/zenodo.1400710 · https://nf-co.re/rnaseq/3.28.0/

## Containers and packaging

- **BioContainers** (most tool images)
  da Veiga Leprevost F, et al. BioContainers: an open-source and community-driven framework for software standardization.
  *Bioinformatics* 33(16), 2580–2582 (2017). https://doi.org/10.1093/bioinformatics/btx192
- **Bioconda** (the packages behind the BioContainers and Seqera images)
  Grüning B, Dale R, Sjödin A, Chapman BA, Rowe J, Tomkins-Tinch CH, Valieris R, Köster J; The Bioconda Team. Bioconda: sustainable and comprehensive software distribution for the life sciences.
  *Nature Methods* 15, 475–476 (2018). https://doi.org/10.1038/s41592-018-0046-7
- **Seqera Containers** (the shared R image and the validation image). No paper. https://seqera.io/containers/
- **Rocker** (`rocker/verse` report image)
  Boettiger C, Eddelbuettel D. An introduction to Rocker: Docker containers for R. *The R Journal* 9(2), 527 (2017).
  https://doi.org/10.32614/RJ-2017-065
- **Docker**: https://www.docker.com/
- **Singularity / Apptainer** (the `singularity` profile; it exists but has not been run)
  Kurtzer GM, Sochat V, Bauer MW. Singularity: scientific containers for mobility of compute.
  *PLoS ONE* 12(5), e0177459 (2017). https://doi.org/10.1371/journal.pone.0177459
