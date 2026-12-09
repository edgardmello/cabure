import AppKit
import Quartz

/// Caburé's floating file preview.
///
/// The system Quick Look panel makes itself key shortly after it appears and on every click. From the
/// nonactivating search panel that sent keystrokes to whichever app was frontmost, so Finder's own Quick
/// Look opened on Finder's selection. This panel can never become key: the keyboard always stays with the
/// search panel, which handles Space, ⌘Y, Esc and the arrows itself.
final class QuickLook: NSObject, NSWindowDelegate {
    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    var selectedURL: (() -> URL?)?
    var onWillOpen: (() -> Void)?
    private var panel: Panel?
    private var preview: QLPreviewView?

    var isVisible: Bool { panel?.isVisible == true }
    var shownURL: URL? { isVisible ? (preview?.previewItem as? NSURL) as URL? : nil }

    func open(near window: NSWindow?) {
        guard !isVisible, let url = selectedURL?(), let panel = panel ?? makePanel(near: window) else { return }
        onWillOpen?()
        show(url)
        panel.orderFront(nil)
    }

    func close() {
        guard let panel, panel.isVisible else { return }
        panel.orderOut(nil)
        preview?.previewItem = nil
    }

    /// Follows the selection while the preview is open.
    func refresh() {
        guard isVisible else { return }
        guard let url = selectedURL?() else { close(); return }
        if url != shownURL { show(url) }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        close()
        return false
    }

    private func show(_ url: URL) {
        preview?.previewItem = url as NSURL
        panel?.title = url.lastPathComponent
        panel?.setAccessibilityDocument(url.absoluteString)
    }

    private func makePanel(near window: NSWindow?) -> Panel? {
        guard let preview = QLPreviewView(frame: .zero, style: .normal) else { return nil }
        let panel = Panel(contentRect: .zero, styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
                          backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.minSize = NSSize(width: 320, height: 240)
        panel.contentView = preview
        panel.delegate = self
        if let area = (window?.screen ?? NSScreen.main)?.visibleFrame {
            let size = NSSize(width: min(900, area.width * 0.6), height: min(720, area.height * 0.75))
            panel.setFrame(NSRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2,
                                  width: size.width, height: size.height), display: false)
        }
        // Restores the size and position the user left it at, if any.
        panel.setFrameAutosaveName("CaburePreview")
        self.panel = panel
        self.preview = preview
        return panel
    }
}
