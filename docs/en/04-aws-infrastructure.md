# 4. AWS Infrastructure Setup

## 4.1 Required AWS Resources

| Resource | Purpose | Required |
|----------|---------|----------|
| Amazon ECR | Container image storage | Yes |
| Amazon S3 | Input/output data storage | Yes |
| IAM Role | HealthOmics execution permissions | Yes |
| AWS HealthOmics | Workflow execution | Yes |

## 4.2 Container Images

### Public Containers (No Build Required)

Most tools use public BioContainers images directly:

| Image | Public Image | Version |
|-------|--------------|---------|
| fastp | `quay.io/biocontainers/fastp:0.23.4--hadf994f_3` | 0.23.4 |
| STAR | `quay.io/biocontainers/star:2.7.11b--h43eeafb_0` | 2.7.11b |
| samtools | `quay.io/biocontainers/samtools:1.19.2--h50ea8bc_1` | 1.19.2 |
| MultiQC | `quay.io/biocontainers/multiqc:1.21--pyhdfd78af_0` | 1.21 |

### Custom Containers (Build Required)

| Image | Base Image | Additions |
|-------|------------|-----------|
| utils | `alpine:3.19` | wget, gzip (for downloading references) |
| deseq2 | `bioconductor/bioconductor_docker:RELEASE_3_19` | DESeq2, ggplot2, pandas |

## 4.3 ECR Setup and Container Push

### Automated Setup Script (Recommended)

```bash
# Set region
export AWS_REGION=ap-northeast-2

# Create ECR repositories and push images
./scripts/setup-ecr.sh
```

This script automatically:
1. Creates ECR repositories
2. Pulls public images and pushes to ECR
3. Builds custom images and pushes to ECR
4. Outputs container URIs for Nextflow config

### Manual Setup

```bash
# Set environment variables
export AWS_REGION=ap-northeast-2
export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export ECR_URI="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

# ECR login
aws ecr get-login-password --region ${AWS_REGION} | \
    docker login --username AWS --password-stdin ${ECR_URI}

# Create ECR repositories
for repo in fastp star samtools deseq2 multiqc utils; do
    aws ecr create-repository \
        --repository-name rnaseq-workflow/${repo} \
        --region ${AWS_REGION} \
        --image-scanning-configuration scanOnPush=true
done

# Pull and push public image (example: fastp)
docker pull quay.io/biocontainers/fastp:0.23.4--hadf994f_3
docker tag quay.io/biocontainers/fastp:0.23.4--hadf994f_3 \
    ${ECR_URI}/rnaseq-workflow/fastp:0.23.4
docker push ${ECR_URI}/rnaseq-workflow/fastp:0.23.4

# Build and push custom image (example: utils)
docker build -t rnaseq-workflow/utils:1.0.0 containers/utils/
docker tag rnaseq-workflow/utils:1.0.0 ${ECR_URI}/rnaseq-workflow/utils:1.0.0
docker push ${ECR_URI}/rnaseq-workflow/utils:1.0.0
```

## 4.4 S3 Bucket Setup

```bash
# Input data bucket
aws s3 mb s3://rnaseq-workflow-input-${AWS_ACCOUNT_ID} --region ${AWS_REGION}

# Output results bucket
aws s3 mb s3://rnaseq-workflow-output-${AWS_ACCOUNT_ID} --region ${AWS_REGION}

# Reference data bucket (optional)
aws s3 mb s3://rnaseq-workflow-reference-${AWS_ACCOUNT_ID} --region ${AWS_REGION}
```

## 4.5 IAM Role Setup

### Automated Setup Script (Recommended)

```bash
./scripts/setup-iam.sh
```

### Manual Setup

**Trust Policy (trust-policy.json):**

```json
{
    "Version": "2012-10-17",
    "Statement": [{
        "Effect": "Allow",
        "Principal": {"Service": "omics.amazonaws.com"},
        "Action": "sts:AssumeRole"
    }]
}
```

**Permission Policy (omics-policy.json):**

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": ["s3:GetObject", "s3:ListBucket"],
            "Resource": [
                "arn:aws:s3:::rnaseq-workflow-*",
                "arn:aws:s3:::rnaseq-workflow-*/*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": ["s3:PutObject", "s3:GetObject"],
            "Resource": ["arn:aws:s3:::rnaseq-workflow-output-*/*"]
        },
        {
            "Effect": "Allow",
            "Action": ["ecr:GetAuthorizationToken"],
            "Resource": "*"
        },
        {
            "Effect": "Allow",
            "Action": [
                "ecr:BatchGetImage",
                "ecr:GetDownloadUrlForLayer",
                "ecr:BatchCheckLayerAvailability"
            ],
            "Resource": "arn:aws:ecr:*:*:repository/rnaseq-workflow/*"
        },
        {
            "Effect": "Allow",
            "Action": ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"],
            "Resource": "arn:aws:logs:*:*:log-group:/aws/omics/*"
        }
    ]
}
```

### Create Role

```bash
aws iam create-role --role-name OmicsWorkflowRole \
    --assume-role-policy-document file://trust-policy.json

aws iam put-role-policy --role-name OmicsWorkflowRole \
    --policy-name OmicsWorkflowPolicy \
    --policy-document file://omics-policy.json
```

## 4.6 Infrastructure Verification

```bash
# Check ECR repositories
aws ecr describe-repositories --region ${AWS_REGION} \
    --query 'repositories[?contains(repositoryName, `rnaseq-workflow`)].repositoryName'

# Check S3 buckets
aws s3 ls | grep rnaseq-workflow

# Check IAM role
aws iam get-role --role-name OmicsWorkflowRole
```

---

**Next**: [5. Deployment Guide](05-deployment-guide.md)
