//
//  iTermTreeTabs.swift
//  iTerm2SharedARC
//
//  Shared pieces of the tree-style vertical tab bar (advanced setting
//  treeStyleVerticalTabs): whether it is on, how a tab's second line and
//  custom icon are derived, and the icon choices offered in the tab menu.
//

import AppKit

@objc(iTermTreeTabs)
class iTermTreeTabs: NSObject {
    // Tree style applies only to Tahoe-style tabs on the left or right.
    @objc static var isActive: Bool {
        guard iTermAdvancedSettingsModel.treeStyleVerticalTabs(),
              !iTermAdvancedSettingsModel.useSequoiaStyleTabs() else {
            return false
        }
        guard #available(macOS 26, *) else {
            return false
        }
        let position = PSMTabPosition(rawValue: iTermPreferences.int(forKey: kPreferenceKeyTabPosition))
        return position == .leftTab || position == .rightTab
    }

    static let indentStep: CGFloat = 16

    // How deep `cell` sits in the tree: a group's header is one level less
    // deep than its tabs. 0 for an ungrouped tab or a top-level group's
    // header, 1 for a tab in a top-level group or a sub-group's header, and
    // so on down to 3 for a tab in a sub-group of a sub-group.
    @objc(depthForCell:)
    static func depth(for cell: PSMTabBarCell) -> Int {
        let pathLength = cell.tabGroupPath().count
        return cell.isTabGroupChip ? max(0, pathLength - 1) : pathLength
    }

    static func indent(for cell: PSMTabBarCell) -> CGFloat {
        return indentStep * CGFloat(depth(for: cell))
    }

    // A directory as shown on a tab's second line: the home folder becomes “~”.
    @objc(displayPathForPath:)
    static func displayPath(_ path: String) -> String {
        return (path as NSString).abbreviatingWithTildeInPath
    }

    // Shortens `text` by removing characters from its start, so the end stays
    // visible, until it fits in `width` when drawn with `attributes`.
    static func headTruncated(_ text: String,
                              toFit width: CGFloat,
                              attributes: [NSAttributedString.Key: Any]) -> String {
        func fits(_ candidate: String) -> Bool {
            return (candidate as NSString).size(withAttributes: attributes).width <= width
        }
        if fits(text) {
            return text
        }
        let ellipsis = "…"
        var tail = Substring(text)
        while !tail.isEmpty {
            tail = tail.dropFirst()
            let candidate = ellipsis + tail
            if fits(candidate) {
                return candidate
            }
        }
        return ellipsis
    }

    // Icons offered in the tab context menu, by SF Symbol name.
    @objc static let iconChoices: [String] = [
        SFSymbol.terminal.rawValue,
        SFSymbol.serverRack.rawValue,
        SFSymbol.cylinderSplit1x2.rawValue,
        SFSymbol.testtube2.rawValue,
        SFSymbol.globe.rawValue,
        SFSymbol.docText.rawValue,
    ]

    // Localized name of an icon in iconChoices, for menus and accessibility.
    @objc(titleForIconName:)
    static func title(forIconName name: String) -> String {
        switch name {
        case SFSymbol.terminal.rawValue:
            return String(localized: "TreeTabs.IconTerminal", defaultValue: "Terminal", comment: "Name of a tab icon that shows a terminal")
        case SFSymbol.serverRack.rawValue:
            return String(localized: "TreeTabs.IconServer", defaultValue: "Server", comment: "Name of a tab icon that shows a server rack")
        case SFSymbol.cylinderSplit1x2.rawValue:
            return String(localized: "TreeTabs.IconDatabase", defaultValue: "Database", comment: "Name of a tab icon that shows a database cylinder")
        case SFSymbol.testtube2.rawValue:
            return String(localized: "TreeTabs.IconTests", defaultValue: "Tests", comment: "Name of a tab icon that shows test tubes")
        case SFSymbol.globe.rawValue:
            return String(localized: "TreeTabs.IconNetwork", defaultValue: "Network", comment: "Name of a tab icon that shows a globe")
        case SFSymbol.docText.rawValue:
            return String(localized: "TreeTabs.IconLogs", defaultValue: "Logs", comment: "Name of a tab icon that shows a text document")
        default:
            return name
        }
    }

    // The image for a custom tab icon: a path to an image file, or else an SF
    // Symbol name. Symbols are template images, which the tab bar tints with
    // the tab's text color.
    @objc(imageForIconName:)
    static func image(forIconName name: String) -> NSImage? {
        if name.hasPrefix("/") {
            return NSImage(contentsOfFile: name)
        }
        let image = NSImage(systemSymbolName: name, accessibilityDescription: title(forIconName: name))
        image?.isTemplate = true
        return image
    }

    // Keys of a group's member style (see PTYTab.tabGroupMemberStyles).
    @objc static let memberBackgroundKey = "background"
    @objc static let memberTextKey = "text"

    // The group member color `key` that applies to `tab`: its own group's,
    // else its parent group's, else its grandparent group's. Any member of a group can carry the group's
    // style, so a tab that just joined takes it from the others.
    @objc(memberStyleColorForKey:tab:tabs:)
    static func memberStyleColor(key: String, tab: PTYTab, tabs: [PTYTab]) -> NSColor? {
        let groupIDs = [tab.tabGroupID,
                        tab.nestedTabGroupParentID,
                        tab.nestedTabGroupGrandparentID].compactMap { $0 }.filter { !$0.isEmpty }
        for groupID in groupIDs {
            for member in tabs where member.is(inTabGroup: groupID) {
                if let color = member.tabGroupMemberStyles?[groupID]?[key] {
                    return color
                }
            }
        }
        return nil
    }

    // The icon a tab shows in tree style when it has no other icon.
    @objc static var defaultTabImage: NSImage? {
        return image(forIconName: SFSymbol.terminal.rawValue)
    }
}
