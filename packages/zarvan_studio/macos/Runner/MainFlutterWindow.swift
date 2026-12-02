import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let project = FlutterDartProject()
    // macOS may add flag values such as "YES" to argv, so select the archive
    // argument by its registered extension rather than by position alone.
    let filePath = ProcessInfo.processInfo.arguments.dropFirst().first {
      URL(fileURLWithPath: $0).pathExtension.caseInsensitiveCompare("zarvanasset") == .orderedSame
    }
    project.dartEntrypointArguments = filePath.map { [$0] } ?? []
    let flutterViewController = FlutterViewController(project: project)
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    (NSApp.delegate as? AppDelegate)?.registerOpenFileChannel(
      flutterViewController.engine.binaryMessenger
    )

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()

    if let visibleFrame = self.screen?.visibleFrame ?? NSScreen.main?.visibleFrame {
      let width = min(visibleFrame.width * 2 / 3, 1440)
      let height = min(visibleFrame.height * 2 / 3, 960)
      let frame = NSRect(
        x: visibleFrame.midX - width / 2,
        y: visibleFrame.midY - height / 2,
        width: width,
        height: height
      )
      self.setFrame(frame, display: true)
    }
  }
}
