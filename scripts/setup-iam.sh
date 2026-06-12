#!/bin/bash
#
# IAM Role Setup Script
# Creates IAM role for AWS HealthOmics workflow execution
#

set -e

# Configuration
AWS_REGION="${AWS_REGION:-ap-northeast-2}"
ROLE_NAME="OmicsWorkflowRole"

AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

echo "========================================"
echo "IAM Role Setup for HealthOmics"
echo "========================================"
echo "Region: ${AWS_REGION}"
echo "Role Name: ${ROLE_NAME}"
echo "========================================"

# Create trust policy
cat > /tmp/trust-policy.json << 'EOF'
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "Service": "omics.amazonaws.com"
            },
            "Action": "sts:AssumeRole"
        }
    ]
}
EOF

# Create permission policy
cat > /tmp/omics-policy.json << EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "S3ReadAccess",
            "Effect": "Allow",
            "Action": [
                "s3:GetObject",
                "s3:GetObjectVersion",
                "s3:ListBucket"
            ],
            "Resource": [
                "arn:aws:s3:::rnaseq-workflow-*",
                "arn:aws:s3:::rnaseq-workflow-*/*"
            ]
        },
        {
            "Sid": "S3WriteAccess",
            "Effect": "Allow",
            "Action": [
                "s3:PutObject",
                "s3:GetObject",
                "s3:DeleteObject"
            ],
            "Resource": [
                "arn:aws:s3:::rnaseq-workflow-output-*/*"
            ]
        },
        {
            "Sid": "ECRAccess",
            "Effect": "Allow",
            "Action": [
                "ecr:GetAuthorizationToken"
            ],
            "Resource": "*"
        },
        {
            "Sid": "ECRImageAccess",
            "Effect": "Allow",
            "Action": [
                "ecr:BatchGetImage",
                "ecr:GetDownloadUrlForLayer",
                "ecr:BatchCheckLayerAvailability"
            ],
            "Resource": "arn:aws:ecr:${AWS_REGION}:${AWS_ACCOUNT_ID}:repository/rnaseq-workflow/*"
        },
        {
            "Sid": "CloudWatchLogs",
            "Effect": "Allow",
            "Action": [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents",
                "logs:DescribeLogStreams"
            ],
            "Resource": "arn:aws:logs:${AWS_REGION}:${AWS_ACCOUNT_ID}:log-group:/aws/omics/*"
        }
    ]
}
EOF

# Create IAM role
echo "Creating IAM role..."
aws iam create-role \
    --role-name "${ROLE_NAME}" \
    --assume-role-policy-document file:///tmp/trust-policy.json \
    2>/dev/null || echo "Role already exists, updating..."

# Attach inline policy
echo "Attaching policy..."
aws iam put-role-policy \
    --role-name "${ROLE_NAME}" \
    --policy-name "OmicsWorkflowPolicy" \
    --policy-document file:///tmp/omics-policy.json

# Clean up temp files
rm /tmp/trust-policy.json /tmp/omics-policy.json

ROLE_ARN="arn:aws:iam::${AWS_ACCOUNT_ID}:role/${ROLE_NAME}"

echo ""
echo "========================================"
echo "IAM Setup Complete!"
echo "========================================"
echo ""
echo "Role ARN: ${ROLE_ARN}"
echo ""
echo "Use this ARN when starting workflow runs."
