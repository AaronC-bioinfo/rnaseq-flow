process FASTP {
    tag "${meta.id}"
    label 'process_medium'

    conda "${moduleDir}/environment.yml"
    container "quay.io/biocontainers/fastp:1.4.0--h43da1c4_0@sha256:7dcc9e128315636a3c471a82617ca7a103e823cc22d65beb28794d06c1920e1d"

    input:
    tuple val(meta), path(reads)

    output:
    tuple val(meta), path("${meta.id}_{1,2}.fastp.fastq.gz"), emit: reads
    tuple val(meta), path("${meta.id}.fastp.json"), emit: json
    tuple val(meta), path("${meta.id}.fastp.html"), emit: html
    tuple val(meta), path("${meta.id}.fastp.log"), emit: log
    tuple val("${task.process}"), val('fastp'), eval('fastp --version 2>&1 | sed "s/^fastp //"'), emit: versions_fastp, topic: versions

    script:
    def args = task.ext.args ?: ''
    def prefix = meta.id
    // --detect_adapter_for_pe: find adapters from the R1/R2 overlap instead of a fixed list.
    // --cut_front/--cut_tail: sliding-window quality trimming from both read ends (window 4, mean Q20).
    // fastp writes its summary to stderr; tee keeps it in the log and still shows it in .command.err.
    """
    fastp \\
        --in1 ${reads[0]} \\
        --in2 ${reads[1]} \\
        --out1 ${prefix}_1.fastp.fastq.gz \\
        --out2 ${prefix}_2.fastp.fastq.gz \\
        --json ${prefix}.fastp.json \\
        --html ${prefix}.fastp.html \\
        --report_title '${prefix}' \\
        --detect_adapter_for_pe \\
        --cut_front \\
        --cut_tail \\
        --thread ${task.cpus} \\
        ${args} \\
        2> >(tee ${prefix}.fastp.log >&2)
    """

    stub:
    def prefix = meta.id
    """
    echo -n | gzip -n > ${prefix}_1.fastp.fastq.gz
    echo -n | gzip -n > ${prefix}_2.fastp.fastq.gz
    touch ${prefix}.fastp.json ${prefix}.fastp.html ${prefix}.fastp.log
    """
}
