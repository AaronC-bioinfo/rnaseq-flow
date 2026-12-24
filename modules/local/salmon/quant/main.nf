process SALMON_QUANT {
    tag "${meta.id}"
    label 'process_medium'

    conda "${moduleDir}/environment.yml"
    // Same image as SALMON_INDEX: an index must be read by the salmon version that built it.
    container "quay.io/biocontainers/salmon:2.12.0--hfa8f182_0@sha256:0f5eb358716367b622cc6e090cf6bd1fbb4f119944b5cafd8027aeb8a3c986a7"

    input:
    tuple val(meta), path(reads)
    path index

    output:
    tuple val(meta), path("${meta.id}"), emit: results
    tuple val(meta), path("${meta.id}/quant.sf"), emit: quant
    tuple val(meta), path("${meta.id}/lib_format_counts.json"), emit: lib_format
    tuple val(meta), path("${meta.id}/aux_info/meta_info.json"), emit: meta_info
    tuple val("${task.process}"), val('salmon'), eval('salmon --version 2>&1 | sed "s/^salmon //"'), emit: versions_salmon, topic: versions

    script:
    def args = task.ext.args ?: ''
    def prefix = meta.id
    def read_list = reads instanceof List ? reads : [reads]
    def lib_types = read_list.size() == 2
        ? [auto: 'A', forward: 'ISF', reverse: 'ISR', unstranded: 'IU']
        : [auto: 'A', forward: 'SF', reverse: 'SR', unstranded: 'U']
    def lib_type = lib_types[meta.strandedness ?: 'auto']
    if (!lib_type) {
        error("${meta.id}: strandedness '${meta.strandedness}' is not one of ${lib_types.keySet().join(', ')}")
    }
    // Paired reads go in as -1/-2 (mates), single reads as -r.
    def read_args = read_list.size() == 2
        ? "-1 ${read_list[0]} -2 ${read_list[1]}"
        : "-r ${read_list.join(' ')}"
    // --libType from the samplesheet's strandedness column (Salmon docs, "Fragment library
    //   types": I = inward mates, S = stranded, U = unstranded, F / R = read 1 from the
    //   forward / reverse strand):
    //     auto       -> A    salmon looks at the first reads and detects the library type;
    //                        the answer is in lib_format_counts.json
    //     forward    -> ISF  (single reads: SF)
    //     reverse    -> ISR  (single reads: SR), e.g. dUTP / TruSeq Stranded
    //     unstranded -> IU   (single reads: U)
    //   No strandedness in meta = auto. For auto the command is exactly what it was before
    //   this column was used (--libType A). Nextflow's task hash holds this script code,
    //   not only the command, so a -resume of a run made before this change runs
    //   SALMON_QUANT (and the steps after it) once more.
    // --validateMappings: score each mapping with a real alignment (selective alignment),
    //   so spurious k-mer hits are dropped. On by default since 1.0, written out to pin it.
    // --gcBias / --seqBias: learn and correct fragment GC-content and read-start sequence bias.
    """
    salmon quant \\
        --index ${index} \\
        --libType ${lib_type} \\
        ${read_args} \\
        --validateMappings \\
        --gcBias \\
        --seqBias \\
        --threads ${task.cpus} \\
        --output ${prefix} \\
        ${args}
    """

    stub:
    def prefix = meta.id
    """
    mkdir -p ${prefix}/aux_info
    touch ${prefix}/quant.sf ${prefix}/lib_format_counts.json ${prefix}/aux_info/meta_info.json
    """
}
