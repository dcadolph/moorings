import Foundation
import Testing

@testable import MooringsCore

// offerAnchors returns Anchors with iTerm and Bitwarden in the left top slot and Proton VPN below,
// at the owner's widths, with the known sizes given.
func offerAnchors(_ sizes: [String: Floor]) -> Anchors {
    var choices = Choices(slots: [.leftTop: ["iterm", "bw"], .leftBottom: ["vpn"]], widths: deskWidths)
    choices.appSizes = sizes
    return Anchors(choices: choices)
}

// Swift only: Wyze at 788 by 816 beside iTerm and Bitwarden offers both right slots, no Replace since
// it is too tall for the row, and Cover with its overhang. Move is preferred since Cover hangs over.
@Test func testFitOfferTooTall() {
    let anchors = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 788, h: 816)])
    let offer = anchors.offer("wyze", into: .leftTop, screen: wide, windows: [])
    #expect(offer?.choices.count == 3)
    #expect(offer?.choices.first == .move(.rightTop, frame: Frame(x: 3328, y: 25, w: 1792, h: 1415), pushes: []))
    #expect(offer?.choices.last == .cover(overhang: 109))
    #expect(offer?.preferred == 0)
    #expect(offer?.room == Floor(w: 462, h: 707))
    let name = { (b: String) in ["iterm": "iTerm", "bw": "Bitwarden", "wyze": "Wyze"][b] ?? b }
    #expect(offer?.headline(name) == "Wyze needs 788 x 816. Left top has 462 x 707 beside iTerm and Bitwarden.")
    #expect(offer.map { $0.title($0.choices[0], name) } == "Move to right top, 1792 x 1415")
    #expect(
        offer.map { $0.title($0.choices[2], name) }
            == "Cover left top, hanging 109 points past it. Minimize Wyze to see iTerm and Bitwarden behind it")
}

// Swift only: an app still listed as a cover is tiled when it is anchored, so one that fits gets no
// offer, whether its cover entry is stale or it covers another slot now.
@Test func testFitOfferTilesACover() {
    let anchors = offerAnchors(["bw": Floor(w: 600, h: 0), "sanctum": Floor(w: 300, h: 0)])
    anchors.choices.covers = ["sanctum"]
    #expect(!anchors.isCover("sanctum"))
    #expect(anchors.offer("sanctum", into: .leftTop, screen: wide, windows: []) == nil)
    anchors.choices.covers = ["bw"]
    #expect(anchors.isCover("bw"))
    #expect(anchors.offer("bw", into: .rightTop, screen: wide, windows: []) == nil)
}

// Swift only: replacing the slots keeps a cover only when it stays in the same slot, and clearing
// them leaves no cover behind.
@Test func testSetSlotsKeepsOnlyCoversInPlace() {
    let anchors = offerAnchors([:])
    anchors.choices.covers = ["iterm", "vpn", "gone"]
    anchors.setSlots([.leftTop: ["iterm"], .rightTop: ["vpn"]])
    #expect(anchors.choices.covers == ["iterm"])
    anchors.clearSlots()
    #expect(anchors.choices.covers.isEmpty)
}

// Swift only: an app that only misses on width offers Replace Bitwarden and not Replace iTerm, since
// 788 and 600 miss 1382 by 6, and Cover with no overhang is preferred.
@Test func testFitOfferReplace() {
    let anchors = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 788, h: 0)])
    let offer = anchors.offer("wyze", into: .leftTop, screen: wide, windows: [])
    let replaces = offer?.choices.compactMap { if case let .replace(out, sizes) = $0 { (out, sizes) } else { nil } }
    #expect(replaces?.map(\.0) == ["bw"])
    #expect(replaces?.first?.1.map(\.bundle) == ["iterm", "wyze"])
    #expect(replaces?.first?.1.map(\.size) == [594, 788])
    #expect(offer.map { $0.choices[$0.preferred] } == .cover(overhang: 0))
}

// Swift only: an app that fits gets no offer, and one with no known size gets none yet.
@Test func testFitOfferNone() {
    let anchors = offerAnchors(["bw": Floor(w: 600, h: 0), "small": Floor(w: 300, h: 0)])
    #expect(anchors.offer("small", into: .leftTop, screen: wide, windows: []) == nil)
    #expect(anchors.offer("unknown", into: .leftTop, screen: wide, windows: []) == nil)
}

// Swift only: each choice changes the slots as its title says.
@Test func testFitOfferResolve() {
    let sizes = ["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 788, h: 0)]
    var anchors = offerAnchors(sizes)
    var offer = anchors.offer("wyze", into: .leftTop, screen: wide, windows: [])!
    #expect(anchors.resolve(.replace("bw", sizes: []), offer))
    #expect(anchors.apps(.leftTop) == ["iterm", "wyze"] && anchors.slot(of: "bw") == nil)
    anchors = offerAnchors(sizes)
    offer = anchors.offer("wyze", into: .leftTop, screen: wide, windows: [])!
    #expect(anchors.resolve(.cover(overhang: 0), offer))
    #expect(anchors.apps(.leftTop) == ["iterm", "bw", "wyze"] && anchors.isCover("wyze"))
    anchors = offerAnchors(sizes)
    offer = anchors.offer("wyze", into: .leftTop, screen: wide, windows: [])!
    #expect(anchors.resolve(.move(.rightTop, frame: wide, pushes: []), offer))
    #expect(anchors.apps(.rightTop) == ["wyze"] && anchors.apps(.leftTop) == ["iterm", "bw"])
}

// windowAt returns a free window of bundle at frame on the host.
func windowAt(_ bundle: String, _ frame: Frame, id: Int = 50) -> WindowInfo {
    WindowInfo(id: WindowID(id), bundle: bundle, frame: frame, onHost: true, isMain: true)
}

// Swift only: an app that takes no more than 1051 x 816 is offered the right top at that size, and
// no Cover since it cannot cover the slot. A free window in the empty right side is named, since
// anchoring there moves it to the middle.
@Test func testFitOfferLargestAndPushes() {
    let anchors = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 788, h: 816)])
    anchors.choices.appMaxes["wyze"] = Floor(w: 1051, h: 816)
    let claude = windowAt("claude", Frame(x: 3328, y: 30, w: 1792, h: 1410))
    let middle = windowAt("notes", Frame(x: 1500, y: 30, w: 1000, h: 800), id: 51)
    let offer = anchors.offer("wyze", into: .leftTop, screen: wide, windows: [claude, middle])
    #expect(offer?.choices.first == .move(.rightTop, frame: Frame(x: 3328, y: 25, w: 1051, h: 816), pushes: ["claude"]))
    #expect(offer?.choices.contains { if case .cover = $0 { true } else { false } } == false)
    let name = { (b: String) in ["claude": "Claude", "wyze": "Wyze"][b] ?? b }
    #expect(offer.map { $0.title($0.choices[0], name) } == "Move to right top, 1051 x 816. Claude moves to the middle")
}

// Swift only: a largest size is learned only from the same shortfall on two moves in a row, never
// from one a few points short as a terminal snapping to its grid lands, and is dropped once a
// window is seen larger.
@Test func testLearnMax() {
    let anchors = offerAnchors([:])
    let id = WindowID(7)
    anchors.held[id] = "wyze"
    let asked = Frame(x: 3328, y: 25, w: 1792, h: 1410)
    anchors.learnMax(id, "wyze", asked, Frame(x: 3328, y: 25, w: 1782, h: 1400))
    anchors.learnMax(id, "wyze", asked, Frame(x: 3328, y: 25, w: 1782, h: 1400))
    #expect(anchors.choices.appMaxes["wyze"] == nil)
    let got = Frame(x: 3328, y: 25, w: 1051, h: 816)
    anchors.learnMax(id, "wyze", asked, got)
    #expect(anchors.choices.appMaxes["wyze"] == nil)
    anchors.learnMax(id, "wyze", asked, got)
    #expect(anchors.choices.appMaxes["wyze"] == Floor(w: 1051, h: 816))
    #expect(anchors.fit(id, asked, Edges(right: true, bottom: false)) == Frame(x: 4069, y: 25, w: 1051, h: 816))
    anchors.doubt(windowAt("wyze", Frame(x: 3328, y: 25, w: 1200, h: 800), id: 7))
    #expect(anchors.choices.appMaxes["wyze"] == Floor(w: 0, h: 816))
}
