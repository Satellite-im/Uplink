import Foundation
import NetworkExtension
import WireGuardKit
import os

/// The built-in VPN's tunnel (lib/vpn): WireGuard to one of the official relays, run by WireGuardKit. The app hands
/// the tunnel its wg-quick text in the configuration it saves (Runner/VpnChannel.swift, providerConfiguration
/// "config"), so a start from Settings or after a restart finds it there too. The app asks it for what it has sent and
/// taken with the message "stats", answered as JSON {"rx": bytes, "tx": bytes}.
///
/// The same file is the Mac's system extension (macos/UplinkVpn) and the phone's app extension (ios/UplinkVpn).
final class PacketTunnelProvider: NEPacketTunnelProvider {
  private let log = Logger(subsystem: "com.infamousvague.ghostmessaging.vpn", category: "tunnel")

  private lazy var adapter = WireGuardAdapter(with: self) { [log] level, message in
    switch level {
    case .error: log.error("\(message, privacy: .public)")
    case .verbose: log.debug("\(message, privacy: .public)")
    }
  }

  override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
    let proto = protocolConfiguration as? NETunnelProviderProtocol
    guard let text = proto?.providerConfiguration?["config"] as? String else {
      log.error("start: no configuration saved")
      return completionHandler(PacketTunnelError.noConfiguration)
    }
    let name = proto?.providerConfiguration?["name"] as? String
    let config: TunnelConfiguration
    do {
      config = try WgQuick.parse(text, name: name)
    } catch {
      log.error("start: the configuration does not read: \(String(describing: error), privacy: .public)")
      return completionHandler(error)
    }
    adapter.start(tunnelConfiguration: config) { [log] error in
      if let error { log.error("start: \(String(describing: error), privacy: .public)") }
      completionHandler(error)
    }
  }

  override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
    adapter.stop { [log] error in
      if let error { log.error("stop: \(String(describing: error), privacy: .public)") }
      completionHandler()
      #if os(macOS)
      // A system extension stays loaded after its tunnel ends; going away puts its memory back, as WireGuard's own
      // Mac app does. It is started again for the next tunnel.
      exit(0)
      #endif
    }
  }

  override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
    guard let completionHandler else { return }
    guard String(data: messageData, encoding: .utf8) == "stats" else { return completionHandler(nil) }
    adapter.getRuntimeConfiguration { text in
      var rx: UInt64 = 0
      var tx: UInt64 = 0
      for line in (text ?? "").split(separator: "\n") {
        if line.hasPrefix("rx_bytes=") { rx += UInt64(line.dropFirst(9)) ?? 0 }
        if line.hasPrefix("tx_bytes=") { tx += UInt64(line.dropFirst(9)) ?? 0 }
      }
      completionHandler(try? JSONSerialization.data(withJSONObject: ["rx": rx, "tx": tx]))
    }
  }
}

enum PacketTunnelError: Error {
  case noConfiguration
}

/// wg-quick's text ([Interface] and [Peer] sections) read into WireGuardKit's configuration. WireGuardKit has the
/// model but not the reader (that is in WireGuard's own app), and the relay hands out only these keys.
enum WgQuick {
  struct Bad: Error, CustomStringConvertible {
    let description: String
  }

  static func parse(_ text: String, name: String?) throws -> TunnelConfiguration {
    var interface: InterfaceConfiguration?
    var peers: [PeerConfiguration] = []
    var section = ""
    var fields: [String: String] = [:]

    func close() throws {
      switch section {
      case "interface":
        guard interface == nil else { throw Bad(description: "two [Interface] sections") }
        interface = try readInterface(fields)
      case "peer":
        peers.append(try readPeer(fields))
      case "":
        if !fields.isEmpty { throw Bad(description: "keys before any section") }
      default:
        break
      }
      fields = [:]
    }

    for raw in text.split(whereSeparator: \.isNewline) {
      let line = raw.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)[0]
        .trimmingCharacters(in: .whitespaces)
      if line.isEmpty { continue }
      if line.hasPrefix("[") && line.hasSuffix("]") {
        try close()
        section = line.dropFirst().dropLast().lowercased()
        continue
      }
      guard let eq = line.firstIndex(of: "=") else { throw Bad(description: "a line without '='") }
      let key = line[..<eq].trimmingCharacters(in: .whitespaces).lowercased()
      let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
      // AllowedIPs, Address and DNS may come on more than one line.
      if let had = fields[key], ["allowedips", "address", "dns"].contains(key) {
        fields[key] = had + "," + value
      } else {
        fields[key] = value
      }
    }
    try close()

    guard let interface else { throw Bad(description: "no [Interface]") }
    guard !peers.isEmpty else { throw Bad(description: "no [Peer]") }
    guard Set(peers.map { $0.publicKey }).count == peers.count else { throw Bad(description: "a peer twice") }
    return TunnelConfiguration(name: name, interface: interface, peers: peers)
  }

  private static func list(_ value: String?) -> [String] {
    (value ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
  }

  private static func readInterface(_ f: [String: String]) throws -> InterfaceConfiguration {
    guard let key = f["privatekey"].flatMap({ PrivateKey(base64Key: $0) }) else {
      throw Bad(description: "PrivateKey")
    }
    var interface = InterfaceConfiguration(privateKey: key)
    interface.addresses = try list(f["address"]).map {
      guard let range = IPAddressRange(from: $0) else { throw Bad(description: "Address \($0)") }
      return range
    }
    if let port = f["listenport"] {
      guard let value = UInt16(port) else { throw Bad(description: "ListenPort") }
      interface.listenPort = value
    }
    if let mtu = f["mtu"] {
      guard let value = UInt16(mtu) else { throw Bad(description: "MTU") }
      interface.mtu = value
    }
    for entry in list(f["dns"]) {
      // An entry that is not an address is a search domain, as wg-quick has it.
      if let server = DNSServer(from: entry) { interface.dns.append(server) } else { interface.dnsSearch.append(entry) }
    }
    return interface
  }

  private static func readPeer(_ f: [String: String]) throws -> PeerConfiguration {
    guard let key = f["publickey"].flatMap({ PublicKey(base64Key: $0) }) else { throw Bad(description: "PublicKey") }
    var peer = PeerConfiguration(publicKey: key)
    if let psk = f["presharedkey"] {
      guard let value = PreSharedKey(base64Key: psk) else { throw Bad(description: "PresharedKey") }
      peer.preSharedKey = value
    }
    peer.allowedIPs = try list(f["allowedips"]).map {
      guard let range = IPAddressRange(from: $0) else { throw Bad(description: "AllowedIPs \($0)") }
      return range
    }
    if let endpoint = f["endpoint"] {
      guard let value = Endpoint(from: endpoint) else { throw Bad(description: "Endpoint") }
      peer.endpoint = value
    }
    if let keepalive = f["persistentkeepalive"], keepalive != "off" {
      guard let value = UInt16(keepalive) else { throw Bad(description: "PersistentKeepalive") }
      peer.persistentKeepAlive = value
    }
    return peer
  }
}
