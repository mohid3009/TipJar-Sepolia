# TipJar (Sepolia)

A tiny smart contract that **accepts ETH tips** and lets **only the owner withdraw them**.
I built it to learn the Ethereum developer loop:

**write → compile → test → deploy locally → deploy to a testnet → talk to it from a web page**

Everything here runs on **Sepolia**, a public *test* network. The ETH is free and worthless, so mistakes cost nothing.

---

## 1. What the contract does

[`src/TipJar.sol`](src/TipJar.sol) is about 20 lines:

| Piece | What it does |
|---|---|
| `owner` | The address that deployed the contract. Set once, can never change (`immutable`). |
| `receive()` | Runs whenever someone sends plain ETH to the contract. Rejects 0-value tips and logs a `Tipped` event. |
| `withdraw()` | Sends the whole balance to the owner. Reverts if anyone else calls it. |

Two ideas worth knowing:

- **Events** (`Tipped`) are a cheap way to write a log that apps can read later, instead of storing data on-chain.
- **`.call{value: ...}`** is the modern way to send ETH. The result is checked, so a failed send reverts instead of silently losing money.

Known limits (on purpose, it's a learning project): the owner can't be changed, and there's no rescue if the owner's key is lost.

---

## 2. Project layout

```
src/TipJar.sol        the contract
test/TipJar.t.sol     the tests (11 of them)
frontend/index.html   a one-file web page to tip and withdraw
lib/forge-std         Foundry's test helpers (a git submodule)
foundry.toml          Foundry config
```

`out/` and `cache/` are build output. They're git-ignored and recreated by `forge build`.

---

## 3. Setup

You need **Foundry** (the toolkit: `forge` builds and tests, `cast` talks to chains, `anvil` runs a fake local chain).

On Windows, the easiest route is **WSL2 (Ubuntu)**:

```bash
curl -L https://foundry.paradigm.xyz | bash
echo 'export PATH="$PATH:$HOME/.foundry/bin"' >> ~/.bashrc
source ~/.bashrc
foundryup
forge --version
```

Then get the code, including the submodule:

```bash
git clone --recurse-submodules https://github.com/mohid3009/TipJar-Sepolia.git
cd TipJar-Sepolia
```

---

## 4. Compile and test

```bash
forge build        # compile; look for "Compiler run successful"
forge test -vvv    # run all tests
forge coverage     # which lines do the tests actually touch?
```

The tests check, among other things: tips are accepted and logged, zero tips revert, only the owner can withdraw, withdrawing from an empty jar is harmless, and `withdraw` reverts safely if the owner can't receive ETH. Two are **fuzz tests**: Foundry runs them with hundreds of random amounts.

### Do the mutation check (the best habit in this repo)

A test suite is only useful if it fails when the code is wrong. Break the contract on purpose, run `forge test`, then undo it:

| Break this | This test should fail |
|---|---|
| Delete the `require(msg.sender == owner...)` line | `test_NonOwnerWithdrawReverts` |
| Change `msg.value > 0` to `msg.value >= 0` | `test_ZeroTipReverts` |
| Delete the `emit Tipped(...)` line | `test_TipIncreasesBalanceAndEmits` |
| Delete `require(ok, ...)` | `test_WithdrawRevertsIfOwnerRejectsEth` |

If nothing fails, the tests are too weak.

---

## 5. Deploy locally with Anvil

Terminal 1, a fake chain on your machine:

```bash
anvil
```

It prints 10 funded test accounts and their keys. **Those keys are public and only for local use.**

Terminal 2:

```bash
export RPC=http://127.0.0.1:8545
export OWNER_KEY=<private key of Anvil account 0, printed by anvil>

forge create src/TipJar.sol:TipJar --rpc-url $RPC --private-key $OWNER_KEY --broadcast
export ADDR=<the "Deployed to" address>

cast call $ADDR "owner()(address)" --rpc-url $RPC                # read, free
cast send $ADDR --value 0.5ether --rpc-url $RPC --private-key <Anvil account 1 key>   # tip
cast balance $ADDR --rpc-url $RPC --ether                        # 0.5
cast send $ADDR "withdraw()" --rpc-url $RPC --private-key $OWNER_KEY                  # owner withdraws
```

Handy to remember: `cast call` only **reads** (free), while `cast send` **writes** a transaction (costs gas).

---

## 6. Deploy to Sepolia

1. **Make a throwaway wallet** that has never held real money: `cast wallet new`.
2. **Get test ETH** from a Sepolia faucet, sent to that address.
3. **Get an RPC URL** (a doorway to the network) from Infura or Alchemy, or use a public one such as `https://ethereum-sepolia-rpc.publicnode.com`. Check it with `cast chain-id --rpc-url $RPC`, which must print `11155111`.
4. **Put the key in an encrypted keystore** so it never sits in a file or your shell history:
   ```bash
   cast wallet import deployer --interactive
   ```
5. **Deploy:**
   ```bash
   export RPC=<your sepolia rpc url>
   forge create src/TipJar.sol:TipJar --rpc-url $RPC --account deployer --broadcast
   export ADDR=<the "Deployed to" address>
   ```
6. **Use it:**
   ```bash
   cast send $ADDR --value 0.001ether --rpc-url $RPC --account deployer
   cast send $ADDR "withdraw()" --rpc-url $RPC --account deployer
   ```
7. Look up your contract address on <https://sepolia.etherscan.io> to see every transaction and the `Tipped` event.

Optional, to publish the source on Etherscan: `forge verify-contract $ADDR src/TipJar.sol:TipJar --chain sepolia --etherscan-api-key <KEY> --watch`.

---

## 7. The web page

[`frontend/index.html`](frontend/index.html) is a single file using the [viem](https://viem.sh) library. It needs a browser wallet such as MetaMask set to **Sepolia**.

```bash
cd frontend
python3 -m http.server 8000
```

Open <http://localhost:8000>, paste your contract address, click **Load**, then **Connect wallet** and **Send tip**. The **Withdraw** button only enables for the owner.

Things to notice when reading the code:

- A **read-only client** (public RPC) and a **wallet client** (signs through MetaMask) are separate. Reads need no wallet.
- Sending a transaction has stages: you confirm in the wallet, it gets a hash, then it's mined and you get a receipt.
- Disabling Withdraw for non-owners is only a UI nicety. The contract's `require` is the real protection, because anyone can bypass a web page.
- The tips list only scans the last ~9000 blocks, since public RPCs limit log ranges.

---

## 8. Safety rules I'm following

- Only use a **throwaway wallet** for testing. Never put a key that holds real funds in a test project.
- **Never commit private keys, passwords or API keys.** `.env` files are git-ignored, and the deploy flow uses an encrypted keystore instead.
- An RPC URL with an API key in it is a secret. Don't paste it into shared places.
- Test networks are public. Anyone can see your transactions.

---

## 9. Words I learned

| Word | Meaning |
|---|---|
| **Wei / ETH** | 1 ETH = 10^18 wei. Contracts count in wei. |
| **Gas** | The fee for running a transaction. |
| **RPC** | The URL your tools use to talk to a blockchain node. |
| **Testnet** | A practice network (Sepolia) with free, worthless ETH. |
| **Revert** | The transaction fails and every change is undone. |
| **Fuzzing** | Running a test with many random inputs to find edge cases. |
| **Keystore** | An encrypted file holding a private key, unlocked with a password. |

## Where to go next

Add a per-tipper total (`mapping(address => uint256)`) and an ownership transfer, writing the failing test first each time; write a `forge script` deploy; run the tests against forked Sepolia state; try to break the contract on purpose.

Built following the [Foundry Book](https://book.getfoundry.sh/).
