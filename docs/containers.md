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

Notes
- `SALMON_INDEX` and `SALMON_QUANT` use the **same** image: a Salmon index must be read by the version that built it.
- The versions in the table are the ones the tools report at run time (see `pipeline_info/software_versions.yml`, [output.md](output.md#pipeline_info)).
- To change a tool version: pick the new BioContainers tag, look up its digest
  (`docker pull <image:tag>` then `docker inspect --format '{{index .RepoDigests 0}}' <image:tag>`),
  update `main.nf` and `environment.yml` together, and re-run the module's nf-test.
- The R image for tximeta/DESeq2/fgsea is added in M3 (task M3-T01).
