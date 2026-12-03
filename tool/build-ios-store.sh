#!/bin/sh
# Builds the App Store's iPhone and iPad app: the same app, with --dart-define=GHOST_STORE=appstore, which leaves out
# what App Review would turn down (lib/store_build.dart; docs/app-store.md lists each thing and the guideline).
#
#   tool/build-ios-store.sh            the .ipa for App Store Connect, in build/ios/ipa (signed by Xcode's automatic
#                                      signing, team F6ZAL7ANAD); uploading it is a separate step, by Transporter or
#                                      `xcrun altool --upload-app`, and nothing here sends anything anywhere
#   tool/build-ios-store.sh sim        a debug build for the Simulator, against Uplink's own relay
#   tool/build-ios-store.sh sim-local  the same, against a relay on this Mac (dart run bin/relay.dart --port 8787, from
#                                      relay/), so trying it signs nobody up on the real one
#   tool/build-ios-store.sh device     a release build installed on the iPhone or iPad plugged into this Mac
#
# The Simulator's .app is build/ios/iphonesimulator/Runner.app.
set -e
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
want=${1:-ipa}
store=--dart-define=GHOST_STORE=appstore
case "$want" in
  ipa)
    # A release build only: the flag is a constant, so what it leaves out is not in the binary at all (2.3.1).
    flutter build ipa --release "$store" --export-method app-store
    echo "✓ build/ios/ipa: the App Store build. Upload it with Transporter, or xcrun altool --upload-app."
    ;;
  sim)
    flutter build ios --simulator --debug --no-codesign "$store"
    echo "✓ build/ios/iphonesimulator/Runner.app"
    ;;
  sim-local)
    flutter build ios --simulator --debug --no-codesign "$store" --dart-define=GHOST_HUB=ws://127.0.0.1:8787/hub
    echo "✓ build/ios/iphonesimulator/Runner.app, against the relay on this Mac (port 8787)"
    ;;
  device)
    # A release build put on the iPhone or iPad plugged into this Mac (signed for development by Xcode's automatic
    # signing), against Uplink's own relay. The device's id (xcrun devicectl list devices) picks one of several.
    flutter build ios --release "$store"
    dev=${2:-$(xcrun devicectl list devices 2>/dev/null | grep 'available (paired)' | grep -oE '[0-9A-F]{8}-[0-9A-F]{16}' | head -1)}
    [ -n "$dev" ] || { echo "x no iPhone or iPad is plugged in and paired"; exit 1; }
    xcrun devicectl device install app --device "$dev" build/ios/iphoneos/Runner.app
    xcrun devicectl device process launch --device "$dev" com.infamousvague.ghostmessaging || echo "  (installed; open it on the device, which may be locked)"
    echo "✓ on $dev"
    ;;
  *)
    echo "x tool/build-ios-store.sh [ipa|sim|sim-local|device [id]]"
    exit 1
    ;;
esac
