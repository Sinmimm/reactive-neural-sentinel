# Neural Sentinel — Submission

**Hackathon:** [Reactive Omni Buildathon](https://dorahacks.io/hackathon/reactive-omni-buildathon)
· **Track:** Reactive Meets AI
· **Builder:** [@eunolaaa](https://dorahacks.io/builder/eunolaaa) (Sinmimm)
· **Repo:** https://github.com/Sinmimm/reactive-neural-sentinel
· **Demo video (2:42, < 3 min):** [docs/demo-video.mp4](https://github.com/Sinmimm/reactive-neural-sentinel/blob/main/docs/demo-video.mp4)
· **Status:** built, deployed, demoed end-to-end on testnet — **not yet submitted on DoraHacks** (submit is a final action, pending builder confirmation).

## What it is

A small neural network (MLP 4→4→1) whose inference runs **inside** a Reactive
Network reactive contract. It scores every `Transfer` on a demo token vault on
Base Sepolia and, when the anomaly score crosses a threshold, triggers a
callback that pauses the vault and quarantines the funds — in seconds, with no
keeper and no signing authority in the hands of any AI.

This is a measured answer to the Reactive team's own claim that "meaningful ML
inference cannot run on-chain": a *large* model cannot — a *small*,
deterministic one can, and this repo proves it with real transactions.

## The problem

Treasuries and vaults get drained in minutes. By the time a human or an
off-chain bot notices a suspicious transfer, the funds are already gone.
Detection has to happen the moment the transfer lands — on the other chain —
with no keeper watching, and it has to *act*, not just alert.

## How it works

```
Base Sepolia (84532)                Reactive Lasna (5318007)              Base Sepolia
┌──────────────────┐   Transfer   ┌───────────────────────┐  callback   ┌──────────────────┐
│ SentinelToken    │ ──────────▶  │ NeuralSentinel (RC)   │ ──────────▶ │ SentinelGuard    │
│ SentinelVault    │   (event)    │ - subscribe Transfer  │  quarantine │ - pause vault    │
│  (demo)          │              │ - 4 on-chain features │  / flag     │ - 1h timelock    │
└──────────────────┘              │ - MLP 4→4→1 on-chain  │             │ - release (owner)│
                                  │ - emit Scored         │             └──────────────────┘
                                  │ - thresholds 0.5 / 0.8│
                                  └───────────────────────┘
Off-chain (not part of runtime): ml/train.py (trains the MLP, exports
fixed-point weights) + ml/model-card.md.
```

1. `SentinelVault` + `SentinelToken` (Base Sepolia, our demo contracts):
   deposits/withdrawals emit `Transfer`.
2. `NeuralSentinel` (Lasna, `AbstractReactive`): subscribes to `Transfer` and,
   in `react()`, computes 4 features **on-chain from its own state**:
   (a) amount vs rolling median of the last 16 transfers,
   (b) sender age (first-seen timestamp),
   (c) receiver age, (d) sender burst in a 1-hour window.
3. Features go through the MLP (int256 fixed-point weights stored on-chain,
   scale 1,000,000, trained off-chain with `ml/train.py`) with an
   algebraic-sigmoid activation — identical in Python and Solidity.
   Every score is emitted as a `Scored` event, so anyone can recompute it.
4. Score ≥ 0.5 → callback `flagForReview` (no state change).
   Score ≥ 0.8 → callback `quarantine`: `SentinelGuard` pauses the vault and
   locks the sender's deposit behind a 1-hour timelock.
5. Human override: the owner releases the quarantine after the timelock;
   every decision is auditable on-chain.

Contracts were generated from the official Reactive MCP (`plan_rc` →
`get_rc_template` → `check_rc_source`); no legacy APIs (`vmOnly` /
`emit Callback`).

## Contracts (all Sourcify `exact_match`)

| Contract | Chain | Address |
|---|---|---|
| `SentinelToken` (SENT) | Base Sepolia (84532) | `0xF6732D66EA64bfDd7F13c5Fe278c7af3924933d0` |
| `SentinelVault` | Base Sepolia (84532) | `0x2A562D7AF5bA6D3EeF753b28a4f67778dE61D88e` |
| `NeuralSentinel` (RC) | Lasna (5318007) | `0x2A562D7AF5bA6D3EeF753b28a4f67778dE61D88e` |
| `SentinelGuard` | Base Sepolia (84532) | `0xc03e881e28E8Fd1EfAb2aEE4F8705F4ae70926e7` |

Explorers: Base Sepolia —
[base-sepolia.blockscout.com](https://base-sepolia.blockscout.com);
Lasna — [lasna-omni.reactscan.net](https://lasna-omni.reactscan.net)
(official explorer from Reactive docs).

## The model (honest summary)

- **Architecture:** MLP 4→4→1, algebraic-sigmoid, fixed-point scale 1,000,000.
- **Features:** relative amount, sender age, receiver age, sender burst.
- **Thresholds:** ≥ 0.5 flag, ≥ 0.8 quarantine.
- **Training data: synthetic, 8,000 samples** (4,000 normal + 4,000 anomaly),
  80/20 split, seed 42. Held-out accuracy **1.0000** (804 TP / 0 FP /
  796 TN / 0 FN); mean score normal 0.113, anomaly 0.884.
- **Solidity-vs-Python agreement:** max |diff| = 2 / 1,000,000 over 20 random
  vectors (`forge test`, 20/20).
- **Full model card:** [ml/model-card.md](ml/model-card.md) — including the
  limitations, stated plainly (see below).

## Demo evidence — 3/3 loops + release (2 Dec 2026, 04:13–05:21 WIB)

All 10 demo transfers produced a `Scored` event on Lasna (blocks 9723915–
9724155) and a callback on Base Sepolia (7× `Flagged`, 3× `Quarantined`).
Small transfers scored **0.7257–0.7291** (FLAG); BIG transfers (5,000 SENT =
50× the 100 median) scored **0.8608–0.8609** (QUARANTINE) — exactly as the
Python simulation predicted.

### Loop 1 — wallet A

| Step | Origin tx (Base Sepolia) | Reactive tx (Lasna) | Callback tx (Base) | Score |
|---|---|---|---|---|
| deposit A 100 SENT | [0xfad0df92…a68bc](https://base-sepolia.blockscout.com/tx/0xfad0df926d5bdd6428881fc969f71b1f6330ecc8e5dd8be87bdc4779330a68bc) (blk 66188672) | [0xf27c3976…616543](https://lasna-omni.reactscan.net/tx/0xf27c397620dc5f5a8e6703f3d23bdbf8aa2a4498a459e2c524b0d46bb4616543) (blk 9723915) | [0xd92d28bd…d7d1c](https://base-sepolia.blockscout.com/tx/0xd92d28bdad67ca83907bb16101de1eb08887ab216e8681ece622f5b5668d7d1c) (blk 66188678) | 0.7266 FLAG |
| seed S1→X 100 | [0x6403ae32…e76f68](https://base-sepolia.blockscout.com/tx/0x6403ae32301de225b771a44eb39f37514530c8162482db142ce9055165e76f68) | 0x85ee1e53…eefbe | 0xe4f25a66…75e28 | 0.7291 FLAG |
| seed S2→X 100 | [0xcc49212e…3144](https://base-sepolia.blockscout.com/tx/0xcc49212e956ac783345b27e325ec10142998cff5390d77718dfc3dd0f8433144) | 0xf75d679d…50243 | 0x98145734…f808 | 0.7289 FLAG |
| seed S3→X 100 | [0xcfd3224b…70](https://base-sepolia.blockscout.com/tx/0xcfd3224bf0d215582aa52a564671538c00c41cd1f1267f34edf2b04c20d35b70) | 0xe34de7da…d247 | 0x8f797a34…195bf | 0.7286 FLAG |
| seed S4→X 100 | [0x7ab7c8f7…0f906](https://base-sepolia.blockscout.com/tx/0x7ab7c8f74b1eee36599ea02cad530e88a399708e9d91772f91be3b22db30f906) | 0xf0c353f3…9cf0a | 0x15d53809…518 | 0.7284 FLAG |
| **BIG A→Y 5,000** | [**0xbbfd8284…c03cb7**](https://base-sepolia.blockscout.com/tx/0xbbfd82841ed5e16c91d793953f5d9c70e709b1991e79139eb42383854bc03cb7) (blk 66189099) | [**0x20665f28…3193**](https://lasna-omni.reactscan.net/tx/0x20665f2828f59af2e7c357c2005df8cae22e46148b6cd96c7670e4bc32733193) (blk 9723995) | [**0xd3d33fe3…a74f**](https://base-sepolia.blockscout.com/tx/0xd3d33fe39a7d048d541a0024552fdeb13e0fd91645ed362311ba0dbaf3c9a74f) (blk 66189105) | **0.8608 QUARANTINE** |

Verified after Loop 1: `vault paused() == true`,
`quarantinedAmount(A) == 100 SENT`, `Quarantined` event (block 66189105,
`releaseAfter == 1796163289` = 05:14:49 WIB). `withdraw(A, 100)` while paused
**reverts "vault paused"** (static call) — the fund hold works.

### Loop 2 — wallet B

| Step | Origin tx (Base) | Reactive tx (Lasna) | Callback tx (Base) | Score |
|---|---|---|---|---|
| deposit B 100 SENT | [0x231cb3e2…85d](https://base-sepolia.blockscout.com/tx/0x231cb3e25dc489ce8bab3026550eee60c7276cf97916bf47fc1d1b5de37e185d) (blk 66189435) | [0x47f5abb4…c615](https://lasna-omni.reactscan.net/tx/0x47f5abb4155d97fcab235121626070ed2d90c1aec3f1b9bb55f252d3e6a4c615) (blk 9724057) | [0x70ca1ddb…546](https://base-sepolia.blockscout.com/tx/0x70ca1ddb8c10de97fb1790bacbe25383383f66e474e6e01836c500e24aaba546) (blk 66189444) | 0.7270 FLAG |
| **BIG B→Y 5,000** | [**0xcb6f27ee…a320**](https://base-sepolia.blockscout.com/tx/0xcb6f27ee28242b6711e39746791d00b15a1c901970357bf550e7742637b9a320) (blk 66189545) | [**0x44009402…c719**](https://lasna-omni.reactscan.net/tx/0x44009402a8dd6369aed0cfbdcf41bb27f99fc6b0dc3919999410770f891dc719) (blk 9724076) | [**0x2fe5670d…120a**](https://base-sepolia.blockscout.com/tx/0x2fe5670dc87ae90403f6cf28aa67d3edd827ebd600860e28d4846b829a6a120a) (blk 66189551) | **0.8609 QUARANTINE** |

Verified: `quarantinedAmount(B) == 100 SENT`, `releaseAfter == 1796163379`
(05:16:19 WIB).

### Loop 3 — wallet C

| Step | Origin tx (Base) | Reactive tx (Lasna) | Callback tx (Base) | Score |
|---|---|---|---|---|
| deposit C 100 SENT | [0xb985b973…233](https://base-sepolia.blockscout.com/tx/0xb985b973bcbb4a686ca3af25af626593ff7e91850766c97d3e0e45b7aa304233) (blk 66189876) | [0x57d57ad3…58b](https://lasna-omni.reactscan.net/tx/0x57d57ad3f9a3e628af079c815668c8ee31893ce3abbff7160af9b572f25fc58b) (blk 9724135) | [0xb12ef259…850a](https://base-sepolia.blockscout.com/tx/0xb12ef259285caa7c81011d687a8d9bc067c324112288a6cc2ab46873d86e850a) (blk 66189883) | 0.7257 FLAG |
| **BIG C→Y 5,000** | [**0xd5c2ce38…85db4**](https://base-sepolia.blockscout.com/tx/0xd5c2ce38c01886437b9a5dd58c2ee3970684ab80141e823fcdbb2b122a085db4) (blk 66189987) | [**0x0a1e83c2…0c849c**](https://lasna-omni.reactscan.net/tx/0x0a1e83c23e1a6c4113ee789ce90868a4533811784ef5b2b02442b9ec360c849c) (blk 9724155) | [**0x69034a28…a5**](https://base-sepolia.blockscout.com/tx/0x69034a28e862f839fa406284b5bc83b6da033b848309e6ad1228ca1cc4935ba5) (blk 66189994) | **0.8608 QUARANTINE** |

Verified: `quarantinedAmount(C) == 100 SENT`, `quarantineCount == 3`,
`vault paused() == true`, `releaseAfter == 1796163467` (05:17:47 WIB).

Full hashes (including the 4 seed transfers) are in
[docs/day2-demo-receipt.md](docs/day2-demo-receipt.md).

### Release (05:19:30–05:21 WIB, after the 1-hour timelock)

| Action | tx (Base Sepolia) | Result |
|---|---|---|
| `guard.release(A)` | [0xc10ac001…e04](https://base-sepolia.blockscout.com/tx/0xc10ac001edd4d52e688fd0c7b9050237d24d47c2ef5e1f96d0e27fcd3a50ce04) (blk 66208529) | `QuarantineReleased` A 100 SENT |
| `guard.release(B)` | [0x8b641304…217](https://base-sepolia.blockscout.com/tx/0x8b64130470637bb2d7773a68cc91ca5e8f7af4f55a50990bd080c7b554326217) (blk 66208616) | `QuarantineReleased` B 100 SENT |
| `guard.release(C)` | [0x06a9ce27…79d0b](https://base-sepolia.blockscout.com/tx/0x06a9ce27e233b425304243d822c20dc519010d72604bbaf620ddc3db1e779d0b) (blk 66208704) | `QuarantineReleased` C 100 SENT |
| `withdraw(A, 100 SENT)` | [0x78d278c3…89cb](https://base-sepolia.blockscout.com/tx/0x78d278c394eea7641635c3f715861573293c059127f4c41753eab6ceb82989cb) (blk 66208790) | success |

Final verified state: `vault paused() == false`, `quarantineCount == 0`,
`quarantinedAmount(A/B/C) == 0`, `balanceOf(A) == 1000 SENT`
(6,000 − 100 deposit − 5,000 BIG + 100 withdraw = 1,000 ✓).
RC stayed HEALTHY: reserves 9.797 → 9.462 REACT (10 reactions ≈ 0.3355 REACT),
debt 0, 1/1 subscription active.

## How to reproduce

```shell
forge build
forge test   # 20/20 — local full-cycle simulation via reactive-test-lib (omni branch),
             # including Solidity-vs-Python agreement on 20 vectors
```

Demo loop (needs the testnet deployer + funded demo wallets; keys are **not**
in this repo):

```shell
./work/demo-loops.sh loops    # run from the workdir (see docs/day2-demo-receipt.md)
./work/demo-loops.sh release  # ≥ 1 hour after the last quarantine
```

The demo script, logs and raw event JSONs (`scored-demo.json`,
`flagged.json`, `gquar.json`, `vquar.json`, `vrel.json`) are kept in the
builder's workdir and summarized in
[docs/day2-demo-receipt.md](docs/day2-demo-receipt.md).

## Honest limitations

1. **Synthetic training data.** The 1.0000 held-out accuracy reflects cleanly
   separated synthetic distributions, not generalization to real attack
   patterns. This is a proof of concept, not a production detector.
2. **Only 4 features.** No multi-hop patterns, address graphs, or price
   history; an attacker that ages addresses and splits transfers would evade it.
3. **No real Base Sepolia transfer samples** in training (planned follow-up);
   the value distribution is not calibrated to real on-chain medians.
4. **Fixed thresholds** (0.5 / 0.8) — not calibrated against a real
   false-positive rate; on testnet, monitor the flag/quarantine ratio vs
   normal transfers.
5. **The reactive contract must stay funded** (REACT) — reactions cost gas
   paid from its own reserves; an unfunded RC stops reacting (this exact
   failure mode was hit and fixed during Day 2).
6. Weights can only change via owner `setWeights` (versioned) — no automatic
   retraining loop.

## Why this needs Reactive (and why it is not "AI agent + contract")

- The AI never holds signing authority and never decides *what* to do — the
  reactive contract enforces fixed thresholds, a timelock, and whitelisted
  callbacks. The network is the guard; the model is only the sensor.
- Without a reactive contract, this product does not exist: detection must
  happen at event time, on another chain, with no polling keeper.
- Unlike the other AI-track entry in this buildathon (AI judge off-chain +
  reactive executor), the neural network here lives **inside** `react()`.

## Links

- Demo video: [docs/demo-video.mp4](https://github.com/Sinmimm/reactive-neural-sentinel/blob/main/docs/demo-video.mp4) (2:42)
- Demo receipt: [docs/day2-demo-receipt.md](docs/day2-demo-receipt.md)
- Model card: [ml/model-card.md](ml/model-card.md)
- Model spec: [ml/spec.md](ml/spec.md)
- README: [README.md](README.md)
