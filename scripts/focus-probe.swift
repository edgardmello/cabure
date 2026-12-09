// Drives the real keyboard and mouse against the installed Caburé, with Finder frontmost and a file of its own
// selected, and reports which app receives keys after each step. Keys reaching Finder while the panel is up
// means previews act on Finder's selection instead of Caburé's results.
//
//   swift scripts/focus-probe.swift [query]
//
// Needs Accessibility permission for the terminal. Takes over the keyboard for about a minute: don't type.
import AppKit
import ApplicationServices

let query = CommandLine.arguments.dropFirst().first ?? "AppIcon.icns"
let defaults = UserDefaults(suiteName: "com.edgardmello.local.cabure")
let hotKeyCode = CGKeyCode(defaults?.object(forKey: "hotKeyCode") as? Int ?? 3)
let hotKeyFlags: CGEventFlags = {
    let carbon = defaults?.object(forKey: "hotKeyModifiers") as? Int ?? 768
    var flags: CGEventFlags = []
    if carbon & 0x100 != 0 { flags.insert(.maskCommand) }
    if carbon & 0x200 != 0 { flags.insert(.maskShift) }
    if carbon & 0x800 != 0 { flags.insert(.maskAlternate) }
    if carbon & 0x1000 != 0 { flags.insert(.maskControl) }
    return flags
}()

let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("CabureFocusProbe")
let finderFile = root.appendingPathComponent("finder-selected.txt")
let source = CGEventSource(stateID: .hidSystemState)

func wait(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
func key(_ code: CGKeyCode, _ flags: CGEventFlags = []) {
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)!
        event.flags = flags
        event.post(tap: .cghidEventTap)
        usleep(30_000)
    }
}
func type(_ text: String) {
    for var unit in text.utf16 {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down)!
            // Without this the letter inherits the modifiers of the previous shortcut, so "x" after ⌘Y arrives as ⌘X.
            event.flags = []
            event.keyboardSetUnicodeString(stringLength: 1, unicodeString: &unit)
            event.post(tap: .cghidEventTap)
            usleep(25_000)
        }
    }
}
func click(_ point: CGPoint) {
    for type in [CGEventType.leftMouseDown, .leftMouseUp] {
        CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)!.post(tap: .cghidEventTap)
        usleep(60_000)
    }
}

struct Window { let owner: String; let bounds: CGRect }
func windows() -> [Window] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.compactMap { info in
        let owner = (info[kCGWindowOwnerName as String] as? String ?? "").precomposedStringWithCanonicalMapping
        guard owner == "Finder" || owner == "Caburé" else { return nil }
        let b = info[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
        return Window(owner: owner, bounds: CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0))
    }
}
/// Quick Look panels have no title, so they are told apart by owner and by not being a Finder browser or the search panel.
func previews(of owner: String) -> [Window] {
    let all = windows().filter { $0.owner == owner && $0.bounds.width > 100 }
    let browsers = Set(finderBrowserFrames)
    return owner == "Finder" ? all.filter { !browsers.contains($0.bounds) } : all.filter { $0.bounds != panelFrame }
}
func keysGoTo() -> String {
    var app: CFTypeRef?
    guard AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(), kAXFocusedApplicationAttribute as CFString, &app) == .success,
          let app else { return "nobody" }
    var pid: pid_t = 0
    AXUIElementGetPid(app as! AXUIElement, &pid)
    return NSRunningApplication(processIdentifier: pid)?.localizedName?.precomposedStringWithCanonicalMapping ?? "pid \(pid)"
}

/// Role of the element that has Caburé's keyboard focus, read through Accessibility.
func caburéFocusedRole() -> String {
    guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.edgardmello.local.cabure").first else { return "no app" }
    let element = AXUIElementCreateApplication(app.processIdentifier)
    var focused: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, kAXFocusedUIElementAttribute as CFString, &focused) == .success, let focused else { return "none" }
    var role: CFTypeRef?
    AXUIElementCopyAttributeValue(focused as! AXUIElement, kAXRoleAttribute as CFString, &role)
    return role as? String ?? "unknown"
}
func panelBounds() -> CGRect? {
    windows().filter { $0.owner == "Caburé" }.max(by: { $0.bounds.width < $1.bounds.width })?.bounds
}

var finderBrowserFrames: [CGRect] = []
var panelFrame = CGRect.zero
var failures: [String] = []
var panelUp = false
func step(_ name: String, expectPreview: Bool? = nil, expectField: Bool? = nil) {
    let keys = keysGoTo()
    let cabure = previews(of: "Caburé").count, finder = previews(of: "Finder").count
    print("[\(name)] keys→\(keys) focus=\(caburéFocusedRole()) caburéPreview=\(cabure) finderPreview=\(finder)")
    if finder > 0 { failures.append("\(name): Finder's Quick Look is open") }
    if panelUp && keys != "Caburé" { failures.append("\(name): keys go to \(keys) while the panel is up") }
    if let expectPreview, expectPreview != (cabure > 0) { failures.append("\(name): Caburé preview \(expectPreview ? "missing" : "still open")") }
    if let expectField, expectField != (caburéFocusedRole() == "AXTextField") {
        failures.append("\(name): focus \(expectField ? "should be" : "should not be") in the search field")
    }
}

guard AXIsProcessTrusted() else { print("Grant Accessibility permission to this terminal first."); exit(1) }
try? FileManager.default.removeItem(at: root)
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
try "Finder's own file".write(to: finderFile, atomically: true, encoding: .utf8)
defer { try? FileManager.default.removeItem(at: root) }

NSWorkspace.shared.activateFileViewerSelecting([finderFile]); wait(2)
finderBrowserFrames = windows().filter { $0.owner == "Finder" }.map(\.bounds)
step("Finder frontmost")

key(hotKeyCode, hotKeyFlags); wait(1.5)
guard let panel = windows().filter({ $0.owner == "Caburé" }).max(by: { $0.bounds.width < $1.bounds.width }), panel.bounds.width > 400 else {
    print("ABORT: the hotkey did not show the Caburé panel"); exit(2)
}
panelFrame = panel.bounds; panelUp = true
step("hotkey shows the panel")
type(query); wait(2.5); step("typed \(query)")
key(125); wait(0.5); key(49); wait(1.5); step("Down + Space", expectPreview: true)
key(125); wait(1); step("Down inside the preview", expectPreview: true)
if let preview = previews(of: "Caburé").first { click(CGPoint(x: preview.bounds.midX, y: preview.bounds.midY)); wait(1) }
step("click on the preview")
key(49); wait(1.5); step("Space after the click")
key(16, .maskCommand); wait(1.5); step("Cmd+Y")
key(16, .maskCommand); wait(1.5); step("Cmd+Y again", expectPreview: false)
// The side preview lives inside the search panel: clicking it must not move the keyboard focus off the results.
let listRole = caburéFocusedRole()
key(35, [.maskCommand, .maskShift]); wait(1.5)
panelFrame = panelBounds() ?? panelFrame
step("Shift+Cmd+P opens the side preview")
click(CGPoint(x: panelFrame.maxX - panelFrame.width * 0.2, y: panelFrame.midY)); wait(1)
step("click on the side preview")
if caburéFocusedRole() != listRole { failures.append("click on the side preview: focus moved from \(listRole) to \(caburéFocusedRole())") }
key(35, [.maskCommand, .maskShift]); wait(1.5)
panelFrame = panelBounds() ?? panelFrame
step("Shift+Cmd+P closes the side preview")
// Going back to the search field closes the floating preview, whichever way you go.
key(16, .maskCommand); wait(1.5); step("Cmd+Y before Tab", expectPreview: true, expectField: false)
key(48); wait(1); step("Tab goes to the field", expectPreview: false, expectField: true)
key(48); wait(1); step("Tab goes back to the results", expectField: false)
key(48, .maskShift); wait(1); step("Shift+Tab goes to the field", expectField: true)
key(48, .maskShift); wait(1); step("Shift+Tab goes back to the results", expectField: false)
key(16, .maskCommand); wait(1.5); step("Cmd+Y before Cmd+L", expectPreview: true)
key(37, .maskCommand); wait(1); step("Cmd+L goes to the field", expectPreview: false, expectField: true)
key(48); wait(1); key(16, .maskCommand); wait(1.5); step("Cmd+Y before typing", expectPreview: true, expectField: false)
type("x"); wait(1.5); step("typing goes to the field", expectPreview: false, expectField: true)
key(53); wait(0.3); key(53); wait(1)
panelUp = false
step("Esc Esc hides the panel")
if windows().contains(where: { $0.owner == "Caburé" && $0.bounds == panelFrame }) { failures.append("Esc Esc: the panel is still on screen") }

print(failures.isEmpty ? "PASS" : "FAIL\n- " + failures.joined(separator: "\n- "))
exit(failures.isEmpty ? 0 : 1)
