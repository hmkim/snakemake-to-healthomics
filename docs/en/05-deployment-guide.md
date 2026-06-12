# 5. Deployment Guide

## 5.1 Workflow Packaging

### Directory Structure

```
nextflow/
├── main.nf
├── nextflow.config
├── conf/
│   └── omics.config
└── modules/
    ├── ref.nf
    ├── trim.nf
    ├── align.nf
    ├── qc.nf
    └── diffexp.nf
```

### Automated Deployment Script (Recommended)

```bash
./scripts/deploy-workflow.sh
```

### Manual ZIP Creation

```bash
cd nextflow
zip -r ../rnaseq-workflow.zip .
```

## 5.2 Create Workflow

```bash
export AWS_REGION=ap-northeast-2
export WORKFLOW_NAME="rna-seq-star-deseq2"

aws omics create-workflow \
    --name ${WORKFLOW_NAME} \
    --engine NEXTFLOW \
    --definition-zip fileb://rnaseq-workflow.zip \
    --parameter-template file://params-template.json \
    --region ${AWS_REGION}
```

### Parameter Template (params-template.json)

```json
{
    "samples": {
        "description": "Sample metadata TSV file (S3 path)",
        "optional": false
    },
    "units": {
        "description": "Sequencing unit info TSV file (S3 path)",
        "optional": false
    },
    "ref_species": {
        "description": "Reference species (default: homo_sapiens)",
        "optional": true
    },
    "ref_build": {
        "description": "Genome build (default: GRCh38)",
        "optional": true
    },
    "ref_release": {
        "description": "Ensembl release (default: 109)",
        "optional": true
    },
    "fastp_container": {
        "description": "fastp ECR image URI",
        "optional": false
    },
    "star_container": {
        "description": "STAR ECR image URI",
        "optional": false
    },
    "samtools_container": {
        "description": "samtools ECR image URI",
        "optional": false
    },
    "deseq2_container": {
        "description": "DESeq2 ECR image URI",
        "optional": false
    },
    "multiqc_container": {
        "description": "MultiQC ECR image URI",
        "optional": false
    },
    "utils_container": {
        "description": "Utils ECR image URI (for downloading reference files)",
        "optional": false
    }
}
```

## 5.3 Check Workflow Status

```bash
WORKFLOW_ID=$(aws omics list-workflows --name ${WORKFLOW_NAME} \
    --region ${AWS_REGION} --query 'items[0].id' --output text)

aws omics get-workflow --id ${WORKFLOW_ID} --region ${AWS_REGION}
```

## 5.4 Run Workflow

### Run Parameters File (run-params.json)

```json
{
    "samples": "s3://rnaseq-workflow-input-ACCOUNT_ID/samples.tsv",
    "units": "s3://rnaseq-workflow-input-ACCOUNT_ID/units.tsv",
    "ref_species": "homo_sapiens",
    "ref_build": "GRCh38",
    "ref_release": "109",
    "fastp_container": "ACCOUNT_ID.dkr.ecr.ap-northeast-2.amazonaws.com/rnaseq-workflow/fastp:0.23.4",
    "star_container": "ACCOUNT_ID.dkr.ecr.ap-northeast-2.amazonaws.com/rnaseq-workflow/star:2.7.11b",
    "samtools_container": "ACCOUNT_ID.dkr.ecr.ap-northeast-2.amazonaws.com/rnaseq-workflow/samtools:1.19.2",
    "deseq2_container": "ACCOUNT_ID.dkr.ecr.ap-northeast-2.amazonaws.com/rnaseq-workflow/deseq2:1.44.0",
    "multiqc_container": "ACCOUNT_ID.dkr.ecr.ap-northeast-2.amazonaws.com/rnaseq-workflow/multiqc:1.21",
    "utils_container": "ACCOUNT_ID.dkr.ecr.ap-northeast-2.amazonaws.com/rnaseq-workflow/utils:1.0.0"
}
```

### Start Workflow Run

```bash
export ROLE_ARN="arn:aws:iam::${AWS_ACCOUNT_ID}:role/OmicsWorkflowRole"
export OUTPUT_URI="s3://rnaseq-workflow-output-${AWS_ACCOUNT_ID}/run-$(date +%Y%m%d-%H%M%S)"

aws omics start-run \
    --workflow-id ${WORKFLOW_ID} \
    --role-arn ${ROLE_ARN} \
    --output-uri ${OUTPUT_URI} \
    --parameters file://run-params.json \
    --name "rnaseq-test-run" \
    --region ${AWS_REGION}
```

## 5.5 Monitor Execution

### Check Run Status

```bash
RUN_ID="your-run-id"

aws omics get-run --id ${RUN_ID} --region ${AWS_REGION}
```

### List Tasks

```bash
aws omics list-run-tasks --id ${RUN_ID} --region ${AWS_REGION}
```

### View CloudWatch Logs

```bash
aws logs get-log-events \
    --log-group-name /aws/omics/WorkflowLog \
    --log-stream-name ${RUN_ID} \
    --region ${AWS_REGION}
```

## 5.6 Run Status Values

| Status | Description |
|--------|-------------|
| PENDING | Waiting to start |
| STARTING | Provisioning resources |
| RUNNING | In progress |
| STOPPING | Shutting down |
| COMPLETED | Successfully completed |
| FAILED | Failed |
| CANCELLED | Cancelled |

## 5.7 Retrieve Results

```bash
# List output files
aws s3 ls ${OUTPUT_URI}/ --recursive

# Download results
aws s3 cp ${OUTPUT_URI}/ ./results/ --recursive
```

### Key Output Files

| File | Description |
|------|-------------|
| `*.trimmed.fq.gz` | Quality-trimmed FASTQ files |
| `*.bam` | Aligned BAM files |
| `*ReadsPerGene.out.tab` | STAR gene-level counts |
| `counts_matrix.tsv` | Merged count matrix |
| `normalized_counts.tsv` | Normalized counts |
| `*.diffexp.tsv` | Differential expression results |
| `pca.*.svg` | PCA plot |
| `*.ma_plot.svg` | MA plot |
| `multiqc_report.html` | Aggregated QC report |

---

**Next**: [6. Test Example](06-test-example.md)
