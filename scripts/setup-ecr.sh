#!/bin/bash
#
# ECR Repository Setup and Container Push Script
# Creates ECR repositories and pushes container images for RNA-seq workflow
#

set -e

# Configuration
AWS_REGION="${AWS_REGION:-ap-northeast-2}"
REPO_PREFIX="rnaseq-workflow"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONTAINERS_DIR="${SCRIPT_DIR}/../containers"

# Get AWS Account ID
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
ECR_URI="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

# Container definitions: name|public_image|version|needs_build
# needs_build=false: pull public image and push to ECR
# needs_build=true: build from Dockerfile
declare -A CONTAINERS=(
    ["fastp"]="quay.io/biocontainers/fastp:0.23.4--hadf994f_3|0.23.4|false"
    ["star"]="quay.io/biocontainers/star:2.7.11b--h43eeafb_0|2.7.11b|false"
    ["samtools"]="quay.io/biocontainers/samtools:1.19.2--h50ea8bc_1|1.19.2|false"
    ["deseq2"]="bioconductor/bioconductor_docker:RELEASE_3_19|1.46.0|true"
    ["multiqc"]="quay.io/biocontainers/multiqc:1.21--pyhdfd78af_0|1.21|false"
)

echo "========================================"
echo "ECR Repository Setup and Container Push"
echo "========================================"
echo "Region: ${AWS_REGION}"
echo "Account: ${AWS_ACCOUNT_ID}"
echo "ECR URI: ${ECR_URI}"
echo "========================================"
echo ""

# Login to ECR
echo "Logging into ECR..."
aws ecr get-login-password --region "${AWS_REGION}" | \
    docker login --username AWS --password-stdin "${ECR_URI}"
echo ""

# Process each container
for name in "${!CONTAINERS[@]}"; do
    IFS='|' read -r public_image version needs_build <<< "${CONTAINERS[$name]}"
    repo_name="${REPO_PREFIX}/${name}"
    ecr_image="${ECR_URI}/${repo_name}:${version}"

    echo "========================================"
    echo "Processing: ${name} (version ${version})"
    echo "========================================"

    # Create repository if it doesn't exist
    echo "Creating ECR repository: ${repo_name}"
    aws ecr create-repository \
        --repository-name "${repo_name}" \
        --region "${AWS_REGION}" \
        --image-scanning-configuration scanOnPush=true \
        --encryption-configuration encryptionType=AES256 \
        2>/dev/null || echo "  Repository already exists"

    if [ "${needs_build}" = "true" ]; then
        # Build custom image from Dockerfile
        echo "Building custom image from Dockerfile..."
        docker build -t "${repo_name}:${version}" "${CONTAINERS_DIR}/${name}"
        docker tag "${repo_name}:${version}" "${ecr_image}"
    else
        # Pull public image and retag
        echo "Pulling public image: ${public_image}"
        docker pull "${public_image}"
        docker tag "${public_image}" "${ecr_image}"
    fi

    # Push to ECR
    echo "Pushing to ECR: ${ecr_image}"
    docker push "${ecr_image}"

    echo "Done: ${name}"
    echo ""
done

echo "========================================"
echo "All containers pushed successfully!"
echo "========================================"
echo ""
echo "Container URIs for nextflow.config:"
echo ""
echo "params {"
for name in "${!CONTAINERS[@]}"; do
    IFS='|' read -r public_image version needs_build <<< "${CONTAINERS[$name]}"
    printf "    %-20s = \"%s/%s/%s:%s\"\n" "${name}_container" "${ECR_URI}" "${REPO_PREFIX}" "${name}" "${version}"
done
echo "}"
echo ""
