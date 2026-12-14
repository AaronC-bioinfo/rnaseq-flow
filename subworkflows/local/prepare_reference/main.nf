/*
 * PREPARE_REFERENCE: the Salmon index and a record of where it came from.
 *
 *   transcripts (+ viral, CAT_FASTA) ─┐
 *   genome (decoys, optional) ────────┴→ SALMON_INDEX → REFERENCE_MANIFEST
 *
 *   or, with a prebuilt index:   salmon_index ───────→ REFERENCE_MANIFEST
 *
 * Download: every reference input is a Nextflow path, so it may be a local file or a
 * URL (https://, ftp://, gs://, s3://). Nextflow downloads remote files when it stages
 * them into the task, and keeps them in the work folder, so -resume does not download
 * them again.
 *
 * Gentrome and decoys: SALMON_INDEX builds them when a genome is given (transcripts
 * first, genome last, decoys.txt = genome sequence names). No genome = transcriptome
 * only, labelled "no decoys".
 *
 * Viral (optional, Dataset B): the viral FASTA (e.g. SARS-CoV-2 NC_045512.2) is added
 * after the host transcripts as extra "transcripts", so Salmon counts viral reads too.
 * They go before the genome, because Salmon needs the decoys last.
 *
 * Prebuilt index (--salmon_index): no build at all; the genome and viral inputs are
 * not used. The manifest then records the index and the transcripts only.
 *
 * Manifest: reference_manifest.json with source, bytes, md5 and record count of each
 * input, and the Salmon version, k, references, decoys and build command of the index.
 */

include { CAT_FASTA          } from '../../../modules/local/cat_fasta'
include { SALMON_INDEX       } from '../../../modules/local/salmon/index'
include { REFERENCE_MANIFEST } from '../../../modules/local/reference_manifest'

workflow PREPARE_REFERENCE {

    take:
    transcript_fasta   // path: host transcripts FASTA (local or URL)
    genome_fasta       // path: genome FASTA used as decoys, or [] for no decoys
    viral_fasta        // path: extra (viral) sequences to quantify, or []
    salmon_index       // channel: a prebuilt Salmon index folder, or [] to build one

    main:
    if (salmon_index) {
        if (genome_fasta || viral_fasta) {
            log.warn("A prebuilt --salmon_index is used: --genome_fasta and --viral_fasta are ignored")
        }
        ch_index = salmon_index
        ch_decoys = channel.empty()
        ch_index_fasta = channel.value(transcript_fasta)
        ch_sources = salmon_index.map { idx ->
            [ transcripts: sourceOf(transcript_fasta), genome: null, viral: null, index: idx.toUriString() ]
        }
        REFERENCE_MANIFEST(ch_index, [], transcript_fasta, [], [], ch_sources)
    }
    else {
        // Viral sequences after the host transcripts, in one FASTA
        if (viral_fasta) {
            CAT_FASTA([ transcript_fasta, viral_fasta ], 'transcripts_plus_viral')
            ch_index_fasta = CAT_FASTA.out.fasta
        }
        else {
            ch_index_fasta = channel.value(transcript_fasta)
        }
        SALMON_INDEX(ch_index_fasta, genome_fasta)
        ch_index = SALMON_INDEX.out.index
        ch_decoys = SALMON_INDEX.out.decoys
        def sources = [
            transcripts: sourceOf(transcript_fasta),
            genome     : sourceOf(genome_fasta),
            viral      : sourceOf(viral_fasta),
            index      : 'built by PREPARE_REFERENCE (SALMON_INDEX)'
        ]
        REFERENCE_MANIFEST(ch_index, SALMON_INDEX.out.command, transcript_fasta, genome_fasta, viral_fasta, sources)
    }

    emit:
    index          = ch_index                      // Salmon index folder
    decoys         = ch_decoys                     // decoys.txt (decoy-aware build only)
    index_fasta    = ch_index_fasta                // the transcripts FASTA that was indexed
    manifest       = REFERENCE_MANIFEST.out.json   // reference_manifest.json
}

// Where a reference file came from, as given: a URL (https://, gs://, ...) or file:// path
def sourceOf(f) {
    return f ? f.toUriString() : null
}
