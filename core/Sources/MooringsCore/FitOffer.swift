import Foundation

// FitChoice is one way to place an app that does not fit the slot it was anchored to.
public enum FitChoice: Equatable, Sendable {
    // move anchors the app to another slot, where it gets frame, and moves the windows of the apps in
    // pushes, which sit free in a side no app holds yet, out to the channel.
    case move(SlotKey, frame: Frame, pushes: [String])
    // replace takes out the named app and gives its place to the new one, with the width or height
    // each app of the slot then gets, in tile order.
    case replace(String, sizes: [(bundle: String, size: Double)])
    // cover anchors the app to the slot as a cover over the slot's tiles, hanging overhang points
    // past the slot when it is taller or wider.
    case cover(overhang: Double)
    // room anchors the app to the slot after widening its side's strip, moving the side's row line, or
    // both, as change says.
    case room(RoomChange)

    // == compares two choices by kind and value.
    public static func == (a: FitChoice, b: FitChoice) -> Bool {
        switch (a, b) {
        case let (.move(k1, f1, p1), .move(k2, f2, p2)): k1 == k2 && f1 == f2 && p1 == p2
        case let (.replace(x1, s1), .replace(x2, s2)):
            x1 == x2 && s1.map(\.bundle) == s2.map(\.bundle) && s1.map(\.size) == s2.map(\.size)
        case let (.cover(o1), .cover(o2)): o1 == o2
        case let (.room(c1), .room(c2)): c1 == c2
        default: false
        }
    }
}

// RoomChange is how Make room fits an app into its slot: a wider strip, a taller row, or both, with
// the sizes they leave.
public struct RoomChange: Equatable, Sendable {
    // side is the strip that changes.
    public var side: Side
    // width is the strip's new width in percent of the display, nil when the strip keeps its width.
    public var width: Double?
    // strip is the strip's width in points after the change.
    public var strip: Double
    // stripWas is the strip's width in points before the change.
    public var stripWas: Double
    // channel is the middle's width in points after the change.
    public var channel: Double
    // was is the middle's width in points before the change.
    public var was: Double
    // top is the side's new top row height in percent of the strip, nil when the row line stays.
    public var top: Double?
    // height is the slot's height in points after the change.
    public var height: Double
    // otherHeight is the height in points the side's other row is left with.
    public var otherHeight: Double

    // init builds a room change.
    public init(
        side: Side, width: Double?, strip: Double, stripWas: Double, channel: Double, was: Double, top: Double?,
        height: Double, otherHeight: Double
    ) {
        self.side = side
        self.width = width
        self.strip = strip
        self.stripWas = stripWas
        self.channel = channel
        self.was = was
        self.top = top
        self.height = height
        self.otherHeight = otherHeight
    }
}

// FitOffer is what the owner is asked when an app does not fit the slot it was anchored to: the
// app's known size, the room the slot has left, and the choices that work, the preferred one first.
public struct FitOffer: Equatable, Sendable {
    // bundle is the app being anchored.
    public var bundle: String
    // slot is the slot it was anchored to.
    public var slot: SlotKey
    // need is the smallest size the app was seen to keep.
    public var need: Floor
    // room is the width and height the slot has left beside its other apps.
    public var room: Floor
    // others lists the slot's other apps in tile order.
    public var others: [String]
    // choices lists what the owner may do, each one known to fit.
    public var choices: [FitChoice]
    // preferred is the index in choices picked when the owner presses Return, the first present of:
    // Cover that does not hang over, a small Make room, Move, Cover that hangs over, any other Make
    // room, then the first choice. So the default keeps the app in the slot he chose when that only
    // nudges the row line, and never unanchors an app he chose while another choice works.
    public var preferred: Int
    // crowds lists the apps of the same side the new row would leave no room, empty when the app
    // itself does not fit.
    public var crowds: [String] = []

    // question says what is wrong in a few words, naming apps with name.
    public func question(_ name: (String) -> String) -> String {
        crowds.isEmpty
            ? "\(name(bundle)) does not fit \(slot.title.lowercased())"
            : "\(name(bundle)) would leave \(Self.list(crowds.map(name))) no room"
    }

    // headline says what does not fit, with the sizes, naming apps with name.
    public func headline(_ name: (String) -> String) -> String {
        if !crowds.isEmpty {
            let them = crowds.count == 1 ? "it" : "them"
            return "Anchoring \(name(bundle)) to \(slot.title.lowercased()) splits the side into two rows, and "
                + "\(Self.list(crowds.map(name))) would be minimized, since the smaller row is too small for \(them)."
        }
        let beside = others.isEmpty ? "" : " beside " + Self.list(others.map(name))
        let size =
            need.w > 0 && need.h > 0
            ? "\(Int(need.w)) x \(Int(need.h))" : need.h > 0 ? "\(Int(need.h)) tall" : "\(Int(need.w)) wide"
        return "\(name(bundle)) needs \(size). \(slot.title) has \(Int(room.w)) x \(Int(room.h))\(beside)."
    }

    // title says what choice does, with the sizes, naming apps with name.
    public func title(_ choice: FitChoice, _ name: (String) -> String) -> String {
        switch choice {
        case let .move(key, frame, pushes):
            let push =
                pushes.isEmpty
                ? "" : ". \(Self.list(pushes.map(name))) \(pushes.count == 1 ? "moves" : "move") to the middle"
            return "Move to \(key.title.lowercased()), \(Int(frame.w)) x \(Int(frame.h))\(push)"
        case let .replace(out, sizes):
            return "Replace \(name(out)): " + sizes.map { "\(name($0.bundle)) \(Int($0.size))" }.joined(separator: ", ")
        case let .cover(overhang):
            let hang = overhang > 0 ? ", hanging \(Int(overhang)) points past it" : ""
            let cover = "Cover \(slot.title.lowercased())\(hang)"
            return others.isEmpty
                ? cover : cover + ". Minimize \(name(bundle)) to see \(Self.list(others.map(name))) behind it"
        case let .room(change):
            var does: [String] = []
            var costs: [String] = []
            if change.width != nil, change.channel > change.was {
                does.append(
                    "narrow the \(change.side.rawValue) strip from \(Int(change.stripWas)) to \(Int(change.strip))")
                costs.append("the middle grows from \(Int(change.was)) to \(Int(change.channel))")
            } else if change.width != nil {
                does.append("widen the \(change.side.rawValue) strip to \(Int(change.strip))")
                costs.append("the middle narrows from \(Int(change.was)) to \(Int(change.channel))")
            }
            if change.top != nil {
                let other = SlotKey.allCases.first { $0.side == slot.side && $0 != slot } ?? slot
                does.append("make \(slot.title.lowercased()) \(Int(change.height)) tall")
                costs.append("\(other.title.lowercased()) shrinks to \(Int(change.otherHeight))")
            }
            let cost = costs.joined(separator: " and ")
            return "Make room: \(does.joined(separator: " and ")). " + cost.prefix(1).uppercased() + cost.dropFirst()
        }
    }

    // list joins names with commas and "and".
    static func list(_ names: [String]) -> String {
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names.last!
    }
}

// Anchors gains the fit offer: what to ask when an app does not fit the slot it is anchored to.
extension Anchors {
    // offer returns what to ask when bundle, anchored to key, does not fit beside the slot's apps on
    // screen or leaves an app of the same side no room, or nil when it fits. An app of unknown size is
    // taken as needing a minimum tile. windows are the windows on screen.
    public func offer(_ bundle: String, into key: SlotKey, screen: Frame, windows: [WindowInfo]) -> FitOffer? {
        let need = choices.appSizes[bundle] ?? Floor(w: 0, h: 0)
        var slots = assignments()
        for k in SlotKey.allCases {
            slots[k] = slots[k]?.filter { $0 != bundle }
        }
        let others = (slots[key] ?? []).filter { !isCover($0) }
        var with = slots
        with[key, default: []].append(bundle)
        if fits(bundle, key, with, screen, windows) != nil {
            return nil
        }
        var list: [FitChoice] = []
        for k in SlotKey.allCases where k != key && (slots[k] ?? []).count < SlotKey.capacity {
            var moved = slots
            moved[k, default: []].append(bundle)
            if let frame = fits(bundle, k, moved, screen, windows) {
                list.append(.move(k, frame: largest(bundle, frame), pushes: pushes(k.side, slots, screen, windows)))
            }
        }
        for out in others {
            var swapped = slots
            swapped[key] = (slots[key] ?? []).map { $0 == out ? bundle : $0 }
            if fits(bundle, key, swapped, screen, windows) != nil {
                let area = slotArea(key, swapped, screen)
                let across = area.w >= area.h
                let laid = tiles(pins(key, swapped[key] ?? []), area, windows: windows).frames
                let sizes = (swapped[key] ?? []).filter { $0 == bundle || !isCover($0) }.compactMap { b in
                    laid[b].map { (bundle: b, size: across ? $0.w : $0.h) }
                }
                list.append(.replace(out, sizes: sizes))
            }
        }
        let area = slotArea(key, with, screen)
        let overhang = max(0, need.h - area.h, need.w - area.w)
        let most = largest(bundle, area)
        let covers = most.w >= area.w - Self.tolerance && most.h >= area.h - Self.tolerance
        if covers, (slots[key] ?? []).count < SlotKey.capacity {
            list.append(.cover(overhang: overhang))
        }
        if let room = roomed(bundle, key, with, screen, windows) {
            list.append(room)
            if case let .room(base) = room, let narrow = narrowed(bundle, key, with, screen, windows, base) {
                list.append(narrow)
            }
        }
        guard !list.isEmpty else { return nil }
        let cover = list.firstIndex { if case .cover = $0 { true } else { false } }
        let move = list.firstIndex { if case .move = $0 { true } else { false } }
        let making = list.firstIndex { if case .room = $0 { true } else { false } }
        let small = list.firstIndex { if case let .room(c) = $0 { Self.small(c) } else { false } }
        let preferred =
            (overhang > 0 ? nil : cover) ?? small ?? move ?? (overhang > 0 ? cover : nil) ?? making ?? 0
        let across = area.w >= area.h
        let used = othersNeed(others, windows, across: across)
        let room = across ? Floor(w: max(0, area.w - used), h: area.h) : Floor(w: area.w, h: max(0, area.h - used))
        var offer = FitOffer(
            bundle: bundle, slot: key, need: need, room: room, others: others, choices: list, preferred: preferred)
        offer.crowds = crowded(key, with, screen, windows)
        return offer
    }

    // smallTop is the range a small Make room may leave the row line in, in percent.
    static let smallTop = 40.0...60.0

    // small reports whether change only moves the row line and leaves it inside smallTop, so it may be
    // the default.
    static func small(_ change: RoomChange) -> Bool {
        change.width == nil && change.top.map { smallTop.contains($0) } == true
    }

    // trialFrame returns the frame bundle would get as the last tile of key, an equal share of the
    // slot along its longer side, or nil when the slot is full.
    public func trialFrame(_ bundle: String, _ key: SlotKey, screen: Frame, windows: [WindowInfo]) -> Frame? {
        var slots = assignments()
        for k in SlotKey.allCases {
            slots[k] = slots[k]?.filter { $0 != bundle }
        }
        let list = (slots[key] ?? []).filter { !isCover($0) }
        guard list.count < SlotKey.capacity else { return nil }
        slots[key, default: []].append(bundle)
        let area = slotArea(key, slots, screen)
        let n = Double(list.count + 1)
        return area.w >= area.h
            ? Frame(x: area.x + area.w - (area.w / n).rounded(), y: area.y, w: (area.w / n).rounded(), h: area.h)
            : Frame(x: area.x, y: area.y + area.h - (area.h / n).rounded(), w: area.w, h: (area.h / n).rounded())
    }

    // resolve carries out choice for offer and reports whether the choices changed.
    @discardableResult
    public func resolve(_ choice: FitChoice, _ offer: FitOffer) -> Bool {
        switch choice {
        case let .move(key, _, _):
            return add(key, offer.bundle)
        case let .replace(out, _):
            guard let i = apps(offer.slot).firstIndex(of: out) else { return false }
            unanchor(offer.bundle)
            var list = apps(offer.slot)
            list[i] = offer.bundle
            unanchor(out)
            choices.slots[offer.slot] = list
            return true
        case .cover:
            guard add(offer.slot, offer.bundle) else { return false }
            if !isCover(offer.bundle) {
                choices.covers.append(offer.bundle)
            }
            return true
        case let .room(change):
            let w = change.width.map { Layout.clamped(widths, change.side, $0) }
            guard apps(offer.slot).count < SlotKey.capacity,
                w.map({ hostIsUltrawide && Layout.validSplit($0) }) != false,
                change.top.map(Layout.validTop) != false
            else { return false }
            if let w {
                setWidths(w)
            }
            if let top = change.top {
                setTop(change.side, top)
            }
            return add(offer.slot, offer.bundle)
        }
    }

    // roomed returns the Make room choice that lets bundle fit key with the smallest change in points,
    // when the slots are laid out as slots: a wider strip in whole percents, only on an ultrawide host
    // and short of the narrowest channel, a taller row in whole percents when the side holds both rows,
    // or both. A taller row is offered only when the other row's apps still fit and it keeps at least
    // a minimum tile of height, since an app of unknown height counts as fitting anywhere. It returns nil when no
    // change fits or the slot is full. On a tie the row line moves before the strip widens.
    func roomed(
        _ bundle: String, _ key: SlotKey, _ slots: [SlotKey: [String]], _ screen: Frame, _ windows: [WindowInfo]
    ) -> FitChoice? {
        guard screen.w > 0, screen.h > 0, (slots[key] ?? []).count <= SlotKey.capacity else { return nil }
        let saved = (choices.widths, choices.heights)
        defer { (choices.widths, choices.heights) = saved }
        let side = key.side
        let other = SlotKey.allCases.first { $0.side == side && $0 != key } ?? key
        let startW = widths
        let startH = heights
        let nowPct = side == .left ? startW.left : startW.right
        let nowTop = startH[side]
        let channel = { (use: Widths) in screen.w * (100 - use.left - use.right) / 100 }
        let before = inUse(screen)
        let was = channel(before)
        let stripWas = Layout.points(side == .left ? before.left : before.right, screenWidth: screen.w)
        let pcts =
            hostIsUltrawide
            ? Array(stride(from: nowPct, through: Layout.widthRange(startW, side).upperBound, by: 1)) : [nowPct]
        let split = !(slots[other] ?? []).isEmpty
        let step = key.row == .top ? 1.0 : -1.0
        let last = key.row == .top ? 100 - Layout.minRowPct : Layout.minRowPct
        let tops = split ? Array(stride(from: nowTop, through: last, by: step)) : [nowTop]
        var best: (cost: Double, change: RoomChange)?
        for pct in pcts {
            let widen = screen.w * (pct - nowPct) / 100
            if let best, widen >= best.cost {
                break
            }
            for top in tops where pct != nowPct || top != nowTop {
                let raise = screen.h * abs(top - nowTop) / 100
                if let best, widen + raise >= best.cost {
                    break
                }
                choices.widths = Layout.clamped(startW, side, pct)
                var h = startH
                h[side] = top
                choices.heights = h
                if top != nowTop, slotArea(other, slots, screen).h < Self.minTile * hostScale - Self.tolerance {
                    break
                }
                guard fits(bundle, key, slots, screen, windows) != nil else { continue }
                let use = inUse(screen)
                let change = RoomChange(
                    side: side, width: pct == nowPct ? nil : pct,
                    strip: Layout.points(side == .left ? use.left : use.right, screenWidth: screen.w),
                    stripWas: stripWas, channel: channel(use).rounded(.down), was: was.rounded(.down),
                    top: top == nowTop ? nil : top,
                    height: slotArea(key, slots, screen).h, otherHeight: slotArea(other, slots, screen).h)
                best = (widen + raise, change)
                break
            }
        }
        return best.map { .room($0.change) }
    }

    // narrowGainPct is the least share of the display, in percent, a narrower strip must give the middle
    // to be offered.
    static let narrowGainPct = 5.0

    // narrowed returns a second Make room choice for base when base only moves the row line: the same
    // row line with key's strip narrowed to the narrowest whole percent where every app of the side
    // still fits, so the middle gets the rest. It returns nil on a normal display, when any app of the
    // side, covers included, has no known width, or when the middle would gain under narrowGainPct.
    func narrowed(
        _ bundle: String, _ key: SlotKey, _ slots: [SlotKey: [String]], _ screen: Frame, _ windows: [WindowInfo],
        _ base: RoomChange
    ) -> FitChoice? {
        guard hostIsUltrawide, screen.w > 0, base.width == nil, let top = base.top else { return nil }
        let side = key.side
        let widest = SlotKey.allCases.filter { $0.side == side }.flatMap { slots[$0] ?? [] }.map {
            knownSize($0, windows).w
        }
        guard !widest.contains(where: { $0 <= 0 }), let need = widest.max() else { return nil }
        let saved = (choices.widths, choices.heights)
        defer { (choices.widths, choices.heights) = saved }
        let other = SlotKey.allCases.first { $0.side == side && $0 != key } ?? key
        let startW = widths
        let nowPct = side == .left ? startW.left : startW.right
        var h = heights
        h[side] = top
        choices.heights = h
        let strip = { (use: Widths) in Layout.points(side == .left ? use.left : use.right, screenWidth: screen.w) }
        var found: Double?
        var pct = nowPct - 1
        while pct >= Layout.widthRange(startW, side).lowerBound {
            choices.widths = Layout.clamped(startW, side, pct)
            guard need <= strip(inUse(screen)) + Self.tolerance, fits(bundle, key, slots, screen, windows) != nil
            else { break }
            found = pct
            pct -= 1
        }
        guard let found, nowPct - found >= Self.narrowGainPct else { return nil }
        choices.widths = Layout.clamped(startW, side, found)
        let use = inUse(screen)
        return .room(
            RoomChange(
                side: side, width: found, strip: strip(use), stripWas: base.stripWas,
                channel: (screen.w * (100 - use.left - use.right) / 100).rounded(.down), was: base.was, top: top,
                height: slotArea(key, slots, screen).h, otherHeight: slotArea(other, slots, screen).h))
    }

    // fits returns the frame bundle gets in key when the slots are laid out as slots, or nil when it
    // or any app of a slot on the same side is left out, since a new row shrinks the slot beside it.
    func fits(_ bundle: String, _ key: SlotKey, _ slots: [SlotKey: [String]], _ screen: Frame, _ windows: [WindowInfo])
        -> Frame?
    {
        guard crowded(key, slots, screen, windows).isEmpty else { return nil }
        let list = (slots[key] ?? []).filter { $0 == bundle || !isCover($0) }
        let area = slotArea(key, slots, screen)
        let laid = tiles(pins(key, list), area, windows: windows)
        guard laid.out.isEmpty, let frame = laid.frames[bundle] else { return nil }
        let need = knownSize(bundle, windows)
        return need.w <= frame.w + Self.tolerance && need.h <= frame.h + Self.tolerance ? frame : nil
    }

    // crowded returns the apps of the other slots on key's side left without room when the slots are
    // laid out as slots.
    func crowded(_ key: SlotKey, _ slots: [SlotKey: [String]], _ screen: Frame, _ windows: [WindowInfo]) -> [String] {
        SlotKey.allCases.filter { $0 != key && $0.side == key.side }.flatMap { other -> [String] in
            let list = (slots[other] ?? []).filter { !isCover($0) }
            let area = slotArea(other, slots, screen)
            let out = tiles(pins(other, list), area, windows: windows).out
            return list.filter { b in
                let need = knownSize(b, windows)
                return out.contains(b) || need.w > area.w + Self.tolerance || need.h > area.h + Self.tolerance
            }
        }
    }

    // slotArea returns the area of key on screen when the slots are laid out as slots: the whole side
    // when no other slot of the side holds an app, at the side's chosen width when it is empty now.
    func slotArea(_ key: SlotKey, _ slots: [SlotKey: [String]], _ screen: Frame) -> Frame {
        let shared = SlotKey.allCases.contains { $0 != key && $0.side == key.side && !(slots[$0] ?? []).isEmpty }
        let use = inUse(screen)
        let host = hostWidths()
        let pct = key.side == .left ? (use.left > 0 ? use.left : host.left) : (use.right > 0 ? use.right : host.right)
        return Geometry.slot(screen, key.side, shared ? key.row : nil, pct, topPct: heights[key.side])
    }

    // largest returns frame shrunk to the largest size bundle was seen to take, from its top-left.
    func largest(_ bundle: String, _ frame: Frame) -> Frame {
        guard let cap = choices.appMaxes[bundle] else { return frame }
        return Frame(
            x: frame.x, y: frame.y, w: cap.w > 0 ? min(frame.w, cap.w) : frame.w,
            h: cap.h > 0 ? min(frame.h, cap.h) : frame.h)
    }

    // pushes returns the apps whose free windows on the host reach into side when no app is anchored
    // there yet, in window order, since anchoring one claims the side and moves them to the channel.
    func pushes(_ side: Side, _ slots: [SlotKey: [String]], _ screen: Frame, _ windows: [WindowInfo]) -> [String] {
        guard !SlotKey.allCases.contains(where: { $0.side == side && !(slots[$0] ?? []).isEmpty }) else { return [] }
        let key: SlotKey = side == .left ? .leftTop : .rightTop
        let strip = slotArea(key, [key: ["-"]], screen)
        var seen: Set<String> = []
        return windows.filter { w in
            w.onHost && !w.isFilePanel && slot(of: w.bundle) == nil
                && min(w.frame.x + w.frame.w, strip.x + strip.w) - max(w.frame.x, strip.x) > Self.tolerance
                && min(w.frame.y + w.frame.h, strip.y + strip.h) - max(w.frame.y, strip.y) > Self.tolerance
        }.map(\.bundle).filter { seen.insert($0).inserted }
    }

    // pins returns the pins of bundles in key in tile order.
    func pins(_ key: SlotKey, _ bundles: [String]) -> [Pin] {
        bundles.enumerated().map { Pin(bundle: $1, slot: key, tile: $0) }
    }

    // othersNeed returns the room the apps in others take along the slot's longer side.
    func othersNeed(_ others: [String], _ windows: [WindowInfo], across: Bool) -> Double {
        others.map { max(Self.minTile * hostScale, across ? knownSize($0, windows).w : knownSize($0, windows).h) }
            .reduce(0, +)
    }
}
