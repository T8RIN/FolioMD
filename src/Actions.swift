import Cocoa
import UniformTypeIdentifiers
import WebKit

extension Folio {
  func menus() {
    let main = NSMenu()
    func menu(_ name: String) -> NSMenu {
      let item = NSMenuItem()
      main.addItem(item)
      let menu = NSMenu(title: name)
      item.submenu = menu
      return menu
    }
    let appMenu = menu("Folio MD")
    appMenu.addItem(
      withTitle: tr("About Folio MD"),
      action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
      keyEquivalent: "")
    appMenu.addItem(
      withTitle: tr("Hide Folio MD"), action: #selector(NSApplication.hide(_:)),
      keyEquivalent: "h")
    appMenu.addItem(
      withTitle: tr("Quit Folio MD"), action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    let file = menu(tr("File"))
    file.addItem(withTitle: tr("New"), action: #selector(newFile), keyEquivalent: "n")
    file.addItem(withTitle: tr("Open") + "…", action: #selector(openFiles), keyEquivalent: "o")
    file.addItem(withTitle: tr("Save"), action: #selector(save), keyEquivalent: "s")
    file.addItem(withTitle: tr("Save As") + "…", action: #selector(saveAs), keyEquivalent: "S")
    file.addItem(
      withTitle: tr("Export with Embedded Images") + "…", action: #selector(exportMarkdown),
      keyEquivalent: "")
    file.addItem(withTitle: tr("Close File"), action: #selector(closeFile), keyEquivalent: "w")
    let edit = menu(tr("Edit"))
    for (name, action, key) in [
      (tr("Undo"), "undo:", "z"), (tr("Redo"), "redo:", "Z"), (tr("Cut"), "cut:", "x"),
      (tr("Copy"), "copy:", "c"), (tr("Paste"), "paste:", "v"),
      (tr("Select All"), "selectAll:", "a"),
    ] {
      edit.addItem(withTitle: name, action: Selector(action), keyEquivalent: key)
    }
    edit.addItem(withTitle: tr("Find") + "…", action: #selector(find), keyEquivalent: "f")
    edit.addItem(withTitle: tr("Find Next"), action: #selector(findNext), keyEquivalent: "g")
    let view = menu(tr("View"))
    view.addItem(
      withTitle: tr("Table of Contents"), action: #selector(showContents), keyEquivalent: "O")
    view.addItem(
      withTitle: tr("Toggle Sidebar"), action: #selector(toggleSidebar), keyEquivalent: "s"
    ).keyEquivalentModifierMask = [.command, .control]
    view.addItem(
      withTitle: tr("Reading") + " / " + tr("Source code"), action: #selector(switchMode),
      keyEquivalent: "e")
    for (name, key, tag) in [
      (tr("Zoom In"), "=", 1), (tr("Zoom Out"), "-", -1), (tr("Actual Size"), "0", 0),
    ] {
      view.addItem(withTitle: name, action: #selector(scale(_:)), keyEquivalent: key).tag = tag
    }
    for i in 1...9 {
      view.addItem(
        withTitle: tr("File") + " \(i)", action: #selector(selectFile(_:)), keyEquivalent: String(i)
      ).tag = i - 1
    }
    app.mainMenu = main
  }

  @objc func selectFile(_ item: NSMenuItem) {
    if docs.indices.contains(item.tag) { show(docs[item.tag]) }
  }

  @objc func scale(_ item: NSMenuItem) {
    setZoom(item.tag == 0 ? 1 : zoom + CGFloat(item.tag) * 0.1)
  }

  func handleZoom(_ event: NSEvent) -> Bool {
    if event.type == .magnify {
      setZoom(zoom * (1 + event.magnification))
      return true
    }
    guard event.modifierFlags.contains(.command), event.scrollingDeltaY != 0 else { return false }
    let delta = event.scrollingDeltaY
    let step: CGFloat = event.hasPreciseScrollingDeltas ? delta * 0.004 : (delta > 0 ? 0.1 : -0.1)
    setZoom(zoom + step)
    return true
  }

  func setZoom(_ value: CGFloat) {
    let next = min(2.5, max(0.7, value))
    guard next != zoom else { return }
    zoom = next
    let percent = Int((zoom * 100).rounded())
    resetZoom.title = "\(percent)%"
    if let toolbar = window.toolbar {
      let index = toolbar.items.firstIndex { $0.itemIdentifier.rawValue == "Zoom" }
      if let index, percent == 100 {
        toolbar.removeItem(at: index)
      } else if index == nil, percent != 100,
        let position = toolbar.items.firstIndex(where: { $0.itemIdentifier.rawValue == "Mode" })
      {
        toolbar.insertItem(withItemIdentifier: .init("Zoom"), at: position)
      }
    }
    web.pageZoom = zoom
    updateToolbarInset()
    text.font = .monospacedSystemFont(ofSize: 15 * zoom, weight: .regular)
  }

  @objc func find() {
    if doc?.editing == true {
      let item = NSMenuItem()
      item.tag = NSTextFinder.Action.showFindInterface.rawValue
      text.performFindPanelAction(item)
      return
    }
    let alert = NSAlert()
    alert.messageText = tr("Find in Document")
    let field = NSSearchField(frame: NSRect(x: 0, y: 0, width: 310, height: 26))
    field.stringValue = NSPasteboard(name: .find).string(forType: .string) ?? ""
    alert.accessoryView = field
    alert.addButton(withTitle: tr("Find"))
    alert.addButton(withTitle: tr("Cancel"))
    alert.window.initialFirstResponder = field
    if alert.runModal() == .alertFirstButtonReturn {
      NSPasteboard(name: .find).clearContents()
      NSPasteboard(name: .find).setString(field.stringValue, forType: .string)
      findNext()
    }
  }

  @objc func findNext() {
    if doc?.editing == true {
      let item = NSMenuItem()
      item.tag = NSTextFinder.Action.nextMatch.rawValue
      text.performFindPanelAction(item)
    } else if let query = NSPasteboard(name: .find).string(forType: .string), !query.isEmpty {
      let options = WKFindConfiguration()
      options.wraps = true
      web.find(query, configuration: options) { if !$0.matchFound { NSSound.beep() } }
    }
  }

  @objc func newFile() {
    guard let d = try? Document() else { return }
    docs.append(d)
    show(d)
  }

  @objc func openFiles() {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = true
    panel.canChooseDirectories = true
    panel.allowedContentTypes = FolderItem.extensions.compactMap {
      UTType(filenameExtension: $0)
    }
    if panel.runModal() == .OK { load(panel.urls) }
  }

  @objc func restoreZoom() { setZoom(1) }

  @objc func switchMode() {
    setMode(doc?.editing == true ? .reading : .source)
  }

  func setMode(_ mode: Document.Mode) {
    guard let d = doc, mode != d.mode else { return }
    if d.editing {
      d.cursor = text.selectedRange()
      d.offset = sourceOffset
      text.breakUndoCoalescing()
    }
    d.mode = mode
    show(d)
  }

  @objc func save() { if let d = doc { _ = store(d) } }
  @objc func saveAs() { if let d = doc { _ = store(d, asCopy: true) } }

  func store(_ d: Document, asCopy: Bool = false) -> Bool {
    var target = d.url
    if asCopy || target == nil {
      let panel = NSSavePanel()
      panel.nameFieldStringValue = d.title
      if panel.runModal() != .OK { return false }
      target = panel.url
    }
    guard let target else { return false }
    if docs.contains(where: { $0 !== d && $0.url == target }) {
      let alert = NSAlert()
      alert.messageText = tr("This file is already open. Choose another name.")
      alert.runModal()
      return false
    }
    if target == d.url && (try? Data(contentsOf: target)) != d.original {
      let alert = NSAlert()
      alert.messageText = tr("The file has been modified on disk or deleted.")
      alert.informativeText = d.title
      alert.addButton(withTitle: tr("Cancel"))
      alert.addButton(withTitle: tr("Save As") + "…")
      alert.addButton(withTitle: tr("Overwrite"))
      switch alert.runModal() {
      case .alertSecondButtonReturn: return store(d, asCopy: true)
      case .alertThirdButtonReturn: break
      default: return false
      }
    }
    do {
      try d.write(to: target)
      update()
      list.reloadData()
      if d === doc && d.mode != .source {
        images.directory = target.deletingLastPathComponent()
        render()
      }
      return true
    } catch {
      app.presentError(error)
      return false
    }
  }

  func canClose(_ d: Document) -> Bool {
    if !d.dirty { return true }
    let alert = NSAlert()
    alert.messageText = tr("Save changes to this file?")
    alert.informativeText = d.title
    alert.addButton(withTitle: tr("Save"))
    alert.addButton(withTitle: tr("Cancel")).keyEquivalent = "\u{1b}"
    alert.addButton(withTitle: tr("Don’t Save"))
    switch alert.runModal() {
    case .alertFirstButtonReturn: return store(d)
    case .alertThirdButtonReturn: return true
    default: return false
    }
  }

  @objc func closeFile() {
    if let doc { closeDocument(doc) }
  }

  @objc func saveClickedFile(_ item: NSMenuItem) {
    if let d = item.representedObject as? Document, d.dirty { _ = store(d) }
  }

  @objc func closeClickedFile(_ item: NSMenuItem) {
    if let d = item.representedObject as? Document { closeDocument(d) }
  }

  private func closeDocument(_ d: Document) {
    guard let index = docs.firstIndex(where: { $0 === d }), let current = doc else { return }
    if docs.count == 1 {
      if browser.isEmpty {
        app.terminate(nil)
      } else if canClose(d) {
        docs.remove(at: index)
        newFile()
      }
      return
    }
    guard canClose(d) else { return }
    docs.remove(at: index)
    if current === d {
      show(docs[min(index, docs.count - 1)])
    } else {
      selecting = true
      list.reloadData()
      if let row = docs.firstIndex(where: { $0 === current }) {
        list.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
      }
      selecting = false
      updateSidebar()
    }
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    app.terminate(nil)
    return false
  }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    docs.allSatisfy(canClose) ? .terminateNow : .terminateCancel
  }
}
