/*
 * INPUT_CHECK — read and check the samplesheet.
 * 1. Every row is checked against assets/schema_input.json (nf-schema). Any problem stops the run.
 * 2. One rule a schema cannot express: comparing conditions needs at least two of them.
 * Emits one item per sample: [ meta, [ fastq_1, fastq_2 ] ], the shape FASTQC and FASTP take.
 */

include { samplesheetToList } from 'plugin/nf-schema'

workflow INPUT_CHECK {

    take:
    samplesheet // path or string: the samplesheet CSV

    main:
    def samples = samplesheetToList(samplesheet, "${projectDir}/assets/schema_input.json")

    def conditions = samples.collect { row -> row[0].condition }.unique()
    if (conditions.size() < 2) {
        error("Samplesheet needs at least 2 condition levels to compare; found only: ${conditions.join(', ')}")
    }

    ch_reads = channel.fromList(samples)
        .map { meta, fastq_1, fastq_2 -> tuple(meta, [fastq_1, fastq_2]) }

    emit:
    reads = ch_reads // channel: [ meta, [ fastq_1, fastq_2 ] ]
}
