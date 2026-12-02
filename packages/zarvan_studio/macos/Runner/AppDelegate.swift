import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private struct OpenFileRequest {
    let path: String
    let url: URL
    let hasSecurityScope: Bool
  }

  private var openFileChannel: FlutterMethodChannel?
  private var pendingFiles: [OpenFileRequest] = []
  private var dartReady = false

  func registerOpenFileChannel(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.zarvan.asset_viewer/open_file",
      binaryMessenger: messenger
    )
    openFileChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "ready" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.dartReady = true
      result(nil)
      DispatchQueue.main.async { [weak self] in
        self?.deliverPendingFiles()
      }
    }
  }

  private func deliverPendingFiles() {
    guard dartReady, let channel = openFileChannel else { return }
    for request in pendingFiles {
      deliver(request, through: channel)
    }
    pendingFiles.removeAll()
  }

  private func receiveFile(_ incomingURL: URL) {
    let url = incomingURL.standardizedFileURL
    let request = OpenFileRequest(
      path: url.path,
      url: url,
      hasSecurityScope: url.startAccessingSecurityScopedResource()
    )
    if dartReady, let channel = openFileChannel {
      deliver(request, through: channel)
    } else {
      pendingFiles.append(request)
    }
  }

  private func receiveFile(_ path: String) {
    receiveFile(URL(fileURLWithPath: path))
  }

  private func deliver(_ request: OpenFileRequest, through channel: FlutterMethodChannel) {
    channel.invokeMethod("openFile", arguments: request.path) { _ in
      if request.hasSecurityScope {
        request.url.stopAccessingSecurityScopedResource()
      }
    }
  }

  // Finder may use `openFile` for a single document and `openFiles` when
  // multiple documents are passed to the app. Handle both Launch Services paths.
  override func application(_ application: NSApplication, open urls: [URL]) {
    for url in urls where url.isFileURL {
      receiveFile(url)
    }
  }

  override func application(_ sender: NSApplication, openFile filename: String) -> Bool {
    receiveFile(filename)
    return true
  }

  override func application(_ sender: NSApplication, openFiles filenames: [String]) {
    filenames.forEach(receiveFile)
    sender.reply(toOpenOrPrint: .success)
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
