process DESEQ2_DE {
    tag "${contrasts.baseName}"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    // The shared R image (DESeq2, apeglm, fgsea, tximport, ...), see docs/containers.md.
    container "community.wave.seqera.io/library/bioconductor-deseq2_bioconductor-apeglm_bioconductor-fgsea_bioconductor-tximport_pruned:303a4f7245d45901@sha256:dad57d36113d07851506a5f07bd0bd0fbfeee1a7ef290320b52881b36bdf6a5c"

    input:
    path txi_rds        // tximport.rds from TXIMPORT (countsFromAbundance = "no")
    path samplesheet    // CSV with a 'sample' column and the covariates used in the design
    path contrasts      // YAML: contrasts list of id, variable, target, reference
    path gene_names     // TSV with gene_id and gene_name (the TX2GENE table)
    val design          // DESeq2 design formula, e.g. '~ donor + condition'
    val alpha           // FDR level, e.g. 0.05
    val lfc_threshold   // log2 fold-change threshold for the Wald test, e.g. 0

    output:
    path "*.deseq2_results.tsv", emit: results
    path "deseq2_summary.tsv", emit: summary
    path "normalized_counts.tsv", emit: normalized_counts
    path "vst_counts.tsv", emit: vst_counts
    path "pca.tsv", emit: pca
    path "pca_*.png", emit: pca_plots
    path "sample_distances.tsv", emit: sample_distances
    path "sample_distances.png", emit: sample_distances_plot
    path "deseq2_dds.rds", emit: dds
    tuple val("${task.process}"), val('r-base'), eval("Rscript -e 'cat(as.character(getRversion()))'"), emit: versions_r, topic: versions
    tuple val("${task.process}"), val('bioconductor-deseq2'), eval("Rscript -e 'cat(as.character(packageVersion(\"DESeq2\")))'"), emit: versions_deseq2, topic: versions
    tuple val("${task.process}"), val('bioconductor-apeglm'), eval("Rscript -e 'cat(as.character(packageVersion(\"apeglm\")))'"), emit: versions_apeglm, topic: versions

    script:
    def args = task.ext.args ?: ''
    // deseq2_de.R lives in the pipeline's bin/ folder; Nextflow puts bin/ on the PATH.
    // It pre-filters genes, runs DESeq(), writes one table per contrast (unshrunken Wald
    // p-values plus apeglm-shrunken log2FC), and makes the VST, PCA and sample-distance QC.
    """
    deseq2_de.R \\
        --txi ${txi_rds} \\
        --samplesheet ${samplesheet} \\
        --contrasts ${contrasts} \\
        --gene_names ${gene_names} \\
        --design '${design}' \\
        --alpha ${alpha} \\
        --lfc_threshold ${lfc_threshold} \\
        --outdir . \\
        ${args}
    """

    stub:
    """
    printf 'gene_id\\tgene_name\\tbaseMean\\tlog2FoldChange\\tlfcSE\\tstat\\tlog2FoldChange_shrunk\\tlfcSE_shrunk\\tpvalue\\tpadj\\n' > stub.deseq2_results.tsv
    printf 'contrast\\n' > deseq2_summary.tsv
    for f in normalized_counts vst_counts; do
        printf 'gene_id\\tgene_name\\n' > \$f.tsv
    done
    printf 'sample\\n' > pca.tsv
    printf 'sample\\n' > sample_distances.tsv
    touch pca_stub.png sample_distances.png deseq2_dds.rds
    """
}
