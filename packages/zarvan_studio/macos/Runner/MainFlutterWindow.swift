import Cocoa
import FlutterMacOS
import desktop_multi_window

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
    FlutterMultiWindowPlugin.setOnWindowCreatedCallback { controller in
      if let window = controller.view.window,
         let screen = window.screen ?? NSScreen.main {
        let visible = screen.visibleFrame
        let width = visible.width * 2 / 3
        let height = visible.height * 2 / 3
        window.setFrame(
          NSRect(
            x: visible.midX - width / 2,
            y: visible.midY - height / 2,
            width: width,
            height: height
          ),
          display: true
        )
      }
      RegisterGeneratedPlugins(registry: controller)
    }

    super.awakeFromNib()

    if let visibleFrame = self.screen?.visibleFrame ?? NSScreen.main?.visibleFrame {
      let width = visibleFrame.width * 2 / 3
      let height = visibleFrame.height * 2 / 3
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
