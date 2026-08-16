# Empirical simulations — who can actually call what (2026-08-16)

Method: `eth_call` against **current Base mainnet state**, varying the `from` address between an
**arbitrary unprivileged caller** (`0x00000000000000000000000000000000DeaDBeef`) and the relevant
**privileged** address. `eth_call` executes the function against live state and reverts exactly as
a real transaction would, **without changing state** — so this reads the true, current guards
rather than trusting the source alone. Custom-error selectors are decoded to names.

Reproduce with any Base RPC; the ethers probe scripts are in the audit working notes. Selectors:
`emergencyWithdraw()=0xdb2e21bc`, `stopVesting(...)=0xfa9f0a80`, `claim(...)=0xe0e716c4`.

## Target `Vesting` `0x1453…72F2`

| Call | `from` | Result | Meaning |
|---|---|---|---|
| `emergencyWithdraw()` | `0xDeaD…Beef` (arbitrary) | **REVERT → `OnlyOwner()`** | non-owner cannot drain |
| `emergencyWithdraw()` | `0xbcAD0a…4C0c` (owner) | **SUCCESS (no revert)** | **the 533,611 PATIENCE drain executes against current state, right now** |
| `transferOwnership(0xDeaD…)` | `0xDeaD…Beef` | **REVERT → `OnlyOwner()`** | only owner can hand off control |
| `claim(index=0, …, proof=[0x00…])` | `0xDeaD…Beef` | **REVERT → `InvalidProof()`** | `claim` is gated by a valid merkle proof; a bogus proof cannot mint a claim or disarm the flag |

> The `emergencyWithdraw()`-from-owner **SUCCESS** is the single most important empirical fact in
> this bundle: it confirms the armed drain is not hypothetical — the only thing between the balance
> and the owner's wallet is one signature from `0xbcAD0a…`.

## PatienceToken `0x6D96…5624` — confirming the admin is frozen

| Call | `from` | Result | Meaning |
|---|---|---|---|
| `updateFee(100, 0, 0xDeaD…)` | `0xDeaD…Beef` | **REVERT → `Error("Ownable: caller is not the owner")`** | random cannot change fee |
| `updateFee(100, 0, 0xDeaD…)` | `0x7daD35…DDDA0` (original owner) | **REVERT → `Error("Ownable: caller is not the owner")`** | **even the original deployer can no longer raise/seize the fee** |
| `transferOwnership(0xDeaD…)` | `0x7daD35…DDDA0` | **REVERT → `Ownable: caller is not the owner`** | ownership is frozen at `0x..01` |
| `recoverERC20(token, 1)` | `0x7daD35…DDDA0` | **REVERT → `Ownable: caller is not the owner`** | no one can sweep tokens sent to the token contract |

These four reverts are the live proof behind the "fee-freeze/seize authority is dead" statement in
`MAP.md` §4 and `UNRESOLVED.md` §D: because `owner()==0x0000…0001` and the modified `Ownable`
checks `tx.origin == owner()`, **no transaction can ever satisfy the guard.**
