# Snakemake to AWS HealthOmics Migration Guide

This repository provides a comprehensive guide for converting Snakemake workflows to Nextflow for execution on AWS HealthOmics. The guide uses the [RNA-seq STAR-DESeq2 workflow](https://github.com/snakemake-workflows/rna-seq-star-deseq2) as a practical example.

## Target Workflow

**RNA-seq analysis pipeline using STAR and DESeq2**
- Source: [snakemake-workflows/rna-seq-star-deseq2](https://github.com/snakemake-workflows/rna-seq-star-deseq2)
- Version: v3.1.1
- Purpose: Differential gene expression analysis from RNA-seq data

## Documentation

| Language | Description |
|----------|-------------|
| [한국어 가이드](docs/ko/) | Korean documentation for Korean customers |
| [English Guide](docs/en/) | English documentation for global customers |

## Project Structure

```
snakemake-modernization/
├── README.md                    # This file
├── docs/
│   ├── ko/                      # Korean documentation
│   │   ├── 01-introduction.md
│   │   ├── 02-snakemake-analysis.md
│   │   ├── 03-nextflow-conversion.md
│   │   ├── 04-aws-infrastructure.md
│   │   ├── 05-deployment-guide.md
│   │   └── 06-test-example.md
│   └── en/                      # English documentation
│       └── ...
├── nextflow/                    # Converted Nextflow workflow
│   ├── main.nf                  # Main workflow file
│   ├── nextflow.config          # Configuration
│   ├── conf/
│   │   └── omics.config         # AWS HealthOmics specific config
│   ├── modules/                 # Process modules
│   │   ├── ref/
│   │   ├── trim/
│   │   ├── align/
│   │   ├── qc/
│   │   └── diffexp/
│   └── bin/                     # Helper scripts
├── containers/                  # Dockerfile for each tool
│   ├── fastp/
│   ├── star/
│   ├── samtools/
│   ├── deseq2/
│   ├── multiqc/
│   └── rseqc/
├── test-data/                   # Test dataset
└── scripts/                     # Deployment scripts
    ├── setup-ecr.sh
    ├── setup-iam.sh
    └── deploy-workflow.sh
```

## Prerequisites

- AWS Account with HealthOmics access
- AWS CLI v2 configured
- Docker installed
- Basic understanding of:
  - Snakemake workflow syntax
  - Nextflow DSL2
  - AWS services (ECR, S3, IAM)

## Quick Start

1. Clone this repository
2. Follow the documentation in your preferred language
3. Set up AWS infrastructure using provided scripts
4. Deploy and run the workflow on AWS HealthOmics

## Supported AWS Regions

AWS HealthOmics is available in the following regions:
- ap-northeast-2 (Seoul)
- us-east-1 (N. Virginia)
- us-west-2 (Oregon)
- eu-west-1 (Ireland)
- eu-west-2 (London)
- eu-central-1 (Frankfurt)
- ap-southeast-1 (Singapore)
- il-central-1 (Tel Aviv)

## License

This guide is provided under the MIT License.

## Contributing

Contributions are welcome! Please feel free to submit issues or pull requests.

---

**Last Updated**: January 2026
