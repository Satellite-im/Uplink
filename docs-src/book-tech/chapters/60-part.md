# Part Six: On Monad

Uplink's messages never touch a blockchain. They are sealed on one device, carried by relays, and opened on another, as the earlier parts describe. But a few things are better kept somewhere nobody, Uplink included, can quietly rewrite: who holds a username, how much Stardust someone has, and who has paid to read a circle. For those, Uplink uses Monad, a fast chain that runs the same contract language as Ethereum.

This part covers that layer. The first chapter explains why there is a chain at all and why it is Monad, how the app reads it without trusting what it is told, and the wallet built into every account. The next three chapters cover the three contracts in turn: usernames as public records, Stardust as a token, and paid circles.

> **Not yet.** Everything in this part runs on Monad's **testnet**. The tokens there are worth nothing. Nothing goes to Monad's main network until the contracts have been audited by an outside firm.
