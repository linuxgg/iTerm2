//
//  TabGroupThreeLevelTests.swift
//  ModernTests
//
//  Tab groups nest three levels: group › sub-group › sub-group of a
//  sub-group. Builds ST › QA › Smoke from the same calls the tab menu makes
//  and checks membership, ordering, collapse, dissolving and the tab bar.
//

import XCTest
@testable import iTerm2SharedARC

final class TabGroupThreeLevelTests: XCTestCase {
    private var fixture: TerminalWindowTestFixture!

    override func tearDown() {
        fixture?.close()
        fixture = nil
        super.tearDown()
    }

    private var terminal: PseudoTerminal {
        return fixture.terminal
    }

    // Five tabs: tabs[0...3] in ST, tabs[1...3] in ST › QA, tabs[2...3] in
    // ST › QA › Smoke, and tabs[4] ungrouped.
    private func makeTree() -> (tabs: [PTYTab], st: String, qa: String, smoke: String) {
        fixture = TerminalWindowTestFixture(engageLayoutEngine: false)
        for _ in 0..<4 {
            fixture.addTab()
        }
        let tabs = terminal.tabs()!
        let st = terminal.groupTabs(Array(tabs[0...3]), withName: "ST", color: .systemBlue, parentGroupID: nil)!
        let qa = terminal.groupTabs(Array(tabs[1...3]), withName: "QA", color: .systemPurple, parentGroupID: st)!
        let smoke = terminal.groupTabs(Array(tabs[2...3]), withName: "Smoke", color: .systemGreen, parentGroupID: qa)!
        return (tabs, st, qa, smoke)
    }

    func testThirdLevelCarriesItsAncestors() {
        let (tabs, st, qa, smoke) = makeTree()
        XCTAssertEqual(tabs[0].tabGroupPath, [st])
        XCTAssertEqual(tabs[1].tabGroupPath, [st, qa])
        XCTAssertEqual(tabs[2].tabGroupPath, [st, qa, smoke])
        XCTAssertEqual(tabs[2].name(ofTabGroup: st), "ST")
        XCTAssertEqual(tabs[2].name(ofTabGroup: qa), "QA")
        XCTAssertEqual(tabs[2].tabGroupTopLevelID, st)
        XCTAssertEqual(terminal.tabs(inGroup: st).count, 4)
        XCTAssertEqual(terminal.tabs(inGroup: qa).count, 3)
        XCTAssertTrue(tabs[1].canNestTabGroupBelowOwnGroup)
        XCTAssertFalse(tabs[2].canNestTabGroupBelowOwnGroup, "a fourth level was offered")
    }

    func testFourthLevelIsRefused() {
        let (tabs, _, _, smoke) = makeTree()
        XCTAssertNil(terminal.groupTabs([tabs[3]], withName: "Deep", color: .systemRed, parentGroupID: smoke))
        XCTAssertEqual(tabs[3].tabGroupID, smoke)
    }

    func testGroupListIndentsEachLevel() {
        let (_, st, qa, smoke) = makeTree()
        let groups = terminal.tabGroupsInWindow().map { "\($0.name):\($0.parentIdentifier ?? "-")" }
        XCTAssertEqual(groups, ["ST:-", "QA:\(st)", "Smoke:\(qa)"])
        XCTAssertEqual(terminal.depth(ofTabGroup: smoke), 2)
    }

    func testJoiningTheThirdLevelAdoptsTheWholePath() {
        let (tabs, st, qa, smoke) = makeTree()
        tabs[4].tabGroupID = smoke
        terminal.reconcileTabGroupDefinition(for: tabs[4])
        XCTAssertEqual(tabs[4].tabGroupPath, [st, qa, smoke])
        XCTAssertEqual(tabs[4].tabGroupName, "Smoke")
        XCTAssertEqual(tabs[4].name(ofTabGroup: st), "ST")
    }

    func testRemovingATabMovesItUpOneLevel() {
        let (tabs, st, qa, _) = makeTree()
        terminal.removeTab(fromGroup: tabs[3], label: "t")
        XCTAssertEqual(tabs[3].tabGroupPath, [st, qa])
        XCTAssertEqual(tabs[3].tabGroupName, "QA")
        terminal.removeTab(fromGroup: tabs[3], label: "t")
        XCTAssertEqual(tabs[3].tabGroupPath, [st])
        XCTAssertEqual(tabs[3].tabGroupName, "ST")
    }

    func testDissolvingTheMiddleGroupKeepsItsSubgroup() {
        let (tabs, st, qa, smoke) = makeTree()
        let item = NSMenuItem()
        item.representedObject = qa
        terminal.ungroupTabGroup(item)
        XCTAssertEqual(tabs[1].tabGroupPath, [st], "QA's own tab goes to ST")
        XCTAssertEqual(tabs[2].tabGroupPath, [st, smoke], "Smoke moves up into ST")
        XCTAssertEqual(tabs[3].tabGroupPath, [st, smoke])
    }

    func testCollapsingTheTopHidesEveryLevel() {
        let (tabs, st, _, _) = makeTree()
        terminal.tabView().selectTabViewItem(tabs[4].tabViewItem)
        for tab in terminal.tabs(inGroup: st) {
            tab.setCollapsed(true, ofTabGroup: st)
        }
        XCTAssertTrue(tabs[2].tabGroupHidden)
        XCTAssertTrue(tabs[0].tabGroupHidden)
        XCTAssertFalse(tabs[4].tabGroupHidden)
    }

    func testOrderKeepsEachLevelContiguous() {
        // Runs are anchored at their first member: Smoke's tabs, QA's direct
        // tab, then ST's direct tab, so each group is one run inside its parent's.
        let order = iTermTabGroupOrdering.canonicalOrder(groupIDs: ["Smoke", "ST", "QA", "Smoke", nil],
                                                         parentIDs: ["QA", nil, "ST", "QA", nil],
                                                         grandparentIDs: ["ST", nil, nil, "ST", nil],
                                                         pinned: [false, false, false, false, false])
        XCTAssertEqual(order, [0, 3, 2, 1, 4])
    }

    func testTabBarDrawsOneHeaderPerLevel() {
        let (_, st, qa, smoke) = makeTree()
        terminal.tabBarControl().normalizeTabGroupChipCells()
        let cells = (terminal.tabBarControl().cells() as? [PSMTabBarCell]) ?? []
        let chips = cells.filter { $0.isTabGroupChip }.map { $0.tabGroupIdentifier ?? "" }
        XCTAssertEqual(chips, [st, qa, smoke])
        let smokeChip = cells.first { $0.isTabGroupChip && $0.tabGroupIdentifier == smoke }!
        XCTAssertEqual(iTermTreeTabs.depth(for: smokeChip), 2)
        XCTAssertTrue(smokeChip.continuesRun(ofTabGroup: st))
        let deepTab = cells.first { !$0.isTabGroupChip && $0.tabGroupIdentifier == smoke }!
        XCTAssertEqual(iTermTreeTabs.depth(for: deepTab), 3)
        XCTAssertTrue(deepTab.is(inTabGroup: st))
    }

    func testArrangementRoundTripsTheGrandparent() {
        let (tabs, st, qa, smoke) = makeTree()
        let arrangement = tabs[2].arrangement(withContents: false)!
        XCTAssertEqual(arrangement["Tab Group Grandparent ID"] as? String, st)
        XCTAssertEqual(arrangement["Tab Group Grandparent Name"] as? String, "ST")
        XCTAssertEqual(arrangement["Tab Group Parent ID"] as? String, qa)
        XCTAssertEqual(arrangement["Tab Group ID"] as? String, smoke)
        let stripped = PTYTab.arrangementRemovingTabGroupGrandparent(arrangement)
        XCTAssertNil(stripped?["Tab Group Grandparent ID"])
        XCTAssertEqual(stripped?["Tab Group Parent ID"] as? String, qa)
    }
}
