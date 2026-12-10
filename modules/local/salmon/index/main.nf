process SALMON_INDEX {
    tag "${transcript_fasta.name}"
    label 'process_medium'

    conda "${moduleDir}/environment.yml"
    container "quay.io/biocontainers/salmon:2.12.0--hfa8f182_0@sha256:0f5eb358716367b622cc6e090cf6bd1fbb4f119944b5cafd8027aeb8a3c986a7"

    input:
    path transcript_fasta
    path genome_fasta

    output:
    path "salmon", emit: index
    path "decoys.txt", emit: decoys
    tuple val("${task.process}"), val('salmon'), eval('salmon --version 2>&1 | sed "s/^salmon //"'), emit: versions_salmon, topic: versions

    script:
    def args = task.ext.args ?: ''
    // sshash's sort buffer (--ramLimit, GiB) defaults to 8, more than the laptop has.
    // Keep it 1 GiB under the task's memory so the rest of salmon fits too.
    def ram_limit = task.memory ? Math.max(1, task.memory.toGiga() - 1) : 4
    def both_gz = transcript_fasta.name.endsWith('.gz') && genome_fasta.name.endsWith('.gz')
    def gentrome = both_gz ? 'gentrome.fa.gz' : 'gentrome.fa'
    // Gentrome = transcripts first, genome last: salmon needs the decoy records at the end.
    // Two gzip files joined with cat are still one valid gzip file.
    def make_gentrome = both_gz
        ? "cat ${transcript_fasta} ${genome_fasta} > ${gentrome}"
        : "zcat -f ${transcript_fasta} ${genome_fasta} > ${gentrome}"
    // decoys.txt = every genome sequence name (header up to the first space, without '>').
    // --gencode: cut GENCODE names "ENST...|ENSG...|..." at the first '|' so quant.sf has plain ENST IDs.
    // -k 31: the default, written out because the blueprint pins it (best for reads >= 75 bp).
    """
    zcat -f ${genome_fasta} | grep '^>' | sed -e 's/^>//' -e 's/[[:space:]].*//' > decoys.txt
    ${make_gentrome}

    salmon index \\
        --transcripts ${gentrome} \\
        --decoys decoys.txt \\
        --index salmon \\
        --kmerLen 31 \\
        --gencode \\
        --threads ${task.cpus} \\
        --ramLimit ${ram_limit} \\
        ${args}
    """

    stub:
    """
    mkdir salmon
    touch salmon/info.json
    touch decoys.txt
    """
}
