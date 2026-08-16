# Audit bundle — PATIENCE Vesting (`0x1453…72F2`, Base)

Self-contained, audit-ready snapshot of a hand-rolled merkle-drop **Vesting** contract on
Base and **everything its security depends on**, in both directions of the trust graph.
Everything here was pulled from chain / verified-source explorers on **2026-08-16** and is
reproducible from the addresses below. This bundle does **not** judge exploitability — it
makes sure nothing that bears on the target's security is unread, unrecovered, or unnamed.

| | |
|---|---|
| **Target** | `0x1453c790c2Ee32E9D852078428ba9065103472F2` (contract name `Vesting`) |
| **Chain** | Base mainnet (chainId 8453) |
| **Holds** | **533,611.27 PATIENCE** (≈ $1.67M at discovery FDV) — read live |
| **Deployed** | 2025-07-16 by `VestingFactory` `0xd1EBaa10…613fED` |
| **Source** | Verified on Blockscout (uploaded 2026-08-14); **not** on Etherscan |
| **Owner** | `0xbcAD0a417b299f611f386e9ab38A049E06494C0c` — plain **EOA**, no multisig/timelock |

## The one-paragraph shape of the system

`Vesting` is a merkle-drop vault. It stores exactly three things that matter — the token it
holds (`token`), a `merkleRoot` committing to an off-chain allocation table, and a single
`owner`. It calls out to exactly one external contract (the **PatienceToken** ERC-20) and
sends value to exactly one place (the **owner**). Downstream, therefore, the whole graph is
`Vesting → PatienceToken` (plus the owner as a value sink). Upstream — who can move the money
without being the target — the whole graph is **the owner EOA**, which holds two owner-only
withdrawal paths (`emergencyWithdraw`, `stopVesting`). The token cannot mint (fixed supply)
and its admin is renounced to a dead precompile, so the token side of the value is frozen.
The factory that deployed the vault keeps **no** power over it. The graph genuinely resolves
in a handful of contracts; that is completeness here, not laziness.

## Start here

| Read | For |
|---|---|
| [`MAP.md`](MAP.md) | **The map.** Full trust graph both directions, every address named, every edge, per-contract behavior, where each contract's code lives in this repo. |
| [`UNRESOLVED.md`](UNRESOLVED.md) | **What is *not* fully pinned down** — off-chain merkle tree, owner key custody, one unverified factory-scope contract. Each with the specific question it leaves open. |
| [`live-state/`](live-state/) | Live on-chain reality on 2026-08-16: roles, balances, the armed drain flag, frozen fee params — plus **empirical simulations** of who can call what. |
| [`evidence/`](evidence/) | On-chain proof: the target's zero-events-in-396-days record, the arcx sibling drain (decoded), all 662 factory deployments. |
| [`integrity/`](integrity/) | Are the shared building blocks (OpenZeppelin) genuine? Diffs vs real upstream. |
| [`contracts/`](contracts/) | **The source tree** — actual code of every contract in the graph. |

## Source tree layout (`contracts/`)

```
contracts/
├── target/Vesting.flat.sol        # THE TARGET — deployed & verified flattened source (0x1453…72F2)
├── token/PatienceToken.sol        # the ERC-20 it holds & calls (0x6D96…5624) — verified
├── factory/                       # VestingFactory verified Foundry project (0xd1EBaa10…) — provenance + shared template
│   ├── src/VestingFactory.sol     #   the deployer
│   ├── src/Vesting.sol            #   canonical (unflattened) template == the target's logic
│   ├── src/interfaces/…           #   factory's Uniswap/price interfaces
│   └── lib/openzeppelin-contracts/#   OZ deps exactly as verified
└── siblings/README.md             # arcx sibling (excluded from graph) — pattern evidence pointer
```

Every contract the target reaches is present here as real, readable source — all of it turned
out to be verified. Nothing in the value path required bytecode recovery. The one unverified
contract found (`priceEstimator`) sits in the **factory's** deploy-fee path, not the target's
value path; it is named and bounded in [`UNRESOLVED.md`](UNRESOLVED.md).

## Reproduce

- Etherscan V2 (`chainid=8453`) has **no** verified source for the target (free tier also blocks
  Base creation lookups). Use **Blockscout**: `https://base.blockscout.com/api/v2/smart-contracts/<addr>`.
- Live reads / simulations: any Base RPC (`https://mainnet.base.org`). See
  [`live-state/simulations.md`](live-state/simulations.md) for exact calldata.
- [`provenance.md`](provenance.md) records where every file came from.
