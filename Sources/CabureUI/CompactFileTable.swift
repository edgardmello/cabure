import AppKit
import CabureCore

enum CompactFileTable {
    static let rowHeight: CGFloat = 24
    static let headerHeight: CGFloat = 28
    static let inset: CGFloat = 16
    static let cardRadius: CGFloat = 12
    static let iconWidth: CGFloat = 44
    static let keys = ["name", "path", "size", "created", "date"]
    // Path has no sort key: comparing full paths would rebuild every path during the sort.
    static let sortKeys: [SortKey?] = [.name, nil, .size, .created, .modified]

    // Keep the path wider than the name and reserve room for size and both dates on narrow panels.
    static func widths(for width: CGFloat, proportions: [CGFloat]? = nil) -> [CGFloat] {
        let available = max(0, width - iconWidth)
        if let proportions { return proportions.map { $0 * available } }
        let date = min(170, floor(available * 0.19))
        let size = min(110, floor(available * 0.11))
        let name = floor((available - 2 * date - size) * 0.42)
        return [name, available - 2 * date - size - name, size, date, date]
    }

    static func date(_ date: Date) -> String {
        englishDate.string(from: date)
    }

    private static func formatter(locale: String, format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: locale)
        formatter.dateFormat = format
        return formatter
    }

    // Short enough that both date columns fit a default-width window without truncating.
    private static let englishDate = formatter(locale: "en_US_POSIX", format: "dd MMM yyyy HH:mm")
}

final class CompactFileHeader: NSTableHeaderView {
    private let isStash: Bool
    var actionsMenu: (() -> NSMenu?)?
    var onResize: (([CGFloat]) -> Void)?
    var onFinishResize: (() -> Void)?
    var onSort: ((SortKey) -> Void)?
    var sortOrder: (key: SortKey, ascending: Bool)? { didSet { needsDisplay = true } }
    var proportions: [CGFloat]? { didSet { needsDisplay = true; window?.invalidateCursorRects(for: self) } }

    private var columnWidths: [CGFloat] { CompactFileTable.widths(for: bounds.width, proportions: proportions) }
    private var drag: (index: Int, x: CGFloat, widths: [CGFloat])?

    private func dividerRects() -> [NSRect] {
        var x = CompactFileTable.iconWidth
        return columnWidths.dropLast().map { width in
            x += width
            return NSRect(x: x - 4, y: 0, width: 8, height: bounds.height)
        }
    }

    init(stash: Bool) {
        isStash = stash
        super.init(frame: NSRect(x: 0, y: 0, width: 0, height: CompactFileTable.headerHeight))
        setAccessibilityLabel(L10n.text(stash ? "panel.openStashWindow" : "view.compact"))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        Theme.card.setFill()
        dirtyRect.fill()
        let badge = NSRect(x: 20, y: 7, width: 14, height: 14)
        (isStash ? NSColor.systemPink : .secondaryLabelColor).setFill()
        NSBezierPath(ovalIn: badge).fill()
        let symbol = isStash ? "archivebox" : "line.3.horizontal.decrease"
        if let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 8, weight: .semibold)) {
            let rect = NSRect(x: badge.midX - 4, y: badge.midY - 4, width: 8, height: 8)
            let tinted = NSImage(size: image.size, flipped: false) { frame in
                image.draw(in: frame)
                NSColor.white.setFill()
                frame.fill(using: .sourceAtop)
                return true
            }
            tinted.draw(in: rect)
        }

        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: bounds.maxY - 1, width: bounds.width, height: 1).fill()
        var x = CompactFileTable.iconWidth
        for (index, width) in columnWidths.enumerated() {
            NSColor.separatorColor.setFill()
            NSRect(x: x, y: 6, width: 1, height: 16).fill()
            let sorted = sortOrder.map { $0.key == CompactFileTable.sortKeys[index] } ?? false
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11, weight: sorted ? .semibold : .regular),
                                                             .foregroundColor: NSColor.labelColor]
            let title = L10n.text("stash.column." + CompactFileTable.keys[index])
            let chevron: CGFloat = sorted ? 14 : 0
            (title as NSString).draw(in: NSRect(x: x + 8, y: 7, width: max(0, width - 12 - chevron), height: 15), withAttributes: attributes)
            if sorted, let sortOrder, width > 28 {
                let image = Theme.symbol(sortOrder.ascending ? "chevron.up" : "chevron.down", size: 8, weight: .semibold)
                let size = image.size
                let rect = NSRect(x: x + width - 6 - size.width, y: (bounds.height - size.height) / 2, width: size.width, height: size.height)
                let tinted = NSImage(size: size, flipped: false) { frame in
                    image.draw(in: frame)
                    NSColor.secondaryLabelColor.setFill()
                    frame.fill(using: .sourceAtop)
                    return true
                }
                tinted.draw(in: rect)
            }
            x += width
        }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if onResize != nil, let divider = dividerRects().firstIndex(where: { $0.contains(point) }) {
            drag = (divider, point.x, columnWidths)
            return
        }
        if point.x < CompactFileTable.iconWidth {
            if let menu = actionsMenu?() { NSMenu.popUpContextMenu(menu, with: event, for: self) }
        } else if let onSort, let key = sortKey(at: point.x) {
            onSort(key)
        }
    }

    func sortKey(at x: CGFloat) -> SortKey? {
        var end = CompactFileTable.iconWidth
        for (index, width) in columnWidths.enumerated() {
            end += width
            if x < end { return CompactFileTable.sortKeys[index] }
        }
        return nil
    }
    override func mouseDragged(with event: NSEvent) {
        guard let drag else { return }
        var widths = drag.widths
        let left = widths[drag.index], right = widths[drag.index + 1]
        let delta = convert(event.locationInWindow, from: nil).x - drag.x
        let change = min(max(delta, min(64, left) - left), right - min(64, right))
        widths[drag.index] += change
        widths[drag.index + 1] -= change
        let total = widths.reduce(0, +)
        if total > 0 { onResize?(widths.map { $0 / total }) }
    }

    override func mouseUp(with event: NSEvent) {
        if drag != nil { onFinishResize?() }
        drag = nil
    }

    override func resetCursorRects() {
        guard onResize != nil else { return }
        for rect in dividerRects() { addCursorRect(rect, cursor: .resizeLeftRight) }
    }
}
