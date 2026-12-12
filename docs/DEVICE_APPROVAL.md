# Device approval: a password alone no longer joins an account

Design note, 2026-12-11. Answers finding M2 of the browser extension's audit
(`uplink-keys-extension/2026-12-11/AUDIT.md` in UplinkMessenger/audits) and Matt's decision the same day:
"Device approval". Built on local branches `device-approval` (app, relay, extension); nothing deployed.

## The problem

Signing in by username and password is two messages to the relay that keeps the account: `acct-find` (the
password blob's Argon2id settings and salt) and `acct-get` (a proof of the password, answered with the
password-sealed backup). The backup holds the twelve recovery words (the wallet), the identity key, and
through them the key for every synced chat-network sign-in. Where the account has a verified number a texted
code is asked for first. Where it has none, the password is the only thing between anyone and the account:
guessed online (ten tries an hour per account), guessed offline from a copy of the relay's storage, or simply
known.

## What changes

With approval on (`GHOST_ACCT_APPROVAL=1` on the relay that keeps the accounts), `acct-get` hands the backup
over only when one of these is true for the asking identity:

1. **A texted code** for the account's verified number was checked, as today. Nothing about this path changes,
   message for message, so an app from before this signs in to an account with a number exactly as before.
2. **A device already signed in approved this asking identity**, within the last ten minutes.

The recovery words (`acct-seed`, signed by the account key) are untouched: they are the stronger secret and
need no approval.

### The messages

All are `dir` messages on the hub, kept on the rooms' relay with the rest of the accounts.

| Message | From | What |
| --- | --- | --- |
| `acct-find` answer gains `approve: true` | relay | this relay asks for approval; a new app offers "approve on another device" beside the texted code |
| `acct-get` gains `wait: true`, `ask: {n, p}` | asking device | "I can wait for an approval", and its name and platform for the prompt |
| `acct-get` answer `{wait: true, req, online}` | relay | the backup is held until a device approves; `req` names the request; `online` is how many of the account's connections were told just now |
| `acct-ask {a, req, by, n, p, at}` | relay, to every connection under the account's identity | a sign-in is waiting: who (`by`, the asking identity; `n`, `p` as it described itself), when |
| `acct-get` answer `{wait: true, req, until}` | relay | nobody is listed to approve: the password is let in from `until`; the `acct-ask` told of it carries `until` too |
| `acct-ask {a, req, done}` | relay, same | that request is over (`approved`, `refused`, `gone`): take the prompt down |
| `acct-answer {a, req, by, ok, at, sig}` | an account's device | Approve or Refuse, signed (below) |
| `acct-go {req, ok}` | relay, to the asking connection | approved (ask again and the backup comes) or refused |

A device that connects while a request is waiting is told of it as it connects, so "open Uplink on your other
device" works.

### Order of checks, and why

The password's proof is checked **before** any device is told. Otherwise anyone who knows a username could make
prompts appear on its owner's devices at will, and people approve prompts they are tired of. So a prompt on
your device means: someone, just now, typed your right password.

- **Account without a number.** Wrong password: "That password isn't right", as today. Right password, not
  approved: the request waits, the devices are told, the asker hears `wait`. This path was already an online
  password check (ten an hour per account); it still is, but a right guess now gets nothing but a prompt on
  the owner's devices.
- **Account with a number, asker sends a code.** Today's path.
- **Account with a number, asker sends `wait: true` and no code** (new apps: "Approve on another device
  instead"). Today nobody without the phone can test a password against such an account at all, and that is
  kept: the answer is `wait` whether the password is right or wrong, and devices are told only when it is
  right. The cost is that a mistyped password waits for a prompt that never comes; the sign-in screen says so
  ("If nothing shows up there, check your password").
- **An app from before this, account without a number.** It sends no `wait`. With the right password the
  request is made and the devices told all the same, and the old app is answered with words it shows as they
  are: "Approve this sign-in on a device already signed in to your account, then tap Sign in here again. Or
  sign in with your recovery words." After the approval its next try is handed the backup. So an old app (and
  an unchanged extension) can still sign in; it just cannot wait by itself.

### How an approval is bound to the asking identity

The approving device signs, with the account's identity key (P-256, the key every device of the account
connects to the hub with, and whose public half the account record keeps):

    ghost-account approve v1|<address>|<req>|<by>|<yes or no>|<at>

`by` is the hub's name for the asking connection (the hash of the key that connection proved in its hello),
`req` is sixteen random bytes the relay made for this one request, `at` is the time (ten minutes either way).
The relay takes an answer only from a connection under the account's identity, checks the signature against
the account's key, and checks that `req` is a waiting request whose asker is `by`. The approval then opens the
backup for that `by` only, once, for ten minutes.

So an approval seen on the way (a relay the device is connected through passes `dir` messages to the rooms'
relay in the clear) cannot be said again for another asker: `by` is signed. It cannot be said again for the
same asker later: `req` is made fresh for each request and dies with it.

Both screens show a six-digit **check code** made from `req` and `by` (the first digits of
SHA-256 of `ghost-account ask v1|req|by`). If someone who knows the password times their request to the
owner's own, two prompts appear; the code tells which is the one on the screen in front of them.

### Nobody to approve

- **Devices listed, none connected now**: the request waits ten minutes; the asker is told none is connected
  and to open Uplink on one. Whichever connects in that time is shown the prompt.
- **No device listed on the account** (signed out everywhere), and no number: the password signs in after
  **three days** (Matt, 2026-12-11: "Allow after a wait"). The asker is told when; the recovery words sign in at
  once. Any connection under the account's identity is told of the wait, at the start and each time it connects,
  and can refuse it (or let it in at once). The wait is for the identity that asked, starts only after a right
  password, is kept in `accounts.json` with the account (a restart loses none), and the password must be right
  again at the end. Not taken up within a week of its end, it lapses. At most three wait on an account at once.
- **A verified number and no device listed**: the texted code, as before. The wait is never a way round a number.
- **Refused**: the asker hears so, and that identity is not shown to the devices again for an hour. On an account
  with a number the asker hears nothing, as if nobody had answered: a refusal would say its password was right.

### Limits

At most three requests wait on an account at once; each lasts ten minutes. Requests are made only after a right
password, and only within the limits `acct-get` has had since the relay's audit (2026-12-11): six an hour a
connection, ten wrong an hour from one place with a wait that grows, 200 a day an account. Waiting requests are kept
in memory only: a restart drops them and the asker asks again (the three-day waits are kept on disk).

On an account with a number, an asker that waits without a code must learn nothing of its password. So there a right
one is not taken back off the count of guesses until a device has approved (the wait that grows would show it), one
asker is given one request's name for ten minutes whatever it tries, and one more than may wait at once is answered as
a wrong one is. A refusal is not said to it either. Only an approval tells it, by letting it in.

## What this stops, and what it does not

**Stops**: someone who knows or guesses the password joining the account through the relay. They get a prompt
on the owner's devices, with their own device's description and the time, and nothing else. The owner learns
their password is known.

**Does not stop**:

- **Offline guessing against a stolen copy of the relay's storage.** `accounts.json` holds the
  password-sealed backup and the hash of the password's proof. Whoever has the file tries passwords on their
  own machine at Argon2id's price per guess and never talks to the relay, so nothing here is in their way.
  Only two things would be: a PAKE (OPAQUE), so the relay keeps nothing a guess can be tested against without
  it, or keeping the words out of the password's backup (the password then opens a profile and a request to
  join; the keys come from an approving device, sealed to the new device's key, or from the words).
- **The relay itself.** The relay enforces the approval. A relay that is dishonest or broken into has the
  sealed backup already and needs no approval; it is in the position of the stolen copy above.
- **A person who approves.** The prompt says what approving gives away, and the check code helps pick the
  right request, but a person who taps Approve on a request that is not theirs has let it in.
- **The password of an account with no number and no device left**: whoever knows it is let in after three days
  if no device comes back to refuse. That is the price of not locking out someone who has only the password.
- **An account with a number whose attacker also controls the number** (SIM swap): the code path is as it was.
- **Accounts while approval is off**, and accounts on a relay of someone's own that has not turned it on.

## Rollout

1. Release the app (and the extension) with the prompt and the waiting screen. Against a relay with approval
   off they behave as today.
2. Deploy the relay with the switch still off. Nothing changes.
3. Turn `GHOST_ACCT_APPROVAL=1` on at uplink-main (the rooms' relay answers every `acct-` message for the
   twenty). From then on an account without a number needs an approval from a device on the new app; an
   account whose devices are all on older apps has nobody able to show the prompt until one updates (the
   words still work).

## Where the code is

- Relay: branch `device-approval` of uplink-relay (on b8b5bb6; relay main has moved since and it needs rebasing):
  `lib/accounts.dart`, `lib/hub.dart`, `test/approval_test.dart`, `test/one_network_test.dart`.
- App: branch `device-approval`: `lib/account/account.dart` (signInWithPassword, asks, answerAsk, answered),
  `lib/ui/account_screens.dart` (the wait on the sign-in screen), `lib/ui/sign_in_asks.dart` (the sheet),
  `test/account_approval_test.dart`, `test/sign_in_asks_test.dart`. Its tests run against the relay's branch: the
  `relay` submodule's pointer is not moved by this branch, since the relay's commit is not pushed.
- Extension: branch `device-approval` of uplink-keys-extension: it waits and shows the code; every password
  sign-in is under one identity for the browser session, since the approval is for the identity that asked.

## Left for Matt

1. **The length of the wait** with no device left: three days is this session's pick (`Accounts.laterFor`).
2. **When to turn it on** relative to how many people have updated (step 3 above).
3. **Rough place**: the relay has no way to name a place for an address (no geo data, and a guest from another
   relay is known only by its link). The prompt shows the device's own description and the time. Naming the
   relay the asker came through ("through Seattle") is possible later.
4. **The extension as an approver**: it holds the identity key, so it could show the prompt too. Not built; it
   only waits.
5. **The stronger fix** (PAKE, or words out of the password's backup), which is what offline guessing needs.
