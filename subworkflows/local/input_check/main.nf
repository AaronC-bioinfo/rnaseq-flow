/*
 * INPUT_CHECK — read and check the samplesheet, and the design and contrasts against it.
 * 1. Every row is checked against assets/schema_input.json (nf-schema). Any problem stops the run.
 * 2. One rule a schema cannot express: comparing conditions needs at least two of them.
 * 3. With --contrasts: the design and every contrast are checked against the samplesheet,
 *    with the same rules and messages as bin/deseq2_de.R, so a mistake stops the run
 *    before any process instead of after Salmon and tximport.
 * Emits one item per sample: [ meta, [ fastq_1, fastq_2 ] ], the shape FASTQC and FASTP take.
 */

include { samplesheetToList } from 'plugin/nf-schema'

workflow INPUT_CHECK {

    take:
    samplesheet // path or string: the samplesheet CSV
    design      // string: DESeq2 design formula, e.g. '~ donor + condition'
    contrasts   // path or string: contrasts YAML, or null (no DE: nothing to check)

    main:
    def samples = samplesheetToList(samplesheet, "${projectDir}/assets/schema_input.json")

    def conditions = samples.collect { row -> row[0].condition }.unique()
    if (conditions.size() < 2) {
        error("Samplesheet needs at least 2 condition levels to compare; found only: ${conditions.join(', ')}")
    }

    if (contrasts) {
        checkDesignAndContrasts(file(samplesheet), design, file(contrasts))
    }

    ch_reads = channel.fromList(samples)
        .map { meta, fastq_1, fastq_2 -> tuple(meta, [fastq_1, fastq_2]) }

    emit:
    reads = ch_reads // channel: [ meta, [ fastq_1, fastq_2 ] ]
}

// The checks deseq2_de.R makes on the design and the contrasts, with the same messages.
// The samplesheet is read as text columns (like read.csv with colClasses = "character"),
// so any column, not only condition and donor, can be a design variable.
def checkDesignAndContrasts(sheet_file, String design, contrasts_file) {
    def rows = sheet_file.splitCsv(header: true)
    def columns = rows ? rows[0].keySet() as List : []

    // Design variables: the names in the formula, as R's all.vars() gives them
    // ('~ 0 + donor + condition' -> donor, condition). A name followed by "(" is a
    // function (log(x)), not a variable.
    def design_vars = design.replaceFirst(/^\s*~/, '').findAll(/[A-Za-z.][A-Za-z0-9._]*+(?!\s*\()/).unique()
    if (!design_vars) {
        error("the design has no variables")
    }
    def not_columns = design_vars.findAll { v -> !columns.contains(v) }
    if (not_columns) {
        error("design variables not in the samplesheet: ${not_columns.join(', ')}")
    }
    def levels = design_vars.collectEntries { v -> [(v): rows.collect { row -> row[v] }.unique().sort()] }
    design_vars.each { v ->
        if (levels[v].size() < 2) {
            error("design variable '${v}' has only one level")
        }
    }

    def contrasts = yamlAsText(contrasts_file)?.get('contrasts')
    if (!(contrasts instanceof List) || !contrasts) {
        error("${contrasts_file} has no 'contrasts' list")
    }
    def need = ['id', 'variable', 'target', 'reference']
    contrasts.eachWithIndex { ct, i ->
        if (!(ct instanceof Map) || !need.every { k -> ct.containsKey(k) }) {
            error("contrast ${i + 1} needs ${need.join(', ')}")
        }
        if (!(ct.id ==~ /[A-Za-z0-9_.-]+/)) {
            error("contrast id '${ct.id}' has bad characters")
        }
        if (!design_vars.contains(ct.variable)) {
            error("contrast '${ct.id}': variable '${ct.variable}' is not in the design")
        }
        ['target', 'reference'].each { side ->
            if (!levels[ct.variable].contains(ct[side])) {
                error("contrast '${ct.id}': ${side} '${ct[side]}' is not a level of '${ct.variable}' (levels: ${levels[ct.variable].join(', ')})")
            }
        }
        if (ct.target == ct.reference) {
            error("contrast '${ct.id}': target equals reference")
        }
    }
    def ids = contrasts.collect { ct -> ct.id }
    if (ids.size() != ids.unique(false).size()) {
        error("contrast ids must be unique")
    }
}

// A YAML file as maps, lists and text. Every value stays the text written in the file:
// a normal YAML 1.1 reader turns yes / no into true / false and 1.10 into 1.1, and then
// they no longer match the samplesheet levels (deseq2_de.R reads them as text too).
def yamlAsText(yaml_file) {
    def root = new org.yaml.snakeyaml.Yaml().compose(new StringReader(yaml_file.text))
    return root == null ? null : yamlNodeAsText(root)
}

def yamlNodeAsText(node) {
    if (node instanceof org.yaml.snakeyaml.nodes.ScalarNode) {
        return node.getValue()
    }
    if (node instanceof org.yaml.snakeyaml.nodes.SequenceNode) {
        return node.getValue().collect { child -> yamlNodeAsText(child) }
    }
    if (node instanceof org.yaml.snakeyaml.nodes.MappingNode) {
        return node.getValue().collectEntries { tuple -> [(yamlNodeAsText(tuple.getKeyNode())): yamlNodeAsText(tuple.getValueNode())] }
    }
    return null
}
