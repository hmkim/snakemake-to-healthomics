/*
 * Trimming Module
 * Quality trimming with fastp
 */

process FASTP_PE {
    tag "$meta.id"
    container "${params.fastp_container}"

    input:
    tuple val(meta), path(reads)

    output:
    tuple val(meta), path("*_R{1,2}.trimmed.fq.gz"), emit: reads
    path "*.json", emit: json
    path "*.html", emit: html

    script:
    def prefix = "${meta.id}-${meta.unit}"
    """
    fastp \\
        -i ${reads[0]} \\
        -I ${reads[1]} \\
        -o ${prefix}_R1.trimmed.fq.gz \\
        -O ${prefix}_R2.trimmed.fq.gz \\
        --detect_adapter_for_pe \\
        --trim_poly_x --poly_x_min_len 7 \\
        --trim_poly_g --poly_g_min_len 7 \\
        --json ${prefix}.fastp.json \\
        --html ${prefix}.fastp.html \\
        --thread ${task.cpus}
    """
}

process FASTP_SE {
    tag "$meta.id"
    container "${params.fastp_container}"

    input:
    tuple val(meta), path(reads)

    output:
    tuple val(meta), path("*.trimmed.fq.gz"), emit: reads
    path "*.json", emit: json
    path "*.html", emit: html

    script:
    def prefix = "${meta.id}-${meta.unit}"
    """
    fastp \\
        -i ${reads} \\
        -o ${prefix}.trimmed.fq.gz \\
        --trim_poly_x --poly_x_min_len 7 \\
        --trim_poly_g --poly_g_min_len 7 \\
        --json ${prefix}.fastp.json \\
        --html ${prefix}.fastp.html \\
        --thread ${task.cpus}
    """
}
