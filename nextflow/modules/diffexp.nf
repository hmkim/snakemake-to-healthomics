/*
 * Differential Expression Module
 * Count matrix generation and DESeq2 analysis
 *
 * Logic mirrors the upstream Snakemake workflow's scripts:
 *   - count-matrix.py  (strandedness-aware column selection + tech-rep sum)
 *   - deseq2-init.R    (base-level relevel, low-count filter, normalized counts)
 *   - deseq2.R         (ashr lfcShrink, sorted by padj)
 *   - plot-pca.R       (rlog + plotPCA)
 */

process COUNT_MATRIX {
    container "${params.deseq2_container}"

    input:
    // Each item: tuple(sample_name, strandedness, path(ReadsPerGene.out.tab))
    val sample_names
    val strandedness
    path counts_files

    output:
    path "counts_matrix.tsv", emit: matrix

    script:
    def samples_py = sample_names.collect { "\"${it}\"" }.join(', ')
    def strand_py  = strandedness.collect { "\"${it}\"" }.join(', ')
    def files_py   = counts_files.collect { "\"${it}\"" }.join(', ')
    """
    #!/usr/bin/env python3
    import pandas as pd

    # STAR ReadsPerGene.out.tab columns (0-based after using col 0 as index):
    #   col 1 = unstranded, col 2 = stranded (yes), col 3 = reverse
    # This mirrors get_column() in the upstream count-matrix.py.
    def get_column(strandedness):
        if pd.isnull(strandedness) or strandedness == "none":
            return 1   # non-stranded protocol
        elif strandedness == "yes":
            return 2
        elif strandedness == "reverse":
            return 3
        else:
            raise ValueError(
                "'strandedness' should be empty or 'none', 'yes' or "
                "'reverse', got {}".format(repr(strandedness))
            )

    samples = [${samples_py}]
    strands = [${strand_py}]
    files   = [${files_py}]

    counts = [
        pd.read_table(f, index_col=0, usecols=[0, get_column(s)],
                      header=None, skiprows=4)
        for f, s in zip(files, strands)
    ]
    for t, sample in zip(counts, samples):
        t.columns = [sample]

    matrix = pd.concat(counts, axis=1)
    matrix.index.name = "gene"
    # collapse technical replicates (same sample_name across units)
    matrix = matrix.T.groupby(level=0, sort=False).sum().T
    matrix.to_csv("counts_matrix.tsv", sep="\\t")
    """
}

process DESEQ2_INIT {
    container "${params.deseq2_container}"

    input:
    path counts
    path samples

    output:
    path "deseq2.rds", emit: rds
    path "normalized_counts.tsv", emit: normalized

    script:
    """
    #!/usr/bin/env Rscript
    library("DESeq2")

    counts_data <- read.table("${counts}", header=TRUE, row.names="gene", check.names=FALSE)
    counts_data <- counts_data[, order(names(counts_data))]

    col_data <- read.table("${samples}", header=TRUE, row.names="sample_name", check.names=FALSE)
    col_data <- col_data[order(row.names(col_data)), , drop=FALSE]

    # Set the base level explicitly (avoids DESeq2's alphabetical default),
    # mirroring the upstream relevel against config base_level.
    col_data[["${params.deseq2_variable}"]] <- relevel(
        factor(col_data[["${params.deseq2_variable}"]]),
        "${params.deseq2_base_level}"
    )

    dds <- DESeqDataSetFromMatrix(
        countData = counts_data,
        colData   = col_data,
        design    = as.formula("${params.deseq2_model}")
    )

    # remove uninformative rows (upstream uses rowSums > 1)
    dds <- dds[rowSums(counts(dds)) > 1, ]

    dds <- DESeq(dds)
    saveRDS(dds, "deseq2.rds")

    norm_counts <- counts(dds, normalized=TRUE)
    write.table(
        data.frame("gene" = rownames(norm_counts), norm_counts),
        file = "normalized_counts.tsv",
        sep = "\\t",
        row.names = FALSE
    )
    """
}

process PCA {
    container "${params.deseq2_container}"

    input:
    path rds
    val labels

    output:
    path "pca.*.svg", emit: plot

    script:
    """
    #!/usr/bin/env Rscript
    library("DESeq2")

    dds <- readRDS("${rds}")
    counts <- rlog(dds, blind=FALSE)

    svg("pca.${labels}.svg")
    print(plotPCA(counts, intgroup="${labels}"))
    dev.off()
    """
}

process DESEQ2_DE {
    container "${params.deseq2_container}"

    input:
    path rds
    val contrast

    output:
    path "*.diffexp.tsv", emit: results
    path "*.ma_plot.svg", emit: ma_plot

    script:
    """
    #!/usr/bin/env Rscript
    library("DESeq2")

    dds <- readRDS("${rds}")

    # Parse contrast (format: "level_of_interest-vs-base_level")
    contrast_parts <- strsplit("${contrast}", "-vs-")[[1]]
    level_of_interest <- contrast_parts[1]
    base_level <- contrast_parts[2]

    contrast <- c("${params.deseq2_variable}", level_of_interest, base_level)

    res <- results(dds, contrast=contrast)
    # shrink fold changes (ashr), matching upstream deseq2.R
    res <- lfcShrink(dds, contrast=contrast, res=res, type="ashr")
    res <- res[order(res\$padj), ]

    write.table(
        data.frame("gene" = rownames(res), res),
        file = "${contrast}.diffexp.tsv",
        row.names = FALSE,
        sep = "\\t"
    )

    svg("${contrast}.ma_plot.svg")
    plotMA(res, ylim=c(-2, 2))
    dev.off()
    """
}
