import AppKit

// StayView draws a menu item that keeps its menu open when clicked, so the owner can anchor and
// unanchor several apps in one visit. A click runs the item's action and then the open menu is
// rebuilt in place, so titles and checkmarks show the change.
@MainActor
final class StayView: NSView {
    // item is the menu item the view draws.
    private unowned let item: ActionItem
    // inset is the width of the checkmark column before the title, as a standard menu item has.
    private static let inset = 22.0
    // height is the height of one row, as a standard menu item has.
    private static let height = 22.0

    // init builds the view for item, sized to its title.
    init(_ item: ActionItem) {
        self.item = item
        let width = (item.title as NSString).size(withAttributes: [.font: Self.font]).width + Self.inset * 2
        super.init(frame: NSRect(x: 0, y: 0, width: ceil(width), height: Self.height))
        autoresizingMask = .width
        toolTip = item.toolTip
    }

    // init is unused: views are built in code.
    required init?(coder: NSCoder) {
        fatalError("StayView is built in code")
    }

    // font is the font of a standard menu item.
    private static var font: NSFont {
        NSFont.menuFont(ofSize: 0)
    }

    // draw paints the highlight under the pointer, the checkmark, and the title.
    override func draw(_ dirtyRect: NSRect) {
        let lit = item.allowed && item.isHighlighted
        if lit {
            NSColor.selectedContentBackgroundColor.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 0), xRadius: 5, yRadius: 5).fill()
        }
        let color: NSColor = !item.allowed ? .tertiaryLabelColor : lit ? .selectedMenuItemTextColor : .labelColor
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.font, .foregroundColor: color]
        let size = (item.title as NSString).size(withAttributes: attrs)
        let y = (bounds.height - size.height) / 2
        if item.state == .on {
            ("✓" as NSString).draw(at: NSPoint(x: 8, y: y), withAttributes: attrs)
        }
        (item.title as NSString).draw(at: NSPoint(x: Self.inset, y: y), withAttributes: attrs)
    }

    // mouseUp runs the item and keeps the menu open.
    override func mouseUp(with event: NSEvent) {
        guard item.allowed else { return }
        item.stay()
    }

    // isAccessibilityElement is true, so VoiceOver and Accessibility scripts reach the drawn row.
    override func isAccessibilityElement() -> Bool {
        true
    }

    // accessibilityRole reads the row as a menu item.
    override func accessibilityRole() -> NSAccessibility.Role? {
        .menuItem
    }

    // accessibilityLabel is the item's title.
    override func accessibilityLabel() -> String? {
        item.title
    }

    // accessibilityValue says whether the row is checked, as the drawn checkmark does.
    override func accessibilityValue() -> Any? {
        item.state == .on ? "checked" : nil
    }

    // accessibilityHelp is the item's hover hint.
    override func accessibilityHelp() -> String? {
        item.toolTip
    }

    // isAccessibilityEnabled reports whether the row can be chosen.
    override func isAccessibilityEnabled() -> Bool {
        item.allowed
    }

    // accessibilityPerformPress runs the item as a click does and keeps the menu open, false when the
    // row cannot be chosen.
    override func accessibilityPerformPress() -> Bool {
        guard item.allowed else { return false }
        item.stay()
        return true
    }
}

// MenuPatch rebuilds an open menu in place from freshly built items. A folder whose identifier
// matches keeps its place and its open submenu, and is patched in turn; every other item is
// replaced, so the menu the owner is in stays open and shows the change.
@MainActor
enum MenuPatch {
    // root returns the topmost menu above menu.
    static func root(_ menu: NSMenu) -> NSMenu {
        var top = menu
        while let up = top.supermenu {
            top = up
        }
        return top
    }

    // patch makes menu hold fresh, keeping each folder whose identifier matches.
    static func patch(_ menu: NSMenu, _ fresh: [NSMenuItem]) {
        var keep: [NSMenuItem] = []
        var kept: Set<ObjectIdentifier> = []
        for item in fresh {
            if let id = item.identifier, let sub = item.submenu,
                let old = menu.items.first(where: { $0.identifier == id && $0.submenu != nil }),
                let oldSub = old.submenu, !kept.contains(ObjectIdentifier(old))
            {
                old.title = item.title
                old.state = item.state
                old.toolTip = item.toolTip
                old.isEnabled = item.isEnabled
                let inner = sub.items
                sub.removeAllItems()
                patch(oldSub, inner)
                keep.append(old)
                kept.insert(ObjectIdentifier(old))
            } else {
                keep.append(item)
            }
        }
        for old in menu.items where !kept.contains(ObjectIdentifier(old)) {
            menu.removeItem(old)
        }
        for (i, item) in keep.enumerated() {
            if i < menu.items.count, menu.items[i] === item {
                continue
            }
            if item.menu === menu {
                menu.removeItem(item)
            }
            menu.insertItem(item, at: min(i, menu.items.count))
        }
    }
}
