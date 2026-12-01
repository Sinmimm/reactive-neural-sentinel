#!/usr/bin/env python3
"""Neural Sentinel — training MLP 4->4->1 (lihat ml/spec.md).

Aktivasi HARUS identik dengan Solidity (ml/spec.md §4):
    act(z) = 0.5 * (1 + z / (1 + |z|))
Bobot float dikuantisasi ke int256 skala SCALE=1_000_000.

Hari 0: kerangka (fitur + aktivasi + data sintetis + loop latih numpy).
Hari 1: tambah sampling transfer nyata Base Sepolia + latih final + ekspor
    ml/weights.json + ml/vectors.json (20 vektor kesepakatan) + ml/model-card.md
"""
import json
import math
import os
import random

import numpy as np

SCALE = 1_000_000
MEDIAN_WINDOW = 16
FLAG = 500_000
QUARANTINE = 800_000

HERE = os.path.dirname(os.path.abspath(__file__))


# ---------------------------------------------------------------- features
def act(z):
    """Aktivasi sigmoid aljabar — IDENTIK dengan _act() Solidity (float)."""
    return 0.5 * (1.0 + z / (1.0 + abs(z)))


def feature_vector(value, median, sender_age_sec, receiver_age_sec, burst,
                   history_len):
    """Hitung 4 fitur ternormalisasi [0,1] — cermin persis logika on-chain."""
    if history_len < 4 or median <= 0:
        f1 = 0.0
    else:
        f1 = min(1.0, value / (4.0 * median))
    f2 = min(1.0, sender_age_sec / 86400.0)
    f3 = min(1.0, receiver_age_sec / 86400.0)
    f4 = min(1.0, burst / 10.0)
    return np.array([f1, f2, f3, f4], dtype=float)


# ---------------------------------------------------------------- data
def gen_synthetic(n_normal=4000, n_anom=4000, seed=42):
    """Dua kelas dengan distribusi berbeda (lihat ml/spec.md §6)."""
    rng = np.random.default_rng(seed)
    X, y = [], []
    median = 100.0  # satuan demo (token)
    for _ in range(n_normal):
        value = float(rng.lognormal(mean=math.log(median), sigma=0.5))
        s_age = float(rng.uniform(86400, 30 * 86400))
        r_age = float(rng.uniform(86400, 30 * 86400))
        X.append(feature_vector(value, median, s_age, r_age, 1, 16))
        y.append(0)
    for _ in range(n_anom):
        value = float(median * rng.uniform(10, 100))
        s_age = float(rng.uniform(0, 3600))
        r_age = float(rng.uniform(0, 3600))
        X.append(feature_vector(value, median, s_age, r_age,
                                int(rng.integers(3, 11)), 16))
        y.append(1)
    return np.array(X), np.array(y, dtype=float)


# ---------------------------------------------------------------- model
def forward(X, W1, b1, W2, b2):
    """Forward pass MLP 4->4->1 dengan aktivasi §4. X: (n,4) float [0,1]."""
    H = act(X @ W1.T + b1)          # (n,4)
    out = act(H @ W2 + b2)          # (n,)
    return out, H


def train(X, y, epochs=2000, lr=0.5, seed=7):
    """Gradient descent manual (numpy) — aktivasi kustom, tidak pakai sklearn."""
    rng = np.random.default_rng(seed)
    W1 = rng.normal(0, 0.5, size=(4, 4))
    b1 = np.zeros(4)
    W2 = rng.normal(0, 0.5, size=4)
    b2 = np.zeros(1)
    n = len(X)
    for ep in range(epochs):
        # forward dengan turunan act: d/dz 0.5/(1+|z|)^2
        Z1 = X @ W1.T + b1
        H = act(Z1)
        Z2 = H @ W2 + b2
        p = act(Z2)
        # Loss MSE pada probabilitas: L = (1/2n)Σ(p-y)^2.
        # dL/dZ = (p-y)/n * act'(Z); act'(z) = 0.5/(1+|z|)^2.
        dZ2 = (p - y) / n
        dW2 = H.T @ (dZ2 * 0.5 / (1 + np.abs(Z2)) ** 2)
        db2 = np.sum(dZ2 * 0.5 / (1 + np.abs(Z2)) ** 2)
        dH = np.outer(dZ2 * 0.5 / (1 + np.abs(Z2)) ** 2, W2)
        dZ1 = dH * 0.5 / (1 + np.abs(Z1)) ** 2
        dW1 = dZ1.T @ X
        db1 = np.sum(dZ1, axis=0)
        W2 -= lr * dW2
        b2 -= lr * db2
        W1 -= lr * dW1
        b1 -= lr * db1
        if ep % 200 == 0:
            acc = float(np.mean((p >= 0.5) == (y >= 0.5)))
            print(f"epoch {ep}: train acc {acc:.4f} | p mean {p.mean():.3f}")
    return W1, b1, W2, b2


def quantize(W1, b1, W2, b2):
    """Bobot float -> int skala SCALE."""
    return {
        "scale": SCALE,
        "W1": [[int(round(float(v) * SCALE)) for v in row] for row in W1],
        "b1": [int(round(float(v) * SCALE)) for v in b1],
        "W2": [int(round(float(v) * SCALE)) for v in W2],
        "b2": [int(round(float(v) * SCALE)) for v in b2],
    }


def main():
    X, y = gen_synthetic()
    idx = np.random.default_rng(1).permutation(len(X))
    split = int(0.8 * len(X))
    tr, te = idx[:split], idx[split:]
    W1, b1, W2, b2 = train(X[tr], y[tr])
    p_te, _ = forward(X[te], W1, b1, W2, b2)
    pred = (p_te >= 0.5).astype(int)
    acc = float(np.mean(pred == y[te].astype(int)))
    m0 = float(p_te[y[te] == 0].mean())
    m1 = float(p_te[y[te] == 1].mean())
    print(f"held-out acc {acc:.4f} | mean p normal {m0:.3f} | mean p anomali {m1:.3f} | margin {m1-m0:.3f}")
    assert m1 - m0 > 0.7, "margin terlalu kecil — model duduk di batas keputusan"
    tp = int(np.sum((pred == 1) & (y[te] == 1)))
    fp = int(np.sum((pred == 1) & (y[te] == 0)))
    tn = int(np.sum((pred == 0) & (y[te] == 0)))
    fn = int(np.sum((pred == 0) & (y[te] == 1)))
    print(f"held-out acc {acc:.4f} | TP {tp} FP {fp} TN {tn} FN {fn}")
    weights = quantize(W1, b1, W2, b2)
    with open(os.path.join(HERE, "weights.json"), "w") as f:
        json.dump(weights, f, indent=1)
    # 20 vektor kesepakatan Solidity-vs-Python
    rng = np.random.default_rng(99)
    vecs = []
    for _ in range(20):
        v = rng.random(4).tolist()
        s, _ = forward(np.array([v]), W1, b1, W2, b2)
        vecs.append({"x": [int(round(a * SCALE)) for a in v],
                     "score_py": int(round(float(s[0]) * SCALE))})
    with open(os.path.join(HERE, "vectors.json"), "w") as f:
        json.dump(vecs, f, indent=1)
    print("wrote ml/weights.json + ml/vectors.json")


if __name__ == "__main__":
    main()
