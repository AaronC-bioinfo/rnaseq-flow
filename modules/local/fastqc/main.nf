process FASTQC {
    tag "${meta.id}"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "quay.io/biocontainers/fastqc:0.12.1--hdfd78af_0@sha256:e194048df39c3145d9b4e0a14f4da20b59d59250465b6f2a9cb698445fd45900"

    input:
    tuple val(meta), path(reads)

    output:
    tuple val(meta), path("*.html"), emit: html
    tuple val(meta), path("*.zip"), emit: zip
    tuple val("${task.process}"), val('fastqc'), eval('fastqc --version | sed "s/^FastQC v//"'), emit: versions_fastqc, topic: versions

    script:
    def args = task.ext.args ?: ''
    """
    fastqc \\
        ${args} \\
        --threads ${task.cpus} \\
        --quiet \\
        ${reads}
    """

    stub:
    def names = [reads].flatten().collect { fq -> fq.name.replaceAll(/\.(fastq|fq)(\.gz)?$/, '') }
    def touches = names.collect { n -> "touch ${n}_fastqc.html ${n}_fastqc.zip" }.join('\n')
    """
    ${touches}
    """
}
