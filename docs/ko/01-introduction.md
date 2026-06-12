# 1. 소개

## 1.1 개요

이 가이드는 Snakemake 워크플로우를 Nextflow로 변환하여 AWS HealthOmics에서 실행하는 방법을 상세히 설명합니다. AWS Solutions Architect가 작성하였으며, 생물정보학 워크플로우를 AWS 클라우드 환경으로 마이그레이션하려는 고객을 위한 실용적인 참조 문서입니다.

### 대상 독자

- 생물정보학 파이프라인을 클라우드로 마이그레이션하려는 연구자
- Snakemake 워크플로우를 AWS에서 실행하려는 개발자
- AWS HealthOmics를 처음 사용하는 고객
- 워크플로우 변환 방법론을 학습하려는 엔지니어

### 사전 요구 사항

| 항목 | 설명 | 필수 여부 |
|------|------|----------|
| AWS 계정 | HealthOmics 서비스 접근 권한 필요 | 필수 |
| AWS CLI v2 | 최신 버전 설치 및 구성 | 필수 |
| Docker | 컨테이너 이미지 빌드용 | 필수 |
| Git | 소스 코드 관리 | 필수 |
| Snakemake 기초 지식 | 원본 워크플로우 이해용 | 권장 |
| Nextflow 기초 지식 | 변환 과정 이해용 | 권장 |

## 1.2 왜 AWS HealthOmics인가?

### AWS HealthOmics의 장점

1. **완전 관리형 서비스**
   - 인프라 관리 불필요
   - 자동 스케일링
   - 컴퓨팅 리소스 최적화

2. **비용 효율성**
   - 사용량 기반 과금
   - 예측 가능한 샘플당 비용
   - 유휴 리소스 비용 없음

3. **보안 및 규정 준수**
   - HIPAA 적격 서비스
   - 데이터 암호화 (저장 및 전송 중)
   - 감사 추적 기능

4. **확장성**
   - 하루 수만 건의 테스트 처리 가능
   - 대규모 병렬 처리 지원
   - 리소스 제약 없음

### 지원 워크플로우 언어

| 언어 | 버전 | 특징 |
|------|------|------|
| **Nextflow** | DSL2 (v23.10, v24.10) | nf-core 생태계 활용, 가장 널리 사용됨 |
| **WDL** | 1.0, 1.1 | Broad Institute 표준, Terra 호환 |
| **CWL** | v1.2 | 표준화된 명세, 이식성 우수 |

## 1.3 대상 워크플로우 소개

### RNA-seq STAR-DESeq2 파이프라인

이 가이드에서 변환할 워크플로우는 [snakemake-workflows/rna-seq-star-deseq2](https://github.com/snakemake-workflows/rna-seq-star-deseq2)입니다.

**파이프라인 개요:**
```
FASTQ 파일 → QC/트리밍 → STAR 정렬 → 유전자 카운팅 → DESeq2 분석 → 결과 보고서
```

**주요 분석 단계:**

| 단계 | 도구 | 설명 |
|------|------|------|
| 1. 데이터 획득 | sra-tools | SRA에서 FASTQ 다운로드 (선택적) |
| 2. 품질 관리 | fastp | 어댑터 제거, 품질 트리밍 |
| 3. 참조 준비 | Ensembl API | 게놈 및 주석 다운로드 |
| 4. 인덱싱 | STAR, BWA | 참조 게놈 인덱스 생성 |
| 5. 정렬 | STAR | RNA-seq 읽기 정렬 |
| 6. QC 분석 | RSeQC | 정렬 품질 평가 |
| 7. 발현 분석 | DESeq2 | 차등 발현 유전자 분석 |
| 8. 보고서 | MultiQC | 통합 QC 보고서 생성 |

## 1.4 마이그레이션 전략

### 변환 접근 방식

Snakemake에서 Nextflow로의 변환은 다음 원칙을 따릅니다:

1. **모듈화 유지**
   - Snakemake의 rule → Nextflow의 process
   - 각 분석 단계를 독립적인 모듈로 구성

2. **재현성 보장**
   - 동일한 입력에 대해 동일한 결과 생성
   - 버전 고정 및 컨테이너 사용

3. **AWS HealthOmics 최적화**
   - ECR 컨테이너 이미지 사용
   - HealthOmics 전용 설정 적용
   - 출력 경로 규격 준수 (`/mnt/workflow/pubdir`)

### 변환 매핑 개요

| Snakemake | Nextflow | 설명 |
|-----------|----------|------|
| `rule` | `process` | 작업 단위 정의 |
| `input:` | `input:` | 입력 파일/값 선언 |
| `output:` | `output:` | 출력 파일 선언 |
| `params:` | process 내 변수 | 파라미터 전달 |
| `threads:` | `cpus` | CPU 할당 |
| `resources:` | `memory`, `time` | 리소스 요청 |
| `conda:` | `container` | 실행 환경 |
| `shell:` / `script:` | `script:` | 실행 명령 |
| `config` | `params` | 설정 값 |
| `wildcards` | 채널 값 | 동적 값 처리 |

## 1.5 가이드 구성

이 문서는 다음 순서로 구성되어 있습니다:

| 장 | 제목 | 내용 |
|----|------|------|
| 1 | 소개 | 개요, 사전 요구사항, 전략 (현재 문서) |
| 2 | Snakemake 분석 | 원본 워크플로우 구조 상세 분석 |
| 3 | Nextflow 변환 | 단계별 변환 과정 및 코드 |
| 4 | AWS 인프라 설정 | ECR, IAM, S3 구성 가이드 |
| 5 | 배포 가이드 | HealthOmics에 워크플로우 배포 |
| 6 | 테스트 예제 | 샘플 데이터로 end-to-end 실행 |

## 1.6 AWS 리전 선택

### 지원 리전

AWS HealthOmics는 다음 리전에서 사용할 수 있습니다:

| 리전 코드 | 리전 이름 | 비고 |
|-----------|-----------|------|
| **ap-northeast-2** | 아시아 태평양 (서울) | **이 가이드의 기본 리전** |
| us-east-1 | 미국 동부 (버지니아 북부) | 가장 많은 기능 지원 |
| us-west-2 | 미국 서부 (오레곤) | |
| eu-west-1 | 유럽 (아일랜드) | |
| eu-west-2 | 유럽 (런던) | |
| eu-central-1 | 유럽 (프랑크푸르트) | |
| ap-southeast-1 | 아시아 태평양 (싱가포르) | |
| il-central-1 | 이스라엘 (텔아비브) | |

### 리전 선택 시 고려사항

1. **데이터 위치**: 입력 데이터가 저장된 S3 버킷과 동일한 리전 권장
2. **지연 시간**: 사용자 위치에서 가까운 리전 선택
3. **규정 준수**: 데이터 거주 요구사항 확인
4. **비용**: 리전별 가격 차이 확인

## 1.7 다음 단계

다음 장에서는 원본 Snakemake 워크플로우의 구조를 상세히 분석합니다.

**다음**: [2. Snakemake 워크플로우 분석](02-snakemake-analysis.md)

---

**참고 자료:**
- [AWS HealthOmics 공식 문서](https://docs.aws.amazon.com/omics/)
- [Nextflow 공식 문서](https://www.nextflow.io/docs/latest/)
- [Snakemake 공식 문서](https://snakemake.readthedocs.io/)
- [RNA-seq STAR-DESeq2 GitHub](https://github.com/snakemake-workflows/rna-seq-star-deseq2)
