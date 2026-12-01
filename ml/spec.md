# Neural Sentinel — Spesifikasi Model (MLP 4→4→1)

Status: spesifikasi Hari 0 (1 Des 2026). Training penuh + bobot final: Hari 1.
Semua angka di sini adalah KONTRAK antara `ml/train.py` (Python) dan
`src/NeuralSentinel.sol` (Solidity): keduanya harus menghitung skor yang sama
dalam toleransi kuantisasi (lihat §5).

## 1. Masalah

Menilai tiap `Transfer` pada token demo di Base Sepolia dan memberi skor anomali
0..1. Skor ≥ 0,8 → karantina (jeda vault + timelock); 0,5–0,8 → flag saja;
< 0,5 → tidak ada callback. Inferensi berjalan deterministik DI DALAM `react()`.

## 2. Fitur (dihitung on-chain dari state RC, dinormalisasi ke [0, 1])

Skala fixed-point: `SCALE = 1_000_000`. Semua fitur disimpan sebagai `uint256`
0..SCALE.

| # | Fitur | Definisi | Normalisasi |
|---|---|---|---|
| f1 | Jumlah relatif | `value` dibanding median N=16 transfer terakhir (ring buffer on-chain) | `min(SCALE, value*SCALE/(4*median))`; bila <4 sampel histori → 0 (baseline belum cukup, jangan curiga pada jumlah) |
| f2 | Umur pengirim | detik sejak alamat pengirim pertama terlihat | `min(SCALE, ageSec*SCALE/86400)` (0 = baru, 1 = ≥1 hari) |
| f3 | Umur penerima | detik sejak alamat penerima pertama terlihat | sama seperti f2 |
| f4 | Kecepatan pengirim | burst count pengirim dalam jendela 1 jam (reset bila >1 jam sejak transfer terakhir pengirim itu) | `min(SCALE, burst*SCALE/10)` |

Arah: f1/f4 TINGGI = mencurigakan; f2/f3 RENDAH = mencurigakan (alamat baru).
MLP mempelajari arahnya dari data latih — tidak ada aturan manual di inferensi.

State on-chain yang dibutuhkan RC:
- `firstSeen[address] => uint256` (timestamp pertama terlihat; 0 = belum pernah)
- ring buffer 16 nilai transfer terakhir + median dihitung saat `react()`
  (insertion sort 16 elemen — murah)
- `burstCount[address]`, `burstWindowStart[address]`

## 3. Arsitektur: MLP 4→4→1

- Input: 4 fitur (fixed-point 0..SCALE)
- Hidden: 4 neuron, aktivasi aljabar (lihat §4)
- Output: 1 neuron, aktivasi yang sama → skor 0..SCALE
- Parameter: W1 4×4 + b1 4 + W2 4 + b2 1 = 25 bobot, `int256` fixed-point skala SCALE,
  disimpan on-chain, hanya bisa diubah owner lewat update berversi.

## 4. Aktivasi (HARUS identik di Python dan Solidity)

Aktivasi sigmoid aljabar (bukan sigmoid eksponensial — tidak ada `exp` di EVM):

```
act(z) = 0.5 * (1 + z / (1 + |z|))        # float, z tak berskala
```

Fixed-point (Solidity), semua nilai berskala SCALE:

```
function _act(int256 z) returns int256:
    // z dalam [-SCALE*k, SCALE*k]; hasil dalam [0, SCALE]
    int256 t = z * SCALE / (SCALE + abs(z));   // dalam [-SCALE, SCALE]
    return (SCALE + t) / 2;                    // dalam [0, SCALE]
```

Perkalian matriks fixed-point: `sum(w_i * x_i) / SCALE + b` (w, x berskala SCALE).

## 5. Kesepakatan Python ↔ Solidity

- `ml/train.py` memakai rumus float §4 persis (bukan `tanh`/`sigmoid` bawaan
  numpy/sklearn — aktivasi kustom).
- Bobot float dikuantisasi: `w_int = round(w_float * SCALE)`.
- Uji kesepakatan: 20 vektor uji acak → skor Solidity vs Python harus sepakat
  dengan toleransi |Δ| ≤ 2.000 (0,2% dari SCALE). Toleransi ini didokumentasikan
  di model card; bila gagal, turunkan SCALE error dengan menaikkan presisi
  intermediate (int256 cukup — tidak ada overflow pada rentang ini).
- Ambang keputusan (0,5 / 0,8) diterapkan pada skor berskala SCALE:
  `FLAG = 500_000`, `QUARANTINE = 800_000`.

## 6. Data latih (Hari 1)

- Kelas NORMAL: nilai ~lognormal di sekitar median; umur pengirim/penerima
  seragam 1–30 hari; burst 1.
- Kelas ANOMALI: nilai 10–100× median; umur pengirim & penerima < 1 jam;
  burst 3–10.
- Sampling transfer NYATA Base Sepolia (via RPC publik) dilabeli dengan
  heuristik yang sama dan didokumentasikan — mengurangi risiko "model mainan".
- Split train/held-out 80/20; laporkan akurasi + confusion matrix di model card.
- Keterbatasan (jujur, masuk model card): model proof-of-concept; sebagian
  data sintetis; hanya 4 fitur; tidak mendeteksi pola yang belum pernah
  terlihat dalam distribusi latih.

## 7. Artefak

- `ml/train.py` — latih + ekspor `ml/weights.json` (W1, b1, W2, b2, SCALE)
- `ml/weights.json` — bobot final (dipakai constructor/owner-update RC)
- `ml/model-card.md` — definisi fitur, akurasi + confusion matrix held-out,
  keterbatasan
- `test/NeuralSentinel.t.sol` — 20 vektor kesepakatan Solidity-vs-Python
  (nilai dari `ml/vectors.json`, digenerate `train.py`)
