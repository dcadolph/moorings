import MooringsCore
import MooringsTesting
import Testing

@testable import MooringsEngine

// Swift only: anchoring an app of unknown size to a slot it does not fit tries its window in
// place, learns the size it keeps, puts it back, and moves no window of the slot before the owner
// answers.
@Test func testTryAnchorAsksBeforeMoving() {
    let rig = PassRig(slots: [.leftTop: ["iterm", "bw"], .leftBottom: ["vpn"]])
    rig.anchors.setWidths(Widths(left: 27, right: 35))
    let it = rig.windows.add(bundle: "iterm", frame: Frame(x: 2000, y: 200, w: 800, h: 600))
    let bw = rig.windows.add(bundle: "bw", frame: Frame(x: 2100, y: 200, w: 800, h: 600), minW: 600)
    rig.windows.add(bundle: "vpn", frame: Frame(x: 2200, y: 200, w: 800, h: 600))
    let wy = rig.windows.add(bundle: "wyze", frame: Frame(x: 2300, y: 200, w: 800, h: 900), minW: 788, minH: 816)
    for _ in 0..<4 {
        rig.passes.moor()
        rig.clock.advance(by: 1)
    }
    let start = rig.windows.frame(wy)
    let before = [rig.windows.frame(it), rig.windows.frame(bw)]
    let offer = rig.engine.tryAnchor("wyze", to: .leftTop)
    #expect(offer != nil)
    #expect(rig.anchors.choices.appSizes["wyze"] == Floor(w: 788, h: 816))
    #expect(rig.windows.frame(wy) == start)
    #expect([rig.windows.frame(it), rig.windows.frame(bw)] == before)
    #expect(rig.anchors.apps(.leftTop) == ["iterm", "bw"])
}

// Swift only: an app that fits gets no offer and may be anchored at once.
@Test func testTryAnchorFits() {
    let rig = PassRig(slots: [.leftTop: ["iterm"], .leftBottom: ["vpn"]])
    rig.windows.add(bundle: "iterm", frame: Frame(x: 2000, y: 200, w: 800, h: 600))
    rig.windows.add(bundle: "vpn", frame: Frame(x: 2200, y: 200, w: 800, h: 600))
    rig.windows.add(bundle: "notes", frame: Frame(x: 2300, y: 200, w: 800, h: 600))
    rig.passes.moor()
    #expect(rig.engine.tryAnchor("notes", to: .leftTop) == nil)
}

// Swift only: an anchored app that takes no more than 1051 x 816 is asked for that size once it has
// fallen short twice, and is not moved again.
@Test func testLargestSizeStopsRetries() {
    let rig = PassRig(.rightTop, slots: [.rightTop: ["wyze"]])
    rig.windows.add(bundle: "wyze", frame: Frame(x: 2000, y: 200, w: 900, h: 700), maxW: 1051, maxH: 816)
    for _ in 0..<6 {
        rig.passes.moor()
        rig.clock.advance(by: 1)
    }
    #expect(rig.anchors.choices.appMaxes["wyze"] == Floor(w: 1051, h: 816))
    let before = rig.moves.count
    for _ in 0..<4 {
        rig.passes.moor()
        rig.clock.advance(by: 1)
    }
    #expect(rig.moves.count == before)
}

// Swift only: the live trio on the right. Wyze keeps 1051 x 816 whatever it is asked, and Claude joins
// it in the right top. Anchoring VLC to the right bottom is asked about first, since the new row would
// leave Wyze no room. Anchored anyway, Wyze is minimized and no pin is taken as moved by hand.
@Test func testRightTrioNeverReleases() {
    let rig = PassRig(.rightTop, slots: [.rightTop: ["wyze"]])
    rig.anchors.choices.appSizes["wyze"] = Floor(w: 1051, h: 816)
    let wy = rig.windows.add(
        bundle: "wyze", frame: Frame(x: 2000, y: 200, w: 1051, h: 816), minW: 1051, minH: 816, maxW: 1051, maxH: 816)
    let cl = rig.windows.add(bundle: "claude", frame: Frame(x: 2100, y: 100, w: 1200, h: 900), minW: 600)
    let step = {
        for _ in 0..<8 {
            rig.passes.moor()
            rig.clock.advance(by: 0.5)
        }
    }
    step()
    rig.anchors.add(.rightTop, "claude")
    step()
    #expect(!rig.anchors.isReleased(cl) && !rig.anchors.isReleased(wy))
    rig.windows.add(bundle: "vlc", frame: Frame(x: 2200, y: 300, w: 800, h: 600), minW: 604)
    let offer = rig.engine.tryAnchor("vlc", to: .rightBottom)
    #expect(offer != nil)
    #expect(offer?.choices.contains { if case .move(.rightBottom, _, _) = $0 { true } else { false } } == false)
    #expect(offer?.crowds.contains("wyze") == true)
    #expect(offer?.question { $0 }.hasPrefix("vlc would leave wyze") == true)
    rig.anchors.add(.rightBottom, "vlc")
    step()
    #expect(!rig.anchors.isReleased(cl) && !rig.anchors.isReleased(wy))
}

// Swift only: the engine asks the platform which cover windows are minimized when the cover's app
// comes to the front, and the pass brings back one the owner sent to the Dock. Another app coming to
// the front asks nothing.
@Test func testActivatedBringsBackOwnerMinimizedCover() {
    let rig = PassRig(slots: [.leftTop: ["a", "w"], .leftBottom: ["d"]])
    rig.anchors.setWidths(Widths(left: 27, right: 35))
    rig.anchors.choices.covers = ["w"]
    rig.windows.add(bundle: "a", frame: Frame(x: 2000, y: 200, w: 800, h: 600))
    let w = rig.windows.add(bundle: "w", frame: Frame(x: 2100, y: 200, w: 800, h: 600), focus: true)
    rig.windows.add(bundle: "d", frame: Frame(x: 2200, y: 200, w: 800, h: 600))
    for _ in 0..<3 {
        rig.passes.moor()
        rig.clock.advance(by: 1)
    }
    rig.windows.minimize(w)
    rig.engine.activated("a")
    rig.clock.advance(by: 1)
    rig.passes.moor()
    #expect(rig.windows.isMinimized(w))
    rig.engine.activated("w")
    rig.clock.advance(by: 1)
    rig.passes.moor()
    #expect(!rig.windows.isMinimized(w))
}

// Swift only: the slot cycle steps from a tile to the slot's cover in the Dock, brings it back and
// focuses it, and the next step goes back to the first tile, which sends the cover down again.
@Test func testCycleSlotWindowsRaisesDownCover() {
    let rig = PassRig(slots: [.leftTop: ["a", "w"], .leftBottom: ["d"]])
    rig.anchors.setWidths(Widths(left: 27, right: 35))
    rig.anchors.choices.covers = ["w"]
    let a = rig.windows.add(bundle: "a", frame: Frame(x: 2000, y: 200, w: 800, h: 600))
    let w = rig.windows.add(bundle: "w", frame: Frame(x: 2100, y: 200, w: 800, h: 600), focus: true)
    rig.windows.add(bundle: "d", frame: Frame(x: 2200, y: 200, w: 800, h: 600))
    rig.passes.moor()
    rig.clock.advance(by: 1)
    rig.windows.raise(a)
    for _ in 0..<2 {
        rig.passes.moor()
        rig.clock.advance(by: 1)
    }
    #expect(rig.windows.isMinimized(w))
    #expect(rig.engine.organizer.run("cycle-slot-windows"))
    rig.clock.advance(by: 1)
    rig.passes.moor()
    #expect(!rig.windows.isMinimized(w))
    #expect(rig.windows.focusedID == w)
    #expect(rig.engine.organizer.run("cycle-slot-windows"))
    rig.clock.advance(by: 1)
    rig.passes.moor()
    #expect(rig.windows.focusedID == a)
    #expect(rig.windows.isMinimized(w))
}

// Swift only: the backward step from the first tile reaches the cover in the Dock, and a step
// between two tiles leaves the cover down.
@Test func testCycleSlotWindowsBackwardAndTileToTile() {
    let rig = PassRig(slots: [.leftTop: ["a", "b", "w"], .leftBottom: ["d"]])
    rig.anchors.setWidths(Widths(left: 40, right: 35))
    rig.anchors.choices.covers = ["w"]
    let a = rig.windows.add(bundle: "a", frame: Frame(x: 2000, y: 200, w: 800, h: 600))
    let b = rig.windows.add(bundle: "b", frame: Frame(x: 2050, y: 200, w: 800, h: 600))
    let w = rig.windows.add(bundle: "w", frame: Frame(x: 2100, y: 200, w: 800, h: 600), focus: true)
    rig.windows.add(bundle: "d", frame: Frame(x: 2200, y: 200, w: 800, h: 600))
    rig.passes.moor()
    rig.clock.advance(by: 1)
    rig.windows.raise(a)
    for _ in 0..<2 {
        rig.passes.moor()
        rig.clock.advance(by: 1)
    }
    #expect(rig.windows.isMinimized(w))
    #expect(rig.engine.organizer.run("cycle-slot-windows"))
    rig.clock.advance(by: 1)
    rig.passes.moor()
    #expect(rig.windows.focusedID == b)
    #expect(rig.windows.isMinimized(w))
    rig.windows.raise(a)
    rig.passes.moor()
    rig.clock.advance(by: 1)
    #expect(rig.engine.organizer.run("cycle-slot-windows-backward"))
    rig.clock.advance(by: 1)
    rig.passes.moor()
    #expect(rig.windows.focusedID == w)
    #expect(!rig.windows.isMinimized(w))
}

// Swift only: a cover window closed while in the Dock is not walked to before the next prune, so the
// cycle from the lone tile finds nothing to step to.
@Test func testCycleSlotWindowsSkipsClosedCover() {
    let rig = PassRig(slots: [.leftTop: ["a", "w"], .leftBottom: ["d"]])
    rig.anchors.setWidths(Widths(left: 27, right: 35))
    rig.anchors.choices.covers = ["w"]
    let a = rig.windows.add(bundle: "a", frame: Frame(x: 2000, y: 200, w: 800, h: 600))
    let w = rig.windows.add(bundle: "w", frame: Frame(x: 2100, y: 200, w: 800, h: 600), focus: true)
    rig.windows.add(bundle: "d", frame: Frame(x: 2200, y: 200, w: 800, h: 600))
    rig.passes.moor()
    rig.clock.advance(by: 1)
    rig.windows.raise(a)
    for _ in 0..<2 {
        rig.passes.moor()
        rig.clock.advance(by: 1)
    }
    #expect(rig.windows.isMinimized(w))
    rig.windows.close(w)
    #expect(!rig.engine.organizer.run("cycle-slot-windows"))
    #expect(rig.windows.focusedID == a)
}
