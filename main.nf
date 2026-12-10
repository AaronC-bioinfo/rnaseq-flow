#!/usr/bin/env nextflow

/*
 * rnaseq-flow — entry workflow (M2)
 * INPUT_CHECK (subworkflows/local/input_check): validate the samplesheet,
 * then print one line per sample.
 */

include { INPUT_CHECK } from './subworkflows/local/input_check'

workflow {
    if (!params.input) {
        error("Please give a samplesheet: --input <file.csv>")
    }

    INPUT_CHECK(params.input)

    INPUT_CHECK.out.reads
        .view { meta, reads -> "sample=${meta.id}  condition=${meta.condition}  donor=${meta.donor}  R1=${reads[0].name}" }
}
