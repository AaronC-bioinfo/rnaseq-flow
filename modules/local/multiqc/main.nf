process MULTIQC {
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "quay.io/biocontainers/multiqc:1.35--pyhdfd78af_2@sha256:ceace1ca5329886d92600c225d34a523020c163b1599403e44c8d895d2dfb2a2"

    input:
    // All QC files from every sample, gathered into one list with collect().
    // stageAs "?/*" puts each file in its own numbered folder (1/, 2/, ...), so two
    // inputs with the same name (e.g. two salmon folders) never collide. MultiQC
    // searches the whole work folder, so the extra folder level does not matter.
    path multiqc_files, stageAs: "?/*"
    path multiqc_config

    output:
    path "multiqc_report.html", emit: report
    path "multiqc_report_data", emit: data
    tuple val("${task.process}"), val('multiqc'), eval('multiqc --version | sed "s/^.*version //"'), emit: versions_multiqc, topic: versions

    script:
    def args = task.ext.args ?: ''
    // --config: section order, sample-name cleaning and report title live in the YAML.
    // --filename: fixed output names (multiqc_report.html, multiqc_report_data/). Without it a
    //   `title` in the config is added to the front of both names.
    // --force: overwrite a report left from an earlier try of this task.
    // --no-ansi: plain log text (no colour codes) in .command.log.
    """
    multiqc \\
        --force \\
        --no-ansi \\
        --filename multiqc_report.html \\
        --config ${multiqc_config} \\
        ${args} \\
        .
    """

    stub:
    """
    mkdir multiqc_report_data
    touch multiqc_report.html multiqc_report_data/multiqc.log
    """
}
