# Container Images for RNA-seq Pipeline

This directory contains Dockerfiles for the tools required by the RNA-seq STAR-DESeq2 pipeline.

## Public Container Images

We use public BioContainers images wherever possible. These are well-maintained and can be used directly:

| Tool | Public Image | Version | Custom Build |
|------|--------------|---------|--------------|
| fastp | `quay.io/biocontainers/fastp:0.23.4--hadf994f_3` | 0.23.4 | No |
| STAR | `quay.io/biocontainers/star:2.7.11b--h43eeafb_0` | 2.7.11b | No |
| samtools | `quay.io/biocontainers/samtools:1.19.2--h50ea8bc_1` | 1.19.2 | No |
| MultiQC | `quay.io/biocontainers/multiqc:1.21--pyhdfd78af_0` | 1.21 | No |

## Custom Container Images

Only two containers require custom builds:

| Tool | Base Image | Additions | Size |
|------|------------|-----------|------|
| utils | `alpine:3.19` | wget, gzip (for downloading references) | ~5 MB |
| deseq2 | `bioconductor/bioconductor_docker:RELEASE_3_19` | DESeq2, ggplot2, pandas | ~3 GB |

## Building and Pushing to ECR

AWS HealthOmics requires containers to be in Amazon ECR.

### Quick Start

Run the setup script to build and push all containers:

```bash
# Set your AWS region (default: ap-northeast-2)
export AWS_REGION=ap-northeast-2

# Run the setup script
./scripts/setup-ecr.sh
```

This will:
1. Create ECR repositories
2. Pull public images (fastp, star, samtools, multiqc)
3. Build custom images (utils, deseq2)
4. Push all images to ECR
5. Output the container URIs for your Nextflow config

### Manual Build (if needed)

```bash
# Set variables
export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export AWS_REGION=ap-northeast-2
export ECR_URI="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

# Login to ECR
aws ecr get-login-password --region ${AWS_REGION} | \
    docker login --username AWS --password-stdin ${ECR_URI}

# Example: Build and push deseq2
aws ecr create-repository --repository-name rnaseq-workflow/deseq2 --region ${AWS_REGION} || true
docker build -t rnaseq-workflow/deseq2:1.44.0 containers/deseq2/
docker tag rnaseq-workflow/deseq2:1.44.0 ${ECR_URI}/rnaseq-workflow/deseq2:1.44.0
docker push ${ECR_URI}/rnaseq-workflow/deseq2:1.44.0
```

## Container Configuration in Nextflow

After pushing to ECR, configure the container URIs in your Nextflow params:

```groovy
params {
    fastp_container    = "${ECR_URI}/rnaseq-workflow/fastp:0.23.4"
    star_container     = "${ECR_URI}/rnaseq-workflow/star:2.7.11b"
    samtools_container = "${ECR_URI}/rnaseq-workflow/samtools:1.19.2"
    deseq2_container   = "${ECR_URI}/rnaseq-workflow/deseq2:1.44.0"
    multiqc_container  = "${ECR_URI}/rnaseq-workflow/multiqc:1.21"
    utils_container    = "${ECR_URI}/rnaseq-workflow/utils:1.0.0"
}
```

## Local Testing

For local testing with Docker, you can use public images directly:

```bash
nextflow run main.nf -profile docker \
    --fastp_container "quay.io/biocontainers/fastp:0.23.4--hadf994f_3" \
    --star_container "quay.io/biocontainers/star:2.7.11b--h43eeafb_0" \
    --samtools_container "quay.io/biocontainers/samtools:1.19.2--h50ea8bc_1" \
    --deseq2_container "bioconductor/bioconductor_docker:RELEASE_3_19" \
    --multiqc_container "quay.io/biocontainers/multiqc:1.21--pyhdfd78af_0" \
    --utils_container "alpine:3.19"
```

Note: For local testing with the utils container, you may need to install wget: `docker run alpine:3.19 apk add wget`

## Container Sizes (Approximate)

| Container | Size |
|-----------|------|
| fastp | ~100 MB |
| STAR | ~50 MB |
| samtools | ~150 MB |
| MultiQC | ~500 MB |
| utils | ~5 MB |
| DESeq2 | ~3 GB |

## Troubleshooting

### Permission Denied in BioContainers

BioContainers images run as non-root user. If you encounter permission issues:

```bash
docker run --user root <image> <command>
```

### ECR Authentication Timeout

ECR login tokens expire after 12 hours. Re-authenticate with:

```bash
aws ecr get-login-password --region ${AWS_REGION} | \
    docker login --username AWS --password-stdin ${ECR_URI}
```

### HealthOmics Container Requirements

AWS HealthOmics has specific container requirements:
- Containers must be in ECR (same account/region as the workflow)
- Containers should not require root privileges at runtime
- All required tools must be in PATH
