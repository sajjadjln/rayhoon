import CoreServices
import Foundation

struct FileQuery {
  let text: String
  let terms: [String]
  let expression: String

  static func fold(_ value: String) -> String {
    value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
  }

  init?(_ input: String) {
    guard input.utf8.count <= 1024, !input.contains("/"), !input.contains("\0") else { return nil }
    let words = input.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    guard !words.isEmpty, words.count <= 32 else { return nil }
    text = Self.fold(words.joined(separator: " "))
    terms = words.map(Self.fold)
    // Only the surrounding wildcards are operators. Never interpret a pasted
    // file name as a Spotlight expression.
    expression = words.map { word in
      var literal = ""
      for c in word.unicodeScalars {
        if "\\\"*?".unicodeScalars.contains(c) { literal += "\\" }
        literal.unicodeScalars.append(c)
      }
      return "kMDItemFSName == \"*\(literal)*\"cd"
    }.joined(separator: " && ")
  }

  func refines(_ other: FileQuery) -> Bool {
    other.terms.allSatisfy { old in terms.contains { $0.contains(old) } }
  }

  // The input is already newest first. Stable sorting preserves recency
  // within each relevance tier, including equal names in different folders.
  func ranked(_ candidates: [Entry]) -> [Entry] {
    var matches = [(Int, Entry)]()
    for item in candidates {
      let name = Self.fold(item.name)
      guard terms.allSatisfy({ name.contains($0) }) else { continue }
      let tier: Int
      if name == text { tier = 0 }
      else if (name as NSString).deletingPathExtension == text { tier = 1 }
      else if name.hasPrefix(text) { tier = 2 }
      else if name.hasPrefix(terms[0]) { tier = 3 }
      else if name.contains(text) { tier = 4 }
      else { tier = 5 }
      matches.append((tier, item))
    }
    return matches.sorted { $0.0 < $1.0 }.map { $0.1 }
  }
}

// All Spotlight state, including cancellation and metadata reads, lives on
// one serial queue. The UI accepts only the latest request's snapshot.
final class FileSearch {
  enum State {
    case idle, searching([Entry]), unavailable, invalid, ready([Entry], limited: Bool)

    static func results(_ query: FileQuery, _ candidates: [Entry], capped: Bool) -> State {
      let matches = query.ranked(candidates)
      return .ready(Array(matches.prefix(32)), limited: capped || matches.count > 32)
    }
  }
  private let queue = DispatchQueue(label: "rayhoon.files", qos: .userInitiated)
  private let limit = 256
  private var active: MDQuery?
  private var observer: NSObjectProtocol?
  private var progress: NSObjectProtocol?
  private var pending: DispatchWorkItem?
  private struct Snapshot {
    let query: FileQuery
    let items: [Entry]
    let capped: Bool
    let expires = ProcessInfo.processInfo.systemUptime + 5

    func covers(_ next: FileQuery) -> Bool {
      // A prefix that hit Spotlight's limit may be missing the very
      // file a longer query would find. Only reuse it for backspacing.
      query.text == next.text || (!capped && next.refines(query))
    }
  }
  private var cache = [Snapshot]()
  private var generation = 0
  private(set) var holding = false
  private(set) var input = ""
  private(set) var state = State.idle

  func update(_ value: String, onChange: @escaping () -> Void) {
    guard value != input else { return }
    input = value
    holding = false
    generation += 1
    let ticket = generation
    // Keep matching rows selectable between keystrokes. Only recheck the
    // visible snapshot (at most 32 names), never touch the disk here.
    let query = FileQuery(value)
    switch state {
    case _ where value.isEmpty: state = .idle
    case .ready(let rows, _), .searching(let rows):
      state = .searching(query?.ranked(rows) ?? [])
    default: state = .searching([])
    }
    queue.async {
      self.stop()
      guard !value.isEmpty else {
        self.cache.removeAll()
        return
      }
      func deliver(_ result: State) {
        DispatchQueue.main.async {
          guard self.generation == ticket else { return }
          if self.holding, case .searching(let rows) = self.state {
            // Complete the list below the rows being navigated.
            if case .ready(let found, let limited) = result {
              let ids = Set(rows.map(\.path))
              let combined = rows + found.filter { !ids.contains($0.path) }
              self.state = .ready(Array(combined.prefix(32)), limited: limited || combined.count > 32)
            } else {
              self.state = .ready(rows, limited: true)
            }
          } else {
            self.state = result
          }
          onChange()
        }
      }
      guard let query else { return deliver(.invalid) }
      let now = ProcessInfo.processInfo.systemUptime
      self.cache.removeAll { $0.expires <= now }
      if let snapshot = self.cache.last(where: { $0.covers(query) }) {
        return deliver(.results(query, snapshot.items, capped: snapshot.capped))
      }
      let work = DispatchWorkItem {
        self.start(query, preview: { rows in
          DispatchQueue.main.async {
            guard self.generation == ticket, case .searching([]) = self.state else { return }
            self.state = .searching(rows)
            onChange()
          }
        }, deliver: deliver)
      }
      self.pending = work
      self.queue.asyncAfter(deadline: .now() + .milliseconds(16), execute: work)
    }
  }

  // Once the user navigates a provisional list, don't move its targets.
  func holdSelection() {
    guard case .searching(let rows) = state, !rows.isEmpty else { return }
    holding = true
  }

  private func stop() {
    pending?.cancel()
    pending = nil
    if let observer { NotificationCenter.default.removeObserver(observer) }
    observer = nil
    if let progress { NotificationCenter.default.removeObserver(progress) }
    progress = nil
    if let active { MDQueryStop(active) }
    active = nil
  }

  private func start(_ query: FileQuery, preview: @escaping ([Entry]) -> Void,
                     deliver: @escaping (State) -> Void) {
    pending = nil
    let home = NSHomeDirectory()
    // Scope before applying the cap so dot directories and Library caches
    // don't consume the entire candidate budget for a common name.
    // Including type in the sort keys makes it available in the query
    // snapshot, avoiding a separate metadata request for every path.
    guard let children = try? FileManager.default.contentsOfDirectory(atPath: home),
      let md = MDQueryCreate(nil, query.expression as CFString, nil,
                             [kMDItemFSContentChangeDate!, kMDItemContentType!] as CFArray)
    else { return deliver(.unavailable) }
    var roots = children.filter { !$0.hasPrefix(".") && $0 != "Library" }.map { home + "/" + $0 }
    roots += [home + "/Library/CloudStorage", home + "/Library/Mobile Documents"]
    MDQuerySetSearchScope(md, roots as CFArray, 0)
    MDQuerySetMaxCount(md, limit)
    MDQuerySetSortOptionFlagsForAttribute(md, kMDItemFSContentChangeDate,
                                          kMDQueryReverseSortOrderFlag.rawValue)
    MDQuerySetDispatchQueue(md, queue)
    MDQuerySetBatchingParameters(md, MDQueryBatchingParams(
      first_max_num: 16, first_max_ms: 35, progress_max_num: 128,
      progress_max_ms: 45, update_max_num: 128, update_max_ms: 100))
    active = md
    // On slow queries, paint one early page while Spotlight finishes.
    // Skip it if a prior snapshot already supplied matching rows.
    progress = NotificationCenter.default.addObserver(
      forName: Notification.Name(kMDQueryProgressNotification as String), object: md, queue: nil
    ) { [weak self] _ in
      self?.queue.async {
        guard let self, self.active === md, let progress = self.progress,
          !MDQueryIsGatheringComplete(md) else { return }
        let count = MDQueryGetResultCount(md)
        guard count > 0 else { return }
        NotificationCenter.default.removeObserver(progress)
        self.progress = nil
        let rows = query.ranked(self.read(md, count: min(32, count)))
        if !rows.isEmpty { preview(rows) }
      }
    }
    observer = NotificationCenter.default.addObserver(
      forName: Notification.Name(kMDQueryDidFinishNotification as String), object: md, queue: nil
    ) { [weak self] _ in
      self?.queue.async {
        guard let self, self.active === md else { return }
        let count = MDQueryGetResultCount(md)
        let items = self.read(md, count: min(self.limit, count))
        self.stop()
        let capped = count >= self.limit
        if self.cache.count == 6 { self.cache.removeFirst() }
        self.cache.append(Snapshot(query: query, items: items, capped: capped))
        deliver(.results(query, items, capped: capped))
      }
    }
    guard MDQueryExecute(md, 0) else {
      stop()
      return deliver(.unavailable)
    }
    let timeout = DispatchWorkItem {
      self.stop()
      deliver(.unavailable)
    }
    pending = timeout
    queue.asyncAfter(deadline: .now() + 4, execute: timeout)
  }

  private func read(_ md: MDQuery, count: Int) -> [Entry] {
    var seen = Set<String>()
    var items = [Entry]()
    for i in 0..<count {
      guard let raw = MDQueryGetResultAtIndex(md, i) else { continue }
      let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
      guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String,
        !path.contains("/."), !path.lowercased().contains(".app/"),
        !path.lowercased().hasSuffix(".app"), seen.insert(path).inserted else { continue }
      let kind = MDQueryGetAttributeValueOfResultAtIndex(md, kMDItemContentType, i).flatMap {
        Unmanaged<AnyObject>.fromOpaque($0).takeUnretainedValue() as? String
      }
      items.append(Entry(path: path, name: (path as NSString).lastPathComponent,
                         bundle: "", fileIsDirectory: kind == "public.folder"))
    }
    return items
  }
}
