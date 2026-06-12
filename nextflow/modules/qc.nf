/*
 * Quality Control Module
 * MultiQC report generation
 */

process MULTIQC {
    container "${params.multiqc_container}"

    input:
    path fastp_logs
    path star_logs

    output:
    path "multiqc_report.html", emit: report
    // With --filename multiqc_report.html, MultiQC names the data dir
    // "multiqc_report_data" (not "multiqc_data"), so declare that.
    path "multiqc_report_data", emit: data

    script:
    """
    multiqc . \\
        --filename multiqc_report.html \\
        --force
    """
}
