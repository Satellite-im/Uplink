# Part Two: How security works

Uplink's promise is short: what you say is opened only on the devices of the people you said it to. This part is how that promise is kept, and where it stops.

It starts with the building blocks: the handful of standard algorithms the app uses, the keys an account holds, and how one message is sealed, authenticated and opened. Then it follows the keys through time: forward secrecy, which makes a key stolen tomorrow useless against what was recorded today, and post-quantum encryption, which does the same against a computer that does not exist yet. Groups, circles, files and calls each need something different, and get a chapter of their own. The last chapter is about the edges: keys kept on a device, the app lock, what to do when a device has been copied, hiding your address with Tor or a second relay, what every party in the system can still see, and a plain threat model with its known gaps.

Nothing here asks you to trust a server. Where something rests on trust, or isn't finished, the text says so.
