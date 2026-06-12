#!/bin/bash
#
# Deploy Workflow Script
# Packages and deploys workflow to AWS HealthOmics
#

set -e

# Configuration
AWS_REGION="${AWS_REGION:-ap-northeast-2}"
WORKFLOW_NAME="${WORKFLOW_NAME:-rna-seq-star-deseq2}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "${SCRIPT_DIR}")"
NEXTFLOW_DIR="${PROJECT_DIR}/nextflow"

AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

echo "========================================"
echo "Deploy Workflow to HealthOmics"
echo "========================================"
echo "Region: ${AWS_REGION}"
echo "Workflow: ${WORKFLOW_NAME}"
echo "========================================"

# Create parameter template
# Must match the params declared in nextflow.config / consumed by main.nf.
cat > /tmp/params-template.json << EOF
{
    "samples": {
        "description": "Sample metadata TSV file (S3 path)",
        "optional": false
    },
    "units": {
        "description": "Sequencing unit info TSV file (S3 path)",
        "optional": false
    },
    "star_index": {
        "description": "Pre-built STAR index directory (S3 path) - production path",
        "optional": true
    },
    "genome_fasta": {
        "description": "Genome FASTA (S3 path) - only if building index on the fly",
        "optional": true
    },
    "genome_gtf": {
        "description": "GTF annotation (S3 path) - required (also used with a pre-built index)",
        "optional": true
    },
    "contrasts": {
        "description": "DESeq2 contrast(s), format 'level-vs-baselevel' (default: treated-vs-untreated)",
        "optional": true
    },
    "deseq2_model": {
        "description": "DESeq2 design formula (default: ~condition)",
        "optional": true
    },
    "deseq2_variable": {
        "description": "variable_of_interest column in samples.tsv (default: condition)",
        "optional": true
    },
    "deseq2_base_level": {
        "description": "Reference level for the contrast (default: untreated)",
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
    }
}
EOF

# Package workflow
echo "Packaging workflow..."
cd "${NEXTFLOW_DIR}"
rm -f ../rnaseq-workflow.zip
zip -r ../rnaseq-workflow.zip . -x "*.git*" -x "*__pycache__*"
cd "${PROJECT_DIR}"

# Create workflow
echo "Creating workflow in HealthOmics..."
RESULT=$(aws omics create-workflow \
    --name "${WORKFLOW_NAME}" \
    --engine NEXTFLOW \
    --definition-zip "fileb://rnaseq-workflow.zip" \
    --parameter-template "file:///tmp/params-template.json" \
    --region "${AWS_REGION}" \
    --output json)

WORKFLOW_ID=$(echo "${RESULT}" | jq -r '.id')
WORKFLOW_ARN=$(echo "${RESULT}" | jq -r '.arn')

# Wait for workflow to be active
echo "Waiting for workflow to become active..."
while true; do
    STATUS=$(aws omics get-workflow \
        --id "${WORKFLOW_ID}" \
        --region "${AWS_REGION}" \
        --query 'status' \
        --output text)

    echo "  Status: ${STATUS}"

    if [ "${STATUS}" = "ACTIVE" ]; then
        break
    elif [ "${STATUS}" = "FAILED" ]; then
        echo "ERROR: Workflow creation failed!"
        exit 1
    fi

    sleep 10
done

# Clean up
rm /tmp/params-template.json
rm rnaseq-workflow.zip

echo ""
echo "========================================"
echo "Deployment Complete!"
echo "========================================"
echo ""
echo "Workflow ID: ${WORKFLOW_ID}"
echo "Workflow ARN: ${WORKFLOW_ARN}"
echo ""
echo "To run the workflow:"
echo "  aws omics start-run \\"
echo "    --workflow-id ${WORKFLOW_ID} \\"
echo "    --role-arn arn:aws:iam::${AWS_ACCOUNT_ID}:role/OmicsWorkflowRole \\"
echo "    --output-uri s3://rnaseq-workflow-output-${AWS_ACCOUNT_ID}/run-\$(date +%Y%m%d) \\"
echo "    --parameters file://run-params.json \\"
echo "    --region ${AWS_REGION}"
