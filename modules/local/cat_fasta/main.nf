process CAT_FASTA {
    tag "${prefix}"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    // Same pinned image as TX2GENE: the script needs only the Python standard library.
    container "quay.io/biocontainers/python:3.14@sha256:731ea7125be7a9aa1dcf41f02994b5768e4bf9677a25a9506b756dd015645c69"

    input:
    path fasta, stageAs: 'input?/*'  // FASTA files (gzip or plain), joined in this order
    val prefix                       // output name: <prefix>.fa.gz

    output:
    path "${prefix}.fa.gz", emit: fasta
    path "${prefix}.counts.tsv", emit: counts   // file <tab> records, one line per input, then the total
    tuple val("${task.process}"), val('python'), eval('python --version 2>&1 | sed "s/^Python //"'), emit: versions_python, topic: versions

    script:
    def args = task.ext.args ?: ''
    // cat_fasta.py (bin/) joins the files, stops if a sequence name is used twice
    // (Salmon would merge them), and writes gzip with no time stamp (same md5 every run).
    // input?/* stages file N in its own folder inputN/, so two inputs with the same file name
    // never collide (Nextflow 26.04 stops on a name collision inside one shared input/ folder).
    """
    cat_fasta.py \\
        ${fasta} \\
        --output ${prefix}.fa.gz \\
        ${args} \\
        > ${prefix}.counts.tsv
    """

    stub:
    """
    echo "" | gzip -n > ${prefix}.fa.gz
    touch ${prefix}.counts.tsv
    """
}
