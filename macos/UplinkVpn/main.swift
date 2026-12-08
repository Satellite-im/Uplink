import Foundation
import NetworkExtension

// The Mac's tunnel is a system extension (a Developer ID app may not carry a Network Extension app extension), which
// has a program of its own: it hands itself to the system's Network Extension service and waits there.
autoreleasepool {
  NEProvider.startSystemExtensionMode()
}
dispatchMain()
