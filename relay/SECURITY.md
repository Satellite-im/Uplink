# Security

## Reporting a problem

Please report a security problem privately, not in a public issue: on this repository's page on GitHub, open the
**Security** tab and choose **Report a vulnerability** (GitHub's private vulnerability reporting). Only the
maintainers see what you write there, and it is where the fix and its credit are worked out with you.

Say what you found, where (file and line, or the request), and how to see it happen; a test or a few commands is
best. If it touches people's messages, accounts, Stardust or the VPN on a relay that is running, say so first.

Please don't test against relays you don't run. The relay is one program with no dependencies beyond Dart's own
library: `dart run bin/relay.dart` starts your own on 127.0.0.1, and the tests' fakes stand in for the chain.

## What is in scope

Everything in this repository: the hub and its links to other relays, files and shares, usernames and accounts,
Stardust and its bridge, usernames on the chain, the VPN's authority and node, and what is in `deploy/`.

## What has been looked at

The relay was audited on 2026-12-11; what was found is fixed in the commits whose messages name the audit, each held
by a test under `test/` (`audit_*`). `README.md` says, part by part, what a relay can see and what it cannot.
