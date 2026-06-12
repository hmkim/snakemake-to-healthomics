# 2. Snakemake Workflow Analysis

## 2.1 Workflow Overview

The RNA-seq STAR-DESeq2 workflow consists of 6 rule modules.

```
workflow/
├── Snakefile              # Main entry point
├── rules/
│   ├── common.smk         # Common functions and settings
│   ├── ref.smk            # Reference genome processing
│   ├── trim.smk           # Sequence trimming
│   ├── align.smk          # STAR alignment
│   ├── qc.smk             # Quality control
│   └── diffexp.smk        # Differential expression analysis
└── envs/                  # Conda environment definitions
    ├── biomart.yaml
    ├── deseq2.yaml
    ├── gffutils.yaml
    ├── pandas.yaml
    └── rseqc.yaml
```

## 2.2 Module Analysis

### 2.2.1 ref.smk - Reference Genome Processing

| Rule | Input | Output | Tool |
|------|-------|--------|------|
| get_genome | - | genome.fasta | Ensembl API |
| get_annotation | - | genome.gtf | Ensembl API |
| genome_faidx | genome.fasta | genome.fasta.fai | samtools |
| bwa_index | genome.fasta | .amb, .ann, .bwt, .pac, .sa | BWA |
| star_index | genome.fasta, genome.gtf | star_genome/ | STAR |

### 2.2.2 trim.smk - Sequence Trimming

| Rule | Input | Output | Tool |
|------|-------|--------|------|
| get_sra | SRA accession | FASTQ files | fasterq-dump |
| fastp_pe | Paired FASTQ | Trimmed FASTQ, QC report | fastp |
| fastp_se | Single FASTQ | Trimmed FASTQ, QC report | fastp |

### 2.2.3 align.smk - STAR Alignment

| Rule | Input | Output | Tool |
|------|-------|--------|------|
| star_align | Trimmed FASTQ, STAR index | BAM, ReadsPerGene.out.tab | STAR |

### 2.2.4 qc.smk - Quality Control

| Rule | Input | Output | Tool |
|------|-------|--------|------|
| rseqc_* | BAM, BED | Various QC metrics | RSeQC |
| multiqc | All QC outputs | HTML report | MultiQC |

### 2.2.5 diffexp.smk - Differential Expression

| Rule | Input | Output | Tool |
|------|-------|--------|------|
| count_matrix | ReadsPerGene files | counts/all.tsv | Python/pandas |
| gene_2_symbol | count matrix | annotated counts | R/biomaRt |
| deseq2_init | count matrix | DESeq2 object (.rds) | R/DESeq2 |
| pca | DESeq2 object | PCA plot (.svg) | R/DESeq2 |
| deseq2 | DESeq2 object | DE results, MA plot | R/DESeq2 |

## 2.3 Data Flow

```
┌─────────────────────────────────────────────────────────────────┐
│                         Input Data                               │
│  samples.tsv (sample metadata) + units.tsv (FASTQ paths/SRA ID) │
└─────────────────────────────────────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  [ref.smk] Reference Genome Preparation                          │
│  Ensembl → genome.fasta + genome.gtf → STAR index               │
└─────────────────────────────────────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  [trim.smk] Quality Trimming                                     │
│  FASTQ → fastp → Trimmed FASTQ + QC JSON                        │
└─────────────────────────────────────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  [align.smk] STAR Alignment                                      │
│  Trimmed FASTQ + STAR index → BAM + ReadsPerGene.out.tab        │
└─────────────────────────────────────────────────────────────────┘
                                │
                    ┌───────────┴───────────┐
                    ▼                       ▼
┌──────────────────────────┐  ┌──────────────────────────────────┐
│  [qc.smk] QC Analysis    │  │  [diffexp.smk] Expression        │
│  BAM → RSeQC → MultiQC   │  │  Counts → DESeq2 → DE results    │
└──────────────────────────┘  └──────────────────────────────────┘
                    │                       │
                    └───────────┬───────────┘
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│                         Final Output                             │
│  - MultiQC HTML report                                          │
│  - Differential expression gene tables (.tsv)                   │
│  - PCA plots (.svg)                                             │
│  - MA plots (.svg)                                              │
└─────────────────────────────────────────────────────────────────┘
```

## 2.4 Configuration Files

### samples.tsv Format

```
sample_name    condition
sample1        treated
sample2        treated
sample3        untreated
sample4        untreated
```

### units.tsv Format

```
sample_name    unit_name    fq1                    fq2                    sra        strandedness
sample1        lane1        /path/to/s1_R1.fq.gz   /path/to/s1_R2.fq.gz              reverse
sample2        lane1        /path/to/s2_R1.fq.gz   /path/to/s2_R2.fq.gz              reverse
```

## 2.5 Nextflow Conversion Considerations

| Snakemake Feature | Nextflow Solution |
|-------------------|-------------------|
| Snakemake wrapper | Direct command implementation or nf-core modules |
| Conda environment | Replace with Docker/ECR containers |
| config dictionary | Convert to params |
| wildcards | Handle as channel values |
| Caching (`cache: True`) | Use Nextflow resume feature |
| Dynamic input functions | Implement with Groovy closures |

---

**Next**: [3. Nextflow Conversion](03-nextflow-conversion.md)
