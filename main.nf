#!/usr/bin/env nextflow

/*
 * rnaseq-flow — entry workflow (M2: QC + quantification, M3: genes + DE)
 *
 *   INPUT_CHECK → FASTQC (raw) → FASTP → FASTQC (trimmed)
 *                                  ↓
 *   PREPARE_REFERENCE (SALMON_INDEX + manifest) → SALMON_QUANT → MULTIQC
 *               (skipped with --salmon_index <prebuilt index folder>)
 *                                  ↓
 *   QUANT_AND_DE: TX2GENE → TXIMPORT → DESEQ2_DE → FGSEA → REPORT (HTML)
 *                 (DESEQ2_DE, FGSEA and REPORT only when --contrasts is given)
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
include { PREPARE_REFERENCE            } from './subworkflows/local/prepare_reference'
include { SALMON_QUANT                 } from './modules/local/salmon/quant'
include { MULTIQC                      } from './modules/local/multiqc'
include { QUANT_AND_DE                 } from './subworkflows/local/quant_and_de'
include { REPORT                       } from './modules/local/report'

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

    // Samplesheet first, so a bad sheet fails with its own message. With --contrasts the
    // design and contrasts are checked against it here too, before any process runs.
    INPUT_CHECK(params.input, params.design, params.contrasts)

    if (!params.transcript_fasta) {
        error("Please give a reference: --transcript_fasta <transcripts.fa(.gz)> [--genome_fasta <genome.fa(.gz)> for decoys]")
    }
    // No genome = transcriptome-only Salmon index. Allowed (the laptop cannot build a
    // full decoy-aware human index), but every result from it is labelled "no decoys".
    // A prebuilt index (--salmon_index) says itself whether it has decoys (info.json).
    def salmon_index_type = params.salmon_index
        ? salmonIndexType(file(params.salmon_index, checkIfExists: true))
        : params.genome_fasta
            ? 'decoy-aware (genome decoys)'
            : 'transcriptome only (no decoys)'
    if (salmon_index_type.contains('no decoys')) {
        log.warn("Salmon index is transcriptome only (no decoys); results are labelled 'no decoys'")
    }

    INPUT_CHECK.out.reads
        .view { meta, reads -> "sample=${meta.id}  condition=${meta.condition}  donor=${meta.donor}  R1=${reads[0].name}" }

    // QC of the raw reads, trimming, QC of the trimmed reads
    FASTQC_RAW(INPUT_CHECK.out.reads)
    FASTP(INPUT_CHECK.out.reads)
    FASTQC_TRIMMED(FASTP.out.reads)

    // Salmon index (built once; decoy-aware when a genome is given, else []) plus
    // reference_manifest.json, or a prebuilt index from --salmon_index (no build).
    // Then one quantification per sample on trimmed reads.
    // Viral sequences: PREPARE_REFERENCE can add them, but TXIMPORT stops on transcripts
    // missing from tx2gene, so the pipeline passes [] until viral features are removed
    // before DESeq2 (M7-T02).
    PREPARE_REFERENCE(
        file(params.transcript_fasta, checkIfExists: true),
        params.genome_fasta ? file(params.genome_fasta, checkIfExists: true) : [],
        [],
        params.salmon_index ? channel.value(file(params.salmon_index, checkIfExists: true)) : []
    )
    SALMON_QUANT(FASTP.out.reads, PREPARE_REFERENCE.out.index)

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

    // Genes, differential expression and pathways. Without --contrasts there is
    // nothing to compare: the contrasts channel is empty, so only the gene tables
    // are made and DESEQ2_DE and FGSEA do not run.
    if (!params.contrasts) {
        log.warn("No --contrasts given: gene counts only, DESeq2 and fgsea are skipped")
    }
    ch_contrasts = params.contrasts
        ? channel.value(file(params.contrasts, checkIfExists: true))
        : channel.empty()
    QUANT_AND_DE(
        SALMON_QUANT.out.results,
        file(params.transcript_fasta, checkIfExists: true),
        file(params.input, checkIfExists: true),
        ch_contrasts,
        file(params.gene_sets, checkIfExists: true),
        params.design,
        params.alpha,
        params.lfc_threshold,
        params.fgsea_min_size,
        params.fgsea_max_size
    )

    // Every module sends [ process, tool, version ] to the `versions` topic, once per task.
    // Keep one row per process and tool, then write them as one YAML file.
    ch_version_rows = channel.topic('versions')
        .map { proc, tool, version -> versionRow(proc, tool, version) }
        .unique()
    // The report lists the versions of every other process. REPORT is not in the topic
    // (it reads this file, so the topic would wait for it), its rows are added below.
    ch_versions_for_report = ch_version_rows
        .collect(flat: false)
        .map { rows -> versionsYaml(rows, workflow.nextflow.version.toString(), workflow.manifest.version) }
        .collectFile(name: 'software_versions_before_report.yml')

    // One HTML report: design, QC, PCA, DE, volcano, pathways, versions, command line.
    // It needs the DE and fgsea tables, so like them it runs only with --contrasts.
    REPORT(
        file("${projectDir}/assets/report.Rmd", checkIfExists: true),
        file(params.input, checkIfExists: true),
        ch_contrasts,
        FASTP.out.json.map { _meta, f -> f }.collect(),
        SALMON_QUANT.out.results.map { _meta, d -> d }.collect(),
        QUANT_AND_DE.out.de_results,
        QUANT_AND_DE.out.de_summary,
        QUANT_AND_DE.out.pca,
        QUANT_AND_DE.out.fgsea_results,
        ch_versions_for_report,
        [
            pipeline         : workflow.manifest.name,
            pipeline_version : workflow.manifest.version,
            run_name         : workflow.runName,
            start            : workflow.start.toString(),
            nextflow_version : workflow.nextflow.version.toString(),
            command_line     : workflow.commandLine,
            salmon_index     : salmon_index_type,
            design           : params.design,
            alpha            : params.alpha as double,
            lfc_threshold    : params.lfc_threshold as double,
            min_pass_reads   : min_pass_reads,
            min_mapping_rate : min_mapping_rate,
            label_genes      : params.report_genes
        ]
    )

    ch_software_versions = ch_version_rows
        .mix(
            REPORT.out.versions_r.map { proc, tool, version -> versionRow(proc, tool, version) },
            REPORT.out.versions_rmarkdown.map { proc, tool, version -> versionRow(proc, tool, version) }
        )
        .collect(flat: false)
        .map { rows -> versionsYaml(rows, workflow.nextflow.version.toString(), workflow.manifest.version) }
        .collectFile(name: 'software_versions.yml')

    // The parameters this run used, as JSON (genome_fasta null = "no decoys" run)
    ch_params_json = channel.of(groovy.json.JsonOutput.prettyPrint(groovy.json.JsonOutput.toJson(params)))
        .collectFile(name: 'params.json')

    publish:
    fastqc_raw     = FASTQC_RAW.out.html.mix(FASTQC_RAW.out.zip)
    fastp          = FASTP.out.json.mix(FASTP.out.html, FASTP.out.log)
    fastqc_trimmed = FASTQC_TRIMMED.out.html.mix(FASTQC_TRIMMED.out.zip)
    reference      = PREPARE_REFERENCE.out.manifest
    salmon_quant   = SALMON_QUANT.out.results
    multiqc        = MULTIQC.out.report.mix(MULTIQC.out.data)
    tximport       = QUANT_AND_DE.out.tx2gene.mix(
        QUANT_AND_DE.out.counts,
        QUANT_AND_DE.out.tpm,
        QUANT_AND_DE.out.counts_length_scaled,
        QUANT_AND_DE.out.lengths,
        QUANT_AND_DE.out.rds,
        QUANT_AND_DE.out.rds_length_scaled
    )
    deseq2         = QUANT_AND_DE.out.de_results.mix(
        QUANT_AND_DE.out.de_summary,
        QUANT_AND_DE.out.normalized_counts,
        QUANT_AND_DE.out.vst_counts,
        QUANT_AND_DE.out.pca,
        QUANT_AND_DE.out.pca_plots,
        QUANT_AND_DE.out.sample_distances,
        QUANT_AND_DE.out.sample_distances_plot,
        QUANT_AND_DE.out.dds
    )
    fgsea          = QUANT_AND_DE.out.fgsea_results.mix(
        QUANT_AND_DE.out.fgsea_plots,
        QUANT_AND_DE.out.fgsea_summary
    )
    report         = REPORT.out.html
    pipeline_info  = ch_software_versions.mix(ch_params_json)
}

// A prebuilt Salmon index folder → the label used in the log and the report.
// Every index salmon builds has info.json; a folder without it is not an index.
def salmonIndexType(index) {
    def info_json = index.resolve('info.json')
    if (!info_json.exists()) {
        error("--salmon_index ${index}: no info.json in this folder, so it is not a Salmon index. Give the folder that 'salmon index' wrote (it holds info.json, versionInfo.json and the index files).")
    }
    def info = new groovy.json.JsonSlurper().parseText(info_json.text)
    return (info.num_decoys ?: 0) > 0
        ? 'decoy-aware (genome decoys), prebuilt'
        : 'transcriptome only (no decoys), prebuilt'
}

// A fraction (0.7) as text with one decimal ("70.0%")
def percent(fraction) {
    return String.format('%.1f%%', (fraction * 100) as double)
}

// [ "RNASEQ:QUANT_AND_DE:FGSEA", tool, version ] → [ "FGSEA", tool, version (trimmed text) ]
def versionRow(proc, tool, version) {
    return [proc.tokenize(':').last(), tool, version.toString().trim()]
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
    // reference_manifest.json: sources, md5s, Salmon version and build command of the index
    reference {
        path 'reference'
    }
    salmon_quant {
        path 'salmon'
    }
    multiqc {
        path 'multiqc'
    }
    // tx2gene.tsv, gene counts / TPM / length-scaled counts / lengths (TSV) and the RDS files
    tximport {
        path 'tximport'
    }
    // one table per contrast, summary, normalized + VST counts, PCA, sample distances, dds
    deseq2 {
        path 'deseq2'
    }
    // one table and one plot per contrast, and a summary
    fgsea {
        path 'fgsea'
    }
    // report.html: one self-contained page (RMarkdown, assets/report.Rmd)
    report {
        path 'report'
    }
    // software_versions.yml + params.json; Nextflow writes the report, timeline,
    // trace and DAG into the same folder itself (see nextflow.config)
    pipeline_info {
        path 'pipeline_info'
    }
}
