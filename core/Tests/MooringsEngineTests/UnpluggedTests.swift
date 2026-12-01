import MooringsCore
import MooringsEngine
import MooringsTesting
import Testing

// UnplugRig is an EngineRig on the Samsung with the Arzopa on its right and the pad window on the
// Arzopa, read by a pass.
private final class UnplugRig {
    // both is the Samsung with the Arzopa on its right.
    static let both = DisplayRig.withArzopa(.right).screens()
    // alone is the Samsung by itself.
    static let alone = DisplayRig.ultrawide.screens()
    // spot is where the pad sits on the Arzopa.
    static let spot = Frame(x: 5320, y: 125, w: 900, h: 600)

    // rig is the engine on fakes.
    let rig: EngineRig

    // init builds the rig with the pad on the Arzopa and a pass after it.
    init() {
        rig = EngineRig(features: .all)
        rig.screens.screens = Self.both
        rig.engine.handle(.screensChanged)
        rig.clock.advance(by: WorkspaceKeeper.settleSeconds + 0.1)
        rig.windows.nudge(rig.pad, to: Self.spot)
        rig.engine.moor()
    }

    // unplug takes the Arzopa away. When minimizes is set the system minimizes the pad first, as
    // Windows does, and when late is set it does so only after it tells of the change.
    func unplug(minimizes: Bool = true, late: Bool = false) {
        rig.screens.screens = Self.alone
        if minimizes, !late {
            rig.windows.fold(rig.pad, at: FakeHost.parked)
        }
        rig.engine.handle(.screensChanged)
        if minimizes, late {
            rig.clock.advance(by: 0.1)
            rig.windows.fold(rig.pad, at: FakeHost.parked)
        }
        rig.clock.advance(by: 1)
    }

    // unminimized lists the frames the engine showed the pad at.
    var unminimized: [Frame] {
        rig.windows.calls.compactMap {
            if case .unminimize(let id, let f) = $0, id == rig.pad { return f }
            return nil
        }
    }
}

// Test 0: A window the system minimized because its display left comes back on the host at the same
// offset from the display's corner, and the log says so.
@Test func testUnpluggedShowsAMinimizedWindow() {
    let u = UnplugRig()
    u.unplug()
    #expect(!u.rig.windows.isMinimized(u.rig.pad))
    #expect(u.unminimized.count == 1)
    let host = UnplugRig.alone.hostFrame!
    #expect(u.unminimized.first == Frame(x: host.x + 200, y: host.y + 125, w: 900, h: 600))
    #expect(u.rig.log.lines.contains { $0.text == "showed 1 windows the system minimized when their display left" })
}

// Test 1: A system that minimizes only after it tells of the change is caught by the second look.
@Test func testUnpluggedShowsALateMinimize() {
    let u = UnplugRig()
    u.unplug(late: true)
    #expect(!u.rig.windows.isMinimized(u.rig.pad))
    #expect(u.unminimized.count == 1)
}

// Test 2: A window the owner minimized before the display left stays minimized.
@Test func testUnpluggedLeavesAWindowTheOwnerMinimized() {
    let u = UnplugRig()
    u.rig.windows.minimize(u.rig.pad)
    u.rig.engine.moor()
    u.rig.clock.advance(by: 3)
    u.rig.engine.moor()
    u.unplug(minimizes: false)
    #expect(u.rig.windows.isMinimized(u.rig.pad))
    #expect(u.unminimized.isEmpty)
}

// Test 3: A window minimized on a display that stays is left alone.
@Test func testUnpluggedLeavesADisplayThatStayed() {
    let u = UnplugRig()
    u.rig.windows.nudge(u.rig.pad, to: Frame(x: 600, y: 300, w: 900, h: 600))
    u.rig.engine.moor()
    u.unplug()
    #expect(u.rig.windows.isMinimized(u.rig.pad))
    #expect(u.unminimized.isEmpty)
}

// Test 4: While Moorings is paused a window the system minimized for the unplug stays minimized.
@Test func testUnpluggedMovesNothingWhilePaused() {
    let u = UnplugRig()
    u.rig.engine.anchors.choices.paused = true
    u.unplug()
    #expect(u.rig.windows.isMinimized(u.rig.pad))
    #expect(u.unminimized.isEmpty)
}
