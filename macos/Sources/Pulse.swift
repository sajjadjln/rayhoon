import Cocoa

extension NSColor {
  static let pulse = NSColor(name: nil) { appearance in
    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
      ? NSColor(srgbRed: 0.40, green: 0.91, blue: 0.73, alpha: 1)
      : NSColor(srgbRed: 0, green: 0.45, blue: 0.34, alpha: 1)
  }
}
final class Graph: NSView {
  let line = CAShapeLayer(), fill = CAShapeLayer(), dot = CALayer()
  private var samples = [CGFloat]()
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    for l in [fill, line, dot] { layer?.addSublayer(l) }
    line.lineWidth = 1.6
    line.fillColor = nil
    line.lineCap = .round
    dot.isHidden = true
    dot.bounds = CGRect(x: 0, y: 0, width: 5, height: 5)
    dot.cornerRadius = 2.5
    paint()
  }
  required init?(coder: NSCoder) { fatalError() }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    paint()
  }
  func paint() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      line.strokeColor = NSColor.pulse.cgColor
      fill.fillColor = NSColor.pulse.withAlphaComponent(0.13).cgColor
      dot.backgroundColor = NSColor.pulse.cgColor
    }
  }
  func stop() { for l in [line, fill, dot] { l.removeAllAnimations() } }
  func push(_ value: CGFloat) {
    dot.isHidden = false
    let y = 4 + sqrt(value) * 24
    if samples.isEmpty { samples = Array(repeating: y, count: 21) }
    samples.removeFirst()
    samples.append(y)
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 0, y: samples[0]))
    for i in 1...20 {
      let x = CGFloat(i) * 4
      path.addCurve(
        to: CGPoint(x: x, y: samples[i]), control1: CGPoint(x: x - 2, y: samples[i - 1]),
        control2: CGPoint(x: x - 2, y: samples[i]))
    }
    let area = path.mutableCopy()!
    area.addLine(to: CGPoint(x: 80, y: 0))
    area.addLine(to: .zero)
    area.closeSubpath()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let animate =
      line.path != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      && !ProcessInfo.processInfo.isLowPowerModeEnabled
    for (l, key, next) in [
      (line as CALayer, "path", path as Any), (fill, "path", area as Any),
      (dot, "position", NSValue(point: NSPoint(x: 80, y: y)) as Any),
    ] {
      if animate {
        let a = CABasicAnimation(keyPath: key)
        a.duration = 0.76
        a.fromValue = (l.presentation() ?? l).value(forKeyPath: key)
        a.toValue = next
        a.timingFunction = CAMediaTimingFunction(name: .linear)
        l.add(a, forKey: key)
      }
      l.setValue(next, forKeyPath: key)
    }
    CATransaction.commit()
  }
}
final class Meter: NSView {
  let label = NSTextField(labelWithString: "")
  let track = NSView(), bar = NSView()
  override init(frame: NSRect) {
    super.init(frame: frame)
    label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    addSubview(label)
    addSubview(track)
    track.addSubview(bar)
    for v in [track, bar] {
      v.wantsLayer = true
      v.layer?.cornerRadius = 2
    }
  }
  required init?(coder: NSCoder) { fatalError() }
  func set(_ name: String, _ fraction: Double, _ text: String? = nil) {
    let value = max(0, min(1, fraction))
    let detail = text ?? (fraction < 0 ? "—" : "\(Int((100*value).rounded()))%")
    let message = name + "   " + detail
    if label.stringValue != message { label.stringValue = message }
    label.frame = NSRect(x: 0, y: 13, width: bounds.width, height: 18)
    track.frame = NSRect(x: 0, y: 5, width: bounds.width, height: 4)
    bar.frame = NSRect(x: 0, y: 0, width: bounds.width * value, height: 4)
    track.layer?.backgroundColor = NSColor.separatorColor.cgColor
    bar.layer?.backgroundColor = NSColor.pulse.cgColor
  }
}

extension Launcher {
  func stopSampling() {
    sampler?.invalidate()
    sampler = nil
    lastTicks = nil
    graph.stop()
  }
  func startSampling() {
    guard presented && sampler == nil && panel.isVisible && panel.occlusionState.contains(.visible) else {
      return
    }
    sample()
    let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.sample() }
    timer.fireDate = Date().addingTimeInterval(0.16)
    timer.tolerance = 0.065
    RunLoop.main.add(timer, forMode: .common)
    sampler = timer
  }
  func windowDidChangeOcclusionState(_ notification: Notification) {
    if panel.occlusionState.contains(.visible) { startSampling() } else { stopSampling() }
  }
  func sample() {
    guard presented && panel.isVisible else {
      stopSampling()
      return
    }
    var ticks = Ticks()
    if cpuTicks(&ticks) != 0 {
      if let old = lastTicks {
        let busy = Double(ticks.busy &- old.busy)
        let idle = Double(ticks.idle &- old.idle)
        if busy + idle > 0 {
          cpu = busy / (busy + idle)
          graph.push(cpu)
          let percent = "\(Int((cpu*100).rounded()))%"
          if reading.stringValue != percent {
            reading.stringValue = percent
            signal.setAccessibilityLabel("CPU \(percent), toggle system details")
          }
        }
      }
      lastTicks = ticks
    }
    if expanded { updateDetails() }
    updateClock()
  }
  func updateDetails() {
    meters[0].set("CPU", cpu)
    let mem = memoryFraction(physicalMemory)
    let gb = Double(physicalMemory) / 1_073_741_824
    meters[1].set(
      "Memory", mem, mem < 0 ? "—" : String(format: "%.1f / %.0f GB", min(1, mem) * gb, gb))
    // Power-source queries can wait on IOKit. Keep at most one in flight.
    if meters[2].label.stringValue.isEmpty { meters[2].set("Battery", -1) }
    guard !readingBattery else { return }
    readingBattery = true
    DispatchQueue.global(qos: .utility).async {
      let charge = chargePercent()
      DispatchQueue.main.async {
        self.readingBattery = false
        guard self.presented && self.expanded else { return }
        self.meters[2].set("Battery", Double(charge) / 100)
      }
    }
  }
  @objc func details() {
    expanded.toggle()
    layoutSheet()
    if expanded { updateDetails() }
    panel.makeFirstResponder(field)
  }
  @objc func focus() {
    deadline = deadline == nil ? Date().addingTimeInterval(1500) : nil
    updateClock()
    layoutSheet()
    refresh()
    panel.makeFirstResponder(field)
  }
  func updateClock() {
    guard let deadline else { return }
    let left = Int(ceil(deadline.timeIntervalSinceNow))
    if left <= 0 {
      self.deadline = nil
      layoutSheet()
      refresh()
      return
    }
    countdown.stringValue = String(format: "Deep work    %02d:%02d", left / 60, left % 60)
  }
}
