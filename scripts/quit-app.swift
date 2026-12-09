import AppKit
import Foundation

let installedPath = "/Applications/Caburé.app"
let bundleIdentifier = "com.edgardmello.local.cabure"
// The app this one was renamed from; it must quit too so the new app can migrate its data.
let legacyBundleIdentifier = "com.oiloil.find"

if CommandLine.arguments.contains("--verify-launch") {
    // Launch reads the content index metadata before finishing, which takes over 15 s on a cold disk cache.
    let deadline = Date().addingTimeInterval(60)
    while Date() < deadline {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
        if running.contains(where: { $0.bundleURL?.path == installedPath && !$0.isTerminated && $0.isFinishedLaunching }) {
            exit(0)
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    fputs("Installed Caburé did not finish launching.\n", stderr)
    exit(1)
}

// NSRunningApplication avoids Apple Events and their Automation permission prompt.
let applications = [bundleIdentifier, legacyBundleIdentifier].flatMap(NSRunningApplication.runningApplications(withBundleIdentifier:))
for application in applications {
    guard application.terminate() else {
        fputs("\(application.localizedName ?? "The app") refused to quit. Installation cancelled.\n", stderr)
        exit(1)
    }
}
let deadline = Date().addingTimeInterval(30)
while applications.contains(where: { !$0.isTerminated }) && Date() < deadline {
    RunLoop.current.run(until: Date().addingTimeInterval(0.1))
}
if applications.contains(where: { !$0.isTerminated }) {
    fputs("The running app did not quit within 30 seconds. Installation cancelled.\n", stderr)
    exit(1)
}
