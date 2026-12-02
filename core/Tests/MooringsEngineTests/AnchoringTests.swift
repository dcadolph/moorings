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
