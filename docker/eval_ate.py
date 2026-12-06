#!/usr/bin/env python3
"""ATE RMSE (SE3 Umeyama alignment, no scale) of a TUM-format trajectory vs TUM ground truth.
Usage: eval_ate.py groundtruth.txt estimate.txt  -> prints 'ate_rmse=<m> matched=<n>'"""
import sys, bisect
import numpy as np

def load(f):
    d = [l.split() for l in open(f) if l.strip() and not l.startswith('#')]
    return np.array([[float(v) for v in r[:4]] for r in d])

gt, est = load(sys.argv[1]), load(sys.argv[2])
gts = gt[:, 0]
A, B = [], []
for r in est:
    i = bisect.bisect_left(gts, r[0])
    c = [j for j in (i - 1, i) if 0 <= j < len(gts)]
    j = min(c, key=lambda k: abs(gts[k] - r[0]))
    if abs(gts[j] - r[0]) < 0.02:
        A.append(r[1:4]); B.append(gt[j, 1:4])
A, B = np.array(A).T, np.array(B).T  # est, gt (3xN)
ma, mb = A.mean(1, keepdims=True), B.mean(1, keepdims=True)
U, S, Vt = np.linalg.svd((B - mb) @ (A - ma).T)
D = np.eye(3); D[2, 2] = np.sign(np.linalg.det(U @ Vt))
R = U @ D @ Vt
t = mb - R @ ma
err = np.linalg.norm(R @ A + t - B, axis=0)
print(f"ate_rmse={np.sqrt((err**2).mean()):.4f} matched={A.shape[1]} gt_length_m={np.linalg.norm(np.diff(B,axis=1),axis=0).sum():.2f}")
