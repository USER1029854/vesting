# Source tree — every contract the graph reaches

Read order for an auditor:

1. **`target/Vesting.flat.sol`** — the target. Deployed & verified flattened source
   (`0x1453…72F2`, solc 0.8.17, optimizer on). Self-contained; compiles alone. The custom logic
   is the last ~160 lines (`contract Vesting`); everything above it is inlined OpenZeppelin.
2. **`token/PatienceToken.sol`** — the ERC-20 the target holds and calls (`0x6D96…5624`). The only
   external contract in the target's value path. Fixed supply, 1% fee-on-transfer, admin frozen.
3. **`factory/`** — the `VestingFactory` that deployed the target (`0xd1EBaa10…`). Provenance and
   shared template; **no power over the target** — see `factory/AUDIT-NOTE.md`. Its
   `src/Vesting.sol` is the canonical (unflattened) twin of `target/Vesting.flat.sol`.
4. **`siblings/README.md`** — pointer to the arcx sibling and the 662-deployment set (excluded
   from the graph, kept as pattern evidence).

What is **not** here, and why (all covered in `../UNRESOLVED.md`):
- No proxies to resolve — target, token, and factory are all non-proxy, non-`delegatecall`.
- No recovered/decompiled bytecode — every contract in the target's value path is verified source.
- The one unverified contract found (`priceEstimator`) is in the factory's deploy-fee path, not
  the target's value path.

Everything here reflects on-chain reality as of 2026-08-16; see `../provenance.md`.
