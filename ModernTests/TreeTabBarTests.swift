//
//  TreeTabBarTests.swift
//  ModernTests
//
//  The tree-style left tab bar (advanced setting treeStyleVerticalTabs). Builds
//  a real window whose tabs form the tree
//
//    ST
//      QA:  terminal1, terminal2
//      STE: terminal1, terminal2
//
//  and checks the depth every row is indented to, the second line, and the
//  custom icon. It also saves a picture of the tab bar to tmp/tree-tab-bar.png
//  for a person to look at.
//

import XCTest
@testable import iTerm2SharedARC

final class TreeTabBarTests: XCTestCase {
    private var fixture: TerminalWindowTestFixture!
    private var savedTabPosition: Int32 = 0
    private var savedTabBarWidth: Double = 0

    override func setUp() {
        super.setUp()
        pinAdvancedSetting("TreeStyleVerticalTabs", to: true)
        pinAdvancedSetting("UseSequoiaStyleTabs", to: false)
        savedTabPosition = iTermPreferences.int(forKey: kPreferenceKeyTabPosition)
        iTermPreferences.setInt(PSMTabPosition.leftTab.rawValue, forKey: kPreferenceKeyTabPosition)
        savedTabBarWidth = iTermPreferences.double(forKey: kPreferenceKeyLeftTabBarWidth)
        iTermPreferences.setDouble(240, forKey: kPreferenceKeyLeftTabBarWidth)
    }

    override func tearDown() {
        fixture?.close()
        fixture = nil
        iTermPreferences.setInt(savedTabPosition, forKey: kPreferenceKeyTabPosition)
        iTermPreferences.setDouble(savedTabBarWidth, forKey: kPreferenceKeyLeftTabBarWidth)
        super.tearDown()
    }

    private func put(_ tab: PTYTab, title: String, group: String, color: NSColor) {
        tab.titleOverride = title
        tab.tabGroupID = group
        tab.tabGroupName = group
        tab.tabGroupColor = color
        tab.tabGroupParentID = "ST"
        tab.tabGroupParentName = "ST"
        tab.tabGroupParentColor = .systemBlue
    }

    // Opens the ST/QA/STE window and returns its four tabs in order.
    private func makeTree() -> [PTYTab] {
        fixture = TerminalWindowTestFixture(engageLayoutEngine: false)
        for _ in 0..<3 {
            fixture.addTab()
        }
        let terminal = fixture.terminal
        let tabs = terminal.tabs()!
        put(tabs[0], title: "terminal1", group: "QA", color: .systemPurple)
        put(tabs[1], title: "terminal2", group: "QA", color: .systemPurple)
        put(tabs[2], title: "terminal1", group: "STE", color: .systemGreen)
        put(tabs[3], title: "terminal2", group: "STE", color: .systemGreen)
        terminal.tabsDidReorder()
        terminal.tabBarControl().normalizeTabGroupChipCells()
        terminal.tabBarControl().updateWithoutAnimation()
        return tabs
    }

    private var cells: [PSMTabBarCell] {
        return (fixture.terminal.tabBarControl().cells() as? [PSMTabBarCell]) ?? []
    }

    func testTreeIsActiveOnlyWithTheSettingAndASideTabBar() {
        XCTAssertTrue(iTermTreeTabs.isActive)
        iTermPreferences.setInt(PSMTabPosition.topTab.rawValue, forKey: kPreferenceKeyTabPosition)
        XCTAssertFalse(iTermTreeTabs.isActive)
        iTermPreferences.setInt(PSMTabPosition.leftTab.rawValue, forKey: kPreferenceKeyTabPosition)
        withAdvancedSetting("TreeStyleVerticalTabs", false) {
            XCTAssertFalse(iTermTreeTabs.isActive)
        }
    }

    func testRowsAreIndentedByDepth() {
        let tabs = makeTree()
        let directories = ["~/st/qa/app", "~/st/qa/api-tests", "~/st/ste/android", "~/st/ste/ios"]
        for (tab, directory) in zip(tabs, directories) {
            tab.launchDirectory = (directory as NSString).expandingTildeInPath
        }
        tabs[1].subtitleOverride = "staging smoke tests"
        tabs[2].customIconName = iTermTreeTabs.iconChoices[1]
        let bar = fixture.terminal.tabBarControl()!
        XCTAssertEqual(bar.orientation, .verticalOrientation)
        let rows = cells.filter { !$0.isTabGroupChip || $0.tabGroupIdentifier != nil }
        let described = rows.map { cell -> String in
            let kind = cell.isTabGroupChip ? "group:\(cell.tabGroupIdentifier ?? "")" : "tab:\(cell.tabGroupIdentifier ?? "")"
            return "\(kind)@\(iTermTreeTabs.depth(for: cell))"
        }
        XCTAssertEqual(described, ["group:ST@0",
                                   "group:QA@1", "tab:QA@2", "tab:QA@2",
                                   "group:STE@1", "tab:STE@2", "tab:STE@2"])
        // Rows stack top to bottom in that order.
        let tops = rows.map { $0.frame.minY }
        XCTAssertEqual(tops, tops.sorted())
        savePicture(of: bar)
    }

    // The close button is drawn after the indent, so its click target must be too.
    func testCloseButtonClickTargetFollowsIndent() {
        let tabs = makeTree()
        guard let tabCell = cell(for: tabs[0]) else {
            XCTFail("No cell for the tab")
            return
        }
        tabCell.hasCloseButton = true
        let rect = tabCell.closeButtonRect(forFrame: tabCell.frame)
        XCTAssertEqual(rect.minX, tabCell.frame.minX + kSPMTabBarCellInternalXMargin + iTermTreeTabs.indent(for: tabCell))
        XCTAssertGreaterThan(iTermTreeTabs.indent(for: tabCell), 0)
    }

    func testGroupMemberCountsIncludeSubGroups() {
        _ = makeTree()
        let members = cells.filter { !$0.isTabGroupChip }
        XCTAssertEqual(members.filter { $0.is(inTabGroup: "ST") }.count, 4)
        XCTAssertEqual(members.filter { $0.is(inTabGroup: "QA") }.count, 2)
        XCTAssertEqual(members.filter { $0.is(inTabGroup: "STE") }.count, 2)
    }

    func testSecondLineIsTheStartingDirectoryUnlessEdited() {
        let tab = makeTree()[0]
        tab.launchDirectory = NSHomeDirectory() + "/code/shop"
        XCTAssertEqual(tab.treeSubtitle(withProfileSubtitle: ""), "~/code/shop")
        XCTAssertEqual(tab.treeSubtitle(withProfileSubtitle: "from profile"), "from profile")
        tab.subtitleOverride = "staging API"
        XCTAssertEqual(tab.treeSubtitle(withProfileSubtitle: "from profile"), "staging API")
        tab.subtitleOverride = nil
        XCTAssertEqual(tab.treeSubtitle(withProfileSubtitle: ""), "~/code/shop")
    }

    func testCustomIcon() {
        let tab = makeTree()[0]
        XCTAssertNotNil(tab.psmTabGraphic(), "tree style gives every tab an icon")
        tab.customIconName = iTermTreeTabs.iconChoices[1]
        XCTAssertEqual(tab.psmTabGraphic()?.isTemplate, true)
        tab.customIconName = nil
        XCTAssertNotNil(tab.psmTabGraphic())
    }

    private func cell(for tab: PTYTab) -> PSMTabBarCell? {
        return cells.first { ($0.representedObject as AnyObject?) === tab.tabViewItem }
    }

    func testGroupMemberStyleIsInheritedAndTabColorsWin() {
        let tabs = makeTree()
        let terminal = fixture.terminal
        let background = iTermTreeTabs.memberBackgroundKey
        let text = iTermTreeTabs.memberTextKey
        let red = NSColor(srgbRed: 0.9, green: 0.2, blue: 0.2, alpha: 1)
        let blue = NSColor(srgbRed: 0.2, green: 0.3, blue: 0.9, alpha: 1)
        let white = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)

        // Set on the parent: every tab of both sub-groups takes it.
        terminal.setTabGroupMemberColor(red, forKey: background, groupID: "ST")
        terminal.setTabGroupMemberColor(white, forKey: text, groupID: "ST")
        for tab in tabs {
            XCTAssertEqual(cell(for: tab)?.tabColor, red)
            XCTAssertEqual(cell(for: tab)?.tabTextColor, white)
        }

        // A sub-group's own style beats its parent's.
        terminal.setTabGroupMemberColor(blue, forKey: background, groupID: "QA")
        XCTAssertEqual(cell(for: tabs[0])?.tabColor, blue)
        XCTAssertEqual(cell(for: tabs[2])?.tabColor, red)

        // A tab's own color beats any member style.
        tabs[3].activeSession?.tabColor = .systemYellow
        terminal.updateTabColors()
        XCTAssertNotEqual(cell(for: tabs[3])?.tabColor, red)

        // Clearing the parent's style leaves only the sub-group's.
        terminal.setTabGroupMemberColor(nil, forKey: background, groupID: "ST")
        XCTAssertNil(cell(for: tabs[2])?.tabColor)
        XCTAssertEqual(cell(for: tabs[0])?.tabColor, blue)
    }

    func testNewMemberTakesTheGroupStyle() {
        let tabs = makeTree()
        let terminal = fixture.terminal
        let red = NSColor(srgbRed: 0.9, green: 0.2, blue: 0.2, alpha: 1)
        terminal.setTabGroupMemberColor(red, forKey: iTermTreeTabs.memberBackgroundKey, groupID: "STE")
        let session = fixture.addTab()
        let newTab = terminal.tab(for: session)!
        newTab.tabGroupID = "STE"
        newTab.tabGroupName = "STE"
        newTab.tabGroupParentID = "ST"
        newTab.tabGroupParentName = "ST"
        terminal.tabsDidReorder()
        XCTAssertNil(newTab.tabGroupMemberStyles, "the new tab carries nothing itself")
        XCTAssertEqual(cell(for: newTab)?.tabColor, red)
        XCTAssertEqual(tabs.count, 4)
    }

    func testTreeSettingsArePersistedInTheArrangement() {
        let tab = makeTree()[0]
        tab.subtitleOverride = "staging"
        tab.launchDirectory = "/tmp/start"
        tab.customIconName = iTermTreeTabs.iconChoices[2]
        fixture.terminal.setTabGroupMemberColor(.systemRed, forKey: iTermTreeTabs.memberTextKey, groupID: "QA")
        let arrangement = tab.arrangement(withContents: false)!
        XCTAssertEqual(arrangement["Subtitle Override"] as? String, "staging")
        XCTAssertEqual(arrangement["Launch Directory"] as? String, "/tmp/start")
        XCTAssertEqual(arrangement["Custom Icon"] as? String, iTermTreeTabs.iconChoices[2])
        let styles = arrangement["Tab Group Member Styles"] as? [String: [String: Any]]
        XCTAssertNotNil(styles?["QA"]?[iTermTreeTabs.memberTextKey] as? [String: Any])
    }

    func testLongPathKeepsItsEnd() {
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11)]
        let path = "~/code/shop/services/api/tests/integration"
        let width = (path as NSString).size(withAttributes: attributes).width / 2
        let shortened = iTermTreeTabs.headTruncated(path, toFit: width, attributes: attributes)
        XCTAssertTrue(shortened.hasPrefix("…"))
        XCTAssertTrue(path.hasSuffix(String(shortened.dropFirst())))
        XCTAssertLessThanOrEqual((shortened as NSString).size(withAttributes: attributes).width, width)
    }

    func testStatusStaysVisibleWhenPathIsShortened() {
        guard #available(macOS 26, *) else {
            return
        }
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11)]
        let text = "Waiting \u{2013} ~/code/shop/services/api/tests/integration"
        let width = (text as NSString).size(withAttributes: attributes).width / 2
        let line = PSMTahoeTabStyle.treeSubtitle(text, attributes: attributes, maxWidth: width).string
        XCTAssertTrue(line.hasPrefix("Waiting \u{2013} …"), line)
        XCTAssertTrue(line.hasSuffix("integration"), line)
    }

    // Saves the tab bar as tmp/tree-tab-bar.png in the repository. Titles are
    // evaluated asynchronously, so give them a moment to arrive; this only
    // affects the picture, not any assertion.
    private func savePicture(of bar: PSMTabBarControl) {
        for tab in fixture.terminal.tabs() ?? [] {
            tab.updateTitle()
        }
        let deadline = Date(timeIntervalSinceNow: 2)
        while Date() < deadline,
              (fixture.terminal.tabs() ?? []).contains(where: { $0.tabViewItem?.label.hasPrefix("terminal") != true }) {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
        }
        bar.updateWithoutAnimation()
        bar.display()
        guard let rep = bar.bitmapImageRepForCachingDisplay(in: bar.bounds) else {
            return
        }
        bar.cacheDisplay(in: bar.bounds, to: rep)
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("tmp/tree-tab-bar.png")
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
