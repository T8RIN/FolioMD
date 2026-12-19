import Foundation

#if canImport(Cocoa)
  import Cocoa
  let app = NSApplication.shared
  func tr(_ key: String) -> String { key }
#endif

let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
let nested = root.appendingPathComponent("Notes", isDirectory: true)
try fm.createDirectory(at: nested, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: root) }
for name in [
  "10.md", "2.MD", "a.markdown", "b.mdown", "c.txt", ".private.md", "icon.png", "Notes/2.MD",
] {
  try Data().write(to: root.appendingPathComponent(name))
}
try fm.createSymbolicLink(at: nested.appendingPathComponent("loop"), withDestinationURL: root)
let withoutSlash = URL(fileURLWithPath: root.path, isDirectory: false)
precondition(withoutSlash.folioFileURL.hasDirectoryPath)
let folder = FolderItem(root)
try folder.refresh()
let children = folder.children!
precondition(
  children.map { $0.url.lastPathComponent } == [
    "Notes", "2.MD", "10.md", "a.markdown", "b.mdown", "c.txt",
  ])
precondition(children[0].isFolder && children[0].children == nil)
try children[0].refresh()
precondition(children[0].children?.count == 1)

#if canImport(Cocoa)
  let pasteboard = NSPasteboard.withUniqueName()
  defer { pasteboard.releaseGlobally() }
  pasteboard.writeObjects([withoutSlash as NSURL, root.appendingPathComponent("icon.png") as NSURL])
  let dropped = FileDropView.urls(from: pasteboard)
  precondition(dropped.count == 1 && dropped[0].hasDirectoryPath)
  let browser = FolderBrowser(frame: NSRect(x: 0, y: 0, width: 240, height: 480))
  let tree = browser.documentView as! NSOutlineView
  try browser.add(root)
  try browser.add(root)
  precondition(tree.numberOfRows == 7)
  tree.expandItem(tree.item(atRow: 1))
  precondition(tree.numberOfRows == 8)
  var opened: URL?
  browser.onOpen = { opened = $0 }
  tree.selectRowIndexes(IndexSet(integer: 2), byExtendingSelection: false)
  tree.sendAction(tree.action, to: tree.target)
  let expected = nested.appendingPathComponent("2.MD")
  precondition(opened?.resolvingSymlinksInPath().path == expected.resolvingSymlinksInPath().path,
    "Expected \(expected), got \(String(describing: opened)), selected row \(tree.selectedRow)")
  let row = tree.view(atColumn: 0, row: 0, makeIfNecessary: true) as! NSStackView
  let close = row.arrangedSubviews.last as! NSButton
  close.performClick(nil)
  precondition(browser.isEmpty && tree.numberOfRows == 0)
#endif
