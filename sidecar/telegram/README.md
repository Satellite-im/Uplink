# Telegram

Uplink's Telegram plugin has no helper program: it opens TDLib, Telegram's own client library, in the app itself
(Uplink's `lib/inbox/td_json_io.dart`). What is here is how that library is made.

`build-tdlib.sh` builds `libtdjson` from github.com/tdlib/td at the commit it pins (`TD_COMMIT`), with OpenSSL linked
in from its own source, for an Apple silicon Mac and for Android. Nothing prebuilt is taken from anywhere else.

A computer fetches the library when Telegram is first switched on (Uplink's `tool/release-helpers.mjs` publishes it,
with `LICENSE` and `SOURCE_URL` beside it); the phone's is inside its APK.
