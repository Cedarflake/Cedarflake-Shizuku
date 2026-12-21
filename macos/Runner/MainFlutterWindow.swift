import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var desktop: DesktopBridge?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
    let bridge = DesktopBridge(flutterViewController.engine.binaryMessenger)
    desktop = bridge
    (NSApp.delegate as? FlutterAppDelegate)?.addApplicationLifecycleDelegate(bridge)
  }
}

private final class DesktopBridge: NSObject, FlutterAppLifecycleDelegate {
  private let activation: FlutterMethodChannel
  private let files: FlutterMethodChannel
  private var pending = [[String: Any]]()
  private var ready = false
  private var closing = false
  private var scopes = [String: URL]()
  private let bookmarkKey = "libraryFolderBookmarks"

  init(_ messenger: FlutterBinaryMessenger) {
    activation = FlutterMethodChannel(name: "cedarflake.shizuku/activation",
                                      binaryMessenger: messenger)
    files = FlutterMethodChannel(name: "cedarflake.shizuku/files", binaryMessenger: messenger)
    super.init()
    let arguments = Array(CommandLine.arguments.dropFirst().prefix(64))
    if !arguments.isEmpty {
      enqueue(arguments)
    }
    activation.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      switch call.method {
      case "ready", "takePending":
        ready = true
        let batch = pending
        pending.removeAll()
        result(batch)
      case "closing":
        closing = true
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    files.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      switch call.method {
      case "remember":
        guard let path = call.arguments as? String else { return result(false) }
        result(remember(URL(fileURLWithPath: path, isDirectory: true)))
      case "restore":
        restoreFolders()
        result(nil)
      case "retain":
        guard let roots = call.arguments as? [String] else { return result(nil) }
        let keep = Set(roots)
        let retained = bookmarks.filter { keep.contains($0.key) }
        UserDefaults.standard.set(retained, forKey: bookmarkKey)
        for path in Array(scopes.keys) where !keep.contains(path) {
          scopes.removeValue(forKey: path)?.stopAccessingSecurityScopedResource()
        }
        result(nil)
      case "reveal", "open":
        guard let path = call.arguments as? String else { return result(false) }
        let url = URL(fileURLWithPath: path)
        if call.method == "reveal" {
          NSWorkspace.shared.activateFileViewerSelecting([url])
          result(true)
        } else {
          result(NSWorkspace.shared.open(url))
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func enqueue(_ paths: [String]) {
    if closing || paths.isEmpty || pending.count >= 32 { return }
    pending.append(["arguments": paths, "workingDirectory": FileManager.default.currentDirectoryPath])
    if ready { activation.invokeMethod("pending", arguments: nil) }
  }

  @objc(handleOpenURLs:)
  func handleOpenURLs(_ urls: [URL]) -> Bool {
    let paths = urls.filter(\.isFileURL).prefix(64).map(\.path)
    guard !paths.isEmpty && !closing else { return false }
    enqueue(paths)
    return true
  }

  private var bookmarks: [String: Data] {
    UserDefaults.standard.dictionary(forKey: bookmarkKey) as? [String: Data] ?? [:]
  }

  private func remember(_ url: URL) -> Bool {
    guard let data = try? url.bookmarkData(options: .withSecurityScope,
        includingResourceValuesForKeys: nil, relativeTo: nil) else { return false }
    var saved = bookmarks
    saved[url.path] = data
    UserDefaults.standard.set(saved, forKey: bookmarkKey)
    return true
  }

  private func restoreFolders() {
    for (path, data) in bookmarks where scopes[path] == nil {
      var stale = false
      guard let url = try? URL(resolvingBookmarkData: data,
          options: [.withSecurityScope, .withoutUI, .withoutMounting],
          relativeTo: nil, bookmarkDataIsStale: &stale),
          url.path == path, url.startAccessingSecurityScopedResource() else { continue }
      scopes[path] = url
      if stale { _ = remember(url) }
    }
  }

  deinit {
    for url in scopes.values { url.stopAccessingSecurityScopedResource() }
  }
}
