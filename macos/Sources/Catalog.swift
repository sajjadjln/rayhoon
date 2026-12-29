import Cocoa

struct Entry: Codable, Equatable {
  let path: String
  let name: String
  let bundle: String
  var fileIsDirectory: Bool?
  var isFile: Bool { fileIsDirectory != nil }
  var url: URL { URL(fileURLWithPath: path, isDirectory: fileIsDirectory ?? true) }
  var id: String { bundle.isEmpty ? path : bundle + "|" + path }

  // Read only unlocalized launch metadata. Constructing a Bundle and resolving
  // localized InfoPlist strings for every app leaves them cached after the scan.
  // Nonstandard layouts still use Foundation's executable lookup.
  private static func applicationID(at url: URL, path: String) -> String? {
    if let info = CFBundleCopyInfoDictionaryForURL(url as CFURL) as NSDictionary?,
      let identifier = info["CFBundleIdentifier"] as? String,
      let executable = info["CFBundleExecutable"] as? String, !executable.isEmpty,
      !executable.contains("/"), executable != ".", executable != "..",
      FileManager.default.isExecutableFile(atPath: path + "/Contents/MacOS/" + executable)
    {
      return info["LSBackgroundOnly"] as? Bool == true ? nil : identifier
    }
    guard let app = Bundle(url: url), app.executableURL != nil,
      app.object(forInfoDictionaryKey: "LSBackgroundOnly") as? Bool != true
    else { return nil }
    return app.bundleIdentifier ?? ""
  }

  static func discover() -> [Entry] {
    let fm = FileManager.default
    let ownPath = Bundle.main.bundleURL.resolvingSymlinksInPath().path
    let ownID = Bundle.main.bundleIdentifier
    let roots = [
      "/Applications", "/System/Applications", "/System/Library/CoreServices/Applications",
      fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path,
    ]
    var found = [String: Entry]()
    func scan(_ folder: URL, depth: Int) {
      guard
        let urls = try? fm.contentsOfDirectory(
          at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
          options: [.skipsHiddenFiles])
      else { return }
      for url in urls {
        if url.pathExtension.lowercased() == "app" {
          autoreleasepool {
            let path = url.resolvingSymlinksInPath().path
            guard path != ownPath, let bundle = applicationID(at: url, path: path),
              bundle != ownID else { return }
            let display = fm.displayName(atPath: url.path)
            let name = display.hasSuffix(".app") ? String(display.dropLast(4)) : display
            found[path] = Entry(path: path, name: name, bundle: bundle)
          }
        } else if depth > 0,
          let v = try? url.resourceValues(forKeys: [
            .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey,
          ]),
          v.isDirectory == true, v.isSymbolicLink != true, v.isPackage != true
        {
          scan(url, depth: depth - 1)
        }
      }
    }
    for path in roots { scan(URL(fileURLWithPath: path), depth: 3) }
    let finder = "/System/Library/CoreServices/Finder.app"
    if fm.fileExists(atPath: finder) {
      found[finder] = Entry(path: finder, name: "Finder", bundle: "com.apple.finder")
    }
    return found.values.sorted {
      let comparison = $0.name.localizedStandardCompare($1.name)
      return comparison == .orderedSame ? $0.path < $1.path : comparison == .orderedAscending
    }
  }
}

final class Index {
  private let handle = ray_new()!
  let entries: [Entry]
  init(_ apps: [Entry], aliases: [String: String]) {
    entries = apps
    for app in apps { ray_add(handle, app.name, aliases.isEmpty ? "" : aliases[app.id] ?? "") }
  }
  deinit { ray_free(handle) }
  func matches(_ text: String) -> [Entry] {
    withUnsafeTemporaryAllocation(of: Int.self, capacity: 32) { ids in
      let count = ray_search(handle, text, ids.baseAddress!)
      return ids.prefix(count).map { entries[$0] }
    }
  }
}

struct Preferences: Codable {
  var pins = [String]()
  var recents = [String]()
  var aliases = [String: String]()
  var shortcut = 0

  mutating func record(_ item: Entry) {
    let id = item.id
    recents.removeAll { $0 == id }
    recents.insert(id, at: 0)
    recents = Array(recents.prefix(12))
  }
  func ordered(_ apps: [Entry]) -> [Entry] {
    // Discovery already sorted the catalog. Only the priority prefix moves.
    if pins.isEmpty && recents.isEmpty { return [.focus] + apps }
    let priority = pins + recents.filter { $0 != Entry.focus.id } + [Entry.focus.id]
    let scores = Dictionary(priority.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
    var prefix = [Entry?](repeating: nil, count: priority.count)
    prefix[scores[Entry.focus.id]!] = .focus
    var rest = [Entry]()
    rest.reserveCapacity(apps.count)
    for app in apps {
      if let position = scores[app.id] {
        prefix[position] = app
      } else {
        rest.append(app)
      }
    }
    return prefix.compactMap { $0 } + rest
  }
  func conflict(_ value: String, for app: Entry) -> Bool {
    let normalized = value.lowercased().replacingOccurrences(of: "ي", with: "ی")
      .replacingOccurrences(of: "ك", with: "ک")
    return aliases.contains { key, alias in
      key != app.id
        && alias.lowercased().replacingOccurrences(of: "ي", with: "ی").replacingOccurrences(
          of: "ك", with: "ک") == normalized
    }
  }
}

extension Entry {
  static let focus = Entry(path: "", name: "Deep work", bundle: "rayhoon.focus")
  var isFocus: Bool { bundle == "rayhoon.focus" && path.isEmpty }
  var isAnswer: Bool { bundle == "rayhoon.answer" && path.isEmpty }
  static func calculation(_ text: String) -> Entry? {
    guard text.count <= 64 else { return nil }
    let s = text.replacingOccurrences(of: " ", with: "")
    guard let op = s.dropFirst().firstIndex(where: { "+-*/×÷".contains($0) }),
      let a = Double(s[..<op]), let b = Double(s[s.index(after: op)...]), a.isFinite, b.isFinite
    else { return nil }
    let result: Double
    switch s[op] {
    case "+": result = a + b
    case "-": result = a - b
    case "×", "*": result = a * b
    default:
      guard b != 0 else { return nil }
      result = a / b
    }
    guard result.isFinite else { return nil }
    return Entry(path: "", name: String(format: "%.12g", result), bundle: "rayhoon.answer")
  }
}
