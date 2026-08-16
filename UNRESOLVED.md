# UNRESOLVED — what is *not* fully pinned down

This is the deliberate, prominent list of everything that bears on the target's security but
could not be fully resolved into readable, verifiable on-chain fact. Each item states **what it
is, what it controls, what goes wrong if it's wrong/compromised, and the evidence that bounds
it.** Nothing in the target's on-chain **value path** is unverified — every contract the target
reaches is verified source (see `contracts/`). The open items are the off-chain components, the
human key custody, and one unverified contract that sits in the *factory's* fee path (not the
target's value path).

---

## A. Off-chain components in the trust path

### A1. The merkle allocation tree  — **HIGH relevance, unrecoverable from chain**
- **What it is.** `Vesting.merkleRoot = 0xa9edb0fdf13e54d5c7154039822f4d29766953ee3701083e990a1f4bf785a2e6`
  (read live) commits to a table of leaves `keccak256(index, account, amount, revocable, start,
  end, cadence, percentageOnStart)`. Only the 32-byte root is on-chain. **The leaf table is
  off-chain** and was not published anywhere reachable.
- **What it controls.** Who may `claim`, how much, on what schedule — and which leaves are
  `revocable`, which is exactly what the owner's `stopVesting` drain keys off. It also controls
  whether *anyone but the owner* can ever disarm `emergencyWithdraw` (only a first successful
  claim flips the flag).
- **What goes wrong if wrong/withheld.** If the tree is lost or never distributed, beneficiaries
  cannot claim and the funds are reachable **only** by the owner (the armed emergency path) — the
  exact state observed. If the tree is a **single revocable leaf for the whole deposit** (as the
  arcx sibling's provably was, `evidence/arcx-drain.md`), the owner can also `stopVesting` the
  entire balance with an **empty proof**.
- **Evidence that bounds it.** 0 `Claim` events in 396 days (`evidence/target-events.md`);
  emergency flag still `true` (slot 2 = `0x…01`). The single-leaf shape is **confirmed for arcx**
  and **only inferred** for this target — it cannot be confirmed without the off-chain leaf, and
  brute-forcing the leaf (unknown account/amount/dates) is not feasible.
- **Open question:** *Does `merkleRoot` equal a single revocable full-deposit leaf (⇒ empty-proof
  `stopVesting` drain), or a real multi-beneficiary tree? Where is the allocation table, and why
  was it never distributed in 396 days?*

### A2. Private-key custody of the authorities — **HIGH relevance, off-chain by nature**
- **What it is.** The security of the whole position reduces to who physically holds:
  - `0xbcAD0a417b299f611f386e9ab38A049E06494C0c` — Vesting owner (both drain paths). **EOA, no
    multisig/timelock** (code=`0x`, read).
  - `0x7daD356c8f…DDDA0` — PatienceToken deployer/original admin (still holds 839,322 PATIENCE).
  - `0xBb0E97108d…8E75` — current PATIENCE `FeeAddress` (skims 1% of every transfer).
- **What goes wrong.** Compromise of `0xbcAD0a…` = immediate, single-tx loss of 533,611 PATIENCE.
- **Evidence that bounds it.** On-chain we can only confirm these are EOAs and their balances/roles
  (`live-state/`). Custody, key-sharing, and whether any are the same human are **not knowable from
  chain.**
- **Open question:** *Are the Vesting owner and the token deployer the same party? Is either key in
  cold storage / shared? Unanswerable on-chain — flagged for the human side of the review.*

---

## B. Unverified contract (factory-scope — NOT in the target value path)

### B1. `priceEstimator` `0xF5Cf29567350EBaD9854eA22f3281d508Ef1B96C` — **LOW relevance to target**
- **What it is.** A 2,092-byte **unverified** contract set as the factory's `priceEstimator`
  (read live). Referenced only inside `VestingFactory.getFeeInETH`, which computes the **ETH
  deploy fee** at `createVesting` time.
- **What it controls.** Only how much ETH a *future* vault deployer pays the factory. It is called
  `view` during deploy-fee calc; it never touches an already-deployed vault's tokens, and the
  target does not reference it.
- **Why it's not resolved here.** It is outside the target's value path by construction (the target
  has no edge to the factory, let alone to its price oracle). Recovering its bytecode would bound
  *the factory's* fee behavior, not the target's security.
- **Evidence that bounds it.** `Vesting` stores only `token`/`merkleRoot`/`owner` (code); there is
  no path from the target to `priceEstimator`. Deploy already happened (2025-07-16); this oracle
  cannot retroactively affect the existing vault.
- **Open question (factory-scope only):** *What does `priceEstimator` return and who controls it?*
  Left unrecovered deliberately as out-of-scope for the target; noted so the boundary is explicit.

---

## C. Deliberately bounded, not chased (with the reason)

These are **named** so the map is honest about where it stops, and each is genuinely one hop
outside the target's value path:

- **Factory's Uniswap `uniV2Router` / `uniV2Pair`** (`0x6BDED4…`, `0xEDc8F8…`) — verified
  UniswapV2 contracts used only for deploy-fee pricing. Identified, not deep-resolved: no edge to
  the target's held tokens.
- **Factory `companyWallet` / `owner` (Gnosis Safe) / admin** — control factory fees and roles,
  never a deployed vault. Named in `MAP.md` §1.
- **PATIENCE market/liquidity venues.** The token's FDV/price implies DEX pools exist, but the
  vault **holds PATIENCE directly** and sits in no pool; no pool has authority over the vault or
  its tokens. Price context, not attack surface — not chased.
- **PatienceToken `FeeAddress` history.** We recovered current (`0xBb0E97…`) and original
  (`0x7daD35…`) values and that the parameter is now frozen; the full sequence of past `updateFee`
  calls was not enumerated (immaterial — the value is frozen now).

---

## D. What is explicitly NOT unresolved (so the audit doesn't re-chase it)

- Target `Vesting` source — **verified**, present, and logic-identical to the factory template.
- PatienceToken source — **verified**, present; supply provably fixed; admin provably frozen.
- VestingFactory source — **verified**, present; provably retains no power over the target.
- OpenZeppelin building blocks in the target — **byte-identical to canonical upstream** (`integrity/`).
- "Who can drain the target" — resolved to the owner EOA (two paths) + limited merkle
  beneficiaries; empirically simulated (`live-state/simulations.md`).
