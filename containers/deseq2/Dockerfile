# DESeq2 Container for RNA-seq Pipeline
#
# This container includes:
# - R with DESeq2, stringr, ashr for differential expression analysis
# - Python with pandas for count matrix generation
#
# Built from micromamba so package versions are pinned to match the upstream
# Snakemake workflow's conda envs (workflow/envs/deseq2.yaml + pandas.yaml).
# This pinning is what makes the converted Nextflow results numerically
# comparable to the original Snakemake results.

FROM mambaorg/micromamba:2.0.5

LABEL maintainer="AWS Solutions Architect"
LABEL description="DESeq2, ashr and pandas for differential expression analysis"
LABEL version="1.46.0"

USER root

# Versions pinned to match upstream snakemake-workflows/rna-seq-star-deseq2 envs
RUN micromamba install -y -n base -c conda-forge -c bioconda \
        bioconductor-deseq2=1.46.0 \
        r-stringr=1.5.1 \
        r-ashr=2.2_63 \
        r-ggplot2 \
        pandas \
        python=3.12 \
        procps-ng \
    && micromamba clean --all --yes

ENV PATH=/opt/conda/bin:$PATH

# Verify installations
RUN R -e "library(DESeq2); library(ashr); library(stringr); sessionInfo()" && \
    python3 -c "import pandas; print(f'pandas {pandas.__version__}')"

CMD ["R"]
