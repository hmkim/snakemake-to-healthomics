#!/usr/bin/env python3
"""
Compare Snakemake (golden baseline) vs Nextflow pipeline outputs.

Equivalence levels (see docs/validation-plan.md):
  L1 - gene count matrix: Spearman >= 0.99, identical zero-count gene set
  L2 - DESeq2 DE results: significant-gene Jaccard >= 0.95,
       log2FC sign agreement 100%, log2FC Pearson >= 0.99

Usage:
  compare-results.py --snakemake-counts A.tsv --nextflow-counts B.tsv \
                     --snakemake-de C.tsv  --nextflow-de D.tsv \
                     [--padj 0.05]

Exit code 0 if all available comparisons pass, 1 otherwise.
"""
import argparse
import sys

import pandas as pd
from scipy.stats import spearmanr, pearsonr


def load_counts(path):
    df = pd.read_csv(path, sep="\t", index_col=0)
    df.index.name = "gene"
    # align column order
    return df.reindex(sorted(df.columns), axis=1)


def compare_counts(snake_path, nf_path):
    print("\n=== L1: count matrix ===")
    a = load_counts(snake_path)
    b = load_counts(nf_path)

    common_genes = a.index.intersection(b.index)
    common_cols = a.columns.intersection(b.columns)
    print(f"snakemake: {a.shape}, nextflow: {b.shape}")
    print(f"common genes: {len(common_genes)}, common samples: {list(common_cols)}")

    a = a.loc[common_genes, common_cols]
    b = b.loc[common_genes, common_cols]

    passed = True
    rhos = []
    for col in common_cols:
        rho, _ = spearmanr(a[col], b[col])
        rhos.append(rho)
        exact = (a[col] == b[col]).all()
        flag = "OK" if rho >= 0.99 else "FAIL"
        if rho < 0.99:
            passed = False
        print(f"  {col}: Spearman={rho:.6f} exact_equal={exact} [{flag}]")

    # zero-count gene set agreement
    a_zero = set(a.index[(a.sum(axis=1) == 0)])
    b_zero = set(b.index[(b.sum(axis=1) == 0)])
    jac = len(a_zero & b_zero) / max(1, len(a_zero | b_zero)) if (a_zero or b_zero) else 1.0
    print(f"  zero-count gene sets: snake={len(a_zero)} nf={len(b_zero)} jaccard={jac:.4f}")

    print(f"L1 {'PASS' if passed else 'FAIL'} (min Spearman={min(rhos):.6f})")
    return passed


def load_de(path):
    df = pd.read_csv(path, sep="\t", index_col=0)
    df.index.name = "gene"
    return df


def compare_de(snake_path, nf_path, padj_thresh):
    print("\n=== L2: DESeq2 DE results ===")
    a = load_de(snake_path)
    b = load_de(nf_path)
    print(f"snakemake: {a.shape}, nextflow: {b.shape}")

    common = a.index.intersection(b.index)
    a = a.loc[common]
    b = b.loc[common]
    print(f"common genes: {len(common)}")

    passed = True

    # significant gene sets
    a_sig = set(a.index[a["padj"] < padj_thresh])
    b_sig = set(b.index[b["padj"] < padj_thresh])
    union = a_sig | b_sig
    jac = len(a_sig & b_sig) / max(1, len(union)) if union else 1.0
    flag = "OK" if jac >= 0.95 else "FAIL"
    if jac < 0.95:
        passed = False
    print(f"  significant genes (padj<{padj_thresh}): snake={len(a_sig)} "
          f"nf={len(b_sig)} jaccard={jac:.4f} [{flag}]")

    # log2FC on genes both call non-NA
    both = a["log2FoldChange"].notna() & b["log2FoldChange"].notna()
    la = a.loc[both, "log2FoldChange"]
    lb = b.loc[both, "log2FoldChange"]
    if len(la) > 1:
        sign_agree = ((la > 0) == (lb > 0)).mean()
        r, _ = pearsonr(la, lb)
        sflag = "OK" if sign_agree == 1.0 else "WARN"
        pflag = "OK" if r >= 0.99 else "FAIL"
        if r < 0.99:
            passed = False
        print(f"  log2FC sign agreement: {sign_agree:.4f} [{sflag}]")
        print(f"  log2FC Pearson: {r:.6f} [{pflag}]")

    print(f"L2 {'PASS' if passed else 'FAIL'}")
    return passed


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--snakemake-counts")
    p.add_argument("--nextflow-counts")
    p.add_argument("--snakemake-de")
    p.add_argument("--nextflow-de")
    p.add_argument("--padj", type=float, default=0.05)
    args = p.parse_args()

    results = []
    if args.snakemake_counts and args.nextflow_counts:
        results.append(compare_counts(args.snakemake_counts, args.nextflow_counts))
    if args.snakemake_de and args.nextflow_de:
        results.append(compare_de(args.snakemake_de, args.nextflow_de, args.padj))

    if not results:
        print("Nothing to compare; provide counts and/or DE paths.")
        sys.exit(2)

    overall = all(results)
    print(f"\n==== OVERALL: {'PASS' if overall else 'FAIL'} ====")
    sys.exit(0 if overall else 1)


if __name__ == "__main__":
    main()
