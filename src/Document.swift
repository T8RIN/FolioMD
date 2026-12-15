import Cocoa
import UniformTypeIdentifiers
import WebKit

final class Document {
  let id = UUID().uuidString
  var url: URL?
  var source: String
  var saved: String
  var original: Data?
  enum Mode { case reading, source, split }
  var mode: Mode
  var editing: Bool { mode != .reading }
  var cursor = NSRange(location: 0, length: 0)
  var offset = NSPoint.zero
  let undo = UndoManager()
  var title: String { url?.lastPathComponent ?? (tr("Untitled") + ".md") }
  var dirty: Bool { saved != source }

  init(_ url: URL? = nil) throws {
    self.url = url
    let data = try url.map { try Data(contentsOf: $0) }
    original = data
    guard let text = String(data: data ?? Data(), encoding: .utf8) else {
      throw CocoaError(.fileReadInapplicableStringEncoding)
    }
    source = text
    saved = text
    mode = url == nil ? .source : .reading
  }

  func write(to target: URL) throws {
    let data = Data(source.utf8)
    try data.write(to: target, options: .atomic)
    original = data
    saved = source
    url = target
  }
}

final class Images: NSObject, WKURLSchemeHandler {
  var directory: URL?
  func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
    guard let root = directory?.resolvingSymlinksInPath(), let url = task.request.url else {
      task.didFailWithError(URLError(.fileDoesNotExist))
      return
    }
    let file = root.appendingPathComponent(url.path).standardizedFileURL.resolvingSymlinksInPath()
    guard file.path.hasPrefix(root.path + "/"),
      let type = UTType(filenameExtension: file.pathExtension), type.conforms(to: .image),
      let data = try? Data(contentsOf: file)
    else {
      task.didFailWithError(URLError(.fileDoesNotExist))
      return
    }
    task.didReceive(
      URLResponse(
        url: url, mimeType: type.preferredMIMEType, expectedContentLength: data.count,
        textEncodingName: nil))
    task.didReceive(data)
    task.didFinish()
  }
  func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}
