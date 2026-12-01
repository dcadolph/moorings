import MooringsCore

// Unplugged brings back each window the system minimized because its display went away, as Windows
// does by default, onto the host at the same offset, so a pass anchors a pin there and the display
// memory and the workspaces put every window back when its display returns. A window that was
// already minimized before the change stays minimized. macOS moves those windows itself, so on the
// Mac nothing qualifies.
public final class Unplugged {
    // retrySeconds is when the second look runs after a change, for a system that minimizes after it
    // tells of the change; it comes before the workspaces' and the memory's settle so both see the
    // windows it brings back.
    static let retrySeconds = 0.5
    // leftSeconds is how long a window that left the listing still counts as shown, for a system that
    // minimizes before it tells of the change, so a pass between the two does not lose the window.
    static let leftSeconds = 2.0

    // Seen is where a window sat when a pass last listed it.
    struct Seen {
        // frame is the window's frame.
        var frame: Frame
        // display is the full frame of the display that held most of the window.
        var display: Frame
        // at is when the window left the listing, nil while the last pass listed it.
        var at: Double?
    }

    // platform reads and shows the windows and the displays, and logs.
    private let platform: Platform
    // anchors holds the choices, to see that Moorings is paused.
    private let anchors: Anchors
    // wake runs a pass, so a pin brought back lands on its strip.
    private let wake: () -> Void
    // retry runs the second look after a change.
    private let retry: any Scheduler
    // record maps each window the last pass listed, or one that left the listing within leftSeconds, to
    // where it sat.
    private var record: [WindowID: Seen] = [:]
    // before is the record when a change opened, with the windows each later change in a burst added,
    // nil when no change is open.
    private var before: [WindowID: Seen]?
    // on is false only for the tests' negative control, which proves the scenarios fail without it.
    public var on = true

    // init builds the part on platform and anchors, waking passes with wake.
    public init(platform: Platform, anchors: Anchors, wake: @escaping () -> Void) {
        self.platform = platform
        self.anchors = anchors
        self.wake = wake
        retry = platform.timers.scheduler()
    }

    // seen records where each window in list sits after a pass, keeps a window that left the listing
    // for leftSeconds, and forgets it after. A change works from the record as it stood when the
    // change opened, so a pass after it never drops the windows it minimized.
    public func seen(_ list: [WindowInfo], screens: Screens) {
        let now = platform.clock.now
        var next: [WindowID: Seen] = [:]
        for w in list {
            guard let i = screens.index(w.frame) else { continue }
            next[w.id] = Seen(frame: w.frame, display: screens.full[i])
        }
        for (id, var s) in record where next[id] == nil {
            let at = s.at ?? now
            s.at = at
            if now - at <= Self.leftSeconds {
                next[id] = s
            }
        }
        record = next
    }

    // screensChanged opens a change on the record, or adds to one open from a burst the windows it did
    // not hold yet, keeping where each window sat before the burst began, looks once now and once
    // after retrySeconds, and closes the change after that look.
    public func screensChanged() {
        let now = platform.clock.now
        let fresh = record.filter { $0.value.at.map { now - $0 <= Self.leftSeconds } ?? true }
        before = (before ?? [:]).merging(fresh) { old, _ in old }
        restore()
        retry.schedule(at: platform.clock.now + Self.retrySeconds) { [weak self] in
            guard let self else { return }
            if self.restore() > 0 {
                self.wake()
            }
            self.before = nil
        }
    }

    // restore shows each window in the record that sat on a display no longer attached and is
    // minimized now, at the same offset on the host, unless Moorings is paused. It returns how many it
    // showed.
    @discardableResult
    func restore() -> Int {
        let screens = platform.screens.current()
        guard on, !anchors.choices.paused, let before, let host = screens.hostFrame else { return 0 }
        var count = 0
        for (id, s) in before.sorted(by: { $0.key < $1.key }) {
            guard !screens.full.contains(s.display), platform.windows.isMinimized(id) else { continue }
            platform.windows.unminimize(id, to: Self.carry(s.frame, from: s.display, to: host))
            count += 1
        }
        if count > 0 {
            platform.log.note(.anchors, "showed \(count) windows the system minimized when their display left")
        }
        return count
    }

    // carry moves f from display to the same offset from area's corner, kept inside area.
    static func carry(_ f: Frame, from display: Frame, to area: Frame) -> Frame {
        let moved = Frame(x: area.x + f.x - display.x, y: area.y + max(0, f.y - display.y), w: f.w, h: f.h)
        return Geometry.clamp(moved, area)
    }
}
