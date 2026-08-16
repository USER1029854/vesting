# Trust-graph map — PATIENCE Vesting

Target: **`0x1453c790c2Ee32E9D852078428ba9065103472F2`** (`Vesting`) on Base (chainId 8453).
Snapshot date: **2026-08-16**. Every address below was reached by following what the code
actually stores, reads, calls, or sends value to — and, in the upstream direction, by asking
what can move the target's money without being the target. Values marked **(read)** were read
from chain; **(code)** are proven by the source in this repo; **(inferred)** are reasoned and
flagged as such.

---

## 1. Address inventory

Machine-readable copy: [`addresses.json`](addresses.json).

### In the target's trust graph (in scope)

| Address | Role | Type | Code in repo | Notes |
|---|---|---|---|---|
| `0x1453c790c2Ee32E9D852078428ba9065103472F2` | **Target `Vesting`** | contract, verified | `contracts/target/Vesting.flat.sol` | holds 533,611 PATIENCE |
| `0x6D96f18F00B815B2109A3766E79F6A7aD7785624` | **PatienceToken** (the held token; only external call) | contract, verified | `contracts/token/PatienceToken.sol` | fixed-supply fee-on-transfer ERC-20 |
| `0xbcAD0a417b299f611f386e9ab38A049E06494C0c` | **Vesting owner** — the sole authority | **EOA** (code=`0x`) | — | drains via `emergencyWithdraw`/`stopVesting` |
| `0x0000000000000000000000000000000000000001` | PatienceToken `owner` **now** | precompile (ecrecover) | — | admin **effectively renounced** → fee frozen |
| `0xBb0E97108dABe7fbf743537A38Ce064d03978E75` | PatienceToken `FeeAddress` **now** | **EOA** | — | receives 1% of every PATIENCE transfer |
| `0x7daD356c8f480509d5761c208dC4ECb2518dDDA0` | PatienceToken **original** owner+FeeAddress / deployer | **EOA** | — | still holds 839,322 PATIENCE (read) |
| `0x51e46fDDF884518d96EbeA18023f7B2d0A82582a` | PatienceToken constructor `feeReceiver` | **EOA** | — | got deploy ETH once; no ongoing role |

### Deployment provenance / shared template (present for completeness — **no power over target**)

| Address | Role | Type | Code in repo |
|---|---|---|---|
| `0xd1EBaa101867B3df136640C843d69a4646613fED` | **VestingFactory** (deployed the target) | contract, verified | `contracts/factory/` |
| `0x6113dD124526f1de389D4539FEa68956656f9195` | factory `owner` | **GnosisSafeProxy** (multisig) | — |
| `0xba9e621138890A240b31c1aa11C25723B7621918` | factory `DEFAULT_ADMIN_ROLE` (deployer) | EOA | — |

### Factory-scope dependencies (deploy-fee path only — **not** in target value path)

| Address | Role | Type |
|---|---|---|
| `0x725363e764Ea25233F29a14594F6388858d90b87` | factory `companyWallet` (fee sink) | EOA |
| `0x6BDED42c6DA8FBf0d2bA55B2fa120C5e0c8D7891` | factory `uniV2Router` | UniswapV2Router02 (verified) |
| `0xEDc8F86740DAAfED0a38f1b73F9964aa5C80901C` | factory `uniV2Pair` | UniswapV2Pair (verified) |
| `0xF5Cf29567350EBaD9854eA22f3281d508Ef1B96C` | factory `priceEstimator` | **UNVERIFIED** contract → see `UNRESOLVED.md` |

### Sibling / pattern evidence (excluded from the graph — different token & owner)

| Address | Role |
|---|---|
| `0xbc57de8632180dff7f3b1f14010a72e50bcd31fd` | arcx `Vesting` sibling (same template) — drained 2025-07-14 |
| `0x9f44218d487bff2f81bef45202601df4bd4d1055` | ARCX token (sibling's held token) |
| `0xcbea912c04dfe3b4582d45474c13bf3bb665ebef` | arcx owner (received the swept 1.5M) |

---

## 2. The graph

```
                 UPSTREAM (who can move the value)
                 ─────────────────────────────────
   [merkle allocation tree] ....(off-chain; gates claim/stopVesting; root on-chain)
              │  commits to
              ▼
   0xbcAD0a…4C0c  ── owner-only ──►  ┌─────────────────────────────┐
   VESTING OWNER (EOA, 1 key)        │   TARGET  Vesting            │
     • emergencyWithdraw()  ─100%─►  │   0x1453…72F2 (verified)     │
     • stopVesting()  ─revocable──►  │   holds 533,611 PATIENCE     │
     • transferOwnership()          └───────────┬─────────────────┘
                                                 │ safeTransfer / balanceOf   (only external edge)
                 DOWNSTREAM                       ▼
                 ──────────         ┌─────────────────────────────┐
                                    │   PatienceToken             │
                                    │   0x6D96…5624 (verified)    │
                                    │   fixed supply 7,777,777    │
                                    └───┬───────────────┬─────────┘
                       owner = 0x..01 (frozen)     FeeAddress = 0xBb0E…8E75 (EOA)
                       → updateFee/recover DEAD    → +1% of each transfer

   PROVENANCE (no edge back to target):  VestingFactory 0xd1EBaa10… ──created──► target
```

**Read the graph as:** the target leans **downstream** on one contract (PatienceToken) and one
value sink (the owner). **Upstream**, the only thing that can take the money is the owner EOA
(two paths), plus merkle beneficiaries limited to their own allocations. That is the entire
attack surface in terms of code that can move value. It is small because the contract is small
— confirmed by following every edge to a dead end, not by stopping early.

---

## 3. Target — `Vesting` (`contracts/target/Vesting.flat.sol`)

A ~160-line hand-rolled linear-vesting merkle distributor. Immutables `token` and `merkleRoot`;
mutable `owner`; a `claimed` mapping; a `_revokedBitmap`; and a single bool
`_brokenMerkleRootEmergencyWithdrawPossible`.

**Every external/stateful function and its guard (code):**

| Function | Who | What it does | Guard |
|---|---|---|---|
| `claim(index,account,amount,revocable,start,end,cadence,pctOnStart,proof,claimAmount)` | **anyone** | transfers `claimAmount` (≤ vested) of token to **`account`** | merkle proof must match `merkleRoot`; not revoked; sets `_broken…=false` on first success |
| `stopVesting(…same leaf…,proof)` | **owner** | sends `amount − claimed[index]` of token to **owner** | `onlyOwner`; leaf must be `revocable`; not ended; not already revoked |
| `emergencyWithdraw()` | **owner** | sends **100% of the contract's token balance** to **owner** | `onlyOwner` **and** `_brokenMerkleRootEmergencyWithdrawPossible == true` |
| `transferOwnership(newOwner)` | **owner** | moves ownership | `onlyOwner`, non-zero |
| `getClaimable`, `getRevoked` | view | — | — |

**Behavioral facts that define the target's security (all corroborated live):**

1. **`emergencyWithdraw` is armed right now.** `_brokenMerkleRootEmergencyWithdrawPossible`
   lives at storage **slot 2**, read live = `0x…01` (**true**). The flag starts `true` at
   construction and only flips `false` on the **first successful `claim`**. There has **never
   been a claim** (0 `Claim` events in 396 days — see `evidence/target-events.md`), so the flag
   has never flipped. A simulated `emergencyWithdraw()` from the owner **succeeds** against
   current state (see `live-state/simulations.md`). One owner key ⇒ one transaction ⇒ the whole
   balance.
2. **The `claim` sender check is commented out** (line ~790:
   `//if (msg.sender != account) revert InvalidSender();`). So `claim` is callable by *anyone*
   on *any* allocation — but funds always go to the leaf's `account`, never to an arbitrary
   caller. Its security relevance is the reverse: **anyone holding a valid proof could disarm
   `emergencyWithdraw`** by forcing a first claim. Nobody has.
3. **`stopVesting` is a second owner drain.** For any `revocable` leaf whose `end` is in the
   future, the owner pulls `amount − claimed` to itself. If the tree is a single revocable leaf
   for the full deposit (as the arcx sibling's was), `stopVesting` drains everything too — and
   with an **empty proof**, because `MerkleProof` of an empty proof returns the leaf, so it
   verifies iff `root == leaf`. (inferred for this target — the tree is off-chain; **proven**
   for arcx in `evidence/arcx-drain.md`.)
4. **No upgradeability, no proxy, no other privileged setter.** `token` and `merkleRoot` are
   immutable; there is no pause, no fee, no config the owner can flip except ownership itself.
5. **No standing approvals.** `Vesting` contains no `approve`/`safeApprove`/`forceApprove` code
   path, so `allowance(vesting, *)` is provably 0 — nobody has `transferFrom` rights over its
   tokens (code).

The deployed flattened source is logically **identical** to the factory's canonical
`contracts/factory/src/Vesting.sol` (same commented-out line included); see `integrity/`.

---

## 4. Downstream — `PatienceToken` (`contracts/token/PatienceToken.sol`)

The only contract the target calls (`safeTransfer`, `balanceOf`). A custom meme-token template
("toadgod/PATIENCE"), **not** a stock OZ ERC-20 — several deliberate deviations matter:

- **Fixed supply.** `_mint` is internal and invoked **once** in the constructor
  (7,777,777 × 1e18 to the deployer). **No public mint exists** ⇒ the token cannot be inflated.
  `totalSupply` read live = 7,777,777 (matches). This closes the classic "mint-and-dump"
  authority over the value.
- **Fee-on-transfer.** `_transfer` sends `amount / (100/txFee)` to `FeeAddress` whenever
  `sender != FeeAddress`. Live `txFee = 1` ⇒ **1%**. So every transfer *out of the vesting*
  (claim / stopVesting / emergencyWithdraw) loses 1% to `FeeAddress` `0xBb0E…8E75`. `burnFee=0`.
- **`Ownable` is modified to use `tx.origin`.** `onlyOwner` checks `owner() == tx.origin`, not
  `msg.sender` — a real deviation from OZ (documented, not judged).
- **Owner powers that *existed*:** `updateFee(txFee,burnFee,FeeAddress)` (raise fee to 100% =
  seize transfers, or set `txFee>100` to make `_transfer` revert = freeze all non-FeeAddress
  transfers), `transferOwnership`, `renounceOwnership`, `recoverERC20`.
- **…but the owner is now `0x0000…0001`** (read), the ecrecover precompile — an address no one
  can transact from. So **all of the above are permanently uncallable**: fee and FeeAddress are
  frozen at 1% / `0xBb0E…8E75`. Empirically confirmed: `updateFee` / `transferOwnership` /
  `recoverERC20` **revert** even from the original owner (`live-state/simulations.md`).
- **`_beforeTokenTransfer` hook is empty** (not overridden) ⇒ no blacklist, no pause, no hidden
  transfer gate.

Net: the token side of the value is **frozen and non-inflatable**. The one live economic edge
is the standing 1% skim to `0xBb0E…8E75` on any withdrawal.

Downstream from the token: it stores only `FeeAddress` (EOA) and `_owner` (precompile). The
graph terminates here — no router, pair, or oracle is referenced by the token.

---

## 5. Upstream — who holds power over the target

The worst cases live here, so stated exhaustively:

- **`0xbcAD0a…4C0c` — the Vesting owner. A single EOA** (code=`0x`, read), no multisig, no
  timelock. Holds **both** owner drains (`emergencyWithdraw`, armed; `stopVesting`) plus
  `transferOwnership`. This one key is the entire access-control story for $1.67M.
- **Merkle-allocation beneficiaries** — limited authority: each can pull only their own vested
  allocation, and only if they possess the off-chain leaf + proof. None ever have. Relevant
  because a claim disarms `emergencyWithdraw`.
- **PatienceToken admin** — *would* be an upstream authority over the value (freeze/seize via
  `updateFee`), but is renounced to `0x..01` and therefore **inert**. Recorded because it is a
  live-state fact that could differ on sibling deployments and because the *design* retains the
  power.
- **The factory has none.** `createVesting` sets `owner = msg.sender` and stores no reference to
  the child; there is no callback, no registry with control, no upgrade hook. Verified by
  reading `contracts/factory/src/VestingFactory.sol` — see §6.
- **No other contract holds a role, approval, or exemption over the target.** `Vesting` defines
  no roles beyond `owner` and grants no allowances (code).

---

## 6. Provenance — `VestingFactory` (`contracts/factory/`)

Present because it deployed the target and **is** the shared template — not because the target
reaches it. Key facts (code + live):

- `createVesting(token, root, totalAmount)` → `new Vesting(token, root, msg.sender)` then
  `safeTransferFrom(msg.sender → vesting, totalAmount)`. The deployer becomes owner and funds
  the vault. **The factory keeps no power over the child.**
- Our target funding: logged `totalAmount = 538,999.95`; the vault received ~533,610 (≈1%
  fee-on-transfer haircut, consistent with `txFee=1`); balance read today 533,611.27.
- Factory is `Ownable + AccessControl`: `owner` = a Gnosis Safe `0x6113dD…`; `DEFAULT_ADMIN_ROLE`
  = deployer `0xba9e6211…`. Its `setFeeParams`/`setFeelessToken`/`updateWhitelist` only affect
  **future deploy fees**, computed via `uniV2Pair`/`uniV2Router`/`priceEstimator` — none of which
  touch already-deployed vaults.
- The factory has minted **662** vaults across many tokens/owners (`evidence/factory-deployments.csv`),
  so the `emergencyWithdraw`/`stopVesting` owner-drain design is **systemic to the template**, not
  unique to this deployment.

---

## 7. Off-chain components in the trust path

Named here, evidenced in `UNRESOLVED.md`:

- **The merkle allocation tree.** Only the 32-byte `merkleRoot` is on-chain; the leaf table
  (who/how-much/when, and crucially which leaves are `revocable`) is off-chain. It decides who
  can `claim` and what the owner can `stopVesting`. Its absence/non-distribution is the reason
  the vault has sat unclaimed with the emergency path armed.
- **Owner key custody.** The security of $1.67M reduces to who holds the `0xbcAD0a…` private key
  and the `0x7daD35…`/`0xBb0E97…` keys on the token fee side. Off-chain, unknowable from bytecode.

See [`UNRESOLVED.md`](UNRESOLVED.md) for the full list with the specific open question on each.
