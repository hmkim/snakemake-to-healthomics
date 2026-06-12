# 3. Nextflow 변환

## 3.1 변환 원칙

### Snakemake → Nextflow 매핑

| Snakemake | Nextflow DSL2 |
|-----------|---------------|
| `rule name:` | `process NAME {` |
| `input:` | `input:` |
| `output:` | `output:` |
| `params:` | 스크립트 내 변수 |
| `threads: N` | `cpus N` |
| `resources: mem_mb=X` | `memory 'X.MB'` |
| `conda: "env.yaml"` | `container "image"` |
| `shell: "cmd"` | `script: """ cmd """` |
| `config["key"]` | `params.key` |
| `{wildcards.sample}` | `${sample}` |

## 3.2 프로젝트 구조

```
nextflow/
├── main.nf                 # 메인 워크플로우
├── nextflow.config         # 기본 설정
├── conf/
│   └── omics.config        # HealthOmics 전용 설정
└── modules/
    ├── ref.nf              # 참조 게놈 모듈
    ├── trim.nf             # 트리밍 모듈
    ├── align.nf            # 정렬 모듈
    ├── qc.nf               # QC 모듈
    └── diffexp.nf          # 차등발현 모듈
```

## 3.3 메인 워크플로우 (main.nf)

```nextflow
#!/usr/bin/env nextflow
nextflow.enable.dsl=2

// 모듈 임포트
include { GENOME_DOWNLOAD; ANNOTATION_DOWNLOAD; STAR_INDEX } from './modules/ref'
include { FASTP } from './modules/trim'
include { STAR_ALIGN } from './modules/align'
include { MULTIQC } from './modules/qc'
include { COUNT_MATRIX; DESEQ2 } from './modules/diffexp'

// 메인 워크플로우
workflow {
    // 샘플시트 파싱
    samples_ch = Channel
        .fromPath(params.samples)
        .splitCsv(header: true, sep: '\t')
        .map { row -> tuple(row.sample_name, row.condition) }

    // FASTQ 파일 채널
    reads_ch = Channel
        .fromPath(params.units)
        .splitCsv(header: true, sep: '\t')
        .map { row ->
            def meta = [id: row.sample_name, unit: row.unit_name, strandedness: row.strandedness ?: 'reverse']
            def fq1 = file(row.fq1)
            def fq2 = row.fq2 ? file(row.fq2) : null
            fq2 ? tuple(meta, [fq1, fq2]) : tuple(meta, [fq1])
        }

    // 1. 참조 게놈 준비
    GENOME_DOWNLOAD()
    ANNOTATION_DOWNLOAD()
    STAR_INDEX(GENOME_DOWNLOAD.out.fasta, ANNOTATION_DOWNLOAD.out.gtf)

    // 2. 트리밍
    FASTP(reads_ch)

    // 3. STAR 정렬
    STAR_ALIGN(FASTP.out.reads, STAR_INDEX.out.index, ANNOTATION_DOWNLOAD.out.gtf)

    // 4. 카운트 매트릭스 생성
    COUNT_MATRIX(STAR_ALIGN.out.counts.collect())

    // 5. DESeq2 분석
    DESEQ2(COUNT_MATRIX.out.matrix, samples_ch.collect())

    // 6. MultiQC 보고서
    MULTIQC(
        FASTP.out.json.collect(),
        STAR_ALIGN.out.log.collect()
    )
}
```

## 3.4 설정 파일 (nextflow.config)

```nextflow
params {
    // 입력 파일
    samples = null
    units = null
    outdir = 'results'

    // 참조 게놈 설정
    ref_species = 'homo_sapiens'
    ref_build = 'GRCh38'
    ref_release = '109'

    // 분석 옵션
    skip_trimming = false
    skip_qc = false

    // DESeq2 설정
    contrast = 'treated-vs-untreated'
    model = '~condition'
}

// 프로세스 기본 설정
process {
    publishDir = [
        path: { "${params.outdir}/${task.process.tokenize(':')[-1].toLowerCase()}" },
        mode: 'copy'
    ]

    errorStrategy = 'retry'
    maxRetries = 2
}

// HealthOmics 설정 포함
if ("$AWS_WORKFLOW_RUN") {
    includeConfig 'conf/omics.config'
}

// 프로파일
profiles {
    docker {
        docker.enabled = true
    }

    test {
        params.samples = 'test-data/samples.tsv'
        params.units = 'test-data/units.tsv'
    }
}
```

## 3.5 HealthOmics 전용 설정 (conf/omics.config)

```nextflow
// AWS HealthOmics 전용 설정
process {
    // 출력 디렉토리 (필수)
    publishDir = [
        path: '/mnt/workflow/pubdir',
        mode: 'copy'
    ]

    // 기본 리소스
    cpus = 2
    memory = '4 GB'

    // 프로세스별 리소스 설정
    withName: 'STAR_INDEX' {
        cpus = 8
        memory = '48 GB'
    }

    withName: 'STAR_ALIGN' {
        cpus = 8
        memory = '32 GB'
    }

    withName: 'DESEQ2' {
        cpus = 4
        memory = '16 GB'
    }
}
```

## 3.6 모듈 예시: trim.nf

```nextflow
process FASTP {
    tag "$meta.id"
    container "${params.fastp_container}"

    input:
    tuple val(meta), path(reads)

    output:
    tuple val(meta), path("*.trimmed.fq.gz"), emit: reads
    path "*.json", emit: json
    path "*.html", emit: html

    script:
    def prefix = "${meta.id}-${meta.unit}"
    if (reads.size() == 2) {
        """
        fastp \\
            -i ${reads[0]} \\
            -I ${reads[1]} \\
            -o ${prefix}_R1.trimmed.fq.gz \\
            -O ${prefix}_R2.trimmed.fq.gz \\
            --detect_adapter_for_pe \\
            --trim_poly_x --poly_x_min_len 7 \\
            --trim_poly_g --poly_g_min_len 7 \\
            --json ${prefix}.fastp.json \\
            --html ${prefix}.fastp.html \\
            --thread ${task.cpus}
        """
    } else {
        """
        fastp \\
            -i ${reads[0]} \\
            -o ${prefix}.trimmed.fq.gz \\
            --trim_poly_x --poly_x_min_len 7 \\
            --trim_poly_g --poly_g_min_len 7 \\
            --json ${prefix}.fastp.json \\
            --html ${prefix}.fastp.html \\
            --thread ${task.cpus}
        """
    }
}
```

## 3.7 모듈 예시: align.nf

```nextflow
process STAR_ALIGN {
    tag "$meta.id"
    container "${params.star_container}"

    input:
    tuple val(meta), path(reads)
    path index
    path gtf

    output:
    tuple val(meta), path("*.bam"), emit: bam
    tuple val(meta), path("*ReadsPerGene.out.tab"), emit: counts
    path "*Log.final.out", emit: log

    script:
    def prefix = "${meta.id}-${meta.unit}"
    def read_files = reads.size() == 2 ? "${reads[0]} ${reads[1]}" : "${reads[0]}"
    """
    STAR \\
        --runThreadN ${task.cpus} \\
        --genomeDir ${index} \\
        --sjdbGTFfile ${gtf} \\
        --readFilesIn ${read_files} \\
        --readFilesCommand zcat \\
        --outSAMtype BAM SortedByCoordinate \\
        --quantMode GeneCounts \\
        --outFileNamePrefix ${prefix}_

    mv ${prefix}_Aligned.sortedByCoord.out.bam ${prefix}.bam
    """
}
```

---

**다음**: [4. AWS 인프라 설정](04-aws-infrastructure.md)
