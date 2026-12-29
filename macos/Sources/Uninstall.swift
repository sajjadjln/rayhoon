import Cocoa

extension Entry {
  var canUninstall: Bool {
    let parent = url.deletingLastPathComponent().path
    return !bundle.isEmpty && !bundle.hasPrefix("com.apple.") && bundle != Bundle.main.bundleIdentifier
      && url.pathExtension.lowercased() == "app"
      && (parent == "/Applications" || parent == NSHomeDirectory() + "/Applications")
  }

  func removalIdentity() -> AnyHashable? {
    guard canUninstall, url.resolvingSymlinksInPath().path == path,
      let info = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist")),
      info["CFBundleIdentifier"] as? String == bundle,
      info["CFBundlePackageType"] as? String == "APPL",
      let values = try? url.resourceValues(forKeys: [.fileResourceIdentifierKey, .isApplicationKey]),
      values.isApplication == true,
      let identifier = values.fileResourceIdentifier as? AnyHashable
    else { return nil }
    return identifier
  }
}

extension Launcher {
  func uninstall(_ item: Entry) {
    guard !testing, let identity = item.removalIdentity() else {
      warn("This application is no longer available for removal.")
      return
    }
    modal = true
    NSApp.activate(ignoringOtherApps: true)
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = "Move \(item.name) to the Trash?"
    alert.informativeText = item.path + "\n\nSettings and support files will stay on this Mac."
    alert.addButton(withTitle: "Cancel").keyEquivalent = "\r"
    alert.addButton(withTitle: "Move to Trash").hasDestructiveAction = true
    let result = alert.runModal()
    modal = false
    panel.makeKeyAndOrderFront(nil)
    panel.makeFirstResponder(field)
    guard result == .alertSecondButtonReturn else { return }
    guard NSRunningApplication.runningApplications(withBundleIdentifier: item.bundle).isEmpty else {
      warn("Quit \(item.name) before moving it to the Trash.")
      return
    }
    guard item.removalIdentity() == identity else {
      warn("The application changed. Rescan and try again.")
      return
    }
    do {
      try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
    } catch {
      warn(error.localizedDescription)
      return
    }
    scanGeneration += 1
    loading = false
    target = nil
    previousQuery = ""
    field.stringValue = ""
    prefs.recents.removeAll { $0 == item.id }
    prefs.pins.removeAll { $0 == item.id }
    prefs.aliases.removeValue(forKey: item.id)
    save()
    publish(apps.filter { $0.id != item.id })
    rescan()
  }
}
