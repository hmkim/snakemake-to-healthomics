# 4. AWS 인프라 설정

## 4.1 필수 AWS 리소스

| 리소스 | 용도 | 필수 여부 |
|--------|------|----------|
| Amazon ECR | 컨테이너 이미지 저장 | 필수 |
| Amazon S3 | 입력/출력 데이터 저장 | 필수 |
| IAM Role | HealthOmics 실행 권한 | 필수 |
| AWS HealthOmics | 워크플로우 실행 | 필수 |

## 4.2 컨테이너 이미지

### Public 컨테이너 (빌드 불필요)

대부분의 도구는 BioContainers 공개 이미지를 그대로 사용합니다:

| 이미지 | 공개 이미지 | 버전 |
|--------|------------|------|
| fastp | `quay.io/biocontainers/fastp:0.23.4--hadf994f_3` | 0.23.4 |
| STAR | `quay.io/biocontainers/star:2.7.11b--h43eeafb_0` | 2.7.11b |
| samtools | `quay.io/biocontainers/samtools:1.19.2--h50ea8bc_1` | 1.19.2 |
| MultiQC | `quay.io/biocontainers/multiqc:1.21--pyhdfd78af_0` | 1.21 |

### Custom 컨테이너 (빌드 필요)

| 이미지 | 베이스 이미지 | 추가 도구 |
|--------|--------------|----------|
| utils | `alpine:3.19` | wget, gzip (참조 파일 다운로드용) |
| deseq2 | `bioconductor/bioconductor_docker:RELEASE_3_19` | DESeq2, ggplot2, pandas |

## 4.3 ECR 설정 및 컨테이너 푸시

### 자동 설정 스크립트 (권장)

```bash
# 리전 설정
export AWS_REGION=ap-northeast-2

# ECR 리포지토리 생성 및 이미지 푸시
./scripts/setup-ecr.sh
```

이 스크립트는 다음을 자동으로 수행합니다:
1. ECR 리포지토리 생성
2. Public 이미지 pull 및 ECR로 push
3. Custom 이미지 빌드 및 push
4. Nextflow config용 URI 출력

### 수동 설정

```bash
# 환경 변수 설정
export AWS_REGION=ap-northeast-2
export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export ECR_URI="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

# ECR 로그인
aws ecr get-login-password --region ${AWS_REGION} | \
    docker login --username AWS --password-stdin ${ECR_URI}

# ECR 리포지토리 생성
for repo in fastp star samtools deseq2 multiqc utils; do
    aws ecr create-repository \
        --repository-name rnaseq-workflow/${repo} \
        --region ${AWS_REGION} \
        --image-scanning-configuration scanOnPush=true
done

# Public 이미지 pull 및 push (예: fastp)
docker pull quay.io/biocontainers/fastp:0.23.4--hadf994f_3
docker tag quay.io/biocontainers/fastp:0.23.4--hadf994f_3 \
    ${ECR_URI}/rnaseq-workflow/fastp:0.23.4
docker push ${ECR_URI}/rnaseq-workflow/fastp:0.23.4

# Custom 이미지 빌드 및 push (예: utils)
docker build -t rnaseq-workflow/utils:1.0.0 containers/utils/
docker tag rnaseq-workflow/utils:1.0.0 ${ECR_URI}/rnaseq-workflow/utils:1.0.0
docker push ${ECR_URI}/rnaseq-workflow/utils:1.0.0
```

## 4.4 S3 버킷 설정

### 버킷 생성

```bash
# 입력 데이터 버킷
aws s3 mb s3://rnaseq-workflow-input-${AWS_ACCOUNT_ID} --region ${AWS_REGION}

# 출력 결과 버킷
aws s3 mb s3://rnaseq-workflow-output-${AWS_ACCOUNT_ID} --region ${AWS_REGION}

# 참조 데이터 버킷 (선택)
aws s3 mb s3://rnaseq-workflow-reference-${AWS_ACCOUNT_ID} --region ${AWS_REGION}
```

## 4.5 IAM 역할 설정

### 자동 설정 스크립트 (권장)

```bash
./scripts/setup-iam.sh
```

### 수동 설정

**신뢰 정책 (trust-policy.json):**

```json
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
```

**권한 정책 (omics-policy.json):**

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetObject",
                "s3:ListBucket"
            ],
            "Resource": [
                "arn:aws:s3:::rnaseq-workflow-*",
                "arn:aws:s3:::rnaseq-workflow-*/*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:PutObject",
                "s3:GetObject"
            ],
            "Resource": [
                "arn:aws:s3:::rnaseq-workflow-output-*/*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "ecr:GetAuthorizationToken"
            ],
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
            "Action": [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
            ],
            "Resource": "arn:aws:logs:*:*:log-group:/aws/omics/*"
        }
    ]
}
```

### 역할 생성 명령

```bash
# 역할 생성
aws iam create-role \
    --role-name OmicsWorkflowRole \
    --assume-role-policy-document file://trust-policy.json

# 정책 연결
aws iam put-role-policy \
    --role-name OmicsWorkflowRole \
    --policy-name OmicsWorkflowPolicy \
    --policy-document file://omics-policy.json
```

## 4.6 인프라 검증

```bash
# ECR 리포지토리 확인
aws ecr describe-repositories --region ${AWS_REGION} \
    --query 'repositories[?contains(repositoryName, `rnaseq-workflow`)].repositoryName'

# S3 버킷 확인
aws s3 ls | grep rnaseq-workflow

# IAM 역할 확인
aws iam get-role --role-name OmicsWorkflowRole
```

---

**다음**: [5. 배포 가이드](05-deployment-guide.md)
