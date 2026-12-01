# Demo Receipt — Neural Sentinel (2 Des 2026, 04:13–05:21 WIB)

Status: **DEMO LOOP 3/3 BERHASIL + RELEASE BERHASIL. Bukti end-to-end lengkap.**
TIDAK ADA Submit Build DoraHacks yang diklik (submit butuh konfirmasi user).

Kontrak (Sourcify `exact_match`, Hari 2):
- SentinelToken (SENT) — Base Sepolia 84532 — `0xF6732D66EA64bfDd7F13c5Fe278c7af3924933d0`
- SentinelVault — Base Sepolia 84532 — `0x2A562D7AF5bA6D3EeF753b28a4f67778dE61D88e`
- NeuralSentinel (RC) — Lasna 5318007 — `0x2A562D7AF5bA6D3EeF753b28a4f67778dE61D88e`
- SentinelGuard — Base Sepolia 84532 — `0xc03e881e28E8Fd1EfAb2aEE4F8705F4ae70926e7`
- Endpoint Lasna yang jalan: `https://lasna-rpc.rnk.dev` (`lasna-omni-rpc.rnk.dev` MATI)

## 1. Prasyarat (terverifikasi sebelum demo, 04:10–04:12 WIB)

- Umur alamat ≥ 6 jam sejak `firstSeen` on-chain (Lasna, tidak berubah dari
  receipt Hari 2 — tidak ada re-mint): A 6j11m (1796137185 = 1 Des 21:59:45 WIB),
  B/C/S1–S4 6j06m–6j07m (1796137515–1796137526). Demo valid mulai 04:05 WIB.
- `vault paused() == false`, `quarantineCount == 0`, `RC recentCount == 7`.
- MCP `get_rc_health`: **HEALTHY** — reserves 9,7972073 REACT, debt 0, 1/1
  subscription aktif, 0 revert. `list_subscriptions`: **OK_SUBSCRIBED**.
- Saldo demo: A 6000 SENT, B/C 12000 SENT, S1–S4 200 SENT, masing-masing
  0,002 Base Sepolia ETH (cukup untuk semua tx demo).

## 2. Loop 1 — wallet A (04:13–04:15 WIB)

| Langkah | Origin tx (Base) | Reactive tx (Lasna) | Callback tx (Base) | Skor |
|---|---|---|---|---|
| approve A→vault 100 | 0xe37388d5dd6f9f767d29c3bf55a9938288f8a0f4289902b96628a7028c5f5d8d (blok 66188638, status 1) | — | — | — |
| deposit A 100 SENT | 0xfad0df926d5bdd6428881fc969f71b1f6330ecc8e5dd8be87bdc4779330a68bc (66188672, status 1) | 0xf27c397620dc5f5a8e6703f3d23bdbf8aa2a4498a459e2c524b0d46bb4616543 (9723915) | 0xd92d28bdad67ca83907bb16101de1eb08887ab216e8681ece622f5b5668d7d1c (66188678) | 0,7266 FLAG |
| seed S1→X 100 | 0x6403ae32301de225b771a44eb39f37514530c8162482db142ce9055165e76f68 (66188801, status 1) | 0x85ee1e533c38081143a56bc4c84e7403fae93d0ae832fd6d9483d0b0071eefbe (9723939) | 0xe4f25a6697b7e81bead549fe5d6d06f5ba75f2fe07469b3972539bad2a375e28 (66188808) | 0,7291 FLAG |
| seed S2→X 100 | 0xcc49212e956ac783345b27e325ec10142998cff5390d77718dfc3dd0f8433144 (66188883, status 1) | 0xf75d679d5a39140c45bd8af371376d3d04d58dafc0bc42f10a9e85fa00c50243 (9723954) | 0x9814573497538b7f476d99b3c6c762d68200c4b5d37e5faa0f5873f98812f808 (66188888) | 0,7289 FLAG |
| seed S3→X 100 | 0xcfd3224bf0d215582aa52a564671538c00c41cd1f1267f34edf2b04c20d35b70 (66188956, status 1) | 0xe34de7da755695a0d130aa814621ceb67455b3a6053b6a074d2eca515db1d247 (9723968) | 0x8f797a34deebfc665d6944b83d7da124d634bc19612e2218e6d5bb6fec4195bf (66188964) | 0,7286 FLAG |
| seed S4→X 100 | 0x7ab7c8f74b1eee36599ea02cad530e88a399708e9d91772f91be3b22db30f906 (66189038, status 1) | 0xf0c353f35c8ed0cbab491d00025abcfed4cea515c117380404ab28e67289cf0a (9723983) | 0x15d538096ba644b191e7c5cefa85ae95f63072e2d6ee0bfe193244441021a518 (66189042) | 0,7284 FLAG |
| **BIG A→Y 5000** | **0xbbfd82841ed5e16c91d793953f5d9c70e709b1991e79139eb42383854bc03cb7 (66189099, status 1)** | **0x20665f2828f59af2e7c357c2005df8cae22e46148b6cd96c7670e4bc32733193 (9723995)** | **0xd3d33fe39a7d048d541a0024552fdeb13e0fd91645ed362311ba0dbaf3c9a74f (66189105, status 1)** | **0,8608 QUARANTINE** |

Verifikasi Loop 1: `vault paused() == true`,
`quarantinedAmount(A) == 100 SENT`, event `Quarantined` Vault (blok 66189105,
`releaseAfter == 1796163289` = 05:14:49 WIB). `withdraw` A 100 saat paused
REVERT "vault paused" (static call — bukti penahanan dana bekerja).

## 3. Loop 2 — wallet B (04:16–04:17 WIB)

| Langkah | Origin tx (Base) | Reactive tx (Lasna) | Callback tx (Base) | Skor |
|---|---|---|---|---|
| approve B→vault 100 | 0xa4f102a340c8da4f7d0ae3f23cc8bac57293b27c019c32c01ae8d76fde914a9c (66189426, status 1) | — | — | — |
| deposit B 100 SENT | 0x231cb3e25dc489ce8bab3026550eee60c7276cf97916bf47fc1d1b5de37e185d (66189435, status 1) | 0x47f5abb4155d97fcab235121626070ed2d90c1aec3f1b9bb55f252d3e6a4c615 (9724057) | 0x70ca1ddb8c10de97fb1790bacbe25383383f66e474e6e01836c500e24aaba546 (66189444) | 0,7270 FLAG |
| **BIG B→Y 5000** | **0xcb6f27ee28242b6711e39746791d00b15a1c901970357bf550e7742637b9a320 (66189545, status 1)** | **0x44009402a8dd6369aed0cfbdcf41bb27f99fc6b0dc3919999410770f891dc719 (9724076)** | **0x2fe5670dc87ae90403f6cf28aa67d3edd827ebd600860e28d4846b829a6a120a (66189551, status 1)** | **0,8609 QUARANTINE** |

Verifikasi Loop 2: `quarantinedAmount(B) == 100 SENT`, `releaseAfter ==
1796163379` (05:16:19 WIB). Deposit B sukses walau vault sudah paused
(`deposit` tidak dicek `paused` — sesuai desain kontrak).

## 4. Loop 3 — wallet C (04:18–04:19 WIB)

| Langkah | Origin tx (Base) | Reactive tx (Lasna) | Callback tx (Base) | Skor |
|---|---|---|---|---|
| approve C→vault 100 | 0x5bb68e159490af23ff8ef4a15cd0fa7d6fbcc6d73d7490a807bc4a7d80509c59 (66189865, status 1) | — | — | — |
| deposit C 100 SENT | 0xb985b973bcbb4a686ca3af25af626593ff7e91850766c97d3e0e45b7aa304233 (66189876, status 1) | 0x57d57ad3f9a3e628af079c815668c8ee31893ce3abbff7160af9b572f25fc58b (9724135) | 0xb12ef259285caa7c81011d687a8d9bc067c324112288a6cc2ab46873d86e850a (66189883) | 0,7257 FLAG |
| **BIG C→Y 5000** | **0xd5c2ce38c01886437b9a5dd58c2ee3970684ab80141e823fcdbb2b122a085db4 (66189987, status 1)** | **0x0a1e83c23e1a6c4113ee789ce90868a4533811784ef5b2b02442b9ec360c849c (9724155)** | **0x69034a28e862f839fa406284b5bc83b6da033b848309e6ad1228ca1cc4935ba5 (66189994, status 1)** | **0,8608 QUARANTINE** |

Verifikasi Loop 3: `quarantinedAmount(C) == 100 SENT`, `quarantineCount == 3`,
`vault paused() == true`, `releaseAfter == 1796163467` (05:17:47 WIB).
`RC recentCount` 7 → 16 (capped di `MEDIAN_WINDOW` = 16; total reaksi demo 10
= 3 deposit + 4 seed + 3 BIG, semua tercatat sebagai event `Scored`).

## 5. Ringkasan skor — narasi demo terbukti

| Jenis transfer | Skor aktual | Ambang | Hasil |
|---|---|---|---|
| Kecil / deposit / seed (100 SENT) | 0,7257–0,7291 | < 0,8 | FLAG saja (event `Flagged`, tanpa perubahan state) |
| BIG (5.000 SENT = 50× median 100) | 0,8608–0,8609 | ≥ 0,8 | QUARANTINE → callback → vault paused |

Skor sesuai prediksi simulasi Python Hari 2 (kecil ~0,73; BIG ~0,86) —
model on-chain = simulasi. RC tetap HEALTHY sesudah demo: reserves
9,4616785 REACT (10 reaksi ≈ 0,3355 REACT), debt 0, 1/1 subscription aktif.

## 6. Release (05:19:30–05:21 WIB, setelah timelock 1 jam)

| Aksi | tx (Base Sepolia) | Status |
|---|---|---|
| guard.release(A) | 0xc10ac001edd4d52e688fd0c7b9050237d24d47c2ef5e1f96d0e27fcd3a50ce04 (blok 66208529, status 1) | QuarantineReleased A 100 SENT |
| guard.release(B) | 0x8b64130470637bb2d7773a68cc91ca5e8f7af4f55a50990bd080c7b554326217 (blok 66208616, status 1) | QuarantineReleased B 100 SENT |
| guard.release(C) | 0x06a9ce27e233b425304243d822c20dc519010d72604bbaf620ddc3db1e779d0b (blok 66208704, status 1) | QuarantineReleased C 100 SENT |
| withdraw A 100 SENT | 0x78d278c394eea7641635c3f715861573293c059127f4c41753eab6ceb82989cb (blok 66208790, status 1) | Sukses |

Verifikasi akhir: `vault paused() == false`, `quarantineCount == 0`,
`quarantinedAmount(A/B/C) == 0`, `balanceOf(A) == 1000 SENT`
(6000 − 100 deposit − 5000 BIG + 100 withdraw = 1000 ✓).

## 7. Catatan eksekusi

- Penunggu release pertama (background `sleep` sampai 05:19:30 WIB) ter-SIGTERM
  saat giliran kerja berakhir 04:36 WIB — release BELUM jalan saat itu.
  Dijalankan ulang sebagai proses background baru dan giliran dipertahankan
  (poll berkala) sampai release selesai 05:21 WIB. Pelajaran: proses
  background tidak bertahan melewati akhir giliran; penantian panjang harus
  dijaga dalam giliran yang sama.
- RPC `sepolia.base.org` membatasi `eth_getLogs` ke 200 blok (HTTP 413) —
  event Base diambil lewat `base-sepolia-rpc.publicnode.com` (tanpa batas itu).
- Tidak ada loop yang gagal; tidak ada retry buta.

## 8. File bukti

- `work/loops.md` (tabel per loop + release), `work/demo-loops-20261201-2113.log`,
  `work/demo-loops-20261201-2219.log`
- `work/scored-demo.json` (10 event `Scored` Lasna), `work/flagged.json`
  (7 event `Flagged`), `work/gquar.json` (3 event `Quarantined` Guard),
  `work/vquar.json` (3 event `Quarantined` Vault), `work/vrel.json`
  (3 event `QuarantineReleased`), `work/scored-events-dec2.txt`
- Repo: `docs/day2-demo-receipt.md` (salinan receipt ini)

## 9. Langkah berikut

1. Video demo (rekam narasi: kecil FLAG vs BIG QUARANTINE + release).
2. `SUBMISSION.md` + submit DoraHacks — **HANYA dengan konfirmasi user**,
   JANGAN klik Submit Build dari job ini.
