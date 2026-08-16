# Why the factory is in this repo (and why it has no power over the target)

This is the **verified `VestingFactory` project** (`0xd1EBaa101867B3df136640C843d69a4646613fED`),
included for two reasons — **provenance** (it deployed the target) and **shared template** (its
`src/Vesting.sol` is the canonical, unflattened version of the target's logic). It is **not** in
the target's trust graph: the target stores no reference to it and never calls it.

## The key negative finding (read `src/VestingFactory.sol`)

```solidity
function createVesting(address token, bytes32 merkleRoot, uint256 totalAmount) external payable {
    ...
    Vesting vesting = new Vesting(token, merkleRoot, msg.sender);   // owner = the DEPLOYER
    IERC20(token).safeTransferFrom(msg.sender, address(vesting), totalAmount);
    emit VestingCreated(msg.sender, address(vesting), token, merkleRoot, totalAmount, fee);
}
```

- The child's `owner` is set to `msg.sender`, **not** the factory.
- The factory stores **no** reference to the child (only an event is emitted).
- There is no callback, no upgrade hook, no registry the factory can use to reach back in.

⇒ Once deployed, the target is fully independent of the factory. Nothing the factory owner or
admin can do (`setFeeParams`, `setFeelessToken`, `updateWhitelist`, role changes) affects an
existing vault. Those functions only change **future deploy fees**, priced via `uniV2Pair` /
`uniV2Router` / `priceEstimator` (all factory-scope; see `../../UNRESOLVED.md` §B/C).

## What it does tell the audit

- The `emergencyWithdraw` / `stopVesting` owner-drain design lives in the **shared template**
  (`src/Vesting.sol`), so it is present in **every** vault this factory has minted — **662** of
  them (`../../evidence/factory-deployments.csv`).
- The OZ libraries the factory (and therefore the target) compile against are byte-identical to
  canonical upstream — see `../../integrity/integrity.md`.

## Layout

```
src/VestingFactory.sol            the deployer
src/Vesting.sol                   canonical template == target logic (diff-clean)
src/interfaces/IPriceEstimator.sol, IUniswapV2Pair.sol, IUniswapV2Router01.sol, IUniswapV2Router02.sol
lib/openzeppelin-contracts/...    OZ deps exactly as verified (integrity-checked)
```
