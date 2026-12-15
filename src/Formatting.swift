import Cocoa

extension Folio {
  func makeFormattingBar() -> NSView {
    let actions = [
      ("bold", tr("Bold text")), ("italic", tr("Italic text")),
      ("strikethrough", tr("Strikethrough")), ("highlighter", tr("Highlight text")),
      ("chevron.left.forwardslash.chevron.right", tr("Inline code")), ("link", tr("Insert link")),
      ("textformat.size.larger", tr("Heading")), ("list.bullet", tr("Bulleted list")),
      ("text.quote", tr("Block quote")),
    ]
    let stack = NSStackView()
    stack.spacing = 1
    stack.edgeInsets = NSEdgeInsets(top: 5, left: 9, bottom: 5, right: 9)
    var firstButton: NSButton?
    for (index, action) in actions.enumerated() {
      if index == 4 || index == 6 {
        let divider = NSBox()
        divider.boxType = .separator
        divider.heightAnchor.constraint(equalToConstant: 17).isActive = true
        divider.widthAnchor.constraint(equalToConstant: 1).isActive = true
        stack.addArrangedSubview(divider)
      }
      let button = NSButton(
        image: NSImage(systemSymbolName: action.0, accessibilityDescription: nil)!,
        target: self, action: #selector(formatSelection))
      button.tag = index
      button.toolTip = action.1
      button.bezelStyle = .toolbar
      button.showsBorderOnlyWhileMouseInside = true
      button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
      stack.addArrangedSubview(button)
      if let firstButton {
        button.widthAnchor.constraint(equalTo: firstButton.widthAnchor).isActive = true
      } else {
        firstButton = button
        let width = button.widthAnchor.constraint(equalToConstant: 33)
        width.priority = .defaultHigh
        width.isActive = true
      }
      button.heightAnchor.constraint(equalToConstant: 30).isActive = true
      stack.setVisibilityPriority(.mustHold, for: button)
    }
    let panel: NSView
    if #available(macOS 26, *) {
      let glass = NSGlassEffectView()
      glass.cornerRadius = 21
      glass.contentView = stack
      panel = glass
    } else {
      let effect = NSVisualEffectView()
      effect.material = .popover
      effect.wantsLayer = true
      effect.layer?.cornerRadius = 21
      effect.layer?.masksToBounds = true
      effect.addSubview(stack)
      panel = effect
    }
    stack.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
      stack.topAnchor.constraint(equalTo: panel.topAnchor),
      stack.bottomAnchor.constraint(equalTo: panel.bottomAnchor),
    ])
    return panel
  }

  @objc func formatSelection(_ sender: NSButton) {
    guard doc?.editing == true else { return }
    window.makeFirstResponder(text)
    let source = text.string as NSString
    var range = text.selectedRange()
    var selection = range
    let replacement: String
    let selected = source.substring(with: range)
    switch sender.tag {
    case 5:
      replacement = "[" + selected + "](https://)"
      if range.length == 0 {
        selection.location += 1
      } else {
        selection = NSRange(location: NSMaxRange(range) + 3, length: 8)
      }
    case 6...8:
      let prefix = ["# ", "- ", "> "][sender.tag - 6]
      range = source.lineRange(for: range)
      var lines = [String]()
      var start = range.location
      repeat {
        let line = source.lineRange(for: NSRange(location: start, length: 0))
        lines.append(source.substring(with: line))
        start = NSMaxRange(line)
      } while start < NSMaxRange(range)
      let remove = lines.allSatisfy { $0.hasPrefix(prefix) }
      replacement = lines.map { remove ? String($0.dropFirst(prefix.count)) : prefix + $0 }.joined()
      if selection.length == 0 {
        selection.location = max(range.location, selection.location + (remove ? -2 : 2))
      } else {
        selection = NSRange(location: range.location, length: replacement.utf16.count)
      }
    default:
      let marker = ["**", "_", "~~", "==", "`"][sender.tag]
      let count = marker.utf16.count
      if range.location >= count, NSMaxRange(range) + count <= source.length,
        source.substring(with: NSRange(location: range.location - count, length: count)) == marker,
        source.substring(with: NSRange(location: NSMaxRange(range), length: count)) == marker
      {
        range.location -= count
        range.length += count * 2
        selection.location -= count
        replacement = selected
      } else {
        replacement = marker + selected + marker
        selection.location += count
      }
    }
    text.breakUndoCoalescing()
    text.insertText(replacement, replacementRange: range)
    text.breakUndoCoalescing()
    text.setSelectedRange(selection)
    text.scrollRangeToVisible(selection)
  }
}
