// The windows a program has on the screen: `swift window.swift <pid>` prints each one's size and title, and ends with 1
// where there is none. Read from the window server's own list, which asks nobody's permission.
import CoreGraphics
import Foundation

let pid = Int32(CommandLine.arguments.dropFirst().first ?? "") ?? -1
let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
let mine = all.filter { ($0[kCGWindowOwnerPID as String] as? Int32) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 }
for w in mine {
  let b = w[kCGWindowBounds as String] as? [String: Double] ?? [:]
  print("\(Int(b["Width"] ?? 0))x\(Int(b["Height"] ?? 0)) \(w[kCGWindowName as String] as? String ?? "")")
}
exit(mine.contains { (($0[kCGWindowBounds as String] as? [String: Double])?["Height"] ?? 0) > 200 } ? 0 : 1)
