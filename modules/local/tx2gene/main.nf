process TX2GENE {
    tag "${transcript_fasta.name}"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "quay.io/biocontainers/python:3.14@sha256:731ea7125be7a9aa1dcf41f02994b5768e4bf9677a25a9506b756dd015645c69"

    input:
    path transcript_fasta

    output:
    path "tx2gene.tsv", emit: tsv
    tuple val("${task.process}"), val('python'), eval('python --version 2>&1 | sed "s/^Python //"'), emit: versions_python, topic: versions

    script:
    def args = task.ext.args ?: ''
    // make_tx2gene.py lives in the pipeline's bin/ folder; Nextflow puts bin/ on the PATH.
    // It reads only the FASTA headers, so it works on the same file SALMON_INDEX indexed,
    // and its transcript IDs match quant.sf (field 1 of each GENCODE header).
    """
    make_tx2gene.py \\
        ${transcript_fasta} \\
        --output tx2gene.tsv \\
        ${args}
    """

    stub:
    """
    printf 'transcript_id\\tgene_id\\tgene_name\\n' > tx2gene.tsv
    """
}
