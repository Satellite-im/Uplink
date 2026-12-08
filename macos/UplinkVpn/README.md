# The built-in VPN's tunnel on Apple platforms

The Dart side (`lib/vpn/tunnel.dart`) talks to `Runner/VpnChannel.swift` over `ghost/vpn`. The channel saves one
`NETunnelProviderManager`, whose provider is the tunnel in this folder (`PacketTunnelProvider.swift`). The tunnel is
WireGuard to an official relay, run by WireGuardKit (`native/wireguardkit`). The wireguard-go library that WireGuardKit
links is built by each project's `WireGuardGoBridge` target (`tool/wireguard-go-bridge.sh`, which needs Go).

| | iPhone / iPad | Mac |
|---|---|---|
| Tunnel target | `ios/UplinkVpn`, app extension | `macos/UplinkVpn`, **system extension** |
| Tunnel bundle id | `com.infamousvague.ghostmessaging.vpn` | `com.infamousvague.ghostmessaging.mac.vpn` |
| NE entitlement value | `packet-tunnel-provider` | `packet-tunnel-provider-systemextension` |
| App group | `group.com.infamousvague.ghostmessaging` | `F6ZAL7ANAD.com.infamousvague.ghostmessaging.mac` |

The Mac tunnel is a system extension because the Mac app is signed with Developer ID. Apple lets only Mac App Store
apps carry a Network Extension *app* extension (TN3134). A system extension must be allowed once by the person, in
System Settings › General › Login Items & Extensions, and it is only activated for an app in /Applications.

## Before it can run signed (developer portal, team F6ZAL7ANAD)

1. **App group** (Identifiers › App Groups): register `group.com.infamousvague.ghostmessaging`. The Mac's
   team-prefixed group needs no registration.
2. **iOS app** `com.infamousvague.ghostmessaging`: turn on *Network Extensions* and *App Groups*, and pick the group.
3. **iOS tunnel**: a new App ID `com.infamousvague.ghostmessaging.vpn` with *Network Extensions* and *App Groups* (same group).
4. **Mac app** `com.infamousvague.ghostmessaging.mac`: turn on *Network Extensions* and *System Extension*.
5. **Mac tunnel**: a new App ID `com.infamousvague.ghostmessaging.mac.vpn` with *Network Extensions*.
6. **Profiles**:
   - iOS: Xcode's automatic signing makes the development profiles once the App IDs have the capabilities. For the
     App Store, make distribution profiles for both App IDs.
   - Mac: make *Developer ID* provisioning profiles for both Mac App IDs. To run a Debug build with the tunnel, also
     make *Mac Development* profiles, with this Mac registered as a device.

## Then, in the repo

- **Both projects** have the same switch, the project-level build setting `UPLINK_VPN_SIGNED`, which is `NO` for now.
  With `NO`, the tunnel target is built but not signed (`CODE_SIGNING_ALLOWED`), and Runner's build phase "Leave out
  the VPN tunnel unless signed" removes it from the app. The app then signs, ships and notarises exactly as before the
  VPN, and `VpnChannel.swift` answers `prepare` with `not_offered`, which the app shows as "coming soon on this device".
- **iOS**: once steps 1–3 are done, set `UPLINK_VPN_SIGNED = YES` in `ios/Runner.xcodeproj`. Runner then signs with
  `Runner+Vpn.entitlements` (the VPN keys and the app group), and the tunnel with `UplinkVpn/UplinkVpn.entitlements`;
  both sign automatically with team F6ZAL7ANAD. Simulator builds don't need the portal, but the Simulator cannot run
  a packet tunnel.
- **Mac**: with `NO`, Runner signs with `DebugProfile.entitlements` / `Release.entitlements` as before, and the tunnel
  is left out, so `tool/release-mac.mjs` needs no change until the switch is turned on. Debug is signed ad hoc ("-"),
  and Xcode won't sign restricted entitlements that way. A Mac app that claims them without a profile is not allowed
  to open. Once the profiles exist:
  - Set `UPLINK_VPN_SIGNED = YES`. Runner then signs with `DebugProfile+Vpn.entitlements` / `Release+Vpn.entitlements`
    and the tunnel with `UplinkVpn/UplinkVpn.entitlements`.
  - Sign Debug with the team (Apple Development) rather than "-".
  - In `tool/release-mac.mjs`, copy each Developer ID profile in as `Contents/embedded.provisionprofile` (app and
    `Contents/Library/SystemExtensions/com.infamousvague.ghostmessaging.mac.vpn.systemextension`). Sign the system
    extension with `macos/UplinkVpn/UplinkVpn.entitlements` before the app, and the app with `Release+Vpn.entitlements`.
    Today the script signs only `Contents/Frameworks` and the helpers, so it would leave the extension with Xcode's
    ad-hoc signature, which notarisation refuses.
