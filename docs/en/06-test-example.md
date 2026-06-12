# 6. Test Example

## 6.1 Test Data Overview

| Item | Value |
|------|-------|
| Samples | 4 (2 treated, 2 untreated) |
| Reads | 100K reads per sample |
| Read Length | 100bp, paired-end |
| Reference | Chromosome 22 only (for testing) |

## 6.2 Test File Preparation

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

## 6.3 Step-by-Step Execution

### Step 1: Upload Test Data

```bash
export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export INPUT_BUCKET="s3://rnaseq-workflow-input-${AWS_ACCOUNT_ID}"

aws s3 cp test-data/samples.tsv ${INPUT_BUCKET}/
aws s3 cp test-data/units.tsv ${INPUT_BUCKET}/
```

### Step 2: Run Workflow

```bash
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

### Step 3: Monitor

```bash
watch -n 300 "aws omics get-run --id ${RUN_ID} --region ap-northeast-2 --query 'status'"
```

## 6.4 Expected Output Files

```
results/
├── fastp/
│   ├── sample1-lane1.fastp.json
│   └── ...
├── star_align/
│   ├── sample1-lane1.bam
│   ├── sample1-lane1_ReadsPerGene.out.tab
│   └── ...
├── deseq2/
│   ├── counts_matrix.tsv
│   ├── normalized_counts.tsv
│   ├── treated-vs-untreated.diffexp.tsv
│   └── pca.condition.svg
└── multiqc/
    └── multiqc_report.html
```

## 6.5 Expected Time and Cost

| Step | Est. Time | vCPU | Memory |
|------|-----------|------|--------|
| STAR index | 30 min | 8 | 48 GB |
| Trimming (4 samples) | 10 min | 4 | 8 GB |
| STAR align (4 samples) | 20 min | 8x4 | 32 GB |
| DESeq2 | 5 min | 4 | 16 GB |
| MultiQC | 2 min | 2 | 4 GB |
| **Total** | **~1 hour** | - | - |

## 6.6 Troubleshooting

| Error | Cause | Solution |
|-------|-------|----------|
| ECR access error | Insufficient IAM permissions | Check ECR policy |
| S3 read error | Bucket policy or path error | Verify S3 paths and permissions |
| Out of memory | Insufficient resources | Increase memory in omics.config |
| STAR index failure | Insufficient disk space | Increase storage capacity |

---

**Congratulations!** You have completed all guides.

## Additional Resources

- [AWS HealthOmics Documentation](https://docs.aws.amazon.com/omics/)
- [Nextflow Documentation](https://www.nextflow.io/docs/latest/)
- [nf-core Pipelines](https://nf-co.re/pipelines)
- [Original RNA-seq STAR-DESeq2](https://github.com/snakemake-workflows/rna-seq-star-deseq2)
