import AppKit
import Foundation
import Testing

import MooringsCore

@testable import Moorings

// A slot change made while paused says nothing moves until Resume Moorings, and says nothing
// otherwise.
@Test @MainActor func testPausedNotice() {
    let tests: [(paused: Bool, change: String, want: String?)] = [
        // Test 0: Not paused.
        (false, "Google Chrome is anchored to the left top slot", nil),
        // Test 1: Paused, an app anchored.
        (
            true, "Google Chrome is anchored to the left top slot",
            "Google Chrome is anchored to the left top slot, but nothing moves while paused. "
                + "Choose Resume Moorings in the menu to apply it."
        ),
        // Test 2: Paused, an app unanchored.
        (
            true, "Finder is unanchored",
            "Finder is unanchored, but nothing moves while paused. Choose Resume Moorings in the menu to apply it."
        ),
    ]
    for (i, test) in tests.enumerated() {
        let got = MenuBuilder.pausedNotice(paused: test.paused, change: test.change)
        #expect(got == test.want, "test \(i)")
    }
}

// The install box is disabled and unchecked while the automatic check is off, and both boxes show
// their choices otherwise.
@Test @MainActor func testUpdateChoices() {
    let tests: [(check: Bool, install: Bool, wantInstallOn: Bool, wantInstallEnabled: Bool)] = [
        // Test 0: Both on.
        (true, true, true, true),
        // Test 1: Check on, install off.
        (true, false, false, true),
        // Test 2: Check off disables install.
        (false, true, false, false),
        // Test 3: Both off.
        (false, false, false, false),
    ]
    for (i, test) in tests.enumerated() {
        let items = MenuBuilder.updateChoices(
            check: test.check, install: test.install, toggleCheck: {}, toggleInstall: {})
        let titles = ["Check for updates automatically", "Install updates automatically"]
        #expect(items.map(\.title) == titles, "test \(i)")
        #expect(items[0].state == (test.check ? .on : .off), "test \(i)")
        #expect(items[1].state == (test.wantInstallOn ? .on : .off), "test \(i)")
        let install = items[1] as? ActionItem
        #expect(install?.validateMenuItem(items[1]) == test.wantInstallEnabled, "test \(i)")
        #expect(items[1].isEnabled == test.wantInstallEnabled, "test \(i)")
    }
}

// The top line names the update's state. The staged update installs now when chosen, and a newer
// release updates now when this copy can replace itself, else opens its page.
@Test @MainActor func testUpdateLine() {
    let page = URL(string: "https://github.com/dcadolph/moorings/releases/tag/v9.0.0")!
    let release = ReleaseInfo(tag: "v9.0.0", page: page)
    let tests:
        [(
            state: UpdateState, release: ReleaseInfo?, replace: Bool, want: String?, wantEnabled: Bool,
            wantInstall: Int, wantUpdate: Int
        )] = [
            // Test 0: Nothing newer.
            (.idle, nil, true, nil, false, 0, 0),
            // Test 1: A newer release this copy can replace itself with.
            (.idle, release, true, "Update to v9.0.0 now", true, 0, 1),
            // Test 2: A newer release this copy cannot install, which opens the page.
            (.idle, release, false, "Update available: v9.0.0", true, 0, 0),
            // Test 3: Downloading.
            (.downloading("v9.0.0"), release, true, "Downloading v9.0.0", false, 0, 0),
            // Test 4: Staged, chosen to install now.
            (.verified("v9.0.0"), release, true, "v9.0.0 ready, installs when you're idle", true, 1, 0),
            // Test 5: Installing.
            (.installing("v9.0.0"), release, true, "Installing v9.0.0", false, 0, 0),
            // Test 6: Refused.
            (
                .refused(.notarization, "v9.0.0"), release, true, "v9.0.0 could not be verified (notarization)", true,
                0, 0
            ),
        ]
    for (i, test) in tests.enumerated() {
        var installs = 0
        var updates = 0
        var updateNow: (@MainActor () -> Void)?
        if test.replace {
            updateNow = { updates += 1 }
        }
        let line =
            MenuBuilder.updateLine(
                test.state, release: test.release, installNow: { installs += 1 }, updateNow: updateNow)
            as? ActionItem
        #expect(line?.title == test.want, "test \(i)")
        if let line {
            #expect(line.validateMenuItem(line) == test.wantEnabled, "test \(i)")
            if test.wantInstall + test.wantUpdate > 0 {
                _ = line.perform(line.action!)
            }
        }
        #expect(installs == test.wantInstall && updates == test.wantUpdate, "test \(i)")
    }
}

// A row that keeps the menu open reads as a checked menu item to Accessibility, and an Accessibility
// press runs it as a click does. A disabled row refuses the press and runs nothing.
@Test @MainActor func testStayViewAccessibilityPress() {
    var runs = 0
    let menu = NSMenu()
    let on = ActionItem("Anchor Finder", tip: "Anchor it here.", checked: true, stays: true) { runs += 1 }
    let off = ActionItem("Anchor Notes", tip: "Full.", enabled: false, stays: true) { runs += 1 }
    menu.addItem(on)
    menu.addItem(off)
    let view = on.view
    #expect(view?.isAccessibilityElement() == true)
    #expect(view?.accessibilityRole() == .menuItem)
    #expect(view?.accessibilityLabel() == "Anchor Finder")
    #expect(view?.accessibilityValue() as? String == "checked")
    #expect(view?.accessibilityPerformPress() == true)
    #expect(runs == 1)
    #expect(off.view?.isAccessibilityEnabled() == false)
    #expect(off.view?.accessibilityPerformPress() == false)
    #expect(runs == 1)
}
