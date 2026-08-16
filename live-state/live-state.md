# Live on-chain state — snapshot 2026-08-16

Chain: Base (chainId 8453). Sources: `https://mainnet.base.org` (primary), cross-checked against
`base.llamarpc.com` / `base-rpc.publicnode.com` and Blockscout. Machine-readable copy:
[`live_state.json`](live_state.json). This is the "reality the code can't show" — who holds power
*right now*, what's armed, what's frozen.

## Target `Vesting` `0x1453c790c2Ee32E9D852078428ba9065103472F2`

| Field | Value | How |
|---|---|---|
| `owner()` | `0xbcAD0a417b299f611f386e9ab38A049E06494C0c` | eth_call |
| owner is contract? | **No — EOA** (`eth_getCode` = `0x`) | eth_getCode |
| `token()` | `0x6D96f18F00B815B2109A3766E79F6A7aD7785624` | eth_call |
| `merkleRoot()` | `0xa9edb0fdf13e54d5c7154039822f4d29766953ee3701083e990a1f4bf785a2e6` | eth_call |
| **slot 2** `_brokenMerkleRootEmergencyWithdrawPossible` | **`0x…01` = TRUE — emergency drain ARMED** | eth_getStorageAt |
| PATIENCE balance | **533,611.273239** (`0x70ff2005992d44947000`) | token.balanceOf |
| `claimed(0)` | `0` | eth_call |
| `getRevoked(0)` | `false` | eth_call |
| `Claim` events (all-time) | **0** | Blockscout logs |
| `VestingRevoked` events (all-time) | **0** | Blockscout logs |
| **all** events (all-time) | **0** | Blockscout logs |
| standing ERC-20 approvals *from* the vault | **none** (no `approve` code path ⇒ allowance = 0) | code |

## PatienceToken `0x6D96f18F00B815B2109A3766E79F6A7aD7785624`

| Field | Value | Note |
|---|---|---|
| `name` / `symbol` / `decimals` | Patience Token / PATIENCE / 18 | |
| `totalSupply` | **7,777,777.0** | fixed — matches one-time constructor mint |
| `owner()` **and** `_owner()` | **`0x0000000000000000000000000000000000000001`** | ecrecover precompile → **admin effectively renounced** |
| `FeeAddress()` | **`0xBb0E97108dABe7fbf743537A38Ce064d03978E75`** (EOA) | current 1% fee recipient |
| `txFee` / `burnFee` | **1** (=1%) / **0** | frozen (owner is `0x..01`) |
| fee params mutable? | **No** — `updateFee`/`transferOwnership`/`recoverERC20` revert (see simulations) | |
| original owner+FeeAddress (constructor) | `0x7daD356c8f480509d5761c208dC4ECb2518dDDA0` (EOA) | still holds 839,322 PATIENCE |
| constructor `feeReceiver` | `0x51e46fDDF884518d96EbeA18023f7B2d0A82582a` (EOA) | one-time ETH sink |

> **Live-state correction to the deployment record:** the token's admin address is **not** the
> constructor's `tokenOwner` (`0x7daD35…`). Ownership was moved to `0x0000…0001` and `FeeAddress`
> was changed to `0xBb0E97…` via `updateFee` before the renounce. The design's "owner can raise
> the fee to 100% / freeze transfers" authority therefore exists in code but is **dead in current
> state.**

## VestingFactory `0xd1EBaa101867B3df136640C843d69a4646613fED`

| Field | Value | Note |
|---|---|---|
| `owner()` | `0x6113dD124526f1de389D4539FEa68956656f9195` | **GnosisSafeProxy** (multisig) |
| `DEFAULT_ADMIN_ROLE` holder | `0xba9e621138890A240b31c1aa11C25723B7621918` | factory deployer; `hasRole(ADMIN, owner)=false` |
| `companyWallet` | `0x725363e764Ea25233F29a14594F6388858d90b87` (EOA) | deploy-fee sink |
| `uniV2Router` / `uniV2Pair` | `0x6BDED4…` (UniswapV2Router02) / `0xEDc8F8…` (UniswapV2Pair) | verified |
| `priceEstimator` | `0xF5Cf29567350EBaD9854eA22f3281d508Ef1B96C` | **UNVERIFIED** (factory-scope) |
| `feesInUSD` / `isWethFirst` | 100000000 / true | |
| total vaults deployed | **662** | `evidence/factory-deployments.csv` |
| power over the target | **none** (owner set to deployer at create; no stored child ref) | code |

## Proxies

None. Target, token, and factory are all non-proxy contracts (`proxy_type: none` on Blockscout;
no delegatecall targets in source). Nothing to resolve through.
