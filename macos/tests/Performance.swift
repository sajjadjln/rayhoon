import Cocoa

extension Launcher {
  func benchmark() {
    let clock = { ProcessInfo.processInfo.systemUptime }
    let queries = [
      "c", "ca", "cal", "caln", "calned", "calnedar", "s", "sa", "saf", "safa", "notes", "x", "qzz",
      "focus", "100*4", "",
    ]
    var records = ["stage,iteration,ms"]
    func measure(_ name: String, _ count: Int, _ block: (Int) -> Void) {
      var values = [Double]()
      for i in 0..<count {
        autoreleasepool {
          let before = clock()
          block(i)
          let ms = (clock() - before) * 1000
          values.append(ms)
          records.append("\(name),\(i),\(ms)")
        }
      }
      values.sort()
      print(
        name, count, "p50", values[count / 2 - 1], "p95", values[count * 95 / 100 - 1], "p99",
        values[count * 99 / 100 - 1], "worst", values.last!)
    }
    measure("rank", 10000) { i in _ = self.index.matches(queries[i % queries.count]) }
    measure("edit", 1000) { i in
      self.field.stringValue = queries[i % queries.count]
      self.refresh()
      self.panel.contentView?.layoutSubtreeIfNeeded()
    }
    self.field.stringValue = ""
    self.refresh()
    print("Visible MiB", footprintMB(), "CPU", self.cpu)
    func pump() {
      let until = Date(timeIntervalSinceNow: 0.005)
      while Date() < until,
        let e = NSApp.nextEvent(matching: .any, until: until, inMode: .default, dequeue: true)
      { NSApp.sendEvent(e) }
      NSApp.updateWindows()
    }
    self.dismiss(false)
    var misses = 0
    measure("restore", 100) { _ in
      self.show()
      self.panel.displayIfNeeded()
      let until = clock() + 0.12
      while (!self.panel.isKeyWindow || self.field.currentEditor() == nil) && clock() < until {
        pump()
      }
      if !self.panel.isKeyWindow || self.field.currentEditor() == nil { misses += 1 }
      self.dismiss(false)
    }
    print("Focus failures", misses)
    try! records.joined(separator: "\n").write(
      toFile: ".build/performance.csv", atomically: true, encoding: .utf8)
    DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
      precondition(self.sampler == nil && self.field.currentEditor() == nil)
      let t = clock()
      let before = processCPU()
      DispatchQueue.main.asyncAfter(deadline: .now() + 60) {
        let duration = clock() - t
        print(
          "Hidden", duration, "seconds, CPU %", (processCPU() - before) * 100 / duration,
          "footprint MiB", footprintMB(), "timer off", self.sampler == nil)
        NSApp.terminate(nil)
      }
    }
  }
}
