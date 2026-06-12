# 5. 배포 가이드

## 5.1 워크플로우 패키징

### 디렉토리 구조 확인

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

### 자동 배포 스크립트 (권장)

```bash
./scripts/deploy-workflow.sh
```

### ZIP 파일 수동 생성

```bash
cd nextflow
zip -r ../rnaseq-workflow.zip .
```

## 5.2 워크플로우 생성

### AWS CLI를 사용한 워크플로우 생성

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

### 파라미터 템플릿 (params-template.json)

```json
{
    "samples": {
        "description": "샘플 메타데이터 TSV 파일 (S3 경로)",
        "optional": false
    },
    "units": {
        "description": "시퀀싱 유닛 정보 TSV 파일 (S3 경로)",
        "optional": false
    },
    "ref_species": {
        "description": "참조 종 (기본값: homo_sapiens)",
        "optional": true
    },
    "ref_build": {
        "description": "게놈 빌드 (기본값: GRCh38)",
        "optional": true
    },
    "ref_release": {
        "description": "Ensembl 릴리스 (기본값: 109)",
        "optional": true
    },
    "fastp_container": {
        "description": "fastp ECR 이미지 URI",
        "optional": false
    },
    "star_container": {
        "description": "STAR ECR 이미지 URI",
        "optional": false
    },
    "samtools_container": {
        "description": "samtools ECR 이미지 URI",
        "optional": false
    },
    "deseq2_container": {
        "description": "DESeq2 ECR 이미지 URI",
        "optional": false
    },
    "multiqc_container": {
        "description": "MultiQC ECR 이미지 URI",
        "optional": false
    },
    "utils_container": {
        "description": "Utils ECR 이미지 URI (참조 파일 다운로드용)",
        "optional": false
    }
}
```

## 5.3 워크플로우 상태 확인

```bash
# 워크플로우 ID 저장
WORKFLOW_ID=$(aws omics list-workflows \
    --name ${WORKFLOW_NAME} \
    --region ${AWS_REGION} \
    --query 'items[0].id' \
    --output text)

# 상태 확인
aws omics get-workflow \
    --id ${WORKFLOW_ID} \
    --region ${AWS_REGION}
```

## 5.4 워크플로우 실행

### 실행 파라미터 파일 (run-params.json)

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

### 워크플로우 실행 명령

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

## 5.5 실행 모니터링

### 실행 상태 확인

```bash
RUN_ID="your-run-id"

aws omics get-run \
    --id ${RUN_ID} \
    --region ${AWS_REGION}
```

### 태스크 상태 확인

```bash
aws omics list-run-tasks \
    --id ${RUN_ID} \
    --region ${AWS_REGION}
```

### CloudWatch 로그 확인

```bash
aws logs get-log-events \
    --log-group-name /aws/omics/WorkflowLog \
    --log-stream-name ${RUN_ID} \
    --region ${AWS_REGION}
```

## 5.6 실행 상태 값

| 상태 | 설명 |
|------|------|
| PENDING | 실행 대기 중 |
| STARTING | 리소스 프로비저닝 중 |
| RUNNING | 실행 중 |
| STOPPING | 종료 중 |
| COMPLETED | 성공적으로 완료 |
| FAILED | 실패 |
| CANCELLED | 취소됨 |

## 5.7 결과 확인

```bash
# 출력 파일 목록 확인
aws s3 ls ${OUTPUT_URI}/ --recursive

# 결과 다운로드
aws s3 cp ${OUTPUT_URI}/ ./results/ --recursive
```

### 주요 출력 파일

| 파일 | 설명 |
|------|------|
| `*.trimmed.fq.gz` | 품질 트리밍된 FASTQ 파일 |
| `*.bam` | 정렬된 BAM 파일 |
| `*ReadsPerGene.out.tab` | STAR 유전자별 카운트 |
| `counts_matrix.tsv` | 병합된 카운트 매트릭스 |
| `normalized_counts.tsv` | 정규화된 카운트 |
| `*.diffexp.tsv` | 차등 발현 결과 |
| `pca.*.svg` | PCA 플롯 |
| `*.ma_plot.svg` | MA 플롯 |
| `multiqc_report.html` | QC 종합 보고서 |

---

**다음**: [6. 테스트 예제](06-test-example.md)
