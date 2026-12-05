/// Where Tor stands (the Rust core's `ghost_tor_state`): off, starting (finding its way into the network: bootstrapping),
/// ready, or failed.
enum TorState { off, starting, ready, failed }
