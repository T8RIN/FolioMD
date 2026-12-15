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

final class ContentsList: NSScrollView, NSTableViewDataSource, NSTableViewDelegate {
  private let table = NSTableView()
  private var headings = [Heading]()
  var onJump: ((Int) -> Void)?

  override init(frame: NSRect) {
    super.init(frame: frame)
    table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Heading")))
    table.headerView = nil
    table.style = .sourceList
    table.rowHeight = 28
    table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
    table.dataSource = self
    table.delegate = self
    table.target = self
    table.action = #selector(selectHeading)
    documentView = table
    hasVerticalScroller = true
    autohidesScrollers = true
    table.sizeLastColumnToFit()
  }

  required init?(coder: NSCoder) { nil }

  func clear() {
    headings = []
    table.deselectAll(nil)
    table.reloadData()
    contentView.scroll(to: .zero)
  }

  func display(_ entries: [Heading]) {
    headings = entries
    table.reloadData()
    if let row = headings.lastIndex(where: { $0.passed }) {
      table.selectRowIndexes(IndexSet(integer: row + 1), byExtendingSelection: false)
    } else {
      table.deselectAll(nil)
    }
  }

  func numberOfRows(in tableView: NSTableView) -> Int { headings.count + 1 }

  func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
    let label = NSTextField(
      labelWithString: row == 0 ? tr("Table of Contents") : headings[row - 1].title)
    label.lineBreakMode = .byTruncatingTail
    label.toolTip = label.stringValue
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    let level = row == 0 ? 0 : headings[row - 1].level
    label.font = .systemFont(ofSize: row == 0 ? 12 : 13, weight: level <= 1 ? .semibold : .regular)
    if row == 0 { label.textColor = .secondaryLabelColor }
    let stack = NSStackView(views: [label])
    stack.edgeInsets = NSEdgeInsets(
      top: 0, left: 6 + CGFloat(max(0, level - 1)) * 12, bottom: 0, right: 4)
    return stack
  }

  @objc private func selectHeading() {
    let row = table.selectedRow
    guard row >= 0 else { return }
    onJump?(row == 0 ? -1 : headings[row - 1].target)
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

  private func readOutline(_ completion: @escaping ([Heading]) -> Void) {
    guard ready, let document = doc else { return }
    let editing = document.editing
    let source = document.source
    var args: [String: Any] = ["source": NSNull(), "cursor": 0]
    if editing {
      args["source"] = source
      args["cursor"] = text.selectedRange().location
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
      text.centerSelectionInVisibleArea(nil)
    } else {
      web.callAsyncJavaScript(
        "window.jumpTo(index)", arguments: ["index": target], in: nil, in: .page)
    }
  }
}
