import MooringsCore

// DragPanelHook is the snap panel a platform may show while a window is dragged.
public protocol DragPanelHook: AnyObject {
    // zone follows the pointer at p over the panel and returns the panel action under it, nil when
    // the panel is off or the pointer is over no target.
    func zone(at p: Point, window: WindowInfo, held: Modifiers, option: Bool) -> String?
    // reset hides the panel at the end of a drag.
    func reset()
}

// DragFollower follows a window dragged by its frame. While the window moves, the zone or slot
// under the pointer shows as a footprint; on the drop the zone's action runs, or with option held
// over an ultrawide strip the window's app is anchored there. It reads the window at most once per
// travel points, and the adapters call it outside their event callbacks.
public final class DragFollower {
    // travel is how many points the pointer must move between reads of the dragged window.
    public static let travel = 8.0
    // sizeTolerance is how far in points a frame's size may wander and still count as held, since a
    // platform can round a moving window's size by a pixel.
    public static let sizeTolerance = 1.0

    // panel is the snap panel, nil where the platform has none.
    public var panel: DragPanelHook?

    // engine is the orchestration this object calls: wake, moor, save, landed.
    unowned let engine: Engine
    // platform reads the windows and screens and shows the footprint and messages.
    private let platform: Platform
    // anchors holds the choices, the slots and the pins.
    private let anchors: Anchors
    // down reports whether a drag that may snap is under way.
    private var down = false
    // done reports whether this drag will not snap.
    private var done = false
    // given is the window the platform said is dragged, nil when the follower must find it.
    private var given: WindowID?
    // win is the dragged window, nil until the first read.
    private var win: WindowInfo?
    // start is the dragged window's frame at the first read.
    private var start: Frame?
    // checks counts the reads that found the window still.
    private var checks = 0
    // firstRead is when a read first found the dragged window still, nil before.
    private var firstRead: Double?
    // moving is true for a drag that moves the window, false for one that sizes it, and nil until
    // the platform's answer or a read decides.
    private var moving: Bool?
    // from is where the pointer was at the last read.
    private var from: Point?
    // drop is the zone or slot under the pointer.
    public private(set) var drop: SnapDrop?
    // screen is the index of the screen the drop is on.
    private var screen: Int?
    // at is where the button went down, nil when the platform did not say.
    private var at: Point?
    // origin is where the pointer was when the drag began, the first point heard when the platform
    // did not say, so travel from it marks a real drag rather than a click.
    private var origin: Point?
    // placedFrame is the frame the dragged window's last action gave it, nil unless the window still
    // sat there when the drag began.
    private var placedFrame: Frame?
    // stashAt is the edge a Command-drag would stash the window at, nil when it would not.
    private var stashAt: StashEdge?
    // trace lists what the last drag read, one line each: the window it watched and how it found it,
    // each frame it read, and how the drag ended. A scenario prints it when a drop goes missing.
    public private(set) var trace: [String] = []

    // init builds a follower on engine's platform and anchors that previews and applies actions
    // through the engine's action runner.
    public init(engine: Engine, platform: Platform, anchors: Anchors) {
        self.engine = engine
        self.platform = platform
        self.anchors = anchors
    }

    // following reports whether a drag is under way, from the platform's start to the drop, whether
    // it moves or sizes the window.
    public var following: Bool { down }

    // began starts following a drag. window is the dragged window when the platform knows it and
    // moving its answer to move versus size when it has one; at is where the button went down. The
    // tiler learns which window the press holds, so only that one can float.
    public func began(window: WindowID? = nil, moving: Bool? = nil, at: Point? = nil) {
        reset()
        engine.tiler.pressed(window, at: at)
        trace = [
            "began window \(String(describing: window)) moving \(String(describing: moving)) "
                + "at \(String(describing: at))"
        ]
        down = true
        given = window
        self.moving = moving
        self.at = at
        origin = at
        if moving == false {
            done = true
        } else if window != nil, !anchors.choices.paused {
            look()
        }
    }

    // moved follows the pointer at p with the held modifiers, and moves the footprint when the
    // zone changes.
    public func moved(_ p: Point, held: Modifiers) {
        if down {
            if let o = origin {
                if abs(p.x - o.x) + abs(p.y - o.y) >= Self.travel {
                    anchors.dragged()
                }
            } else {
                origin = p
            }
        }
        let option = held.contains(.option)
        let choices = anchors.choices
        guard down, !done, !choices.paused, choices.snap || choices.behavior.unsnapRestore, isMoving(p),
            choices.snap, let w = win
        else { return }
        stashAt = anchors.pinned(w) ? nil : engine.stashEdge(p, held: held)
        if stashAt != nil {
            hide()
            return
        }
        let screens = platform.screens.current()
        guard
            let i = screens.full.firstIndex(where: {
                p.x >= $0.x && p.x < $0.x + $0.w && p.y >= $0.y && p.y < $0.y + $0.h
            })
        else {
            hide()
            return
        }
        let ch = i == anchors.stage(screens) ? anchors.channel(screens.usable[i]) : nil
        var prev: String?
        if case let .zone(z) = drop {
            prev = z
        }
        let next: SnapDrop? =
            if let z = panel?.zone(at: p, window: w, held: held, option: option) {
                .zone(z)
            } else {
                Snap.drop(
                    SnapPoint(p.x, p.y), screens.full[i], ch, prev: prev, option: option, parkable: true,
                    pinned: anchors.pinned(w), castOff: anchors.isCastOff(w.id), snapping: choices.snapping,
                    held: held)
            }
        if next == drop && i == screen {
            return
        }
        drop = next
        screen = i
        let frame: Frame? =
            switch next {
            case let .park(key):
                SlotKey(rawValue: key).map { anchors.slotFrame(screens.usable[i], $0) }
            case let .zone(name):
                engine.actions.frame(name, for: current(w), screens: screens, index: i).0
            case .none:
                nil
            }
        guard let frame else {
            platform.overlay.hide()
            return
        }
        let style = choices.snapping.footprint
        platform.overlay.show(frame, style: style, palette: .harbor)
        engine.observers.showed(frame, style)
    }

    // ended finishes the drag: a drop in a zone runs its action, a drop on a slot anchors the app, and
    // a Command-drag at an edge stashes the window at the size it was dragged at, since Windows may have
    // snapped it at that edge. A window that can no longer be read gets nothing. The end is a mouse up
    // for the tiler, so a tiled window moved by hand floats on every platform.
    public func ended(held: Modifiers) {
        let (w, drop, screen, stashAt, start, moved) = (win, drop, screen, stashAt, start, moving == true)
        trace.append(
            "ended moving \(String(describing: moving)) done \(done) window \(String(describing: w?.id))")
        reset()
        engine.tiler.mouseUp()
        guard moved, var w else { return }
        engine.memory.dragged(w.id)
        guard let f = platform.windows.frame(w.id) else {
            trace.append("ended window \(w.id) unreadable")
            return
        }
        w.frame = f
        if let stashAt {
            if let start {
                w.frame.w = start.w
                w.frame.h = start.h
            }
            engine.stash(w, edge: stashAt, original: start)
            return
        }
        defer { engine.observers.dropped(w.id, drop) }
        switch drop {
        case let .park(key):
            guard let slot = SlotKey(rawValue: key) else { return }
            let name = platform.apps.name(w.bundle)
            guard anchors.add(slot, w.bundle) else {
                platform.notifier.notify(
                    "\(name) not anchored",
                    "The \(slot.title.lowercased()) slot already holds \(SlotKey.capacity) apps. "
                        + "Unanchor one from the Moorings menu to make room.")
                return
            }
            platform.notifier.notify(
                "\(name) anchored",
                "It holds a place in the \(slot.title.lowercased()) slot now. "
                    + "Unanchor it from the Moorings menu to free its place.")
            engine.save()
        case let .zone(name):
            engine.actions.apply(name, to: w, screens: platform.screens.current(), index: screen)
        case .none:
            break
        }
    }

    // cancel forgets the drag without a drop.
    public func cancel() {
        reset()
    }

    // hide clears the drop and takes the footprint away.
    private func hide() {
        drop = nil
        platform.overlay.hide()
    }

    // current returns w at the frame the store reads now, or its last read frame when it cannot.
    private func current(_ w: WindowInfo) -> WindowInfo {
        var at = w
        at.frame = platform.windows.frame(w.id) ?? w.frame
        return at
    }

    // reset forgets the drag and removes the footprint and the panel.
    private func reset() {
        platform.overlay.hide()
        panel?.reset()
        down = false
        done = false
        given = nil
        win = nil
        start = nil
        checks = 0
        firstRead = nil
        moving = nil
        from = nil
        drop = nil
        screen = nil
        at = nil
        origin = nil
        placedFrame = nil
        stashAt = nil
    }

    // isMoving reports whether the drag moves a window, reading it once the pointer at p has traveled
    // since the last read.
    private func isMoving(_ p: Point) -> Bool {
        if moving == true {
            return true
        }
        if let from, abs(p.x - from.x) + abs(p.y - from.y) < Self.travel {
            return false
        }
        from = p
        look()
        return moving == true && !done
    }

    // first reads the dragged window alone where the store can: the given window, else the window
    // under the pointer, else the focused one when nothing is under it. A drag of anything in any app
    // comes here, so a scan of every app to describe one window is the cost this avoids. When the read
    // returns nil it scans and chooses from the scan the same way, as a store with no cheaper read
    // needs and a window no scan keeps falls back to.
    private func first(_ screens: Screens) -> WindowInfo? {
        let store = platform.windows
        let under = given == nil ? (from ?? at).flatMap { store.hit($0) } : nil
        let alone: WindowInfo?
        if let given {
            alone = store.window(given, screens: screens)
        } else if let under {
            alone = store.window(under, screens: screens)
        } else {
            alone = store.focused(screens)
        }
        if let alone {
            trace.append(
                "first read given \(String(describing: given)) at \(String(describing: from ?? at)) "
                    + "under \(String(describing: under)) alone \(alone.id)")
            return alone
        }
        trace.append("first read fell back to scan")
        let scan = store.scan(screens, full: false)
        if let given {
            let found = scan.windows.first { $0.id == given }
            trace.append("first read given \(given) in scan \(found != nil)")
            return found
        }
        let hit = under.flatMap { id in scan.windows.first { $0.id == id } }
        trace.append(
            "first read at \(String(describing: from ?? at)) under \(String(describing: under)) "
                + "in scan \(hit != nil) focused \(String(describing: scan.focused?.id)) "
                + "of \(scan.windows.count) windows")
        return hit ?? scan.focused
    }

    // look reads the dragged window: the first time the given window, else the window under the
    // pointer, else the focused one, then its frame until it moves, resizes, or Behavior.stillDrag
    // gives up on it. The focused window can still be another one when a press lands on a window that
    // is not in front yet. A snapped window that starts moving gets its size from before the snap
    // back.
    private func look() {
        guard let w = win, let s = start else {
            guard let found = first(platform.screens.current()) else {
                trace.append("first read found no window")
                done = true
                return
            }
            trace.append("watching \(found.id) at \(found.frame)")
            win = found
            start = found.frame
            if let at, let from, let p = engine.actions.placed(found.id), !anchors.pinned(found),
                Behavior.snapped(p, start: found.frame, moved: abs(from.x - at.x) + abs(from.y - at.y))
            {
                placedFrame = p
            }
            return
        }
        guard let f = platform.windows.frame(w.id) else {
            trace.append("read \(w.id) unreadable")
            done = true
            return
        }
        trace.append("read \(f)")
        if abs(f.w - s.w) > Self.sizeTolerance || abs(f.h - s.h) > Self.sizeTolerance {
            trace.append("sized, not a move")
            done = true
        } else if f.x != s.x || f.y != s.y {
            moving = true
            if let p = placedFrame, let at, anchors.choices.behavior.unsnapRestore {
                placedFrame = nil
                engine.actions.unsnap(w, at: f, grab: at.x - p.x)
            }
        } else {
            checks += 1
            let now = platform.clock.now
            let first = firstRead ?? now
            firstRead = first
            done = Behavior.stillDrag(reads: checks, seconds: now - first)
            if done {
                trace.append("still after \(checks) reads in \(now - first) s")
            }
        }
    }
}
