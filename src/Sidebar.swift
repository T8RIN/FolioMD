import Cocoa

final class SidebarDivider: NSView {
  var resize: ((CGFloat) -> Void)?
  private var start: CGFloat = 0

  override func resetCursorRects() {
    addCursorRect(bounds, cursor: .resizeLeftRight)
  }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.separatorColor.setFill()
    NSRect(x: bounds.midX, y: 0, width: 1, height: bounds.height).fill()
  }

  override func mouseDown(with event: NSEvent) {
    start = event.locationInWindow.x - frame.midX
  }

  override func mouseDragged(with event: NSEvent) {
    resize?(event.locationInWindow.x - start)
  }
}

final class FileList: NSTableView {
  var reorder: ((Int, Int) -> Void)?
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
  @objc func toggleSidebar() {
    guard docs.count > 1 else { return }
    sidebarHidden.toggle()
    updateSidebar()
  }

  func updateSidebar() {
    let hidden = docs.count < 2 || sidebarHidden
    sidebarButton.isEnabled = docs.count > 1
    sidebar.isHidden = hidden
    divider.isHidden = hidden
    width.constant = hidden ? 0 : sidebarWidth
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
