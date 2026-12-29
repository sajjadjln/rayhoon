import Cocoa

extension Launcher {
  func selfTest() {
    let list = Entry.discover()
    precondition(list.count > 5, "Discovery failed")
    let bound = register(0)
    buildMenu()
    precondition(status.menu != nil && !register(999))
    print("Default shortcut registered: \(bound)")
    let preview = CommandLine.arguments.contains("--preview")
    if preview {
      prefs.pins = ["com.apple.Terminal", "com.microsoft.VSCode", "com.apple.finder"].compactMap {
        bundle in list.first { $0.bundle == bundle }?.id
      }
      prefs.recents =
        [Entry.focus.id]
        + ["com.apple.iCal", "com.apple.Notes"].compactMap { bundle in
          list.first { $0.bundle == bundle }?.id
        }
    }
    publish(list)
    show()
    func capture(_ name: String) {
      let view = panel.contentView!
      view.layoutSubtreeIfNeeded()
      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
      view.cacheDisplay(in: view.bounds, to: rep)
      try! rep.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: ".build/\(name).png"))
    }
    if preview {
      DispatchQueue.main.asyncAfter(deadline: .now() + 8.5) {
        capture("preview")
        self.details()
      }
    }
    // Return to the main queue between captures so IOKit can deliver the charge.
    DispatchQueue.main.asyncAfter(deadline: .now() + (preview ? 9.5 : 1.2)) {
      let t = self.table
      let field = self.field
      // Preserve the original benchmark warm-up for comparable footprint and timing.
      let benchmark = CommandLine.arguments.contains("--bench")
      func query(_ s: String) {
        field.stringValue = s
        self.refresh()
        if benchmark { return }
        self.panel.contentView?.layoutSubtreeIfNeeded()
        let expected = self.target == nil ? self.hits.count : self.actions.count
        precondition(t.numberOfRows == expected, "Stale result count")
        if expected == 0 { return }
        precondition(t.selectedRow == 0, "Query did not select the first hit")
        for i in 0..<min(expected, 6) {
          precondition(t.rect(ofRow: i).height == self.rowHeight(i), "Stale section height")
          let cell = t.view(atColumn: 0, row: i, makeIfNecessary: true) as! ResultCell
          let title = self.target == nil ? self.hits[i].name : self.actions[i]
          precondition(cell.title.stringValue == title, "Stale result")
          precondition(cell.heading.stringValue == (self.headings[i] ?? ""), "Stale heading")
          precondition(cell.accessibilityLabel()?.hasPrefix(title) == true)
          let path = self.target == nil ? self.hits[i].path : ""
          precondition(cell.iconKey == path, "Stale icon request")
        }
      }
      guard t.numberOfRows == list.count + 1, self.panel.isKeyWindow,
        let editor = field.currentEditor() as? NSTextView
      else {
        print("FAIL initial panel state, rows", t.numberOfRows, "expected", list.count + 1,
          "key", self.panel.isKeyWindow, "editor", field.currentEditor() != nil,
          "empty input", field.stringValue.isEmpty)
        exit(2)
      }
      if preview {
        capture("details")
        self.details()
      }
      self.prefs = Preferences()
      self.rebuild()
      query("")
      self.details()
      precondition(self.expanded && self.meters.allSatisfy { !$0.isHidden })
      self.details()
      query("focus")
      self.activateSelection()
      precondition(self.deadline != nil && !self.countdown.isHidden)
      self.focus()
      precondition(self.deadline == nil)
      query("128 * 4")
      precondition(self.hits.first?.name == "512")
      self.activateSelection()
      precondition(field.stringValue == "512")
      query("")
      editor.insertText("calnedar", replacementRange: NSRange(location: 0, length: 0))
      precondition(field.stringValue == "calnedar")

      precondition(self.hits.first?.bundle == "com.apple.iCal", "Calendar typo recovery failed")
      let calendar = self.hits[0]
      _ = self.control(
        field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:)))
      precondition(self.openedForTest == calendar.id)
      self.switchMode()
      precondition(!self.actions.contains("Uninstall…"))
      query("pin")
      self.activateSelection()
      precondition(self.prefs.pins == [calendar.id] && field.stringValue == "calnedar")
      query("")
      precondition(self.hits.first?.id == calendar.id)
      self.prefs.aliases[calendar.id] = "schedule-test"
      let data = try! JSONEncoder().encode(self.prefs)
      let saved = try! JSONDecoder().decode(Preferences.self, from: data)
      precondition(saved.pins == [calendar.id] && saved.aliases[calendar.id] == "schedule-test")
      self.rebuild()
      query("schedule-test")
      precondition(self.hits.first?.id == calendar.id)
      if !benchmark {
        precondition((t.view(atColumn: 0, row: 0, makeIfNecessary: true) as? ResultCell)?
          .detail.stringValue.contains("schedule-test") == true)
        var priorities = Preferences()
        priorities.pins = [list[2].id, "missing", list[0].id]
        priorities.recents = [list[0].id, list[3].id, Entry.focus.id]
        let ordered = priorities.ordered(list)
        precondition(ordered == [list[2], list[0], list[3], .focus, list[1]] + list.dropFirst(4))
        priorities.pins.insert(Entry.focus.id, at: 1)
        precondition(priorities.ordered(list).prefix(4) == [list[2], .focus, list[0], list[3]])
        query("")
        self.select(list.count)
        for text in ["c", "cal", "calnedar", "100*4", "focus", "qzzzzzz", "", "s", "sa", ""] {
          query(text)
        }
        self.switchMode()
        query("op")
        query("edit")
        self.switchMode()
      }
      query("qzzzzzzzzzzzzzzzzzz")
      self.openedForTest = nil
      self.activateSelection()
      precondition(self.openedForTest == nil && t.numberOfRows == 0)
      query("")
      _ = self.control(field, textView: editor, doCommandBy: #selector(NSResponder.moveDown(_:)))
      precondition(t.selectedRow == 1)
      self.switchMode()
      self.switchMode()
      precondition(t.selectedRow == 1)
      if let thirdParty = list.first(where: { $0.canUninstall && $0.removalIdentity() != nil }) {
        self.target = thirdParty
        query("uninstall")
        precondition(self.actions == ["Uninstall…"])
        precondition(thirdParty.removalIdentity() == thirdParty.removalIdentity())
        print("PASS uninstall filter and bundle identity (dry run)")
      }
      self.dismiss(false)
      self.startSampling()
      precondition(self.sampler == nil && self.shrink == nil)
      if !benchmark { self.delayed = Array(list.dropLast()) }
      self.show()
      precondition(field.stringValue.isEmpty && self.panel.isVisible)
      if !benchmark {
        precondition(self.delayed == nil && self.apps.count == list.count - 1)
        precondition(self.table.numberOfRows == list.count)
        // Dismiss during a cold icon load, then reopen the retained home rows.
        self.iconQueue.isSuspended = true
        self.icons.removeAllObjects()
        query("qzzzzzzzzzzzzzzzzzz")
        query("")
        let pending = self.fetching
        precondition(!pending.isEmpty)
        self.dismiss(false)
        precondition(self.fetching.isEmpty && self.sampler == nil)
        self.show()
        self.panel.contentView?.layoutSubtreeIfNeeded()
        precondition(!pending.isDisjoint(with: self.fetching), "Missing icon retry")
        self.iconQueue.isSuspended = false
        print("PASS pending icons cancelled and retried on reopen")
        self.testFiles(capture: capture)
      }
      print(
        "PASS discovery=\(list.count) focus typo dispatch-dry-run pin alias no-match navigation actions dismiss reopen"
      )
      if benchmark {
        self.benchmark()
      } else if CommandLine.arguments.contains("--spotlight") {
        self.testSpotlight()
      } else {
        NSApp.terminate(nil)
      }
    }
  }
}
