import Cocoa

final class FileDropView: NSView {
  var onDrop: (([URL]) -> Void)?

  static func urls(from pasteboard: NSPasteboard) -> [URL] {
    let items =
      pasteboard.readObjects(
        forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    return items.map { $0.folioFileURL }.filter {
      $0.hasDirectoryPath || FolderItem.extensions.contains($0.pathExtension.lowercased())
    }
  }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    Self.urls(from: sender.draggingPasteboard).isEmpty ? [] : .copy
  }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    let files = Self.urls(from: sender.draggingPasteboard)
    guard !files.isEmpty else { return false }
    onDrop?(files)
    return true
  }
}

// Let the window handle Finder drops while retaining native text dragging.
final class SourceTextView: NSTextView {
  private func fileDestination(_ sender: NSDraggingInfo) -> FileDropView? {
    guard sender.draggingPasteboard.availableType(from: [.fileURL]) != nil else { return nil }
    return window?.contentView as? FileDropView
  }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    fileDestination(sender)?.draggingEntered(sender) ?? super.draggingEntered(sender)
  }

  override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    fileDestination(sender)?.draggingEntered(sender) ?? super.draggingUpdated(sender)
  }

  override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
    fileDestination(sender) != nil || super.prepareForDragOperation(sender)
  }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    fileDestination(sender)?.performDragOperation(sender) ?? super.performDragOperation(sender)
  }
}
