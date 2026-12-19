import Cocoa
import UniformTypeIdentifiers
import WebKit

let app = NSApplication.shared
let controller = Folio()
app.delegate = controller
app.setActivationPolicy(.regular)
app.run()

final class Folio: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTableViewDataSource,
  NSTableViewDelegate, NSTextViewDelegate, WKNavigationDelegate, WKScriptMessageHandler
{
  let window = DocumentWindow(
    contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760),
    styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
    backing: .buffered, defer: false)
  let list = FileList()
  let divider = SidebarDivider()
  let openButton = NSButton()
  let sidebarButton = NSButton()
  var sidebarHidden = false
  var sidebarWidth: CGFloat = max(
    150, min(400, UserDefaults.standard.object(forKey: "sidebarWidth") as? CGFloat ?? 230))
  let sidebar = NSVisualEffectView()
  lazy var formattingBar = makeFormattingBar()
  let fileArea = NSView()
  let browser = FolderBrowser()
  let files = NSScrollView()
  var browserHeight: NSLayoutConstraint!
  var openFilesHeight: NSLayoutConstraint!
  let contents = ContentsList()
  let splitter = SidebarDivider()
  var contentsHeight: NSLayoutConstraint!
  var filesCollapsed: NSLayoutConstraint!
  var filesMinimum: NSLayoutConstraint!
  var contentsVisible = UserDefaults.standard.bool(forKey: "contentsVisible")
  var pendingOutline: DispatchWorkItem?
  let backdrop = NSVisualEffectView()
  let editor = SourceTextView.scrollableTextView()
  var text: NSTextView { editor.documentView as! NSTextView }
  let reading = ModeButton(title: tr("Reading"), target: nil, action: nil)
  let source = ModeButton(title: tr("Source code"), target: nil, action: nil)
  let split = ModeButton()
  let resetZoom = NSButton()
  let previewDivider = SidebarDivider()
  var pendingPreview: DispatchWorkItem?
  var singlePane = [NSLayoutConstraint]()
  var splitPanes = [NSLayoutConstraint]()
  let contentsButton = NSButton()
  let saveButton = NSButton()
  let status = WordCountLabel(labelWithString: "")
  let images = Images()
  var web: WKWebView!
  var ready = false
  var docs = [Document]()
  var doc: Document?
  lazy var width = sidebar.widthAnchor.constraint(equalToConstant: 0)
  var zoom: CGFloat = 1
  var selecting = false

  func applicationWillFinishLaunching(_ notification: Notification) {
    menus()
    window.delegate = self
    window.toolbarStyle = .unified
    window.titlebarAppearsTransparent = true
    window.titlebarSeparatorStyle = .none
    window.isReleasedWhenClosed = false
    window.minSize = NSSize(width: 680, height: 440)
    window.center()
    window.setFrameAutosaveName("Folio")
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.setURLSchemeHandler(images, forURLScheme: "folio-image")
    for name in ["copyCode", "link", "section"] {
      config.userContentController.add(self, name: name)
    }
    web = WKWebView(frame: .zero, configuration: config)
    web.navigationDelegate = self
    web.setValue(false, forKey: "drawsBackground")
    let page = Bundle.main.url(forResource: "index", withExtension: "html")!
    web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("File"))
    list.addTableColumn(column)
    list.reorder = { [weak self] from, to in self?.moveFile(from: from, to: to) }
    list.headerView = nil
    list.rowHeight = 36
    sidebar.material = .sidebar
    sidebar.blendingMode = .behindWindow
    list.style = .inset
    list.backgroundColor = .clear
    files.drawsBackground = false
    list.dataSource = self
    list.delegate = self
    list.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
    files.documentView = list
    files.hasVerticalScroller = true
    files.autohidesScrollers = true
    list.sizeLastColumnToFit()
    configureSidebar()
    editor.automaticallyAdjustsContentInsets = false
    text.isRichText = false
    text.allowsUndo = true
    text.isAutomaticQuoteSubstitutionEnabled = false
    text.isAutomaticDashSubstitutionEnabled = false
    text.isAutomaticTextReplacementEnabled = false
    text.isAutomaticSpellingCorrectionEnabled = false
    text.isAutomaticLinkDetectionEnabled = false
    text.isIncrementalSearchingEnabled = true
    text.usesFindBar = true
    text.delegate = self
    editor.contentView.postsBoundsChangedNotifications = true
    NotificationCenter.default.addObserver(
      self, selector: #selector(editorScrolled),
      name: NSView.boundsDidChangeNotification, object: editor.contentView)
    text.textContainerInset = NSSize(width: 24, height: 24)
    status.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    status.textColor = .secondaryLabelColor
    resetZoom.target = self
    resetZoom.action = #selector(restoreZoom)
    resetZoom.toolTip = tr("Actual Size") + "  ⌘0"
    split.image = NSImage(systemSymbolName: "rectangle.split.2x1", accessibilityDescription: nil)
    split.toolTip = tr("Source code") + " + " + tr("Reading")
    for button in [reading, source, split] {
      button.target = self
      button.action = #selector(selectMode)
      button.isBordered = false
      button.font = .systemFont(ofSize: 13, weight: .medium)
      button.heightAnchor.constraint(equalToConstant: 28).isActive = true
      button.widthAnchor.constraint(
        equalToConstant: button === split ? 38 : button.intrinsicContentSize.width + 20
      )
      .isActive = true
    }
    openButton.image = NSImage(systemSymbolName: "folder.badge.plus", accessibilityDescription: nil)
    openButton.target = self
    openButton.action = #selector(openFiles)
    openButton.toolTip = tr("Open") + "  ⌘O"
    saveButton.image = .saveDocument
    saveButton.target = self
    saveButton.action = #selector(save)
    saveButton.toolTip = tr("Save") + "  ⌘S"
    sidebarButton.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: nil)
    sidebarButton.target = self
    sidebarButton.action = #selector(toggleSidebar)
    sidebarButton.toolTip = tr("Toggle Sidebar") + "  ⌃⌘S"
    contentsButton.image = NSImage(
      systemSymbolName: "list.bullet.indent", accessibilityDescription: nil)
    contentsButton.target = self
    contentsButton.action = #selector(showContents)
    contentsButton.toolTip = tr("Table of Contents") + "  ⇧⌘O"
    let toolbar = NSToolbar(identifier: "Document")
    toolbar.displayMode = .iconOnly
    toolbar.delegate = self
    window.toolbar = toolbar
    let root = FileDropView(frame: window.contentView!.frame)
    window.contentView = root
    root.registerForDraggedTypes([.fileURL])
    root.onDrop = { [weak self] urls in self?.load(urls) }
    web.unregisterDraggedTypes()
    let layout = window.contentLayoutGuide as! NSLayoutGuide
    backdrop.postsFrameChangedNotifications = true
    NotificationCenter.default.addObserver(
      self, selector: #selector(updateToolbarInset), name: NSView.frameDidChangeNotification,
      object: backdrop)
    backdrop.material = .titlebar
    backdrop.blendingMode = .withinWindow
    let border = NSBox()
    border.boxType = .custom
    border.borderWidth = 0
    border.fillColor = .labelColor.withAlphaComponent(0.16)
    for v in [
      sidebar, editor, web!, previewDivider, backdrop, border, divider, formattingBar,
    ] {
      v.translatesAutoresizingMaskIntoConstraints = false
      root.addSubview(v)
    }
    divider.resize = { [weak self] value in
      guard let self else { return }
      self.sidebarWidth = min(400, max(150, value))
      UserDefaults.standard.set(self.sidebarWidth, forKey: "sidebarWidth")
      self.updateSidebar()
    }
    let balance = editor.widthAnchor.constraint(equalTo: web.widthAnchor)
    balance.priority = .defaultHigh
    singlePane = [
      editor.rightAnchor.constraint(equalTo: root.rightAnchor),
      web.leftAnchor.constraint(equalTo: sidebar.rightAnchor),
    ]
    splitPanes = [
      editor.rightAnchor.constraint(equalTo: web.leftAnchor), balance,
      editor.widthAnchor.constraint(greaterThanOrEqualToConstant: 300),
      web.widthAnchor.constraint(greaterThanOrEqualToConstant: 220),
    ]
    width.priority = .init(999)
    previewDivider.resize = { [weak self] x in
      guard let self else { return }
      let left = self.sidebar.frame.maxX
      let right = self.editor.frame.width + self.web.frame.width + left
      let position = min(right - 220, max(left + 300, x))
      balance.constant = 2 * position - left - right
    }
    NSLayoutConstraint.activate([
      backdrop.topAnchor.constraint(equalTo: root.topAnchor),
      backdrop.bottomAnchor.constraint(equalTo: layout.topAnchor),
      backdrop.leftAnchor.constraint(equalTo: root.leftAnchor),
      backdrop.rightAnchor.constraint(equalTo: root.rightAnchor),
      border.topAnchor.constraint(equalTo: backdrop.bottomAnchor),
      border.leftAnchor.constraint(equalTo: backdrop.leftAnchor),
      border.rightAnchor.constraint(equalTo: backdrop.rightAnchor),
      border.heightAnchor.constraint(equalToConstant: 1),
      editor.leftAnchor.constraint(equalTo: sidebar.rightAnchor),
      web.rightAnchor.constraint(equalTo: root.rightAnchor),
      previewDivider.centerXAnchor.constraint(equalTo: web.leftAnchor),
      previewDivider.widthAnchor.constraint(equalToConstant: 9),
      previewDivider.topAnchor.constraint(equalTo: layout.topAnchor),
      previewDivider.bottomAnchor.constraint(equalTo: editor.bottomAnchor),
      formattingBar.centerXAnchor.constraint(equalTo: editor.centerXAnchor),
      formattingBar.bottomAnchor.constraint(equalTo: editor.bottomAnchor, constant: -10),
      formattingBar.widthAnchor.constraint(lessThanOrEqualTo: editor.widthAnchor, constant: -12),
      formattingBar.heightAnchor.constraint(equalToConstant: 42),
      divider.centerXAnchor.constraint(equalTo: sidebar.rightAnchor),
      divider.widthAnchor.constraint(equalToConstant: 9),
      divider.topAnchor.constraint(equalTo: sidebar.topAnchor),
      divider.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor),
      sidebar.leftAnchor.constraint(equalTo: root.leftAnchor),
      sidebar.topAnchor.constraint(equalTo: layout.topAnchor),
      sidebar.bottomAnchor.constraint(equalTo: root.bottomAnchor), width,
    ])
    for v in [editor, web!] {
      NSLayoutConstraint.activate([
        v.topAnchor.constraint(equalTo: root.topAnchor),
        v.bottomAnchor.constraint(equalTo: root.bottomAnchor),
      ])
    }
  }

  @objc func updateToolbarInset() {
    let height = backdrop.bounds.height
    if editor.contentInsets.top != height || editor.contentInsets.bottom != 60 {
      let offset = sourceOffset
      editor.contentInsets = NSEdgeInsets(top: height, left: 0, bottom: 60, right: 0)
      sourceOffset = offset
    }
    guard ready else { return }
    web.callAsyncJavaScript(
      "window.setToolbarInset(height)", arguments: ["height": height / zoom], in: nil, in: .page)
  }

  var sourceOffset: NSPoint {
    get { NSPoint(x: 0, y: max(0, editor.contentView.bounds.minY + editor.contentInsets.top)) }
    set { text.scroll(NSPoint(x: 0, y: newValue.y - editor.contentInsets.top)) }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSEvent.addLocalMonitorForEvents(matching: [.magnify, .scrollWheel]) { [weak self] event in
      guard let self, event.window === self.window else { return event }
      let overText = !self.editor.isHidden && self.editor.frame.contains(event.locationInWindow)
      let overPage = !self.web.isHidden && self.web.frame.contains(event.locationInWindow)
      guard overText || overPage else { return event }
      return self.handleZoom(event) ? nil : event
    }
    if docs.isEmpty { newFile() }
    window.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
  }

  func application(_ sender: NSApplication, open urls: [URL]) {
    load(urls)
    window.makeKeyAndOrderFront(nil)
  }

  func load(_ urls: [URL]) {
    var first: Document?
    for url in urls.map({ $0.standardizedFileURL }) where url.isFileURL {
      do {
        if url.hasDirectoryPath {
          try browser.add(url)
          sidebarHidden = false
          updateSidebar()
          continue
        }
        let d: Document
        if let existing = docs.first(where: { $0.url == url }) {
          d = existing
        } else {
          d = try Document(url)
          docs.append(d)
          NSDocumentController.shared.noteNewRecentDocumentURL(url)
        }
        if first == nil { first = d }
      } catch { app.presentError(error) }
    }
    if let first {
      if let d = doc, d.url == nil && !d.dirty { docs.removeAll { $0 === d } }
      show(first)
    }
  }

  func show(_ d: Document) {
    if let old = doc, old !== d, old.editing {
      old.cursor = text.selectedRange()
      old.offset = sourceOffset
      text.breakUndoCoalescing()
    }
    pendingPreview?.cancel()
    contents.clear()
    doc = d
    selecting = true
    updateSidebar()
    list.reloadData()
    if let i = docs.firstIndex(where: { $0 === d }) {
      list.selectRowIndexes(IndexSet(integer: i), byExtendingSelection: false)
      list.scrollRowToVisible(i)
    }
    selecting = false
    reading.state = d.editing ? .off : .on
    source.state = d.mode == .source ? .on : .off
    let together = d.mode == .split
    split.state = together ? .on : .off
    previewDivider.isHidden = !together
    NSLayoutConstraint.deactivate(together ? singlePane : splitPanes)
    NSLayoutConstraint.activate(together ? splitPanes : singlePane)
    if d.editing && editor.isHidden && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      formattingBar.alphaValue = 0
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.18
        formattingBar.animator().alphaValue = 1
      }
    }
    formattingBar.isHidden = !d.editing
    editor.isHidden = !d.editing
    web.isHidden = d.mode == .source
    window.contentView?.layoutSubtreeIfNeeded()
    if d.editing {
      text.string = d.source
      text.font = .monospacedSystemFont(ofSize: 15 * zoom, weight: .regular)
      text.setSelectedRange(d.cursor)
      sourceOffset = d.offset
      window.makeFirstResponder(text)
      refreshContents()
    } else {
      window.makeFirstResponder(web)
    }
    if !web.isHidden {
      images.directory = d.url?.deletingLastPathComponent()
      render()
    }
    update()
  }

  func render() {
    guard ready, let d = doc, !web.isHidden else { return }
    web.callAsyncJavaScript(
      "return window.render(source,id,labels)",
      arguments: ["source": d.source, "id": d.id, "labels": [tr("Copy"), tr("Copied")]], in: nil,
      in: .page
    ) { result in
      if case .failure(let error) = result { app.presentError(error) }
      guard self.doc === d else { return }
      if d.mode == .split { self.syncPreview() }
      if !d.editing { self.refreshContents() }
    }
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    ready = true
    updateToolbarInset()
    if doc?.editing == true { refreshContents() }
    render()
  }

  func webView(
    _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    decisionHandler(
      action.request.url == Bundle.main.url(forResource: "index", withExtension: "html")
        ? .allow : .cancel)
  }

  func userContentController(
    _ controller: WKUserContentController, didReceive message: WKScriptMessage
  ) {
    if message.name == "section" {
      guard contentsVisible, !sidebarHidden, doc?.editing == false,
        let data = message.body as? [String: Any], data["id"] as? String == doc?.id,
        let index = data["index"] as? Int
      else { return }
      contents.follow(index)
      return
    }
    guard let value = message.body as? String else { return }
    if message.name == "copyCode" {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(value, forType: .string)
    } else if let url = URL(string: value, relativeTo: doc?.url)?.absoluteURL {
      if ["http", "https", "mailto"].contains(url.scheme ?? "") {
        NSWorkspace.shared.open(url)
      } else if url.isFileURL && ["md", "markdown"].contains(url.pathExtension.lowercased()) {
        load([url])
      }
    }
  }

  func update() {
    guard let d = doc else { return }
    window.title = d.title
    window.representedURL = d.url
    window.isDocumentEdited = d.dirty
    saveButton.isEnabled = d.dirty || d.url == nil
    let count = d.source.split(whereSeparator: { $0.isWhitespace }).count
    status.stringValue = tr("Words") + " · \(count)"
  }

  func textDidChange(_ notification: Notification) {
    guard let d = doc else { return }
    let changed = d.dirty
    d.source = text.string
    if d.mode == .split {
      pendingPreview?.cancel()
      let task = DispatchWorkItem { [weak self] in self?.render() }
      pendingPreview = task
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: task)
    }
    if contentsVisible {
      pendingOutline?.cancel()
      let task = DispatchWorkItem { [weak self] in self?.refreshContents() }
      pendingOutline = task
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: task)
    }
    update()
    if changed != d.dirty && list.selectedRow >= 0 {
      list.reloadData(
        forRowIndexes: IndexSet(integer: list.selectedRow), columnIndexes: IndexSet(integer: 0))
    }
  }

  func undoManager(for view: NSTextView) -> UndoManager? { doc?.undo }
  func numberOfRows(in tableView: NSTableView) -> Int { docs.count }
  func tableViewSelectionDidChange(_ notification: Notification) {
    if !selecting && docs.indices.contains(list.selectedRow) { show(docs[list.selectedRow]) }
  }

  func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
    SidebarRow()
  }

  func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
    let d = docs[row]
    let label = NSTextField(labelWithString: (d.dirty ? "• " : "") + d.title)
    label.lineBreakMode = .byTruncatingMiddle
    label.font = .systemFont(ofSize: 13, weight: .medium)
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    let icon = NSImageView(
      image: NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil)!)
    icon.contentTintColor = .systemTeal
    let stack = NSStackView(views: [icon, label])
    stack.toolTip = d.url?.path
    stack.edgeInsets = NSEdgeInsets(top: 0, left: 6, bottom: 0, right: 5)
    return stack
  }
}

func tr(_ key: String) -> String {
  NSLocalizedString(key, comment: "")
}
