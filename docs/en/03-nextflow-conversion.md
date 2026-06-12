# 3. Nextflow Conversion

## 3.1 Conversion Principles

### Snakemake → Nextflow Mapping

| Snakemake | Nextflow DSL2 |
|-----------|---------------|
| `rule name:` | `process NAME {` |
| `input:` | `input:` |
| `output:` | `output:` |
| `params:` | Script variables |
| `threads: N` | `cpus N` |
| `resources: mem_mb=X` | `memory 'X.MB'` |
| `conda: "env.yaml"` | `container "image"` |
| `shell: "cmd"` | `script: """ cmd """` |

## 3.2 Project Structure

```
nextflow/
├── main.nf                 # Main workflow
├── nextflow.config         # Default configuration
├── conf/
│   └── omics.config        # HealthOmics-specific config
└── modules/
    ├── ref.nf              # Reference genome module
    ├── trim.nf             # Trimming module
    ├── align.nf            # Alignment module
    ├── qc.nf               # QC module
    └── diffexp.nf          # Differential expression module
```

## 3.3 Main Workflow (main.nf)

```nextflow
#!/usr/bin/env nextflow
nextflow.enable.dsl=2

include { GENOME_DOWNLOAD; ANNOTATION_DOWNLOAD; STAR_INDEX } from './modules/ref'
include { FASTP } from './modules/trim'
include { STAR_ALIGN } from './modules/align'
include { MULTIQC } from './modules/qc'
include { COUNT_MATRIX; DESEQ2 } from './modules/diffexp'

workflow {
    // Parse sample sheet
    samples_ch = Channel.fromPath(params.samples)
        .splitCsv(header: true, sep: '\t')
        .map { row -> tuple(row.sample_name, row.condition) }

    // FASTQ file channel
    reads_ch = Channel.fromPath(params.units)
        .splitCsv(header: true, sep: '\t')
        .map { row ->
            def meta = [id: row.sample_name, unit: row.unit_name]
            def fq1 = file(row.fq1)
            def fq2 = row.fq2 ? file(row.fq2) : null
            fq2 ? tuple(meta, [fq1, fq2]) : tuple(meta, [fq1])
        }

    // Pipeline steps
    GENOME_DOWNLOAD()
    ANNOTATION_DOWNLOAD()
    STAR_INDEX(GENOME_DOWNLOAD.out.fasta, ANNOTATION_DOWNLOAD.out.gtf)
    FASTP(reads_ch)
    STAR_ALIGN(FASTP.out.reads, STAR_INDEX.out.index, ANNOTATION_DOWNLOAD.out.gtf)
    COUNT_MATRIX(STAR_ALIGN.out.counts.collect())
    DESEQ2(COUNT_MATRIX.out.matrix, samples_ch.collect())
    MULTIQC(FASTP.out.json.collect(), STAR_ALIGN.out.log.collect())
}
```

## 3.4 Configuration (nextflow.config)

```nextflow
params {
    samples = null
    units = null
    outdir = 'results'
    ref_species = 'homo_sapiens'
    ref_build = 'GRCh38'
    ref_release = '109'
}

process {
    publishDir = [
        path: { "${params.outdir}/${task.process.tokenize(':')[-1].toLowerCase()}" },
        mode: 'copy'
    ]
    errorStrategy = 'retry'
    maxRetries = 2
}

if ("$AWS_WORKFLOW_RUN") {
    includeConfig 'conf/omics.config'
}
```

## 3.5 HealthOmics Config (conf/omics.config)

```nextflow
process {
    publishDir = [path: '/mnt/workflow/pubdir', mode: 'copy']
    cpus = 2
    memory = '4 GB'

    withName: 'STAR_INDEX' { cpus = 8; memory = '48 GB' }
    withName: 'STAR_ALIGN' { cpus = 8; memory = '32 GB' }
    withName: 'DESEQ2' { cpus = 4; memory = '16 GB' }
}
```

## 3.6 Module Example: trim.nf

```nextflow
process FASTP {
    tag "$meta.id"
    container "${params.fastp_container}"

    input:
    tuple val(meta), path(reads)

    output:
    tuple val(meta), path("*.trimmed.fq.gz"), emit: reads
    path "*.json", emit: json

    script:
    def prefix = "${meta.id}-${meta.unit}"
    if (reads.size() == 2) {
        """
        fastp -i ${reads[0]} -I ${reads[1]} \\
            -o ${prefix}_R1.trimmed.fq.gz -O ${prefix}_R2.trimmed.fq.gz \\
            --detect_adapter_for_pe --trim_poly_x --trim_poly_g \\
            --json ${prefix}.fastp.json --thread ${task.cpus}
        """
    } else {
        """
        fastp -i ${reads[0]} -o ${prefix}.trimmed.fq.gz \\
            --trim_poly_x --trim_poly_g \\
            --json ${prefix}.fastp.json --thread ${task.cpus}
        """
    }
}
```

## 3.7 Module Example: align.nf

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
    STAR --runThreadN ${task.cpus} --genomeDir ${index} --sjdbGTFfile ${gtf} \\
        --readFilesIn ${read_files} --readFilesCommand zcat \\
        --outSAMtype BAM SortedByCoordinate --quantMode GeneCounts \\
        --outFileNamePrefix ${prefix}_
    mv ${prefix}_Aligned.sortedByCoord.out.bam ${prefix}.bam
    """
}
```

---

**Next**: [4. AWS Infrastructure Setup](04-aws-infrastructure.md)
