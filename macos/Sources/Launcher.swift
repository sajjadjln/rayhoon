import Carbon
import Cocoa

private weak var running: Launcher?
private let shortcuts: [(String, Int, UInt32)] = [
  ("⌃⌥⌘Y", 16, UInt32(controlKey | optionKey | cmdKey)),
  ("⌥Space", 49, UInt32(optionKey)),
  ("⌃Space", 49, UInt32(controlKey)),
  ("⌃⌥Space", 49, UInt32(controlKey | optionKey)),
  ("⌘Space", 49, UInt32(cmdKey)),
]
final class Launcher: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTableViewDelegate,
  NSTableViewDataSource, NSTextFieldDelegate
{
  let panel = Sheet(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  let field = NSTextField()
  let footer = NSTextField(labelWithString: "")
  let empty = NSTextField(labelWithString: "")
  let table = ResultsTable()
  let graph = Graph(frame: .zero), signal = NSButton(),
    cpuTitle = NSTextField(labelWithString: "CPU"), reading = NSTextField(labelWithString: "—")
  let meters = (0..<3).map { _ in Meter(frame: .zero) }
  let countdown = NSTextField(labelWithString: "")
  let actionButton = NSButton(title: "Actions    ⇥", target: nil, action: nil)
  let filesButton = NSButton(title: "Files   ⌘F", target: nil, action: nil)
  let files = FileSearch()
  var fileMode = false
  let stopButton = NSButton(title: "End focus", target: nil, action: nil)
  let rules = [NSBox(), NSBox()], scroll = NSScrollView(), viewport = NSView(),
    highlight = Highlight(), lens = NSImageView(), leaf = NSImageView()
  var expanded = false, cpu: Double = -1
  var readingBattery = false
  let physicalMemory = ProcessInfo.processInfo.physicalMemory
  var sampler: Timer?, lastTicks: Ticks?, deadline: Date?
  var selectedStyle = -1
  var headings = [Int: String]()
  var shrink: Timer?
  var lastLayout = -1
  var appliedLayout: SheetLayout?
  var layoutKey: Int {
    let n = min(6, table.numberOfRows)
    return max(72, 46 * n + 26 * headings.keys.filter { $0 < n }.count) + (expanded ? 54 : 0)
      + (deadline == nil ? 0 : 38)
  }
  let iconQueue = OperationQueue()
  var fetching = Set<String>()
  var iconGeneration = 0
  var homeReady = false
  var pinnedCount = 0

  let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  let store = UserDefaults.standard
  var prefs = Preferences()
  var apps = [Entry]()
  var index = Index([], aliases: [:])
  var hits = [Entry]()
  var actions = [String]()
  var target: Entry?
  var previousQuery = ""
  var previousApp: NSRunningApplication?
  var hot: EventHotKeyRef?
  var lastScan = Date.distantPast
  var presented = false
  var loading = false
  var scanGeneration = 0
  var modal = false
  var interacted = false
  var delayed: [Entry]?
  var duplicateNames = Set<String>()
  let icons = NSCache<NSString, NSImage>()
  var testing = false
  var openedForTest: String?

  func applicationDidFinishLaunching(_ note: Notification) {
    running = self
    testing = CommandLine.arguments.contains("--self-test")
    // Keep the most recent page of search results warm.
    icons.countLimit = 32
    iconQueue.maxConcurrentOperationCount = 2
    iconQueue.qualityOfService = .userInitiated
    setupPanel()
    if testing {
      selfTest()
      return
    }
    if let raw = store.data(forKey: "preferences.v1"),
      let saved = try? JSONDecoder().decode(Preferences.self, from: raw)
    {
      prefs = saved
    }
    status.button?.image = NSImage(
      systemSymbolName: "leaf.fill", accessibilityDescription: "Rayhoon")
    status.button?.toolTip = "Rayhoon"
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, _, _ in
        running?.toggle()
        return noErr
      }, 1,
      [
        EventTypeSpec(
          eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
      ], nil, nil)
    let migrating = CommandLine.arguments.contains("--use-command-space")
    let ok = register(migrating ? 4 : prefs.shortcut)
    if migrating && !ok { _ = register(prefs.shortcut) }
    buildMenu()
    if let data = store.data(forKey: "catalog.v1"),
      let old = try? JSONDecoder().decode([Entry].self, from: data)
    {
      publish(old, persist: false)
    }
    rescan()
    if !migrating || !ok { show() }
    if !ok { warn("Shortcut unavailable. Choose a different shortcut from the leaf menu.") }
    for name in [
      NSWorkspace.didWakeNotification, NSWorkspace.didMountNotification,
      NSWorkspace.didUnmountNotification,
    ] {
      NSWorkspace.shared.notificationCenter.addObserver(
        self, selector: #selector(environmentChanged(_:)), name: name, object: nil)
    }
  }
  func applicationWillTerminate(_ notification: Notification) {
    if let hot { UnregisterEventHotKey(hot) }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return true
  }
  func save() {
    guard !testing, let data = try? JSONEncoder().encode(prefs) else { return }
    store.set(data, forKey: "preferences.v1")
  }
  func register(_ i: Int) -> Bool {
    guard shortcuts.indices.contains(i) else { return false }
    if hot != nil && i == prefs.shortcut { return true }
    let key = shortcuts[i]
    var candidate: EventHotKeyRef?
    guard
      RegisterEventHotKey(
        UInt32(key.1), key.2, EventHotKeyID(signature: 0x5241_5948, id: UInt32(i + 1)),
        GetApplicationEventTarget(), i == 4 ? UInt32(kEventHotKeyExclusive) : 0, &candidate) == noErr
    else { return false }
    if let old = hot { UnregisterEventHotKey(old) }
    hot = candidate
    prefs.shortcut = i
    save()
    return true
  }
  func buildMenu() {
    let menu = NSMenu()
    func add(_ title: String, _ action: Selector) -> NSMenuItem {
      let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
      item.target = self
      return item
    }
    _ = add("Open Rayhoon     " + (hot == nil ? "" : shortcuts[prefs.shortcut].0), #selector(show))
    _ = add("Search Files…", #selector(showFiles))
    let choices = NSMenu()
    for (i, key) in shortcuts.enumerated() {
      let item = choices.addItem(withTitle: key.0, action: #selector(bind(_:)), keyEquivalent: "")
      item.target = self
      item.tag = i
      item.state = hot != nil && i == prefs.shortcut ? .on : .off
    }
    menu.setSubmenu(choices, for: add("Shortcut", #selector(show)))
    _ = add("Refresh Applications", #selector(rescan))
    _ = add("Clear Recent Applications", #selector(clearRecent))
    menu.addItem(.separator())
    _ = add("Quit Rayhoon", #selector(quit))
    status.menu = menu
  }
  @objc func bind(_ item: NSMenuItem) {
    if register(item.tag) {
      buildMenu()
    } else {
      warn("That shortcut is in use. Your current shortcut is unchanged.")
    }
  }
  @objc func quit() { NSApp.terminate(nil) }
  @objc func clearRecent() {
    guard !prefs.recents.isEmpty else { return }
    prefs.recents = []
    save()
    rebuild()
    if presented { refresh() }
  }
  @objc func environmentChanged(_ note: Notification) {
    if presented { rescan() } else { lastScan = .distantPast }
  }
  @objc func rescan() {
    guard !loading else { return }
    loading = true
    let generation = scanGeneration
    // A scan can start while the last snapshot is waiting for dismissal.
    let previous = delayed ?? apps
    let writeCache = !testing
    DispatchQueue.global(qos: .utility).async {
      let list = Entry.discover()
      let changed = list != previous
      let data = changed && writeCache ? try? JSONEncoder().encode(list) : nil
      DispatchQueue.main.async {
        guard generation == self.scanGeneration else { return }
        self.lastScan = Date()
        self.loading = false
        if let data { self.store.set(data, forKey: "catalog.v1") }
        if !changed && !self.index.entries.isEmpty {
          if self.apps.isEmpty && self.fileQuery == nil { self.footer.stringValue = "Rayhoon" }
          return
        }
        if self.panel.isVisible
          && (self.interacted || !self.field.stringValue.isEmpty || self.target != nil
            || self.table.selectedRow > 0)
          && !self.apps.isEmpty
        {
          self.delayed = list
        } else {
          self.publish(list, persist: false)
        }
      }
    }
  }
  func publish(_ list: [Entry], persist: Bool = true) {
    delayed = nil
    apps = list
    if persist && !testing, let data = try? JSONEncoder().encode(list) {
      store.set(data, forKey: "catalog.v1")
    }
    var seen = Set<String>()
    duplicateNames.removeAll(keepingCapacity: true)
    for app in list where !seen.insert(app.name).inserted { duplicateNames.insert(app.name) }
    rebuild()
    if presented { refresh() }
  }
  func rebuild() {
    homeReady = false
    index = Index(prefs.ordered(apps), aliases: prefs.aliases)
    let pins = Set(prefs.pins)
    pinnedCount = index.entries.prefix { pins.contains($0.id) }.count
  }
  func toggle() {
    guard !modal else { return }
    if panel.isVisible { dismiss(true) } else { show() }
  }
  @objc func show() {
    guard !modal else { return }
    if !presented, let list = delayed { publish(list, persist: false) }
    presented = true
    lastLayout = -1
    if !panel.isVisible && !testing && !loading && Date().timeIntervalSince(lastScan) > 120 {
      rescan()
    }
    if let front = NSWorkspace.shared.frontmostApplication,
      front.processIdentifier != ProcessInfo.processInfo.processIdentifier
    {
      previousApp = front
    }
    updateClock()
    if homeReady && field.stringValue.isEmpty && target == nil {
      layoutSheet()
      select(0)
    } else {
      refresh()
    }
    // Prepare the field editor while hidden so bringing the panel forward
    // doesn't trigger a second visible focus and layout pass.
    panel.makeFirstResponder(field)
    panel.makeKeyAndOrderFront(nil)
    if field.currentEditor() == nil { panel.makeFirstResponder(field) }
    startSampling()
  }
  func dismiss(_ restore: Bool) {
    guard presented else { return }
    presented = false
    files.update("") {}
    fileMode = false
    interacted = false
    let front = previousApp
    previousApp = nil
    shrink?.invalidate()
    shrink = nil
    stopSampling()
    expanded = false
    highlight.layer?.removeAllAnimations()
    panel.orderOut(nil)
    panel.makeFirstResponder(nil)
    if !fetching.isEmpty {
      iconGeneration += 1
      iconQueue.cancelAllOperations()
      // The next open must retry placeholders retained in AppKit's row views.
      table.enumerateAvailableRowViews { view, _ in
        if let cell = view.view(atColumn: 0) as? ResultCell, self.fetching.contains(cell.iconKey) {
          cell.content = nil
          self.homeReady = false
        }
      }
      fetching.removeAll(keepingCapacity: true)
    }
    target = nil
    if hits.first?.isFile == true {
      hits.removeAll()
      headings.removeAll()
      table.reloadData()
    }
    if !field.stringValue.isEmpty { field.stringValue = "" }
    previousQuery = ""
    if restore && NSApp.isActive { front?.activate(options: []) }
  }
  func windowDidResignKey(_ notification: Notification) {
    if panel.isVisible && !modal { dismiss(false) }
  }
  func warn(_ message: String) {
    modal = true
    NSApp.activate(ignoringOtherApps: true)
    let alert = NSAlert()
    alert.messageText = message
    alert.runModal()
    modal = false
    if panel.isVisible {
      panel.makeKeyAndOrderFront(nil)
      panel.makeFirstResponder(field)
    }
  }
  func controlTextDidChange(_ obj: Notification) {
    interacted = true
    refresh()
  }
  func refresh(keep: String? = nil) {
    let q = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    let oldCount = table.numberOfRows
    let oldHeadings = headings.keys
    headings = [:]
    let fileText = fileQuery
    var message = loading && apps.isEmpty ? "Finding applications…" : "Rayhoon"
    var hint = "No results. Try a different name."
    homeReady = q.isEmpty && target == nil && fileText == nil
    if let item = target {
      let pin = prefs.pins.contains(item.id) ? "Unpin" : "Pin"
      var commands =
        item.isFocus
        ? [deadline == nil ? "Start focus" : "End focus", pin, "Edit Alias"]
        : ["Open", "Show in Finder", pin, "Edit Alias", "Copy Path"]
      if item.isFile {
        commands = ["Open", "Show in Finder", "Copy Path"]
      } else if item.canUninstall { commands.append("Uninstall…") }
      actions = commands.filter { q.isEmpty || $0.localizedCaseInsensitiveContains(q) }
      headings[0] = item.name
    } else if let fileText {
      files.update(fileText) { [weak self] in
        guard let self, self.presented, self.target == nil else { return }
        let row = self.table.selectedRow
        let preserve = self.files.holding && self.hits.indices.contains(row)
        self.refresh(keep: preserve ? self.hits[row].id : nil)
      }
      hits = []
      message = "Files   ·   Spotlight"
      switch files.state {
      case .idle: hint = "Type a file or folder name, or an extension like .pdf"
      case .searching(let rows):
        hits = rows
        hint = "Searching files…"
        if !rows.isEmpty { headings[0] = "Files and folders   ·   Searching…" }
      case .unavailable: hint = "Spotlight unavailable. Check indexing and try again."
      case .invalid: hint = "Try a shorter name without a folder path."
      case .ready(let results, let limited):
        hits = results
        hint = "No matches in indexed folders. Try another name."
        if !results.isEmpty {
          headings[0] = limited ? "Files and folders   ·   Top matches" : "Files and folders"
          message = "⌘↵  Show in Finder      ⌥⌘C  Copy path"
        }
      }
    } else if q.isEmpty {
      hits = index.entries
      let n = pinnedCount
      if n > 0 { headings[0] = "Pinned" }
      if n < hits.count { headings[n] = "Suggestions" }
    } else {
      hits = index.matches(q)
      let lower = q.lowercased()
      let aliasMatch = hits.first.map { prefs.aliases[$0.id]?.lowercased() == lower } ?? false
      if !aliasMatch, let value = Entry.calculation(q) { hits = [value] }
      if ["focus", "timer", "pomodoro"].contains(lower)
        && !hits.contains(where: { prefs.aliases[$0.id]?.lowercased() == lower })
      {
        hits.removeAll { $0.isFocus }
        hits.insert(.focus, at: 0)
      }
      headings[0] = "Results"
    }
    if target == nil && fileText == nil { files.update("") {} }
    if empty.stringValue != hint { empty.stringValue = hint }
    if footer.stringValue != message { footer.stringValue = message }
    filesButton.isHidden = target != nil
    let scopeTitle = fileText == nil ? "Files   ⌘F" : "Apps   ⌘F"
    if filesButton.title != scopeTitle { filesButton.title = scopeTitle }
    let buttonTitle = target == nil ? "Actions   ⇥" : "Back   esc"
    if actionButton.title != buttonTitle { actionButton.title = buttonTitle }
    let placeholder = target != nil ? "Search actions…" :
      (fileText != nil ? "Search files and folders…" : "Search anything…")
    if field.placeholderAttributedString?.string != placeholder {
      field.placeholderAttributedString = NSAttributedString(
        string: placeholder,
        attributes: [
          .foregroundColor: NSColor.secondaryLabelColor, .font: NSFont.systemFont(ofSize: 20),
        ])
      field.setAccessibilityLabel(placeholder)
      table.setAccessibilityLabel(target != nil ? "Actions" : (fileText != nil ? "Files" : "Applications"))
      lens.image = NSImage(systemSymbolName: fileText == nil ? "magnifyingglass" : "folder",
                           accessibilityDescription: nil)
    }
    let count = numberOfRows(in: table)
    // AppKit inserts/removes individual rows on a count change. Reloading
    // is cheaper for the full catalog and invalidates moved section heights.
    if oldHeadings != headings.keys || (count != oldCount && max(count, oldCount) > 32) {
      selectedStyle = -1
      table.reloadData()
    } else {
      if count != oldCount {
        NSAnimationContext.runAnimationGroup { context in
          context.duration = 0
          table.noteNumberOfRowsChanged()
        }
      }
      table.enumerateAvailableRowViews { rowView, row in
        if row >= 0, row < count, let cell = rowView.view(atColumn: 0) as? ResultCell {
          self.configure(cell, row: row)
        }
      }
    }
    if count == 0 { highlight.isHidden = true }
    empty.isHidden = table.numberOfRows > 0
    actionButton.isHidden = target == nil && (hits.isEmpty || hits.first?.isAnswer == true)
    // Keep the text field anchored during bursts. Only shrinking waits.
    if case .searching = files.state, fileText != nil, lastLayout > layoutKey {
      shrink?.invalidate()
      shrink = nil
    } else if panel.isVisible && layoutKey < lastLayout {
      if let shrink {
        shrink.fireDate = Date().addingTimeInterval(0.115)
      } else {
        shrink = Timer.scheduledTimer(withTimeInterval: 0.115, repeats: false) { [weak self] _ in
          guard let self else { return }
          self.shrink = nil
          if self.panel.isVisible && self.layoutKey != self.lastLayout { self.layoutSheet() }
        }
      }
    } else {
      shrink?.invalidate()
      shrink = nil
      if lastLayout != layoutKey { layoutSheet() }
    }
    if table.numberOfRows > 0 {
      select(keep.flatMap { key in hits.firstIndex { $0.id == key } } ?? 0)
      moveHighlight(false)
    }
  }
  func rowHeight(_ i: Int) -> CGFloat { headings[i] == nil ? 46 : 72 }
  func tableView(_ t: NSTableView, heightOfRow row: Int) -> CGFloat { rowHeight(row) }
  func select(_ i: Int, scroll: Bool = true) {
    let n = table.numberOfRows
    guard n > 0 else { return }
    let row = (i + n) % n
    if table.selectedRow != row {
      table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
    }
    if scroll && (row != 0 || self.scroll.contentView.bounds.minY != 0) {
      table.scrollRowToVisible(row)
    }
  }
  func requestIcon(_ path: String, for cell: ResultCell) {
    cell.iconKey = path
    if let cached = icons.object(forKey: path as NSString) {
      cell.icon.image = cached
      return
    }
    cell.icon.contentTintColor = .tertiaryLabelColor
    cell.icon.image = NSImage(systemSymbolName: "app", accessibilityDescription: nil)
    guard presented else {
      cell.content = nil
      homeReady = false
      return
    }
    guard fetching.insert(path).inserted else { return }
    let generation = iconGeneration
    iconQueue.addOperation { [weak self] in
      let image = NSWorkspace.shared.icon(forFile: path)
      DispatchQueue.main.async {
        guard let self, self.iconGeneration == generation else { return }
        self.fetching.remove(path)
        self.icons.setObject(image, forKey: path as NSString)
        self.table.enumerateAvailableRowViews { _, i in
          if let visible = self.table.view(atColumn: 0, row: i, makeIfNecessary: false)
            as? ResultCell, visible.iconKey == path
          {
            visible.icon.contentTintColor = nil
            visible.icon.image = image
          }
        }
      }
    }
  }
  func numberOfRows(in tableView: NSTableView) -> Int { target == nil ? hits.count : actions.count }
  func tableView(_ t: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
    let id = NSUserInterfaceItemIdentifier("ResultRow")
    let view = t.makeView(withIdentifier: id, owner: nil) as? SelectedRow ?? SelectedRow()
    view.identifier = id
    return view
  }
  func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
    let id = NSUserInterfaceItemIdentifier("Result")
    let cell = t.makeView(withIdentifier: id, owner: nil) as? ResultCell ?? ResultCell(frame: .zero)
    cell.identifier = id
    configure(cell, row: row)
    return cell
  }
  func configure(_ cell: ResultCell, row: Int) {
    cell.style(row == table.selectedRow)
    let heading = headings[row] ?? ""
    if cell.heading.stringValue != heading {
      cell.heading.stringValue = heading
      cell.setAccessibilityHelp(heading.isEmpty ? nil : heading)
      cell.needsDisplay = true
    }
    let content: ResultCell.Content
    if target != nil {
      content = .action(actions[row])
    } else {
      let app = hits[row]
      if app.isFile {
        content = .file(app)
      } else if app.isFocus {
        content = .focus(running: deadline != nil)
      } else if app.isAnswer {
        content = .answer(app.name)
      } else {
        content = .app(app, alias: prefs.aliases[app.id], duplicate: duplicateNames.contains(app.name))
      }
    }
    guard cell.content != content else { return }
    cell.content = content
    cell.iconKey = ""
    cell.icon.contentTintColor = nil
    cell.toolTip = nil
    cell.detail.alignment = .right
    cell.title.lineBreakMode = .byTruncatingTail
    switch content {
    case .file(let file):
      cell.title.stringValue = file.name
      cell.title.lineBreakMode = .byTruncatingMiddle
      cell.detail.alignment = .left
      let parent = (file.path as NSString).deletingLastPathComponent
      cell.detail.stringValue = (parent as NSString).abbreviatingWithTildeInPath
      cell.toolTip = file.path
      cell.icon.image = NSImage(systemSymbolName: file.fileSymbol, accessibilityDescription: nil)
        ?? NSImage(systemSymbolName: "doc", accessibilityDescription: nil)
      cell.icon.contentTintColor = file.fileIsDirectory == true ? .systemBlue : .pulse
    case .action(let title):
      cell.title.stringValue = title
      cell.detail.stringValue = ""
      cell.icon.image = NSImage(
        systemSymbolName: title == "Uninstall…" ? "trash" : "arrow.turn.down.right",
        accessibilityDescription: nil)
    case .app(let app, let alias, let duplicate):
      cell.title.stringValue = app.name
      var details = alias.map { [$0] } ?? []
      if duplicate { details.append(app.url.deletingLastPathComponent().path) }
      cell.detail.stringValue = details.joined(separator: "   ·   ")
      cell.toolTip = app.path
      requestIcon(app.path, for: cell)
    case .focus(let running):
      cell.title.stringValue = Entry.focus.name
      cell.detail.stringValue = running ? "End focus" : "25 min"
      cell.icon.image = NSImage(systemSymbolName: "moon.stars.fill", accessibilityDescription: nil)
      cell.icon.contentTintColor = .systemPurple
    case .answer(let answer):
      cell.title.stringValue = answer
      cell.detail.stringValue = "Use result"
      cell.icon.image = NSImage(systemSymbolName: "equal.square.fill", accessibilityDescription: nil)
      cell.icon.contentTintColor = .pulse
    }
    cell.setAccessibilityLabel(cell.title.stringValue + " " + cell.detail.stringValue)
    cell.needsDisplay = true
  }
  func control(_ control: NSControl, textView tv: NSTextView, doCommandBy command: Selector) -> Bool
  {
    if tv.hasMarkedText() { return false }
    interacted = true
    switch command {
    case #selector(NSResponder.moveDown(_:)):
      files.holdSelection()
      select(table.selectedRow + 1)
    case #selector(NSResponder.moveUp(_:)):
      files.holdSelection()
      select(table.selectedRow - 1)
    case #selector(NSResponder.insertNewline(_:)): activateSelection()
    case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertBacktab(_:)):
      switchMode()
    case #selector(NSResponder.cancelOperation(_:)):
      escape()
    default: return false
    }
    return true
  }
  @objc func switchMode() {
    if let app = target {
      target = nil
      field.stringValue = previousQuery
      refresh(keep: app.id)
    } else if hits.indices.contains(table.selectedRow) && !hits[table.selectedRow].isAnswer {
      files.holdSelection()
      target = hits[table.selectedRow]
      previousQuery = field.stringValue
      field.stringValue = ""
      refresh()
    }
    panel.makeFirstResponder(field)
  }
  @objc func activateSelection() {
    let row = table.selectedRow
    if let item = target {
      guard actions.indices.contains(row) else { return }
      switch actions[row] {
      case "Start focus", "End focus":
        switchMode()
        focus()
      case "Open": launch(item)
      case "Show in Finder": fileAction(item, reveal: true)
      case "Copy Path": fileAction(item, reveal: false)
      case "Edit Alias": editAlias(item)
      case "Uninstall…": uninstall(item)
      default:
        if prefs.pins.contains(item.id) {
          prefs.pins.removeAll { $0 == item.id }
        } else {
          prefs.pins.insert(item.id, at: 0)
        }
        save()
        rebuild()
        switchMode()
      }
    } else if hits.indices.contains(row) {
      let item = hits[row]
      if item.isFocus {
        focus()
      } else if item.isAnswer {
        field.stringValue = item.name
        refresh()
        panel.makeFirstResponder(field)
        field.selectText(nil)
      } else {
        launch(item)
      }
    }
  }
  func editAlias(_ item: Entry) {
    modal = true
    NSApp.activate(ignoringOtherApps: true)
    let box = NSAlert()
    box.messageText = "Alias for " + item.name
    box.informativeText = "Type the alias to find this app first. Leave it empty to remove it."
    let edit = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 26))
    edit.stringValue = prefs.aliases[item.id] ?? ""
    edit.setAccessibilityLabel("App alias")
    box.accessoryView = edit
    box.addButton(withTitle: "Save")
    box.addButton(withTitle: "Cancel")
    box.window.initialFirstResponder = edit
    let answer = box.runModal()
    modal = false
    panel.makeKeyAndOrderFront(nil)
    panel.makeFirstResponder(field)
    startSampling()
    if answer == .alertFirstButtonReturn {
      let alias = edit.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !prefs.conflict(alias, for: item), alias.count <= 48 else {
        warn("Use a unique alias up to 48 characters.")
        return
      }
      prefs.aliases[item.id] = alias.isEmpty ? nil : alias
      save()
      rebuild()
      switchMode()
    }
  }
  func launch(_ item: Entry) {
    if item.isFile {
      if testing { openedForTest = item.id; return }
      dismiss(false)
      NSWorkspace.shared.open(item.url, configuration: .init()) { _, error in
        if let error { DispatchQueue.main.async { self.warn(error.localizedDescription) } }
      }
      return
    }
    guard let app = Bundle(url: item.url), app.bundleIdentifier ?? "" == item.bundle,
      app.executableURL != nil
    else {
      warn("This application has changed or moved. Refreshing applications.")
      dismiss(false)
      rescan()
      return
    }
    if testing {
      openedForTest = item.id
      return
    }
    dismiss(false)
    NSWorkspace.shared.openApplication(at: item.url, configuration: .init()) { app, error in
      DispatchQueue.main.async {
        if app != nil {
          guard self.prefs.recents.first != item.id else { return }
          self.prefs.record(item)
          self.save()
          self.rebuild()
        } else {
          self.warn(error?.localizedDescription ?? "The application could not open.")
        }
      }
    }
  }
}

extension Launcher {
  var fileQuery: String? {
    guard target == nil else { return nil }
    let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    if fileMode { return text }
    guard text.first == "/", text.prefix(6).lowercased() == "/files" else { return nil }
    let suffix = text.dropFirst(6)
    guard suffix.isEmpty || suffix.first?.isWhitespace == true else { return nil }
    return suffix.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  @objc func showFiles() {
    guard !modal else { return }
    fileMode = true
    homeReady = false
    show()
  }

  @objc func toggleFiles() {
    guard target == nil else { return }
    if let query = fileQuery {
      fileMode = false
      field.stringValue = query
    } else {
      fileMode = true
    }
    refresh()
    panel.makeFirstResponder(field)
    let end = field.stringValue.utf16.count
    field.currentEditor()?.selectedRange = NSRange(location: end, length: 0)
  }

  func escape() {
    if target != nil { switchMode() }
    else if fileQuery != nil { toggleFiles() }
    else { dismiss(true) }
  }

  func fileShortcut(reveal: Bool) {
    let row = table.selectedRow
    guard hits.indices.contains(row), hits[row].isFile else { return }
    fileAction(hits[row], reveal: reveal)
  }

  func fileAction(_ item: Entry, reveal: Bool) {
    if testing { openedForTest = (reveal ? "reveal:" : "copy:") + item.path; return }
    if reveal {
      dismiss(false)
      NSWorkspace.shared.activateFileViewerSelecting([item.url])
    } else {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(item.path, forType: .string)
      dismiss(true)
    }
  }
}
