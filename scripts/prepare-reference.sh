#!/bin/bash
#
# Reference Data Preparation Script for AWS HealthOmics
#
# AWS HealthOmics does not allow internet access during workflow execution.
# This script downloads reference files and uploads them to S3 for use with the pipeline.
#
# Usage:
#   ./prepare-reference.sh [OPTIONS]
#
# Options:
#   --species       Species name (default: homo_sapiens)
#   --build         Genome build (default: GRCh38)
#   --release       Ensembl release version (default: 109)
#   --s3-bucket     S3 bucket for storing reference files (required)
#   --s3-prefix     S3 prefix/path (default: reference)
#   --build-index   Build STAR index (default: false, recommended to build separately)
#   --star-threads  Number of threads for STAR index (default: 8)
#   --help          Show this help message

set -e

# Default values
SPECIES="homo_sapiens"
BUILD="GRCh38"
RELEASE="109"
S3_BUCKET=""
S3_PREFIX="reference"
BUILD_INDEX=false
STAR_THREADS=8
WORK_DIR=$(mktemp -d)

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --species)
            SPECIES="$2"
            shift 2
            ;;
        --build)
            BUILD="$2"
            shift 2
            ;;
        --release)
            RELEASE="$2"
            shift 2
            ;;
        --s3-bucket)
            S3_BUCKET="$2"
            shift 2
            ;;
        --s3-prefix)
            S3_PREFIX="$2"
            shift 2
            ;;
        --build-index)
            BUILD_INDEX=true
            shift
            ;;
        --star-threads)
            STAR_THREADS="$2"
            shift 2
            ;;
        --help)
            head -30 "$0" | tail -25
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            exit 1
            ;;
    esac
done

# Validate required parameters
if [[ -z "$S3_BUCKET" ]]; then
    echo "Error: --s3-bucket is required"
    exit 1
fi

# Capitalize first letter for Ensembl filename convention
SPECIES_CAP="$(tr '[:lower:]' '[:upper:]' <<< ${SPECIES:0:1})${SPECIES:1}"

echo "========================================"
echo "Reference Data Preparation"
echo "========================================"
echo "Species: ${SPECIES}"
echo "Build: ${BUILD}"
echo "Release: ${RELEASE}"
echo "S3 Location: s3://${S3_BUCKET}/${S3_PREFIX}/"
echo "Build STAR Index: ${BUILD_INDEX}"
echo "Work Directory: ${WORK_DIR}"
echo "========================================"
echo ""

cd "${WORK_DIR}"

# Download genome FASTA
echo "Downloading genome FASTA..."
FASTA_URL="ftp://ftp.ensembl.org/pub/release-${RELEASE}/fasta/${SPECIES}/dna/${SPECIES_CAP}.${BUILD}.dna.primary_assembly.fa.gz"
FASTA_URL_ALT="ftp://ftp.ensembl.org/pub/release-${RELEASE}/fasta/${SPECIES}/dna/${SPECIES_CAP}.${BUILD}.dna.toplevel.fa.gz"

if wget -q "${FASTA_URL}" -O genome.fa.gz 2>/dev/null; then
    echo "  Downloaded: ${FASTA_URL}"
elif wget -q "${FASTA_URL_ALT}" -O genome.fa.gz 2>/dev/null; then
    echo "  Downloaded: ${FASTA_URL_ALT}"
else
    echo "Error: Failed to download genome FASTA"
    exit 1
fi

echo "Decompressing genome FASTA..."
gunzip genome.fa.gz

# Download GTF annotation
echo "Downloading GTF annotation..."
GTF_URL="ftp://ftp.ensembl.org/pub/release-${RELEASE}/gtf/${SPECIES}/${SPECIES_CAP}.${BUILD}.${RELEASE}.gtf.gz"

if wget -q "${GTF_URL}" -O annotation.gtf.gz; then
    echo "  Downloaded: ${GTF_URL}"
else
    echo "Error: Failed to download GTF annotation"
    exit 1
fi

echo "Decompressing GTF..."
gunzip annotation.gtf.gz

# Upload to S3
echo ""
echo "Uploading to S3..."
S3_BASE="s3://${S3_BUCKET}/${S3_PREFIX}/${SPECIES}/${BUILD}/release-${RELEASE}"

aws s3 cp genome.fa "${S3_BASE}/genome.fa"
echo "  Uploaded: ${S3_BASE}/genome.fa"

aws s3 cp annotation.gtf "${S3_BASE}/annotation.gtf"
echo "  Uploaded: ${S3_BASE}/annotation.gtf"

# Build STAR index if requested
if [[ "${BUILD_INDEX}" == "true" ]]; then
    echo ""
    echo "Building STAR index (this may take 1-2 hours)..."
    echo "  Threads: ${STAR_THREADS}"

    # Check if STAR is available
    if ! command -v STAR &> /dev/null; then
        echo "Warning: STAR not found. Using Docker..."
        docker run --rm -v "${WORK_DIR}:/data" \
            quay.io/biocontainers/star:2.7.11b--h43eeafb_0 \
            STAR --runMode genomeGenerate \
                 --runThreadN ${STAR_THREADS} \
                 --genomeDir /data/star_index \
                 --genomeFastaFiles /data/genome.fa \
                 --sjdbGTFfile /data/annotation.gtf \
                 --sjdbOverhang 100
    else
        mkdir -p star_index
        STAR --runMode genomeGenerate \
             --runThreadN ${STAR_THREADS} \
             --genomeDir star_index \
             --genomeFastaFiles genome.fa \
             --sjdbGTFfile annotation.gtf \
             --sjdbOverhang 100
    fi

    echo "Uploading STAR index to S3..."
    aws s3 cp --recursive star_index/ "${S3_BASE}/star_index/"
    echo "  Uploaded: ${S3_BASE}/star_index/"
fi

# Cleanup
echo ""
echo "Cleaning up..."
rm -rf "${WORK_DIR}"

echo ""
echo "========================================"
echo "Reference preparation complete!"
echo "========================================"
echo ""
echo "Reference files location:"
echo "  Genome FASTA: ${S3_BASE}/genome.fa"
echo "  GTF Annotation: ${S3_BASE}/annotation.gtf"
if [[ "${BUILD_INDEX}" == "true" ]]; then
    echo "  STAR Index: ${S3_BASE}/star_index/"
fi
echo ""
echo "Use these paths in your workflow parameters:"
echo ""
echo "  --genome_fasta \"${S3_BASE}/genome.fa\""
echo "  --genome_gtf \"${S3_BASE}/annotation.gtf\""
if [[ "${BUILD_INDEX}" == "true" ]]; then
    echo "  --star_index \"${S3_BASE}/star_index/\""
fi
echo ""
