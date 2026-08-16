# Artifact 2 — State-dependency map & composition analysis

The inventory (Artifact 1) is not the audit. Real exploits on systems like this are usually two
correct-looking functions composed. This map lists **what each entry point writes**, **which
readers trust that state**, and then works every pair/sequence an unprivileged actor can stage —
including cross-contract — and shows why none yields value or control.

## 1. Storage writes → readers

### Vesting (slots: `owner`=0, `claimed`=1, `_brokenMerkleRootEmergencyWithdrawPossible`=2, `_revokedBitmap`=3; immutables `token`,`merkleRoot`)

| State | Written by | Read by | Attacker can write it? |
|---|---|---|---|
| `owner` | constructor; `transferOwnership` (V4, onlyOwner) | `onlyOwner` modifier (V2/V3/V4); recipient of `stopVesting`/`emergencyWithdraw` | **No** — writer is owner-gated, uses `msg.sender`. |
| `claimed[index]` | `claim` (V1) `+= claimAmount` | `getClaimable` (V5→used by V1 & V2); `stopVesting` (V2) | Yes, but only *increments*, only for an index whose leaf the caller can prove, capped so total ≤ committed `amount`. |
| `_brokenMerkleRootEmergencyWithdrawPossible` | constructor(`true`); `claim` sets `false` | `emergencyWithdraw` (V3) | Yes — `claim` flips it `false`. **No writer ever sets it `true` again.** |
| `_revokedBitmap[index]` | `stopVesting`→`setRevoked` (V2, onlyOwner) | `getRevoked` (V1/V2) | **No** — writer is owner-gated. |
| `token`, `merkleRoot` | constructor (immutable) | everywhere | **No** — immutable. |

### PatienceToken

| State | Written by | Read by | Attacker can write it? |
|---|---|---|---|
| `_balances[a]` | `_transfer` (T1/T2); `_mint` (ctor) | `balanceOf`; `_transfer`; (Vesting `emergencyWithdraw` reads `balanceOf(vault)`) | Only own balance via own transfers; cannot decrease another account's balance. |
| `_allowances[o][s]` | `approve`(T3); `increase/decrease`(T4); `transferFrom`(T2) | `transferFrom`; `allowance` | Only `_allowances[attacker][*]`. **Vault never writes an allowance ⇒ `allowance(vault,*)=0`.** |
| `_totalSupply` | `_mint`(ctor); `_burn`(unused) | `totalSupply` | **No** — no reachable mint/burn. Fixed 7,777,777. |
| `txFee,burnFee,FeeAddress` | `updateFee`(T5, onlyOwner) + ctor | `_transfer` fee logic | **No** — owner is `0x..01`, `updateFee` uncallable (empirically reverts). Frozen. |
| `_owner` | `transferOwnership/renounce`(dead)+ctor | `onlyOwner` (`tx.origin`) | **No** — frozen at `0x..01`. |

### VestingFactory (no bearing on the target — listed for completeness)

| State | Written by | Read by | Attacker can write it? |
|---|---|---|---|
| fee params (`feesInUSD,companyWallet,uniV2Router,uniV2Pair,priceEstimator,isWethFirst`) | `setFeeParams`(F2, onlyOwner) | `getFeeInETH`(F8)/`handleFees`(F1) | **No** — owner-gated. |
| `feelessTokens` | `setFeelessToken`(F3, onlyOwner) | `isFreeToken`/`getFeeInETH` | **No.** |
| `whitelistedWallets` | `updateWhitelist`(F4, role/owner) | `getFeeInETH` | **No** — role-gated. |
| roles | `grantRole/revokeRole`(admin) | `hasRole` | **No** self-grant. |

**Key structural facts that collapse most of the surface:**
- The **only** storage an unprivileged actor can write anywhere in the target's value path is
  `claimed[index]` (up) and `_brokenMerkleRootEmergencyWithdrawPossible` (down), both only via a
  **merkle-proven** `claim`, and their own PatienceToken balance/allowance.
- **No reader in the value path prices off a manipulable quantity.** `getClaimable` reads only
  committed leaf params + `block.timestamp` + `claimed[index]`. There is no reserve, stored
  price, external `balanceOf`, supply figure, or accumulator that an attacker can move and then
  read for gain. (The one `balanceOf` read — `emergencyWithdraw` — is behind `onlyOwner`.)

## 2. Sequences worked (single actor, atomic or multi-tx)

| ID | Sequence attempted | Why it does **not** yield value/control |
|---|---|---|
| D-1 | `claim` to redirect a beneficiary's tokens to the attacker | `account` is inside the hashed leaf; changing it breaks `MerkleProof.verifyCalldata` → `InvalidProof`. Transfer target is always the committed `account`. |
| D-2 | `claim` repeatedly / with inflated `amount` or `claimAmount` to over-draw | `amount,start,end,cadence,percentageOnStart` are committed in the leaf; `claimAmount ≤ getClaimable`; `claimed[index]` accumulates and is subtracted. Sum of claims ≤ committed `amount` (after `end`, `getClaimable = amount − claimed`, exact). No inflation. |
| D-3 | Empty-proof `claim` (`proof=[]`) → passes iff `leaf==merkleRoot` | Requires a keccak256 **preimage** of `merkleRoot` (all 8 fields). Not brute-forceable. And even with it, funds go to that leaf's committed `account`, not the attacker (unless attacker *is* the beneficiary = legitimate). No theft. (This is exactly how the arcx *owner* — not an attacker — swept its single-leaf vault; see `../evidence/arcx-drain.md`.) |
| D-4 | `claim` (write `_broken…=false`) → `emergencyWithdraw` (reads it) | `emergencyWithdraw` is `onlyOwner`; the attacker cannot call it. Flipping the flag only *removes* the owner's emergency path (griefs the owner, requires a valid leaf, nets the attacker nothing). See O-2. |
| D-5 | Reentrancy: interleave a callback during `claim`'s `safeTransfer` | `token` is the fixed PatienceToken, whose `_transfer` makes **no call to `account`** (no ERC-777/hook) — no reentrancy handle. And `claimed[index]` + flag are written **before** the transfer (CEI). Nothing to reenter. |
| D-6 | Flash-manipulate `uniV2Pair` reserves → `createVesting` with low `msg.value` (read via `getFeeInETH`) | Only lowers the **deploy fee** paid to `companyWallet` (operator revenue), bounded by `feesInUSD`; costs flash-loan fee + pool impact > the saved fee ⇒ not profitable and not disproportionate. Touches no user funds and not the target vault. Also `priceEstimator` may route around the pool entirely. Out of the target's value path. |
| D-7 | Hostile token into `createVesting` (reentrancy / weird `transferFrom`) | `nonReentrant` blocks reentry; the deployed vault and the pulled tokens are the attacker's own; no cross-user state is shared. No gain. |
| D-8 | Cross a vesting boundary (`start`/`cadence`/`end`) between two `claim`s to double-credit | `claimed[index]` persists across the boundary and is always subtracted; boundaries only change `getClaimable` monotonically within `[0, amount]`. No double-credit. |
| D-9 | Rounding-drift accumulation via many tiny `claim`s | All divisions floor **downward**, reducing claimable; `claimed[index]` subtraction is exact. Repetition cannot accumulate above `amount`. Net drift is ≤ 0 for the attacker. |
| D-10 | Pull the vault's tokens via `transferFrom` (needs allowance) | `allowance(vault,*) = 0` — the vault has no code path that calls `approve`. Dead end. |
| D-11 | Grief `emergencyWithdraw` by inflating/deflating the vault's PATIENCE balance it reads | Attacker can only *add* PATIENCE to the vault (donation), never remove another's balance; and `emergencyWithdraw` is owner-only regardless. No attacker gain. |
| D-12 | Manipulate token fee routing so `claim`'s 1% fee lands on the attacker | `FeeAddress` is frozen (`updateFee` dead). The fee always goes to `0xBb0E97…`. Not attacker-influenceable. |

## 3. Compositions that don't exist (documented so the reader sees they were sought)

- No function reads a **spot reserve / stored price / TWAP** in the target's value path ⇒ no
  oracle-manipulation composition (the only reserve read is the factory's deploy-fee sizing, D-6).
- No **flash-mintable/​borrowable internal accounting** (shares, LP, debt, rewards) exists — the
  vault is a flat custodian of one token with a schedule; there is nothing to inflate.
- No **signature/permit** path ⇒ no forge/replay composition.
- No **delegatecall / upgrade / proxy** in any of the three contracts ⇒ no implementation-swap or
  storage-collision composition.

## Verdict of the composition pass

Across every writer→reader pair an unprivileged actor can touch, and every staged sequence
(D-1…D-12), no combination produces value extraction or control seizure. The single cross-function
dependency an attacker *can* influence (`claim` → `_broken…` → `emergencyWithdraw`, D-4) transfers
**no** value to the attacker and is gated on the owner side. Both passes — surface and
compositions — are exhausted.
