process FGSEA {
    tag "${gmt.baseName}"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    // The shared R image (DESeq2, apeglm, fgsea, tximport, ...), see docs/containers.md.
    container "community.wave.seqera.io/library/bioconductor-deseq2_bioconductor-apeglm_bioconductor-fgsea_bioconductor-tximport_pruned:303a4f7245d45901@sha256:dad57d36113d07851506a5f07bd0bd0fbfeee1a7ef290320b52881b36bdf6a5c"

    input:
    path de_results, arity: '1..*'   // one or more <id>.deseq2_results.tsv from DESEQ2_DE
    path gmt                         // gene sets as gene symbols, e.g. assets/h.all.v2026.2.Hs.symbols.gmt
    val min_size                     // smallest set to test (after matching to ranked genes), e.g. 15
    val max_size                     // largest set to test, e.g. 500
    val alpha                        // padj level for the summary and plot colours, e.g. 0.05

    output:
    path "*.fgsea.tsv", emit: results
    path "*.fgsea.png", emit: plots
    path "fgsea_summary.tsv", emit: summary
    tuple val("${task.process}"), val('r-base'), eval("Rscript -e 'cat(as.character(getRversion()))'"), emit: versions_r, topic: versions
    tuple val("${task.process}"), val('bioconductor-fgsea'), eval("Rscript -e 'cat(as.character(packageVersion(\"fgsea\")))'"), emit: versions_fgsea, topic: versions

    script:
    def args = task.ext.args ?: ''
    // fgsea.R lives in the pipeline's bin/ folder; Nextflow puts bin/ on the PATH.
    // It ranks genes by the DESeq2 Wald stat and runs fgseaMultilevel with a fixed seed
    // (--seed, default 42) in one process, so the p-values are the same on every run.
    """
    fgsea.R \\
        --results ${de_results.join(',')} \\
        --gmt ${gmt} \\
        --min_size ${min_size} \\
        --max_size ${max_size} \\
        --alpha ${alpha} \\
        --outdir . \\
        ${args}
    """

    stub:
    """
    printf 'pathway\\tsize\\tES\\tNES\\tpval\\tpadj\\tlog2err\\tleading_edge_size\\tleading_edge\\n' > stub.fgsea.tsv
    printf 'contrast\\n' > fgsea_summary.tsv
    touch stub.fgsea.png
    """
}
