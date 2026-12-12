import Foundation

import MooringsCore
import MooringsEngine
import MooringsTesting
import Testing

// EngineRig is one Engine on fakes over one 3440x1440 ultrawide with one free window focused and the
// routed features given.
final class EngineRig {
    // routedNames lists one routed action of each feature: a grid, a stash, an organize, a tiling, a
    // workspace and a profile name.
    static let routedNames = [
        Overlay.gridName, "stash", "cycle-stacked-windows", "tiling-columns", "workspace:desk", "profile:work",
    ]

    // windows is the fake window store.
    let windows = FakeWindows()
    // screens is the fake ultrawide.
    let screens = FakeScreens.ultrawide()
    // clock is the fake clock.
    let clock = FakeClock(100)
    // log keeps every line logged.
    let log = FakeLog()
    // engine is the engine under test.
    let engine: Engine
    // pad is the free window, focused.
    let pad: WindowID

    // init builds the rig with features and choices changed by edit, with a workspace desk and a
    // profile work saved so their names are runnable.
    init(features: Engine.Features, _ edit: (inout Choices) -> Void = { _ in }) {
        var c = Choices(slots: [:])
        c.workspaces["desk"] = Workspace(name: "desk", slots: [:], widths: nil, heights: nil, windows: [], setup: nil)
        c.profiles = [Profile(name: "work", settings: c.profileSettings())]
        edit(&c)
        engine = newTestEngine(
            newTestPlatform(windows: windows, screens: screens, clock: clock, store: FakeStore(c), log: log),
            features: features)
        pad = windows.add(bundle: "com.example.pad", frame: Frame(x: 1400, y: 300, w: 900, h: 700), focus: true)
    }

    // actionLines lists the text of the lines logged under .actions.
    var actionLines: [String] { log.lines.filter { $0.category == .actions }.map(\.text) }
}

// Test 0: The routed names used below are routed and runnable on any platform.
@Test func testEngineRoutedNamesAreRouted() {
    let rig = EngineRig(features: .all)
    for name in EngineRig.routedNames {
        #expect(rig.engine.actions.routed(name), "\(name)")
        #expect(rig.engine.actions.runnable(name), "\(name)")
    }
}

// Test 1: An engine with no features supports none of the routed actions, runs none, and logs one
// actions line for each.
@Test func testEngineNoFeaturesRunsNoRouted() {
    let rig = EngineRig(features: [])
    for name in EngineRig.routedNames {
        #expect(!rig.engine.actions.supports(name), "\(name)")
        #expect(!rig.engine.actions.run(name), "\(name)")
    }
    #expect(rig.actionLines == EngineRig.routedNames.map { "\($0): not on this platform yet" })
}

// Test 2: An engine with every feature supports each routed action.
@Test func testEngineAllFeaturesSupportsRouted() {
    let rig = EngineRig(features: .all)
    for name in EngineRig.routedNames {
        #expect(rig.engine.actions.supports(name), "\(name)")
    }
}

// Test 3: Negative control: every feature but the stash supports every routed action but the stash.
@Test func testEngineWithoutStashDropsOnlyStash() {
    let rig = EngineRig(features: Engine.Features.all.subtracting(.stash))
    for name in EngineRig.routedNames {
        #expect(rig.engine.actions.supports(name) == (name != "stash"), "\(name)")
    }
}

// Test 4: A Command-drag dropped at the left edge stashes with the stash feature, and without it
// stashes nothing and drops as a plain drag does.
@Test func testEngineDragStashNeedsFeature() {
    for features in [Engine.Features.all, []] {
        let rig = EngineRig(features: features)
        let drag = rig.engine.drag
        drag.began(window: rig.pad, moving: true)
        rig.windows.nudge(rig.pad, to: Frame(x: 600, y: 300, w: 900, h: 700))
        drag.moved(Point(x: 0, y: 700), held: .command)
        drag.ended(held: .command)
        let stashed = !rig.engine.stasher.entries.isEmpty
        #expect(stashed == features.contains(.stash), "\(features)")
        #expect(rig.engine.anchors.stashed.isEmpty == !features.contains(.stash), "\(features)")
    }
}

// Test 5: One engine runs a pass that pins an anchored app, applies an action to the focused
// window, and follows a drag to the left half.
@Test func testEngineRunsPassActionAndDrag() {
    let rig = EngineRig(features: .all) { $0.slots = [.leftTop: ["com.tinyspeck.slackmacgap"]] }
    let slack = rig.windows.add(bundle: "com.tinyspeck.slackmacgap", frame: Frame(x: 1500, y: 200, w: 800, h: 600))
    rig.windows.focusedID = rig.pad
    var passes = 0
    rig.engine.observers.passed = { _, _ in passes += 1 }
    rig.engine.moor()
    #expect(passes == 1)
    let u = rig.screens.screens.usable[0]
    let ch = rig.engine.anchors.channel(u)
    #expect(near(rig.windows.frame(slack), Frame(x: u.x, y: u.y, w: ch.x - u.x, h: u.h)))
    #expect(rig.engine.actions.run("maximize"))
    #expect(near(rig.windows.frame(rig.pad), ch))
    var drops: [SnapDrop?] = []
    rig.engine.observers.dropped = { _, d in drops.append(d) }
    let dragged = Frame(x: ch.x + 10, y: 300, w: 900, h: 700)
    rig.engine.drag.began(window: rig.pad, moving: true)
    rig.windows.nudge(rig.pad, to: dragged)
    rig.engine.drag.moved(Point(x: 2, y: 700), held: [])
    rig.engine.drag.ended(held: [])
    #expect(drops.count == 1)
    #expect(drops.first.flatMap { $0 } != nil)
    #expect(rig.windows.frame(rig.pad) != dragged)
}

// Test 6: Negative control: an engine whose store is not ready runs no pass and moves nothing.
@Test func testEngineNotReadyMovesNothing() {
    let rig = EngineRig(features: .all) { $0.slots = [.leftTop: ["com.tinyspeck.slackmacgap"]] }
    let slack = rig.windows.add(bundle: "com.tinyspeck.slackmacgap", frame: Frame(x: 1500, y: 200, w: 800, h: 600))
    rig.windows.ready = false
    var passes = 0
    rig.engine.observers.passed = { _, _ in passes += 1 }
    rig.engine.start()
    rig.clock.advance(by: 2)
    #expect(passes == 0)
    #expect(rig.windows.frame(slack) == Frame(x: 1500, y: 200, w: 800, h: 600))
    #expect(!rig.engine.actions.run("maximize"))
}

// Test 7: Save writes the choices, binds the supported shortcuts, and logs the problems with the
// saved ones; a store that cannot write logs it and keeps the choices in effect.
@Test func testEngineSaveBindsSupported() throws {
    let store = FakeStore()
    let keys = FakeKeys()
    let log = FakeLog()
    let windows = FakeWindows()
    let engine = newTestEngine(
        newTestPlatform(
            windows: windows, screens: FakeScreens.ultrawide(), clock: FakeClock(), store: store, keys: keys,
            log: log),
        features: [])
    engine.anchors.choices.gapPx = 6
    engine.save()
    #expect(store.saved?.gapPx == 6)
    #expect(!keys.bound.isEmpty)
    #expect(keys.bound.keys.allSatisfy { engine.actions.supports($0) })
    #expect(keys.bound.keys.contains("left-half"))
    #expect(!keys.bound.keys.contains { engine.actions.routed($0) })
    store.failing = true
    engine.anchors.choices.gapPx = 8
    engine.save()
    #expect(log.lines.contains { $0.category == .choices && $0.text.hasPrefix("choices not saved") })
    #expect(engine.anchors.choices.gapPx == 8)
}

// Test 8: Reload reads the store's new choices and binds again.
@Test func testEngineReloadReadsStore() {
    let store = FakeStore()
    let keys = FakeKeys()
    let engine = newTestEngine(
        newTestPlatform(
            windows: FakeWindows(), screens: FakeScreens.ultrawide(), clock: FakeClock(), store: store, keys: keys))
    var c = Choices()
    c.gapPx = 12
    c.shortcuts["left-half"] = nil
    store.rewrite(c)
    engine.reload()
    #expect(engine.anchors.choices.gapPx == 12)
    #expect(keys.bound == Bindings(c).map.filter { engine.actions.supports($0.key) })
}

// Test 9: A full wake makes the next pass read every app, a landed action wakes nothing, and a
// moved event after it wakes narrow.
@Test func testEngineWakesFullAndNarrow() {
    let rig = EngineRig(features: .all)
    rig.engine.moor()
    rig.clock.advance(by: Pace.settleSeconds + 1)
    rig.engine.passes.stop()
    rig.engine.landed(rig.pad, at: Frame(x: 1400, y: 300, w: 900, h: 700))
    #expect(rig.engine.passes.due == nil)
    rig.engine.handle(.moved(rig.pad))
    #expect(rig.engine.passes.due != nil)
    var from = rig.windows.calls.count
    rig.engine.moor()
    #expect(rig.windows.calls.dropFirst(from).first == .scan(full: false))
    from = rig.windows.calls.count
    rig.engine.wake()
    rig.engine.moor()
    #expect(rig.windows.calls.dropFirst(from).first == .scan(full: true))
}

// Test 10: A grant between passes starts the events once and says Moorings is ready.
@Test func testEngineGrantStartsEvents() {
    let windows = FakeWindows()
    windows.ready = false
    let notifier = FakeNotifier()
    let platform = newTestPlatform(
        windows: windows, screens: FakeScreens.ultrawide(), clock: FakeClock(), notifier: notifier)
    let engine = newTestEngine(platform)
    let events = platform.events as! FakeEvents
    engine.moor()
    #expect(events.started == 0)
    windows.ready = true
    engine.moor()
    engine.moor()
    #expect(events.started == 1)
    #expect(notifier.notes.map(\.title) == ["Moorings is ready"])
    windows.ready = false
    engine.moor()
    #expect(events.stopped == 1)
}

// Test 11: Negative control: a store that could act all along starts nothing and says nothing.
@Test func testEngineSteadyReadyStartsNothing() {
    let notifier = FakeNotifier()
    let platform = newTestPlatform(
        windows: FakeWindows(), screens: FakeScreens.ultrawide(), clock: FakeClock(), notifier: notifier)
    let engine = newTestEngine(platform)
    let events = platform.events as! FakeEvents
    for _ in 0..<3 {
        engine.moor()
    }
    #expect(events.started == 0)
    #expect(events.stopped == 0)
    #expect(notifier.notes.isEmpty)
}

// Test 12: Choices another program wrote are read before the next pass and their shortcuts bound,
// once; a store that did not change reloads nothing.
@Test func testEngineReloadsChangedStore() {
    let store = FakeStore()
    let keys = FakeKeys()
    let log = FakeLog()
    let engine = newTestEngine(
        newTestPlatform(
            windows: FakeWindows(), screens: FakeScreens.ultrawide(), clock: FakeClock(), store: store, keys: keys,
            log: log))
    let reloads = { log.lines.filter { $0.category == .choices && $0.text == "choices reloaded" }.count }
    engine.moor()
    #expect(reloads() == 0)
    var c = Choices()
    c.gapPx = 14
    c.shortcuts["left-half"] = nil
    store.rewrite(c)
    engine.moor()
    #expect(engine.anchors.choices == c)
    #expect(keys.bound == Bindings(c).map.filter { engine.actions.supports($0.key) })
    #expect(reloads() == 1)
    engine.moor()
    #expect(reloads() == 1)
}

// Test 13: An app launch makes the scans read every app for Pace.launchSeconds, past the settle.
@Test func testEngineLaunchReadsEveryApp() {
    let rig = EngineRig(features: .all)
    rig.engine.start()
    rig.clock.advance(by: Pace.settleSeconds + 1)
    rig.windows.onEvent?(.appLaunched("com.example.new"))
    rig.clock.advance(by: Pace.settleSeconds + 1)
    rig.engine.passes.stop()
    var from = rig.windows.calls.count
    rig.engine.moor()
    #expect(rig.windows.calls.dropFirst(from).first == .scan(full: true))
    rig.clock.advance(by: Pace.launchSeconds)
    rig.engine.passes.stop()
    from = rig.windows.calls.count
    rig.engine.moor()
    #expect(rig.windows.calls.dropFirst(from).first == .scan(full: false))
}

// Test 14: Negative control: a move of a window no pass listed, after the windows settled, wakes
// exactly one narrow pass.
@Test func testEngineUnknownMoveWakesOnePass() {
    let rig = EngineRig(features: .all)
    rig.engine.start()
    rig.clock.advance(by: Pace.settleSeconds + 1)
    #expect(rig.engine.passes.due == nil)
    var passes = 0
    rig.engine.observers.passed = { _, _ in passes += 1 }
    var noticed: [WindowEvent] = []
    rig.engine.observers.noticed = { e, _ in noticed.append(e) }
    let from = rig.windows.calls.count
    rig.windows.onEvent?(.moved(999))
    rig.clock.advance(by: Pace.settleSeconds + 1)
    #expect(noticed == [.moved(999)])
    #expect(passes == 1)
    #expect(rig.windows.calls.dropFirst(from).first == .scan(full: false))
}

// Test 15: A store whose saved choices cannot be read starts the engine on the defaults and logs why
// under .choices, once.
@Test func testEngineLogsChoicesFallback() {
    let store = FakeStore()
    store.spoil(Data(#"{"gapPx":"#.utf8))
    let log = FakeLog()
    let windows = FakeWindows()
    let engine = newTestEngine(
        newTestPlatform(
            windows: windows, screens: FakeScreens.ultrawide(), clock: FakeClock(100), store: store, log: log))
    engine.start()
    let lines = log.lines.filter { $0.category == .choices }.map(\.text)
    #expect(lines.filter { $0.hasPrefix("choices fell back to the defaults: ") }.count == 1, "\(lines)")
    #expect(engine.anchors.choices == Choices())
    #expect(store.aside != nil)
}

// Test 16: Negative control: a store that reads its saved choices logs no fallback.
@Test func testEngineLogsNoFallbackForGoodChoices() {
    let log = FakeLog()
    let engine = newTestEngine(
        newTestPlatform(
            windows: FakeWindows(), screens: FakeScreens.ultrawide(), clock: FakeClock(100), store: FakeStore(),
            log: log))
    engine.start()
    #expect(!log.lines.contains { $0.text.hasPrefix("choices fell back") })
}

// fillRig returns an engine rig declaring features with a second free window and the focused one
// filling the channel, after a pass, and its fake keys.
private func fillRig(
    features: Engine.Features = .all, _ edit: (inout Choices) -> Void = { _ in }
) -> (EngineRig, FakeKeys, WindowID) {
    let rig = EngineRig(features: features, edit)
    let other = rig.windows.add(bundle: "com.example.pad", frame: Frame(x: 1500, y: 350, w: 700, h: 500))
    rig.windows.focusedID = rig.pad
    let s = rig.screens.current()
    let w = rig.windows.scan(s, full: true).windows.first { $0.id == rig.pad }!
    #expect(rig.engine.actions.fill(w, screens: s))
    rig.engine.moor()
    return (rig, rig.engine.platform.keys as! FakeKeys, other)
}

// Test 17: A pass with the focused window filling the channel claims Control-Left and Right, and
// with the switch off it never claims.
@Test func testEngineChannelCycleClaims() {
    let (rig, keys, _) = fillRig()
    #expect(rig.engine.channelCycle.claimed)
    #expect(keys.claimed == ChannelCycle.keys && keys.claims == 1)
    rig.engine.moor()
    #expect(keys.claims == 1, "a pass with nothing changed does not claim again")
    let (off, offKeys, _) = fillRig { $0.channelCycle = false }
    #expect(!off.engine.channelCycle.claimed && offKeys.claims == 0)
}

// Test 18: Shutdown lets the claimed keys go.
@Test func testEngineChannelCycleShutdown() {
    let (rig, keys, _) = fillRig()
    rig.engine.shutdown()
    #expect(!rig.engine.channelCycle.claimed && keys.claimed.isEmpty && keys.unclaims == 1)
}

// Test 19: A grab and an ungrab, as the throw overlay makes while its trigger key is held, leave the
// claim standing, and Control-Right then fills the channel with the other window and focuses it.
@Test func testEngineChannelCycleSurvivesGrab() {
    let (rig, keys, other) = fillRig()
    _ = keys.grab([GrabKey(key: "left", modifiers: [], tag: "throw-left")]) { _ in }
    keys.ungrab()
    #expect(keys.claimed == ChannelCycle.keys)
    let fill = rig.windows.frame(rig.pad)!
    keys.press(GrabKey(key: "right", modifiers: .control, tag: ""))
    #expect(rig.windows.focusedID == other)
    #expect(Actions.near(rig.windows.frame(other)!, fill, tolerance: 1))
}

// Test 20: A root that does not declare the channel cycle never has its keys claimed, with the switch
// on and the focused window filling the channel.
@Test func testEngineChannelCycleNeedsFeature() {
    var features = Engine.Features.all
    features.remove(.channelCycle)
    let (rig, keys, _) = fillRig(features: features) { $0.channelCycle = true }
    #expect(!rig.engine.channelCycle.claimed)
    #expect(keys.claimed.isEmpty && keys.claims == 0)
}

// Test 21: A sync between passes reads the focused window alone where the store can, with no scan,
// and claims when that window fills the channel.
@Test func testChannelCycleSyncReadsTheFocusedWindowAlone() {
    let (rig, _, _) = fillRig()
    rig.engine.channelCycle.unclaim()
    rig.windows.answersFocused = true
    let from = rig.windows.calls.count
    rig.engine.channelCycle.sync()
    let scans = rig.windows.calls.dropFirst(from).filter { $0 == .scan(full: false) || $0 == .scan(full: true) }
    #expect(scans.isEmpty, "\(scans)")
    #expect(rig.engine.channelCycle.claimed)
}

// Test 22: A sync with no focused window to read alone falls back to the scan.
@Test func testChannelCycleSyncScansWithNoFocusedWindow() {
    let (rig, _, _) = fillRig()
    rig.windows.answersFocused = true
    rig.windows.focusedID = nil
    let from = rig.windows.calls.count
    rig.engine.channelCycle.sync()
    #expect(rig.windows.calls.dropFirst(from).contains(.scan(full: false)))
    #expect(!rig.engine.channelCycle.claimed)
}

// Test 23: A full wake reads every app on the next pass alone, and the pass after it reads the apps
// that changed, which still lists a window shown between the two.
@Test func testEngineFullWakeReadsEveryAppOnce() {
    let rig = EngineRig(features: .all)
    rig.engine.moor()
    rig.clock.advance(by: Pace.settleSeconds + 1)
    rig.engine.passes.stop()
    rig.engine.wake()
    var from = rig.windows.calls.count
    rig.engine.moor()
    #expect(rig.windows.calls.dropFirst(from).first == .scan(full: true))
    let shown = rig.windows.add(bundle: "com.example.new", frame: Frame(x: 1500, y: 300, w: 600, h: 400))
    rig.clock.advance(by: Pace.pollSeconds)
    rig.engine.passes.stop()
    from = rig.windows.calls.count
    rig.engine.moor()
    #expect(rig.windows.calls.dropFirst(from).first == .scan(full: false))
    #expect(rig.engine.passes.lastRead.contains(shown))
}

// A pin moved by hand while paused stays where the owner put it, and goes back to its slot on
// resume, as Selftest's pause and resume checks expect.
@Test func testPausedPinMovedByHandGoesBackOnResume() {
    let rig = PassRig()
    rig.engine.listen()
    let id = rig.windows.add(bundle: PassRig.slackID, frame: Frame(x: 1500, y: 200, w: 800, h: 600), focus: true)
    rig.passes.wake()
    rig.clock.advance(by: 3)
    #expect(near(rig.windows.frame(id), rig.slot))
    rig.anchors.choices.paused = true
    rig.engine.save()
    let moved = Frame(x: 900, y: 200, w: 700, h: 600)
    rig.windows.nudge(id, to: moved)
    rig.clock.advance(by: 3)
    #expect(rig.windows.frame(id) == moved)
    rig.anchors.choices.paused = false
    rig.engine.save()
    rig.clock.advance(by: 3)
    #expect(near(rig.windows.frame(id), rig.slot))
}

// A paused engine runs no pass for window events or the clock, and the first event after resume
// wakes passes again.
@Test func testPausedEngineRunsNoPasses() {
    let rig = PassRig()
    rig.engine.listen()
    var passes = 0
    rig.engine.observers.passed = { _, _ in passes += 1 }
    let id = rig.windows.add(bundle: "com.example.pad", frame: Frame(x: 1500, y: 200, w: 800, h: 600), focus: true)
    rig.passes.wake()
    rig.clock.advance(by: 3)
    rig.anchors.choices.paused = true
    rig.engine.save()
    passes = 0
    for i in 0..<5 {
        rig.windows.nudge(id, to: Frame(x: 1500 + Double(i) * 40, y: 200, w: 800, h: 600))
        rig.clock.advance(by: 0.5)
    }
    rig.clock.advance(by: 30)
    #expect(passes == 0)
    #expect(rig.scheduler.pendingAt == nil)
    rig.anchors.choices.paused = false
    rig.engine.save()
    passes = 0
    rig.windows.nudge(id, to: Frame(x: 1700, y: 200, w: 800, h: 600))
    rig.clock.advance(by: 1)
    #expect(passes > 0)
}

// A paused engine still reads choices another program saved when an event comes, so a resume
// written to the store wakes the passes.
@Test func testPausedEventReadsChoicesSavedElsewhere() {
    let rig = PassRig()
    rig.engine.listen()
    let store = rig.engine.platform.store as! FakeStore
    let id = rig.windows.add(bundle: PassRig.slackID, frame: Frame(x: 1500, y: 200, w: 800, h: 600), focus: true)
    rig.anchors.choices.paused = true
    rig.engine.save()
    rig.windows.nudge(id, to: Frame(x: 1400, y: 200, w: 800, h: 600))
    rig.clock.advance(by: 3)
    #expect(!near(rig.windows.frame(id), rig.slot))
    var resumed = rig.anchors.choices
    resumed.paused = false
    store.rewrite(resumed)
    rig.windows.nudge(id, to: Frame(x: 1300, y: 200, w: 800, h: 600))
    rig.clock.advance(by: 3)
    #expect(!rig.anchors.choices.paused)
    #expect(near(rig.windows.frame(id), rig.slot))
}

// A save that pauses tells the events to go quiet, and a resume another program saved, read on a
// paused event, tells them to speak again.
@Test func testPauseQuietsTheEvents() {
    let rig = PassRig()
    rig.engine.start()
    let events = rig.engine.platform.events as! FakeEvents
    let store = rig.engine.platform.store as! FakeStore
    #expect(!events.quiet)
    rig.anchors.choices.paused = true
    rig.engine.save()
    #expect(events.quiet)
    var resumed = rig.anchors.choices
    resumed.paused = false
    store.rewrite(resumed)
    rig.engine.handle(.wake)
    #expect(!rig.anchors.choices.paused)
    #expect(!events.quiet)
}

// Pausing while an app launches, when passes run every Pace.busySeconds, still leaves no pass set.
@Test func testPausedWhileBusySetsNoPass() {
    let rig = PassRig()
    rig.engine.listen()
    var passes = 0
    rig.engine.observers.passed = { _, _ in passes += 1 }
    rig.engine.handle(.appLaunched("com.example.new"))
    rig.anchors.choices.paused = true
    rig.engine.save()
    passes = 0
    rig.clock.advance(by: Pace.launchSeconds / 2)
    #expect(passes == 0)
    #expect(rig.scheduler.pendingAt == nil)
}

// An action that fills the channel with the front window claims Control-Left and Right at once, on
// the window where it landed, with the one scan the action made to find it.
@Test func testRunClaimsOnTheLandedWindow() {
    let rig = EngineRig(features: .all)
    rig.windows.focusedID = rig.pad
    let from = rig.windows.calls.count
    #expect(rig.engine.actions.run("maximize"))
    #expect(rig.engine.channelCycle.claimed)
    let scans = rig.windows.calls.dropFirst(from).filter { $0 == .scan(full: false) || $0 == .scan(full: true) }
    #expect(scans.count == 1)
}

// An action on the focused window reads it alone where the store can, with no scan, and scans when
// the store cannot.
@Test func testRunReadsTheFocusedWindowAlone() {
    for answers in [true, false] {
        let rig = EngineRig(features: .all)
        rig.windows.focusedID = rig.pad
        rig.windows.answersFocused = answers
        let from = rig.windows.calls.count
        #expect(rig.engine.actions.run("left-half"))
        let scans = rig.windows.calls.dropFirst(from).filter { $0 == .scan(full: false) || $0 == .scan(full: true) }
        #expect(scans.count == (answers ? 0 : 1), "answers \(answers)")
        #expect(rig.windows.frame(rig.pad) != Frame(x: 1400, y: 300, w: 900, h: 700), "answers \(answers)")
    }
}

// A store whose save throws tells saveFailed once for the save, and the choices stay in effect.
@Test func testSaveFailureIsTold() {
    let store = FakeStore(Choices(slots: [:]))
    store.failing = true
    let windows = FakeWindows()
    let engine = newTestEngine(
        newTestPlatform(
            windows: windows, screens: FakeScreens.ultrawide(), clock: FakeClock(100), store: store,
            log: FakeLog()),
        features: .all)
    var told: [String] = []
    engine.observers.saveFailed = { told.append($0) }
    engine.save()
    #expect(told.count == 1)
    #expect(told.first?.hasPrefix("choices not saved") == true)
}

// A sync while paused reads no window, since a paused engine wants no keys.
@Test func testChannelCyclePausedSyncReadsNothing() {
    let rig = EngineRig(features: .all) { $0.paused = true }
    let from = rig.windows.calls.count
    rig.engine.channelCycle.sync()
    #expect(rig.windows.calls.count == from, "\(rig.windows.calls.dropFirst(from))")
    #expect(!rig.engine.channelCycle.claimed)
}

// A claimed cycle whose choices turn paused, with no save, lets the keys go on the next sync and
// reads no window.
@Test func testChannelCyclePausedSyncLetsTheKeysGo() {
    let (rig, keys, _) = fillRig()
    rig.engine.anchors.choices.paused = true
    let from = rig.windows.calls.count
    rig.engine.channelCycle.sync()
    #expect(!rig.engine.channelCycle.claimed)
    #expect(keys.claimed.isEmpty && keys.unclaims == 1)
    #expect(rig.windows.calls.count == from, "\(rig.windows.calls.dropFirst(from))")
}

// A claimed cycle lets the keys go the moment another window comes to the front, before any pass
// runs, so the press typed there moves the caret. The probe's control keeps them until the pass.
@Test func testChannelCycleFocusElsewhereLetsTheKeysGo() {
    let (rig, keys, other) = fillRig()
    rig.engine.handle(.focused(other))
    #expect(!rig.engine.channelCycle.claimed)
    #expect(keys.claimed.isEmpty && keys.unclaims == 1)
    let (held, heldKeys, heldOther) = fillRig()
    held.engine.channelCycle.letsGoOnFocus = false
    held.engine.handle(.focused(heldOther))
    #expect(held.engine.channelCycle.claimed && heldKeys.unclaims == 0)
}

// The fill's own focus event keeps the claim.
@Test func testChannelCycleFocusOnTheFillKeepsTheKeys() {
    let (rig, keys, _) = fillRig()
    rig.engine.handle(.focused(rig.pad))
    #expect(rig.engine.channelCycle.claimed)
    #expect(keys.claimed == ChannelCycle.keys && keys.unclaims == 0)
}

// Control-Right fills the channel with the next window and the claim follows it, so the focus event
// that window's raise sends keeps the keys.
@Test func testChannelCycleFocusAfterACycleKeepsTheKeys() {
    let (rig, keys, other) = fillRig()
    keys.press(GrabKey(key: "right", modifiers: .control, tag: ""))
    #expect(rig.windows.focusedID == other)
    rig.engine.handle(.focused(other))
    #expect(rig.engine.channelCycle.claimed)
    #expect(keys.claimed == ChannelCycle.keys && keys.unclaims == 0)
}

// A screen change writes one anchors line naming the clock, the host, and every display's frame, so
// a log shows how long a display was gone. A window event writes none.
@Test func testEngineScreensChangedLogsDisplays() {
    let rig = EngineRig(features: .all)
    rig.screens.screens = Screens(
        full: [Frame(x: 0, y: 0, w: 1512, h: 982), Frame(x: 1512, y: 0, w: 3440, h: 1440)],
        usable: [Frame(x: 0, y: 38, w: 1512, h: 944), Frame(x: 1512, y: 25, w: 3440, h: 1415)])
    let anchors = { rig.log.lines.filter { $0.category == .anchors }.map(\.text) }
    rig.engine.handle(.moved(rig.pad))
    #expect(anchors().isEmpty, "\(anchors())")
    rig.engine.handle(.screensChanged)
    #expect(
        anchors() == [
            "displays changed at 100 s: 2 attached, host 1 ultrawide;"
                + " 0 vendor - model - points 0,0 1512x982 pixels 1512x982 scale 1;"
                + " 1 vendor - model - points 1512,0 3440x1440 pixels 3440x1440 scale 1"
        ], "\(anchors())")
}

// A Windows monitor device id gives its maker and product codes, and an id of another shape gives
// neither.
@Test func testDisplayFactsReadsPnpIds() {
    let dell = DisplayFacts.pnp("MONITOR\\DEL4127\\{4d36e96e-e325-11ce-bfc1-08002be10318}\\0004")
    #expect(dell.vendor == "DEL" && dell.model == "4127")
    let other = DisplayFacts.pnp("DISPLAY\\Default_Monitor\\1")
    #expect(other.vendor.isEmpty && other.model.isEmpty)
    #expect(DisplayFacts.pnp("").vendor.isEmpty)
}

// pinRig builds an EngineRig with Slack anchored left top, runs a pass so it lands on the left strip,
// and lets the release grace run out. It returns the rig, Slack's window, and the strip.
private func pinRig() -> (EngineRig, WindowID, Frame) {
    let rig = EngineRig(features: .all) { $0.slots = [.leftTop: ["com.tinyspeck.slackmacgap"]] }
    let slack = rig.windows.add(bundle: "com.tinyspeck.slackmacgap", frame: Frame(x: 1500, y: 200, w: 800, h: 600))
    rig.engine.moor()
    let u = rig.screens.screens.usable[0]
    let strip = Frame(x: u.x, y: u.y, w: rig.engine.anchors.channel(u).x - u.x, h: u.h)
    rig.clock.advance(by: 5)
    return (rig, slack, strip)
}

// Test 24: A display change that leaves the host alone but moves a pin, the way Windows reshuffles
// windows when a monitor arrives, places the pin back on its strip and does not release it, and says
// the host did not change.
@Test func testEngineScreensChangedPlacesAMovedPinAgain() {
    let (rig, slack, strip) = pinRig()
    #expect(near(rig.windows.frame(slack), strip))
    rig.screens.screens = Screens(
        full: [Frame(x: 0, y: 0, w: 3440, h: 1440), Frame(x: 3440, y: 0, w: 1920, h: 1080)],
        usable: [Frame(x: 0, y: 25, w: 3440, h: 1415), Frame(x: 3440, y: 25, w: 1920, h: 1055)])
    rig.windows.nudge(slack, to: Frame(x: 3600, y: 100, w: 800, h: 600))
    #expect(!rig.engine.screensChanged())
    rig.engine.moor()
    #expect(near(rig.windows.frame(slack), strip), "\(String(describing: rig.windows.frame(slack)))")
    #expect(!rig.engine.anchors.isReleased(slack))
}

// Test 25: Negative control for Test 24: the same move with no display change is a hand move, so the
// pin is released where it was put.
@Test func testEngineMovedPinWithoutScreenChangeIsReleased() {
    let (rig, slack, _) = pinRig()
    let moved = Frame(x: 1600, y: 100, w: 800, h: 600)
    rig.engine.drag.handDrag(at: Point(x: 1700, y: 110)) { rig.windows.nudge(slack, to: moved) }
    rig.engine.moor()
    #expect(rig.engine.anchors.isReleased(slack))
    #expect(rig.windows.frame(slack) == moved)
}

// Test 25b: A pin that shifts while the owner clicks without dragging is not released and is put
// back on its strip, so a click that makes an app nudge its own window never lets it go.
@Test func testEngineClickShiftedPinIsNotReleased() {
    let (rig, slack, strip) = pinRig()
    let p = Point(x: strip.x + 100, y: strip.y + 10)
    rig.engine.drag.began(moving: false, at: p)
    rig.windows.nudge(slack, to: Frame(x: strip.x, y: strip.y + 3, w: strip.w, h: strip.h - 3))
    rig.engine.drag.moved(Point(x: p.x + 1, y: p.y), held: [])
    rig.engine.drag.ended(held: [])
    rig.engine.moor()
    #expect(!rig.engine.anchors.isReleased(slack))
    #expect(near(rig.windows.frame(slack), strip), "\(String(describing: rig.windows.frame(slack)))")
}

// Test 26: A pin released by hand stays released through a display change on the same host, and a
// change of host anchors it again on the new host's strip.
@Test func testEngineHostChangeAnchorsAReleasedPin() {
    let (rig, slack, _) = pinRig()
    rig.engine.drag.handDrag(at: Point(x: 1700, y: 110)) {
        rig.windows.nudge(slack, to: Frame(x: 1600, y: 100, w: 800, h: 600))
    }
    rig.engine.moor()
    #expect(rig.engine.anchors.isReleased(slack))
    rig.screens.screens = Screens(
        full: [Frame(x: -1920, y: 0, w: 1920, h: 1080), Frame(x: 0, y: 0, w: 3440, h: 1440)],
        usable: [Frame(x: -1920, y: 25, w: 1920, h: 1055), Frame(x: 0, y: 25, w: 3440, h: 1415)], host: 1,
        isUltrawide: true)
    #expect(!rig.engine.screensChanged())
    rig.engine.moor()
    #expect(rig.engine.anchors.isReleased(slack))
    let wide = Frame(x: 0, y: 0, w: 5120, h: 1440)
    let u = Frame(x: 0, y: 25, w: 5120, h: 1415)
    rig.screens.screens = Screens(full: [wide], usable: [u], host: 0, isUltrawide: true)
    #expect(rig.engine.screensChanged())
    rig.engine.moor()
    #expect(!rig.engine.anchors.isReleased(slack))
    let strip = Frame(x: u.x, y: u.y, w: rig.engine.anchors.channel(u).x - u.x, h: u.h)
    #expect(near(rig.windows.frame(slack), strip), "\(String(describing: rig.windows.frame(slack)))")
}

// Test 27: The host key names the host's frame in whole units, its kind and its scale, the text the
// Windows host probe prints, and none when no display is attached.
@Test func testEngineHostKey() {
    let wide = Screens(
        full: [Frame(x: 0, y: 0, w: 3440, h: 1440)], usable: [Frame(x: 0, y: 25, w: 3440, h: 1415)], host: 0,
        isUltrawide: true, hostScale: 1.5)
    #expect(Engine.hostKey(wide) == "0 25 3440 1415 true 1.5")
    #expect(Engine.hostKey(Screens(full: [], usable: [], host: nil, isUltrawide: false)) == "none false 1.0")
}

// Test 28: Remember size makes the front window's size the specified size, saves it and says so, and
// Specified then gives another window that size.
@Test func testEngineRememberSize() {
    let notifier = FakeNotifier()
    let windows = FakeWindows()
    let screens = FakeScreens.ultrawide()
    let clock = FakeClock(100)
    let store = FakeStore()
    let engine = newTestEngine(
        newTestPlatform(windows: windows, screens: screens, clock: clock, notifier: notifier, store: store))
    let pad = windows.add(bundle: "com.example.pad", frame: Frame(x: 1400, y: 300, w: 912, h: 640), focus: true)
    #expect(engine.actions.supports(Actions.rememberSizeName))
    #expect(engine.actions.run(Actions.rememberSizeName))
    #expect(windows.frame(pad) == Frame(x: 1400, y: 300, w: 912, h: 640))
    #expect(engine.anchors.choices.behavior.specifiedWidth == 912)
    #expect(engine.anchors.choices.behavior.specifiedHeight == 640)
    #expect(store.load().choices.behavior.specifiedWidth == 912)
    #expect(notifier.notes.last?.title == "Specified size is 912 by 640", "\(notifier.notes)")
    let other = windows.add(bundle: "com.example.other", frame: Frame(x: 200, y: 200, w: 500, h: 400), focus: true)
    #expect(engine.actions.run("specified"))
    #expect(windows.frame(other)?.w == 912 && windows.frame(other)?.h == 640)
    #expect(Keymaps.known(Actions.rememberSizeName) && Keymaps.label(Actions.rememberSizeName) == "Remember size")
}
