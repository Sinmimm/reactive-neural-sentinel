# Neural Sentinel — Reactive Omni Buildathon (track: Reactive Meets AI)

A small neural network (MLP 4→4→1) whose inference runs **inside** a Reactive
Network reactive contract. It scores every large `Transfer` on a demo token on
Base Sepolia and, when the anomaly score crosses a threshold, triggers a
callback that pauses the vault and quarantines the funds — in seconds, with no
keeper and no signing authority in the hands of any AI.

Built for the [Reactive Omni Buildathon](https://dorahacks.io/hackathon/reactive-omni-buildathon)
(track "Reactive Meets AI") by [@eunolaaa](https://dorahacks.io/builder/eunolaaa)
(Sinmimm). Deadline: 6 Dec 2026 03:00 WIB.

## How it works

```
Base Sepolia (84532)                Reactive Lasna (5318007)              Base Sepolia
┌──────────────────┐   Transfer   ┌───────────────────────┐  callback   ┌──────────────────┐
│ SentinelToken    │ ──────────▶  │ NeuralSentinel (RC)   │ ──────────▶ │ SentinelGuard    │
│ SentinelVault    │   (event)    │ - subscribe Transfer  │  quarantine │ - pause vault    │
│  (demo)          │              │ - 4 on-chain features │  / flag     │ - timelock       │
└──────────────────┘              │ - MLP 4→4→1 on-chain  │             │ - release (owner)│
                                  │ - emit Scored         │             └──────────────────┘
                                  │ - thresholds 0.5 / 0.8│
                                  └───────────────────────┘
Off-chain (not part of runtime): ml/train.py (trains the MLP, exports fixed-point
weights) + ml/model-card.md + static dashboard (reads events via RPC).
```

Only the **training** is off-chain (as in every ML workflow) — the inference is
on-chain, deterministic, and reproducible by anyone from the emitted `Scored`
events. This is a measured answer to the Reactive team's own claim that
"meaningful ML inference cannot run on-chain": a *small* network can.

## Contracts

| Contract | Chain | Role |
|---|---|---|
| `SentinelToken.sol` | Base Sepolia | Minimal demo ERC-20 |
| `SentinelVault.sol` | Base Sepolia | Holds tokens; `pause()`/`quarantine()` only via callback |
| `NeuralSentinel.sol` | Lasna | `AbstractReactive`; subscribes `Transfer`, scores, requests callback |
| `SentinelGuard.sol` | Base Sepolia | `AbstractCallback`; `onScored()` → quarantine / flag (idempotent via `logKey`) |

Generated from the official Reactive MCP (`plan_rc` → `get_rc_template` →
`check_rc_source`); no legacy APIs (`vmOnly` / `emit Callback`).

## Build & test

```shell
forge build
forge test   # local full-cycle simulation via reactive-test-lib (omni branch)
```

Requirements: Foundry 1.9.0, solc 0.8.29 (see `foundry.toml`: `via_ir`,
`evm_version = "cancun"` — required by the Omni test engine).

## Model

See [`ml/spec.md`](ml/spec.md): 4 features (relative amount vs rolling median,
sender age, receiver age, sender burst), MLP 4→4→1 with algebraic-sigmoid
activation (identical in Python and Solidity), fixed-point scale 1,000,000,
thresholds 0.5 (flag) / 0.8 (quarantine). Training: `ml/train.py`.

## Demo

- **Video (2:42):** [docs/demo-video.mp4](docs/demo-video.mp4) — narrated walkthrough of the live demo: small transfer → FLAG (0.7266), BIG transfer → QUARANTINE (0.8608), release after the 1-hour timelock.
- **Evidence:** [SUBMISSION.md](SUBMISSION.md) (full tx-hash table) and [docs/day2-demo-receipt.md](docs/day2-demo-receipt.md) — 3/3 demo loops + release, 2 Dec 2026 04:13–05:21 WIB, verified on-chain.

## Status

- [x] Day 0 (1 Dec): repo + MCP plan/template, skeleton compiles, 3/3 tests green
- [x] Day 1 (2 Dec): model trained, 4 contracts, 20 tests, Solidity-vs-Python agreement (max diff 2/1e6)
- [x] Day 2 (2 Dec): testnet deploy + 3/3 full loops on-chain, quarantine proven, release proven
- [x] Day 3 (2 Dec): demo video (2:42) + SUBMISSION.md; QA passed (v3, 1920×1080)
- [ ] Day 4 (5 Dec): submit Build on DoraHacks (final action, needs builder confirmation)

## License

MIT
