import Foundation
import Testing

@testable import MooringsCore

// safari and notes are the extra bundles the lift scenarios use.
let safari = "com.apple.Safari"
let notes = "com.apple.Notes"
// vlc is the bundle of a player that resizes itself to its video.
let vlc = "org.videolan.vlc"

// LiftWorld holds windows that take moves the way real apps do: a window keeps its minimum size or
// its aspect ratio, leaves fullscreen when asked unless it is stuck, and reports its frame back
// after each move.
struct LiftWorld {
    // Windows lists the movable windows, front-most first.
    var windows: [WindowInfo] = []
    // MinSize holds the smallest size each window will take.
    var minSize: [WindowID: (w: Double, h: Double)] = [:]
    // Aspect holds the width over height each window keeps, its height following its width.
    var aspect: [WindowID: Double] = [:]
    // Late holds the frame a window reports once, on its next move, while still resizing itself.
    var late: [WindowID: Frame] = [:]
    // Midway holds the frame a window reports once, on its next move, while it animates on to the
    // frame it was given.
    var midway: [WindowID: Frame] = [:]
    // Stuck holds the windows that ignore a request to leave fullscreen.
    var stuck: Set<WindowID> = []
    // Moves counts the frame changes each window was given.
    var moves: [WindowID: Int] = [:]
    // Exits counts the requests each window got to leave fullscreen.
    var exits: [WindowID: Int] = [:]
    // Released collects every window a pass released.
    var released: [WindowID] = []
    // Clock is the time in seconds the next pass sees.
    var clock = 1000.0
    // MouseHeld reports whether the primary button is down.
    var mouseHeld = false
    // Unreadable holds the windows whose frame cannot be read back after a move, as with a busy app.
    var unreadable: Set<WindowID> = []

    // add appends a window that reports a green button and returns its id.
    @discardableResult
    mutating func add(_ bundle: String, _ frame: Frame, main: Bool = true) -> WindowID {
        let id = WindowID(windows.count + 1)
        windows.append(WindowInfo(id: id, bundle: bundle, frame: frame, onHost: true, isMain: main))
        return id
    }

    // frame returns the frame of the window with id.
    func frame(_ id: WindowID) -> Frame {
        windows.first { $0.id == id }!.frame
    }

    // info returns the window with id, its green button 52 points in and 6 down.
    func info(_ id: WindowID) -> WindowInfo {
        var w = windows.first { $0.id == id }!
        w.zoomRect = Frame(x: w.frame.x + 52, y: w.frame.y + 6, w: 14, h: 14)
        return w
    }

    // set puts the window with id at frame, as the owner would.
    mutating func set(_ id: WindowID, _ frame: Frame) {
        windows[windows.firstIndex { $0.id == id }!].frame = frame
    }

    // drag puts the window with id at frame and tells anchors the pointer dragged, as the owner
    // dragging it by hand would.
    mutating func drag(_ anchors: Anchors, _ id: WindowID, _ frame: Frame) {
        set(id, frame)
        anchors.dragged()
    }

    // full puts the window with id in or out of native fullscreen.
    mutating func full(_ id: WindowID, _ on: Bool) {
        windows[windows.firstIndex { $0.id == id }!].isFullScreen = on
    }

    // remove closes the window with id.
    mutating func remove(_ id: WindowID) {
        windows.removeAll { $0.id == id }
    }

    // take applies frame to the window with id, kept at its minimum size and aspect ratio, and
    // returns where it landed.
    mutating func take(_ id: WindowID, _ frame: Frame) -> Frame {
        var got = late.removeValue(forKey: id) ?? frame
        if let m = minSize[id] {
            got.w = max(got.w, m.w)
            got.h = max(got.h, m.h)
        }
        if let a = aspect[id] {
            got.h = (got.w / a).rounded()
        }
        set(id, got)
        moves[id, default: 0] += 1
        return got
    }

    // pass runs one moor pass and applies its moves, reading each frame back as the app does.
    mutating func pass(_ anchors: Anchors) {
        let scene = Scene(screen: wide, windows: windows.map { info($0.id) }, mouseHeld: mouseHeld, now: clock)
        for move in anchors.moor(scene) {
            if move.exitFullScreen {
                exits[move.id, default: 0] += 1
                if !stuck.contains(move.id) {
                    full(move.id, false)
                }
                continue
            }
            var got = take(move.id, move.frame)
            if let m = midway.removeValue(forKey: move.id) {
                got = m
            }
            if unreadable.contains(move.id) {
                anchors.unread(move)
                continue
            }
            if let again = anchors.landed(move, got: got) {
                _ = take(again.id, again.frame)
            }
        }
        released += anchors.justReleased
    }

    // click asks anchors what a click at x, y on a green button does.
    func click(_ anchors: Anchors, _ x: Double, _ y: Double, option: Bool = false) -> ZoomAction? {
        anchors.zoomClick(Point(x: x, y: y), option: option, front: windows.map { ($0.id, $0.frame) })
    }
}

// liftAnchors returns Anchors with Slack on the left and iTerm on the right, both opening.
func liftAnchors(_ choices: Choices = Choices(slots: [.leftTop: [slack], .rightTop: [iterm]])) -> Anchors {
    let anchors = Anchors(choices: choices)
    anchors.launch(now: 1000)
    return anchors
}

// Lua case 14: Native fullscreen on the ultrawide is turned into a channel fill.
@Test func testLiftFullscreenFills() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let w = world.add(safari, Frame(x: 1000, y: 200, w: 800, h: 600))
    world.pass(anchors)
    world.full(w, true)
    world.pass(anchors)
    #expect(world.info(w).isFullScreen == false)
    world.pass(anchors)
    #expect(world.frame(w) == Frame(x: 512, y: 25, w: 2304, h: 1415))
}

// Lua case 15: Unticking Fullscreen fills the channel leaves native fullscreen alone.
@Test func testLiftFullscreenOff() {
    let anchors = liftAnchors()
    anchors.choices.fullscreenFills = false
    var world = LiftWorld()
    let w = world.add(safari, Frame(x: 1000, y: 200, w: 800, h: 600))
    world.full(w, true)
    world.pass(anchors)
    #expect(world.info(w).isFullScreen == true)
    #expect(world.exits[w] == nil)
}

// Lua case 28: A fullscreen exit that never lands within 5 seconds is not filled later.
@Test func testLiftLateExitNotFilled() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let w = world.add(safari, Frame(x: 1000, y: 200, w: 800, h: 600))
    world.full(w, true)
    world.pass(anchors)
    world.clock += 10
    world.pass(anchors)
    #expect(world.frame(w) == Frame(x: 1000, y: 200, w: 800, h: 600))
}

// Lua case 128: A pinned window that goes native fullscreen leaves it and lands in its slot.
@Test func testLiftPinFullscreen() {
    let anchors = liftAnchors()
    anchors.choices.pinFullscreenFills = true
    var world = LiftWorld()
    let term = world.add(iterm, Frame(x: 100, y: 100, w: 900, h: 700))
    world.pass(anchors)
    #expect(world.frame(term) == rightFull)
    world.full(term, true)
    world.set(term, Frame(x: 0, y: 0, w: 5120, h: 1440))
    world.pass(anchors)
    #expect(world.info(term).isFullScreen == false)
    world.set(term, rightFull)
    world.pass(anchors)
    #expect(world.frame(term) == rightFull)
}

// Lua case 129: Unticking the pin setting leaves a pinned window in native fullscreen.
@Test func testLiftPinFullscreenOff() {
    let anchors = liftAnchors()
    anchors.choices.pinFullscreenFills = false
    var world = LiftWorld()
    let term = world.add(iterm, Frame(x: 100, y: 100, w: 900, h: 700))
    world.pass(anchors)
    world.full(term, true)
    world.pass(anchors)
    world.clock += 10
    world.pass(anchors)
    #expect(world.info(term).isFullScreen == true)
}

// Lua case 130: The pin and channel fullscreen settings work independently.
@Test func testLiftFullscreenSwitchesIndependent() {
    let anchors = liftAnchors()
    anchors.choices.pinFullscreenFills = true
    var world = LiftWorld()
    let term = world.add(iterm, Frame(x: 100, y: 100, w: 900, h: 700))
    let free = world.add(safari, Frame(x: 1000, y: 200, w: 800, h: 600))
    world.pass(anchors)
    anchors.choices.fullscreenFills = false
    world.full(term, true)
    world.full(free, true)
    world.pass(anchors)
    #expect(world.info(term).isFullScreen == false)
    #expect(world.info(free).isFullScreen == true)
    world.full(free, false)
    anchors.choices.fullscreenFills = true
    anchors.choices.pinFullscreenFills = false
    world.clock += 10
    world.pass(anchors)
    world.full(term, true)
    world.full(free, true)
    world.pass(anchors)
    #expect(world.info(term).isFullScreen == true)
    #expect(world.info(free).isFullScreen == false)
}

// Test: With slotStacks off, a pinned app's other window in native fullscreen follows the free
// window rule, so it is turned into a channel fill only when fullscreenFills is on.
@Test func testLiftSecondWindowFullscreen() {
    for fills in [true, false] {
        var choices = Choices(slots: [.leftTop: [slack], .rightTop: [iterm]])
        choices.slotStacks = false
        choices.fullscreenFills = fills
        let anchors = liftAnchors(choices)
        var world = LiftWorld()
        world.add(slack, Frame(x: 1000, y: 100, w: 900, h: 700))
        let huddle = world.add(slack, Frame(x: 1200, y: 200, w: 400, h: 300), main: false)
        world.pass(anchors)
        world.full(huddle, true)
        world.pass(anchors)
        #expect((world.exits[huddle] != nil) == fills)
    }
}

// Test: With slotStacks on, a pinned app's other window in native fullscreen follows the pin rule:
// it is asked to leave fullscreen and then returns to the slot.
@Test func testLiftSecondWindowFullscreenStacks() {
    var choices = Choices(slots: [.leftTop: [slack], .rightTop: [iterm]])
    choices.fullscreenFills = false
    choices.pinFullscreenFills = true
    let anchors = liftAnchors(choices)
    var world = LiftWorld()
    let main = world.add(slack, Frame(x: 1000, y: 100, w: 900, h: 700))
    let huddle = world.add(slack, Frame(x: 1200, y: 200, w: 400, h: 300), main: false)
    world.pass(anchors)
    let before = world.frame(main)
    world.full(huddle, true)
    world.pass(anchors)
    world.pass(anchors)
    #expect(world.exits[huddle] == nil)
    #expect(world.info(huddle).isFullScreen == true)
    #expect(world.frame(main) == before)
}

// A video player's fullscreen window stays fullscreen while the anchored browser window it came from
// leaves the scan, as Safari's does on the fullscreen Space, and the player is never adopted.
@Test func testLiftPlayerWindowWhileHolderHidden() {
    var choices = Choices(slots: [.leftTop: [safari]])
    choices.pinFullscreenFills = true
    let anchors = liftAnchors(choices)
    var world = LiftWorld()
    let browser = world.add(safari, Frame(x: 100, y: 100, w: 900, h: 700))
    world.pass(anchors)
    let player = world.add(safari, Frame(x: 0, y: 30, w: 1894, h: 1410), main: false)
    world.full(player, true)
    world.remove(browser)
    world.pass(anchors)
    world.pass(anchors)
    #expect(world.exits[player] == nil)
    #expect(world.info(player).isFullScreen == true)
    #expect(anchors.holders[safari] == nil)
}

// A window that is already fullscreen when the pin first sees it is neither adopted nor sent back.
@Test func testLiftPlayerWindowBornFullscreen() {
    var choices = Choices(slots: [.leftTop: [safari]])
    choices.pinFullscreenFills = true
    let anchors = liftAnchors(choices)
    var world = LiftWorld()
    let player = world.add(safari, Frame(x: 0, y: 0, w: 5120, h: 1440))
    world.full(player, true)
    world.pass(anchors)
    #expect(world.exits[player] == nil)
    #expect(anchors.holders[safari] == nil)
}

// Once the player closes and the browser window comes back, the browser takes the slot again.
@Test func testLiftHolderReturnsAfterPlayer() {
    var choices = Choices(slots: [.leftTop: [safari]])
    choices.pinFullscreenFills = true
    let anchors = liftAnchors(choices)
    var world = LiftWorld()
    let player = world.add(safari, Frame(x: 0, y: 0, w: 5120, h: 1440))
    world.full(player, true)
    world.pass(anchors)
    world.remove(player)
    let browser = world.add(safari, Frame(x: 100, y: 100, w: 900, h: 700))
    world.pass(anchors)
    world.pass(anchors)
    #expect(anchors.holders[safari] == browser)
    #expect(world.frame(browser).x == 0)
}

// Lua case 132: A pinned window still animating out of fullscreen is told to leave once.
@Test func testLiftExitAskedOnce() {
    let anchors = liftAnchors()
    anchors.choices.pinFullscreenFills = true
    var world = LiftWorld()
    let term = world.add(iterm, Frame(x: 100, y: 100, w: 900, h: 700))
    world.pass(anchors)
    world.stuck.insert(term)
    world.full(term, true)
    world.pass(anchors)
    world.pass(anchors)
    #expect(world.exits[term] == 1)
    world.clock += 10
    world.pass(anchors)
    #expect(world.exits[term] == 2)
}

// Lua case 133: A pinned window that lands in its slot and goes fullscreen again is redirected again.
@Test func testLiftFullscreenAgain() {
    let anchors = liftAnchors()
    anchors.choices.pinFullscreenFills = true
    var world = LiftWorld()
    let term = world.add(iterm, Frame(x: 100, y: 100, w: 900, h: 700))
    world.pass(anchors)
    world.full(term, true)
    world.pass(anchors)
    world.pass(anchors)
    #expect(world.info(term).isFullScreen == false)
    world.full(term, true)
    world.pass(anchors)
    #expect(world.info(term).isFullScreen == false)
    #expect(world.exits[term] == 2)
}

// Lua case 134: The pin fullscreen setting survives a save and reload.
@Test func testLiftFullscreenChoiceSaved() throws {
    var choices = Choices()
    choices.pinFullscreenFills = true
    let back = Choices.decode(try Choices.encode(choices)).choices
    #expect(back.pinFullscreenFills == true)
    #expect(back.fullscreenFills == true)
    #expect(Choices.decode(Data("{}".utf8)).choices.pinFullscreenFills == false)
}

// Lua case 165: A left pin that will not shrink to the strip keeps its own width at the edge and
// is not moved again.
@Test func testLiftFloorLeft() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let w = world.add(slack, Frame(x: 300, y: 100, w: 900, h: 700))
    world.minSize[w] = (668, 0)
    world.pass(anchors)
    #expect(world.frame(w) == Frame(x: 0, y: 25, w: 668, h: 1415))
    for _ in 1...8 {
        world.clock += 5
        world.pass(anchors)
    }
    #expect(world.moves[w] == 1)
    #expect(anchors.floors[w] == Floor(w: 668, h: 0))
}

// Lua case 166: A right pin that will not shrink keeps its right edge on the screen edge.
@Test func testLiftFloorRight() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let w = world.add(iterm, Frame(x: 3000, y: 100, w: 900, h: 700))
    world.minSize[w] = (2500, 0)
    world.pass(anchors)
    #expect(world.frame(w) == Frame(x: 2620, y: 25, w: 2500, h: 1415))
    world.clock += 5
    world.pass(anchors)
    #expect(world.moves[w] == 2)
}

// Lua case 167: A bottom row that will not shrink in height keeps its bottom edge.
@Test func testLiftFloorBottom() {
    let finder = "com.apple.finder"
    let anchors = liftAnchors(Choices(slots: [.leftTop: [slack], .leftBottom: [finder]]))
    var world = LiftWorld()
    world.add(slack, leftFull)
    let w = world.add(finder, Frame(x: 1000, y: 100, w: 600, h: 400))
    world.minSize[w] = (0, 800)
    world.pass(anchors)
    let f = world.frame(w)
    #expect(f.x == 0 && f.w == 512 && f.h == 800 && f.y + f.h == 1440)
    let moves = world.moves[w]
    world.clock += 5
    world.pass(anchors)
    #expect(world.moves[w] == moves)
}

// Lua case 168: A learned minimum holds the strip open through width changes, and Re-moor now
// tries the chosen width again.
@Test func testLiftFloorHoldsStrip() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let w = world.add(slack, Frame(x: 300, y: 100, w: 900, h: 700))
    world.minSize[w] = (668, 0)
    world.pass(anchors)
    let moves = world.moves[w]
    anchors.setWidths(Widths(left: 11, right: 45))
    world.pass(anchors)
    #expect(world.frame(w) == Frame(x: 0, y: 25, w: 668, h: 1415))
    #expect(world.moves[w] == moves)
    anchors.setWidths(Widths(left: 20, right: 45))
    world.pass(anchors)
    #expect(world.frame(w) == Frame(x: 0, y: 25, w: 1024, h: 1415))
    world.minSize[w] = (400, 0)
    anchors.setWidths(Widths(left: 10, right: 45))
    world.pass(anchors)
    #expect(world.frame(w) == Frame(x: 0, y: 25, w: 668, h: 1415))
    anchors.remoorNow()
    world.pass(anchors)
    #expect(world.frame(w) == leftFull)
}

// Lua case 169, changed in Swift: what was learned stays with the app when its window closes, and
// goes on Re-moor now.
@Test func testLiftFloorForgotten() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let w = world.add(slack, Frame(x: 300, y: 100, w: 900, h: 700))
    world.minSize[w] = (668, 0)
    world.pass(anchors)
    let kept = world.windows
    world.remove(w)
    world.pass(anchors)
    world.windows = kept
    world.minSize[w] = nil
    world.pass(anchors)
    #expect(world.frame(w) == Frame(x: 0, y: 25, w: 668, h: 1415))
    anchors.remoorNow()
    world.pass(anchors)
    #expect(world.frame(w) == leftFull)
    world.minSize[w] = (668, 0)
    world.set(w, Frame(x: 300, y: 100, w: 900, h: 700))
    world.pass(anchors)
    world.minSize[w] = nil
    anchors.remoorNow()
    world.pass(anchors)
    #expect(world.frame(w) == leftFull)
}

// Lua case 170: A pin that will not shrink widens its strip, the channel starts after it, free
// windows stay out from under it, and nothing moves on later passes.
@Test func testLiftFloorWidensStrip() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let s = world.add(slack, Frame(x: 300, y: 100, w: 900, h: 700))
    world.minSize[s] = (668, 0)
    let f = world.add(safari, Frame(x: 520, y: 100, w: 800, h: 600))
    world.pass(anchors)
    world.pass(anchors)
    #expect(abs(anchors.channel(wide).x - 668) <= 1)
    #expect(world.frame(f).x >= 668)
    let (sm, fm) = (world.moves[s], world.moves[f])
    for _ in 1...5 {
        world.clock += 5
        world.pass(anchors)
    }
    #expect(world.moves[s] == sm && world.moves[f] == fm)
    #expect(abs(anchors.slotFrame(wide, .leftTop).w - 668) <= 1)
    #expect(anchors.minBy[.left] == slack)
}

// Lua case 173: A pin moved by hand is released once, left where it was put, and re-moored by
// Restore and by Re-moor now.
@Test func testLiftReleaseByHand() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let s = world.add(slack, leftFull)
    world.pass(anchors)
    let moved = Frame(x: 900, y: 200, w: 700, h: 600)
    let byHand = { (world: inout LiftWorld) in
        world.clock += 3
        world.pass(anchors)
        world.drag(anchors, s, moved)
        world.pass(anchors)
    }
    byHand(&world)
    #expect(world.frame(s) == moved)
    #expect(world.released == [s])
    #expect(anchors.isReleased(s))
    world.clock += 10
    world.pass(anchors)
    #expect(world.frame(s) == moved)
    #expect(world.released == [s])
    anchors.remoor(s)
    world.pass(anchors)
    #expect(world.frame(s) == leftFull)
    byHand(&world)
    #expect(world.frame(s) == moved)
    anchors.remoorNow()
    world.pass(anchors)
    #expect(world.frame(s) == leftFull)
}

// Test: A pin that shifts a few points on its own long after its grace, with no pointer drag, is
// not released and is put back in its slot, so it still grows when its slot does.
@Test func testLiftSelfShiftNoRelease() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let s = world.add(slack, leftFull)
    world.pass(anchors)
    world.clock += 120
    world.pass(anchors)
    world.set(s, Frame(x: leftFull.x, y: leftFull.y + 3, w: leftFull.w, h: leftFull.h - 3))
    world.pass(anchors)
    #expect(world.released.isEmpty)
    #expect(!anchors.isReleased(s))
    #expect(world.frame(s) == leftFull)
}

// settledPin returns anchors and a world holding slack's pin on leftFull, past its grace.
private func settledPin() -> (Anchors, LiftWorld, WindowID) {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let s = world.add(slack, leftFull)
    world.pass(anchors)
    world.clock += 3
    world.pass(anchors)
    return (anchors, world, s)
}

// Test: A pin a keyboard shortcut moves, with Control and Option held and no mouse button, is
// released and left where the shortcut put it.
@Test func testLiftShortcutMoveReleases() {
    let (anchors, start, s) = settledPin()
    var world = start
    let moved = Frame(x: 1000, y: 200, w: 700, h: 600)
    anchors.modifiersChanged([.control, .option])
    world.set(s, moved)
    world.pass(anchors)
    #expect(world.released == [s])
    #expect(world.frame(s) == moved)
}

// Test: A shortcut whose keys are up again before the pass still counts, since a key went down
// since the last pass.
@Test func testLiftShortcutReleasedKeysStillCount() {
    let (anchors, start, s) = settledPin()
    var world = start
    anchors.modifiersChanged([.function])
    anchors.modifiersChanged([])
    world.set(s, Frame(x: 1000, y: 200, w: 700, h: 600))
    world.pass(anchors)
    #expect(world.released == [s])
}

// Test: Once a pass has acted after a shortcut's keys went up, a later shift on the pin's own is
// drift again and the pin is put back.
@Test func testLiftShortcutSpentAfterAPass() {
    let (anchors, start, s) = settledPin()
    var world = start
    anchors.modifiersChanged([.control])
    anchors.modifiersChanged([])
    world.pass(anchors)
    world.clock += 3
    world.set(s, Frame(x: leftFull.x, y: leftFull.y + 3, w: leftFull.w, h: leftFull.h - 3))
    world.pass(anchors)
    #expect(world.released.isEmpty)
    #expect(world.frame(s) == leftFull)
}

// Test: A pin that shifts on its own while only Command is held, as Command-Tab brings its app
// forward, is not released and is put back.
@Test func testLiftCommandShiftNoRelease() {
    let (anchors, start, s) = settledPin()
    var world = start
    anchors.modifiersChanged([.command])
    world.set(s, Frame(x: leftFull.x, y: leftFull.y + 3, w: leftFull.w, h: leftFull.h - 3))
    world.pass(anchors)
    #expect(world.released.isEmpty)
    #expect(world.frame(s) == leftFull)
}

// Test: A pin that lands on a native tiling layout with no key and no drag the engine saw is
// released and left there.
@Test(arguments: [Frame(x: 0, y: 25, w: 2560, h: 1415), Frame(x: 8, y: 33, w: 2544, h: 692)])
func testLiftNativeTileReleases(tile: Frame) {
    let (anchors, start, s) = settledPin()
    var world = start
    world.set(s, tile)
    world.pass(anchors)
    #expect(world.released == [s])
    #expect(world.frame(s) == tile)
}

// Test: tilingCell finds the whole area, halves and quarters within the slack, nil off them, and a
// shift inside the cell a pin already sat on is no tiling move.
@Test func testLiftTilingCell() {
    let a = [wide]
    #expect(Anchors.tilingCell(wide, a) == wide)
    #expect(Anchors.tilingCell(Frame(x: 2560, y: 25, w: 2560, h: 1415), a) == Frame(x: 2560, y: 25, w: 2560, h: 1415))
    #expect(Anchors.tilingCell(Frame(x: 8, y: 33, w: 2544, h: 692), a) == Frame(x: 0, y: 25, w: 2560, h: 707.5))
    #expect(Anchors.tilingCell(Frame(x: 0, y: 740, w: 2560, h: 700), a) == Frame(x: 0, y: 732.5, w: 2560, h: 707.5))
    #expect(Anchors.tilingCell(leftFull, a) == nil)
    #expect(Anchors.tilingCell(Frame(x: 40, y: 25, w: 2520, h: 1415), a) == nil)
    let anchors = liftAnchors()
    anchors.tilingAreas = a
    #expect(!anchors.tiledByHand(Frame(x: 0, y: 28, w: 2560, h: 1412), from: Frame(x: 0, y: 25, w: 2560, h: 1415)))
    #expect(anchors.tiledByHand(Frame(x: 0, y: 25, w: 2560, h: 1415), from: leftFull))
}

// Swift only: a pin read back partway through its own lift animation is not released when the
// animation ends where moorings put it, and a hand move from the lifted frame still releases it.
@Test func testLiftAnimationNoRelease() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let term = world.add(iterm, Frame(x: 3000, y: 100, w: 900, h: 700))
    world.pass(anchors)
    #expect(world.frame(term) == rightFull)
    world.clock += 3
    anchors.toggleLift(world.info(term))
    world.midway[term] = Frame(x: 2000, y: 25, w: 3120, h: 1415)
    world.pass(anchors)
    let lifted = Frame(x: 512, y: 25, w: 4608, h: 1415)
    #expect(world.frame(term) == lifted)
    for _ in 1...3 {
        world.clock += 3
        world.pass(anchors)
    }
    #expect(world.released.isEmpty)
    #expect(anchors.isLifted(term))
    #expect(world.frame(term) == lifted)
    #expect(anchors.readBack(term) == lifted)
    let moved = Frame(x: 1200, y: 200, w: 1800, h: 900)
    world.drag(anchors, term, moved)
    world.pass(anchors)
    #expect(world.released == [term])
    #expect(world.frame(term) == moved)
}

// Lua case 174: Width changes re-place a pin and never release it, and a pin settling on its own
// within the grace is put back.
@Test func testLiftNoReleaseOnWidths() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let s = world.add(slack, leftFull)
    world.pass(anchors)
    world.clock += 3
    anchors.setWidths(Widths(left: 15, right: 40))
    world.pass(anchors)
    #expect(world.frame(s) == Frame(x: 0, y: 25, w: 768, h: 1415))
    world.clock += 1
    var f = world.frame(s)
    f.w = 900
    world.set(s, f)
    world.pass(anchors)
    #expect(world.frame(s) == Frame(x: 0, y: 25, w: 768, h: 1415))
    #expect(world.released.isEmpty)
}

// Lua case 175: Lifting a pin puts it over its strip and the channel at full height, stopping at
// the other strip, and lowers it again. Re-moor also lowers it.
@Test func testLiftLiftsAndLowers() {
    let anchors = liftAnchors(Choices(slots: [.leftTop: [notes], .leftBottom: [slack], .rightTop: [iterm]]))
    var world = LiftWorld()
    let n = world.add(notes, Frame(x: 600, y: 100, w: 500, h: 500))
    let s = world.add(slack, Frame(x: 700, y: 200, w: 500, h: 500))
    let term = world.add(iterm, Frame(x: 3000, y: 100, w: 900, h: 700))
    world.pass(anchors)
    let leftTop = anchors.slotFrame(wide, .leftTop)
    let leftBottom = anchors.slotFrame(wide, .leftBottom)
    #expect(world.frame(s) == leftBottom)
    #expect(anchors.toggleLift(world.info(s)))
    world.pass(anchors)
    #expect(world.frame(s) == Frame(x: 0, y: 25, w: 2816, h: 1415))
    world.clock += 5
    world.pass(anchors)
    #expect(world.frame(s) == Frame(x: 0, y: 25, w: 2816, h: 1415))
    #expect(world.frame(n) == leftTop)
    anchors.toggleLift(world.info(s))
    world.pass(anchors)
    #expect(world.frame(s) == leftBottom)
    anchors.toggleLift(world.info(term))
    world.pass(anchors)
    #expect(world.frame(term) == Frame(x: 512, y: 25, w: 4608, h: 1415))
    anchors.remoor(term)
    world.pass(anchors)
    #expect(world.frame(term) == rightFull)
    let free = world.add(safari, Frame(x: 900, y: 100, w: 500, h: 500))
    #expect(anchors.toggleLift(world.info(free)) == false)
}

// Lua case 177: A click on a pin's green button lifts it, a second click lowers it, clicks
// elsewhere pass, and nothing is handled while paused.
@Test func testLiftGreenButton() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let s = world.add(slack, leftFull)
    world.pass(anchors)
    #expect(world.click(anchors, 60, 40) == .lift(s))
    anchors.toggleLift(id: s)
    world.pass(anchors)
    #expect(world.frame(s) == Frame(x: 0, y: 25, w: 2816, h: 1415))
    #expect(world.click(anchors, 300, 300) == nil)
    #expect(world.click(anchors, 60, 40) == .lower(s))
    anchors.toggleLift(id: s)
    world.pass(anchors)
    #expect(world.frame(s) == leftFull)
    anchors.choices.paused = true
    #expect(world.click(anchors, 60, 40) == nil)
}

// Lua case 178: Pins moved while paused or by a display change are re-moored, not released, and a
// closed pin leaves no release, lift or green button behind.
@Test func testLiftNoReleaseWhenPausedOrScreens() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let s = world.add(slack, leftFull)
    world.pass(anchors)
    world.clock += 3
    world.pass(anchors)
    anchors.choices.paused = true
    world.pass(anchors)
    world.set(s, Frame(x: 900, y: 200, w: 700, h: 600))
    world.clock += 3
    anchors.choices.paused = false
    world.pass(anchors)
    #expect(world.frame(s) == leftFull)
    world.clock += 3
    world.pass(anchors)
    world.set(s, Frame(x: 900, y: 200, w: 700, h: 600))
    anchors.screensChanged()
    world.pass(anchors)
    #expect(world.frame(s) == leftFull)
    #expect(world.released.isEmpty)
    anchors.toggleLift(id: s)
    let kept = world.windows
    world.remove(s)
    world.pass(anchors)
    #expect(world.click(anchors, 60, 40) == nil)
    world.windows = kept
    world.set(s, leftFull)
    world.pass(anchors)
    #expect(world.frame(s) == leftFull)
    #expect(!anchors.isLifted(s))
}

// Lua case 181: A pin released by a hand drag keeps its green button, and a click there re-moors
// it.
@Test func testLiftReleasedGreenButton() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let s = world.add(slack, leftFull)
    world.pass(anchors)
    world.clock += 3
    world.pass(anchors)
    #expect(world.click(anchors, 60, 40) == .lift(s))
    anchors.toggleLift(id: s)
    world.pass(anchors)
    world.clock += 3
    world.pass(anchors)
    world.drag(anchors, s, Frame(x: 0, y: 25, w: 5120, h: 1415))
    world.pass(anchors)
    #expect(anchors.isReleased(s))
    #expect(world.click(anchors, 60, 40) == .remoor(s))
    anchors.remoor(s)
    world.pass(anchors)
    #expect(world.frame(s) == leftFull)
}

// Lua case 195: A free window's green button fills the channel, a second click puts it back, and an
// Option-click or the fill turned off passes the click on.
@Test func testLiftFreeGreenButton() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    world.add(slack, leftFull)
    world.add(iterm, rightFull)
    let start = Frame(x: 1000, y: 200, w: 800, h: 600)
    let f = world.add(safari, start)
    world.pass(anchors)
    #expect(world.click(anchors, 1060, 215, option: true) == nil)
    #expect(world.click(anchors, 1060, 215) == .fill(f))
    anchors.save(world.info(f))
    world.set(f, anchors.channel(wide))
    anchors.markFilled(f, world.frame(f), from: start)
    world.pass(anchors)
    #expect(world.click(anchors, 570, 40) == .restore(f))
    world.set(f, anchors.unfill(f)!)
    #expect(world.frame(f) == start)
    #expect(!anchors.canUndo)
    world.pass(anchors)
    anchors.choices.fullscreenFills = false
    #expect(world.click(anchors, 1060, 215) == nil)
}

// Swift only: a window in front of a green button keeps the click.
@Test func testLiftCovered() {
    let p = Point(x: 60, y: 40)
    let cover: (id: WindowID, frame: Frame) = (1, Frame(x: 0, y: 0, w: 100, h: 100))
    let away: (id: WindowID, frame: Frame) = (1, Frame(x: 500, y: 500, w: 10, h: 10))
    let pin: (id: WindowID, frame: Frame) = (2, leftFull)
    #expect(Anchors.covered(2, p, front: [cover, pin]))
    #expect(!Anchors.covered(2, p, front: [pin, cover]))
    #expect(!Anchors.covered(2, p, front: [away, pin]))
}

// Swift only: a green fill-back after Tile puts the window back in its tile, not where it was before
// the tile, and Undo still returns it to where it was before the tile.
@Test func testLiftFillBackAfterTile() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    world.add(slack, leftFull)
    world.add(iterm, rightFull)
    let start = Frame(x: 1000, y: 200, w: 800, h: 600)
    let f = world.add(safari, start)
    world.pass(anchors)
    anchors.save(world.info(f))
    let tiled = Frame(x: 512, y: 25, w: 1152, h: 1415)
    world.set(f, tiled)
    world.pass(anchors)
    #expect(world.click(anchors, 564, 31) == .fill(f))
    anchors.save(world.info(f))
    world.set(f, anchors.channel(wide))
    anchors.markFilled(f, world.frame(f), from: tiled)
    world.pass(anchors)
    #expect(world.click(anchors, 564, 31) == .restore(f))
    world.set(f, anchors.unfill(f)!)
    #expect(world.frame(f) == tiled)
    #expect(anchors.unfill(f) == nil)
    #expect(anchors.undo() == [f: start])
}

// Swift only: a pin that will not shrink and could not be read back after its first move is placed
// again on the next pass and learns its floor, rather than being released as moved by hand.
@Test func testLiftUnreadNoRelease() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let w = world.add(slack, Frame(x: 300, y: 100, w: 900, h: 700))
    world.minSize[w] = (723, 0)
    world.unreadable = [w]
    world.pass(anchors)
    #expect(world.frame(w) == Frame(x: 0, y: 25, w: 723, h: 1415))
    world.unreadable = []
    for _ in 1...3 {
        world.clock += 3
        world.pass(anchors)
    }
    #expect(world.released.isEmpty)
    #expect(!anchors.isReleased(w))
    #expect(anchors.floors[w] == Floor(w: 723, h: 0))
}

// Swift only: a player read back while it still resizes itself to its video learns no floor wider
// than the channel, so it ends inside the channel with its controls on screen, and a hand shrink
// holds.
@Test func testLiftFalseFloor() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    world.add(slack, leftFull)
    world.add(iterm, rightFull)
    let v = world.add(vlc, Frame(x: 1382, y: 156, w: 3705, h: 1390))
    world.aspect[v] = 16.0 / 9
    world.late[v] = Frame(x: 1382, y: 156, w: 3621, h: 1377)
    let ch = anchors.channel(wide)
    for _ in 1...3 {
        world.pass(anchors)
        world.clock += 5
    }
    #expect(Geometry.clamp(world.frame(v), ch) == world.frame(v))
    let shrunk = Frame(x: 1000, y: 200, w: 1600, h: 900)
    world.set(v, shrunk)
    for _ in 1...3 {
        world.pass(anchors)
        world.clock += 5
    }
    #expect(world.frame(v) == shrunk)
}

// Swift only: a drag near the edge two windows share finds it, front pair first, and only where
// they overlap along it.
@Test func testSharedEdgeFind() {
    let left = F(0, 0, 500, 800), right = F(502, 0, 500, 800), below = F(0, 803, 500, 200)
    let frames = [left, right, below]
    #expect(SharedEdges.find(at: Point(x: 501, y: 400), frames: frames) == SharedEdge(a: 0, b: 1, vertical: true))
    #expect(SharedEdges.find(at: Point(x: 495, y: 400), frames: frames) == SharedEdge(a: 0, b: 1, vertical: true))
    #expect(SharedEdges.find(at: Point(x: 520, y: 400), frames: frames) == nil)
    #expect(SharedEdges.find(at: Point(x: 250, y: 801), frames: frames) == SharedEdge(a: 0, b: 2, vertical: false))
    #expect(SharedEdges.find(at: Point(x: 750, y: 801), frames: frames) == nil)
    #expect(SharedEdges.find(at: Point(x: 501, y: 400), frames: [left, F(510, 0, 500, 800)]) == nil)
    #expect(
        SharedEdges.find(at: Point(x: 501, y: 400), frames: [right, left]) == SharedEdge(a: 1, b: 0, vertical: true))
}

// Swift only: moving a shared edge resizes both windows, keeps the space between them and both far
// edges, and stops at the minimum size.
@Test func testSharedEdgeResize() {
    let (a, b) = SharedEdges.resize(F(0, 0, 500, 800), F(504, 0, 500, 800), vertical: true, delta: 100)
    #expect(a == F(0, 0, 600, 800) && b == F(604, 0, 400, 800))
    let (c, d) = SharedEdges.resize(F(0, 0, 500, 800), F(504, 0, 500, 800), vertical: true, delta: -1000)
    #expect(c.w == SharedEdges.minimum && d.x + d.w == 1004)
    let (e, f) = SharedEdges.resize(F(0, 0, 500, 400), F(0, 400, 500, 400), vertical: false, delta: 1000)
    #expect(e.h == 800 - SharedEdges.minimum && f == F(0, 800 - SharedEdges.minimum, 500, SharedEdges.minimum))
}

// Swift only: the edge resize keys decode leniently and must be held exactly.
@Test func testEdgeResizeKeys() throws {
    let c = try JSONDecoder().decode(OverlayChoices.self, from: Data(#"{"edgeResize":["ctrl","alt","bogus"]}"#.utf8))
    #expect(c.edgeResize == [.ctrl, .alt])
    #expect(try JSONDecoder().decode(OverlayChoices.self, from: Data("{}".utf8)).edgeResize == [])
    #expect(Hover.holds([.control, .option], [.ctrl, .alt]))
    #expect(!Hover.holds([.control, .option, .shift], [.ctrl, .alt]))
    #expect(!Hover.holds([], []))
    #expect(!Hover.holds(.shift, [.shift]))
}

// Swift only: a pin that refuses its strip's width while alone learns no height, so when a second
// app takes the side's other row, it moves into its own row and never covers that app.
@Test func testLiftFloorWidthOnly() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let s = world.add(slack, Frame(x: 900, y: 100, w: 800, h: 600))
    world.minSize[s] = (668, 300)
    world.add(iterm, Frame(x: 3000, y: 100, w: 800, h: 600))
    let f = world.add("com.apple.finder", Frame(x: 1000, y: 300, w: 900, h: 400))
    for _ in 0..<3 {
        world.pass(anchors)
        world.clock += 0.25
    }
    #expect(world.frame(s) == Frame(x: 0, y: 25, w: 668, h: 1415))
    world.clock += 5
    anchors.assign(.leftBottom, "com.apple.finder")
    for _ in 0..<4 {
        world.pass(anchors)
        world.clock += 0.25
    }
    #expect(world.frame(s).y + world.frame(s).h <= world.frame(f).y)
    #expect(world.frame(f).x == 0 && world.frame(f).w == 668)
    #expect(anchors.floors[s] == Floor(w: 668, h: 0))
}

// Swift only: a pin that refuses a height keeps it learned.
@Test func testLiftFloorHeight() {
    let anchors = liftAnchors(Choices(slots: [.leftTop: [slack], .leftBottom: [notes]]))
    var world = LiftWorld()
    let s = world.add(slack, Frame(x: 900, y: 100, w: 400, h: 600))
    world.minSize[s] = (300, 900)
    world.add(notes, Frame(x: 1000, y: 300, w: 400, h: 400))
    for _ in 0..<3 {
        world.pass(anchors)
        world.clock += 0.25
    }
    #expect(anchors.floors[s] == Floor(w: 0, h: 900))
}

// Test: A holder dragged over the other strip is released and comes back to its own edge, keeping
// its size and height, and stays there.
@Test func testLiftHolderFenced() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let s = world.add(slack, leftFull)
    let term = world.add(iterm, rightFull)
    world.pass(anchors)
    world.clock += 3
    world.pass(anchors)
    world.drag(anchors, s, Frame(x: 2000, y: 200, w: 1200, h: 600))
    world.drag(anchors, term, Frame(x: 200, y: 100, w: 1500, h: 800))
    world.pass(anchors)
    #expect(world.released == [s, term])
    #expect(world.frame(s) == Frame(x: 1616, y: 200, w: 1200, h: 600))
    #expect(world.frame(term) == Frame(x: 512, y: 100, w: 1500, h: 800))
    let moves = world.moves
    world.clock += 10
    world.pass(anchors)
    #expect(world.moves == moves)
    #expect(anchors.isReleased(s) && anchors.isReleased(term))
    #expect(world.click(anchors, 1616 + 60, 215) == .remoor(s))
}

// Test: A holder resized or moved by hand inside its own strip and the channel is released and left
// where the hand put it, even partly off the bottom of the screen.
@Test func testLiftHolderInsideNotFenced() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let s = world.add(slack, leftFull)
    world.pass(anchors)
    world.clock += 3
    world.pass(anchors)
    let resized = Frame(x: 0, y: 25, w: 400, h: 1000)
    world.drag(anchors, s, resized)
    world.pass(anchors)
    #expect(world.released == [s])
    #expect(world.frame(s) == resized)
    let low = Frame(x: 1500, y: 1200, w: 1316, h: 600)
    world.set(s, low)
    world.clock += 3
    world.pass(anchors)
    #expect(world.frame(s) == low)
}

// Test: A holder dragged to another display, and a stacked window of the app that is not the
// holder, are left where the hand put them.
@Test func testLiftFenceHolderOnlyOnHost() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let s = world.add(slack, leftFull)
    let second = world.add(slack, Frame(x: 600, y: 100, w: 700, h: 500), main: false)
    world.pass(anchors)
    #expect(world.frame(second) == leftFull)
    world.clock += 3
    world.pass(anchors)
    let away = Frame(x: 6000, y: 100, w: 1200, h: 600)
    world.drag(anchors, s, away)
    world.windows[world.windows.firstIndex { $0.id == s }!].onHost = false
    let over = Frame(x: 2000, y: 200, w: 1200, h: 600)
    world.drag(anchors, second, over)
    world.pass(anchors)
    #expect(world.released == [s, second])
    #expect(world.frame(s) == away)
    #expect(world.frame(second) == over)
}

// Test: A holder that will not shrink to the bound keeps its floor with its edge at the other
// strip, and the pass after finds nothing to move.
@Test func testLiftFenceFloorSettles() {
    let anchors = liftAnchors()
    var world = LiftWorld()
    let s = world.add(slack, leftFull)
    world.pass(anchors)
    world.clock += 3
    world.pass(anchors)
    world.minSize[s] = (w: 3000, h: 100)
    world.drag(anchors, s, Frame(x: 1000, y: 200, w: 3000, h: 600))
    world.pass(anchors)
    #expect(world.frame(s) == Frame(x: -184, y: 200, w: 3000, h: 600))
    let moves = world.moves[s]
    for _ in 1...3 {
        world.clock += 1
        world.pass(anchors)
    }
    #expect(world.moves[s] == moves)
    #expect(world.frame(s) == Frame(x: -184, y: 200, w: 3000, h: 600))
}

// Swift only: a divider takes every window along the grabbed line, a grid's four panes or a row of
// stacked columns, moves them as one, stops at the smallest window's minimum, and leaves a window
// on the same line past a gap alone.
@Test func testSharedEdgeDivider() {
    let grid = [F(0, 0, 500, 400), F(504, 0, 500, 400), F(0, 404, 500, 396), F(504, 404, 500, 396)]
    let d = SharedEdges.divider(at: Point(x: 502, y: 200), frames: grid)
    #expect(d == Divider(before: [0, 2], after: [1, 3], vertical: true))
    let moved = SharedEdges.resize(grid, d!, delta: 100)
    #expect(moved == [F(0, 0, 600, 400), F(604, 0, 400, 400), F(0, 404, 600, 396), F(604, 404, 400, 396)])
    let far = SharedEdges.resize(grid, d!, delta: -1000)
    #expect(far[0].w == SharedEdges.minimum && far[2].w == SharedEdges.minimum && far[1].x + far[1].w == 1004)
    let rows = SharedEdges.divider(at: Point(x: 250, y: 402), frames: grid)
    #expect(rows == Divider(before: [0, 1], after: [2, 3], vertical: false))
    let apart = [F(0, 0, 500, 300), F(504, 0, 500, 300), F(0, 500, 500, 300), F(504, 500, 500, 300)]
    let pair = SharedEdges.divider(at: Point(x: 502, y: 100), frames: apart)
    #expect(pair == Divider(before: [0], after: [1], vertical: true))
    let uneven = [F(0, 0, 500, 800), F(504, 0, 300, 400), F(504, 404, 200, 396)]
    let u = SharedEdges.divider(at: Point(x: 502, y: 600), frames: uneven)!
    #expect(u.before == [0] && u.after == [1, 2])
    #expect(SharedEdges.resize(uneven, u, delta: 100)[2].w == SharedEdges.minimum)
    #expect(SharedEdges.divider(at: Point(x: 2000, y: 100), frames: grid) == nil)
}

// Swift only: a press on a pinned window's green button that something in front covers is passed on
// and described, and a press away from every green button and top bar is not.
@Test func testLiftZoomMissDescribesACoveredPress() {
    let (anchors, world, ids) = tiled([.rightTop: ["a"], .rightBottom: ["b"]])
    let a = ids["a"]!
    let f = world.frame(a)
    anchors.zoom[a]?.rect = Frame(x: f.x + 60, y: f.y + 10, w: 16, h: 16)
    let p = Point(x: f.x + 68, y: f.y + 18)
    let cover = (id: WindowID(9_999), frame: Frame(x: f.x, y: f.y, w: 200, h: 200))
    // Test 0: A window in front holds the press, so it is passed on and the reason named.
    #expect(anchors.zoomClick(p, option: false, front: [cover, (a, f)]) == nil)
    let miss = anchors.zoomMiss(p, option: false, front: [cover, (a, f)])
    #expect(miss?.contains("window \(a) free=false onButton=true covered=true") == true)
    // Test 1: Uncovered, the press lifts and nothing is a miss for zoomClick to explain.
    #expect(anchors.zoomClick(p, option: false, front: [(a, f)]) == .lift(a))
    // Test 2: A press in the middle of the window is no green press.
    #expect(anchors.zoomMiss(Point(x: f.x + 400, y: f.y + 400), option: false, front: [(a, f)]) == nil)
}
