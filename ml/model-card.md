# Neural Sentinel — Model Card

Model: MLP 4→4→1, inferensi deterministik on-chain (`src/NeuralSentinel.sol`).
Latih: `ml/train.py` (numpy, gradient descent manual). Bobot: `ml/weights.json`.

## Fitur (dinormalisasi ke [0, 1], fixed-point SCALE = 1.000.000)

| # | Fitur | Definisi | Arah |
|---|---|---|---|
| f1 | Jumlah relatif | `value` vs median 16 transfer terakhir (`min(1, value/(4*median))`; 0 bila histori < 4) | tinggi = curiga |
| f2 | Umur pengirim | detik sejak pengirim pertama terlihat (`min(1, age/86400)`) | rendah = curiga |
| f3 | Umur penerima | sama untuk penerima | rendah = curiga |
| f4 | Burst pengirim | jumlah transfer pengirim dalam jendela 1 jam (`min(1, burst/10)`) | tinggi = curiga |

Aktivasi (identik Python dan Solidity): `act(z) = 0.5 * (1 + z / (1 + |z|))`.
Ambang: skor ≥ 0,5 → flag (callback, tanpa perubahan state); ≥ 0,8 → karantina
(jeda vault + kunci dana pengirim 1 jam).

## Data latih

- **Sintetis, 8.000 sampel** (4.000 normal + 4.000 anomali), split 80/20, seed 42.
- Normal: nilai ~lognormal di sekitar median; umur pengirim/penerima 1–30 hari; burst 1.
- Anomali: nilai 10–100× median; umur pengirim & penerima < 1 jam; burst 3–10.
- **Belum ada sampel transfer nyata Base Sepolia** — distribusi dipilih tangan.
  Validasi terhadap transfer nyata adalah pekerjaan lanjutan yang didokumentasikan
  (lihat Keterbatasan).

## Hasil (held-out, 1.600 sampel)

| Metrik | Nilai |
|---|---|
| Akurasi | **1,0000** |
| TP / FP / TN / FN | 804 / 0 / 796 / 0 |
| Mean skor normal | 0,113 |
| Mean skor anomali | 0,884 |
| Margin (mean anomali − mean normal) | 0,771 |

Pelatihan: 2.000 epoch, lr 0,5, MSE pada probabilitas; akurasi latih mencapai 1,0
sejak epoch ~800 dan stabil. (Percobaan pertama lr 0,05 / 300 epoch tidak konvergen
— model duduk di batas keputusan; diperbaiki dengan menaikkan lr dan epoch.)

## Kesepakatan Solidity vs Python (20 vektor acak)

- **Max |skor Solidity − skor Python| = 2** (dari SCALE 1.000.000; toleransi 2.000).
- Vektor di `ml/vectors.json`, diuji di `test/NeuralSentinel.t.sol`
  (`testAgreementSolidityVsPython`, 20/20 dalam toleransi).
- Skor contoh: transfer normal (alamat lama, nilai median) ≈ 0,11–0,14 (tidak ada
  callback); transfer besar dari alamat baru ≈ 0,87 (karantina); transfer pertama
  dari alamat baru ≈ 0,76 (flag saja).

## Keterbatasan (jujur)

1. **Data sintetis** — kelas dipisah dengan jelas oleh konstruksi; akurasi 1,0
   mencerminkan pemisahan distribusi, bukan kemampuan generalisasi ke pola serangan
   nyata. Model ini proof-of-concept, bukan detektor produksi.
2. **Hanya 4 fitur** — tidak melihat pola multi-hop, grafik alamat, atau riwayat
   harga; penyerang yang "menua-kan" alamat dan memecah transfer lolos.
3. **Tidak ada sampling transfer nyata** pada latih Hari 1 (rencana awal);
   distribusi nilai nyata Base Sepolia belum dikalibrasi ke median on-chain.
4. **Ambang tetap** (0,5 / 0,8) — belum dikalibrasi terhadap false-positive rate
   nyata; di testnet, pantau rasio flag/karantina vs transfer normal.
5. Bobot hanya bisa diubah owner (`setWeights`, berversi) — tidak ada mekanisme
   update otomatis; update butuh latih ulang + redeploy/owner tx.

## Reproduksibilitas

```shell
cd ml && python3 train.py   # menulis weights.json + vectors.json
python3 gen_sol.py          # menulis test/TrainedWeights.sol + test/AgreementVectors.sol
cd .. && forge test         # 20/20, termasuk kesepakatan 20 vektor
```
