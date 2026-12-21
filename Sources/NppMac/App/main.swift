import AppKit

let application = NSApplication.shared
let appDelegate = AppDelegate()

if CommandLine.arguments.contains("--selftest") {
    application.setActivationPolicy(.accessory)
    exit(SelfTest.run())
}

application.delegate = appDelegate
application.setActivationPolicy(.regular)
application.run()
