/*
 * Reference Genome Module
 *
 * AWS HealthOmics does not allow internet access during task execution.
 * Reference files must be pre-staged in S3.
 *
 * Two modes are supported:
 * 1. Pre-built STAR index (recommended for production)
 * 2. Build STAR index from genome FASTA and GTF files
 */

process STAR_INDEX {
    tag "STAR index"
    container "${params.star_container}"

    input:
    path fasta
    path gtf

    output:
    path "star_index", emit: index

    script:
    """
    mkdir -p star_index

    STAR \\
        --runMode genomeGenerate \\
        --runThreadN ${task.cpus} \\
        --genomeDir star_index \\
        --genomeFastaFiles ${fasta} \\
        --sjdbGTFfile ${gtf} \\
        --sjdbOverhang 100
    """
}
