process REPORT {
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    // rocker/verse: R 4.5.3 with rmarkdown, knitr, ggplot2, yaml, jsonlite and pandoc, see docs/containers.md.
    container "docker.io/rocker/verse:4.5.3@sha256:f8aeedaef2a3fd37268ca2546b986c9e2bc219525994acf9c21f0fd5716fdcfd"

    input:
    path template, stageAs: 'template.Rmd'                         // assets/report.Rmd
    path samplesheet, stageAs: 'samplesheet.csv'                   // the run's samplesheet
    path contrasts, stageAs: 'contrasts.yml'                       // contrasts YAML
    path fastp_json, arity: '1..*', stageAs: 'fastp/*'             // <sample>.fastp.json from FASTP
    path salmon_quant, arity: '1..*', stageAs: 'salmon/*'          // <sample>/ quant folders from SALMON_QUANT
    path de_results, arity: '1..*', stageAs: 'deseq2/*'            // <id>.deseq2_results.tsv from DESEQ2_DE
    path de_summary, stageAs: 'deseq2/*'                           // deseq2_summary.tsv
    path pca, stageAs: 'deseq2/*'                                  // pca.tsv
    path fgsea_results, arity: '1..*', stageAs: 'fgsea/*'          // <id>.fgsea.tsv from FGSEA
    path software_versions, stageAs: 'software_versions.yml'       // versions of every other process
    val settings                                                   // map: design, alpha, gates, run info (see below)

    output:
    path "report.html", emit: html
    // Not sent to the `versions` topic: REPORT reads software_versions.yml, which is built
    // from that topic, so it must not feed the topic itself (the topic would wait for REPORT
    // and REPORT for the topic). main.nf adds these rows to software_versions.yml instead.
    tuple val("${task.process}"), val('r-base'), eval("Rscript -e 'cat(as.character(getRversion()))'"), emit: versions_r
    tuple val("${task.process}"), val('r-rmarkdown'), eval("Rscript -e 'cat(as.character(packageVersion(\"rmarkdown\")))'"), emit: versions_rmarkdown

    script:
    // settings keys: pipeline, pipeline_version, run_name, start, nextflow_version, command_line,
    // salmon_index ("decoy-aware ..." or "transcriptome only (no decoys)"; optional),
    // design, alpha, lfc_threshold, min_pass_reads, min_mapping_rate, label_genes (comma-separated or null)
    // One line of JSON (newlines are escaped), so the heredoc below keeps its indentation
    // and Nextflow can strip it evenly.
    def settings_json = groovy.json.JsonOutput.toJson(settings)
    // The template is copied, not rendered in place: rmarkdown follows the staged link and
    // would write its temporary files next to the original in assets/.
    // HOME is the task folder because the container runs as the calling user, who has no home there.
    """
    export HOME="\$PWD"
    cat <<'END_OF_SETTINGS' > report_params.json
    ${settings_json}
    END_OF_SETTINGS
    cp template.Rmd report.Rmd
    Rscript -e "rmarkdown::render('report.Rmd', output_file = 'report.html', params = list(settings = 'report_params.json'), quiet = TRUE)"
    """

    stub:
    """
    touch report.html
    """
}
