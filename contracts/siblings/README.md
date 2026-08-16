# Siblings — excluded from the target's graph, kept as pattern evidence

The `VestingFactory` deployed **662** vaults (full list: `../../evidence/factory-deployments.csv`).
They share the target's template but are **not** part of *this* target's trust graph — different
tokens, different owners, no edge to `0x1453…72F2`. They are relevant only as evidence that the
template's owner-drain design is real and exercised.

## Highlighted sibling: Architex / arcx

| | |
|---|---|
| arcx `Vesting` | `0xbc57de8632180dff7f3b1f14010a72e50bcd31fd` |
| held token (ARCX) | `0x9f44218d487bff2f81bef45202601df4bd4d1055` |
| owner | `0xcbea912c04dfe3b4582d45474c13bf3bb665ebef` |
| outcome | 1,500,000 ARCX swept to owner on 2025-07-14 via `stopVesting` (empty proof) |

Full decoded evidence: [`../../evidence/arcx-drain.md`](../../evidence/arcx-drain.md).

## Why no source files here

Every sibling is the **same** template bytecode as the target (`contracts/factory/src/Vesting.sol`
/ `contracts/target/Vesting.flat.sol`). Duplicating 662 identical trees would add noise, not
information. The template source is already in the repo; the per-sibling facts that matter
(token, owner, amount, drain tx) are in the CSV and the arcx write-up. If a specific sibling ever
needs its own held-token source, resolve that token address the same way the target's PATIENCE was
resolved (Blockscout `smart-contracts` endpoint).

## Only-our-token check

Of the 662 deployments, **exactly one** uses the PATIENCE token (`0x6D96…5624`) — this target.
Our owner `0xbcAD0a…` deployed **only** this vault. So PATIENCE is vested nowhere else, and the
target's graph does not widen through the sibling set.
