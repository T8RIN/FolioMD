import Foundation

extension URL {
  // Finder can supply a directory URL without a trailing slash.
  var folioFileURL: URL {
    guard isFileURL, !hasDirectoryPath,
      (try? resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    else { return standardizedFileURL }
    return URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
  }
}

final class FolderItem: NSObject {
  static let extensions = ["md", "markdown", "mdown", "txt"]
  let url: URL
  let isFolder: Bool
  private(set) var children: [FolderItem]?

  init(_ url: URL, isFolder: Bool = true) {
    self.url = url
    self.isFolder = isFolder
  }

  func refresh() throws {
    let keys: Set<URLResourceKey> = [
      .isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .isPackageKey,
    ]
    let entries = try FileManager.default.contentsOfDirectory(
      at: url, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
    children = entries.compactMap { entry -> FolderItem? in
      guard let info = try? entry.resourceValues(forKeys: keys),
        info.isSymbolicLink != true, info.isPackage != true
      else { return nil }
      if info.isDirectory == true { return FolderItem(entry) }
      guard info.isRegularFile == true, Self.extensions.contains(entry.pathExtension.lowercased())
      else { return nil }
      return FolderItem(entry, isFolder: false)
    }.sorted {
      if $0.isFolder != $1.isFolder { return $0.isFolder }
      return $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent)
        == .orderedAscending
    }
  }
}
