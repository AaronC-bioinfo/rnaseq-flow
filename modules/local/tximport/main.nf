process TXIMPORT {
    tag "${quants instanceof List ? quants.size() : 1} samples"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    // The shared R image (DESeq2, apeglm, fgsea, tximport, ...), see docs/containers.md.
    container "community.wave.seqera.io/library/bioconductor-deseq2_bioconductor-apeglm_bioconductor-fgsea_bioconductor-tximport_pruned:303a4f7245d45901@sha256:dad57d36113d07851506a5f07bd0bd0fbfeee1a7ef290320b52881b36bdf6a5c"

    input:
    path quants     // one Salmon quant folder per sample; the folder name is the sample name
    path tx2gene    // transcript_id, gene_id, gene_name (TX2GENE)

    output:
    path "gene_counts.tsv", emit: counts
    path "gene_tpm.tsv", emit: tpm
    path "gene_counts_length_scaled.tsv", emit: counts_length_scaled
    path "gene_lengths.tsv", emit: lengths
    path "tximport.rds", emit: rds
    path "tximport_length_scaled.rds", emit: rds_length_scaled
    tuple val("${task.process}"), val('r-base'), eval("Rscript -e 'cat(as.character(getRversion()))'"), emit: versions_r, topic: versions
    tuple val("${task.process}"), val('bioconductor-tximport'), eval("Rscript -e 'cat(as.character(packageVersion(\"tximport\")))'"), emit: versions_tximport, topic: versions

    script:
    def args = task.ext.args ?: ''
    def quant_list = quants instanceof List ? quants : [quants]
    // tximport.R lives in the pipeline's bin/ folder; Nextflow puts bin/ on the PATH.
    // It writes gene counts (countsFromAbundance "no", for DESeq2), TPM, length-scaled
    // counts and gene lengths as TSV, plus the tximport lists as RDS.
    """
    tximport.R \\
        --tx2gene ${tx2gene} \\
        --outdir . \\
        ${args} \\
        ${quant_list.join(' ')}
    """

    stub:
    """
    for f in gene_counts gene_tpm gene_counts_length_scaled gene_lengths; do
        printf 'gene_id\\tgene_name\\n' > \$f.tsv
    done
    touch tximport.rds tximport_length_scaled.rds
    """
}
