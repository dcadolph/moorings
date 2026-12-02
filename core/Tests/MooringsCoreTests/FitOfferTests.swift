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
    #expect(offer?.choices.first == .move(.rightTop, frame: Frame(x: 3328, y: 25, w: 1792, h: 1415)))
    #expect(offer?.choices.last == .cover(overhang: 109))
    #expect(offer?.preferred == 0)
    #expect(offer?.room == Floor(w: 462, h: 707))
    let name = { (b: String) in ["iterm": "iTerm", "bw": "Bitwarden", "wyze": "Wyze"][b] ?? b }
    #expect(offer?.headline(name) == "Wyze needs 788 x 816. Left top has 462 x 707 beside iTerm and Bitwarden.")
    #expect(offer.map { $0.title($0.choices[0], name) } == "Move to right top, 1792 x 1415")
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
    #expect(anchors.resolve(.move(.rightTop, frame: wide), offer))
    #expect(anchors.apps(.rightTop) == ["wyze"] && anchors.apps(.leftTop) == ["iterm", "bw"])
}
