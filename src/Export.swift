import Cocoa
import UniformTypeIdentifiers
import WebKit

struct ImageRange: Decodable {
  let from, to: Int
  let path, prefix, suffix: String
}

enum MarkdownExport {
  static func data(_ source: String, images: [ImageRange], directory: URL?) throws -> Data {
    let text = source as NSString
    var output = Data()
    var offset = 0
    for image in images {
      guard image.from >= offset, image.to >= image.from, image.to <= text.length else {
        throw CocoaError(.fileReadCorruptFile)
      }
      let range = NSRange(location: offset, length: image.from - offset)
      output.append(contentsOf: text.substring(with: range).utf8)
      let path = String(image.path.prefix { $0 != "?" && $0 != "#" })
      guard let root = directory?.resolvingSymlinksInPath(),
        let decoded = path.removingPercentEncoding, !decoded.hasPrefix("/")
      else {
        throw CocoaError(.fileReadNoSuchFile, userInfo: [NSFilePathErrorKey: path])
      }
      let file = root.appendingPathComponent(decoded).standardizedFileURL.resolvingSymlinksInPath()
      guard file.path.hasPrefix(root.path + "/"),
        let type = UTType(filenameExtension: file.pathExtension),
        type.conforms(to: .image), let mime = type.preferredMIMEType,
        try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
      else { throw CocoaError(.fileReadNoPermission, userInfo: [NSFilePathErrorKey: path]) }
      let bytes = try Data(contentsOf: file)
      guard !bytes.isEmpty else {
        throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: path])
      }
      output.append(contentsOf: (image.prefix + "data:" + mime + ";base64,").utf8)
      output.append(bytes.base64EncodedData())
      output.append(contentsOf: image.suffix.utf8)
      offset = image.to
    }
    output.append(contentsOf: text.substring(from: offset).utf8)
    return output
  }
}

extension Folio {
  @objc func exportMarkdown() {
    guard let doc else { return }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
    panel.nameFieldStringValue = (doc.title as NSString).deletingPathExtension + "-embedded.md"
    panel.directoryURL = doc.url?.deletingLastPathComponent()
    guard panel.runModal() == .OK, let target = panel.url else { return }
    let path = target.resolvingSymlinksInPath().path
    guard !docs.contains(where: {
      $0.url?.resolvingSymlinksInPath().path.caseInsensitiveCompare(path) == .orderedSame
    }) else {
      let alert = NSAlert()
      alert.messageText = tr("This file is already open. Choose another name.")
      alert.runModal()
      return
    }
    let source = doc.source
    let directory = doc.url?.deletingLastPathComponent()
    Task { @MainActor in
      do {
        let data = try await embeddedMarkdown(source, directory: directory)
        try data.write(to: target, options: .atomic)
      } catch {
        app.presentError(error)
      }
    }
  }

  @MainActor func embeddedMarkdown(_ source: String, directory: URL?) async throws -> Data {
    let result: Any? = try await withCheckedThrowingContinuation { continuation in
      web.callAsyncJavaScript(
        "return window.imageRanges(source)", arguments: ["source": source], in: nil, in: .page
      ) { continuation.resume(with: $0) }
    }
    let json = try JSONSerialization.data(withJSONObject: result ?? [])
    let ranges = try JSONDecoder().decode([ImageRange].self, from: json)
    return try await Task.detached(priority: .userInitiated) {
      try MarkdownExport.data(source, images: ranges, directory: directory)
    }.value
  }
}
