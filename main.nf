#!/usr/bin/env nextflow

/*
 * rnaseq-flow — entry workflow (M2: QC + quantification)
 *
 *   INPUT_CHECK → FASTQC (raw) → FASTP → FASTQC (trimmed)
 *                                  ↓
 *               SALMON_INDEX → SALMON_QUANT → MULTIQC
 *
 * Publishing: the workflow `output {}` block at the end of this file (not publishDir).
 * Why: every published path is written in one place, the modules stay free of
 * publishing rules, and it is the publishing model Nextflow recommends since 25.10.
 * The output folder is `outputDir`, set from --outdir in nextflow.config.
 */

include { validateParameters           } from 'plugin/nf-schema'
include { INPUT_CHECK                  } from './subworkflows/local/input_check'
include { FASTQC as FASTQC_RAW         } from './modules/local/fastqc'
include { FASTP                        } from './modules/local/fastp'
include { FASTQC as FASTQC_TRIMMED     } from './modules/local/fastqc'
include { SALMON_INDEX                 } from './modules/local/salmon/index'
include { SALMON_QUANT                 } from './modules/local/salmon/quant'
include { MULTIQC                      } from './modules/local/multiqc'

workflow {

    main:
    // Check every param against nextflow_schema.json (type, range, file exists)
    // before anything runs. A bad value stops the run with one line per problem.
    // input and the reference are not "required" in the schema: the checks below
    // keep their own messages, and the samplesheet tests run without a reference.
    validateParameters()

    if (!params.input) {
        error("Please give a samplesheet: --input <file.csv>")
    }

    // Samplesheet first, so a bad sheet fails with its own message.
    INPUT_CHECK(params.input)

    if (!params.transcript_fasta || !params.genome_fasta) {
        error("Please give a reference: --transcript_fasta <transcripts.fa(.gz)> --genome_fasta <genome.fa(.gz)>")
    }

    INPUT_CHECK.out.reads
        .view { meta, reads -> "sample=${meta.id}  condition=${meta.condition}  donor=${meta.donor}  R1=${reads[0].name}" }

    // QC of the raw reads, trimming, QC of the trimmed reads
    FASTQC_RAW(INPUT_CHECK.out.reads)
    FASTP(INPUT_CHECK.out.reads)
    FASTQC_TRIMMED(FASTP.out.reads)

    // Decoy-aware index (built once), then one quantification per sample on trimmed reads
    SALMON_INDEX(
        file(params.transcript_fasta, checkIfExists: true),
        file(params.genome_fasta, checkIfExists: true)
    )
    SALMON_QUANT(FASTP.out.reads, SALMON_INDEX.out.index)

    // Soft QC gates: warn, do not fail, so one weak sample does not stop the run.
    // `as double`: a value given on the command line (--min_pass_reads 0.8) arrives as text.
    def min_pass_reads = params.min_pass_reads as double
    def min_mapping_rate = params.min_mapping_rate as double
    FASTP.out.json.subscribe { meta, json ->
        def summary = new groovy.json.JsonSlurper().parseText(json.text).summary
        def reads_in = summary.before_filtering.total_reads
        def reads_out = summary.after_filtering.total_reads
        def pass = reads_in > 0 ? reads_out / reads_in : 0
        if (pass < min_pass_reads) {
            log.warn("${meta.id}: fastp kept ${reads_out}/${reads_in} reads (${percent(pass)}), below --min_pass_reads ${percent(min_pass_reads)}")
        }
    }
    SALMON_QUANT.out.meta_info.subscribe { meta, info ->
        // percent_mapped is 0-100 in salmon's meta_info.json
        def rate = new groovy.json.JsonSlurper().parseText(info.text).percent_mapped / 100
        if (rate < min_mapping_rate) {
            log.warn("${meta.id}: Salmon mapping rate ${percent(rate)}, below --min_mapping_rate ${percent(min_mapping_rate)}")
        }
    }

    // One MultiQC report from every QC file of every sample
    ch_multiqc_files = FASTQC_RAW.out.zip.map { _meta, files -> files }
        .mix(
            FASTP.out.json.map { _meta, f -> f },
            FASTQC_TRIMMED.out.zip.map { _meta, files -> files },
            SALMON_QUANT.out.results.map { _meta, d -> d }
        )
        .flatten()
        .collect()
    MULTIQC(ch_multiqc_files, file("${projectDir}/assets/multiqc_config.yml", checkIfExists: true))

    // Every module sends [ process, tool, version ] to the `versions` topic, once per task.
    // Keep one row per process and tool, then write them as one YAML file.
    ch_software_versions = channel.topic('versions')
        .map { proc, tool, version -> [proc.tokenize(':').last(), tool, version.toString().trim()] }
        .unique()
        .collect(flat: false)
        .map { rows -> versionsYaml(rows, workflow.nextflow.version.toString(), workflow.manifest.version) }
        .collectFile(name: 'software_versions.yml')

    // The parameters this run used, as JSON
    ch_params_json = channel.of(groovy.json.JsonOutput.prettyPrint(groovy.json.JsonOutput.toJson(params)))
        .collectFile(name: 'params.json')

    publish:
    fastqc_raw     = FASTQC_RAW.out.html.mix(FASTQC_RAW.out.zip)
    fastp          = FASTP.out.json.mix(FASTP.out.html, FASTP.out.log)
    fastqc_trimmed = FASTQC_TRIMMED.out.html.mix(FASTQC_TRIMMED.out.zip)
    salmon_quant   = SALMON_QUANT.out.results
    multiqc        = MULTIQC.out.report.mix(MULTIQC.out.data)
    pipeline_info  = ch_software_versions.mix(ch_params_json)
}

// A fraction (0.7) as text with one decimal ("70.0%")
def percent(fraction) {
    return String.format('%.1f%%', (fraction * 100) as double)
}

// [ [process, tool, version], ... ] → YAML text, sorted so the file is the same on every run:
//   FASTP:
//     fastp: "1.0.1"
// Versions are quoted so YAML readers keep them as text ("1.10" must not become 1.1).
def versionsYaml(rows, nextflow_version, pipeline_version) {
    def lines = []
    def last_proc = null
    rows.sort { row -> "${row[0]} ${row[1]}".toString() }.each { row ->
        if (row[0] != last_proc) {
            lines << "${row[0]}:".toString()
            last_proc = row[0]
        }
        lines << "  ${row[1]}: \"${row[2]}\"".toString()
    }
    lines << 'Workflow:'
    lines << "  Nextflow: \"${nextflow_version}\"".toString()
    lines << "  rnaseq-flow: \"${pipeline_version}\"".toString()
    return lines.join('\n') + '\n'
}

// Where each published channel goes, inside --outdir.
// Trimmed FASTQs and the Salmon index are not published: they are large and can be rebuilt.
output {
    fastqc_raw {
        path 'fastqc/raw'
    }
    fastp {
        path 'fastp'
    }
    fastqc_trimmed {
        path 'fastqc/trimmed'
    }
    salmon_quant {
        path 'salmon'
    }
    multiqc {
        path 'multiqc'
    }
    // software_versions.yml + params.json; Nextflow writes the report, timeline,
    // trace and DAG into the same folder itself (see nextflow.config)
    pipeline_info {
        path 'pipeline_info'
    }
}
