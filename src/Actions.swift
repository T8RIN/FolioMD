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
      withTitle: "О Folio MD", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
      keyEquivalent: "")
    appMenu.addItem(
      withTitle: "Скрыть Folio MD", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    appMenu.addItem(
      withTitle: "Завершить Folio MD", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    let file = menu("Файл")
    file.addItem(withTitle: "Новый", action: #selector(newFile), keyEquivalent: "n")
    file.addItem(withTitle: "Открыть…", action: #selector(openFiles), keyEquivalent: "o")
    file.addItem(withTitle: "Сохранить", action: #selector(save), keyEquivalent: "s")
    file.addItem(withTitle: "Сохранить как…", action: #selector(saveAs), keyEquivalent: "S")
    file.addItem(withTitle: "Закрыть файл", action: #selector(closeFile), keyEquivalent: "w")
    let edit = menu("Правка")
    for (name, action, key) in [
      ("Отменить", "undo:", "z"), ("Повторить", "redo:", "Z"), ("Вырезать", "cut:", "x"),
      ("Копировать", "copy:", "c"), ("Вставить", "paste:", "v"),
      ("Выделить всё", "selectAll:", "a"),
    ] {
      edit.addItem(withTitle: name, action: Selector(action), keyEquivalent: key)
    }
    edit.addItem(withTitle: "Найти…", action: #selector(find), keyEquivalent: "f")
    edit.addItem(withTitle: "Найти далее", action: #selector(findNext), keyEquivalent: "g")
    let view = menu("Вид")
    view.addItem(withTitle: "Чтение / Исходник", action: #selector(switchMode), keyEquivalent: "e")
    for (name, key, tag) in [
      ("Увеличить", "=", 1), ("Уменьшить", "-", -1), ("Сбросить масштаб", "0", 0),
    ] {
      view.addItem(withTitle: name, action: #selector(scale(_:)), keyEquivalent: key).tag = tag
    }
    for i in 1...9 {
      view.addItem(
        withTitle: "Файл \(i)", action: #selector(selectFile(_:)), keyEquivalent: String(i)
      ).tag = i - 1
    }
    app.mainMenu = main
  }

  @objc func selectFile(_ item: NSMenuItem) {
    if docs.indices.contains(item.tag) { show(docs[item.tag]) }
  }

  @objc func scale(_ item: NSMenuItem) {
    zoom = item.tag == 0 ? 1 : min(2.5, max(0.7, zoom + CGFloat(item.tag) * 0.1))
    web.pageZoom = zoom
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
    alert.messageText = "Найти в документе"
    let field = NSSearchField(frame: NSRect(x: 0, y: 0, width: 310, height: 26))
    field.stringValue = NSPasteboard(name: .find).string(forType: .string) ?? ""
    alert.accessoryView = field
    alert.addButton(withTitle: "Найти")
    alert.addButton(withTitle: "Отмена")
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
    panel.allowedContentTypes = ["md", "markdown", "mdown", "txt"].compactMap {
      UTType(filenameExtension: $0)
    }
    if panel.runModal() == .OK { load(panel.urls) }
  }

  @objc func switchMode() {
    guard let d = doc else { return }
    if d.editing {
      d.cursor = text.selectedRange()
      d.offset = editor.contentView.bounds.origin
      text.breakUndoCoalescing()
    }
    d.editing.toggle()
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
      alert.messageText = "Этот файл уже открыт. Выбери другое имя."
      alert.runModal()
      return false
    }
    if target == d.url && (try? Data(contentsOf: target)) != d.original {
      let alert = NSAlert()
      alert.messageText = "Файл изменён на диске или удалён"
      alert.informativeText = d.title
      alert.addButton(withTitle: "Отмена")
      alert.addButton(withTitle: "Сохранить как…")
      alert.addButton(withTitle: "Перезаписать")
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
      if !d.editing {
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
    if doc !== d { show(d) }
    let alert = NSAlert()
    alert.messageText = "Сохранить изменения в «\(d.title)»?"
    alert.addButton(withTitle: "Сохранить")
    alert.addButton(withTitle: "Отмена").keyEquivalent = "\u{1b}"
    alert.addButton(withTitle: "Не сохранять")
    switch alert.runModal() {
    case .alertFirstButtonReturn: return store(d)
    case .alertThirdButtonReturn: return true
    default: return false
    }
  }

  @objc func closeFile() {
    guard let d = doc, let index = docs.firstIndex(where: { $0 === d }) else { return }
    if docs.count == 1 {
      app.terminate(nil)
      return
    }
    if canClose(d) {
      docs.remove(at: index)
      show(docs[min(index, docs.count - 1)])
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
