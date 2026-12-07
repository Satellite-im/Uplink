import Cocoa
import FlutterMacOS
import AVFoundation
import Security
import LocalAuthentication
import UniformTypeIdentifiers
import UserNotifications

/// What the Mac app asks of macOS itself (lib/desktop/platform.dart): the Mac's name, the Keychain for the pairing's
/// key, and Bonjour to find the phone on the local network. Everything else, the sealing and the connections, is
/// Dart (lib/desktop/link), so it is the same code the tests run.
final class DeskChannels: NSObject, FlutterStreamHandler, NetServiceBrowserDelegate, NetServiceDelegate {
  private let system: FlutterMethodChannel
  private let found: FlutterEventChannel
  private var sink: FlutterEventSink?
  private var browser: NetServiceBrowser?
  private var services: [NetService] = []

  init(messenger: FlutterBinaryMessenger) {
    system = FlutterMethodChannel(name: "ghost_desktop/system", binaryMessenger: messenger)
    found = FlutterEventChannel(name: "ghost_desktop/bonjour", binaryMessenger: messenger)
    super.init()
    found.setStreamHandler(self)
    // Where the voice message being played has got to, told to the screens as the phone tells its own.
    DeskSound.shared.heard = { [weak self] state in self?.system.invokeMethod("voice", arguments: state) }
    // A notification of the app's pressed (DeskNotices, below): Dart opens the conversation it was about.
    DeskNotices.shared.tell = { [weak self] key in self?.system.invokeMethod("noticeOpened", arguments: ["key": key]) }
    DeskNotices.shared.attach()
    system.setMethodCallHandler { [weak self] call, result in
      let args = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "videoFrame":
        // A frame of the video at `path` as a PNG, for its preview in a Files space (Matt, 2026-11-18: "videos having a
        // frame from the first minute of the video"): a tenth of the way in, at least a second, never past the first
        // minute; at most 480 across. Nil where AVFoundation can't read it.
        guard let path = args["path"] as? String else { return result(nil) }
        DispatchQueue.global(qos: .userInitiated).async {
          let png = videoFramePNG(path)
          DispatchQueue.main.async { result(png.map { FlutterStandardTypedData(bytes: $0) }) }
        }
      case "name":
        // "Matt's MacBook Pro", as System Settings › General › About has it.
        result(Host.current().localizedName ?? ProcessInfo.processInfo.hostName)
      case "keptDir":
        // Where this build keeps what no backup takes (lib/net/kept_files_io.dart: the ledger the relay is checked by):
        // the person's Caches folder, which Time Machine leaves out, under the build's bundle id, as the app is outside
        // the sandbox and has no folder of its own there otherwise.
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        result(caches?.appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.infamousvague.ghostmessaging.mac", isDirectory: true).path)
      case "keyRead":
        result(DeskChannels.keychain(read: args["account"] as? String ?? ""))
      case "keyWrite":
        result(DeskChannels.keychain(write: args["account"] as? String ?? "", value: args["value"] as? String ?? ""))
      case "keyDelete":
        result(DeskChannels.keychain(delete: args["account"] as? String ?? ""))
      // The app's own lock (lib/app_lock/app_lock.dart, GMFB-46): Touch ID or Face ID in the PIN's place, where the
      // person switched that on. Only ever yes or no; the PIN is checked in Dart and always works too.
      case "lockBioCan":
        result(LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil))
      case "lockBioAsk":
        let context = LAContext()
        // No "Enter Password" under it: the app's PIN is the other way in, not the device's passcode.
        context.localizedFallbackTitle = ""
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return result(false) }
        // macOS puts "Uplink is trying to" before it: the reason starts in lower case here.
        let reason = args["reason"] as? String ?? "unlock Uplink"
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason.prefix(1).lowercased() + reason.dropFirst()) { ok, _ in
          DispatchQueue.main.async { result(ok) }
        }
      // What the message field has on a Mac that the phone has from Android: pictures to choose, the Mac's own
      // emoji, and a voice message to record and to play (DeskSound.swift).
      case "pickPictures":
        result(DeskChannels.pickPictures(most: args["most"] as? Int ?? 5))
      case "pasteImage":
        result(DeskChannels.pasteImage())
      // A Files space (lib/files/file_platform.dart): any files to add, where to save one, and the Mac's share menu.
      case "pickFiles":
        result(DeskChannels.pickFiles(most: args["most"] as? Int ?? 50))
      case "saveFile":
        result(DeskChannels.saveFile(name: args["name"] as? String ?? "File"))
      case "shareFile":
        DeskChannels.shareFile(path: args["path"] as? String ?? "")
        result(nil)
      case "copyImage":
        result(DeskChannels.copyImage(path: args["path"] as? String ?? ""))
      case "emoji":
        // The Mac's own "Emoji & Symbols": what is chosen there is typed into the field the cursor is in.
        NSApp.orderFrontCharacterPalette(nil)
        result(nil)
      case "voiceStart":
        DeskSound.shared.start(most: args["bytes"] as? Int ?? 0) { result($0) }
      case "voiceLevel":
        result(DeskSound.shared.level())
      case "voiceCancel":
        DeskSound.shared.cancel()
        result(nil)
      case "voiceStop":
        result(DeskSound.shared.stop().map { FlutterStandardTypedData(bytes: $0) })
      case "voicePlay":
        result(DeskSound.shared.play(part: args["part"] as? Int ?? -1, data: (args["bytes"] as? FlutterStandardTypedData)?.data))
      case "voicePause":
        DeskSound.shared.pause()
        result(nil)
      case "voiceHalt":
        DeskSound.shared.halt()
        result(nil)
      case "voiceLength":
        result((args["bytes"] as? FlutterStandardTypedData).map { DeskSound.length(of: $0.data) } ?? 0)
      // A video in a message (DeskVideo.swift): a picture of where it starts. It plays in the app's own player.
      case "videoPreview":
        guard let bytes = (args["bytes"] as? FlutterStandardTypedData)?.data else { return result(nil) }
        let id = args["id"] as? Int ?? 0, ext = args["ext"] as? String ?? "mp4"
        DispatchQueue.global(qos: .userInitiated).async {
          let made = DeskVideo.preview(data: bytes, id: id, ext: ext)
          DispatchQueue.main.async { result(made) }
        }
      case "badge":
        let count = args["count"] as? Int ?? 0
        NSApp.dockTile.badgeLabel = count > 0 ? "\(count)" : nil
        result(nil)
      // The Mac's own notifications (DeskNotices, below; lib/desktop/notices.dart): Dart is listening for one pressed
      // (and macOS is asked, the first time, whether the app may show any), one shown, one taken away.
      case "noticesReady":
        DeskNotices.shared.ask { _ in }
        result(DeskNotices.shared.takePending())
      case "notice":
        DeskNotices.shared.show(key: args["key"] as? String ?? "", title: args["title"] as? String ?? "", body: args["body"] as? String ?? "") { result($0) }
      case "noticeClear":
        DeskNotices.shared.clear(key: args["key"] as? String ?? "")
        result(nil)
      case "browse":
        self?.browse()
        result(nil)
      case "stopBrowsing":
        self?.stopBrowsing()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: Choosing pictures

  /// A picture on the clipboard, for pasting into the message field (Matt, 2026-11-16: "add the ability to paste
  /// images into the chatbar on desktop"): the path of an image file copied in the Finder, or a copied picture (a
  /// screenshot, an image copied from a page) written as a PNG to this run's folder. Nil where there is none, and
  /// the field pastes words as it always has.
  static func pasteImage() -> String? {
    let board = NSPasteboard.general
    if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
       let file = urls.first(where: { (try? $0.resourceValues(forKeys: [.contentTypeKey]).contentType?.conforms(to: .image)) == true }) {
      return file.path
    }
    guard let image = (board.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage])?.first,
          let tiff = image.tiffRepresentation,
          let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]),
          let url = try? DeskVideo.place(named: "pasted-\(UUID().uuidString).png") else { return nil }
    do {
      try png.write(to: url)
      return url.path
    } catch {
      return nil
    }
  }

  /// The Mac's own panel for choosing files, for pictures alone: the paths chosen, [most] of them at most, none
  /// where it was put away.
  private static func pickPictures(most: Int) -> [String] {
    let panel = NSOpenPanel()
    panel.title = "Choose pictures"
    panel.prompt = "Add"
    panel.canChooseFiles = true
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = most > 1
    panel.allowedContentTypes = [.image]
    guard panel.runModal() == .OK else { return [] }
    return panel.urls.prefix(max(1, most)).map { $0.path }
  }

  // MARK: A Files space's files

  /// The Mac's panel for choosing files of any kind: the paths chosen, none where it was put away.
  private static func pickFiles(most: Int) -> [String] {
    let panel = NSOpenPanel()
    panel.title = "Choose files"
    panel.prompt = "Add"
    panel.canChooseFiles = true
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = most > 1
    guard panel.runModal() == .OK else { return [] }
    return panel.urls.prefix(max(1, most)).map { $0.path }
  }

  /// The Mac's Save panel, starting in Downloads with the file's own name: the path chosen, nil where it was put away.
  /// The file is copied there by the app (Dart), which has it.
  private static func saveFile(name: String) -> String? {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = name
    panel.canCreateDirectories = true
    panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
    guard panel.runModal() == .OK, let url = panel.url else { return nil }
    return url.path
  }

  /// The picture at [path] put on the clipboard, to paste into another app (GMFB-92, Matt: "clicking should open
  /// fullscreen and give us options to copy, download, etc"). False where it is no picture the Mac can read.
  private static func copyImage(path: String) -> Bool {
    guard !path.isEmpty, let image = NSImage(contentsOf: URL(fileURLWithPath: path)) else { return false }
    let board = NSPasteboard.general
    board.clearContents()
    return board.writeObjects([image])
  }

  /// The Mac's share menu for the file at [path], shown from the middle of the window.
  private static func shareFile(path: String) {
    guard !path.isEmpty, let view = NSApp.keyWindow?.contentView ?? NSApp.mainWindow?.contentView else { return }
    let picker = NSSharingServicePicker(items: [URL(fileURLWithPath: path)])
    let at = NSRect(x: view.bounds.midX - 1, y: view.bounds.midY - 1, width: 2, height: 2)
    picker.show(relativeTo: at, of: view, preferredEdge: .minY)
  }

  // MARK: The Keychain: the pairing's key, as a generic password of this app's.

  private static let service = Bundle.main.bundleIdentifier ?? "com.infamousvague.ghostmessaging.mac"

  private static func query(_ account: String) -> [String: Any] {
    [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
  }

  private static func keychain(read account: String) -> String? {
    var q = query(account)
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var out: AnyObject?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
    return String(data: data, encoding: .utf8)
  }

  /// Replaces what was kept. Readable once the device has been unlocked after a restart, and never carried to
  /// another device.
  private static func keychain(write account: String, value: String) -> Bool {
    SecItemDelete(query(account) as CFDictionary)
    var q = query(account)
    q[kSecValueData as String] = value.data(using: .utf8)
    q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
  }

  /// True where nothing is kept under [account] any more, whether or not anything was.
  private static func keychain(delete account: String) -> Bool {
    let status = SecItemDelete(query(account) as CFDictionary)
    return status == errSecSuccess || status == errSecItemNotFound
  }

  // MARK: Bonjour: phones announcing _ghostmsg._tcp on this network (android DeskService.kt).

  private func browse() {
    if browser != nil { return }
    let b = NetServiceBrowser()
    b.delegate = self
    browser = b
    b.searchForServices(ofType: "_ghostmsg._tcp.", inDomain: "local.")
  }

  private func stopBrowsing() {
    browser?.stop()
    browser = nil
    services.removeAll()
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    publish()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  /// A phone announced itself: it is told to Dart once its address is known (resolved).
  func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
    services.append(service)
    service.delegate = self
    service.resolve(withTimeout: 5)
  }

  func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
    services.removeAll { $0 == service }
    publish()
  }

  func netServiceDidResolveAddress(_ sender: NetService) { publish() }

  func netService(_ sender: NetService, didNotResolve errorDict: [String: NSNumber]) {
    // It announced and could not be reached by name: asked again while it is still announced.
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
      guard let self = self, self.services.contains(sender) else { return }
      sender.resolve(withTimeout: 5)
    }
  }

  /// Every phone found and resolved: its name, its port, and its addresses as numbers.
  private func publish() {
    let list: [[String: Any]] = services.compactMap { s in
      guard s.port > 0 else { return nil }
      var addresses: [String] = []
      for data in s.addresses ?? [] {
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let ok = data.withUnsafeBytes { raw -> Bool in
          guard let base = raw.baseAddress else { return false }
          return getnameinfo(base.assumingMemoryBound(to: sockaddr.self), socklen_t(data.count), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0
        }
        if ok { addresses.append(String(cString: host)) }
      }
      if addresses.isEmpty, let name = s.hostName { addresses.append(name) }
      if addresses.isEmpty { return nil }
      return ["name": s.name, "port": s.port, "addresses": addresses]
    }
    sink?(list)
  }
}

/// A frame of the video at [path], a tenth of the way in (at least a second, never past the first minute), as a CGImage
/// at most 480 across.
func videoFrameImage(_ path: String) -> CGImage? {
  let asset = AVURLAsset(url: URL(fileURLWithPath: path))
  let secs = CMTimeGetSeconds(asset.duration)
  let at = secs.isFinite && secs > 0 ? min(max(secs * 0.1, min(1, secs / 2)), 60) : 1
  let gen = AVAssetImageGenerator(asset: asset)
  gen.appliesPreferredTrackTransform = true
  gen.maximumSize = CGSize(width: 480, height: 480)
  gen.requestedTimeToleranceBefore = CMTime(seconds: 2, preferredTimescale: 600)
  gen.requestedTimeToleranceAfter = CMTime(seconds: 2, preferredTimescale: 600)
  return try? gen.copyCGImage(at: CMTime(seconds: at, preferredTimescale: 600), actualTime: nil)
}

/// The same frame as a PNG's bytes, for Dart; nil where the video can't be read.
func videoFramePNG(_ path: String) -> Data? {
  guard let cg = videoFrameImage(path) else { return nil }
  return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
}

/// The Mac's own notifications for the app (lib/desktop/notices.dart; Matt, 2026-12-07: "I don't see stuff like "new
/// message from tintin" with a message preview or anything I'd like to have better notifications in the app"). The Mac
/// app told of a new message with its sound and the number on its dock icon alone: nothing said who wrote or what,
/// and with the window out of sight nothing was seen at all.
///
/// Shown by Notification Center, one per conversation (a newer one takes the older one's place, by its key). Never
/// while the app is in front, where the message is on the screen. With no sound of its own: the app plays its own
/// (lib/sounds.dart), which the person can change or switch off. Pressed, the app comes forward and Dart is told
/// which one, to open that conversation. What Notification Center still holds goes once the app is brought forward.
final class DeskNotices: NSObject, UNUserNotificationCenterDelegate {
  static let shared = DeskNotices()

  /// Tells Dart a notification was pressed, by its key: set once the channel to Dart is up (DeskChannels).
  var tell: ((String) -> Void)?

  /// Whether Dart has asked for what was pressed before it was listening ("noticesReady"): from then on it is told
  /// as it happens. Until then the newest one pressed is kept, since the app may have been opened by pressing it.
  private var ready = false
  private var pending: String?
  private var attached = false

  /// Notification Center, where this is the app in its bundle: it has none to give a bare program (a test's).
  private var center: UNUserNotificationCenter? {
    Bundle.main.bundleIdentifier == nil ? nil : UNUserNotificationCenter.current()
  }

  /// Listens for a notification pressed, from the app's start: macOS hands a press that opened the app to the
  /// delegate it finds as the app finishes starting. And clears what is still shown each time the app is brought
  /// forward: it is all in front of the person then.
  func attach() {
    guard !attached, let center else { return }
    attached = true
    center.delegate = self
    NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
      self?.center?.removeAllDeliveredNotifications()
    }
  }

  /// Asks macOS whether the app may show notifications: its own question the first time, and after that its answer
  /// as it stands in System Settings › Notifications. [done] is told on the main thread.
  func ask(_ done: @escaping (Bool) -> Void) {
    guard let center else { return done(false) }
    center.requestAuthorization(options: [.alert]) { granted, _ in
      DispatchQueue.main.async { done(granted) }
    }
  }

  /// Shows [title] over [body] under [key]. [done] is told false where nothing was shown: the app is in front, or
  /// the person has its notifications off.
  func show(key: String, title: String, body: String, done: @escaping (Bool) -> Void) {
    if key.isEmpty || NSApp.isActive { return done(false) }
    ask { [weak self] granted in
      guard granted, let center = self?.center else { return done(false) }
      let content = UNMutableNotificationContent()
      content.title = title
      content.body = body
      content.threadIdentifier = key
      content.userInfo = ["key": key]
      center.add(UNNotificationRequest(identifier: key, content: content, trigger: nil)) { error in
        DispatchQueue.main.async { done(error == nil) }
      }
    }
  }

  /// Takes away what was shown under [key], and what is about to be.
  func clear(key: String) {
    center?.removePendingNotificationRequests(withIdentifiers: [key])
    center?.removeDeliveredNotifications(withIdentifiers: [key])
  }

  /// Dart is listening: the key of one pressed before it was, if any.
  func takePending() -> String? {
    ready = true
    defer { pending = nil }
    return pending
  }

  /// macOS asks how to show one that comes while the app is running: as a banner and in Notification Center, and
  /// not at all while the app is in front ([show] sends none then; one may come as the app is brought forward).
  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    DispatchQueue.main.async { completionHandler(NSApp.isActive ? [] : [.banner, .list]) }
  }

  /// One was pressed (not put away): the app comes forward with its window, and Dart is told which, now or once it
  /// is listening.
  func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
    let key = response.notification.request.content.userInfo["key"] as? String
    let pressed = response.actionIdentifier == UNNotificationDefaultActionIdentifier
    DispatchQueue.main.async {
      if pressed, let key {
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { $0 is MainFlutterWindow }) {
          if window.isMiniaturized { window.deminiaturize(nil) }
          window.makeKeyAndOrderFront(nil)
        }
        if self.ready, let tell = self.tell { tell(key) } else { self.pending = key }
      }
      completionHandler()
    }
  }
}
