import Cocoa
import WebKit

extension Folio {
  @objc func showContents() {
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
      let menu = NSMenu()
      func add(_ title: String, _ target: Int) -> NSMenuItem {
        let item = menu.addItem(
          withTitle: title, action: #selector(self.jumpToSection(_:)), keyEquivalent: "")
        item.target = self
        item.tag = target
        return item
      }
      var current = add(document.title, -1)
      if !entries.isEmpty { menu.addItem(.separator()) }
      for entry in entries {
        guard let title = entry["title"] as? String, !title.isEmpty,
          let level = entry["level"] as? Int, let target = entry["target"] as? Int
        else { continue }
        let item = add(title.count > 85 ? String(title.prefix(84)) + "…" : title, target)
        item.indentationLevel = level - 1
        if entry["passed"] as? Bool == true { current = item }
      }
      current.state = .on
      menu.popUp(
        positioning: nil, at: NSPoint(x: 0, y: self.contentsButton.bounds.maxY + 4),
        in: self.contentsButton)
    }
  }

  @objc func jumpToSection(_ item: NSMenuItem) {
    if doc?.editing == true {
      let range = NSRange(location: max(0, item.tag), length: 0)
      window.makeFirstResponder(text)
      text.setSelectedRange(range)
      text.scrollRangeToVisible(range)
      text.centerSelectionInVisibleArea(nil)
    } else {
      web.callAsyncJavaScript(
        "window.jumpTo(index)", arguments: ["index": item.tag], in: nil, in: .page)
    }
  }
}
