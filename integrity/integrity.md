# Integrity checks — are the shared building blocks genuine?

A diff-based audit is blind if the "standard" libraries were quietly altered. Each shared block
below was compared against **real upstream**, not against the copy shipped with the project.

## 1. OpenZeppelin libraries used by the target — vs canonical upstream

The deployed target (`contracts/target/Vesting.flat.sol`) inlines four OZ libraries. Canonical
copies were fetched from `github.com/OpenZeppelin/openzeppelin-contracts` (tag `v4.9.3`, files
last-updated `v4.9.x`) into [`oz_canonical/`](oz_canonical/) and compared two ways.

**(a) Factory's verified OZ files (`contracts/factory/lib/...`) vs canonical — byte-level:**

| File | Result |
|---|---|
| `utils/Address.sol` | **IDENTICAL** |
| `token/ERC20/IERC20.sol` | **IDENTICAL** |
| `token/ERC20/utils/SafeERC20.sol` | **IDENTICAL** |
| `utils/cryptography/MerkleProof.sol` | **IDENTICAL** |
| `utils/structs/BitMaps.sol` | **IDENTICAL** |
| `token/ERC20/extensions/IERC20Permit.sol` | differs — **comments only** (see below) |

**(b) Target's inlined libraries vs canonical — code-normalized** (strip comments + whitespace,
since the target is flattened):

| Library | Result |
|---|---|
| `MerkleProof` | **MATCH** (2973 == 2973 normalized chars) |
| `Address` | **MATCH** (2734 == 2734) |
| `SafeERC20` | **MATCH** (2355 == 2355) |
| `BitMaps` | **MATCH** (610 == 610) |

**Conclusion:** the four building blocks that actually run in the target — including
`MerkleProof.verifyCalldata` (the claim gate) and `SafeERC20.safeTransfer` (the value mover) —
are the **genuine OpenZeppelin code**. No doctored baseline. An auditor can trust the OZ portions
and focus on the ~160 lines of custom `Vesting` logic.

### The one delta: `IERC20Permit.sol` (benign, unused)
The factory bundle's `IERC20Permit` carries OZ's `v4.9.4` header and a ~1.5 KB **"Security
Considerations"** doc-comment about permit front-running; the canonical copy fetched was the
`v4.9.0` variant without that comment block. The **interface declarations are identical** — the
difference is documentation only. `IERC20Permit` is also **not on any code path the target
executes** (Vesting never calls `permit`/`safePermit`). Non-issue; recorded for completeness.

## 2. Target logic vs the factory's canonical template

`contracts/target/Vesting.flat.sol` (deployed, flattened) vs `contracts/factory/src/Vesting.sol`
(the template the factory compiles into `new Vesting(...)`): **logically identical** — same
state layout, same functions, same guards, including the commented-out anti-DDOS line
`//if (msg.sender != account) revert InvalidSender();`. This is expected (the factory deployed
the target via `new Vesting`), and it means the emergency-drain design is baked into the shared
source, not a one-off edit to this instance.

## 3. PatienceToken — NOT a standard library; deviations catalogued

`PatienceToken` is a custom meme-token template, **not** claiming OZ byte-equality, so this is a
catalogue of where it departs from a stock ERC-20 rather than a diff:

| Deviation | Where | Why it matters |
|---|---|---|
| `Ownable.onlyOwner` checks **`tx.origin`**, not `msg.sender` | `Ownable` (inlined) | non-standard auth; phishing-via-approval style concerns — but moot now (owner = `0x..01`) |
| **fee-on-transfer** in `_transfer` (`amount/(100/txFee)` to `FeeAddress`) | `ERC20._transfer` | 1% skim on every transfer incl. the vault's withdrawals |
| `decimals` typed **`uint256`** (not `uint8`) | `ERC20` | non-standard ABI for `decimals()`; integration foot-gun |
| junk public var `Optimization = 231200735684805095761208425180` | `PatienceToken` | inert; hallmark of copy-paste template |
| old-style `SafeMath` under `^0.8` | library | redundant (0.8 has checked math); harmless |
| `_mint` only in constructor; **no public mint** | `PatienceToken` ctor | supply provably fixed (the one *good* security property) |

None of these are hidden behind a proxy — the token is a flat, non-upgradeable contract, so what
is read here is what runs.
