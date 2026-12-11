# Part One: The shape of Uplink

Before sealing, relays or the chain, it helps to see the whole machine at once. Uplink is one app, written once and run on Android, iPhone, Mac, Windows, Linux and in a browser, with a handful of smaller programs around it: a network core in Rust, a voice library in C, bridges to other chat networks, a browser extension, and the relay that most traffic passes through.

This part is the map. The first chapter names the programs and shows how the app itself is layered, including the one idea that explains most platform differences: the screens never know who answers them. The second follows the network layer, the switchboard, its routes, and the envelopes and packets they carry. The third is about who is who: the account, the identity key, the device, and why "one identity" and "one device" are not the same thing. The last says what each device keeps, where, and what never leaves it, and what each platform can and cannot do.

Keep this part in mind as you read the rest. Each later part zooms into one box on this map.
