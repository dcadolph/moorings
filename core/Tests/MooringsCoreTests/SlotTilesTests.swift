import Foundation
import Testing

@testable import MooringsCore

// deskWidths is the owner's strip widths on the test ultrawide: a 1382 point left strip and a 1792 point
// right strip.
let deskWidths = Widths(left: 27, right: 35)

// tiled returns Anchors at the deskWidths widths with slots, and a world with one main window per app in
// slots, after one pass.
func tiled(_ slots: [SlotKey: [String]], widths: Widths = deskWidths) -> (Anchors, TestWorld, [String: WindowID]) {
    let anchors = Anchors(choices: Choices(slots: slots, widths: widths))
    var world = TestWorld()
    var ids: [String: WindowID] = [:]
    for bundle in slots.values.flatMap({ $0 }) {
        ids[bundle] = world.add(bundle, Frame(x: 2000, y: 200, w: 800, h: 600))
    }
    world.pass(anchors)
    return (anchors, world, ids)
}

// Swift only: three apps in the left top slot sit side by side across it in the order chosen, and
// a lone app below takes the whole bottom row.
@Test func testSlotTilesThreeAcross() {
    let (_, world, ids) = tiled([.leftTop: ["a", "b", "c"], .leftBottom: ["d"]])
    #expect(world.frame(ids["a"]!) == Frame(x: 0, y: 25, w: 461, h: 707))
    #expect(world.frame(ids["b"]!) == Frame(x: 461, y: 25, w: 460, h: 707))
    #expect(world.frame(ids["c"]!) == Frame(x: 921, y: 25, w: 461, h: 707))
    #expect(world.frame(ids["d"]!) == Frame(x: 0, y: 732, w: 1382, h: 708))
}

// Swift only: two apps in the right top slot split it in half.
@Test func testSlotTilesTwoAcross() {
    let (_, world, ids) = tiled([.rightTop: ["a", "b"], .rightBottom: ["c"]])
    #expect(world.frame(ids["a"]!) == Frame(x: 3328, y: 25, w: 896, h: 707))
    #expect(world.frame(ids["b"]!) == Frame(x: 4224, y: 25, w: 896, h: 707))
}

// Swift only: a slot with its side to itself is taller than wide, so its apps stack top to bottom.
@Test func testSlotTilesFullHeightStacks() {
    let (_, world, ids) = tiled([.leftTop: ["a", "b", "c"]])
    #expect(world.frame(ids["a"]!) == Frame(x: 0, y: 25, w: 1382, h: 472))
    #expect(world.frame(ids["b"]!) == Frame(x: 0, y: 497, w: 1382, h: 471))
    #expect(world.frame(ids["c"]!) == Frame(x: 0, y: 968, w: 1382, h: 472))
}

// Swift only: in a slot too small to give each app minTile points, the apps that fit tile in order
// and the rest go to the Dock, while two apps that fit still tile.
@Test func testSlotTilesLeavesOutWhatDoesNotFit() {
    let narrow = Widths(left: 10, right: 45)
    let (anchors, three, ids3) = tiled([.leftTop: ["a", "b", "c"], .leftBottom: ["d"]], widths: narrow)
    #expect(three.frame(ids3["a"]!) == Frame(x: 0, y: 25, w: 512, h: 354))
    #expect(three.frame(ids3["b"]!) == Frame(x: 0, y: 379, w: 512, h: 353))
    #expect(three.minimized.map(\.id) == [ids3["c"]!])
    #expect(anchors.leftOut == ["c"])
    let (_, two, ids2) = tiled([.leftTop: ["a", "b"], .leftBottom: ["d"]], widths: narrow)
    #expect(two.frame(ids2["a"]!) == Frame(x: 0, y: 25, w: 512, h: 354))
    #expect(two.frame(ids2["b"]!) == Frame(x: 0, y: 379, w: 512, h: 353))
}

// Swift only: an app that keeps a wider size than its tile takes that size on the next pass and the
// other apps share the rest, and one too wide for the slot to share piles the slot.
@Test func testSlotTilesMakeRoomForAKeptSize() {
    let (anchors, first, ids) = tiled([.leftTop: ["a", "b", "c"], .leftBottom: ["d"]])
    var world = first
    let b = ids["b"]!
    let given = world.frame(b)
    let kept = Frame(x: given.x, y: given.y, w: 600, h: given.h)
    _ = anchors.landed(Move(id: b, frame: given), got: kept)
    world.set(b, kept)
    world.pass(anchors)
    #expect(world.frame(ids["a"]!) == Frame(x: 0, y: 25, w: 391, h: 707))
    #expect(world.frame(b) == Frame(x: 391, y: 25, w: 600, h: 707))
    #expect(world.frame(ids["c"]!) == Frame(x: 991, y: 25, w: 391, h: 707))
    let huge = Frame(x: 391, y: 25, w: 1000, h: 707)
    _ = anchors.landed(Move(id: b, frame: world.frame(b)), got: huge)
    world.set(b, huge)
    world.pass(anchors)
    #expect(world.frame(ids["a"]!) == Frame(x: 0, y: 25, w: 382, h: 707))
    #expect(world.frame(b) == Frame(x: 382, y: 25, w: 1000, h: 707))
    #expect(world.minimized.map(\.id) == [ids["c"]!])
}

// Swift only: cycling walks the windows of one tile, and a left-out app is not among them.
@Test func testSlotTilesCycleWithinATile() {
    let anchors = Anchors(choices: Choices(slots: [.leftTop: ["a", "b"], .leftBottom: ["d"]], widths: deskWidths))
    var world = TestWorld()
    let a1 = world.add("a", Frame(x: 2000, y: 200, w: 800, h: 600))
    let a2 = world.add("a", Frame(x: 2100, y: 200, w: 800, h: 600), main: false)
    let b1 = world.add("b", Frame(x: 2200, y: 200, w: 800, h: 600))
    world.add("d", Frame(x: 2300, y: 200, w: 800, h: 600))
    world.pass(anchors)
    #expect(world.frame(a2) == world.frame(a1))
    #expect(anchors.nextSlotWindow(after: a1) == a2)
    #expect(anchors.nextSlotWindow(after: a2) == a1)
    #expect(anchors.nextSlotWindow(after: b1) == nil)
    #expect(Set(anchors.slotWindows(.leftTop)) == [a1, a2, b1])
    anchors.choices.widths = Widths(left: 10, right: 45)
    anchors.add(.leftTop, "c")
    let c = world.add("c", Frame(x: 2400, y: 200, w: 800, h: 600))
    world.pass(anchors)
    #expect(anchors.nextSlotWindow(after: a2) == a1)
    #expect(world.minimized.map(\.id) == [c])
}

// Swift only: a slot takes up to SlotKey.capacity apps in the order added, an app added to another
// slot moves, shift reorders, unanchor removes, and assign leaves one app.
@Test func testSlotTilesEditing() {
    let anchors = Anchors()
    #expect(anchors.add(.leftTop, "a") && anchors.add(.leftTop, "b") && anchors.add(.leftTop, "c"))
    #expect(!anchors.add(.leftTop, "d"))
    #expect(anchors.add(.leftTop, "b"))
    #expect(anchors.apps(.leftTop) == ["a", "b", "c"])
    #expect(anchors.add(.rightTop, "b"))
    #expect(anchors.apps(.leftTop) == ["a", "c"] && anchors.apps(.rightTop) == ["b"])
    #expect(anchors.shift("c", by: -1))
    #expect(anchors.apps(.leftTop) == ["c", "a"])
    #expect(!anchors.shift("c", by: -1))
    #expect(
        anchors.pins() == [
            Pin(bundle: "c", slot: .leftTop), Pin(bundle: "a", slot: .leftTop, tile: 1),
            Pin(bundle: "b", slot: .rightTop),
        ])
    anchors.unanchor("c")
    #expect(anchors.apps(.leftTop) == ["a"])
    anchors.add(.leftTop, "e")
    anchors.assign(.leftTop, "f")
    #expect(anchors.apps(.leftTop) == ["f"])
    #expect(anchors.slot(of: "a") == nil && anchors.slot(of: "b") == .rightTop)
    #expect(!anchors.add(.leftTop, ""))
    anchors.choices.slots[.rightBottom] = ["x", "", "x", "y", "z", "w"]
    #expect(anchors.apps(.rightBottom) == ["x", "y", "z"])
}

// Swift only: share splits a length equally, gives a larger need its size first, and is nil when
// the needs do not fit.
@Test func testSlotTilesShare() {
    let tests: [(In: Double, Need: [Double], WantResult: [Double]?)] = [
        // Test 0: Equal shares.
        (900, [100, 100, 100], [300, 300, 300]),
        // Test 1: One larger need.
        (1382, [320, 600, 320], [391, 600, 391]),
        // Test 2: Needs that do not fit.
        (1000, [320, 500, 330], nil),
        // Test 3: Two larger needs.
        (1200, [400, 450, 100], [400, 450, 350]),
        // Test 4: Nothing to share.
        (100, [], nil),
    ]
    for (i, test) in tests.enumerated() {
        #expect(Anchors.share(test.In, test.Need) == test.WantResult, "test \(i)")
    }
}

// stubbornPass runs passes in which each app refuses a width under its minimum in minW and a height
// under its minimum in minH, as live apps do, and returns how many moves were refused.
@discardableResult
func stubbornPass(
    _ anchors: Anchors, _ world: inout TestWorld, _ minW: [String: Double], minH: [String: Double] = [:],
    passes: Int = 4
) -> Int {
    var refused = 0
    for _ in 0..<passes {
        let scene = Scene(
            screen: world.screen, isUltrawide: true, hostScale: 1, windows: world.windows, focused: nil,
            mouseHeld: false, now: world.clock)
        for move in anchors.moor(scene) {
            if move.minimize, let i = world.windows.firstIndex(where: { $0.id == move.id }) {
                world.minimized.append(world.windows.remove(at: i))
                continue
            }
            if move.restore, let i = world.minimized.firstIndex(where: { $0.id == move.id }) {
                var w = world.minimized.remove(at: i)
                w.frame = move.frame
                world.windows.append(w)
                continue
            }
            var got = move.frame
            got.w = max(got.w, minW[world.info(move.id).bundle] ?? 0)
            got.h = max(got.h, minH[world.info(move.id).bundle] ?? 0)
            if got != move.frame {
                refused += 1
                _ = anchors.landed(move, got: got)
            }
            world.set(move.id, got)
        }
        world.clock += 1
    }
    return refused
}

// Swift only: a refused size is saved for the app, so its next window takes a tile it fits on the
// first pass with no refusal, and the size is marked changed once.
@Test func testSlotTilesAppSizeOutlivesTheWindow() {
    let anchors = Anchors(
        choices: Choices(slots: [.leftTop: ["a", "b"], .leftBottom: ["d"]], widths: deskWidths))
    var world = TestWorld()
    let minW = ["b": 600.0]
    world.add("a", Frame(x: 2000, y: 200, w: 800, h: 600))
    let b = world.add("b", Frame(x: 2100, y: 200, w: 800, h: 600))
    world.add("d", Frame(x: 2200, y: 200, w: 800, h: 600))
    #expect(stubbornPass(anchors, &world, minW) == 0)
    #expect(anchors.choices.appSizes["b"] == nil)
    anchors.choices.slots[.leftTop] = ["a", "b", "c"]
    world.add("c", Frame(x: 2300, y: 200, w: 800, h: 600))
    #expect(stubbornPass(anchors, &world, minW) == 1)
    #expect(anchors.choices.appSizes["b"] == Floor(w: 600, h: 0))
    #expect(anchors.takeSizesChanged())
    #expect(!anchors.takeSizesChanged())
    let again = world.add("b", Frame(x: 2400, y: 200, w: 800, h: 600))
    world.windows.removeAll { $0.id == b }
    #expect(stubbornPass(anchors, &world, minW) == 0)
    #expect(world.frame(again).w == 600)
    #expect(!anchors.takeSizesChanged())
}

// Swift only: a held window seen smaller than its app's saved size lowers it.
@Test func testSlotTilesAppSizeLowers() {
    var choices = Choices(slots: [.leftTop: ["a", "b"], .leftBottom: ["d"]], widths: deskWidths)
    choices.appSizes = ["b": Floor(w: 900, h: 0)]
    let anchors = Anchors(choices: choices)
    var world = TestWorld()
    world.add("a", Frame(x: 2000, y: 200, w: 800, h: 600))
    let b = world.add("b", Frame(x: 2100, y: 200, w: 1000, h: 600))
    world.add("d", Frame(x: 2200, y: 200, w: 800, h: 600))
    world.pass(anchors)
    #expect(world.frame(b).w == 900)
    world.set(b, Frame(x: 482, y: 25, w: 500, h: 707))
    world.clock += 5
    world.pass(anchors)
    #expect(anchors.choices.appSizes["b"] == Floor(w: 500, h: 0))
    #expect(anchors.takeSizesChanged())
}

// Swift only: learned app sizes save and load, and an empty set writes no key.
@Test func testSlotTilesAppSizesRoundTrip() throws {
    var choices = Choices()
    let empty = String(decoding: try JSONEncoder().encode(choices), as: UTF8.self)
    #expect(!empty.contains("appSizes"))
    choices.appSizes = ["com.example.wide": Floor(w: 788, h: 816)]
    let back = try JSONDecoder().decode(Choices.self, from: try JSONEncoder().encode(choices))
    #expect(back.appSizes == choices.appSizes)
}

// Swift only: the owner's live case on the 1382 point strip. iTerm and Bitwarden (600 wide) tile in
// halves, Wyze (788 by 816) goes to the Dock with no overlap, and unanchoring Wyze brings it back.
@Test func testSlotTilesLiveTrioOnTheLeft() {
    let anchors = Anchors(
        choices: Choices(slots: [.leftTop: ["iterm", "bw", "wyze"], .leftBottom: ["vpn"]], widths: deskWidths))
    var world = TestWorld()
    let it = world.add("iterm", Frame(x: 2000, y: 200, w: 800, h: 600))
    let bw = world.add("bw", Frame(x: 2100, y: 200, w: 800, h: 600))
    let wy = world.add("wyze", Frame(x: 2200, y: 200, w: 800, h: 600))
    world.add("vpn", Frame(x: 2300, y: 200, w: 800, h: 600))
    stubbornPass(anchors, &world, ["bw": 600, "wyze": 788], minH: ["wyze": 816], passes: 6)
    #expect(world.frame(it) == Frame(x: 0, y: 25, w: 691, h: 707))
    #expect(world.frame(bw) == Frame(x: 691, y: 25, w: 691, h: 707))
    #expect(world.minimized.map(\.id) == [wy])
    #expect(anchors.leftOut == ["wyze"])
    anchors.unanchor("wyze")
    stubbornPass(anchors, &world, ["bw": 600, "wyze": 788], minH: ["wyze": 816])
    #expect(world.minimized.isEmpty)
    #expect(inChannel(anchors, world.frame(wy)))
    #expect(world.frame(it) == Frame(x: 0, y: 25, w: 691, h: 707))
}

// Swift only: the same three fit the 1792 point right strip as 404, 600 and 788 when the bottom
// row is free for Wyze's height.
@Test func testSlotTilesLiveTrioOnTheRight() {
    let anchors = Anchors(choices: Choices(slots: [.rightTop: ["iterm", "bw", "wyze"]], widths: deskWidths))
    var world = TestWorld()
    let it = world.add("iterm", Frame(x: 2000, y: 200, w: 800, h: 600))
    let bw = world.add("bw", Frame(x: 2100, y: 200, w: 800, h: 600))
    let wy = world.add("wyze", Frame(x: 2200, y: 200, w: 800, h: 600))
    stubbornPass(anchors, &world, ["bw": 600, "wyze": 788], passes: 6)
    #expect(world.minimized.isEmpty)
    #expect(world.frame(it).w == 404 && world.frame(bw).w == 600 && world.frame(wy).w == 788)
}

// Swift only: removing an app from a tiled slot re-tiles the rest with no gap.
@Test func testSlotTilesRemoveLeavesNoGap() {
    let (anchors, first, ids) = tiled([.leftTop: ["a", "b", "c"], .leftBottom: ["d"]])
    var world = first
    anchors.unanchor("c")
    world.pass(anchors)
    #expect(world.frame(ids["a"]!) == Frame(x: 0, y: 25, w: 691, h: 707))
    #expect(world.frame(ids["b"]!) == Frame(x: 691, y: 25, w: 691, h: 707))
}

// Swift only: a left-out window the owner brings back from the Dock stays up.
@Test func testSlotTilesBroughtBackStaysUp() {
    let anchors = Anchors(
        choices: Choices(slots: [.leftTop: ["a", "b", "c"], .leftBottom: ["d"]], widths: Widths(left: 10, right: 45)))
    var world = TestWorld()
    world.add("a", Frame(x: 2000, y: 200, w: 800, h: 600))
    world.add("b", Frame(x: 2100, y: 200, w: 800, h: 600))
    let c = world.add("c", Frame(x: 2200, y: 200, w: 800, h: 600))
    world.add("d", Frame(x: 2300, y: 200, w: 800, h: 600))
    world.pass(anchors)
    #expect(world.minimized.map(\.id) == [c])
    world.windows.append(world.minimized.removeFirst())
    world.clock += 1
    world.pass(anchors)
    #expect(world.minimized.isEmpty)
}

// Swift only: a cover app takes the whole slot over the slot's tiles. Focus on a tile of its slot
// sends it down, focus in the channel leaves it be, and its app coming to the front brings it back
// over the slot. Turning the cover off puts it back among the tiles.
@Test func testSlotTilesCoverRules() {
    let anchors = Anchors(
        choices: Choices(slots: [.leftTop: ["a", "b", "w"], .leftBottom: ["d"]], widths: deskWidths))
    var world = TestWorld()
    let a = world.add("a", Frame(x: 2000, y: 200, w: 800, h: 600))
    world.add("b", Frame(x: 2100, y: 200, w: 800, h: 600))
    let w = world.add("w", Frame(x: 2200, y: 200, w: 800, h: 600))
    world.add("d", Frame(x: 2300, y: 200, w: 800, h: 600))
    let free = world.add("free", Frame(x: 2400, y: 200, w: 800, h: 600))
    world.pass(anchors)
    world.focused = w
    #expect(anchors.toggleCover("w"))
    world.clock += 1
    world.pass(anchors)
    #expect(world.frame(w) == Frame(x: 0, y: 25, w: 1382, h: 707))
    #expect(world.frame(a) == Frame(x: 0, y: 25, w: 691, h: 707))
    world.focused = free
    world.clock += 1
    world.pass(anchors)
    #expect(world.minimized.isEmpty)
    world.focused = a
    world.clock += 1
    world.pass(anchors)
    #expect(world.minimized.map(\.id) == [w])
    world.clock += 1
    world.pass(anchors)
    #expect(world.minimized.map(\.id) == [w])
    anchors.activatedApp = "w"
    world.clock += 1
    world.pass(anchors)
    #expect(world.minimized.isEmpty)
    #expect(world.frame(w) == Frame(x: 0, y: 25, w: 1382, h: 707))
    #expect(!anchors.toggleCover("w"))
    world.focused = w
    world.clock += 1
    world.pass(anchors)
    #expect(world.frame(w) == Frame(x: 921, y: 25, w: 461, h: 707))
}

// Swift only: a cover the owner minimized himself stays in the Dock through passes and focus
// elsewhere, and comes back over its slot once its app comes to the front and the platform says the
// window is minimized. A free app's window is never asked about.
@Test func testSlotTilesCoverMinimizedByOwner() {
    var choices = Choices(slots: [.leftTop: ["a", "w"], .leftBottom: ["d"]], widths: deskWidths)
    choices.covers = ["w"]
    let anchors = Anchors(choices: choices)
    var world = TestWorld()
    let a = world.add("a", Frame(x: 2000, y: 200, w: 800, h: 600))
    let w = world.add("w", Frame(x: 2200, y: 200, w: 800, h: 600))
    world.add("d", Frame(x: 2300, y: 200, w: 800, h: 600))
    world.focused = w
    world.pass(anchors)
    #expect(world.frame(w) == Frame(x: 0, y: 25, w: 1382, h: 707))
    #expect(anchors.coverWindows("w").isEmpty)
    #expect(anchors.coverWindows("a").isEmpty)
    let i = world.windows.firstIndex { $0.id == w }!
    world.minimized.append(world.windows.remove(at: i))
    world.focused = a
    for _ in 0..<3 {
        world.clock += 1
        world.pass(anchors)
    }
    #expect(world.minimized.map(\.id) == [w])
    anchors.raiseCover("w", minimized: anchors.coverWindows("w"))
    anchors.activatedApp = "w"
    world.focused = nil
    world.clock += 1
    world.pass(anchors)
    #expect(world.minimized.isEmpty)
    world.focused = w
    world.clock += 1
    world.pass(anchors)
    #expect(world.frame(w) == Frame(x: 0, y: 25, w: 1382, h: 707))
}

// Swift only: while one window of a cover is up its app asks about no other, so a second window
// the owner minimized stays down, and while paused nothing is marked to come back.
@Test func testSlotTilesCoverRaiseGuards() {
    var choices = Choices(slots: [.leftTop: ["a", "w"], .leftBottom: ["d"]], widths: deskWidths)
    choices.covers = ["w"]
    let anchors = Anchors(choices: choices)
    var world = TestWorld()
    world.add("a", Frame(x: 2000, y: 200, w: 800, h: 600))
    let w = world.add("w", Frame(x: 2200, y: 200, w: 800, h: 600))
    let w2 = world.add("w", Frame(x: 2250, y: 200, w: 800, h: 600), main: false)
    world.add("d", Frame(x: 2300, y: 200, w: 800, h: 600))
    world.focused = w
    world.pass(anchors)
    let i = world.windows.firstIndex { $0.id == w2 }!
    world.minimized.append(world.windows.remove(at: i))
    world.clock += 1
    world.pass(anchors)
    #expect(anchors.coverWindows("w").isEmpty)
    let j = world.windows.firstIndex { $0.id == w }!
    world.minimized.append(world.windows.remove(at: j))
    world.clock += 1
    world.pass(anchors)
    #expect(anchors.coverWindows("w") == [w, w2])
    anchors.choices.paused = true
    anchors.raiseCover("w", minimized: [w, w2])
    #expect(anchors.downCover(w) == "w" && anchors.sunk.isEmpty)
}

// Swift only: in a slot with a cover the cycle walks the whole slot, tiles in order and then the
// cover, up or in the Dock, while a slot with no cover still cycles inside one tile.
@Test func testSlotTilesCycleWalksCover() {
    var choices = Choices(slots: [.leftTop: ["a", "b", "w"], .leftBottom: ["d"]], widths: deskWidths)
    choices.covers = ["w"]
    let anchors = Anchors(choices: choices)
    var world = TestWorld()
    let a = world.add("a", Frame(x: 2000, y: 200, w: 800, h: 600))
    let b = world.add("b", Frame(x: 2100, y: 200, w: 800, h: 600))
    let w = world.add("w", Frame(x: 2200, y: 200, w: 800, h: 600))
    let d = world.add("d", Frame(x: 2300, y: 200, w: 800, h: 600))
    world.focused = w
    world.pass(anchors)
    #expect(anchors.nextSlotWindow(after: a) == b)
    #expect(anchors.nextSlotWindow(after: b) == w)
    #expect(anchors.nextSlotWindow(after: w) == a)
    #expect(anchors.nextSlotWindow(after: a, backward: true) == w)
    #expect(anchors.downCover(w) == nil)
    world.focused = b
    world.clock += 1
    world.pass(anchors)
    #expect(world.minimized.map(\.id) == [w])
    #expect(anchors.dockedCovers(near: b) == [w])
    #expect(anchors.nextSlotWindow(after: b, docked: [w]) == w)
    #expect(anchors.nextSlotWindow(after: a, backward: true, docked: [w]) == w)
    #expect(anchors.nextSlotWindow(after: b) == nil)
    #expect(anchors.downCover(w) == "w")
    #expect(anchors.downCover(b) == nil)
    #expect(anchors.nextSlotWindow(after: d) == nil)
    #expect(anchors.dockedCovers(near: d).isEmpty)
}

// Swift only: a slot whose cover app has no window, such as one not running, cycles inside one tile,
// and a cover window the platform does not confirm in the Dock, closed or on another Space, is not
// walked to.
@Test func testSlotTilesCycleNoCoverWindow() {
    var choices = Choices(slots: [.leftTop: ["a", "b", "w"], .leftBottom: ["d"]], widths: deskWidths)
    choices.covers = ["w"]
    let anchors = Anchors(choices: choices)
    var world = TestWorld()
    let a = world.add("a", Frame(x: 2000, y: 200, w: 800, h: 600))
    let a2 = world.add("a", Frame(x: 2050, y: 200, w: 800, h: 600), main: false)
    world.add("b", Frame(x: 2100, y: 200, w: 800, h: 600))
    world.add("d", Frame(x: 2300, y: 200, w: 800, h: 600))
    world.focused = a
    world.pass(anchors)
    #expect(anchors.nextSlotWindow(after: a) == a2)
    #expect(anchors.nextSlotWindow(after: a2) == a)
}

// Swift only: a cover window that opens while another app is in front starts in the Dock, and one
// that opens in front stays up.
@Test func testSlotTilesCoverOpensBehind() {
    var choices = Choices(slots: [.leftTop: ["a", "w"], .leftBottom: ["d"]], widths: deskWidths)
    choices.covers = ["w"]
    let anchors = Anchors(choices: choices)
    var world = TestWorld()
    let a = world.add("a", Frame(x: 2000, y: 200, w: 800, h: 600))
    let w = world.add("w", Frame(x: 2200, y: 200, w: 800, h: 600))
    world.add("d", Frame(x: 2300, y: 200, w: 800, h: 600))
    world.focused = a
    world.pass(anchors)
    #expect(world.minimized.map(\.id) == [w])
    #expect(world.frame(a) == Frame(x: 0, y: 25, w: 1382, h: 707))
    let w2 = WindowID(99)
    world.windows.append(
        WindowInfo(id: w2, bundle: "w", frame: Frame(x: 2500, y: 200, w: 800, h: 600), onHost: true, isMain: true))
    world.focused = w2
    world.clock += 1
    world.pass(anchors)
    #expect(!world.minimized.map(\.id).contains(w2))
}

// Swift only: Option-click on the green button covers the slot of an anchored window by default,
// passes on a free window, and a saved binding wins.
@Test func testSlotTilesDefaultClick() {
    #expect(ButtonClicks.action([:], .green, "option", pinned: true) == Tile.fillSlotName)
    #expect(ButtonClicks.action([:], .green, "option") == nil)
    #expect(ButtonClicks.action(["green+option": ""], .green, "option", pinned: true) == nil)
    #expect(ButtonClicks.action([:], .green, "", pinned: true) == nil)
}

// Swift only: covers save and load, and an empty list writes no key.
@Test func testSlotTilesCoversRoundTrip() throws {
    var choices = Choices()
    #expect(!String(decoding: try JSONEncoder().encode(choices), as: UTF8.self).contains("covers"))
    choices.covers = ["com.example.cam"]
    let back = try JSONDecoder().decode(Choices.self, from: try JSONEncoder().encode(choices))
    #expect(back.covers == ["com.example.cam"])
}

// Swift only: a slot with its side to itself lays its apps top to bottom and is stacked, one that
// shares its side lays them side by side and is not, and orderWords names the moves to match.
@Test func testSlotTilesStackedNamesTheMoves() {
    let (alone, _, _) = tiled([.leftTop: ["a", "b", "c"]])
    #expect(alone.stacked == [.leftTop])
    let (shared, _, _) = tiled([.rightTop: ["a", "b"], .rightBottom: ["c"]])
    #expect(shared.stacked.isEmpty)
    #expect(Anchors.orderWords(stacked: true) == ("up", "down"))
    #expect(Anchors.orderWords(stacked: false) == ("left", "right"))
}

// Swift only: on a normal display an app left out of its slot goes to the Dock once and stays
// there, rather than coming back each pass because a sunk app shows no window.
@Test func testSlotTilesLeftOutStaysDownOnANormalDisplay() {
    var choices = Choices(slots: [.leftTop: ["a", "b", "c"], .leftBottom: ["d"]])
    choices.appSizes = ["c": Floor(w: 900, h: 0)]
    let anchors = Anchors(choices: choices)
    var world = normalWorld(monitor)
    world.add("a", Frame(x: 2000, y: 200, w: 500, h: 600))
    world.add("b", Frame(x: 2000, y: 200, w: 500, h: 600))
    let c = world.add("c", Frame(x: 2000, y: 200, w: 900, h: 600))
    world.add("d", Frame(x: 2000, y: 200, w: 500, h: 600))
    for _ in 0..<20 {
        world.pass(anchors)
        world.clock += 2
    }
    #expect(anchors.leftOut == ["c"])
    #expect(world.minimized.map(\.id) == [c])
    #expect(world.moves[c] == 1)
}

// Swift only: a restore the platform misses is asked again once sinkSeconds pass, and not before.
@Test func testSlotTilesMissedRestoreIsAskedAgain() {
    let anchors = Anchors(
        choices: Choices(slots: [.leftTop: ["a", "b", "c"], .leftBottom: ["d"]], widths: Widths(left: 10, right: 45)))
    var world = TestWorld()
    world.add("a", Frame(x: 2000, y: 200, w: 800, h: 600))
    world.add("b", Frame(x: 2100, y: 200, w: 800, h: 600))
    let c = world.add("c", Frame(x: 2200, y: 200, w: 800, h: 600))
    world.add("d", Frame(x: 2300, y: 200, w: 800, h: 600))
    world.pass(anchors)
    #expect(world.minimized.map(\.id) == [c])
    anchors.choices.slots[.leftTop] = ["a", "c"]
    world.clock += 2
    world.pass(anchors)
    #expect(world.minimized.isEmpty)
    let missed = world.windows.firstIndex { $0.id == c }!
    world.minimized.append(world.windows.remove(at: missed))
    let asked = world.moves[c]
    world.clock += 0.5
    world.pass(anchors)
    #expect(world.moves[c] == asked)
    world.clock += 1.5
    world.pass(anchors)
    #expect(world.minimized.isEmpty)
    #expect(world.moves[c] == asked.map { $0 + 1 })
}

// Swift only: a cover the owner brings back from the Dock stays up even when no scanned window is
// in front, as when the Windows taskbar holds the focus.
@Test func testSlotTilesCoverBackFromTheDockStaysUp() {
    var choices = Choices(slots: [.leftTop: ["a", "w"], .leftBottom: ["d"]], widths: deskWidths)
    choices.covers = ["w"]
    let anchors = Anchors(choices: choices)
    var world = TestWorld()
    let a = world.add("a", Frame(x: 2000, y: 200, w: 800, h: 600))
    let w = world.add("w", Frame(x: 2200, y: 200, w: 800, h: 600))
    world.add("d", Frame(x: 2300, y: 200, w: 800, h: 600))
    world.focused = w
    world.pass(anchors)
    world.focused = a
    world.clock += 1
    world.pass(anchors)
    #expect(world.minimized.map(\.id) == [w])
    world.clock += 2
    world.pass(anchors)
    world.windows.append(world.minimized.removeFirst())
    world.focused = nil
    world.clock += 2
    world.pass(anchors)
    #expect(world.minimized.isEmpty)
}

// leftOutWorld returns Anchors with apps a, b, and c in a narrow left top slot and d below it, and a
// world where c was left out and sent to the Dock by the first pass. The clock moves two seconds
// before each later pass, past sinkSeconds.
func leftOutWorld() -> (Anchors, TestWorld, [String: WindowID]) {
    let anchors = Anchors(
        choices: Choices(slots: [.leftTop: ["a", "b", "c"], .leftBottom: ["d"]], widths: Widths(left: 10, right: 45)))
    var world = TestWorld()
    var ids: [String: WindowID] = [:]
    for bundle in ["a", "b", "c", "d"] {
        ids[bundle] = world.add(bundle, Frame(x: 2000, y: 200, w: 800, h: 600))
    }
    world.focused = ids["a"]
    world.pass(anchors)
    return (anchors, world, ids)
}

// passAgain moves the clock past sinkSeconds and runs one pass.
func passAgain(_ anchors: Anchors, _ world: inout TestWorld) {
    world.clock += 2
    world.pass(anchors)
}

// Swift only: Command-Tab to a left-out app in the Dock brings it back as a visit, and it stays up
// while the owner works elsewhere.
@Test func testSlotTilesActivationStartsAVisit() {
    var (anchors, world, ids) = leftOutWorld()
    #expect(world.minimized.map(\.id) == [ids["c"]!])
    anchors.activatedApp = "c"
    passAgain(anchors, &world)
    #expect(world.minimized.isEmpty)
    #expect(anchors.visiting == ["c"])
    world.focused = ids["d"]
    for _ in 0..<3 {
        passAgain(anchors, &world)
    }
    #expect(world.minimized.isEmpty)
}

// Swift only: when the owner brings back one window of a left-out app, its other windows Moorings
// sank come back with it.
@Test func testSlotTilesVisitBringsEveryWindow() {
    var (anchors, world, ids) = leftOutWorld()
    let c2 = WindowID(60)
    world.windows.append(
        WindowInfo(id: c2, bundle: "c", frame: Frame(x: 2400, y: 200, w: 800, h: 600), onHost: true, isMain: true))
    passAgain(anchors, &world)
    #expect(Set(world.minimized.map(\.id)) == [ids["c"]!, c2])
    let back = world.minimized.firstIndex { $0.id == ids["c"]! }!
    world.windows.append(world.minimized.remove(at: back))
    passAgain(anchors, &world)
    #expect(anchors.visiting == ["c"])
    #expect(world.minimized.isEmpty)
}

// Swift only: a visit ends when the app quits. Relaunched behind another app it goes to the Dock,
// and relaunched in front it visits.
@Test func testSlotTilesVisitEndsOnQuit() {
    var (anchors, world, _) = leftOutWorld()
    anchors.activatedApp = "c"
    passAgain(anchors, &world)
    #expect(anchors.visiting == ["c"])
    passAgain(anchors, &world)
    world.windows.removeAll { $0.bundle == "c" }
    passAgain(anchors, &world)
    #expect(anchors.visiting.isEmpty)
    let behind = WindowID(40)
    world.windows.append(
        WindowInfo(id: behind, bundle: "c", frame: Frame(x: 2400, y: 200, w: 800, h: 600), onHost: true, isMain: true))
    passAgain(anchors, &world)
    #expect(world.minimized.map(\.id) == [behind])
    world.minimized.removeAll()
    anchors.prune(alive: Set(world.windows.map(\.id)))
    let front = WindowID(50)
    world.windows.append(
        WindowInfo(id: front, bundle: "c", frame: Frame(x: 2400, y: 200, w: 800, h: 600), onHost: true, isMain: true))
    world.focused = front
    passAgain(anchors, &world)
    #expect(world.minimized.isEmpty)
    #expect(anchors.visiting == ["c"])
}

// Swift only: when room returns, Moorings brings the app back from the Dock without starting a visit,
// so when room runs out again it goes back down.
@Test func testSlotTilesFitReturnStartsNoVisit() {
    var (anchors, world, ids) = leftOutWorld()
    anchors.choices.slots[.leftTop] = ["a", "c"]
    passAgain(anchors, &world)
    passAgain(anchors, &world)
    #expect(world.minimized.isEmpty)
    #expect(anchors.visiting.isEmpty)
    anchors.choices.slots[.leftTop] = ["a", "b", "c"]
    passAgain(anchors, &world)
    #expect(world.minimized.map(\.id) == [ids["c"]!])
}

// Swift only: a visit outlives a single pass of room that never lets the window land, and ends once
// the window lands in its tile, so room running out later sends it down.
@Test func testSlotTilesVisitEndsWhenItLands() {
    var (anchors, world, ids) = leftOutWorld()
    anchors.activatedApp = "c"
    passAgain(anchors, &world)
    anchors.choices.slots[.leftTop] = ["a", "c"]
    passAgain(anchors, &world)
    anchors.choices.slots[.leftTop] = ["a", "b", "c"]
    passAgain(anchors, &world)
    #expect(world.minimized.isEmpty)
    #expect(anchors.visiting == ["c"])
    anchors.choices.slots[.leftTop] = ["a", "c"]
    passAgain(anchors, &world)
    passAgain(anchors, &world)
    #expect(anchors.visiting.isEmpty)
    anchors.choices.slots[.leftTop] = ["a", "b", "c"]
    passAgain(anchors, &world)
    #expect(world.minimized.map(\.id) == [ids["c"]!])
}

// Swift only: a visit ends when the owner focuses a tiled window the visitor sits over, and focus on
// a tile it does not touch or on a free window leaves it up.
@Test func testSlotTilesFocusUnderAVisitorPutsItAway() {
    var (anchors, world, ids) = leftOutWorld()
    let free = world.add("free", Frame(x: 2400, y: 200, w: 800, h: 600))
    anchors.activatedApp = "c"
    world.focused = ids["c"]
    passAgain(anchors, &world)
    #expect(world.frame(ids["c"]!) == Frame(x: 0, y: 25, w: 512, h: 707))
    world.focused = ids["d"]
    passAgain(anchors, &world)
    world.focused = free
    passAgain(anchors, &world)
    #expect(world.minimized.isEmpty)
    world.focused = ids["b"]
    passAgain(anchors, &world)
    #expect(world.minimized.map(\.id) == [ids["c"]!])
    #expect(anchors.visiting.isEmpty)
    passAgain(anchors, &world)
    #expect(world.minimized.map(\.id) == [ids["c"]!])
}

// Swift only: windows overlap only when they share visitOverlap points both ways.
@Test func testSlotTilesOverlapNeedsMoreThanASliver() {
    let a = Frame(x: 0, y: 0, w: 100, h: 100)
    #expect(!Anchors.overlaps(a, Frame(x: 60, y: 0, w: 100, h: 100), by: Anchors.visitOverlap))
    #expect(Anchors.overlaps(a, Frame(x: 52, y: 0, w: 100, h: 100), by: Anchors.visitOverlap))
    #expect(!Anchors.overlaps(a, Frame(x: 0, y: 60, w: 100, h: 100), by: Anchors.visitOverlap))
}

// Swift only: dragging a visitor sets its spot without releasing it, a tile it no longer covers can
// take focus without sending it down, and the spot is forgotten when the app is unanchored.
@Test func testSlotTilesDragSetsTheSpot() {
    var (anchors, world, ids) = leftOutWorld()
    let c = ids["c"]!
    anchors.activatedApp = "c"
    world.focused = c
    passAgain(anchors, &world)
    world.clock += 3
    world.pass(anchors)
    let spot = Frame(x: 2000, y: 200, w: 512, h: 707)
    world.mouseHeld = true
    world.pass(anchors)
    world.set(c, spot)
    world.mouseHeld = false
    world.clock += 3
    world.pass(anchors)
    #expect(anchors.choices.spots["c"] == spot)
    #expect(!anchors.released.contains(c))
    #expect(anchors.takeSizesChanged())
    world.focused = ids["a"]
    passAgain(anchors, &world)
    #expect(world.minimized.isEmpty)
    #expect(world.frame(c) == spot)
    anchors.choices.slots[.leftTop] = ["a", "b"]
    passAgain(anchors, &world)
    #expect(anchors.choices.spots.isEmpty)
}

// Swift only: a visitor with a spot comes back from the Dock onto that spot in one move, never by
// way of its slot's tile.
@Test func testSlotTilesVisitRisesAtItsSpot() {
    var (anchors, world, ids) = leftOutWorld()
    let c = ids["c"]!
    let spot = Frame(x: 2000, y: 200, w: 512, h: 707)
    anchors.choices.spots["c"] = spot
    let before = world.moves[c, default: 0]
    anchors.activatedApp = "c"
    passAgain(anchors, &world)
    #expect(world.frame(c) == spot)
    #expect(world.moves[c, default: 0] == before + 1)
}

// Swift only: a launch opens the anchored apps waiting for a window but not one Moorings sent to the
// Dock, since opening a running app asks it for its window and brings the sunk one back up.
@Test func testSlotTilesLaunchLeavesASunkAppDown() {
    let (anchors, world, ids) = leftOutWorld()
    #expect(world.minimized.map(\.id) == [ids["c"]!])
    anchors.launch(now: world.clock)
    #expect(Set(anchors.opening()) == ["a", "b", "d"])
}

// Swift only: a visitor moved with the mouse up is put back where Moorings had it, and sets no spot.
@Test func testSlotTilesMoveWithoutTheMouseIsPutBack() {
    var (anchors, world, ids) = leftOutWorld()
    let c = ids["c"]!
    anchors.activatedApp = "c"
    world.focused = c
    passAgain(anchors, &world)
    world.clock += 3
    world.pass(anchors)
    world.set(c, Frame(x: 2000, y: 200, w: 512, h: 707))
    world.clock += 3
    world.pass(anchors)
    #expect(anchors.choices.spots.isEmpty)
    #expect(!anchors.released.contains(c))
    #expect(world.frame(c) == Frame(x: 0, y: 25, w: 512, h: 707))
}

// Swift only: a visit opens at its saved spot, a spot off the screen is ignored for the slot corner,
// room returning puts the app in its tile over its spot, and re-moor forgets every spot.
@Test func testSlotTilesVisitOpensAtItsSpot() {
    var (anchors, world, ids) = leftOutWorld()
    let c = ids["c"]!
    let spot = Frame(x: 2000, y: 200, w: 512, h: 707)
    anchors.choices.spots["c"] = Frame(x: 9000, y: 200, w: 512, h: 707)
    anchors.activatedApp = "c"
    passAgain(anchors, &world)
    passAgain(anchors, &world)
    #expect(world.frame(c) == Frame(x: 0, y: 25, w: 512, h: 707))
    anchors.choices.spots["c"] = spot
    passAgain(anchors, &world)
    #expect(world.frame(c) == spot)
    anchors.choices.slots[.leftTop] = ["a", "c"]
    passAgain(anchors, &world)
    #expect(world.frame(c) != spot)
    #expect(anchors.leftOut.isEmpty)
    anchors.remoorNow()
    #expect(anchors.choices.spots.isEmpty)
}

// Swift only: the windows Moorings sank and the visiting apps save and load, and a restarted Moorings
// that takes them back still brings a sunk app back on Command-Tab.
@Test func testSlotTilesVisitsRoundTrip() throws {
    var (anchors, world, ids) = leftOutWorld()
    let kept = try JSONDecoder().decode(Visits.self, from: JSONEncoder().encode(anchors.visits))
    #expect(kept == Visits(sunk: [ids["c"]!: "c"], visiting: []))
    let restarted = Anchors(choices: anchors.choices)
    restarted.resume(kept)
    restarted.activatedApp = "c"
    passAgain(restarted, &world)
    #expect(world.minimized.isEmpty)
    #expect(restarted.visiting == ["c"])
}

// Swift only: the first time a visit ends the pass names the app and the one the owner focused, for
// the banner, and later trips to the Dock pass silently. The menu sees the app as down.
@Test func testSlotTilesFirstPutAwayIsTold() {
    var (anchors, world, ids) = leftOutWorld()
    for round in 0..<2 {
        anchors.activatedApp = "c"
        world.focused = ids["c"]
        passAgain(anchors, &world)
        #expect(!anchors.isDown("c"))
        world.focused = ids["a"]
        passAgain(anchors, &world)
        #expect(anchors.isDown("c"))
        #expect(anchors.justPutAway.map(\.app) == (round == 0 ? ["c"] : []))
        #expect(anchors.justPutAway.map(\.by) == (round == 0 ? ["a"] : []))
    }
    #expect(anchors.choices.toldPutAway == ["c"])
}

// Swift only: an app taken out of its slot but still listed as a cover, as Bitwarden was live, has
// no cover windows to ask about when it comes to the front, and raising it marks nothing, since each
// window brought back would bring the app to the front and ask again.
@Test func testSlotTilesUnanchoredCoverNotRaised() {
    var choices = Choices(slots: [.leftTop: ["a", "w"], .leftBottom: ["d"]], widths: deskWidths)
    choices.covers = ["w"]
    let anchors = Anchors(choices: choices)
    var world = TestWorld()
    world.add("a", Frame(x: 2000, y: 200, w: 800, h: 600))
    let w = world.add("w", Frame(x: 2200, y: 200, w: 800, h: 600))
    world.add("d", Frame(x: 2300, y: 200, w: 800, h: 600))
    world.focused = w
    world.pass(anchors)
    let i = world.windows.firstIndex { $0.id == w }!
    world.minimized.append(world.windows.remove(at: i))
    world.focused = nil
    world.clock += 1
    world.pass(anchors)
    #expect(anchors.coverWindows("w") == [w])
    anchors.choices.slots[.leftTop] = ["a"]
    #expect(anchors.coverWindows("w").isEmpty)
    anchors.raiseCover("w", minimized: [w])
    #expect(anchors.sunk.isEmpty)
}

// Swift only: anchoring an app already in another slot moves it there without unanchoring first. Its
// window goes to the new slot at the next pass, a cover stays a cover, the spot it was dragged to in
// the old slot is forgotten, and a full slot takes nothing.
@Test func testSlotTilesMoveAnchoredApp() {
    let (anchors, world0, ids) = tiled([.leftTop: ["a", "b"], .rightTop: ["r"], .rightBottom: ["x", "y", "z"]])
    var world = world0
    #expect(world.frame(ids["b"]!).x < 1382)
    anchors.choices.spots["b"] = Frame(x: 100, y: 100, w: 600, h: 400)
    #expect(anchors.add(.rightTop, "b"))
    #expect(anchors.slot(of: "b") == .rightTop)
    #expect(anchors.apps(.leftTop) == ["a"])
    #expect(anchors.apps(.rightTop) == ["r", "b"])
    #expect(anchors.choices.spots["b"] == nil)
    world.clock += 1
    world.pass(anchors)
    #expect(world.frame(ids["b"]!).x >= 3440 - 1792)
    #expect(!anchors.add(.rightBottom, "a"))
    #expect(anchors.slot(of: "a") == .leftTop)
    anchors.choices.covers = ["a"]
    #expect(anchors.add(.leftBottom, "a"))
    #expect(anchors.isCover("a"))
    #expect(anchors.slot(of: "a") == .leftBottom)
}

// Swift only: Command-Tab to a sunk app after Moorings restarted and settled brings it back.
@Test func testSlotTilesVisitAfterRestartSettles() throws {
    var (anchors, world, ids) = leftOutWorld()
    let kept = try JSONDecoder().decode(Visits.self, from: JSONEncoder().encode(anchors.visits))
    let choices = try JSONDecoder().decode(Choices.self, from: JSONEncoder().encode(anchors.choices))
    let restarted = Anchors(choices: choices)
    restarted.resume(kept)
    for _ in 0..<3 {
        passAgain(restarted, &world)
    }
    #expect(world.minimized.map(\.id) == [ids["c"]!])
    restarted.activatedApp = "c"
    passAgain(restarted, &world)
    #expect(world.minimized.isEmpty)
    #expect(restarted.visiting == ["c"])
}
