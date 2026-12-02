import MooringsCore
import MooringsEngine
import MooringsTesting
import Testing

// ActionRig is an action runner on fakes over one 3440x1440 ultrawide, with Slack anchored left top.
final class ActionRig {
    // windows is the fake window store.
    let windows = FakeWindows()
    // screens is the fake ultrawide.
    let screens = FakeScreens.ultrawide()
    // clock is the fake clock.
    let clock = FakeClock()
    // engine builds the runner and runs the passes.
    let engine: Engine
    // anchors holds the choices and the pins.
    let anchors: Anchors
    // runner is the action runner under test.
    let runner: ActionRunner
    // free is a free window in the channel, focused.
    let free: WindowID
    // slack is Slack's window, held in the left top slot after the first pass.
    let slack: WindowID

    // init builds the rig with choices changed by edit, then runs one pass so Slack is pinned.
    init(_ edit: (inout Choices) -> Void = { _ in }) {
        var c = Choices(slots: [.leftTop: ["com.tinyspeck.slackmacgap"]])
        edit(&c)
        engine = newTestEngine(newTestPlatform(windows: windows, screens: screens, clock: clock, store: FakeStore(c)))
        anchors = engine.anchors
        runner = engine.actions
        slack = windows.add(bundle: "com.tinyspeck.slackmacgap", frame: Frame(x: 1500, y: 200, w: 800, h: 600))
        free = windows.add(bundle: "com.example.pad", frame: Frame(x: 1400, y: 300, w: 900, h: 700), focus: true)
        pass()
    }

    // pass runs one engine pass on the fake windows a second on.
    func pass() {
        clock.advance(by: 1)
        engine.moor()
    }

    // focus makes the window with id the focused one.
    func focus(_ id: WindowID) {
        windows.focusedID = id
    }

    // frame returns the window's frame now.
    func frame(_ id: WindowID) -> Frame {
        windows.frame(id) ?? Frame(x: 0, y: 0, w: 0, h: 0)
    }
}

// A half pressed again steps its cycle to the next size.
@Test func testRunnerHalfCycles() {
    let rig = ActionRig()
    #expect(rig.runner.run("left-half"))
    let first = rig.frame(rig.free)
    let ch = rig.anchors.channel(rig.screens.screens.usable[0])
    #expect(near(first, Frame(x: ch.x, y: ch.y, w: ch.w / 2, h: ch.h)))
    #expect(rig.runner.run("left-half"))
    let second = rig.frame(rig.free)
    #expect(second != first)
    #expect(second.x == ch.x)
}

// Maximize on a pin lifts it, and again lowers it.
@Test func testRunnerMaximizeLiftsPin() {
    let rig = ActionRig()
    #expect(
        rig.anchors.pinned(
            WindowInfo(
                id: rig.slack, bundle: "com.tinyspeck.slackmacgap", frame: rig.frame(rig.slack),
                onHost: true, isMain: true)))
    rig.focus(rig.slack)
    #expect(rig.runner.run("maximize"))
    #expect(rig.anchors.isLifted(rig.slack))
    #expect(rig.runner.run("maximize"))
    #expect(!rig.anchors.isLifted(rig.slack))
}

// Restore after maximize puts the window back.
@Test func testRunnerRestoreAfterMaximize() {
    let rig = ActionRig()
    let start = rig.frame(rig.free)
    #expect(rig.runner.run("maximize"))
    #expect(rig.frame(rig.free) != start)
    #expect(rig.runner.run("restore"))
    #expect(near(rig.frame(rig.free), start))
}

// A fill stops at the next window.
@Test func testRunnerFillStopsAtWindow() {
    let rig = ActionRig()
    let wall = rig.windows.add(bundle: "com.example.wall", frame: Frame(x: 2800, y: 100, w: 400, h: 1000))
    rig.focus(rig.free)
    #expect(rig.runner.run("fill-right"))
    let f = rig.frame(rig.free)
    #expect(f.x == 1400)
    #expect(near(Frame(x: f.x + f.w, y: 0, w: 0, h: 0), Frame(x: rig.frame(wall).x, y: 0, w: 0, h: 0)))
}

// A looping chain steps one action per press and wraps.
@Test func testRunnerChainStepsAndLoops() {
    let rig = ActionRig { $0.chains = [Chain(name: "sides", steps: ["left-half", "right-half"], loops: true)] }
    let ch = rig.anchors.channel(rig.screens.screens.usable[0])
    #expect(rig.runner.run("chain:sides"))
    #expect(rig.frame(rig.free).x == ch.x)
    #expect(rig.runner.run("chain:sides"))
    #expect(
        near(
            Frame(x: rig.frame(rig.free).x + rig.frame(rig.free).w, y: 0, w: 0, h: 0),
            Frame(x: ch.x + ch.w, y: 0, w: 0, h: 0)))
    #expect(rig.runner.run("chain:sides"))
    #expect(rig.frame(rig.free).x == ch.x)
}

// A link refuses the closing actions, directly or as a chain step, and nothing else.
@Test func testRunnerLinkRefusesClosing() {
    let rig = ActionRig {
        $0.chains = [
            Chain(name: "Shut", steps: ["left-half", "close-others"]),
            Chain(name: "Halves", steps: ["left-half", "right-half"]),
        ]
    }
    #expect(rig.runner.linkRefused("close-window") == "close-window")
    #expect(rig.runner.linkRefused("close-others") == "close-others")
    #expect(rig.runner.linkRefused("chain:Shut") == "close-others")
    #expect(rig.runner.linkRefused("left-half") == nil)
    #expect(rig.runner.linkRefused("minimize-others") == nil)
    #expect(rig.runner.linkRefused("chain:Halves") == nil)
}

// A link's verdict runs what this platform supports, refuses closing, and calls the rest unknown.
@Test(
    arguments: [
        ("left-half", LinkVerdict.run),
        ("chain:Halves", .run),
        ("close-window", .refused("close-window")),
        ("close-others", .refused("close-others")),
        ("chain:Shut", .refused("close-others")),
        ("no-such-action", .unknown),
        ("chain:Missing", .unknown),
        ("", .unknown),
    ] as [(String, LinkVerdict)])
func testRunnerLinkVerdict(name: String, want: LinkVerdict) {
    let rig = ActionRig {
        $0.chains = [
            Chain(name: "Shut", steps: ["left-half", "close-others"]),
            Chain(name: "Halves", steps: ["left-half", "right-half"]),
        ]
    }
    #expect(rig.runner.linkVerdict(name) == want)
}

// Move cursor warps the pointer to the center of the window an action moved.
@Test func testRunnerMoveCursorWarps() {
    let pointer = FakePointer()
    let windows = FakeWindows()
    let screens = FakeScreens.ultrawide()
    let clock = FakeClock()
    var c = Choices()
    c.behavior.moveCursor = true
    let engine = newTestEngine(
        newTestPlatform(windows: windows, screens: screens, clock: clock, store: FakeStore(c), pointer: pointer))
    let runner = engine.actions
    let id = windows.add(bundle: "com.example.pad", frame: Frame(x: 1400, y: 300, w: 900, h: 700), focus: true)
    #expect(runner.run("left-half"))
    let f = windows.frame(id)!
    #expect(pointer.warps == [Point(x: f.x + f.w / 2, y: f.y + f.h / 2)])
}

// Nothing runs while paused.
@Test func testRunnerPausedRefuses() {
    let rig = ActionRig { $0.paused = true }
    let before = rig.windows.calls.count
    #expect(!rig.runner.run("left-half"))
    #expect(!rig.windows.calls.dropFirst(before).contains { if case .move = $0 { true } else { false } })
}

// A pin refuses an action that is not a part of its slot, such as center.
@Test func testRunnerPinRefusesCenter() {
    let rig = ActionRig()
    rig.focus(rig.slack)
    let held = rig.frame(rig.slack)
    #expect(!rig.runner.run("center"))
    #expect(rig.frame(rig.slack) == held)
}

// With slotStacks on, a half on a pin places it inside its slot.
@Test func testRunnerSlotStacksPlacesPart() {
    let rig = ActionRig { $0.slotStacks = true }
    rig.focus(rig.slack)
    let slot = rig.frame(rig.slack)
    #expect(rig.runner.run("left-half"))
    let f = rig.frame(rig.slack)
    #expect(near(f, Frame(x: slot.x, y: slot.y, w: slot.w / 2, h: slot.h)))
}

// Undo steps a window back to before its last move and redo steps forward again.
@Test func testRunnerUndoRedo() {
    let rig = ActionRig()
    let start = rig.frame(rig.free)
    #expect(rig.runner.run("left-half"))
    let moved = rig.frame(rig.free)
    #expect(rig.runner.run("undo-move"))
    #expect(near(rig.frame(rig.free), start))
    #expect(rig.runner.run("redo-move"))
    #expect(near(rig.frame(rig.free), moved))
}

// Undo and redo land through the read back with no full wake, and redo keeps the history, so a
// second undo still steps back.
@Test func testRunnerUndoRedoLandsWithoutWake() {
    let rig = ActionRig()
    let start = rig.frame(rig.free)
    #expect(rig.runner.run("left-half"))
    let moved = rig.frame(rig.free)
    let woke = rig.engine.passes.fullWoke
    #expect(rig.runner.run("undo-move"))
    #expect(near(rig.frame(rig.free), start))
    #expect(rig.runner.run("redo-move"))
    #expect(near(rig.frame(rig.free), moved))
    #expect(rig.engine.passes.fullWoke == woke)
    #expect(rig.runner.run("undo-move"))
    #expect(near(rig.frame(rig.free), start))
}

// Restore inside the channel wakes no pass, and a restore that lands outside the channel wakes
// one, which keeps the window in the channel.
@Test func testRunnerRestoreWakesOnlyOutsideChannel() {
    let rig = ActionRig()
    let ch = rig.anchors.channel(rig.screens.screens.usable[0])
    #expect(rig.runner.run("maximize"))
    var woke = rig.engine.passes.fullWoke
    #expect(rig.runner.run("restore"))
    #expect(rig.engine.passes.fullWoke == woke)

    let outside = Frame(x: ch.x + ch.w - 300, y: 300, w: 900, h: 700)
    rig.windows.nudge(rig.free, to: outside)
    #expect(rig.runner.run("left-half"))
    woke = rig.engine.passes.fullWoke
    rig.clock.advance(by: 1)
    #expect(rig.runner.run("restore"))
    #expect(near(rig.frame(rig.free), outside))
    #expect(rig.engine.passes.fullWoke > woke)
    rig.pass()
    let f = rig.frame(rig.free)
    #expect(f.x + f.w <= ch.x + ch.w + Anchors.tolerance)
}

// The routed actions go through the engine: supports follows the features the engine declares and
// what the platform's actions handle, and a menu name runs on the platform.
@Test func testRunnerRoutesThroughEngine() {
    let menu = TestPlatformActions([Keymaps.menuName])
    let windows = FakeWindows()
    let none = newTestEngine(
        newTestPlatform(windows: windows, screens: FakeScreens.ultrawide(), clock: FakeClock()), features: [])
    #expect(!none.actions.supports("stash"))
    #expect(!none.actions.supports(Keymaps.menuName))
    #expect(none.actions.supports("left-half"))
    let all = newTestEngine(
        newTestPlatform(windows: windows, screens: FakeScreens.ultrawide(), clock: FakeClock()),
        platformActions: menu)
    #expect(all.actions.supports("stash"))
    #expect(all.actions.supports(Keymaps.menuName))
    #expect(all.actions.run(Keymaps.menuName))
    #expect(menu.ran == [Keymaps.menuName])
}
