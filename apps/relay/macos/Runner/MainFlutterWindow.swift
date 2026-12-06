import Cocoa
import FlutterMacOS
import ServiceManagement

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    LoginItem.register(with: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}

/// Starting with the Mac (launch_at_startup's channel, lib/shell/autostart.dart): the app itself as a login item,
/// through SMAppService (macOS 13 and later; on 12 it says it can't). Whether this launch was the login item's is
/// asked too, so the window stays closed then.
enum LoginItem {
  static let launchedAtLogin: Bool = {
    guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
    return event.eventID == kAEOpenApplication
      && event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
  }()

  static func register(with messenger: FlutterBinaryMessenger) {
    _ = launchedAtLogin
    let channel = FlutterMethodChannel(name: "launch_at_startup", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "launchAtStartupIsEnabled":
        if #available(macOS 13.0, *) {
          result(SMAppService.mainApp.status == .enabled)
        } else {
          result(false)
        }
      case "launchAtStartupSetEnabled":
        guard #available(macOS 13.0, *) else {
          result(FlutterError(code: "unsupported", message: "Starting with the Mac needs macOS 13", details: nil))
          return
        }
        let on = (call.arguments as? [String: Any])?["setEnabledValue"] as? Bool ?? false
        do {
          if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
          result(nil)
        } catch {
          result(FlutterError(code: "failed", message: error.localizedDescription, details: nil))
        }
      case "launchedAtLogin":
        result(launchedAtLogin)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
