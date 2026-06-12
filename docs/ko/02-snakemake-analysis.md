# 2. Snakemake 워크플로우 분석

## 2.1 워크플로우 개요

RNA-seq STAR-DESeq2 워크플로우는 6개의 규칙 모듈로 구성됩니다.

```
workflow/
├── Snakefile              # 메인 진입점
├── rules/
│   ├── common.smk         # 공통 함수 및 설정
│   ├── ref.smk            # 참조 게놈 처리
│   ├── trim.smk           # 시퀀스 트리밍
│   ├── align.smk          # STAR 정렬
│   ├── qc.smk             # 품질 관리
│   └── diffexp.smk        # 차등 발현 분석
└── envs/                  # Conda 환경 정의
    ├── biomart.yaml
    ├── deseq2.yaml
    ├── gffutils.yaml
    ├── pandas.yaml
    └── rseqc.yaml
```

## 2.2 메인 Snakefile 분석

```python
# 최소 Snakemake 버전 요구
from snakemake.utils import min_version
min_version("8.8.0")

# 설정 파일 로드
configfile: "config/config.yaml"

# 보고서 템플릿
report: "report/workflow.rst"

# 기본 컨테이너
container: "docker://continuumio/miniconda3"

# 규칙 모듈 포함
include: "rules/common.smk"
include: "rules/ref.smk"
include: "rules/trim.smk"
include: "rules/qc.smk"
include: "rules/align.smk"
include: "rules/diffexp.smk"

# 최종 출력 정의
rule all:
    input:
        get_final_output(),
```

## 2.3 각 모듈 상세 분석

### 2.3.1 ref.smk - 참조 게놈 처리

| 규칙 | 입력 | 출력 | 도구 |
|------|------|------|------|
| get_genome | - | genome.fasta | Ensembl API |
| get_annotation | - | genome.gtf | Ensembl API |
| genome_faidx | genome.fasta | genome.fasta.fai | samtools |
| bwa_index | genome.fasta | .amb, .ann, .bwt, .pac, .sa | BWA |
| star_index | genome.fasta, genome.gtf | star_genome/ | STAR |

**주요 설정:**
```yaml
ref:
  species: homo_sapiens
  build: GRCh38
  release: "109"
```

### 2.3.2 trim.smk - 시퀀스 트리밍

| 규칙 | 입력 | 출력 | 도구 |
|------|------|------|------|
| get_sra | SRA accession | FASTQ files | fasterq-dump |
| fastp_pe | Paired FASTQ | Trimmed FASTQ, QC report | fastp |
| fastp_se | Single FASTQ | Trimmed FASTQ, QC report | fastp |

**fastp 주요 파라미터:**
- `--trim_poly_x --poly_x_min_len 7`: polyA 테일 제거
- `--trim_poly_g --poly_g_min_len 7`: Illumina 인공 G 제거
- `--detect_adapter_for_pe`: 자동 어댑터 감지

### 2.3.3 align.smk - STAR 정렬

| 규칙 | 입력 | 출력 | 도구 |
|------|------|------|------|
| star_align | Trimmed FASTQ, STAR index | BAM, ReadsPerGene.out.tab | STAR |

**STAR 출력:**
- `Aligned.sortedByCoord.out.bam`: 정렬된 BAM
- `ReadsPerGene.out.tab`: 유전자별 읽기 카운트
- `Log.final.out`: 정렬 통계

### 2.3.4 qc.smk - 품질 관리

| 규칙 | 입력 | 출력 | 도구 |
|------|------|------|------|
| rseqc_gtf2bed | GTF | BED | gffutils |
| rseqc_junction_annotation | BAM, BED | junction stats | RSeQC |
| rseqc_stat | BAM | bam_stat.txt | RSeQC |
| rseqc_infer | BAM, BED | strandedness | RSeQC |
| rseqc_innerdis | BAM, BED | inner distance | RSeQC |
| rseqc_readdis | BAM, BED | read distribution | RSeQC |
| rseqc_readdup | BAM | duplication rate | RSeQC |
| rseqc_readgc | BAM | GC content | RSeQC |
| multiqc | All QC outputs | HTML report | MultiQC |

### 2.3.5 diffexp.smk - 차등 발현 분석

| 규칙 | 입력 | 출력 | 도구 |
|------|------|------|------|
| count_matrix | ReadsPerGene files | counts/all.tsv | Python/pandas |
| gene_2_symbol | count matrix | annotated counts | R/biomaRt |
| deseq2_init | count matrix | DESeq2 object (.rds) | R/DESeq2 |
| pca | DESeq2 object | PCA plot (.svg) | R/DESeq2 |
| deseq2 | DESeq2 object | DE results, MA plot | R/DESeq2 |

## 2.4 데이터 흐름도

```
┌─────────────────────────────────────────────────────────────────┐
│                         입력 데이터                              │
│  samples.tsv (샘플 메타데이터) + units.tsv (FASTQ 경로/SRA ID)   │
└─────────────────────────────────────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  [ref.smk] 참조 게놈 준비                                        │
│  Ensembl → genome.fasta + genome.gtf → STAR index               │
└─────────────────────────────────────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  [trim.smk] 품질 트리밍                                          │
│  FASTQ → fastp → Trimmed FASTQ + QC JSON                        │
└─────────────────────────────────────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  [align.smk] STAR 정렬                                           │
│  Trimmed FASTQ + STAR index → BAM + ReadsPerGene.out.tab        │
└─────────────────────────────────────────────────────────────────┘
                                │
                    ┌───────────┴───────────┐
                    ▼                       ▼
┌──────────────────────────┐  ┌──────────────────────────────────┐
│  [qc.smk] 품질 분석       │  │  [diffexp.smk] 발현 분석          │
│  BAM → RSeQC → MultiQC   │  │  Counts → DESeq2 → DE results    │
└──────────────────────────┘  └──────────────────────────────────┘
                    │                       │
                    └───────────┬───────────┘
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│                         최종 출력                                │
│  - MultiQC HTML 보고서                                          │
│  - 차등 발현 유전자 테이블 (.tsv)                                │
│  - PCA 플롯 (.svg)                                              │
│  - MA 플롯 (.svg)                                               │
└─────────────────────────────────────────────────────────────────┘
```

## 2.5 설정 파일 구조

### config.yaml 주요 설정

```yaml
samples: config/samples.tsv
units: config/units.tsv

ref:
  species: homo_sapiens
  build: GRCh38
  release: "109"

trimming:
  activate: true

pca:
  activate: true
  labels:
    - condition

diffexp:
  contrasts:
    treated-vs-untreated:
      - treated
      - untreated
  model: ~condition
```

### samples.tsv 형식

```
sample_name    condition
sample1        treated
sample2        treated
sample3        untreated
sample4        untreated
```

### units.tsv 형식

```
sample_name    unit_name    fq1                    fq2                    sra        strandedness
sample1        lane1        /path/to/s1_R1.fq.gz   /path/to/s1_R2.fq.gz              reverse
sample2        lane1        /path/to/s2_R1.fq.gz   /path/to/s2_R2.fq.gz              reverse
```

## 2.6 Nextflow 변환 시 고려사항

| Snakemake 특성 | Nextflow 대응 방안 |
|----------------|-------------------|
| Snakemake wrapper | 직접 명령어 구현 또는 nf-core 모듈 활용 |
| Conda 환경 | Docker/ECR 컨테이너로 대체 |
| config 딕셔너리 | params로 변환 |
| wildcards | 채널 값으로 처리 |
| 캐싱 (`cache: True`) | Nextflow resume 기능 활용 |
| 동적 입력 함수 | Groovy 클로저로 구현 |

---

**다음**: [3. Nextflow 변환](03-nextflow-conversion.md)
