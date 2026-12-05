//
//  TabTextColorTests.swift
//  iTerm2 ModernTests
//
//  A tab's custom text color is stored in the session's profile like the tab
//  color, and the color picker opened from the Tab Text Color menu item edits
//  the text color rather than the background.
//

import XCTest
@testable import iTerm2SharedARC

final class TabTextColorTests: XCTestCase {
    private let red = NSColor(srgbRed: 0.7, green: 0.14, blue: 0.09, alpha: 1)

    private func makeSession(profile: [AnyHashable: Any]) -> PTYSession {
        let session = PTYSession(synthetic: false)!
        session.profile = profile.merging([KEY_GUID: ProfileModel.freshGuid()!]) { a, _ in a }
        return session
    }

    private func assertSameColor(_ actual: NSColor?,
                                 _ expected: NSColor,
                                 file: StaticString = #filePath,
                                 line: UInt = #line) {
        guard let actual = actual?.usingColorSpace(.sRGB) else {
            XCTFail("Expected a tab text color", file: file, line: line)
            return
        }
        let want = expected.usingColorSpace(.sRGB)!
        XCTAssertEqual(actual.redComponent, want.redComponent, accuracy: 0.001, file: file, line: line)
        XCTAssertEqual(actual.greenComponent, want.greenComponent, accuracy: 0.001, file: file, line: line)
        XCTAssertEqual(actual.blueComponent, want.blueComponent, accuracy: 0.001, file: file, line: line)
    }

    func testDefaultIsAutomatic() {
        XCTAssertNil(makeSession(profile: [:]).tabTextColor)
    }

    func testSetAndClear() {
        for separate in [false, true] {
            let session = makeSession(profile: [KEY_USE_SEPARATE_COLORS_FOR_LIGHT_AND_DARK_MODE: separate])
            session.tabTextColor = red
            assertSameColor(session.tabTextColor, red)
            session.tabTextColor = nil
            XCTAssertNil(session.tabTextColor, "separate=\(separate)")
        }
    }

    func testTextColorDoesNotChangeTabColor() {
        let session = makeSession(profile: [:])
        session.tabTextColor = red
        XCTAssertNil(session.tabColor)
    }

    func testColorPickerTargetForTextColorItem() {
        let tabViewItem = NSTabViewItem(identifier: nil)
        let item = NSMenuItem()
        item.representedObject = tabViewItem
        XCTAssertEqual(PseudoTerminal.colorPickerTarget(for: item), .tab(tabViewItem))
        item.tag = iTermTabTextColorMenuItemTag
        XCTAssertEqual(PseudoTerminal.colorPickerTarget(for: item), .tabText(tabViewItem))
        item.representedObject = "group-id"
        item.tag = 0
        XCTAssertEqual(PseudoTerminal.colorPickerTarget(for: item), .group("group-id"))
        item.tag = iTermTabGroupMemberBackgroundMenuItemTag
        XCTAssertEqual(PseudoTerminal.colorPickerTarget(for: item),
                       .groupMember("group-id", key: iTermTreeTabs.memberBackgroundKey))
        item.tag = iTermTabGroupMemberTextMenuItemTag
        XCTAssertEqual(PseudoTerminal.colorPickerTarget(for: item),
                       .groupMember("group-id", key: iTermTreeTabs.memberTextKey))
    }
}
