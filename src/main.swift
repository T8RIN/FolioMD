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
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760),
    styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
    backing: .buffered, defer: false)
  let list = FileList()
  let divider = SidebarDivider()
  let sidebarButton = NSButton()
  var sidebarHidden = false
  var sidebarWidth: CGFloat = max(
    150, min(400, UserDefaults.standard.object(forKey: "sidebarWidth") as? CGFloat ?? 230))
  let sidebar = NSVisualEffectView()
  lazy var formattingBar = makeFormattingBar()
  let files = NSScrollView()
  let contents = ContentsList()
  let splitter = SidebarDivider()
  var contentsHeight: NSLayoutConstraint!
  var filesCollapsed: NSLayoutConstraint!
  var filesMinimum: NSLayoutConstraint!
  var contentsVisible = UserDefaults.standard.bool(forKey: "contentsVisible")
  var pendingOutline: DispatchWorkItem?
  let editor = NSTextView.scrollableTextView()
  var text: NSTextView { editor.documentView as! NSTextView }
  let mode = NSSegmentedControl(
    labels: [tr("Reading"), tr("Source code")], trackingMode: .selectOne, target: nil, action: nil)
  let contentsButton = NSButton()
  let saveButton = NSButton()
  let status = NSTextField(labelWithString: "")
  let title = NSTextField(labelWithString: "")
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
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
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
    editor.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 60, right: 0)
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
    title.font = .systemFont(ofSize: 14, weight: .semibold)
    title.lineBreakMode = .byTruncatingMiddle
    title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    status.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    status.textColor = .secondaryLabelColor
    mode.target = self
    mode.action = #selector(switchMode)
    mode.toolTip = tr("Reading") + " / " + tr("Source code") + "  ⌘E"
    let open = NSButton(
      image: NSImage(systemSymbolName: "folder.badge.plus", accessibilityDescription: nil)!,
      target: self, action: #selector(openFiles))
    open.toolTip = tr("Open") + "  ⌘O"
    saveButton.image = NSImage(
      systemSymbolName: "square.and.arrow.down", accessibilityDescription: nil)
    saveButton.bezelStyle = .rounded
    saveButton.target = self
    saveButton.action = #selector(save)
    saveButton.toolTip = tr("Save") + "  ⌘S"
    sidebarButton.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: nil)
    sidebarButton.bezelStyle = .rounded
    sidebarButton.target = self
    sidebarButton.action = #selector(toggleSidebar)
    sidebarButton.toolTip = tr("Toggle Sidebar") + "  ⌃⌘S"
    contentsButton.image = NSImage(
      systemSymbolName: "list.bullet.indent", accessibilityDescription: nil)
    contentsButton.bezelStyle = .rounded
    contentsButton.target = self
    contentsButton.action = #selector(showContents)
    contentsButton.toolTip = tr("Table of Contents") + "  ⇧⌘O"
    let bar = NSStackView(views: [
      sidebarButton, open, title, NSView(), status, contentsButton, mode, saveButton,
    ])
    bar.spacing = 12
    let root = window.contentView!
    let line = NSBox()
    line.boxType = .separator
    for v in [bar, line, sidebar, editor, web!, divider, formattingBar] {
      v.translatesAutoresizingMaskIntoConstraints = false
      root.addSubview(v)
    }
    divider.resize = { [weak self] value in
      guard let self else { return }
      self.sidebarWidth = min(400, max(150, value))
      UserDefaults.standard.set(self.sidebarWidth, forKey: "sidebarWidth")
      self.updateSidebar()
    }
    NSLayoutConstraint.activate([
      formattingBar.centerXAnchor.constraint(equalTo: editor.centerXAnchor),
      formattingBar.bottomAnchor.constraint(equalTo: editor.bottomAnchor, constant: -10),
      formattingBar.widthAnchor.constraint(lessThanOrEqualTo: editor.widthAnchor, constant: -12),
      formattingBar.heightAnchor.constraint(equalToConstant: 42),
      bar.leftAnchor.constraint(equalTo: root.leftAnchor, constant: 91),
      bar.rightAnchor.constraint(equalTo: root.rightAnchor, constant: -14),
      bar.topAnchor.constraint(equalTo: root.topAnchor),
      bar.heightAnchor.constraint(equalToConstant: 50),
      line.topAnchor.constraint(equalTo: bar.bottomAnchor),
      line.leadingAnchor.constraint(equalTo: root.leadingAnchor),
      line.trailingAnchor.constraint(equalTo: root.trailingAnchor),
      divider.centerXAnchor.constraint(equalTo: sidebar.rightAnchor),
      divider.widthAnchor.constraint(equalToConstant: 9),
      divider.topAnchor.constraint(equalTo: sidebar.topAnchor),
      divider.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor),
      sidebar.leftAnchor.constraint(equalTo: root.leftAnchor),
      sidebar.topAnchor.constraint(equalTo: line.bottomAnchor),
      sidebar.bottomAnchor.constraint(equalTo: root.bottomAnchor), width,
    ])
    for v in [editor, web!] {
      NSLayoutConstraint.activate([
        v.leftAnchor.constraint(equalTo: sidebar.rightAnchor),
        v.rightAnchor.constraint(equalTo: root.rightAnchor),
        v.topAnchor.constraint(equalTo: line.bottomAnchor),
        v.bottomAnchor.constraint(equalTo: root.bottomAnchor),
      ])
    }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSEvent.addLocalMonitorForEvents(matching: [.magnify, .scrollWheel]) { [weak self] event in
      guard let self, event.window === self.window else { return event }
      let view: NSView = self.doc?.editing == true ? self.editor : self.web
      guard view.frame.contains(event.locationInWindow) else { return event }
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
      old.offset = editor.contentView.bounds.origin
      text.breakUndoCoalescing()
    }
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
    mode.selectedSegment = d.editing ? 1 : 0
    if d.editing && editor.isHidden && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      formattingBar.alphaValue = 0
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.18
        formattingBar.animator().alphaValue = 1
      }
    }
    formattingBar.isHidden = !d.editing
    editor.isHidden = !d.editing
    web.isHidden = d.editing
    if d.editing {
      text.string = d.source
      text.font = .monospacedSystemFont(ofSize: 15 * zoom, weight: .regular)
      text.setSelectedRange(d.cursor)
      text.scroll(d.offset)
      window.makeFirstResponder(text)
      refreshContents()
    } else {
      images.directory = d.url?.deletingLastPathComponent()
      render()
      window.makeFirstResponder(web)
    }
    update()
  }

  func render() {
    guard ready, let d = doc, !d.editing else { return }
    web.callAsyncJavaScript(
      "return window.render(source,id,labels)",
      arguments: ["source": d.source, "id": d.id, "labels": [tr("Copy"), tr("Copied")]], in: nil,
      in: .page
    ) { result in
      if case .failure(let error) = result { app.presentError(error) }
      if self.doc === d && !d.editing { self.refreshContents() }
    }
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    ready = true
    if doc?.editing == true { refreshContents() } else { render() }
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
    title.stringValue = d.title + (d.dirty ? "  •" : "")
    title.toolTip = d.url?.path
    saveButton.isEnabled = d.dirty || d.url == nil
    let count = d.source.split(whereSeparator: { $0.isWhitespace }).count
    status.stringValue = tr("Words") + " · \(count)"
  }

  func textDidChange(_ notification: Notification) {
    guard let d = doc else { return }
    let changed = d.dirty
    d.source = text.string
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
