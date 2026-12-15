import Cocoa
import WebKit

struct Heading {
  let title: String
  let level: Int
  let target: Int
  let passed: Bool

  init?(_ entry: [String: Any]) {
    guard let title = entry["title"] as? String, !title.isEmpty,
      let level = entry["level"] as? Int, let target = entry["target"] as? Int
    else { return nil }
    self.title = title
    self.level = level
    self.target = target
    passed = entry["passed"] as? Bool == true
  }
}

final class ContentsList: NSView, NSTableViewDataSource, NSTableViewDelegate {
  private let table = NSTableView()
  private let scroll = NSScrollView()
  private let title: NSButton
  private let close: NSButton
  var onClose: (() -> Void)?
  private var headings = [Heading]()
  var onJump: ((Int) -> Void)?

  override init(frame: NSRect) {
    title = NSButton(title: tr("Table of Contents"), target: nil, action: #selector(goToTop))
    title.isBordered = false
    title.contentTintColor = .secondaryLabelColor
    title.font = .systemFont(ofSize: 12, weight: .semibold)
    title.lineBreakMode = .byTruncatingTail
    title.alignment = .left
    close = NSButton(
      image: NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: nil)!,
      target: nil, action: #selector(dismiss))
    close.isBordered = false
    close.contentTintColor = .secondaryLabelColor
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = true
    title.target = self
    close.target = self
    addSubview(scroll)
    addSubview(title)
    addSubview(close)
    table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Heading")))
    table.headerView = nil
    table.style = .inset
    table.backgroundColor = .clear
    scroll.drawsBackground = false
    table.rowHeight = 28
    table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
    table.dataSource = self
    table.delegate = self
    table.target = self
    table.action = #selector(selectHeading)
    scroll.documentView = table
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    table.sizeLastColumnToFit()
  }

  required init?(coder: NSCoder) { nil }

  override func layout() {
    super.layout()
    title.frame = NSRect(x: 20, y: bounds.height - 36, width: max(0, bounds.width - 58), height: 32)
    close.frame = NSRect(x: bounds.width - 34, y: bounds.height - 32, width: 24, height: 24)
    scroll.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - 36))
  }

  @objc private func dismiss() { onClose?() }
  @objc private func goToTop() { onJump?(-1) }

  func clear() {
    headings = []
    table.deselectAll(nil)
    table.reloadData()
    scroll.contentView.scroll(to: .zero)
  }

  func display(_ entries: [Heading]) {
    headings = entries
    table.reloadData()
    follow(entries.last(where: { $0.passed })?.target ?? -1, force: true)
  }

  func follow(_ position: Int, force: Bool = false) {
    var low = 0
    var high = headings.count
    while low < high {
      let mid = (low + high) / 2
      if headings[mid].target <= position { low = mid + 1 } else { high = mid }
    }
    let row = low - 1
    guard force || table.selectedRow != row else { return }
    if row >= 0 {
      table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
      table.scrollRowToVisible(row)
    } else {
      table.deselectAll(nil)
    }
  }

  func numberOfRows(in tableView: NSTableView) -> Int { headings.count }

  func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
    SidebarRow()
  }

  func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
    let label = NSTextField(
      labelWithString: headings[row].title)
    label.lineBreakMode = .byTruncatingTail
    label.toolTip = label.stringValue
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    let level = headings[row].level
    label.font = .systemFont(ofSize: 13, weight: level <= 1 ? .semibold : .regular)
    let stack = NSStackView(views: [label])
    stack.edgeInsets = NSEdgeInsets(
      top: 0, left: 6 + CGFloat(max(0, level - 1)) * 12, bottom: 0, right: 4)
    return stack
  }

  @objc private func selectHeading() {
    let row = table.selectedRow
    guard row >= 0 else { return }
    onJump?(headings[row].target)
  }
}

extension Folio {
  func refreshContents() {
    pendingOutline?.cancel()
    guard contentsVisible, !sidebarHidden else { return }
    readOutline { [weak self] headings in self?.contents.display(headings) }
  }

  @objc func showContents() {
    readOutline { [weak self] headings in
      guard let self, let document = self.doc else { return }
      let menu = NSMenu()
      func add(_ title: String, _ target: Int) -> NSMenuItem {
        let item = menu.addItem(
          withTitle: title, action: #selector(self.jumpToSection(_:)), keyEquivalent: "")
        item.target = self
        item.tag = target
        return item
      }
      let pin = menu.addItem(
        withTitle: tr("Show in Sidebar"), action: #selector(self.toggleContents), keyEquivalent: "")
      pin.target = self
      pin.image = NSImage(systemSymbolName: "pin", accessibilityDescription: nil)
      pin.state = self.contentsVisible && !self.sidebarHidden ? .on : .off
      menu.addItem(.separator())
      var current = add(document.title, -1)
      if !headings.isEmpty { menu.addItem(.separator()) }
      for heading in headings {
        let title = heading.title
        let item = add(title.count > 85 ? String(title.prefix(84)) + "…" : title, heading.target)
        item.indentationLevel = heading.level - 1
        if heading.passed { current = item }
      }
      current.state = .on
      menu.popUp(
        positioning: nil, at: NSPoint(x: 0, y: self.contentsButton.bounds.maxY + 4),
        in: self.contentsButton)
    }
  }

  private var visibleSourceOffset: Int {
    let rect = text.visibleRect
    if rect.minY > 0 && rect.maxY >= text.bounds.maxY - 1 { return text.string.utf16.count }
    return text.characterIndexForInsertion(
      at: NSPoint(x: text.textContainerOrigin.x, y: sourceOffset.y + 36))
  }

  func syncPreview() {
    let height =
      text.bounds.height - editor.contentView.bounds.height + editor.contentInsets.top
      + editor.contentInsets.bottom
    guard height > 0 else { return }
    let progress = min(1, max(0, sourceOffset.y / height))
    web.callAsyncJavaScript(
      "scrollTo(0, progress * (document.documentElement.scrollHeight - innerHeight))",
      arguments: ["progress": progress], in: nil, in: .page)
  }

  @objc func editorScrolled() {
    if doc?.mode == .split && ready { syncPreview() }
    guard doc?.editing == true, contentsVisible, !sidebarHidden else { return }
    contents.follow(visibleSourceOffset)
  }

  private func readOutline(_ completion: @escaping ([Heading]) -> Void) {
    guard ready, let document = doc else { return }
    let editing = document.editing
    let source = document.source
    var args: [String: Any] = ["source": NSNull(), "cursor": 0]
    if editing {
      args["source"] = source
      args["cursor"] = visibleSourceOffset
    }
    web.callAsyncJavaScript(
      "return window.outline(source,cursor)", arguments: args, in: nil, in: .page
    ) { [weak self] result in
      guard let self, self.doc === document, document.editing == editing, document.source == source,
        case .success(let value) = result, let entries = value as? [[String: Any]]
      else { return }
      completion(entries.compactMap(Heading.init))
    }
  }

  @objc func jumpToSection(_ item: NSMenuItem) { jump(item.tag) }

  func jump(_ target: Int) {
    if doc?.editing == true {
      let range = NSRange(location: min(text.string.utf16.count, max(0, target)), length: 0)
      window.makeFirstResponder(text)
      text.setSelectedRange(range)
      text.scrollRangeToVisible(range)
      if let layout = text.layoutManager, let container = text.textContainer {
        let rect = layout.boundingRect(
          forGlyphRange: layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil),
          in: container)
        sourceOffset = NSPoint(x: 0, y: max(0, rect.minY + text.textContainerOrigin.y - 24))
      }
      contents.follow(target)
    } else {
      web.callAsyncJavaScript(
        "window.jumpTo(index)", arguments: ["index": target], in: nil, in: .page)
    }
  }
}
