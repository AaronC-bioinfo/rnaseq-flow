/*
 * QUANT_AND_DE — from Salmon transcript estimates to genes, DE and pathways.
 *
 *   TX2GENE → TXIMPORT → DESEQ2_DE → FGSEA
 *
 * 1. TX2GENE reads the transcripts FASTA headers (the same file SALMON_INDEX indexed),
 *    so the transcript IDs match quant.sf exactly.
 * 2. TXIMPORT sums every sample's quant.sf into one gene table (all samples in one task).
 * 3. DESEQ2_DE fits the design and writes one table per contrast.
 * 4. FGSEA ranks genes by the DESeq2 Wald stat and tests the gene sets.
 * If `contrasts` is an empty channel, steps 3 and 4 do not run: gene counts only.
 */

include { TX2GENE   } from '../../../modules/local/tx2gene'
include { TXIMPORT  } from '../../../modules/local/tximport'
include { DESEQ2_DE } from '../../../modules/local/deseq2'
include { FGSEA     } from '../../../modules/local/fgsea'

workflow QUANT_AND_DE {

    take:
    quant            // channel: [ meta, quant_dir ], one per sample (SALMON_QUANT.out.results)
    transcript_fasta // path: transcripts FASTA with GENCODE headers
    samplesheet      // path: CSV with a 'sample' column and the design covariates
    contrasts        // channel: contrasts YAML; empty channel = skip DESEQ2_DE and FGSEA
    gene_sets        // path: GMT of gene symbols, e.g. assets/h.all.v2026.2.Hs.symbols.gmt
    design           // val: DESeq2 design formula, e.g. '~ donor + condition'
    alpha            // val: FDR level for DESeq2 and the fgsea summary, e.g. 0.05
    lfc_threshold    // val: log2 fold-change threshold for the Wald test, e.g. 0
    fgsea_min_size   // val: smallest gene set to test, e.g. 15
    fgsea_max_size   // val: largest gene set to test, e.g. 500

    main:
    TX2GENE(transcript_fasta)

    // One TXIMPORT task for all samples: wait for every quant folder, then pass the list.
    // The folder name is the sample name, and tximport.R sorts them, so the order the
    // samples finish in does not matter.
    TXIMPORT(
        quant.map { _meta, dir -> dir }.collect(),
        TX2GENE.out.tsv
    )

    DESEQ2_DE(
        TXIMPORT.out.rds,
        samplesheet,
        contrasts,
        TX2GENE.out.tsv,
        design,
        alpha,
        lfc_threshold
    )

    FGSEA(
        DESEQ2_DE.out.results,
        gene_sets,
        fgsea_min_size,
        fgsea_max_size,
        alpha
    )

    emit:
    tx2gene               = TX2GENE.out.tsv                   // path: tx2gene.tsv
    counts                = TXIMPORT.out.counts               // path: gene_counts.tsv
    tpm                   = TXIMPORT.out.tpm                  // path: gene_tpm.tsv
    counts_length_scaled  = TXIMPORT.out.counts_length_scaled // path: gene_counts_length_scaled.tsv
    lengths               = TXIMPORT.out.lengths              // path: gene_lengths.tsv
    rds                   = TXIMPORT.out.rds                  // path: tximport.rds
    rds_length_scaled     = TXIMPORT.out.rds_length_scaled    // path: tximport_length_scaled.rds
    de_results            = DESEQ2_DE.out.results             // path(s): <id>.deseq2_results.tsv
    de_summary            = DESEQ2_DE.out.summary             // path: deseq2_summary.tsv
    normalized_counts     = DESEQ2_DE.out.normalized_counts   // path: normalized_counts.tsv
    vst_counts            = DESEQ2_DE.out.vst_counts          // path: vst_counts.tsv
    pca                   = DESEQ2_DE.out.pca                 // path: pca.tsv
    pca_plots             = DESEQ2_DE.out.pca_plots           // path(s): pca_<variable>.png
    sample_distances      = DESEQ2_DE.out.sample_distances    // path: sample_distances.tsv
    sample_distances_plot = DESEQ2_DE.out.sample_distances_plot // path: sample_distances.png
    dds                   = DESEQ2_DE.out.dds                 // path: deseq2_dds.rds
    fgsea_results         = FGSEA.out.results                 // path(s): <id>.fgsea.tsv
    fgsea_plots           = FGSEA.out.plots                   // path(s): <id>.fgsea.png
    fgsea_summary         = FGSEA.out.summary                 // path: fgsea_summary.tsv
}
