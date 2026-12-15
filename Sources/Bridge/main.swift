import AppKit

MainActor.assumeIsolated {
    // One Bridge at a time: a second launch (`open -n`, or the binary run directly) hands
    // over to the one already running.
    if let id = Bundle.main.bundleIdentifier,
       let running = NSRunningApplication.runningApplications(withBundleIdentifier: id)
           .first(where: { $0 != NSRunningApplication.current }) {
        running.activate()
        exit(0)
    }
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    app.run()
}
