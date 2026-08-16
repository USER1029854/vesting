# Evidence — the target has done nothing in 396 days

The single behavioral fact that keeps the `emergencyWithdraw` drain armed is that **no `claim`
has ever succeeded**. Corroborated three ways:

1. **`Claim` event count = 0.** Blockscout `getLogs` on the target filtered by
   `topic0 = keccak256("Claim(address,uint256)") =`
   `0x47cee97cb7acd717b3c0aa1435d004cd5b3c8c57d70dbceb4e4458bbd60e39d4` → `"No logs found"`.
2. **`VestingRevoked` event count = 0.** Same query, `topic0 =`
   `0x57c76f5e278bfbd4eeb5207d287aa5a1a9e1113c65f7eefa540e379a2774d13b` → `"No logs found"`.
3. **Total event count = 0.** Blockscout `/api/v2/addresses/<target>/logs` → `items: []`,
   `next_page: null`. The vault has emitted **no events at all** in its 396-day life — no claim,
   no revoke. Its only ever inbound interaction was the factory's funding transfer (a `Transfer`
   event on the **token**, not on the vault).

Consequences, tied back to the code:
- `_brokenMerkleRootEmergencyWithdrawPossible` (slot 2) only flips `false` inside `claim`. Zero
  claims ⇒ still `true` ⇒ `emergencyWithdraw` still callable. Live storage read = `0x…01` confirms.
- `claimed[*]` are all 0 and no index is revoked ⇒ a `stopVesting` on any revocable leaf would
  transfer the **full** leaf `amount`.

## Why this matters vs. the deposit age

The vault was funded on **2025-07-16** and has held ~533,611 PATIENCE untouched since. Source was
only uploaded to Blockscout on **2026-08-14** (which is why a discovery sweep saw it as "new"),
but the deposit and the armed drain path predate the verification by over a year.
