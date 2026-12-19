import Cocoa

final class SidebarDivider: NSView {
  var resize: ((CGFloat) -> Void)?
  var horizontal = false
  private var start: CGFloat = 0

  override func resetCursorRects() {
    addCursorRect(bounds, cursor: horizontal ? .resizeUpDown : .resizeLeftRight)
  }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.separatorColor.setFill()
    if horizontal {
      NSRect(x: 0, y: bounds.midY, width: bounds.width, height: 1).fill()
    } else {
      NSRect(x: bounds.midX, y: 0, width: 1, height: bounds.height).fill()
    }
  }

  override func mouseDown(with event: NSEvent) {
    start =
      horizontal
      ? convert(event.locationInWindow, from: nil).y - bounds.midY
      : convert(event.locationInWindow, from: nil).x - bounds.midX
  }

  override func mouseDragged(with event: NSEvent) {
    let point = superview!.convert(event.locationInWindow, from: nil)
    resize?((horizontal ? point.y : point.x) - start)
  }
}

final class SidebarRow: NSTableRowView {
  override func drawSelection(in dirtyRect: NSRect) {
    let rect = bounds.insetBy(dx: 8, dy: 1)
    NSColor.controlAccentColor.withAlphaComponent(0.24).setFill()
    NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9).fill()
  }
}

final class FileList: NSTableView {
  var reorder: ((Int, Int) -> Void)?
  override func menu(for event: NSEvent) -> NSMenu? {
    let index = row(at: convert(event.locationInWindow, from: nil))
    guard let controller = delegate as? Folio, controller.docs.indices.contains(index) else {
      return nil
    }
    let document = controller.docs[index]
    let menu = NSMenu()
    func add(_ title: String, _ action: Selector, _ image: NSImage?) {
      let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
      item.target = controller
      item.representedObject = document
      item.image = image
    }
    if document.dirty { add(tr("Save"), #selector(Folio.saveClickedFile(_:)), .saveDocument) }
    add(
      tr("Close File"), #selector(Folio.closeClickedFile(_:)),
      NSImage(systemSymbolName: "xmark", accessibilityDescription: nil))
    return menu
  }

  private var pressedRow = -1
  private var moved = false

  override func mouseDown(with event: NSEvent) {
    pressedRow = row(at: convert(event.locationInWindow, from: nil))
    moved = false
  }

  override func mouseDragged(with event: NSEvent) {
    guard pressedRow >= 0 else { return }
    autoscroll(with: event)
    let point = convert(event.locationInWindow, from: nil)
    let target = row(at: point)
    let next = target < 0 ? (point.y < 0 ? 0 : numberOfRows - 1) : target
    guard next != pressedRow else { return }
    reorder?(pressedRow, next)
    pressedRow = next
    moved = true
  }

  override func mouseUp(with event: NSEvent) {
    if !moved && pressedRow >= 0 {
      selectRowIndexes(IndexSet(integer: pressedRow), byExtendingSelection: false)
    }
    pressedRow = -1
  }
}

extension Folio {
  func configureSidebar() {
    for view in [fileArea, contents, splitter] {
      view.translatesAutoresizingMaskIntoConstraints = false
      sidebar.addSubview(view)
      view.leftAnchor.constraint(equalTo: sidebar.leftAnchor).isActive = true
      view.rightAnchor.constraint(equalTo: sidebar.rightAnchor).isActive = true
    }
    for view in [files, browser] {
      view.translatesAutoresizingMaskIntoConstraints = false
      fileArea.addSubview(view)
      view.leadingAnchor.constraint(equalTo: fileArea.leadingAnchor).isActive = true
      view.trailingAnchor.constraint(equalTo: fileArea.trailingAnchor).isActive = true
    }
    browserHeight = browser.heightAnchor.constraint(equalToConstant: 0)
    openFilesHeight = files.heightAnchor.constraint(equalToConstant: 0)
    NSLayoutConstraint.activate([
      files.topAnchor.constraint(equalTo: fileArea.topAnchor),
      files.bottomAnchor.constraint(equalTo: browser.topAnchor),
      browser.bottomAnchor.constraint(equalTo: fileArea.bottomAnchor),
    ])
    browser.onOpen = { [weak self] url in self?.load([url]) }
    browser.onClose = { [weak self] in self?.updateSidebar() }
    contentsHeight = contents.heightAnchor.constraint(equalToConstant: 0)
    contentsHeight.priority = .defaultHigh
    filesCollapsed = fileArea.heightAnchor.constraint(equalToConstant: 0)
    filesMinimum = fileArea.heightAnchor.constraint(greaterThanOrEqualToConstant: 90)
    filesMinimum.priority = .init(999)
    NSLayoutConstraint.activate([
      fileArea.topAnchor.constraint(equalTo: sidebar.topAnchor),
      fileArea.bottomAnchor.constraint(equalTo: contents.topAnchor),
      contents.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor),
      contentsHeight, filesMinimum,
      splitter.centerYAnchor.constraint(equalTo: contents.topAnchor),
      splitter.heightAnchor.constraint(equalToConstant: 9),
    ])
    splitter.horizontal = true
    splitter.resize = { [weak self] value in
      guard let self else { return }
      let height = max(100, min(value, self.sidebar.bounds.height - 90))
      self.contentsHeight.constant = height
      UserDefaults.standard.set(height, forKey: "contentsHeight")
    }
    contents.onClose = { [weak self] in self?.toggleContents() }
    contents.onJump = { [weak self] target in self?.jump(target) }
  }

  @objc func toggleContents() {
    contentsVisible = !contentsVisible || sidebarHidden
    sidebarHidden = false
    UserDefaults.standard.set(contentsVisible, forKey: "contentsVisible")
    updateSidebar(animated: true)
    refreshContents()
  }

  @objc func toggleSidebar() {
    guard docs.count > 1 || !browser.isEmpty || contentsVisible else { return }
    sidebarHidden.toggle()
    updateSidebar(animated: true)
    if !sidebarHidden { refreshContents() }
  }

  func updateSidebar(animated: Bool = false) {
    let single = docs.count < 2 && browser.isEmpty
    let hidden = (single && !contentsVisible) || sidebarHidden
    sidebarButton.isEnabled = !single || contentsVisible
    let pinned = contentsVisible && !hidden
    contentsButton.image = NSImage(
      systemSymbolName: pinned ? "pin.fill" : "list.bullet.indent", accessibilityDescription: nil)
    contentsButton.contentTintColor = pinned ? .controlAccentColor : nil
    fileArea.isHidden = single
    browser.isHidden = browser.isEmpty
    files.isHidden = docs.count < 2
    openFilesHeight.isActive = false
    browserHeight.isActive = browser.isEmpty
    if !browser.isEmpty {
      openFilesHeight.constant = files.isHidden ? 0 : min(120, CGFloat(docs.count) * 40 + 8)
      openFilesHeight.isActive = true
    }
    if contentsVisible { contents.isHidden = false }
    splitter.isHidden = single || !contentsVisible
    contentsHeight.isActive = !single || !contentsVisible
    filesMinimum.constant = browser.isEmpty ? 90 : openFilesHeight.constant + 90
    filesMinimum.isActive = !single
    filesCollapsed.isActive = single && contentsVisible
    let preferred = UserDefaults.standard.object(forKey: "contentsHeight") as? CGFloat ?? 310
    let height = contentsVisible ? preferred : 0
    let targetWidth = hidden ? 0 : sidebarWidth
    if !hidden { sidebar.isHidden = false }
    divider.isHidden = hidden
    if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.2
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        width.animator().constant = targetWidth
        if !single { contentsHeight.animator().constant = height }
      } completionHandler: { [weak self] in
        guard let self else { return }
        self.sidebar.isHidden = self.sidebarHidden || (self.docs.count < 2 && self.browser.isEmpty && !self.contentsVisible)
        self.contents.isHidden = !self.contentsVisible
      }
    } else {
      width.constant = targetWidth
      contentsHeight.constant = height
      sidebar.isHidden = hidden
      contents.isHidden = !contentsVisible
    }
  }

  func moveFile(from: Int, to: Int) {
    guard docs.indices.contains(from), docs.indices.contains(to) else { return }
    selecting = true
    let moved = docs.remove(at: from)
    docs.insert(moved, at: to)
    list.moveRow(at: from, to: to)
    if let active = docs.firstIndex(where: { $0 === doc }) {
      list.selectRowIndexes(IndexSet(integer: active), byExtendingSelection: false)
    }
    selecting = false
  }
}
