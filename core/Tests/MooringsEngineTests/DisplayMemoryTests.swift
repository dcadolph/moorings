import MooringsCore
import MooringsEngine
import MooringsTesting
import Testing

// MemoryRig is an EngineRig on the Samsung with the Arzopa on its right, the free window moved onto
// the Arzopa and settled, so the memory holds it there.
private final class MemoryRig {
    // both is the Samsung with the Arzopa on its right.
    static let both = DisplayRig.withArzopa(.right).screens()
    // alone is the Samsung by itself.
    static let alone = DisplayRig.ultrawide.screens()
    // spot is where the free window sits on the Arzopa.
    static let spot = Frame(x: 5320, y: 125, w: 900, h: 600)
    // carried is where the system puts it on the Samsung when the Arzopa goes.
    static let carried = Frame(x: 2200, y: 125, w: 900, h: 600)

    // rig is the engine on fakes.
    let rig: EngineRig

    // init builds the rig with choices changed by edit and the window settled on the Arzopa.
    init(_ edit: (inout Choices) -> Void = { _ in }) {
        rig = EngineRig(features: .all, edit)
        rig.screens.screens = Self.both
        change()
        rig.windows.nudge(rig.pad, to: Self.spot)
        rig.engine.moor()
    }

    // change hears a display change and lets it settle.
    func change() {
        rig.engine.handle(.screensChanged)
        rig.clock.advance(by: WorkspaceKeeper.settleSeconds + 0.1)
    }

    // unplug takes the Arzopa away and carries the window onto the Samsung, as the system does.
    func unplug() {
        rig.screens.screens = Self.alone
        rig.windows.nudge(rig.pad, to: Self.carried)
        change()
        rig.engine.moor()
    }

    // replug brings the Arzopa back and lets the change settle.
    func replug() {
        rig.screens.screens = Self.both
        change()
    }
}

// Test 0: The memory holds the window where it sat on the two displays, and plugging the Arzopa back
// puts it there, once the change settles.
@Test func testDisplayMemoryPutsBack() {
    let m = MemoryRig()
    let key = m.rig.engine.platform.screens.displaySetKey(MemoryRig.both)
    #expect(m.rig.engine.memory.remembered(key)[m.rig.pad] == MemoryRig.spot)
    m.unplug()
    #expect(m.rig.windows.frame(m.rig.pad) == MemoryRig.carried)
    m.rig.screens.screens = MemoryRig.both
    m.rig.engine.handle(.screensChanged)
    m.rig.clock.advance(by: WorkspaceKeeper.settleSeconds - 0.2)
    #expect(m.rig.windows.frame(m.rig.pad) == MemoryRig.carried)
    m.rig.clock.advance(by: 0.3)
    #expect(m.rig.windows.frame(m.rig.pad) == MemoryRig.spot)
    #expect(m.rig.log.lines.contains { $0.text.hasPrefix("display memory put 1 windows back") })
}

// Test 1: Negative control for Test 0: with no display change the memory moves nothing, even after
// the window was moved off its remembered frame.
@Test func testDisplayMemoryWaitsForAChange() {
    let m = MemoryRig()
    m.rig.windows.nudge(m.rig.pad, to: MemoryRig.carried)
    m.rig.clock.advance(by: 5)
    #expect(m.rig.windows.frame(m.rig.pad) == MemoryRig.carried)
}

// Test 2: A window the owner dragged while the Arzopa was away stays where the owner left it.
@Test func testDisplayMemoryLeavesADraggedWindow() {
    let m = MemoryRig()
    m.unplug()
    let dropped = Frame(x: 2600, y: 200, w: 900, h: 600)
    m.rig.engine.drag.began(window: m.rig.pad, moving: true)
    m.rig.windows.nudge(m.rig.pad, to: dropped)
    m.rig.engine.drag.moved(Point(x: 3000, y: 500), held: [])
    m.rig.engine.drag.ended(held: [])
    m.rig.engine.moor()
    let left = m.rig.windows.frame(m.rig.pad)
    m.replug()
    #expect(m.rig.windows.frame(m.rig.pad) == left)
    #expect(left != MemoryRig.spot)
}

// Test 3: A window the owner placed with an action while the Arzopa was away stays where the action
// put it.
@Test func testDisplayMemoryLeavesAnActionsWindow() {
    let m = MemoryRig()
    m.unplug()
    m.rig.windows.focusedID = m.rig.pad
    #expect(m.rig.engine.actions.run("left-half"))
    let placed = m.rig.windows.frame(m.rig.pad)
    m.replug()
    #expect(m.rig.windows.frame(m.rig.pad) == placed)
}

// Test 4: While paused the memory puts nothing back.
@Test func testDisplayMemoryPaused() {
    let m = MemoryRig()
    m.unplug()
    m.rig.engine.anchors.choices.paused = true
    m.replug()
    #expect(m.rig.windows.frame(m.rig.pad) == MemoryRig.carried)
}

// Test 5: A workspace marked to come back on any display change recalls in the memory's place, so
// the memory moves nothing and logs nothing.
@Test func testDisplayMemoryYieldsToAWorkspace() {
    let m = MemoryRig()
    m.rig.engine.anchors.choices.workspaces["desk"]?.recallOnDisplayChange = true
    m.unplug()
    m.replug()
    #expect(!m.rig.log.lines.contains { $0.text.hasPrefix("display memory") })
}

// Test 6: A burst of changes, as a loose cable or a wake sends, settles once into the last set.
@Test func testDisplayMemoryBurstSettlesOnce() {
    let m = MemoryRig()
    m.unplug()
    for k in 0..<6 {
        m.rig.screens.screens = k % 2 == 0 ? MemoryRig.both : MemoryRig.alone
        m.rig.engine.handle(.screensChanged)
        m.rig.clock.advance(by: 0.15)
    }
    #expect(m.rig.windows.frame(m.rig.pad) == MemoryRig.carried)
    m.rig.clock.advance(by: WorkspaceKeeper.settleSeconds)
    #expect(m.rig.windows.frame(m.rig.pad) == MemoryRig.carried)
    m.replug()
    #expect(m.rig.windows.frame(m.rig.pad) == MemoryRig.spot)
    #expect(m.rig.log.lines.filter { $0.text.hasPrefix("display memory") }.count == 1)
}

// Test 7: The memory forgets a closed window, and with no display attached records nothing.
@Test func testDisplayMemoryPrunesAndSkipsNoDisplay() {
    let m = MemoryRig()
    let key = m.rig.engine.platform.screens.displaySetKey(MemoryRig.both)
    m.rig.engine.prune(alive: [])
    #expect(m.rig.engine.memory.remembered(key).isEmpty)
    m.rig.screens.screens = DisplayRig.none.screens()
    m.change()
    m.rig.engine.moor()
    #expect(m.rig.engine.memory.remembered(m.rig.engine.platform.screens.displaySetKey(m.rig.screens.screens)).isEmpty)
}

// SwapRig is an EngineRig on the Samsung alone with the free window settled in the channel, ready for
// the Arzopa to become main with the Samsung on its right.
private final class SwapRig {
    // alone is the Samsung by itself.
    static let alone = DisplayRig.ultrawide.screens()
    // swapped is the Arzopa as main with the Samsung on its right.
    static let swapped = DisplayRig("Arzopa main, ultrawide right", main: .arzopa, [.init(.ultrawide, .right)])
        .screens()
    // taken is where the system puts the free window on the Arzopa, as the Mac runner did.
    static let taken = Frame(x: 519, y: 70, w: 900, h: 600)

    // rig is the engine on fakes.
    let rig: EngineRig
    // was is the free window's frame on the Samsung before the swap.
    let was: Frame

    // init builds the rig with the free window settled on the Samsung alone.
    init() {
        rig = EngineRig(features: .all)
        rig.screens.screens = Self.alone
        rig.engine.handle(.screensChanged)
        rig.clock.advance(by: WorkspaceKeeper.settleSeconds + 0.1)
        rig.windows.nudge(rig.pad, to: Frame(x: 2200, y: 125, w: 900, h: 600))
        rig.engine.moor()
        was = rig.windows.frame(rig.pad)!
    }

    // swap makes the Arzopa main and moves the free window onto it, then hears the change.
    func swap() {
        rig.screens.screens = Self.swapped
        rig.windows.nudge(rig.pad, to: Self.taken)
        rig.engine.handle(.screensChanged)
    }
}

// Test 8: When the Arzopa becomes main and the system moves the free window onto it though the
// Samsung stays attached, the memory puts it back at the same spot on the Samsung once the change
// settles.
@Test func testDisplayMemoryTakesBackFromANewMain() {
    let s = SwapRig()
    s.swap()
    #expect(s.rig.windows.frame(s.rig.pad) == SwapRig.taken)
    s.rig.clock.advance(by: WorkspaceKeeper.settleSeconds + 0.1)
    #expect(s.rig.windows.frame(s.rig.pad) == Frame(x: s.was.x + 1920, y: s.was.y, w: s.was.w, h: s.was.h))
}

// Test 9: Negative control for Test 8: a window the owner dragged onto the Arzopa after the swap stays
// where the owner put it.
@Test func testDisplayMemoryLeavesADraggedWindowOnANewMain() {
    let s = SwapRig()
    s.swap()
    let dropped = Frame(x: 300, y: 200, w: 900, h: 600)
    s.rig.engine.drag.began(window: s.rig.pad, moving: true)
    s.rig.windows.nudge(s.rig.pad, to: dropped)
    s.rig.engine.drag.moved(Point(x: 700, y: 400), held: [])
    s.rig.engine.drag.ended(held: [])
    s.rig.clock.advance(by: WorkspaceKeeper.settleSeconds + 0.1)
    #expect(s.rig.windows.frame(s.rig.pad) == dropped)
}

// Test 10: A window that sat on the Arzopa before the change is not carried onto the host: only a
// window the system moved off the host goes back.
@Test func testDisplayMemoryCarriesOnlyHostWindows() {
    let m = MemoryRig()
    m.rig.screens.screens = SwapRig.swapped
    m.rig.windows.nudge(m.rig.pad, to: SwapRig.taken)
    m.change()
    #expect(m.rig.windows.frame(m.rig.pad) == SwapRig.taken)
}
