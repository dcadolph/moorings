import Foundation

// PinPlacement records where a pin was last put: the frame it was given, where it ended up, and when.
struct PinPlacement: Equatable {
    // target is the frame the pin was given.
    var target: Frame
    // at is the frame the pin ended up at.
    var at: Frame
    // t is when the pin was put there.
    var t: Double
}

// ZoomSpot is a window's green button as of the last pass.
struct ZoomSpot: Equatable {
    // frame is the window's frame when the rect was taken.
    var frame: Frame
    // rect is the green button rect, nil when the window reported none.
    var rect: Frame?
    // free reports whether the window is free rather than pinned.
    var free: Bool
}

// ZoomFill records a green button fill: where it put the window and where the window was before.
struct ZoomFill: Equatable {
    // at is the frame the fill left the window at.
    var at: Frame
    // from is the frame the window had just before the fill.
    var from: Frame
}

// Floor is the smallest size a window, or an app's windows, was seen to keep.
public struct Floor: Codable, Equatable, Sendable {
    // w is the smallest width, zero when none was learned.
    public var w: Double
    // h is the smallest height, zero when none was learned.
    public var h: Double

    // init makes a floor of w by h.
    public init(w: Double, h: Double) {
        self.w = w
        self.h = h
    }
}

// ZoomAction is what a click on a green button does.
public enum ZoomAction: Equatable, Sendable {
    // lift lifts the pin over its strip and the channel.
    case lift(WindowID)
    // lower puts a lifted pin back in its slot.
    case lower(WindowID)
    // remoor puts a released pin back in its slot.
    case remoor(WindowID)
    // fill fills the channel with a free window.
    case fill(WindowID)
    // restore puts a free window back where it was before its last fill.
    case restore(WindowID)
}

// Anchors gains lifting pins, releasing pins the owner moves, learning sizes windows keep, the
// green button and native fullscreen.
extension Anchors {
    // releaseGrace is how many seconds after a move a pin may settle on its own before a change is
    // taken as the owner moving it.
    static let releaseGrace = 2.0
    // capMargin is how many points short of a move a window must land on an axis for the shortfall to
    // count as the app's largest size, past what a window snapping to its character grid falls short.
    static let capMargin = 48.0
    // tilingSlack is how far in points an edge may sit from a native tiling cell and still be on it,
    // past the margins tiled windows keep when the system adds them.
    static let tilingSlack = 16.0
    // shortcutKeys lists the keys whose hold marks a move as the owner's. Command alone is left out,
    // since Command-Tab and app commands bring apps forward, and an app coming forward may shift its
    // own window, which is drift and not a move.
    static let shortcutKeys: Modifiers = [.control, .option, .function, .rightControl, .rightOption]
    // pendingSeconds is how long a window leaving fullscreen waits for its fill.
    static let pendingSeconds = 5.0

    // fit grows frame to the smallest size the window with id is known to keep. The edges named in
    // anchor stay put.
    func fit(_ id: WindowID, _ frame: Frame, _ anchor: Edges) -> Frame {
        let f = capped(id, frame, anchor)
        guard let fl = floors[id] else { return f }
        return raised(f, fl, anchor)
    }

    // raised grows frame to the floor fl on each axis it falls short, from the edge anchor holds.
    func raised(_ frame: Frame, _ fl: Floor, _ anchor: Edges) -> Frame {
        var f = frame
        if fl.w > f.w {
            if anchor.right {
                f.x += f.w - fl.w
            }
            f.w = fl.w
        }
        if fl.h > f.h {
            if anchor.bottom {
                f.y += f.h - fl.h
            }
            f.h = fl.h
        }
        return f
    }

    // capped shrinks frame to the largest size the app holding id was seen to take, on each axis it
    // is over, toward the edge anchor holds.
    func capped(_ id: WindowID, _ frame: Frame, _ anchor: Edges) -> Frame {
        guard let bundle = held[id], let cap = choices.appMaxes[bundle] else { return frame }
        var f = frame
        if cap.w > 0, f.w > cap.w {
            if anchor.right {
                f.x += f.w - cap.w
            }
            f.w = cap.w
        }
        if cap.h > 0, f.h > cap.h {
            if anchor.bottom {
                f.y += f.h - cap.h
            }
            f.h = cap.h
        }
        return f
    }

    // learnMax learns the largest size of bundle from window id asked for frame that took only got: each
    // axis it fell short on by more than capMargin, which a window snapping to its character grid
    // never does, once the same shortfall shows on two moves in a row.
    func learnMax(_ id: WindowID, _ bundle: String, _ frame: Frame, _ got: Frame) {
        let short = got.w < frame.w - Self.capMargin || got.h < frame.h - Self.capMargin
        let prior = shortfall[id]
        shortfall[id] = short ? (frame, got) : nil
        guard short, let prior, Actions.near(prior.asked, frame, tolerance: Self.tolerance),
            Actions.near(prior.got, got, tolerance: Self.tolerance)
        else { return }
        let known = choices.appMaxes[bundle] ?? Floor(w: 0, h: 0)
        var next = known
        if got.w < frame.w - Self.capMargin {
            next.w = got.w
        }
        if got.h < frame.h - Self.capMargin {
            next.h = got.h
        }
        guard next != known else { return }
        choices.appMaxes[bundle] = next
        sizesChanged = true
    }

    // doubt lowers the floor of w on each axis w is seen smaller than it, since w just showed it can
    // be that small. This undoes a size read while an app was still resizing itself. It also drops a
    // largest size w is seen over, since w just showed it can be that large.
    func doubt(_ w: WindowInfo) {
        if let bundle = held[w.id], var cap = choices.appMaxes[bundle] {
            let before = cap
            if cap.w > 0, w.frame.w > cap.w + Self.tolerance {
                cap.w = 0
            }
            if cap.h > 0, w.frame.h > cap.h + Self.tolerance {
                cap.h = 0
            }
            if cap != before {
                choices.appMaxes[bundle] = cap.w == 0 && cap.h == 0 ? nil : cap
                sizesChanged = true
            }
        }
        guard var fl = floors[w.id] else { return }
        if w.frame.w < fl.w - Self.tolerance {
            fl.w = w.frame.w
        }
        if w.frame.h < fl.h - Self.tolerance {
            fl.h = w.frame.h
        }
        floors[w.id] = fl
        if let bundle = held[w.id], let known = choices.appSizes[bundle],
            fl.w < known.w - Self.tolerance || fl.h < known.h - Self.tolerance
        {
            choices.appSizes[bundle] = Floor(w: min(known.w, fl.w), h: min(known.h, fl.h))
            sizesChanged = true
        }
    }

    // modifiersChanged takes the modifier keys held now, so a pin a keyboard shortcut moves, which
    // holds no mouse button, is released rather than put back as drift.
    public func modifiersChanged(_ held: Modifiers) {
        shortcutHeld = !held.isDisjoint(with: Self.shortcutKeys)
        if shortcutHeld {
            shortcutPressed = true
        }
    }

    // tilingCell returns the native tiling cell frame f sits on in one of areas, each edge within
    // tilingSlack: the whole area, a half or a quarter. It returns nil when f is on none.
    static func tilingCell(_ f: Frame, _ areas: [Frame]) -> Frame? {
        for a in areas {
            let (hw, hh) = (a.w / 2, a.h / 2)
            let xs = [(a.x, a.w), (a.x, hw), (a.x + hw, a.w - hw)]
            let ys = [(a.y, a.h), (a.y, hh), (a.y + hh, a.h - hh)]
            for (x, w) in xs {
                for (y, h) in ys {
                    let c = Frame(x: x, y: y, w: w, h: h)
                    if abs(f.x - c.x) <= tilingSlack, abs(f.y - c.y) <= tilingSlack,
                        abs(f.x + f.w - c.x - c.w) <= tilingSlack, abs(f.y + f.h - c.y - c.h) <= tilingSlack
                    {
                        return c
                    }
                }
            }
        }
        return nil
    }

    // tiledByHand reports whether frame f landed on a native tiling cell that from was not on, as the
    // system's tiling shortcuts and menu put a window.
    func tiledByHand(_ f: Frame, from: Frame) -> Bool {
        guard let cell = Self.tilingCell(f, tilingAreas) else { return false }
        return Self.tilingCell(from, tilingAreas) != cell
    }

    // dragged notes that the pointer traveled with a button down, so the next pass that acts may
    // release a pin found off its place.
    public func dragged() {
        pointerDragged = true
    }

    // learn raises the saved size of bundle to floor on each axis floor is larger, and marks the
    // sizes changed when it does.
    public func learn(_ bundle: String, _ floor: Floor) {
        let known = choices.appSizes[bundle] ?? Floor(w: 0, h: 0)
        let next = Floor(w: max(known.w, floor.w), h: max(known.h, floor.h))
        guard next != known else { return }
        choices.appSizes[bundle] = next
        sizesChanged = true
    }

    // takeSizesChanged reports whether an app's learned size or a visit spot changed since it last
    // ran, and clears the mark, so the caller saves the choices once per change.
    public func takeSizesChanged() -> Bool {
        defer { sizesChanged = false }
        return sizesChanged
    }

    // cap keeps the floor of the free window with id inside channel ch, so no floor holds it past
    // the channel.
    func cap(_ id: WindowID, _ ch: Frame) {
        guard var fl = floors[id] else { return }
        fl.w = min(fl.w, ch.w)
        fl.h = min(fl.h, ch.h)
        floors[id] = fl
    }

    // measure records the widest floor among the pinned windows on each side. On an ultrawide a side
    // keeps the floor it had while the app that set it is still anchored there with no window, so
    // its strip does not shrink when the app quits.
    func measure(_ windows: [WindowInfo], _ pins: [Pin]) {
        var mins: [Side: Double] = [:]
        var by: [Side: String] = [:]
        for w in windows {
            guard let pin = pins.first(where: { $0.bundle == w.bundle }), let fl = floors[w.id],
                fl.w > (mins[pin.slot.side] ?? 0)
            else { continue }
            mins[pin.slot.side] = fl.w
            by[pin.slot.side] = w.bundle
        }
        for side in [Side.left, .right] where hostIsUltrawide && mins[side] == nil {
            guard let bundle = minBy[side], let points = minPoints[side],
                pins.contains(where: { $0.bundle == bundle && $0.slot.side == side }),
                !windows.contains(where: { $0.bundle == bundle })
            else { continue }
            mins[side] = points
            by[side] = bundle
        }
        minPoints = mins
        minBy = by
    }

    // minWidth returns the widest size a pin on side is known to keep, zero when none.
    public func minWidth(_ side: Side) -> Double {
        minPoints[side] ?? 0
    }

    // landed takes the frame a window ended up at after move. When the window kept a larger size
    // than it was given, the size is learned and a move that lines its anchored edges up with the
    // target is returned.
    public func landed(_ move: Move, got: Frame) -> Move? {
        guard !move.exitFullScreen else { return nil }
        var at = got
        defer {
            if var p = placed[move.id], Actions.near(p.target, move.target, tolerance: Self.tolerance) {
                p.at = at
                placed[move.id] = p
            }
        }
        if let bundle = held[move.id] {
            learnMax(move.id, bundle, move.frame, got)
        }
        if got.w <= move.frame.w + Self.tolerance && got.h <= move.frame.h + Self.tolerance {
            return nil
        }
        // Only an axis the window refused is learned, so a slot's own size never becomes a minimum.
        let prior = floors[move.id]
        let learned = Floor(
            w: got.w > move.frame.w + Self.tolerance ? got.w : prior?.w ?? 0,
            h: got.h > move.frame.h + Self.tolerance ? got.h : prior?.h ?? 0)
        floors[move.id] = learned
        if let bundle = held[move.id] {
            learn(bundle, learned)
        }
        let want = fit(move.id, move.target, move.anchor)
        if Actions.near(got, want, tolerance: Self.tolerance) {
            return nil
        }
        at = want
        return Move(id: move.id, frame: want, target: move.target, anchor: move.anchor)
    }

    // unread forgets where move put a pin when its frame could not be read back, so the next pass
    // places it again rather than releasing it against a frame that was never confirmed.
    public func unread(_ move: Move) {
        if let p = placed[move.id], Actions.near(p.target, move.target, tolerance: Self.tolerance) {
            placed[move.id] = nil
        }
    }

    // cacheZoom keeps the green button rect of w as it will sit with w at frame.
    func cacheZoom(_ w: WindowInfo, _ frame: Frame, free: Bool) {
        let rect = w.zoomRect.map {
            Frame(x: $0.x + frame.x - w.frame.x, y: $0.y + frame.y - w.frame.y, w: $0.w, h: $0.h)
        }
        zoom[w.id] = ZoomSpot(frame: frame, rect: rect, free: free)
    }

    // moorPin places pinned window w at target, or releases it when the owner has moved it since
    // moorings last left it. A pin on the frame moorings last asked for is where moorings put it, even
    // when the read-back caught it partway through its own animation. A released pin given a bound is
    // kept off the far side of it, so a holder moved by hand never covers the other strip.
    func moorPin(_ w: WindowInfo, _ target: Frame, _ anchor: Edges, bound: Frame? = nil) -> Move? {
        var last = placed[w.id]
        if let p = last,
            Actions.near(w.frame, p.target, tolerance: Self.tolerance)
                || Actions.near(w.frame, fit(w.id, p.target, anchor), tolerance: Self.tolerance)
        {
            last?.at = w.frame
            placed[w.id]?.at = w.frame
        }
        if let last, now - last.t > Self.releaseGrace,
            !Actions.near(w.frame, last.at, tolerance: Self.tolerance), !released.contains(w.id),
            handMoved || tiledByHand(w.frame, from: last.at)
        {
            released.insert(w.id)
            lifted.remove(w.id)
            justReleased.append(w.id)
        }
        if released.contains(w.id) {
            guard let bound else {
                cacheZoom(w, w.frame, free: false)
                return nil
            }
            return fence(w, anchor.right ? .right : .left, bound)
        }
        let move = place(w, target, anchor)
        let at = move?.frame ?? w.frame
        if last == nil || !Actions.near(last!.at, at, tolerance: Self.tolerance)
            || !Actions.near(last!.target, target, tolerance: Self.tolerance)
        {
            placed[w.id] = PinPlacement(target: target, at: at, t: now)
        }
        cacheZoom(w, at, free: false)
        return move
    }

    // fence moves released pin w on side back off the far side of bound, or returns nil when it is
    // already clear. The edge facing the other side is the one kept when w will not shrink, so the
    // floor it keeps grows away from the other strip and the next pass finds nothing to move.
    func fence(_ w: WindowInfo, _ side: Side, _ bound: Frame) -> Move? {
        let fenced = Geometry.fence(w.frame, side, bound)
        let anchor = Edges(right: side == .left)
        let want = fit(w.id, fenced, anchor)
        if Actions.near(want, w.frame, tolerance: Self.tolerance) {
            cacheZoom(w, w.frame, free: false)
            return nil
        }
        cacheZoom(w, want, free: false)
        return Move(id: w.id, frame: want, target: fenced, anchor: anchor)
    }

    // leaveFullScreen asks fullscreen window w to leave native fullscreen, once per pendingSeconds.
    func leaveFullScreen(_ w: WindowInfo) -> Move? {
        if let started = pendingFill[w.id], now - started <= Self.pendingSeconds {
            return nil
        }
        pendingFill[w.id] = now
        return Move(id: w.id, frame: w.frame, exitFullScreen: true)
    }

    // isLifted reports whether the pin with id is lifted.
    public func isLifted(_ id: WindowID) -> Bool {
        lifted.contains(id)
    }

    // isReleased reports whether moorings let the pin with id go after the owner moved it.
    public func isReleased(_ id: WindowID) -> Bool {
        released.contains(id)
    }

    // target returns the frame moorings last gave the pin with id, or nil.
    public func target(_ id: WindowID) -> Frame? {
        placed[id]?.target
    }

    // readBack returns the frame the pin with id was read back at after moorings last placed it, or nil.
    public func readBack(_ id: WindowID) -> Frame? {
        placed[id]?.at
    }

    // toggleLift lifts pinned window w over its strip and the channel, or lowers it back into its
    // slot, and reports whether w is a pin.
    @discardableResult
    public func toggleLift(_ w: WindowInfo) -> Bool {
        guard pinned(w) else { return false }
        toggleLift(id: w.id)
        return true
    }

    // toggleLift lifts or lowers the pin with id.
    public func toggleLift(id: WindowID) {
        if lifted.remove(id) == nil {
            lifted.insert(id)
        }
        released.remove(id)
        placed[id] = nil
    }

    // remoor puts a released or lifted pin back in its slot on the next pass.
    public func remoor(_ id: WindowID) {
        lifted.remove(id)
        released.remove(id)
        placed[id] = nil
    }

    // screensChanged forgets where pins were placed, so pins a display change moved are re-moored
    // rather than released.
    public func screensChanged() {
        placed = [:]
    }

    // save records w's frame once, before Fill, Tidy or a window action first moves it, adds it to
    // the window's history on every move, and notes when it moved.
    public func save(_ w: WindowInfo) {
        history.record(w.id, from: w.frame)
        savedAt[w.id] = now
        if saved[w.id] == nil {
            saved[w.id] = w.frame
        }
        clamped[w.id] = nil
    }

    // savedFrame returns the frame the window with id had before moorings first moved it, nil when
    // there is none, and keeps it.
    public func savedFrame(_ id: WindowID) -> Frame? {
        saved[id]
    }

    // restore returns the frame the window with id had before moorings first moved it, and forgets
    // it, or nil when there is none.
    public func restore(_ id: WindowID) -> Frame? {
        guard let f = saved.removeValue(forKey: id) else { return nil }
        clamped[id] = nil
        return f
    }

    // canUndo reports whether a fill, tidy or window action has moved anything since the last undo.
    public var canUndo: Bool { !saved.isEmpty }

    // undo returns where every window a fill, tidy or window action moved was before its first move,
    // and forgets them all.
    public func undo() -> [WindowID: Frame] {
        let out = saved
        saved = [:]
        clamped = clamped.filter { out[$0.key] == nil }
        return out
    }

    // markFilled records that a green button click filled the channel with the window with id, moving
    // it from from to frame.
    public func markFilled(_ id: WindowID, _ frame: Frame, from: Frame) {
        filled[id] = ZoomFill(at: frame, from: from)
    }

    // unfill returns the frame the window with id had just before its last green button fill, and
    // forgets the fill, or nil when there is none. A saved frame equal to it is forgotten too, since
    // the window is back where moorings first found it.
    public func unfill(_ id: WindowID) -> Frame? {
        guard let f = filled.removeValue(forKey: id) else { return nil }
        if let s = saved[id], Actions.near(s, f.from, tolerance: Self.tolerance) {
            saved[id] = nil
            clamped[id] = nil
        }
        return f.from
    }

    // covered reports whether a window in front of the window with id holds point p, so a click
    // there belongs to that window. front lists the on-screen windows front-most first.
    public static func covered(_ id: WindowID, _ p: Point, front: [(id: WindowID, frame: Frame)]) -> Bool {
        for w in front {
            if w.id == id {
                return false
            }
            if inside(p, w.frame) {
                return true
            }
        }
        return false
    }

    // inside reports whether point p lies in rect r.
    static func inside(_ p: Point, _ r: Frame) -> Bool {
        p.x >= r.x && p.x < r.x + r.w && p.y >= r.y && p.y < r.y + r.h
    }

    // zoomClick returns what a click at p on a green button does, or nil when the click is not on a
    // button moorings handles and passes on. A window covering the button keeps its click, and so
    // does an Option-click on a free window, which macOS treats as zoom.
    public func zoomClick(_ p: Point, option: Bool, front: [(id: WindowID, frame: Frame)]) -> ZoomAction? {
        guard !choices.paused else { return nil }
        let free = choices.fullscreenFills && !option
        for (id, c) in zoom.sorted(by: { $0.key < $1.key }) {
            guard let r = c.rect, free || !c.free, Self.inside(p, r), !Self.covered(id, p, front: front) else {
                continue
            }
            if c.free {
                if let f = filled[id], Actions.near(c.frame, f.at, tolerance: Self.tolerance) {
                    return .restore(id)
                }
                return .fill(id)
            }
            if released.contains(id) {
                return .remoor(id)
            }
            return lifted.contains(id) ? .lower(id) : .lift(id)
        }
        return nil
    }

    // zoomMiss describes a press at p that zoomClick passed on although it landed on a cached green
    // button or in the top bar of a pinned window, so a press macOS handles instead can be traced. It
    // is nil for a press anywhere else.
    public func zoomMiss(_ p: Point, option: Bool, front: [(id: WindowID, frame: Frame)]) -> String? {
        for (id, c) in zoom.sorted(by: { $0.key < $1.key }) {
            let bar = Frame(x: c.frame.x, y: c.frame.y, w: c.frame.w, h: Self.zoomBar)
            let onButton = c.rect.map { Self.inside(p, $0) } ?? false
            guard onButton || (!c.free && Self.inside(p, bar)) else { continue }
            let rect = c.rect.map { "\($0)" } ?? "none"
            return "window \(id) free=\(c.free) onButton=\(onButton) covered=\(Self.covered(id, p, front: front)) "
                + "paused=\(choices.paused) option=\(option) rect=\(rect) frame=\(c.frame)"
        }
        return nil
    }

    // zoomBar is how many points from a window's top edge count as its title bar for zoomMiss.
    static let zoomBar = 40.0
}

// Point is a position in global top-left coordinates.
public struct Point: Equatable, Sendable {
    // x is the horizontal position.
    public var x: Double
    // y is the vertical position.
    public var y: Double

    // init builds a point.
    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

// Divider is every window along one shared edge, by index: those that end at it and those that start
// at it.
public struct Divider: Equatable, Sendable {
    // before lists the windows left of or above the edge.
    public var before: [Int]
    // after lists the windows right of or below the edge.
    public var after: [Int]
    // vertical reports whether the edge runs top to bottom, so a drag moves it left and right.
    public var vertical: Bool

    // init builds a divider of the windows before and after an edge.
    public init(before: [Int], after: [Int], vertical: Bool) {
        self.before = before
        self.after = after
        self.vertical = vertical
    }
}

// SharedEdge is an edge two windows share that a drag moves for both: a sits left of or above b.
public struct SharedEdge: Equatable, Sendable {
    // a is the index of the window left of or above the edge.
    public var a: Int
    // b is the index of the window right of or below the edge.
    public var b: Int
    // vertical reports whether the edge runs top to bottom, so a drag moves it left and right.
    public var vertical: Bool
}

// SharedEdges finds an edge two windows share under the pointer and resizes both as it moves, as a
// divider between panes does.
public enum SharedEdges {
    // touch is how far apart in points two edges may be and still count as shared.
    public static let touch = 4.0
    // grab is how far in points from the edge a drag may start.
    public static let grab = 8.0
    // minimum is the smallest width or height in points a shared edge drag leaves a window.
    public static let minimum = 160.0

    // find returns the shared edge within grab of p among frames, front-most first. The pair whose
    // front window comes first wins, and the edge counts only where the two windows overlap along it.
    public static func find(at p: Point, frames: [Frame]) -> SharedEdge? {
        for (i, f) in frames.enumerated() {
            for (j, g) in frames.enumerated() where j != i {
                if let e = edge(f, i, g, j, at: p) {
                    return e
                }
            }
        }
        return nil
    }

    // edge returns the edge f and g share near p with f left of or above g, nil when they share none.
    static func edge(_ f: Frame, _ i: Int, _ g: Frame, _ j: Int, at p: Point) -> SharedEdge? {
        let right = f.x + f.w
        if abs(right - g.x) <= touch, abs(p.x - (right + g.x) / 2) <= grab {
            let top = max(f.y, g.y)
            let bottom = min(f.y + f.h, g.y + g.h)
            if bottom > top, p.y >= top, p.y <= bottom {
                return SharedEdge(a: i, b: j, vertical: true)
            }
        }
        let low = f.y + f.h
        if abs(low - g.y) <= touch, abs(p.y - (low + g.y) / 2) <= grab {
            let left = max(f.x, g.x)
            let far = min(f.x + f.w, g.x + g.w)
            if far > left, p.x >= left, p.x <= far {
                return SharedEdge(a: i, b: j, vertical: false)
            }
        }
        return nil
    }

    // divider returns every window along the shared edge under p: the pair find picks, then each
    // other frame whose far or near edge lies on the same line and whose span along it joins the run
    // the pair starts, so a row of columns or a grid's middle line moves as one, as Swish's divider
    // does. Windows elsewhere on the same line, past a gap, stay out.
    public static func divider(at p: Point, frames: [Frame]) -> Divider? {
        guard let e = find(at: p, frames: frames) else { return nil }
        let a = frames[e.a]
        let b = frames[e.b]
        let line = e.vertical ? (a.x + a.w + b.x) / 2 : (a.y + a.h + b.y) / 2
        let end = { (f: Frame) in e.vertical ? f.x + f.w : f.y + f.h }
        let start = { (f: Frame) in e.vertical ? f.x : f.y }
        let span = { (f: Frame) in e.vertical ? (f.y, f.y + f.h) : (f.x, f.x + f.w) }
        var before: Set = [e.a]
        var after: Set = [e.b]
        var lo = min(span(a).0, span(b).0)
        var hi = max(span(a).1, span(b).1)
        var grew = true
        while grew {
            grew = false
            for (k, f) in frames.enumerated() where !before.contains(k) && !after.contains(k) {
                let (s0, s1) = span(f)
                guard s0 <= hi + touch, s1 >= lo - touch else { continue }
                if abs(end(f) - line) <= touch {
                    before.insert(k)
                } else if abs(start(f) - line) <= touch {
                    after.insert(k)
                } else {
                    continue
                }
                lo = min(lo, s0)
                hi = max(hi, s1)
                grew = true
            }
        }
        return Divider(before: before.sorted(), after: after.sorted(), vertical: e.vertical)
    }

    // resize returns frames after the divider moved by delta points, right or down when positive:
    // the windows before it grow or shrink at their far edge and the windows after it move their
    // near edge, each keeping its other edges. No window on it gets narrower or shorter than minimum.
    public static func resize(_ frames: [Frame], _ d: Divider, delta: Double) -> [Frame] {
        let size = { (f: Frame) in d.vertical ? f.w : f.h }
        let room = (
            lo: d.before.map { minimum - size(frames[$0]) }.max() ?? -.infinity,
            hi: d.after.map { size(frames[$0]) - minimum }.min() ?? .infinity
        )
        let step = min(max(delta, room.lo), room.hi)
        var out = frames
        for k in d.before {
            if d.vertical { out[k].w += step } else { out[k].h += step }
        }
        for k in d.after {
            if d.vertical {
                out[k].x += step
                out[k].w -= step
            } else {
                out[k].y += step
                out[k].h -= step
            }
        }
        return out
    }

    // resize returns a and b after the shared edge between them moved by delta points, right or
    // down when positive, keeping the space between them and each far edge where it was. Neither
    // window gets narrower or shorter than minimum.
    public static func resize(_ a: Frame, _ b: Frame, vertical: Bool, delta: Double) -> (Frame, Frame) {
        var a = a
        var b = b
        if vertical {
            let d = min(max(delta, minimum - a.w), b.w - minimum)
            a.w += d
            b.x += d
            b.w -= d
        } else {
            let d = min(max(delta, minimum - a.h), b.h - minimum)
            a.h += d
            b.y += d
            b.h -= d
        }
        return (a, b)
    }
}
