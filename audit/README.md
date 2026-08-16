# Security audit — PATIENCE Vesting system (Base)

Adversarial review of the three in-scope contracts — **Vesting** (`0x1453…72F2`),
**PatienceToken** (`0x6D96…5624`), **VestingFactory** (`0xd1EBaa10…`) — for ways an
**unprivileged** attacker can take value or seize control they weren't entitled to. Derived from
how this system actually moves money and grants power, not from a bug checklist.

Two coverage artifacts back this verdict and are the point of the audit:
- **[`entry-points.md`](entry-points.md)** — every externally-reachable function, its guard, and why it isn't abusable.
- **[`state-dependency-map.md`](state-dependency-map.md)** — what each function writes, who reads it, and every composition worked.

---

## Verdict

**No qualifying vulnerability found** — no unprivileged path to economic extraction, and no
open door to funds or control (missing/defeatable guard, self-grantable privilege, forgeable
signature, or secret in code). Both passes — full entry-point surface and function compositions —
were exhausted before concluding.

The system's dominant risk is **owner centralization** (the owner can take everything via
`emergencyWithdraw`/`stopVesting`). That is a **privileged party using its own legitimate
powers**, which the task explicitly places out of scope. It is real and it is the whole security
story for depositors — but it is not an attacker defeating a guard, so it is not a finding here.
It is recorded as O-1 below and detailed in `../MAP.md` / `../UNRESOLVED.md` so the verdict is not
mistaken for "safe to deposit behind an unknown owner."

---

## System model (on its own terms)

**What backs value.** The vault is a flat custodian: it holds 533,611 PATIENCE and owes them to
whoever a fixed **merkle root** says, on a linear schedule. One unit out = one unit of the
committed allocation. There is no share math, no debt, no rewards accumulator, no LP — nothing to
inflate.

**Where value enters/leaves.**
- *In:* once, at deploy, the factory pulled `totalAmount` from the deployer into the vault (minus
  the token's 1% transfer fee).
- *Out:* three doors only — `claim` (to a committed beneficiary, schedule-capped),
  `stopVesting` (owner, revocable leaves), `emergencyWithdraw` (owner, 100%, while armed).

**Who may do what, and how it's proven.**
- *Beneficiary* → `claim`, authorized by a **merkle proof** over the committed leaf. The proof is
  the entire authorization; funds go to the leaf's `account`, never the caller.
- *Owner* (`0xbcAD0a…`, a single EOA) → the two owner doors, authorized by `msg.sender == owner`.
- *Token admin* → frozen (`0x0000…0001`); no live party. *Factory owner/admin* → factory config
  only; **no power over the vault.**

**Invariants an honest depositor relies on (the audit's targets):**
1. No one can move the vault's tokens except through the three doors. — *holds* (no allowance ever
   granted; token has no reachable mint/admin; D-10).
2. `claim` pays only the committed `account`, only up to the committed schedule. — *holds* (leaf
   binds `account`+params; `claimAmount ≤ getClaimable`; `claimed[index]` caps totals; D-1/D-2).
3. No unprivileged actor can become `owner` or satisfy an owner-gated guard. — *holds* (V4 uses
   `msg.sender`; no self-grant anywhere).
4. Token supply is fixed; balances move only by the holder's own transfer. — *holds* (T1–T4, T8).

Every attack attempt (D-1…D-12 in the map) targets one of these and fails.

---

## Considered and explicitly NOT findings (with the kill reason)

| ID | Observation | Why it is not a reportable finding |
|---|---|---|
| **O-1** | **Owner can drain 100%** via `emergencyWithdraw` (armed now: flag=true, 0 claims) or `stopVesting`. | Privileged party using **legitimate powers** — excluded by the task. Not a defeated guard: the guard (`onlyOwner`) works and correctly keeps *attackers* out. This is centralization risk, not a vulnerability. |
| **O-2** | `claim` is callable by **anyone for anyone** (the `msg.sender!=account` check is commented out), and a first claim disarms `emergencyWithdraw`. | Not value/control for the caller: tokens go to the rightful `account`; disarming only *removes* an owner power (griefs the owner) and requires possessing a valid off-chain leaf. Nets an attacker nothing. |
| **O-3** | The token's **1% fee-on-transfer** means each `claim`/withdrawal loses 1% to `FeeAddress`; if allocations sum to the full deposit, late claimants can find the vault short. | A liveness/fairness consequence of the fee design, not an attacker extracting others' value. No one can take *more* than allocated; the beneficiary bears their own 1%. |
| **O-4** | **`tx.origin`-based `onlyOwner`** in PatienceToken (phishing-prone pattern). | Owner is the `0x0000…0001` precompile — no tx can ever have `tx.origin==0x..01`, so the function is dead and un-phishable. Latent design smell on a frozen, privileged path. |
| **O-5** | Factory **retains ETH** if `createVesting` is called with `msg.value>0` while the computed fee is 0 (no refund on the `feeInEth==0` branch). | Only the caller's own ETH, stuck and unrecoverable, benefiting no one; factory-scope, not the target. Not extraction. |
| **O-6** | `getFeeInETH` sizes the deploy fee from **flash-manipulable Uniswap reserves**. | Affects only the operator's deploy-fee revenue (bounded, unprofitable to game), never user funds or the target vault (D-6). |

None of these clears the bar for an economic finding (no disproportionate, stake-independent
gain) or an unauthorized-access finding (no guard is missing or defeatable by an attacker).

---

## Assumptions & what would change the verdict

- **OZ libraries are canonical.** Verified byte-identical to upstream v4.9.x (`../integrity/`).
  If a library had been doctored, D-1/D-2/D-5 could change — they were re-checked against real
  upstream, so this holds.
- **`token` is the verified PatienceToken and is immutable.** Confirmed (constructor immutable;
  `token()` read live). The no-reentrancy / no-hostile-callback argument (D-5) depends on this; it
  would not transfer to a different token, but the vault cannot be pointed at one.
- **PatienceToken admin stays `0x0000…0001`.** If ownership were somehow live again, `updateFee`
  could set the fee to 100% / freeze transfers — but that is a **privileged** power (O-1 class),
  and reaching that state is itself impossible from an unprivileged position. Verdict unchanged
  for the attacker model.
- **Off-chain merkle tree.** Its leaves are unknown (`../UNRESOLVED.md` A1). The verdict does **not**
  depend on them: `claim` is safe for *any* tree because `account`/params are bound by the proof.
  Knowing the tree would let legitimate beneficiaries claim; it grants an attacker nothing new.
- **`priceEstimator` (`0xF5Cf29…`) is unverified.** It only sizes the factory's deploy fee (D-6);
  worst case it mis-prices deployments (operator/deployer concern), never the target vault. If it
  could somehow reenter or call back into a *deployed vault*, that would matter — but no vault
  exposes anything to it, and the target doesn't reference the factory at all.

If any of the first three assumptions were false, the specific compositions noted above would
need re-examination; none of the others affect the unprivileged-attacker verdict.
