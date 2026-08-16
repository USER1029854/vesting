# Artifact 1 — Complete externally-reachable entry-point enumeration

Built mechanically from source (`grep` of every `function`/`receive`/`fallback`/`constructor`,
cross-checked against inherited bases), then annotated. Scope = the three contracts with custom
logic: **Vesting** (target), **PatienceToken**, **VestingFactory**. OZ libraries (MerkleProof,
SafeERC20, Address, BitMaps, Ownable, AccessControl, ReentrancyGuard, Context, Strings, Math,
ERC165) are byte-identical to canonical upstream v4.9.x (see `../integrity/`) and are treated as
trusted; their inherited *public* functions are still listed where a contract exposes them.

**Attacker model.** Unprivileged caller: not `Vesting.owner` (`0xbcAD0a…`, EOA), not
`PatienceToken` admin (renounced to `0x0000…0001` — no live party), not `VestingFactory` owner
(Gnosis Safe) or admin (`0xba9e…`). Has flash loans, many addresses, atomic multi-step txs,
hostile standards-compliant tokens, extreme inputs, unlimited patience. "Privileged party using
its own legitimate powers" is out of scope by the task's exclusion rule; those rows are marked
**[PRIV — excluded]** and the guard is still shown.

Legend: **State** = can change storage / move value. **View** = read-only. Reachability of a
value/control abuse is in the last column.

---

## 1. Vesting — `contracts/target/Vesting.flat.sol` (the target)

No `receive`, no `fallback`, no `payable` function ⇒ the contract cannot receive ETH and has no
default-function surface. Immutables `token`, `merkleRoot`; storage `owner`, `claimed`,
`_brokenMerkleRootEmergencyWithdrawPossible` (slot 2), `_revokedBitmap`.

| # | Entry point | Kind | Guard | Can an unprivileged attacker abuse it? |
|---|---|---|---|---|
| V1 | `claim(index,account,amount,revocable,start,end,cadence,percentageOnStart,merkleProof,claimAmount)` | State | `MerkleProof.verifyCalldata` over `keccak256(abi.encodePacked(index,account,amount,revocable,start,end,cadence,percentageOnStart))` must equal `merkleRoot`; `!getRevoked(index)`; `claimAmount ≤ getClaimable(...)` | **No.** Only real allocations pass the proof; funds always go to the committed `account` (in the hashed leaf), never to the caller; total is capped at the committed vesting schedule via `claimed[index]`. Callable by anyone (sender check commented out) but that only *pushes* a beneficiary's own tokens to them / disarms owner emergency path — no caller gain. See map D-1, D-2. |
| V2 | `stopVesting(index,account,amount,revocable,start,end,cadence,percentageOnStart,merkleProof)` | State | `onlyOwner` (`msg.sender==owner`) + valid proof + `revocable` + `block.timestamp<end` + not revoked | **[PRIV — excluded]** owner-only; sends `amount−claimed` to `owner`. Unprivileged cannot pass `onlyOwner`. |
| V3 | `emergencyWithdraw()` | State | `onlyOwner` **and** `_brokenMerkleRootEmergencyWithdrawPossible==true` | **[PRIV — excluded]** owner-only 100% sweep to `owner`. Flag is live-true (0 claims) but the `onlyOwner` gate is not reachable by an attacker; the flag cannot be re-set true by anyone. |
| V4 | `transferOwnership(newOwner)` | State | `onlyOwner`, `newOwner != 0` | **[PRIV — excluded]** owner-only. Uses `msg.sender` (correct), not `tx.origin`. No self-grant path for an attacker. |
| V5 | `getClaimable(index,amount,start,end,cadence,percentageOnStart)` | View | — | No state change; pure function of committed params + `block.timestamp` + `claimed[index]`. |
| V6 | `getRevoked(index)` | View | — | read-only. |
| V7 | `token()` / `merkleRoot()` / `MAX_PERCENTAGE()` / `owner()` / `claimed(uint256)` | View (auto) | — | read-only getters. |
| V8 | `constructor(_token,_merkleRoot,_owner)` | one-time | `_merkleRoot != ""` | Not runtime-reachable. Sets `owner`, immutables, flag=true. |

**Result for Vesting:** the only unprivileged state-changing entry is **V1 `claim`**, fully
constrained by the merkle commitment. All three fund-movers (V1/V2/V3) are guarded; V2/V3/V4 are
privileged and excluded. No unprivileged path to value or ownership.

---

## 2. PatienceToken — `contracts/token/PatienceToken.sol`

The token the vault holds & calls. Modified OZ-style ERC-20 + `Ownable`(uses `tx.origin`) +
`TokenRecover`, fee-on-transfer. No `receive`/`fallback`; constructor is `payable` (one-time).
`_owner` is live = `0x0000…0001` (ecrecover precompile) ⇒ **every `onlyOwner` function is
permanently uncallable** (no tx can have `tx.origin == 0x..01`); confirmed empirically
(`../live-state/simulations.md`).

| # | Entry point | Kind | Guard | Can an unprivileged attacker abuse it? |
|---|---|---|---|---|
| T1 | `transfer(recipient,amount)` | State | caller spends own balance; `_transfer` non-zero checks | **No.** Moves only the caller's tokens; 1% fee to `FeeAddress`. Conserves supply (debit == sum of credits). No path to others' balances. |
| T2 | `transferFrom(sender,recipient,amount)` | State | `allowance[sender][caller] ≥ amount` | **No.** Needs a pre-existing allowance. The **vault never calls `approve`**, so `allowance(vault,*) = 0` — nobody can pull the vault's 533k PATIENCE. |
| T3 | `approve(spender,amount)` | State | sets `allowance[caller][spender]` | Only affects the caller's own allowance. No effect on others. |
| T4 | `increaseAllowance` / `decreaseAllowance` | State | caller's own allowance | Same as T3. |
| T5 | `updateFee(txFee,burnFee,FeeAddress)` | State | `onlyOwner` (`tx.origin==_owner==0x..01`) | **[PRIV + DEAD]** would let owner set fee to 100% / freeze transfers; **uncallable** (owner is a precompile). Empirically reverts even from the original owner. |
| T6 | `recoverERC20(tokenAddress,amount)` | State | `onlyOwner` | **[PRIV + DEAD]** uncallable. Would sweep ERC-20s held by the token contract (the token holds none relevant to the vault). |
| T7 | `transferOwnership(newOwner)` / `renounceOwnership()` | State | `onlyOwner` | **[PRIV + DEAD]** uncallable; ownership frozen at `0x..01`. |
| T8 | `_mint` | internal | constructor-only | **No public mint** ⇒ supply fixed at 7,777,777. Not externally reachable. |
| T9 | views: `name,symbol,decimals,totalSupply,balanceOf,allowance,owner,_owner,txFee,burnFee,FeeAddress,Optimization` | View | — | read-only. |
| T10 | `constructor(...)` payable | one-time | — | Mints total supply to `tokenOwner`; forwards `msg.value` to `feeReceiver`. Not runtime-reachable. |

**Result for PatienceToken:** unprivileged surface = standard ERC-20 self-service (T1–T4) plus a
fee-on-transfer skim that only touches the caller's own transfer. Fixed supply, no live admin, no
allowance from the vault. No unprivileged path to others' value.

---

## 3. VestingFactory — `contracts/factory/src/VestingFactory.sol`

Deployed the target but **retains no power over it** (see `../contracts/factory/AUDIT-NOTE.md`);
holds no standing token/ETH balance. `Ownable + AccessControl + ReentrancyGuard`. No
`receive`/`fallback`; `createVesting` is `payable`. Included for completeness — nothing here
reaches the target vault or its tokens.

| # | Entry point | Kind | Guard | Can an unprivileged attacker abuse it? |
|---|---|---|---|---|
| F1 | `createVesting(token,merkleRoot,totalAmount) payable` | State | `nonReentrant`; `totalAmount!=0`; fee via `handleFees` | **No cross-user impact.** Deploys a *new* vault owned by `msg.sender` and pulls `totalAmount` **from `msg.sender`** into it. An attacker only ever funds their own vault with their own tokens. Hostile-token reentrancy blocked by `nonReentrant`. (Stuck-ETH note: if computed fee is 0, sent `msg.value` is retained by the factory — attacker's own ETH, unrecoverable, benefits no one. Observation O-5.) |
| F2 | `setFeeParams(priceEstimator,router,pair,feesInUSD,companyWallet)` | State | `onlyOwner` + `onlyContract(router)` + `onlyContract(pair)` + `companyWallet!=0` | **[PRIV — excluded]** factory owner only; sets deploy-fee params. No effect on deployed vaults. |
| F3 | `setFeelessToken(token,feeless)` | State | `onlyOwner` | **[PRIV — excluded]** deploy-fee config only. |
| F4 | `updateWhitelist(wallet,noFee)` | State | `hasRole(WHITELIST_ROLE,caller) \|\| owner()==caller`; `nonReentrant` | **No self-grant.** Unprivileged lacks the role and isn't owner ⇒ reverts `NotAuthorizedToWhitelist`. Only toggles deploy-fee exemption anyway. |
| F5 | `grantRole/revokeRole` (AccessControl) | State | `onlyRole(getRoleAdmin(role))` = `DEFAULT_ADMIN_ROLE` (`0xba9e…`) | **[PRIV — excluded]** admin only; attacker cannot self-grant. Roles govern factory fees/whitelist, never a deployed vault. |
| F6 | `renounceRole(role,account)` (AccessControl) | State | `account == _msgSender()` | Can only renounce *your own* role; an attacker holds none. No escalation. |
| F7 | `transferOwnership/renounceOwnership` (Ownable) | State | `onlyOwner` | **[PRIV — excluded]** factory owner only. |
| F8 | `getFeeInETH(token)` | View | — | Reads `uniV2Pair.getReserves()` / `priceEstimator`. Flash-manipulable read, but output only sizes the **deploy fee** paid to the operator — not user funds, not the target. Dismissed, see map D-6. |
| F9 | `isFreeToken` / `hasRole` / `getRoleAdmin` / `supportsInterface` / and auto-getters (`isWethFirst,feesInUSD,companyWallet,uniV2Router,uniV2Pair,feelessTokens,whitelistedWallets,WHITELIST_ROLE,priceEstimator,DEFAULT_ADMIN_ROLE`) | View | — | read-only. |
| F10 | `constructor()` | one-time | — | `_setupRole(DEFAULT_ADMIN_ROLE, msg.sender)`. Not runtime-reachable. |

**Result for VestingFactory:** no unprivileged state-changer touches anyone else's funds or any
deployed vault; privileged config functions cannot be reached by an attacker and, even if they
were, do not reach the target vault.

---

## Coverage statement

Every `public`/`external` function, and the absence of `receive`/`fallback`, has been listed and
accounted for across all three contracts. Internal/private helpers (`_transfer`, `_mint`,
`_burn`, `_approve`, `_beforeTokenTransfer`, `handleFees`, `safeTransferETH`, `setRevoked`,
SafeMath, MerkleProof internals) are reachable only through the entry points above and are
analyzed where their caller is analyzed. Nothing in the surface was sampled or skipped.
