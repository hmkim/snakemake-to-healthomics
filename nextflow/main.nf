#!/usr/bin/env nextflow

/*
 * RNA-seq STAR-DESeq2 Pipeline
 * Converted from Snakemake workflow for AWS HealthOmics
 *
 * Original: https://github.com/snakemake-workflows/rna-seq-star-deseq2
 *
 * Note: AWS HealthOmics does not allow internet access during task execution.
 * All reference files must be pre-staged in S3.
 */

nextflow.enable.dsl=2

// Import modules
include { STAR_INDEX } from './modules/ref'
include { FASTP_PE; FASTP_SE } from './modules/trim'
include { STAR_ALIGN } from './modules/align'
include { MULTIQC } from './modules/qc'
include { COUNT_MATRIX; DESEQ2_INIT; DESEQ2_DE; PCA } from './modules/diffexp'

// Validate required parameters
def validateParams() {
    def errors = []

    if (!params.samples) errors << "Missing required parameter: --samples"
    if (!params.units) errors << "Missing required parameter: --units"

    // Check reference files - either star_index OR (genome_fasta AND genome_gtf)
    if (!params.star_index && (!params.genome_fasta || !params.genome_gtf)) {
        errors << "Missing reference files. Provide either:\n" +
                  "  --star_index (pre-built STAR index directory), OR\n" +
                  "  --genome_fasta AND --genome_gtf (to build index on-the-fly)"
    }

    if (errors) {
        log.error "Parameter validation failed:\n${errors.join('\n')}"
        exit 1
    }
}

validateParams()

// Log parameters
log.info """
    =============================================
    RNA-seq STAR-DESeq2 Pipeline (HealthOmics)
    =============================================
    samples       : ${params.samples}
    units         : ${params.units}
    outdir        : ${params.outdir}

    Reference files:
    star_index    : ${params.star_index ?: 'Will be built from genome files'}
    genome_fasta  : ${params.genome_fasta ?: 'N/A (using pre-built index)'}
    genome_gtf    : ${params.genome_gtf ?: 'N/A (using pre-built index)'}
    =============================================
"""

workflow {
    // Parse sample metadata
    samples_ch = Channel
        .fromPath(params.samples, checkIfExists: true)
        .splitCsv(header: true, sep: '\t')
        .map { row ->
            tuple(row.sample_name, row)
        }

    // Parse units (FASTQ file paths)
    reads_ch = Channel
        .fromPath(params.units, checkIfExists: true)
        .splitCsv(header: true, sep: '\t')
        .map { row ->
            def meta = [
                id: row.sample_name,
                unit: row.unit_name,
                strandedness: row.strandedness ?: 'reverse'
            ]
            def fq1 = file(row.fq1, checkIfExists: true)
            def fq2 = row.fq2 ? file(row.fq2, checkIfExists: true) : null
            tuple(meta, fq1, fq2)
        }

    // Separate paired-end and single-end reads
    reads_ch.branch {
        paired: it[2] != null
        single: it[2] == null
    }.set { reads_branched }

    // 1. Reference genome preparation
    // Use pre-built STAR index or build from genome files
    if (params.star_index) {
        // Use pre-built STAR index from S3
        star_index_ch = Channel.fromPath(params.star_index, type: 'dir', checkIfExists: true)
        gtf_ch = Channel.fromPath(params.genome_gtf, checkIfExists: true)
    } else {
        // Build STAR index from genome FASTA and GTF
        genome_fasta_ch = Channel.fromPath(params.genome_fasta, checkIfExists: true)
        genome_gtf_ch = Channel.fromPath(params.genome_gtf, checkIfExists: true)

        STAR_INDEX(genome_fasta_ch, genome_gtf_ch)
        star_index_ch = STAR_INDEX.out.index
        gtf_ch = genome_gtf_ch
    }

    // 2. Quality trimming with fastp
    if (!params.skip_trimming) {
        FASTP_PE(
            reads_branched.paired.map { meta, fq1, fq2 -> tuple(meta, [fq1, fq2]) }
        )
        FASTP_SE(
            reads_branched.single.map { meta, fq1, fq2 -> tuple(meta, fq1) }
        )
        trimmed_reads = FASTP_PE.out.reads.mix(FASTP_SE.out.reads)
        fastp_json = FASTP_PE.out.json.mix(FASTP_SE.out.json)
    } else {
        // Skip trimming - use raw reads
        trimmed_reads = reads_branched.paired
            .map { meta, fq1, fq2 -> tuple(meta, [fq1, fq2]) }
            .mix(reads_branched.single.map { meta, fq1, fq2 -> tuple(meta, fq1) })
        fastp_json = Channel.empty()
    }

    // 3. STAR alignment
    STAR_ALIGN(
        trimmed_reads,
        star_index_ch.first(),
        gtf_ch.first()
    )

    // 4. Count matrix generation
    // Collect per-unit counts into one ordered list, then derive three parallel
    // lists (sample_name, strandedness, file) so their indices stay aligned —
    // COUNT_MATRIX needs strandedness per file to pick the right STAR column.
    counts_collected = STAR_ALIGN.out.counts
        .map { meta, f -> [meta.id, meta.strandedness, f] }
        .toList()

    COUNT_MATRIX(
        counts_collected.map { rows -> rows.collect { it[0] } },
        counts_collected.map { rows -> rows.collect { it[1] } },
        counts_collected.map { rows -> rows.collect { it[2] } }
    )

    // 5. DESeq2 differential expression analysis
    DESEQ2_INIT(
        COUNT_MATRIX.out.matrix,
        file(params.samples)
    )

    // 6. PCA plot
    if (params.run_pca) {
        PCA(
            DESEQ2_INIT.out.rds,
            params.pca_labels
        )
    }

    // 7. Differential expression for each contrast
    contrasts_ch = Channel.of(params.contrasts)
        .flatten()
        .map { it.toString() }

    DESEQ2_DE(
        DESEQ2_INIT.out.rds,
        contrasts_ch
    )

    // 8. MultiQC report
    if (!params.skip_qc) {
        MULTIQC(
            fastp_json.collect().ifEmpty([]),
            STAR_ALIGN.out.log.collect { it[1] }
        )
    }
}

workflow.onComplete {
    log.info """
    =============================================
    Pipeline completed!
    Status: ${workflow.success ? 'SUCCESS' : 'FAILED'}
    Duration: ${workflow.duration}
    =============================================
    """
}
