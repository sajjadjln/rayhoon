import Cocoa

extension Entry {
  // Use symbols for file rows so scrolling never fetches a preview or
  // asks a cloud provider to materialize a document.
  var fileSymbol: String {
    if fileIsDirectory == true { return "folder.fill" }
    switch (name as NSString).pathExtension.lowercased() {
    case "jpg", "jpeg", "heic", "png", "gif", "webp", "svg", "tiff": return "photo"
    case "mp3", "m4a", "aac", "wav", "flac": return "music.note"
    case "mov", "mp4", "mkv", "webm": return "film"
    case "zip", "rar", "7z", "tar", "gz": return "doc.zipper"
    case "pdf", "doc", "docx", "md", "txt", "pages", "rtf": return "doc.text"
    case "xls", "xlsx", "numbers", "csv": return "tablecells"
    case "ppt", "pptx", "key": return "play.rectangle"
    case "swift", "rs", "js", "ts", "html", "css", "py", "json": return "chevron.left.forwardslash.chevron.right"
    default: return "doc"
    }
  }
}

final class ResultsTable: NSTableView {
  weak var owner: Launcher?
  private var hover: NSTrackingArea?
  override func updateTrackingAreas() {
    // AppKit maintains the bounds of an inVisibleRect tracking area.
    if hover == nil {
      let area = NSTrackingArea(
        rect: .zero, options: [.activeInKeyWindow, .mouseMoved, .inVisibleRect], owner: self,
        userInfo: nil)
      addTrackingArea(area)
      hover = area
    }
    super.updateTrackingAreas()
  }
  override func mouseMoved(with event: NSEvent) {
    let i = row(at: convert(event.locationInWindow, from: nil))
    if i >= 0 && i != selectedRow && (event.deltaX != 0 || event.deltaY != 0) {
      owner?.files.holdSelection()
      owner?.select(i, scroll: false)
    }
  }
  override func keyDown(with event: NSEvent) {
    guard let owner else {
      super.keyDown(with: event)
      return
    }
    switch event.keyCode {
    case 36, 76: owner.activateSelection()
    case 48: owner.switchMode()
    case 53: owner.escape()
    case 125, 126:
      owner.files.holdSelection()
      super.keyDown(with: event)
    default:
      if event.modifierFlags.intersection([.command, .control]).isEmpty {
        owner.panel.makeFirstResponder(owner.field)
        owner.field.currentEditor()?.keyDown(with: event)
      } else {
        super.keyDown(with: event)
      }
    }
  }
}
final class Sheet: NSPanel {
  override var canBecomeKey: Bool { true }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
    if let owner = delegate as? Launcher, owner.target == nil,
      (firstResponder as? NSTextView)?.hasMarkedText() != true
    {
      if modifiers == .command && event.charactersIgnoringModifiers == "f" {
        owner.toggleFiles()
        return true
      }
      if owner.fileQuery != nil {
        if modifiers == .command && [36, 76].contains(event.keyCode) {
          owner.fileShortcut(reveal: true)
          return true
        }
        if modifiers == [.command, .option] && event.charactersIgnoringModifiers == "c" {
          owner.fileShortcut(reveal: false)
          return true
        }
      }
    }
    if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
      let key = event.charactersIgnoringModifiers, let editor = firstResponder as? NSTextView
    {
      switch key {
      case "a": editor.selectAll(nil)
      case "c": editor.copy(nil)
      case "x": editor.cut(nil)
      case "v": editor.paste(nil)
      case "z": editor.undoManager?.undo()
      default: return super.performKeyEquivalent(with: event)
      }
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
}
final class SelectedRow: NSTableRowView {
  override func drawSelection(in dirtyRect: NSRect) {}
  override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }
}
final class Highlight: NSView {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func draw(_ dirtyRect: NSRect) {
    let path = NSBezierPath(roundedRect: bounds, xRadius: 11, yRadius: 11)
    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    NSGradient(
      starting: NSColor.pulse.withAlphaComponent(0.19),
      ending: NSColor.pulse.withAlphaComponent(0.065))?.draw(in: bounds, angle: 0)
    NSGraphicsContext.restoreGraphicsState()
    NSColor.pulse.setFill()
    NSBezierPath(roundedRect: NSRect(x: 0, y: 13, width: 3, height: 20), xRadius: 1.5, yRadius: 1.5)
      .fill()
  }
}
final class ResultCell: NSTableCellView {
  enum Content: Equatable {
    case action(String)
    case app(Entry, alias: String?, duplicate: Bool)
    case file(Entry)
    case focus(running: Bool)
    case answer(String)
  }
  var content: Content?
  private var active: Bool?
  // One accessible label per result. Draw the four read-only text runs
  // together so a new row only needs one child view (the async icon).
  let icon = NSImageView()
  let title = NSTextFieldCell(textCell: ""), detail = NSTextFieldCell(textCell: "")
  let heading = NSTextFieldCell(textCell: ""), arrow = NSTextFieldCell(textCell: "↵")
  var iconKey = ""
  override init(frame: NSRect) {
    super.init(frame: frame)
    setAccessibilityElement(true)
    setAccessibilityRole(.staticText)
    for label in [title, detail, heading, arrow] {
      label.isBordered = false
      label.drawsBackground = false
      label.usesSingleLineMode = true
      label.lineBreakMode = .byTruncatingTail
    }
    title.textColor = .labelColor
    detail.font = .systemFont(ofSize: 12)
    detail.textColor = .secondaryLabelColor
    detail.alignment = .right
    detail.lineBreakMode = .byTruncatingMiddle
    heading.font = .systemFont(ofSize: 12, weight: .medium)
    heading.textColor = .secondaryLabelColor
    arrow.font = .systemFont(ofSize: 19, weight: .medium)
    arrow.textColor = .pulse
    icon.imageScaling = .scaleProportionallyUpOrDown
    addSubview(icon)
    imageView = icon
  }
  required init?(coder: NSCoder) { fatalError() }
  override func prepareForReuse() {
    super.prepareForReuse()
    // A cached view can miss the completion of an offscreen icon request.
    if !iconKey.isEmpty { content = nil }
  }
  func style(_ active: Bool) {
    guard self.active != active else { return }
    self.active = active
    title.font = .systemFont(ofSize: 15, weight: active ? .semibold : .medium)
    needsDisplay = true
  }
  private var rowY: CGFloat { isFlipped ? bounds.height - 46 : 0 }
  override func layout() {
    super.layout()
    icon.frame = NSRect(x: 11, y: rowY + 6, width: 34, height: 34)
  }
  override func draw(_ dirtyRect: NSRect) {
    let y = rowY + (isFlipped ? -2 : 2)
    if !heading.stringValue.isEmpty {
      heading.draw(withFrame: NSRect(x: 13, y: isFlipped ? 3 : 52, width: bounds.width - 24, height: 18), in: self)
    }
    let right: CGFloat = active == true ? 43 : 15
    if case .file = content {
      let width = max(0, bounds.width - 67 - right)
      title.draw(withFrame: NSRect(x: 56, y: y + (isFlipped ? 5 : 21), width: width, height: 20), in: self)
      detail.draw(withFrame: NSRect(x: 56, y: y + (isFlipped ? 25 : 4), width: width, height: 17), in: self)
    } else {
      let w = detail.stringValue.isEmpty ? 0 : min(bounds.width * 0.36, detail.cellSize.width + 5)
      title.draw(withFrame: NSRect(x: 56, y: y + 13, width: max(0, bounds.width - 67 - right - w), height: 21), in: self)
      if w > 0 {
        detail.draw(withFrame: NSRect(x: bounds.width - w - right, y: y + 15, width: w, height: 17), in: self)
      }
    }
    if active == true {
      arrow.draw(withFrame: NSRect(x: bounds.width - 33, y: y + 10, width: 24, height: 26), in: self)
    }
  }
}
struct SheetLayout: Equatable {
  let size: NSSize
  let expanded: Bool
  let countdown: Bool
  let appearance: NSAppearance.Name
}
extension Launcher {
  func setupPanel() {
    panel.title = "Rayhoon"
    panel.isReleasedWhenClosed = false
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    panel.hasShadow = true
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.animationBehavior = .none
    panel.delegate = self
    let box = NSView(frame: NSRect(x: 0, y: 0, width: 612, height: 400))
    box.wantsLayer = true
    box.layer?.cornerRadius = 21
    box.layer?.masksToBounds = true
    box.layer?.borderWidth = 1
    panel.setContentSize(box.frame.size)
    panel.contentView = box
    lens.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
    lens.contentTintColor = .secondaryLabelColor
    leaf.image = NSImage(systemSymbolName: "leaf.fill", accessibilityDescription: nil)
    leaf.contentTintColor = .pulse
    field.font = .systemFont(ofSize: 20)
    field.isBordered = false
    field.drawsBackground = false
    field.focusRingType = .none
    field.delegate = self
    signal.isBordered = false
    signal.title = ""
    signal.target = self
    signal.action = #selector(details)
    signal.setAccessibilityLabel("Toggle system details")
    signal.toolTip = "CPU, memory and battery"
    reading.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
    cpuTitle.font = .systemFont(ofSize: 10, weight: .medium)
    cpuTitle.textColor = .secondaryLabelColor
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.scrollerStyle = .overlay
    let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("App"))
    column.width = 592
    column.resizingMask = .autoresizingMask
    table.addTableColumn(column)
    table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
    table.headerView = nil
    table.style = .plain
    table.rowHeight = 46
    table.intercellSpacing = .zero
    table.backgroundColor = .clear
    table.focusRingType = .none
    table.allowsMultipleSelection = false
    table.dataSource = self
    table.delegate = self
    table.owner = self
    table.target = self
    table.action = #selector(clicked)
    scroll.documentView = table
    scroll.contentView.postsBoundsChangedNotifications = true
    NotificationCenter.default.addObserver(
      self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification,
      object: scroll.contentView)
    for label in [footer, empty, countdown] {
      label.font = .systemFont(ofSize: 13, weight: .medium)
      label.textColor = .secondaryLabelColor
    }
    countdown.textColor = .pulse
    countdown.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
    empty.alignment = .center
    empty.stringValue = "No results. Try a different name."
    for btn in [actionButton, stopButton, filesButton] {
      btn.isBordered = false
      btn.font = .systemFont(ofSize: 13, weight: .medium)
      btn.target = self
    }
    actionButton.action = #selector(switchMode)
    filesButton.action = #selector(toggleFiles)
    stopButton.action = #selector(focus)
    for rule in rules { rule.boxType = .separator }
    highlight.wantsLayer = true
    viewport.wantsLayer = true
    viewport.layer?.masksToBounds = true
    viewport.addSubview(highlight)
    viewport.addSubview(scroll)
    for v in [
      lens, field, graph, cpuTitle, reading, signal, viewport, leaf, footer, actionButton, empty,
      countdown, stopButton, filesButton,
    ] as [NSView] { box.addSubview(v) }
    for v in meters { box.addSubview(v) }
    for v in rules { box.addSubview(v) }
  }
  func layoutSheet() {
    shrink?.invalidate()
    shrink = nil
    lastLayout = layoutKey
    let screen =
      (panel.isVisible ? panel.screen : nil) ?? NSScreen.screens.first {
        $0.frame.contains(NSEvent.mouseLocation)
      } ?? NSScreen.main
    guard let area = screen?.visibleFrame else { return }
    let w = min(612, area.width - 20)
    let extra: CGFloat = (expanded ? 54 : 0) + (deadline != nil ? 38 : 0)
    let n = min(6, table.numberOfRows)
    let body: CGFloat = n == 0 ? 72 : (0..<n).reduce(CGFloat(0)) { $0 + rowHeight($1) }
    let h = min(area.height, 122 + extra + body)
    let top = min(area.maxY, max(area.minY + h, area.midY + 246))
    let rect = NSRect(x: floor(area.midX - w / 2), y: floor(top - h), width: w, height: h)
    if panel.frame != rect { panel.setFrame(rect, display: false) }
    let appearance = panel.effectiveAppearance
    let layout = SheetLayout(size: rect.size, expanded: expanded, countdown: deadline != nil,
                             appearance: appearance.name)
    if layout == appliedLayout {
      moveHighlight(false)
      return
    }
    appliedLayout = layout
    let y = h - 65
    lens.frame = NSRect(x: 20, y: y + 22, width: 21, height: 21)
    field.frame = NSRect(x: 52, y: y + 18, width: max(40, w - 211), height: 29)
    graph.frame = NSRect(x: w - 146, y: y + 17, width: 86, height: 32)
    cpuTitle.frame = NSRect(x: w - 51, y: y + 33, width: 41, height: 15)
    reading.frame = NSRect(x: w - 51, y: y + 16, width: 46, height: 18)
    signal.frame = NSRect(x: w - 150, y: y + 7, width: 140, height: 51)
    rules[0].frame = NSRect(x: 0, y: y, width: w, height: 1)
    rules[1].frame = NSRect(x: 0, y: 41, width: w, height: 1)
    for (i, m) in meters.enumerated() {
      m.isHidden = !expanded
      m.frame = NSRect(
        x: 20 + CGFloat(i) * (w - 20) / 3, y: y - 44, width: (w - 80) / 3, height: 34)
    }
    let base = y - extra
    countdown.isHidden = deadline == nil
    stopButton.isHidden = deadline == nil
    countdown.frame = NSRect(x: 20, y: base + 9, width: w - 145, height: 20)
    stopButton.frame = NSRect(x: w - 108, y: base + 3, width: 96, height: 32)
    viewport.frame = NSRect(x: 10, y: 49, width: w - 20, height: max(0, base - 57))
    scroll.frame = viewport.bounds
    table.sizeLastColumnToFit()
    empty.frame = NSRect(x: 15, y: viewport.frame.midY - 10, width: w - 30, height: 22)
    leaf.frame = NSRect(x: 19, y: 12, width: 17, height: 17)
    footer.frame = NSRect(x: 42, y: 11, width: w - 270, height: 19)
    filesButton.frame = NSRect(x: w - 209, y: 5, width: 94, height: 32)
    actionButton.frame = NSRect(x: w - 115, y: 5, width: 104, height: 32)
    appearance.performAsCurrentDrawingAppearance {
      let dark = panel.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
      panel.contentView?.layer?.backgroundColor =
        (dark
        ? NSColor(srgbRed: 0.098, green: 0.114, blue: 0.122, alpha: 1)
        : NSColor(srgbRed: 0.992, green: 0.996, blue: 0.992, alpha: 1)).cgColor
      panel.contentView?.layer?.borderColor = NSColor.separatorColor.cgColor
    }
    moveHighlight(false)
  }
  @objc func clicked() {
    if table.clickedRow >= 0 && table.clickedRow == table.selectedRow { activateSelection() }
  }
  @objc func scrolled() { moveHighlight(false) }
  func tableViewSelectionDidChange(_ notification: Notification) { moveHighlight(true) }
  func moveHighlight(_ animate: Bool) {
    let row = table.selectedRow
    guard row >= 0 && row < table.numberOfRows else {
      highlight.isHidden = true
      return
    }
    let cellRect = table.rect(ofRow: row)
    let rect = table.convert(
      NSRect(x: 2, y: cellRect.maxY - 46, width: table.bounds.width - 4, height: 46), to: viewport)
    let from = highlight.layer?.presentation()?.frame.origin.y ?? highlight.frame.origin.y
    let slide =
      animate && !highlight.isHidden && panel.isVisible && abs(from - rect.minY) < 110
      && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    highlight.isHidden = false
    highlight.frame = rect
    if slide {
      let anim = CABasicAnimation(keyPath: "transform.translation.y")
      anim.fromValue = from - rect.minY
      anim.toValue = 0
      anim.duration = 0.13
      anim.timingFunction = CAMediaTimingFunction(name: .easeOut)
      highlight.layer?.add(anim, forKey: "slide")
    } else {
      highlight.layer?.removeAnimation(forKey: "slide")
    }
    if selectedStyle != row {
      for i in [selectedStyle, row] where i >= 0 && i < table.numberOfRows {
        (table.view(atColumn: 0, row: i, makeIfNecessary: false) as? ResultCell)?.style(i == row)
      }
      selectedStyle = row
    }
  }
}
