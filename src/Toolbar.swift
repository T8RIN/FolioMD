import Cocoa

final class DocumentWindow: NSWindow {
  private var grabPoint: NSPoint?

  override func sendEvent(_ event: NSEvent) {
    let point = event.locationInWindow
    switch event.type {
    case .leftMouseDown:
      grabPoint = nil
      if point.y >= contentLayoutRect.maxY, !styleMask.contains(.fullScreen),
        event.clickCount == 1, !isControl(at: point)
      {
        grabPoint = point
        return
      }
    case .leftMouseDragged:
      if let grabPoint {
        let screenPoint = convertPoint(toScreen: point)
        setFrameOrigin(NSPoint(x: screenPoint.x - grabPoint.x, y: screenPoint.y - grabPoint.y))
        return
      }
    case .leftMouseUp:
      if grabPoint != nil {
        grabPoint = nil
        return
      }
    default: break
    }
    super.sendEvent(event)
  }

  private func isControl(at point: NSPoint) -> Bool {
    var hit = contentView?.superview?.hitTest(point)
    while let view = hit {
      if view is NSControl { return true }
      hit = view.superview
    }
    return false
  }
}

final class WordCountLabel: NSTextField {
  override var intrinsicContentSize: NSSize {
    var size = super.intrinsicContentSize
    size.width += 12
    return size
  }
}

final class ModeButton: NSButton {
  override func draw(_ dirtyRect: NSRect) {
    if state == .on {
      NSColor.controlAccentColor.setFill()
      NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        .fill()
    }
    super.draw(dirtyRect)
  }

  override var state: NSControl.StateValue {
    didSet {
      contentTintColor = state == .on ? .white : .labelColor
      needsDisplay = true
    }
  }
}

extension Folio: NSToolbarDelegate {
  @objc func selectMode(_ button: NSButton) {
    setMode(button === split ? .split : button === source ? .source : .reading)
  }

  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [
      .init("Sidebar"), .init("Open"), .flexibleSpace, .init("Words"), .space, .init("Mode"),
      .space, .init("Contents"), .init("Save"),
    ]
  }

  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    toolbarDefaultItemIdentifiers(toolbar) + [.init("Zoom")]
  }

  func toolbar(
    _ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
    willBeInsertedIntoToolbar flag: Bool
  ) -> NSToolbarItem? {
    let item = NSToolbarItem(itemIdentifier: id)
    let view: NSView
    switch id.rawValue {
    case "Sidebar": view = sidebarButton
    case "Open": view = openButton
    case "Words":
      view = status
      item.visibilityPriority = .low
    case "Zoom":
      view = resetZoom
      item.visibilityPriority = .high
    case "Mode":
      let modes = NSStackView(views: [reading, source, split])
      modes.spacing = 0
      modes.edgeInsets = NSEdgeInsets(top: 4, left: 4, bottom: 4, right: 4)
      view = modes
      view.toolTip = reading.title + " / " + source.title + "  ⌘E"
      item.visibilityPriority = .high
    case "Contents": view = contentsButton
    case "Save": view = saveButton
    default: return nil
    }
    item.isNavigational = view === sidebarButton || view === openButton
    if let button = view as? NSButton {
      button.bezelStyle = .toolbar
      item.isBordered = true
    }
    item.autovalidates = false
    item.view = view
    item.label = view.toolTip?.components(separatedBy: "  ").first ?? tr("Words")
    item.toolTip = view.toolTip
    return item
  }
}

extension NSImage {
  static let saveDocument: NSImage = {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
      let path = NSBezierPath()
      path.lineWidth = 1.6
      path.lineJoinStyle = .round
      path.move(to: NSPoint(x: 3, y: 1.5))
      path.line(to: NSPoint(x: 12.5, y: 1.5))
      path.line(to: NSPoint(x: 16.5, y: 5.5))
      path.line(to: NSPoint(x: 16.5, y: 15))
      path.curve(
        to: NSPoint(x: 15, y: 16.5), controlPoint1: NSPoint(x: 16.5, y: 16),
        controlPoint2: NSPoint(x: 16, y: 16.5))
      path.line(to: NSPoint(x: 3, y: 16.5))
      path.curve(
        to: NSPoint(x: 1.5, y: 15), controlPoint1: NSPoint(x: 2, y: 16.5),
        controlPoint2: NSPoint(x: 1.5, y: 16))
      path.line(to: NSPoint(x: 1.5, y: 3))
      path.curve(
        to: NSPoint(x: 3, y: 1.5), controlPoint1: NSPoint(x: 1.5, y: 2),
        controlPoint2: NSPoint(x: 2, y: 1.5))
      path.close()
      path.appendRoundedRect(NSRect(x: 5, y: 1.5, width: 6, height: 5), xRadius: 0.8, yRadius: 0.8)
      path.appendRoundedRect(NSRect(x: 5, y: 10, width: 8, height: 6.5), xRadius: 1, yRadius: 1)
      NSColor.black.setStroke()
      path.stroke()
      return true
    }
    image.isTemplate = true
    return image
  }()
}
