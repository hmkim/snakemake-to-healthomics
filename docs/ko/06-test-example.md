# 6. 테스트 예제

## 6.1 테스트 데이터 개요

이 장에서는 소규모 테스트 데이터셋을 사용하여 전체 파이프라인을 end-to-end로 실행합니다.

### 테스트 데이터 구성

| 항목 | 값 |
|------|-----|
| 샘플 수 | 4개 (treated 2개, untreated 2개) |
| 읽기 수 | 샘플당 10만 reads |
| 읽기 길이 | 100bp, paired-end |
| 참조 게놈 | 염색체 22만 사용 (테스트용) |

## 6.2 테스트 파일 준비

### samples.tsv

```tsv
sample_name	condition
sample1	treated
sample2	treated
sample3	untreated
sample4	untreated
```

### units.tsv

```tsv
sample_name	unit_name	fq1	fq2	strandedness
sample1	lane1	s3://rnaseq-test-data/sample1_R1.fq.gz	s3://rnaseq-test-data/sample1_R2.fq.gz	reverse
sample2	lane1	s3://rnaseq-test-data/sample2_R1.fq.gz	s3://rnaseq-test-data/sample2_R2.fq.gz	reverse
sample3	lane1	s3://rnaseq-test-data/sample3_R1.fq.gz	s3://rnaseq-test-data/sample3_R2.fq.gz	reverse
sample4	lane1	s3://rnaseq-test-data/sample4_R1.fq.gz	s3://rnaseq-test-data/sample4_R2.fq.gz	reverse
```

## 6.3 단계별 실행

### Step 1: 테스트 데이터 업로드

```bash
export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export INPUT_BUCKET="s3://rnaseq-workflow-input-${AWS_ACCOUNT_ID}"

# 메타데이터 파일 업로드
aws s3 cp test-data/samples.tsv ${INPUT_BUCKET}/
aws s3 cp test-data/units.tsv ${INPUT_BUCKET}/

# FASTQ 파일 업로드 (테스트 데이터가 있는 경우)
aws s3 cp test-data/fastq/ ${INPUT_BUCKET}/fastq/ --recursive
```

### Step 2: 워크플로우 실행

```bash
export WORKFLOW_ID="your-workflow-id"
export ROLE_ARN="arn:aws:iam::${AWS_ACCOUNT_ID}:role/OmicsWorkflowRole"
export OUTPUT_URI="s3://rnaseq-workflow-output-${AWS_ACCOUNT_ID}/test-run-$(date +%Y%m%d)"

aws omics start-run \
    --workflow-id ${WORKFLOW_ID} \
    --role-arn ${ROLE_ARN} \
    --output-uri ${OUTPUT_URI} \
    --parameters '{
        "samples": "'${INPUT_BUCKET}'/samples.tsv",
        "units": "'${INPUT_BUCKET}'/units.tsv",
        "fastp_container": "'${AWS_ACCOUNT_ID}'.dkr.ecr.ap-northeast-2.amazonaws.com/rnaseq-workflow/fastp:latest",
        "star_container": "'${AWS_ACCOUNT_ID}'.dkr.ecr.ap-northeast-2.amazonaws.com/rnaseq-workflow/star:latest",
        "deseq2_container": "'${AWS_ACCOUNT_ID}'.dkr.ecr.ap-northeast-2.amazonaws.com/rnaseq-workflow/deseq2:latest"
    }' \
    --name "rnaseq-test" \
    --region ap-northeast-2
```

### Step 3: 실행 모니터링

```bash
# 실행 ID 저장 (start-run 응답에서 얻음)
export RUN_ID="your-run-id"

# 상태 확인 (5분마다)
watch -n 300 "aws omics get-run --id ${RUN_ID} --region ap-northeast-2 --query 'status'"

# 태스크별 상태 확인
aws omics list-run-tasks --id ${RUN_ID} --region ap-northeast-2
```

### Step 4: 결과 확인

```bash
# 출력 파일 목록
aws s3 ls ${OUTPUT_URI}/ --recursive

# 주요 결과 파일 다운로드
mkdir -p results
aws s3 cp ${OUTPUT_URI}/deseq2/ results/deseq2/ --recursive
aws s3 cp ${OUTPUT_URI}/multiqc/ results/multiqc/ --recursive
```

## 6.4 예상 출력 파일

```
results/
├── fastp/
│   ├── sample1-lane1.fastp.json
│   ├── sample1-lane1.fastp.html
│   └── ...
├── star_align/
│   ├── sample1-lane1.bam
│   ├── sample1-lane1_ReadsPerGene.out.tab
│   └── ...
├── deseq2/
│   ├── counts_matrix.tsv
│   ├── normalized_counts.tsv
│   ├── treated-vs-untreated.diffexp.tsv
│   ├── treated-vs-untreated.ma_plot.svg
│   └── pca.condition.svg
└── multiqc/
    └── multiqc_report.html
```

## 6.5 결과 검증

### DESeq2 결과 확인

```bash
# 차등 발현 유전자 수 확인
head -20 results/deseq2/treated-vs-untreated.diffexp.tsv

# 유의미한 유전자 필터링 (padj < 0.05, |log2FC| > 1)
awk -F'\t' 'NR==1 || ($7 < 0.05 && ($3 > 1 || $3 < -1))' \
    results/deseq2/treated-vs-untreated.diffexp.tsv | wc -l
```

### MultiQC 보고서 확인

브라우저에서 `results/multiqc/multiqc_report.html` 파일을 열어 다음을 확인합니다:
- fastp QC 통계
- STAR 정렬률
- 유전자별 읽기 분포

## 6.6 예상 소요 시간 및 비용

| 단계 | 예상 시간 | vCPU | 메모리 |
|------|----------|------|--------|
| STAR 인덱스 | 30분 | 8 | 48 GB |
| 트리밍 (4샘플) | 10분 | 4 | 8 GB |
| STAR 정렬 (4샘플) | 20분 | 8x4 | 32 GB |
| DESeq2 | 5분 | 4 | 16 GB |
| MultiQC | 2분 | 2 | 4 GB |
| **총계** | **~1시간** | - | - |

## 6.7 문제 해결

### 일반적인 오류와 해결 방법

| 오류 | 원인 | 해결 방법 |
|------|------|----------|
| ECR 접근 오류 | IAM 권한 부족 | ECR 정책 확인 |
| S3 읽기 오류 | 버킷 정책 또는 경로 오류 | S3 경로 및 권한 확인 |
| 메모리 부족 | 리소스 설정 부족 | omics.config에서 메모리 증가 |
| STAR 인덱스 실패 | 디스크 공간 부족 | 스토리지 용량 증가 |

### 로그 확인

```bash
# 실패한 태스크의 로그 확인
aws omics get-run-task \
    --id ${RUN_ID} \
    --task-id ${TASK_ID} \
    --region ap-northeast-2
```

---

**축하합니다!** 모든 가이드를 완료했습니다.

## 추가 리소스

- [AWS HealthOmics 공식 문서](https://docs.aws.amazon.com/omics/)
- [Nextflow 공식 문서](https://www.nextflow.io/docs/latest/)
- [nf-core 파이프라인](https://nf-co.re/pipelines)
- [RNA-seq STAR-DESeq2 원본](https://github.com/snakemake-workflows/rna-seq-star-deseq2)
