import Cocoa

extension Launcher {
  func testFiles(capture: (String) -> Void) {
    func file(_ path: String, folder: Bool = false) -> Entry {
      Entry(path: NSHomeDirectory() + "/" + path, name: (path as NSString).lastPathComponent,
            bundle: "", fileIsDirectory: folder)
    }
    let examples = [
      file("Documents/Studio/Design notes.pdf"),
      file("Desktop/Design system", folder: true),
      file("Downloads/Design notes.pdf"),
      file("Documents/Studio/Design review – December.key"),
      file("Documents/Design archive.zip"),
      file("Pictures/Product design.png"),
    ]
    precondition(FileQuery("notes design")!.ranked(examples) == [examples[0], examples[2]])
    precondition(FileQuery("design")!.ranked(examples) == examples)
    precondition(FileQuery("design notes")!.ranked(examples).first == examples[0])
    let names = ["my cafe.pdf", "Café plan.pdf", "Cafe.txt", "CAFÉ"].map { file($0) }
    precondition(FileQuery("cafe")!.ranked(names) == names.reversed())
    precondition(FileQuery("طرح")!.ranked([file("طرح نهایی.pdf")]).count == 1)
    precondition(FileQuery(".PDF")!.ranked(examples).count == 2)
    precondition(FileQuery("a/b") == nil && FileQuery(String(repeating: "a", count: 1025)) == nil)
    precondition(FileQuery("notes design")!.refines(FileQuery("des")!))
    precondition(!FileQuery("des")!.refines(FileQuery("design")!))
    let escaped = FileQuery(#"a"*?\b"#)!
    precondition(escaped.expression == #"kMDItemFSName == "*a\"\*\?\\b*"cd"#)
    let many = (0..<300).map { file("Plan-\($0).md") }
    guard case .ready(let top, true) = FileSearch.State.results(FileQuery("plan")!, many, capped: false)
    else { fatalError("Missing query limit") }
    precondition(top.count == 32 && top.first == many.first)

    field.stringValue = "design"
    refresh()
    let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
      timestamp: 0, windowNumber: panel.windowNumber, context: nil,
      characters: "f", charactersIgnoringModifiers: "f", isARepeat: false, keyCode: 3)!
    precondition(panel.performKeyEquivalent(with: event))
    precondition(fileQuery == "design" && hits.isEmpty)
    // Render synthetic paths only. No user file names enter a preview.
    hits = examples
    headings = [0: "Files and folders"]
    footer.stringValue = "⌘↵  Show in Finder      ⌥⌘C  Copy path"
    actionButton.isHidden = false
    empty.isHidden = true
    table.reloadData()
    select(0)
    layoutSheet()
    panel.contentView?.layoutSubtreeIfNeeded()
    moveHighlight(false)
    for (i, item) in examples.enumerated() {
      let cell = table.view(atColumn: 0, row: i, makeIfNecessary: true) as! ResultCell
      precondition(cell.title.stringValue == item.name && cell.toolTip == item.path)
      precondition(cell.iconKey.isEmpty && cell.icon.image != nil)
      precondition(cell.accessibilityLabel()?.contains(item.name) == true)
    }
    if CommandLine.arguments.contains("--preview-files") { capture("files") }
    select(2)
    activateSelection()
    precondition(openedForTest == examples[2].id)
    func shortcut(_ key: String, _ code: UInt16, _ modifiers: NSEvent.ModifierFlags) {
      let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
        timestamp: 0, windowNumber: panel.windowNumber, context: nil,
        characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!
      precondition(panel.performKeyEquivalent(with: event))
    }
    shortcut("\r", 36, .command)
    precondition(openedForTest == "reveal:" + examples[2].path)
    shortcut("c", 8, [.command, .option])
    precondition(openedForTest == "copy:" + examples[2].path)
    switchMode()
    precondition(actions == ["Open", "Show in Finder", "Copy Path"])
    escape()
    escape()
    precondition(fileQuery == nil && field.stringValue == "design")
    field.stringValue = "/files"
    refresh()
    precondition(fileQuery == "" && hits.isEmpty && !empty.isHidden)
    field.stringValue = "/filesample"
    refresh()
    precondition(fileQuery == nil)
    field.stringValue = ""
    refresh()
    print("PASS file ranking, escaping, shortcuts, rows, dry-run actions and scope")
  }

  func testSpotlight() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
      print("FAIL Spotlight test timed out")
      exit(2)
    }
    func query(_ value: String) {
      field.stringValue = "/files " + value
      refresh()
    }
    func waitForResult(_ completion: @escaping () -> Void) {
      if case .searching = files.state {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) { waitForResult(completion) }
      } else {
        completion()
      }
    }
    // This test requires Spotlight to have indexed this source directory.
    query("readme")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
      for term in ["a", "file", "test", "filesearchtests"] { query(term) }
      waitForResult {
        precondition(self.hits.contains { $0.name == "FileSearchTests.swift" }, "Missing indexed test fixture")
        query("swift filesearchtests")
        precondition(self.hits.first?.name == "FileSearchTests.swift", "Lost instant refinement")
        self.files.holdSelection()
        waitForResult {
          precondition(self.hits.first?.isFile == true)
          self.switchMode()
          let selected = self.target!
          self.escape()
          precondition(self.hits[self.table.selectedRow] == selected)
          query("rayhoon-no-match-63827xyz")
          precondition(self.hits.isEmpty)
          self.openedForTest = nil
          self.activateSelection()
          precondition(self.openedForTest == nil)
          waitForResult {
            guard case .ready([], _) = self.files.state else { fatalError("Stale matches") }
            query("pdf")
            self.dismiss(false)
            self.show()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
              precondition(self.files.input.isEmpty && self.fileQuery == nil && self.homeReady)
              precondition(!self.hits.contains { $0.isFile })
              print("PASS live Spotlight, cancellation, refinement, selection and dismissal")
              NSApp.terminate(nil)
            }
          }
        }
      }
    }
  }
}
