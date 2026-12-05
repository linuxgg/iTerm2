//
//  iTermTabSubtitleEditor.swift
//  iTerm2SharedARC
//
//  In-place editing of a tree-style tab's second line. Double-clicking the
//  second line puts a text field over it. Return saves, Escape cancels, and
//  saving an empty string brings back the default (the starting directory).
//

import AppKit

@objc(iTermTabSubtitleEditor)
class iTermTabSubtitleEditor: NSObject, NSTextFieldDelegate {
    // Only one editor at a time. It keeps itself alive until editing ends.
    private static var current: iTermTabSubtitleEditor?

    private let field: NSTextField
    private weak var tab: PTYTab?
    private var finished = false

    // Starts editing if `event` (a double click) hit the second line of
    // `tabViewItem`'s cell. Returns whether it did.
    @objc(beginIfClickOnSecondLineOfTabViewItem:inTabBar:event:)
    static func beginIfClickOnSecondLine(of tabViewItem: NSTabViewItem,
                                         in tabBar: PSMTabBarControl,
                                         event: NSEvent?) -> Bool {
        guard let event,
              event.window == tabBar.window,
              let tab = tabViewItem.identifier as? PTYTab,
              let cells = tabBar.cells() as? [PSMTabBarCell],
              let cell = cells.first(where: { ($0.representedObject as AnyObject?) === tabViewItem }) else {
            return false
        }
        let point = tabBar.convert(event.locationInWindow, from: nil)
        let frame = cell.frame
        // The bar is flipped: the second line is the lower half.
        guard frame.contains(point), point.y > frame.midY else {
            return false
        }
        current?.finish(save: true)
        let x = frame.minX + 6 + iTermTreeTabs.indent(for: cell) + kPSMTabBarIconWidth + 2
        let fieldFrame = NSRect(x: x,
                                y: frame.midY,
                                width: max(40, frame.maxX - 8 - x),
                                height: min(18, frame.height / 2))
        let editor = iTermTabSubtitleEditor(tab: tab, frame: fieldFrame)
        tabBar.addSubview(editor.field)
        tabBar.window?.makeFirstResponder(editor.field)
        current = editor
        return true
    }

    private init(tab: PTYTab, frame: NSRect) {
        self.tab = tab
        field = NSTextField(frame: frame)
        super.init()
        field.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        field.stringValue = tab.subtitleOverride ?? tab.launchDirectory.map { iTermTreeTabs.displayPath($0) } ?? ""
        field.placeholderString = String(localized: "TreeTabs.SubtitlePlaceholder",
                                         defaultValue: "Empty to show the starting directory",
                                         comment: "Placeholder in the field for editing a tab’s second line. Saving it empty brings back the default, the directory the tab started in.")
        field.focusRingType = .exterior
        field.delegate = self
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.insertNewline(_:)):
            finish(save: true)
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            finish(save: false)
            return true
        default:
            return false
        }
    }

    // Clicking elsewhere saves, like renaming a file in Finder.
    func controlTextDidEndEditing(_ obj: Notification) {
        finish(save: true)
    }

    private func finish(save: Bool) {
        guard !finished else {
            return
        }
        finished = true
        if save, let tab {
            let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            tab.subtitleOverride = text.isEmpty ? nil : text
        }
        field.delegate = nil
        field.removeFromSuperview()
        if Self.current === self {
            Self.current = nil
        }
    }
}
