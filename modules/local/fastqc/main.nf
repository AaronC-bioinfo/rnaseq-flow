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
    def renames = sampleNames(meta, reads)
    // FastQC names its reports after the input file. Two samples can have FASTQs with the
    // same name in different folders (sampleA/reads_R1.fastq.gz, sampleB/reads_R1.fastq.gz),
    // and then one report overwrites the other. So each read is linked to
    // <sample>_<n><ending> first (as nf-core does) and FastQC runs on the links.
    // A read that already has its target name (the trimmed reads) is used as it is.
    def links = renames.findAll { from, to -> from.name != to }
        .collect { from, to -> "ln -s ${from} ${to}" }.join('\n    ')
    """
    ${links}
    fastqc \\
        ${args} \\
        --threads ${task.cpus} \\
        --quiet \\
        ${renames.collect { _from, to -> to }.join(' ')}
    """

    stub:
    def names = sampleNames(meta, reads).collect { _from, to -> to.replaceAll(/\.(fastq|fq)\.gz$/, '') }
    def touches = names.collect { n -> "touch ${n}_fastqc.html ${n}_fastqc.zip" }.join('\n')
    """
    ${touches}
    """
}

// [ meta, reads ] → [ [ read, "<sample>_<n><ending>" ], ... ], n = 1, 2 in input order.
// The ending is kept: .fastq.gz or .fq.gz for raw reads, and .fastp.fastq.gz for the
// trimmed reads FASTP writes, so MultiQC still tells raw and trimmed apart
// (assets/multiqc_config.yml) and the trimmed names do not change.
def sampleNames(meta, reads) {
    def read_list = reads instanceof List ? reads : [reads]
    return read_list.withIndex().collect { fq, i ->
        def ending = fq.name.find(/(\.fastp)?\.f(ast)?q\.gz$/) ?: '.fastq.gz'
        [fq, "${meta.id}_${i + 1}${ending}".toString()]
    }
}
