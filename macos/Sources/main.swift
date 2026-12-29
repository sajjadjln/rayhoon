import Cocoa

if CommandLine.arguments.contains("--file-bench") { benchmarkFiles() }
let app = NSApplication.shared
let launcher = Launcher()
app.setActivationPolicy(.accessory)
app.delegate = launcher
app.run()
