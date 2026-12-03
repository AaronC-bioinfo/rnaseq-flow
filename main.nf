#!/usr/bin/env nextflow

/*
 * rnaseq-flow — entry workflow (M1 skeleton)
 * For now: read the samplesheet and print one line per sample.
 */

workflow {
    if (!params.input) {
        error("Please give a samplesheet: --input <file.csv>")
    }

    channel.fromPath(params.input, checkIfExists: true)
        .splitCsv(header: true)
        .view { row -> "sample=${row.sample}  condition=${row.condition}  donor=${row.donor}" }
}
