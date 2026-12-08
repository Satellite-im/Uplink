import Foundation
import NetworkExtension
#if os(macOS)
import FlutterMacOS
import SystemExtensions
#else
import Flutter
#endif

/// The built-in VPN (lib/vpn/tunnel.dart) over the system's own VPN: one NETunnelProviderManager whose provider is
/// this app's tunnel (UplinkVpn/PacketTunnelProvider.swift), WireGuard to an official relay.
///
/// The `ghost/vpn` channel:
/// - `prepare` → bool: installs the VPN configuration (the system asks the person once); on the Mac it first turns on
///   the system extension the tunnel lives in. false where the person said no, or (Mac) where the extension waits for
///   their approval in System Settings; asked again once they have, it is true.
/// - `up` {config: wg-quick text, name} → nothing; a FlutterError with a code where it could not start
///   (`unprepared`, `save`, `start`).
/// - `down`, `state` → 'off' | 'connecting' | 'on' | 'error', `stats` → {rx, tx} bytes.
/// The `ghost/vpn/state` event channel says the state each time it changes, and once when listened to.
///
/// The same file is in macos/Runner and ios/Runner.
final class VpnChannel: NSObject, FlutterStreamHandler {
  static let shared = VpnChannel()

  /// The tunnel's bundle: the app's own id and ".vpn" (com.infamousvague.ghostmessaging.vpn on the phone,
  /// com.infamousvague.ghostmessaging.mac.vpn on the Mac).
  private let providerBundle = (Bundle.main.bundleIdentifier ?? "com.infamousvague.ghostmessaging") + ".vpn"

  private var manager: NETunnelProviderManager?
  private var sink: FlutterEventSink?
  private var observer: NSObjectProtocol?
  /// Between `up` and `down`: a tunnel that ends while wanted ended by a failure if the system names one.
  private var wanted = false
  private var failed = false
  private var lastSaid: String?

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "ghost/vpn", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      switch call.method {
      case "prepare": self.prepare(result)
      case "up":
        let args = call.arguments as? [String: Any] ?? [:]
        guard let config = args["config"] as? String else {
          return result(FlutterError(code: "args", message: "up needs config", details: nil))
        }
        self.up(config: config, name: args["name"] as? String ?? "Uplink", result)
      case "down": self.down(result)
      case "state": self.load { _ in result(self.state()) }
      case "stats": self.stats(result)
      default: result(FlutterMethodNotImplemented)
      }
    }
    FlutterEventChannel(name: "ghost/vpn/state", binaryMessenger: messenger).setStreamHandler(self)
    observer = NotificationCenter.default.addObserver(
      forName: .NEVPNStatusDidChange, object: nil, queue: .main
    ) { [weak self] note in
      guard let self, let connection = note.object as? NEVPNConnection,
            connection === self.manager?.connection else { return }
      self.statusChanged()
    }
    load { _ in }
  }

  // MARK: The configuration

  /// This app's saved configuration, or nil where there is none yet.
  private func load(_ done: @escaping (NETunnelProviderManager?) -> Void) {
    NETunnelProviderManager.loadAllFromPreferences { [weak self] managers, _ in
      DispatchQueue.main.async {
        guard let self else { return done(nil) }
        let mine = managers?.first {
          ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == self.providerBundle
        }
        if let mine { self.manager = mine }
        done(mine)
      }
    }
  }

  /// Saves [manager] with [config] (nil keeps what it has), then reads it back: the system wants a saved
  /// configuration loaded again before its connection starts.
  private func save(_ manager: NETunnelProviderManager, config: String?, name: String?,
                    _ done: @escaping (Error?) -> Void) {
    let proto = (manager.protocolConfiguration as? NETunnelProviderProtocol) ?? NETunnelProviderProtocol()
    proto.providerBundleIdentifier = providerBundle
    if let config {
      proto.providerConfiguration = ["config": config, "name": name ?? "Uplink"]
      proto.serverAddress = Self.endpointHost(config) ?? "Uplink"
    } else if proto.serverAddress == nil {
      proto.serverAddress = "Uplink"
    }
    manager.protocolConfiguration = proto
    manager.localizedDescription = "Uplink"
    manager.isEnabled = true
    manager.saveToPreferences { error in
      if let error { return DispatchQueue.main.async { done(error) } }
      manager.loadFromPreferences { error in DispatchQueue.main.async { done(error) } }
    }
  }

  /// Whether this build carries the tunnel. A build made without the VPN's signing (UPLINK_VPN_SIGNED = NO in the
  /// Xcode project) leaves it out, and the app says the VPN is coming soon here.
  private var tunnelBundled: Bool {
    #if os(macOS)
    let at = Bundle.main.bundleURL.appendingPathComponent("Contents/Library/SystemExtensions/\(providerBundle).systemextension")
    #else
    guard let plugins = Bundle.main.builtInPlugInsURL else { return false }
    let at = plugins.appendingPathComponent("UplinkVpn.appex")
    #endif
    return FileManager.default.fileExists(atPath: at.path)
  }

  private func prepare(_ result: @escaping FlutterResult) {
    guard tunnelBundled else {
      return result(FlutterError(code: "not_offered", message: "this build has no tunnel", details: nil))
    }
    #if os(macOS)
    activateExtension { [weak self] ready in
      guard let self else { return }
      if !ready { return result(false) }
      self.install(result)
    }
    #else
    install(result)
    #endif
  }

  private func install(_ result: @escaping FlutterResult) {
    load { [weak self] mine in
      guard let self else { return }
      let manager = mine ?? NETunnelProviderManager()
      self.save(manager, config: nil, name: nil) { error in
        if error != nil { return result(false) }
        self.manager = manager
        self.statusChanged()
        result(true)
      }
    }
  }

  private func up(config: String, name: String, _ result: @escaping FlutterResult) {
    load { [weak self] mine in
      guard let self else { return }
      guard let manager = mine else {
        return result(FlutterError(code: "unprepared", message: "prepare first", details: nil))
      }
      self.save(manager, config: config, name: name) { error in
        if let error {
          return result(FlutterError(code: "save", message: error.localizedDescription, details: nil))
        }
        do {
          self.wanted = true
          self.failed = false
          try (manager.connection as? NETunnelProviderSession)?.startVPNTunnel()
          result(nil)
        } catch {
          self.wanted = false
          result(FlutterError(code: "start", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  private func down(_ result: @escaping FlutterResult) {
    wanted = false
    failed = false
    load { mine in
      mine?.connection.stopVPNTunnel()
      result(nil)
    }
  }

  private func stats(_ result: @escaping FlutterResult) {
    guard let session = manager?.connection as? NETunnelProviderSession, session.status == .connected else {
      return result(["rx": 0, "tx": 0])
    }
    do {
      try session.sendProviderMessage(Data("stats".utf8)) { data in
        let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
        let rx = (json?["rx"] as? NSNumber)?.int64Value ?? 0
        let tx = (json?["tx"] as? NSNumber)?.int64Value ?? 0
        DispatchQueue.main.async { result(["rx": rx, "tx": tx]) }
      }
    } catch {
      result(["rx": 0, "tx": 0])
    }
  }

  // MARK: The state

  private func state() -> String {
    guard let connection = manager?.connection else { return "off" }
    switch connection.status {
    case .connected: return "on"
    case .connecting, .reasserting: return "connecting"
    case .disconnecting: return wanted ? "connecting" : "off"
    case .disconnected, .invalid: return failed ? "error" : "off"
    @unknown default: return "off"
    }
  }

  private func statusChanged() {
    guard let connection = manager?.connection else { return say() }
    if connection.status == .disconnected && wanted {
      // Ended while wanted: by a failure where the system names one (a bad key, the relay unreachable...).
      wanted = false
      guard #available(macOS 13, iOS 16, *) else {
        failed = true
        return say()
      }
      connection.fetchLastDisconnectError { [weak self] error in
        DispatchQueue.main.async {
          self?.failed = error != nil
          self?.say()
        }
      }
      return
    }
    say()
  }

  private func say() {
    let now = state()
    guard now != lastSaid else { return }
    lastSaid = now
    sink?(now)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    lastSaid = nil
    load { [weak self] _ in self?.say() }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  /// The first peer's Endpoint host, shown as the server in the system's VPN settings.
  private static func endpointHost(_ config: String) -> String? {
    for line in config.split(whereSeparator: \.isNewline) {
      let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
      guard parts.count == 2, parts[0].lowercased() == "endpoint" else { continue }
      let endpoint = parts[1]
      if endpoint.hasPrefix("["), let close = endpoint.firstIndex(of: "]") {
        return String(endpoint[endpoint.index(after: endpoint.startIndex)..<close])
      }
      return endpoint.split(separator: ":").first.map(String.init)
    }
    return nil
  }

  // MARK: The Mac's system extension

  #if os(macOS)
  private var activation: ((Bool) -> Void)?

  /// Turns on the system extension the tunnel lives in (Contents/Library/SystemExtensions). The first time, macOS has
  /// the person allow it in System Settings › General › Login Items & Extensions: until then this says false.
  private func activateExtension(_ done: @escaping (Bool) -> Void) {
    if let waiting = activation { waiting(false) }
    activation = done
    let request = OSSystemExtensionRequest.activationRequest(forExtensionWithIdentifier: providerBundle, queue: .main)
    request.delegate = self
    OSSystemExtensionManager.shared.submitRequest(request)
  }

  fileprivate func activated(_ ready: Bool) {
    let done = activation
    activation = nil
    done?(ready)
  }
  #endif
}

#if os(macOS)
extension VpnChannel: OSSystemExtensionRequestDelegate {
  func request(_ request: OSSystemExtensionRequest,
               actionForReplacingExtension existing: OSSystemExtensionProperties,
               withExtension ext: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction {
    // A newer app brings a newer tunnel.
    .replace
  }

  func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
    activated(false)
  }

  func request(_ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result) {
    activated(result == .completed)
  }

  func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) {
    NSLog("VPN system extension: %@", error.localizedDescription)
    activated(false)
  }
}
#endif
