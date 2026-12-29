import Foundation

// Exercises the real index without opening any results or logging file names.
func benchmarkFiles() {
  let search = FileSearch()
  let workload = ["do", ".pdf", "readme", "cal", ".swift", "scree", ".png", "rayhoon",
                  "rayhoon swift", ".txt", "no-match-63827xyz"]
  let clock = { ProcessInfo.processInfo.systemUptime }
  var times = [Double]()
  var firstPage = [Double]()
  var hits = 0
  func summarize(_ name: String, _ values: [Double]) {
    let sorted = values.sorted()
    print(name, sorted.count, "ms p50", sorted[sorted.count / 2],
          "p95", sorted[Int(ceil(Double(sorted.count) * 0.95)) - 1], "max", sorted.last!)
  }
  var refinements = [Double]()
  let edits = [".swif", ".swift", ".swif", ".swi"]
  func refine(_ i: Int) {
    if i == 100 {
      summarize("Refinements and backspaces", refinements)
      exit(hits == 0 ? 1 : 0)
    }
    let start = clock()
    search.update(edits[i % edits.count]) {
      if case .searching = search.state { return }
      guard case .ready = search.state else { exit(1) }
      refinements.append((clock() - start) * 1000)
      refine(i + 1)
    }
  }
  func run(_ index: Int) {
    if index == workload.count * 5 {
      print("Nonempty", hits)
      if !firstPage.isEmpty { summarize("First matches", firstPage) }
      summarize("Independent searches", times)
      search.update(".swi") { if case .ready = search.state { refine(0) } }
      return
    }
    let start = clock()
    var first: Double?
    search.update(workload[index % workload.count]) {
      let duration = (clock() - start) * 1000
      if case .searching = search.state {
        first = duration
        return
      }
      guard case .ready(let items, _) = search.state else {
        print("Spotlight unavailable at sample", index)
        exit(1)
      }
      print(index, items.count, duration, first ?? (items.isEmpty ? -1 : duration))
      times.append(duration)
      if !items.isEmpty {
        hits += 1
        firstPage.append(first ?? duration)
      }
      run(index + 1)
    }
  }
  run(0)
  dispatchMain()
}
