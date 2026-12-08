#!/bin/sh
# Builds wireguard-go as libwg-go.a for WireGuardKit (native/wireguardkit), which the built-in VPN's tunnel links
# (ios/UplinkVpn, macos/UplinkVpn): the "WireGuardGoBridge" target of each Xcode project, as wireguard-apple's README
# has it. Its Makefile puts the library where the tunnel is linked (CONFIGURATION_BUILD_DIR, from Xcode's settings in
# the environment). Needs Go (brew install go); the first build fetches wireguard-go's modules. Xcode gives the action
# ("build", "clean", "install") as the one argument.
set -eu

cd "$(dirname "$0")/../native/wireguardkit/Sources/WireGuardKitGo"
case "${1:-build}" in
  clean) action=clean ;;
  *) action=build ;;
esac
# The Makefile knows the phone and the Mac; the Simulator is the phone's Go (GOOS=ios) built against its own SDK.
exec make GOOS_iphonesimulator=ios "$action"
