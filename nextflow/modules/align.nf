/*
 * Alignment Module
 * RNA-seq alignment with STAR
 */

process STAR_ALIGN {
    tag "$meta.id"
    container "${params.star_container}"

    input:
    tuple val(meta), path(reads)
    path index
    path gtf

    output:
    tuple val(meta), path("*.bam"), emit: bam
    tuple val(meta), path("*ReadsPerGene.out.tab"), emit: counts
    tuple val(meta), path("*Log.final.out"), emit: log
    path "*Log.out"
    path "*SJ.out.tab"

    script:
    def prefix = "${meta.id}-${meta.unit}"
    def read_files = reads instanceof List ? reads.join(' ') : reads
    """
    STAR \\
        --runThreadN ${task.cpus} \\
        --genomeDir ${index} \\
        --sjdbGTFfile ${gtf} \\
        --readFilesIn ${read_files} \\
        --readFilesCommand zcat \\
        --outSAMtype BAM SortedByCoordinate \\
        --quantMode GeneCounts \\
        --outFileNamePrefix ${prefix}_

    mv ${prefix}_Aligned.sortedByCoord.out.bam ${prefix}.bam
    """
}
