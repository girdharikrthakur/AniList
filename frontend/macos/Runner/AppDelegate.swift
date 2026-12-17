import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationWillFinishLaunching(_ notification: Notification) {
    if let bundleId = Bundle.main.bundleIdentifier {
      let currentPid = ProcessInfo.processInfo.processIdentifier
      let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId)
      if let existing = running.first(where: { $0.processIdentifier != currentPid }) {
        existing.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
        NSApp.terminate(nil)
        return
      }
    }
    super.applicationWillFinishLaunching(notification)
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
