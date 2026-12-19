import Cocoa

final class FolderBrowser: NSScrollView, NSOutlineViewDataSource, NSOutlineViewDelegate {
  private let tree = NSOutlineView()
  private var roots = [FolderItem]()
  var isEmpty: Bool { roots.isEmpty }
  var onOpen: ((URL) -> Void)?
  var onClose: (() -> Void)?

  override init(frame: NSRect) {
    super.init(frame: frame)
    drawsBackground = false
    hasVerticalScroller = true
    autohidesScrollers = true
    let column = NSTableColumn(identifier: .init("Folder"))
    tree.addTableColumn(column)
    tree.outlineTableColumn = column
    tree.headerView = nil
    tree.style = .inset
    tree.rowHeight = 28
    tree.backgroundColor = .clear
    tree.dataSource = self
    tree.delegate = self
    tree.target = self
    tree.action = #selector(openItem)
    tree.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
    documentView = tree
    tree.sizeLastColumnToFit()
  }

  required init?(coder: NSCoder) { fatalError() }

  func add(_ url: URL) throws {
    let root = roots.first { $0.url == url } ?? FolderItem(url)
    try root.refresh()
    if !roots.contains(root) { roots.append(root) }
    tree.reloadData()
    tree.expandItem(root)
    tree.scrollRowToVisible(tree.row(forItem: root))
  }

  @objc private func closeRoot(_ sender: NSButton) {
    let row = tree.row(for: sender)
    guard row >= 0, let root = tree.item(atRow: row) as? FolderItem else { return }
    roots.removeAll { $0 === root }
    tree.reloadData()
    onClose?()
  }

  @objc private func openItem() {
    let row = tree.clickedRow >= 0 ? tree.clickedRow : tree.selectedRow
    guard row >= 0, let item = tree.item(atRow: row) as? FolderItem else { return }
    if !item.isFolder {
      onOpen?(item.url)
    } else if tree.isItemExpanded(item) {
      tree.collapseItem(item)
    } else {
      tree.expandItem(item)
    }
  }

  func outlineView(_ outlineView: NSOutlineView, shouldExpandItem item: Any) -> Bool {
    guard let folder = item as? FolderItem else { return false }
    do {
      if folder.children == nil { try folder.refresh() }
      return true
    } catch {
      app.presentError(error)
      return false
    }
  }

  func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
    guard let folder = item as? FolderItem else { return roots.count }
    return folder.children?.count ?? 0
  }

  func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
    if let folder = item as? FolderItem { return folder.children![index] }
    return roots[index]
  }

  func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
    (item as? FolderItem)?.isFolder == true
  }

  func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any)
    -> NSView?
  {
    guard let node = item as? FolderItem else { return nil }
    let label = NSTextField(labelWithString: node.url.lastPathComponent)
    label.lineBreakMode = .byTruncatingMiddle
    label.toolTip = node.url.path
    let icon = NSImageView()
    icon.image = NSImage(systemSymbolName: node.isFolder ? "folder" : "doc", accessibilityDescription: nil)
    icon.contentTintColor = node.isFolder ? .controlAccentColor : .secondaryLabelColor
    let row = NSStackView(views: [icon, label])
    row.spacing = 5
    if roots.contains(node) {
      label.font = .boldSystemFont(ofSize: 13)
      let close = NSButton(
        image: NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: tr("Close Folder"))!,
        target: self, action: #selector(closeRoot(_:)))
      close.toolTip = tr("Close Folder")
      close.isBordered = false
      close.contentTintColor = .secondaryLabelColor
      row.addArrangedSubview(close)
    }
    return row
  }
}
