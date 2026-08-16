# Evidence — the owner-drain is real: the arcx sibling (2025-07-14)

The target's drain paths are not hypothetical. A **sibling** deployed by the same
`VestingFactory` — the Architex/arcx vault — was drained by its owner. This vault is **excluded
from the target's trust graph** (different token, different owner); it is here purely as
**behavioral precedent** that owners of these template vaults do sweep them.

## The sibling

| | |
|---|---|
| arcx `Vesting` | `0xbc57de8632180dff7f3b1f14010a72e50bcd31fd` |
| held token (ARCX) | `0x9f44218d487bff2f81bef45202601df4bd4d1055` |
| owner (creator) | `0xcbea912c04dfe3b4582d45474c13bf3bb665ebef` |
| deposited | 1,500,000 ARCX (2025-03-31) |
| current balance | **0 — fully swept** (read live) |
| `Claim` events | 0 |
| `VestingRevoked` events | **1** |

## The sweep — decoded

- **tx** `0x4cf10ea86b55b24ac9f0379bfc09ff5c8299bcf8aef0ac81a08d3c4088994eb3`, 2025-07-14
- **from** `0xcbea912c…` (owner) → **to** `0xbc57de86…` (the vault)
- **method** `0xfa9f0a80` = **`stopVesting(...)`** — *not* `emergencyWithdraw()`
- **decoded args:** `index=0`, `account=0x9b378d17F539bf85dD777cc1DfbBeE62945F4BEE`,
  `amount=1,500,000`, `revocable=true`, `start=1743518220`, `end=1806590220`, `cadence=1`,
  `percentageOnStart=0`, **`merkleProof = []` (empty)**
- **effect:** one `Transfer` of exactly **1,500,000 ARCX** out of the vault to the owner
  `0xcbea912c…`; balance → 0.

## Why the empty proof worked — and what it tells us about single-leaf trees

`MerkleProof.processProof([], leaf)` returns `leaf` unchanged, so verification passes **iff
`merkleRoot == leaf`**. arcx's root was therefore set to a **single leaf** equal to
`keccak256(0, 0x9b378d17…, 1.5e6·1e18, true, start, end, 1, 0)`. Because that single leaf was
`revocable` and covered the entire deposit, the owner revoked it with an empty proof and took
everything.

## Read-across to the target (careful about what transfers)

- **Same template, same owner-drain surface.** Confirms owners do exercise these paths.
- **Two differences to keep straight:**
  1. The arcx owner used **`stopVesting`**; the discovery note's "emergencyWithdraw … same path"
     is imprecise — chain data shows `stopVesting`. The target, by contrast, has
     **`emergencyWithdraw` armed** (flag `true`, 0 claims), which needs **no proof at all** — an
     even more direct drain than arcx used.
  2. Whether the target's root is likewise a single revocable full-deposit leaf (⇒ empty-proof
     `stopVesting` also available) is **inferred, not proven** — its tree is off-chain
     (`UNRESOLVED.md` §A1). The target's `emergencyWithdraw` route does not depend on that.
- **Fee note:** arcx moved 1,500,000 exactly (no haircut) ⇒ ARCX is not fee-on-transfer, unlike
  PATIENCE (which skims 1% on the target's withdrawals).
