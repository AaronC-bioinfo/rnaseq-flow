process REFERENCE_MANIFEST {
    tag "${index.name}"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    // Same pinned image as TX2GENE: the script needs only the Python standard library.
    container "quay.io/biocontainers/python:3.14@sha256:731ea7125be7a9aa1dcf41f02994b5768e4bf9677a25a9506b756dd015645c69"

    input:
    path index                        // Salmon index folder (built or prebuilt)
    path build_command                // salmon_index_command.txt from SALMON_INDEX, or [] (prebuilt)
    path transcript_fasta             // host transcripts
    path genome_fasta                 // genome used as decoys, or []
    path viral_fasta                  // extra (viral) sequences, or []
    val sources                       // [ transcripts: 'URL or path', genome: ..., viral: ..., index: ... ]

    output:
    path "reference_manifest.json", emit: json
    tuple val("${task.process}"), val('python'), eval('python --version 2>&1 | sed "s/^Python //"'), emit: versions_python, topic: versions

    script:
    def args = task.ext.args ?: ''
    // One --file ROLE=FILE=SOURCE per reference file that was given. The script reads
    // info.json from the index and md5s every file (a full genome takes about a minute).
    def command_opt = build_command ? "--build-command ${build_command}" : ''
    def files = [
        [ 'transcripts', transcript_fasta, sources.transcripts ],
        [ 'genome',      genome_fasta,     sources.genome ],
        [ 'viral',       viral_fasta,      sources.viral ]
    ].findAll { row -> row[1] }
        .collect { row -> "--file '${row[0]}=${row[1]}=${row[2]}'" }
        .join(' ')
    """
    reference_manifest.py \\
        --index ${index} \\
        --index-source '${sources.index}' \\
        ${command_opt} \\
        ${files} \\
        --pipeline '${workflow.manifest.name} ${workflow.manifest.version}' \\
        --output reference_manifest.json \\
        ${args}
    """

    stub:
    """
    echo '{}' > reference_manifest.json
    """
}
