# Part Seven: Extending Uplink

The earlier parts describe a closed loop: a message sealed on one device, carried by relays that can't read it, and opened on another. This part is about the places where Uplink reaches outside that loop, or lets something else reach in.

There are four of them. **Plugins** add tabs, buttons and behaviour to the app, and the first chapter shows how one written by a stranger is held to a short list of things it may do. **Bridges** bring other chat networks into the same list of conversations, through small helper programs that run beside the app. **The browser extension** carries sign-ins to some of those networks from a browser to every device on an account. And **AI**: a small model that runs on the device for summaries and replies, and a Claude chat in which a phone hands work to a computer, which asks the Anthropic API.

Each of these trades a little of the loop's simplicity for reach. The chapters say plainly what each one sees, where its keys live, what leaves the device, and what has not yet been tried for real.
