# Provenance — where every file came from

All data captured **2026-08-16**, Base mainnet (chainId 8453). Reproducible from the addresses in
`addresses.json`.

## Verified source

| File in repo | Source of truth | How fetched |
|---|---|---|
| `contracts/target/Vesting.flat.sol` | Target `0x1453…72F2`, verified on **Blockscout** (verified 2026-08-14) | `GET base.blockscout.com/api/v2/smart-contracts/0x1453…72F2` → `source_code` (single flattened file, `Vesting.sol`, solc 0.8.17, optimizer on) |
| `contracts/token/PatienceToken.sol` | Token `0x6D96…5624`, verified on Blockscout | same endpoint → `source_code` (`PatienceToken.sol`, solc 0.8.17) |
| `contracts/factory/**` | Factory `0xd1EBaa10…613fED`, **fully** verified on Blockscout | same endpoint → `source_code` (main) + all `additional_sources` written to their `file_path`s (Foundry layout: `src/`, `src/interfaces/`, `lib/openzeppelin-contracts/`) |
| `integrity/oz_canonical/**` | `github.com/OpenZeppelin/openzeppelin-contracts`, tag **v4.9.3** | `raw.githubusercontent.com/.../v4.9.3/contracts/<path>` |

> **Etherscan V2 note.** `api.etherscan.io/v2/api?chainid=8453` returns **empty source** for the
> target (it is not verified on Etherscan) and rejects `getcontractcreation` on the free tier
> ("Free API access is not supported for this chain"). Blockscout is the source of truth for
> Base verification here.

## Live state, events, simulations (`live-state/`, `evidence/`)

| Artifact | Method |
|---|---|
| `live-state/live_state.json`, `live-state/live-state.md` | `eth_call` / `eth_getCode` / `eth_getStorageAt` on `https://mainnet.base.org`, cross-checked on `base.llamarpc.com` + `base-rpc.publicnode.com` |
| slot-2 armed-flag read | `eth_getStorageAt(0x1453…, 0x2, latest)` = `0x…01` |
| `live-state/simulations.md` | `eth_call({to, data, from})` against current state, `from` = arbitrary `0xDeaD…Beef` vs privileged addresses; custom-error selectors decoded |
| `evidence/target-events.md` | Blockscout `?module=logs&action=getLogs` by `topic0`, and `/api/v2/addresses/<t>/logs` |
| `evidence/arcx-drain.md` | `eth_getTransactionByHash` + ABI-decode of the `stopVesting` calldata; Blockscout token-transfers + logs |
| `evidence/factory-deployments.csv` | Blockscout `getLogs` on the factory, `topic0 = keccak("VestingCreated(address,address,address,bytes32,uint256,uint256)")`, all 662 events decoded |

## Integrity method (`integrity/`)

- `diff` of `contracts/factory/lib/openzeppelin-contracts/...` against `integrity/oz_canonical/...`
  (byte-level, whitespace-normalized).
- Comment/whitespace-normalized comparison of the four libraries inlined in
  `contracts/target/Vesting.flat.sol` against the same canonical files.

## Constructor args (decoded, from Blockscout verification metadata)

- Target `Vesting`: `_token = 0x6D96…5624`, `_merkleRoot = 0xa9edb0fd…a2e6`, `_owner = 0xbcAD0a…4C0c`.
- `PatienceToken`: name `Patience Token`, symbol `PATIENCE`, decimals `18`, initialBalance
  `7777777`, `_txFee=1`, `_burnFee=0`, `_FeeAddress=0x7daD35…DDDA0`, `tokenOwner=0x7daD35…DDDA0`,
  `feeReceiver=0x51e46f…582a`.
