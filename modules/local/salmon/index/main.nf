process SALMON_INDEX {
    tag "${transcript_fasta.name}"
    label 'process_medium'

    conda "${moduleDir}/environment.yml"
    container "quay.io/biocontainers/salmon:2.12.0--hfa8f182_0@sha256:0f5eb358716367b622cc6e090cf6bd1fbb4f119944b5cafd8027aeb8a3c986a7"

    input:
    path transcript_fasta
    path genome_fasta   // genome FASTA used as decoys, or [] for a transcriptome-only index (no decoys)

    output:
    path "salmon", emit: index
    path "decoys.txt", emit: decoys, optional: true   // only made when a genome is given
    path "salmon_index_command.txt", emit: command    // the salmon index command line, for the manifest
    tuple val("${task.process}"), val('salmon'), eval('salmon --version 2>&1 | sed "s/^salmon //"'), emit: versions_salmon, topic: versions

    script:
    def args = task.ext.args ?: ''
    // sshash's sort buffer (--ramLimit, GiB) defaults to 8, more than the laptop has.
    // Keep it 1 GiB under the task's memory so the rest of salmon fits too.
    def ram_limit = task.memory ? Math.max(1, task.memory.toGiga() - 1) : 4
    // Two kinds of index:
    //  - decoy-aware (genome given): gentrome = transcripts first, genome last (salmon needs
    //    the decoy records at the end), and decoys.txt = every genome sequence name
    //    (header up to the first space, without '>'). Two gzip files joined with cat are
    //    still one valid gzip file.
    //  - transcriptome only (genome_fasta = []): the transcripts FASTA goes in as it is, no
    //    decoys. Reads from outside the transcriptome can then be given to a similar
    //    transcript, so results from such an index must be labelled "no decoys".
    def with_decoys = genome_fasta ? true : false
    def both_gz = with_decoys && transcript_fasta.name.endsWith('.gz') && genome_fasta.name.endsWith('.gz')
    def gentrome = both_gz ? 'gentrome.fa.gz' : 'gentrome.fa'
    def index_input = with_decoys ? gentrome : transcript_fasta
    def prepare = !with_decoys ? ''
        : both_gz ? "cat ${transcript_fasta} ${genome_fasta} > ${gentrome}"
        : "zcat -f ${transcript_fasta} ${genome_fasta} > ${gentrome}"
    def make_decoys = with_decoys
        ? "zcat -f ${genome_fasta} | grep '^>' | sed -e 's/^>//' -e 's/[[:space:]].*//' > decoys.txt"
        : ''
    def decoys_opt = with_decoys ? '--decoys decoys.txt' : ''
    // --gencode: cut GENCODE names "ENST...|ENSG...|..." at the first '|' so quant.sf has plain ENST IDs.
    // -k 31: the default, written out because the blueprint pins it (best for reads >= 75 bp).
    // The command is also saved to salmon_index_command.txt (Salmon 2.12 keeps no record of
    // it in the index), so reference_manifest.json can say how the index was built.
    def command = [
        'salmon index',
        "--transcripts ${index_input}",
        decoys_opt,
        '--index salmon',
        '--kmerLen 31',
        '--gencode',
        "--threads ${task.cpus}",
        "--ramLimit ${ram_limit}",
        args
    ].findAll { part -> part }.join(' ')
    """
    ${make_decoys}
    ${prepare}

    ${command}

    cat <<'END_COMMAND' > salmon_index_command.txt
    ${command}
    END_COMMAND
    """

    stub:
    def touch_decoys = genome_fasta ? 'touch decoys.txt' : ''
    """
    mkdir salmon
    touch salmon/info.json
    touch salmon_index_command.txt
    ${touch_decoys}
    """
}
