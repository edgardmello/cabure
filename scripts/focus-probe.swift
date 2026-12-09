// Drives the real keyboard and mouse against the installed Caburé, with Finder frontmost and a file of its own
// selected, and checks after each step which app receives keys, where Caburé's focus is and which previews are
// open. Keys reaching Finder while the panel is up means previews act on Finder's selection instead of Caburé's.
//
//   swift scripts/focus-probe.swift [query]
//
// The query must find at least two files. Needs Accessibility permission for the terminal. Takes over the
// keyboard and mouse for about a minute and a half: don't type.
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

setvbuf(stdout, nil, _IONBF, 0) // print each step as it happens, even into a pipe

let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("CabureFocusProbe")
let finderFile = root.appendingPathComponent("finder-selected.txt")
let source = CGEventSource(stateID: .hidSystemState)

func finish(_ code: Int32) -> Never {
    try? FileManager.default.removeItem(at: root)
    exit(code)
}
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

// MARK: Reading the screen

func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value as? T
}
func frame(of element: AXUIElement) -> CGRect? {
    guard let position: AXValue = attribute(element, kAXPositionAttribute), let size: AXValue = attribute(element, kAXSizeAttribute)
    else { return nil }
    var origin = CGPoint.zero, extent = CGSize.zero
    AXValueGetValue(position, .cgPoint, &origin); AXValueGetValue(size, .cgSize, &extent)
    return CGRect(origin: origin, size: extent)
}
var caburé: AXUIElement? {
    NSRunningApplication.runningApplications(withBundleIdentifier: "com.edgardmello.local.cabure").first.map {
        let app = AXUIElementCreateApplication($0.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 1) // a busy app fails a read instead of stalling the run
        return app
    }
}
func caburéWindows() -> [(title: String, element: AXUIElement)] {
    guard let caburé, let list: [AXUIElement] = attribute(caburé, kAXWindowsAttribute) else { return [] }
    return list.map { ((attribute($0, kAXTitleAttribute) as String?) ?? "", $0) }
}
var searchPanelTitle: String?
/// Caburé's floating preview is the window titled with the previewed file's name.
func previewWindow() -> AXUIElement? {
    caburéWindows().first { $0.title != searchPanelTitle && !$0.title.isEmpty }?.element
}
func previewTitle() -> String? { previewWindow().flatMap { attribute($0, kAXTitleAttribute) } }
/// The full URL of the previewed file, since results can share a name.
func previewDocument() -> String? { previewWindow().flatMap { attribute($0, kAXDocumentAttribute) } }
func find(identifier: String, in element: AXUIElement, depth: Int = 0) -> AXUIElement? {
    if (attribute(element, kAXIdentifierAttribute) as String?) == identifier { return element }
    // The results table holds no preview, and walking it costs Caburé time with every row on screen.
    if (attribute(element, kAXRoleAttribute) as String?) == kAXTableRole { return nil }
    guard depth < 14, let children: [AXUIElement] = attribute(element, kAXChildrenAttribute) else { return nil }
    for child in children { if let found = find(identifier: identifier, in: child, depth: depth + 1) { return found } }
    return nil
}
/// Searched in the search panel only: walking the floating preview's remote content is slow.
func sidePreview() -> AXUIElement? {
    caburéWindows().first { $0.title == searchPanelTitle }.flatMap { find(identifier: "cabure.sidePreview", in: $0.element) }
}
func focusedElement() -> AXUIElement? { caburé.flatMap { attribute($0, kAXFocusedUIElementAttribute) } }
/// Role of the element that has Caburé's keyboard focus. The results list is not an accessibility element of its
/// own, so focus on it reads as the panel itself, AXWindow.
func focusedRole() -> String { focusedElement().flatMap { attribute($0, kAXRoleAttribute) } ?? "none" }
func fieldValue() -> String? {
    guard let field = focusedElement(), focusedRole() == "AXTextField" else { return nil }
    return attribute(field, kAXValueAttribute)
}
func fieldSelection() -> CFRange? {
    guard let field = focusedElement(), focusedRole() == "AXTextField",
          let value: AXValue = attribute(field, kAXSelectedTextRangeAttribute) else { return nil }
    var range = CFRange(); AXValueGetValue(value, .cfRange, &range)
    return range
}
func keysGoTo() -> String {
    guard let app: AXUIElement = attribute(AXUIElementCreateSystemWide(), kAXFocusedApplicationAttribute) else { return "nobody" }
    var pid: pid_t = 0
    AXUIElementGetPid(app, &pid)
    return NSRunningApplication(processIdentifier: pid)?.localizedName?.precomposedStringWithCanonicalMapping ?? "pid \(pid)"
}
struct Window { let owner: String; let bounds: CGRect }
func windows() -> [Window] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.map { info in
        let owner = (info[kCGWindowOwnerName as String] as? String ?? "").precomposedStringWithCanonicalMapping
        let b = info[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
        return Window(owner: owner, bounds: CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0))
    }
}
var finderBrowserFrames: Set<CGRect> = []
/// The system Quick Look panel, which Finder opens when it gets Space: any large Finder window that is not one of
/// its browsers, or a window of the Quick Look service.
func finderPreviews() -> Int {
    windows().filter { $0.bounds.width > 100 && (($0.owner == "Finder" && !finderBrowserFrames.contains($0.bounds)) || $0.owner == "QuickLookUIService") }.count
}
func panelOnScreen() -> Bool { windows().contains { $0.owner == "Caburé" && $0.bounds.width > 400 } }

// MARK: Steps

enum Focus { case field, results }
struct Expect {
    var preview: Bool?
    var focus: Focus?
    var side: Bool?
    var check: (() -> String?)?
}
var failures: [String] = []
var panelUp = false
var resultsRole = "AXWindow"

/// Waits up to 3 s for the expectations, then records the state and whatever still doesn't hold.
@discardableResult
func step(_ name: String, _ expect: Expect = Expect()) -> [String] {
    var problems: [String] = []
    let deadline = Date().addingTimeInterval(3)
    repeat {
        problems = []
        let keys = keysGoTo(), role = focusedRole(), preview = previewTitle()
        if !["Caburé", "Finder", "nobody"].contains(keys) {
            print("ABORT at \(name): \(keys) took the keyboard, so the run says nothing about Caburé. Run it again.")
            finish(3)
        }
        if finderPreviews() > 0 { problems.append("Finder's Quick Look is open") }
        if panelUp && keys != "Caburé" { problems.append("keys go to \(keys) while the panel is up") }
        if let want = expect.preview, want != (preview != nil) { problems.append("Caburé preview \(want ? "missing" : "still open")") }
        switch expect.focus {
        case .field? where role != "AXTextField": problems.append("focus is \(role), not the search field")
        case .results? where role != resultsRole: problems.append("focus is \(role), not the results (\(resultsRole))")
        default: break
        }
        if let want = expect.side, want != (sidePreview() != nil) { problems.append("side preview \(want ? "missing" : "still open")") }
        if let problem = expect.check?() { problems.append(problem) }
        if problems.isEmpty || Date() > deadline { break }
        wait(0.2)
    } while true
    print("\(Date().formatted(.dateTime.hour().minute().second())) [\(name)] keys→\(keysGoTo()) focus=\(focusedRole()) preview=\(previewDocument().flatMap { URL(string: $0)?.path } ?? "-") side=\(sidePreview() != nil ? 1 : 0) finder=\(finderPreviews())")
    failures += problems.map { "\(name): \($0)" }
    return problems
}

guard AXIsProcessTrusted() else { print("Grant Accessibility permission to this terminal first."); exit(1) }
try? FileManager.default.removeItem(at: root)
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
try "Finder's own file".write(to: finderFile, atomically: true, encoding: .utf8)

// A fresh Caburé, so a kind or scope left over from earlier use doesn't change what the query finds.
let bundleID = "com.edgardmello.local.cabure"
NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).forEach { $0.terminate() }
wait(2)
guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { print("ABORT: Caburé is not installed"); finish(2) }
NSWorkspace.shared.openApplication(at: appURL, configuration: { let c = NSWorkspace.OpenConfiguration(); c.activates = false; return c }())
wait(4)

NSWorkspace.shared.activateFileViewerSelecting([finderFile]); wait(2)
finderBrowserFrames = Set(windows().filter { $0.owner == "Finder" }.map(\.bounds))
step("Finder frontmost")

key(hotKeyCode, hotKeyFlags); wait(1)
panelUp = true
if !step("hotkey shows the panel", Expect(focus: .field)).isEmpty { print("ABORT: the hotkey did not show the Caburé panel"); finish(2) }
searchPanelTitle = caburéWindows().first?.title
type(query); wait(2)
step("typed \(query)", Expect(focus: .field, check: { fieldValue() == query ? nil : "field holds \(fieldValue() ?? "nothing")" }))

key(125); wait(0.5); key(49)
step("Down + Space", Expect(preview: true, focus: .results))
let first = previewDocument()
key(125)
step("Down inside the preview", Expect(preview: true, focus: .results, check: {
    previewDocument() != first ? nil : "still previewing \(first ?? "nothing")"
}))
if let preview = previewWindow().flatMap(frame(of:)) {
    click(CGPoint(x: preview.midX, y: preview.midY)); wait(0.8)
}
step("click on the preview", Expect(preview: true, focus: .results))
key(49); step("Space after the click", Expect(preview: false, focus: .results))
key(16, .maskCommand); step("Cmd+Y", Expect(preview: true, focus: .results))
key(16, .maskCommand); step("Cmd+Y again", Expect(preview: false, focus: .results))
key(16, .maskCommand); step("Cmd+Y before Esc", Expect(preview: true, focus: .results))
key(53); step("Esc closes only the preview", Expect(preview: false, focus: .results))
wait(1) // past the double-click interval, so the next Esc doesn't pair with this one

key(35, [.maskCommand, .maskShift]); step("Shift+Cmd+P opens the side preview", Expect(preview: false, focus: .results, side: true))
if let side = sidePreview().flatMap(frame(of:)) { click(CGPoint(x: side.midX, y: side.midY)); wait(0.8) }
step("click on the side preview", Expect(focus: .results, side: true))
key(35, [.maskCommand, .maskShift]); step("Shift+Cmd+P closes the side preview", Expect(focus: .results, side: false))

key(16, .maskCommand); step("Cmd+Y before Tab", Expect(preview: true, focus: .results))
key(48); step("Tab goes to the field", Expect(preview: false, focus: .field))
key(48); step("Tab goes back to the results", Expect(focus: .results))
key(16, .maskCommand); step("Cmd+Y before Shift+Tab", Expect(preview: true, focus: .results))
key(48, .maskShift); step("Shift+Tab goes to the field", Expect(preview: false, focus: .field))
key(48, .maskShift); step("Shift+Tab goes back to the results", Expect(focus: .results))
key(16, .maskCommand); step("Cmd+Y before Cmd+L", Expect(preview: true, focus: .results))
key(37, .maskCommand)
step("Cmd+L goes to the field with the query selected", Expect(preview: false, focus: .field, check: {
    guard let value = fieldValue(), let selection = fieldSelection() else { return "can't read the field" }
    let length = (value as NSString).length
    return selection.location == 0 && selection.length == length ? nil : "selected \(selection.location)+\(selection.length) of \(length)"
}))

// Changing the kind starts a new search, so it goes back to the field, closing the preview like any other way there.
key(48); wait(0.5); key(16, .maskCommand); step("Cmd+Y before the kind shortcuts", Expect(preview: true, focus: .results))
key(30, .maskCommand); step("Cmd+] next kind", Expect(preview: false, focus: .field))
key(33, .maskCommand); step("Cmd+[ previous kind", Expect(preview: false, focus: .field))
key(19, .maskCommand); step("Cmd+2 second kind", Expect(preview: false, focus: .field))
// ⌘[ rather than ⌘1 to go back to all kinds: a global shortcut, such as one set in Raycast, can take ⌘1 first.
key(33, .maskCommand); wait(1.5); step("Cmd+[ back to all kinds", Expect(preview: false, focus: .field))


key(48); step("Tab back to the results", Expect(focus: .results))
key(16, .maskCommand); step("Cmd+Y before typing", Expect(preview: true, focus: .results))
type("x")
step("typing goes to the field", Expect(preview: false, focus: .field, check: { fieldValue()?.hasSuffix("x") == true ? nil : "field holds \(fieldValue() ?? "nothing")" }))
key(53); wait(0.3); key(53)
panelUp = false
step("Esc Esc hides the panel", Expect(check: { panelOnScreen() ? "the panel is still on screen" : nil }))

print(failures.isEmpty ? "PASS" : "FAIL\n- " + failures.joined(separator: "\n- "))
finish(failures.isEmpty ? 0 : 1)
