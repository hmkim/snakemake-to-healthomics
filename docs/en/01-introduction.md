# 1. Introduction

## 1.1 Overview

This guide provides detailed instructions for converting Snakemake workflows to Nextflow for execution on AWS HealthOmics. Written by AWS Solutions Architects, it serves as a practical reference for customers migrating bioinformatics pipelines to the AWS cloud.

### Target Audience

- Researchers migrating bioinformatics pipelines to the cloud
- Developers running Snakemake workflows on AWS
- Customers new to AWS HealthOmics
- Engineers learning workflow conversion methodologies

### Prerequisites

| Item | Description | Required |
|------|-------------|----------|
| AWS Account | Access to HealthOmics service | Required |
| AWS CLI v2 | Latest version installed and configured | Required |
| Docker | For building container images | Required |
| Git | Source code management | Required |
| Snakemake basics | Understanding original workflow | Recommended |
| Nextflow basics | Understanding conversion process | Recommended |

## 1.2 Why AWS HealthOmics?

### Benefits

1. **Fully Managed Service**
   - No infrastructure management
   - Automatic scaling
   - Optimized compute resources

2. **Cost Efficiency**
   - Pay-per-use pricing
   - Predictable per-sample costs
   - No idle resource costs

3. **Security & Compliance**
   - HIPAA-eligible service
   - Data encryption (at rest and in transit)
   - Audit trail capabilities

4. **Scalability**
   - Process tens of thousands of tests per day
   - Massive parallel processing support
   - No resource constraints

### Supported Workflow Languages

| Language | Version | Features |
|----------|---------|----------|
| **Nextflow** | DSL2 (v23.10, v24.10) | nf-core ecosystem, most widely used |
| **WDL** | 1.0, 1.1 | Broad Institute standard, Terra compatible |
| **CWL** | v1.2 | Standardized specification, excellent portability |

## 1.3 Target Workflow

### RNA-seq STAR-DESeq2 Pipeline

This guide converts the [snakemake-workflows/rna-seq-star-deseq2](https://github.com/snakemake-workflows/rna-seq-star-deseq2) workflow.

**Pipeline Overview:**
```
FASTQ files → QC/Trimming → STAR Alignment → Gene Counting → DESeq2 Analysis → Reports
```

**Main Analysis Steps:**

| Step | Tool | Description |
|------|------|-------------|
| 1. Data Acquisition | sra-tools | Download FASTQ from SRA (optional) |
| 2. Quality Control | fastp | Adapter removal, quality trimming |
| 3. Reference Prep | Ensembl API | Download genome and annotation |
| 4. Indexing | STAR, BWA | Build reference genome indices |
| 5. Alignment | STAR | RNA-seq read alignment |
| 6. QC Analysis | RSeQC | Alignment quality assessment |
| 7. Expression Analysis | DESeq2 | Differential expression analysis |
| 8. Reporting | MultiQC | Integrated QC report |

## 1.4 Migration Strategy

### Conversion Approach

The conversion from Snakemake to Nextflow follows these principles:

1. **Maintain Modularity**
   - Snakemake rule → Nextflow process
   - Each analysis step as an independent module

2. **Ensure Reproducibility**
   - Identical results for identical inputs
   - Version pinning and containerization

3. **AWS HealthOmics Optimization**
   - Use ECR container images
   - Apply HealthOmics-specific configurations
   - Follow output path conventions (`/mnt/workflow/pubdir`)

### Conversion Mapping

| Snakemake | Nextflow | Description |
|-----------|----------|-------------|
| `rule` | `process` | Task unit definition |
| `input:` | `input:` | Input file/value declaration |
| `output:` | `output:` | Output file declaration |
| `params:` | Variables in process | Parameter passing |
| `threads:` | `cpus` | CPU allocation |
| `resources:` | `memory`, `time` | Resource requests |
| `conda:` | `container` | Execution environment |
| `shell:` / `script:` | `script:` | Execution commands |
| `config` | `params` | Configuration values |
| `wildcards` | Channel values | Dynamic value handling |

## 1.5 Guide Structure

| Chapter | Title | Content |
|---------|-------|---------|
| 1 | Introduction | Overview, prerequisites, strategy (this document) |
| 2 | Snakemake Analysis | Detailed analysis of original workflow |
| 3 | Nextflow Conversion | Step-by-step conversion process and code |
| 4 | AWS Infrastructure | ECR, IAM, S3 configuration guide |
| 5 | Deployment Guide | Deploying workflow to HealthOmics |
| 6 | Test Example | End-to-end execution with sample data |

## 1.6 AWS Region Selection

### Supported Regions

| Region Code | Region Name | Notes |
|-------------|-------------|-------|
| **ap-northeast-2** | Asia Pacific (Seoul) | **Default region for this guide** |
| us-east-1 | US East (N. Virginia) | Most features supported |
| us-west-2 | US West (Oregon) | |
| eu-west-1 | Europe (Ireland) | |
| eu-west-2 | Europe (London) | |
| eu-central-1 | Europe (Frankfurt) | |
| ap-southeast-1 | Asia Pacific (Singapore) | |
| il-central-1 | Israel (Tel Aviv) | |

---

**Next**: [2. Snakemake Workflow Analysis](02-snakemake-analysis.md)
