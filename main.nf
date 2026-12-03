#!/usr/bin/env nextflow

/*
 * rnaseq-flow — entry workflow (M1)
 * INPUT_CHECK: validate the samplesheet against assets/schema_input.json,
 * then print one line per sample.
 */

include { samplesheetToList } from 'plugin/nf-schema'

workflow {
    if (!params.input) {
        error("Please give a samplesheet: --input <file.csv>")
    }

    // Check every row against the schema. Any problem stops the run with a clear message.
    def samples = samplesheetToList(params.input, "${projectDir}/assets/schema_input.json")

    // One rule a schema cannot express: comparing conditions needs at least two of them.
    def conditions = samples.collect { row -> row[0].condition }.unique()
    if (conditions.size() < 2) {
        error("Samplesheet needs at least 2 condition levels to compare; found only: ${conditions.join(', ')}")
    }

    channel.fromList(samples)
        .view { meta, fastq_1, _fastq_2 -> "sample=${meta.id}  condition=${meta.condition}  donor=${meta.donor}  R1=${fastq_1.name}" }
}
