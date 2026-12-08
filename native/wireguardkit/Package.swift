// swift-tools-version:5.9
// WireGuardKit from wireguard-apple 1.0.16-27 (2fec12a6e1f6e3460b6ee483aa00ad29cddadab1), MIT (COPYING), the
// built-in VPN's tunnel (ios/UplinkVpn, macos/UplinkVpn). Kept here rather than fetched: wireguard-apple's own
// manifest says tools 5.3 but names macOS 12, which Xcode 27's SwiftPM refuses ("Invalid manifest"). Sources are
// theirs, unchanged but for one include in WireGuardKitC.h (marked "Uplink"); this manifest is ours. libwg-go.a, which WireGuardKitGo links, is built by each Xcode
// project's WireGuardGoBridge target (tool/wireguard-go-bridge.sh) from Sources/WireGuardKitGo.

import PackageDescription

let package = Package(
  name: "WireGuardKit",
  platforms: [
    .macOS(.v12),
    .iOS(.v15),
  ],
  products: [
    .library(name: "WireGuardKit", targets: ["WireGuardKit"]),
  ],
  targets: [
    .target(
      name: "WireGuardKit",
      dependencies: ["WireGuardKitGo", "WireGuardKitC"]
    ),
    .target(
      name: "WireGuardKitC",
      dependencies: [],
      publicHeadersPath: "."
    ),
    .target(
      name: "WireGuardKitGo",
      dependencies: [],
      exclude: [
        "goruntime-boottime-over-monotonic.diff",
        "go.mod",
        "go.sum",
        "api-apple.go",
        "Makefile",
      ],
      publicHeadersPath: ".",
      linkerSettings: [.linkedLibrary("wg-go")]
    ),
  ]
)
