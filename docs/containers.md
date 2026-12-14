# rnaseq-flow — containers

One process = one tool = one container. Every image is pinned by its `@sha256:` digest, never by a tag alone
and never `:latest`: a tag can be moved to a new image, a digest cannot, so the same digest always runs the same code.
The image is written in each module's `main.nf` (`container`), and the matching Bioconda package in its `environment.yml`.

| Tool | Version | Used by | Image (BioContainers, quay.io) |
|---|---|---|---|
| FastQC | 0.12.1 | `FASTQC` (`FASTQC_RAW`, `FASTQC_TRIMMED`) | `quay.io/biocontainers/fastqc:0.12.1--hdfd78af_0@sha256:e194048df39c3145d9b4e0a14f4da20b59d59250465b6f2a9cb698445fd45900` |
| fastp | 1.4.0 | `FASTP` | `quay.io/biocontainers/fastp:1.4.0--h43da1c4_0@sha256:7dcc9e128315636a3c471a82617ca7a103e823cc22d65beb28794d06c1920e1d` |
| Salmon | 2.12.0 | `SALMON_INDEX`, `SALMON_QUANT` | `quay.io/biocontainers/salmon:2.12.0--hfa8f182_0@sha256:0f5eb358716367b622cc6e090cf6bd1fbb4f119944b5cafd8027aeb8a3c986a7` |
| MultiQC | 1.35 | `MULTIQC` | `quay.io/biocontainers/multiqc:1.35--pyhdfd78af_2@sha256:ceace1ca5329886d92600c225d34a523020c163b1599403e44c8d895d2dfb2a2` |
| Python | 3.14.3 | `TX2GENE`, `CAT_FASTA`, `REFERENCE_MANIFEST` (run `bin/make_tx2gene.py`, `bin/cat_fasta.py`, `bin/reference_manifest.py`; standard library only) | `quay.io/biocontainers/python:3.14@sha256:731ea7125be7a9aa1dcf41f02994b5768e4bf9677a25a9506b756dd015645c69` |

## R image (Seqera Containers)

No BioContainers image has DESeq2, apeglm, fgsea and tximport together, so one image was built once by
[Seqera Containers](https://seqera.io/containers/) (Wave, conda → docker, `linux/amd64`, `freeze: true`),
from the package list in `modules/local/deseq2/environment.yml`. Build `bd-303a4f7245d45901_1`, 2026-12-11, 217 s, about 2.5 GB.
It is shared by `TXIMPORT`, `DESEQ2_DE` and `FGSEA` (one image, as with Salmon: the same R and Bioconductor versions throughout).

Image: `community.wave.seqera.io/library/bioconductor-deseq2_bioconductor-apeglm_bioconductor-fgsea_bioconductor-tximport_pruned:303a4f7245d45901@sha256:dad57d36113d07851506a5f07bd0bd0fbfeee1a7ef290320b52881b36bdf6a5c`

| Package | Version | Channel |
|---|---|---|
| R | 4.5.3 | conda-forge |
| DESeq2 | 1.50.2 | bioconda |
| apeglm | 1.32.0 | bioconda |
| fgsea | 1.36.2 | bioconda |
| tximport | 1.38.2 | bioconda |
| yaml | 2.3.12 | conda-forge |
| ggplot2 | 4.0.5 | conda-forge |
| pheatmap | 1.0.13 | conda-forge |

- Versions are the ones `packageVersion()` reports inside the pinned image.
- Not included on purpose: tximeta (tximport plus our own tx2gene table is enough) and msigdbr (it downloads gene sets at run time; see below).
- To change a version: edit `environment.yml`, request a new Seqera build
  (`curl -X POST https://wave.seqera.io/v1alpha2/container` with the package list, `"freeze":true`, `"format":"docker"`),
  pull it, read the digest with `docker inspect --format '{{index .RepoDigests 0}}' <image:tag>`, then update this table and every module that uses it.

Notes
- `SALMON_INDEX` and `SALMON_QUANT` use the **same** image: a Salmon index must be read by the version that built it.
- The versions in the table are the ones the tools report at run time (see `pipeline_info/software_versions.yml`, [output.md](output.md#pipeline_info)).
- To change a tool version: pick the new BioContainers tag, look up its digest
  (`docker pull <image:tag>` then `docker inspect --format '{{index .RepoDigests 0}}' <image:tag>`),
  update `main.nf` and `environment.yml` together, and re-run the module's nf-test.

## Report image (rocker, Docker Hub)

`REPORT` renders `assets/report.Rmd` (RMarkdown) into one self-contained `report.html`. It needs R with rmarkdown,
knitr, ggplot2, yaml, jsonlite **and pandoc**; the shared R image has no rmarkdown or pandoc, and the BioContainers
`r-rmarkdown` image is from R 3.3. [rocker/verse](https://rocker-project.org/images/versioned/rstudio.html) has all of them,
on the same R (4.5.3) as the shared R image, so no new image had to be built.

Image: `docker.io/rocker/verse:4.5.3@sha256:f8aeedaef2a3fd37268ca2546b986c9e2bc219525994acf9c21f0fd5716fdcfd` (about 1.4 GB compressed)

| Package | Version |
|---|---|
| R | 4.5.3 |
| rmarkdown | 2.31 |
| knitr | 1.51 |
| ggplot2 | 4.0.3 |
| yaml | 2.3.12 |
| jsonlite | 2.0.0 |
| pandoc | 3.13 |

- Versions are the ones `packageVersion()` and `rmarkdown::pandoc_version()` report inside the pinned image.
  `modules/local/report/environment.yml` lists the same versions for conda.
- `REPORT` is the one module whose versions do not go to the `versions` topic: it reads `software_versions.yml`,
  which is built from that topic, so `main.nf` adds its rows to the file afterwards.

## Gene sets (stored in the repo, never downloaded at run time)

| File | Collection | Version | Source URL | md5 | Licence |
|---|---|---|---|---|---|
| `assets/h.all.v2026.2.Hs.symbols.gmt` | MSigDB Hallmark (H), human gene symbols, 50 sets | v2026.2.Hs | https://data.broadinstitute.org/gsea-msigdb/msigdb/release/2026.2.Hs/h.all.v2026.2.Hs.symbols.gmt | `c945afd59d949398471c8768fe4d41b0` | CC BY 4.0 ([MSigDB licence terms](https://www.gsea-msigdb.org/gsea/msigdb_license_terms.jsp)) |

- `FGSEA` reads this file with `fgsea::gmtPathways()`. No msigdbr and no internet are needed.
- Cite MSigDB (Liberzon et al. 2015, *Cell Systems*) when the results are used. Check the file with `md5sum assets/h.all.*.gmt`.
- To update it: download the new `h.all.<version>.Hs.symbols.gmt` from the release folder above,
  keep the version in the file name, update this table (version, URL, md5) and re-run the FGSEA test.

## Validation image (Seqera Containers, not used by the pipeline)

`analysis/validation/airway_compare.R` ([validation.md](validation.md)) needs DESeq2 plus the Bioconductor
`airway` data package. The pipeline's R image has no `airway`, so a second image was built once by Seqera Containers
(`freeze: true`, `linux/amd64`) from `analysis/validation/environment.yml`. Build `bd-fc5e92fdfa686572_1`, 2026-12-12, 261 s.
DESeq2 is the same version as in the pipeline image.

Image: `community.wave.seqera.io/library/bioconductor-deseq2_bioconductor-airway:fc5e92fdfa686572@sha256:8f3cddd1516867e4ca11fb360d5c2aeca7fd939c66ffeba490c6b0fd69bfc4b8`

| Package | Version | Channel |
|---|---|---|
| R | 4.5.3 | conda-forge |
| DESeq2 | 1.50.2 | bioconda |
| airway | 1.30.0 | bioconda |
