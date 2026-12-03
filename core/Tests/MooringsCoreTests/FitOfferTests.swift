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
// it is too tall for the row, Cover with its overhang, and Make room. Move is preferred since Cover
// hangs over.
@Test func testFitOfferTooTall() {
    let anchors = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 788, h: 816)])
    let offer = anchors.offer("wyze", into: .leftTop, screen: wide, windows: [])
    #expect(offer?.choices.count == 4)
    #expect(offer?.choices.first == .move(.rightTop, frame: Frame(x: 3328, y: 25, w: 1792, h: 1415), pushes: []))
    #expect(offer?.choices[2] == .cover(overhang: 109))
    #expect(offer?.choices.last == roomChoice(offer))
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

// roomChoice returns the Make room choice of offer, nil when it has none.
func roomChoice(_ offer: FitOffer?) -> FitChoice? {
    offer?.choices.first { if case .room = $0 { true } else { false } }
}

// roomOf returns the change of offer's Make room choice, nil when it has none.
func roomOf(_ offer: FitOffer?) -> RoomChange? {
    if case let .room(change) = roomChoice(offer) { change } else { nil }
}

// Swift only: an app that misses only on width is offered Make room at the narrowest whole percent
// that fits all three apps, with the strip and the middle in points, the row line left alone, and
// Cover stays preferred.
@Test func testFitOfferMakeRoom() {
    let anchors = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 788, h: 0)])
    let offer = anchors.offer("wyze", into: .leftTop, screen: wide, windows: [])
    #expect(
        roomOf(offer)
            == RoomChange(
                side: .left, width: 34, strip: 1740, stripWas: 1382, channel: 3379, was: 3737, top: nil, height: 707,
                otherHeight: 708))
    #expect(offer?.choices.last == roomChoice(offer))
    #expect(offer.map { $0.choices[$0.preferred] } == .cover(overhang: 0))
    let name = { (b: String) in b }
    #expect(
        offer.map { $0.title(roomChoice($0)!, name) }
            == "Make room: widen the left strip to 1740. The middle narrows from 3737 to 3379")
    #expect(anchors.widths == deskWidths && anchors.heights == Heights(left: 50, right: 50))
}

// Swift only: an app that misses only on height in a side with both rows is offered Make room that
// moves the row line to the first whole percent that fits, 58 for 816 points, and keeps the width.
// The bottom row moves the line up instead.
@Test func testFitOfferMakeRoomTaller() {
    let anchors = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 0, h: 816)])
    let offer = anchors.offer("wyze", into: .leftTop, screen: wide, windows: [])
    #expect(
        roomOf(offer)
            == RoomChange(
                side: .left, width: nil, strip: 1382, stripWas: 1382, channel: 3737, was: 3737, top: 58, height: 820,
                otherHeight: 595))
    let name = { (b: String) in b }
    #expect(
        offer.map { $0.title(roomChoice($0)!, name) } == "Make room: make left top 820 tall. Left bottom shrinks to 595"
    )
    let below = anchors.offer("wyze", into: .leftBottom, screen: wide, windows: [])
    #expect(roomOf(below)?.top == 42 && roomOf(below)?.width == nil)
    #expect(
        below.map { $0.title(roomChoice($0)!, name) } == "Make room: make left bottom 821 tall. Left top shrinks to 594"
    )
    #expect(anchors.heights == Heights(left: 50, right: 50))
}

// Swift only: an app that misses on width and height gets both in one Make room, each the least
// that fits.
@Test func testFitOfferMakeRoomBoth() {
    let anchors = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 788, h: 816)])
    let offer = anchors.offer("wyze", into: .leftTop, screen: wide, windows: [])
    #expect(
        roomOf(offer)
            == RoomChange(
                side: .left, width: 34, strip: 1740, stripWas: 1382, channel: 3379, was: 3737, top: 58, height: 820,
                otherHeight: 595))
    let name = { (b: String) in b }
    #expect(
        offer.map { $0.title(roomChoice($0)!, name) }
            == "Make room: widen the left strip to 1740 and make left top 820 tall. "
            + "The middle narrows from 3737 to 3379 and left bottom shrinks to 595")
}

// Swift only: no Make room moves the row line when the other row's app would no longer fit, and one
// does when it still would.
@Test func testFitOfferMakeRoomCrowded() {
    let crowded = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 0, h: 816), "vpn": Floor(w: 0, h: 600)])
    #expect(roomChoice(crowded.offer("wyze", into: .leftTop, screen: wide, windows: [])) == nil)
    let room = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 0, h: 816), "vpn": Floor(w: 0, h: 595)])
    #expect(roomOf(room.offer("wyze", into: .leftTop, screen: wide, windows: []))?.top == 58)
}

// Swift only: no Make room when no width short of the narrowest channel fits, when the side has one
// row and only height misses, or on a normal display when only width misses, since its widths are
// fixed. A normal display may still move the row line.
@Test func testFitOfferMakeRoomNone() {
    let huge = offerAnchors(["bw": Floor(w: 600, h: 0), "big": Floor(w: 2000, h: 0)])
    #expect(roomChoice(huge.offer("big", into: .leftTop, screen: wide, windows: [])) == nil)
    var one = Choices(slots: [.leftTop: ["iterm", "bw"]], widths: deskWidths)
    one.appSizes = ["bw": Floor(w: 600, h: 0), "tall": Floor(w: 0, h: 1500)]
    #expect(roomChoice(Anchors(choices: one).offer("tall", into: .leftTop, screen: wide, windows: [])) == nil)
    let normal = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 788, h: 0)])
    normal.hostIsUltrawide = false
    #expect(roomChoice(normal.offer("wyze", into: .leftTop, screen: wide, windows: [])) == nil)
    let tall = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 0, h: 816)])
    tall.hostIsUltrawide = false
    #expect(roomOf(tall.offer("wyze", into: .leftTop, screen: wide, windows: []))?.width == nil)
}

// Swift only: Make room saves the wider strip and the moved row line and anchors the app, which then
// fits with no offer.
@Test func testFitOfferMakeRoomResolve() {
    let anchors = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 788, h: 816)])
    let offer = anchors.offer("wyze", into: .leftTop, screen: wide, windows: [])!
    #expect(anchors.resolve(roomChoice(offer)!, offer))
    #expect(anchors.widths == Widths(left: 34, right: 35))
    #expect(anchors.heights == Heights(left: 58, right: 50))
    #expect(anchors.apps(.leftTop) == ["iterm", "bw", "wyze"])
    #expect(anchors.offer("wyze", into: .leftTop, screen: wide, windows: []) == nil)
}

// Swift only: an app that cannot cover the slot and fits no other slot defaults to Make room, never
// to Replace, which would unanchor an app. Wyze at 1051 x 816 joins Claude and Bitwarden in a right
// top that has the right side to itself.
@Test func testFitOfferPrefersMakeRoomOverReplace() {
    var choices = Choices(
        slots: [
            .leftTop: ["iterm", "sanctum", "safari"], .leftBottom: ["vpn", "finder"], .rightTop: ["claude", "bw"],
        ], widths: deskWidths)
    choices.appSizes = [
        "claude": Floor(w: 600, h: 0), "bw": Floor(w: 600, h: 0), "safari": Floor(w: 574, h: 0),
        "sanctum": Floor(w: 640, h: 0), "wyze": Floor(w: 1051, h: 816),
    ]
    choices.appMaxes = ["wyze": Floor(w: 1051, h: 816)]
    let anchors = Anchors(choices: choices)
    let offer = anchors.offer("wyze", into: .rightTop, screen: wide, windows: [])
    #expect(offer.map { $0.choices[$0.preferred] } == roomChoice(offer))
    #expect(offer?.choices.contains { if case .replace = $0 { true } else { false } } == true)
}

// Swift only: the owner's 12:25 case. With the left strip at 30 percent, Sanctum covering left top
// and Finder below, Wyze at 1051 x 816 fits the width but not the 707 points of height, so Make room
// moves the row line to 58 percent and Finder keeps 595.
@Test func testFitOfferMakeRoomOwnerCase() {
    var choices = Choices(
        slots: [.leftTop: ["sanctum"], .leftBottom: ["finder"], .rightTop: ["claude", "bw"]],
        widths: Widths(left: 30, right: 44))
    choices.covers = ["sanctum"]
    choices.appSizes = ["claude": Floor(w: 600, h: 0), "bw": Floor(w: 600, h: 0), "wyze": Floor(w: 1051, h: 816)]
    choices.appMaxes = ["wyze": Floor(w: 1051, h: 816)]
    let anchors = Anchors(choices: choices)
    let offer = anchors.offer("wyze", into: .leftTop, screen: wide, windows: [])
    #expect(roomOf(offer)?.width == nil && roomOf(offer)?.top == 58)
    #expect(roomOf(offer)?.height == 820 && roomOf(offer)?.otherHeight == 595)
}

// Swift only: a row line move never leaves the other row under the minimum tile height, even when
// the other row's apps have no known height. Proton VPN has none here, so 1200 points for Wyze, which
// would leave it 213, gets no Make room, and 1000, which leaves it 411, does.
@Test func testFitOfferMakeRoomKeepsTileFloor() {
    let short = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 0, h: 1200)])
    #expect(roomChoice(short.offer("wyze", into: .leftTop, screen: wide, windows: [])) == nil)
    let room = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 0, h: 1000)])
    #expect(roomOf(room.offer("wyze", into: .leftTop, screen: wide, windows: []))?.otherHeight == 411)
}

// ownerLayout returns Anchors in the owner's 14:53 layout: the left strip at left percent with Sanctum
// covering left top and Finder below, Claude in right top, and Wyze at 1051 x 816, with the known
// widths given beside Wyze's.
func ownerLayout(left: Double = 30, _ widths: [String: Double]) -> Anchors {
    var choices = Choices(
        slots: [.leftTop: ["sanctum"], .leftBottom: ["finder"], .rightTop: ["claude"]],
        widths: Widths(left: left, right: 44))
    choices.covers = ["sanctum"]
    choices.appSizes = widths.mapValues { Floor(w: $0, h: 0) }
    choices.appSizes["wyze"] = Floor(w: 1051, h: 816)
    choices.appMaxes = ["wyze": Floor(w: 1051, h: 816)]
    return Anchors(choices: choices)
}

// roomChoices returns every Make room choice of offer in order.
func roomChoices(_ offer: FitOffer?) -> [RoomChange] {
    offer?.choices.compactMap { if case let .room(change) = $0 { change } else { nil } } ?? []
}

// Swift only: when Make room only moves the row line and every app of the side has a known width, a
// second Make room also narrows the strip to the narrowest whole percent Wyze still fits, 21 percent
// or 1075 points, giving the middle the rest. It is never the default.
@Test func testFitOfferMakeRoomNarrows() {
    let anchors = ownerLayout(["sanctum": 640, "finder": 546])
    let offer = anchors.offer("wyze", into: .leftTop, screen: wide, windows: [])
    let rooms = roomChoices(offer)
    #expect(rooms.count == 2)
    #expect(
        rooms.last
            == RoomChange(
                side: .left, width: 21, strip: 1075, stripWas: 1536, channel: 1792, was: 1331, top: 58, height: 820,
                otherHeight: 595))
    #expect(offer.map { $0.choices[$0.preferred] } != .room(rooms[1]))
    let name = { (b: String) in b }
    #expect(
        offer.map { $0.title(.room(rooms[1]), name) }
            == "Make room: narrow the left strip from 1536 to 1075 and make left top 820 tall. "
            + "The middle grows from 1331 to 1792 and left bottom shrinks to 595")
    #expect(anchors.widths == Widths(left: 30, right: 44) && anchors.heights == Heights(left: 50, right: 50))
}

// Swift only: no narrower strip when an app of the side has no known width, Finder here, when the
// middle would gain under 5 percent, from a 24 percent strip to 21, or on a normal display.
@Test func testFitOfferMakeRoomNarrowsNone() {
    #expect(
        roomChoices(ownerLayout(["sanctum": 640]).offer("wyze", into: .leftTop, screen: wide, windows: [])).count == 1)
    let small = ownerLayout(left: 24, ["sanctum": 640, "finder": 546])
    #expect(roomChoices(small.offer("wyze", into: .leftTop, screen: wide, windows: [])).count == 1)
    let normal = ownerLayout(["sanctum": 640, "finder": 546])
    normal.hostIsUltrawide = false
    #expect(roomChoices(normal.offer("wyze", into: .leftTop, screen: wide, windows: [])).count == 1)
}

// Swift only: the narrower Make room saves both the row line and the narrower strip, and Wyze then
// fits with no offer.
@Test func testFitOfferMakeRoomNarrowsResolve() {
    let anchors = ownerLayout(["sanctum": 640, "finder": 546])
    let offer = anchors.offer("wyze", into: .leftTop, screen: wide, windows: [])!
    #expect(anchors.resolve(.room(roomChoices(offer)[1]), offer))
    #expect(anchors.widths == Widths(left: 21, right: 44) && anchors.heights == Heights(left: 58, right: 50))
    #expect(anchors.apps(.leftTop) == ["sanctum", "wyze"])
    #expect(anchors.offer("wyze", into: .leftTop, screen: wide, windows: []) == nil)
}

// Swift only: Return picks a Make room that only moves the row line and leaves it between 40 and 60
// percent ahead of Move, in the top row and the bottom row, and the owner's case. A row move past 60,
// or one that also widens, leaves Move the default.
@Test func testFitOfferPrefersSmallMakeRoom() {
    let anchors = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 0, h: 816)])
    for key in [SlotKey.leftTop, .leftBottom] {
        let offer = anchors.offer("wyze", into: key, screen: wide, windows: [])
        #expect(offer.map { $0.choices[$0.preferred] } == roomChoice(offer))
        #expect(offer?.choices.contains { if case .move = $0 { true } else { false } } == true)
    }
    let owner = ownerLayout(["sanctum": 640, "finder": 546])
    let picked = owner.offer("wyze", into: .leftTop, screen: wide, windows: [])
    #expect(picked.map { $0.choices[$0.preferred] } == .room(roomChoices(picked)[0]))
    let tall = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 0, h: 900)])
    let far = tall.offer("wyze", into: .leftTop, screen: wide, windows: [])
    #expect(roomOf(far)?.top == 64)
    #expect(far.map { if case .move = $0.choices[$0.preferred] { true } else { false } } == true)
    let both = offerAnchors(["bw": Floor(w: 600, h: 0), "wyze": Floor(w: 788, h: 816)])
    let wider = both.offer("wyze", into: .leftTop, screen: wide, windows: [])
    #expect(wider.map { if case .move = $0.choices[$0.preferred] { true } else { false } } == true)
}
