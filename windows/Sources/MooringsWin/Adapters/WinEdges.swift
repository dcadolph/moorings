import Foundation
import WinSDK

import MooringsCore
import MooringsEngine

// WinEdges moves the edge windows share for all of them, as a divider between panes does, when a
// left press starts on it with the edge resize keys held: the Mac's EdgeResizer on the mouse hook.
// The hook swallows the press and its release, so no window sizes itself, and the loop thread moves
// the windows, applying the pointer's latest place once per turn of the queue.
final class WinEdges {
    // Drag is a shared edge being moved: the windows along it, their frames at the press, which side
    // of the edge each is on, and where the press was.
    struct Drag {
        // windows lists every window along the edge as the press found them.
        let windows: [WindowInfo]
        // divider names the windows before and after the edge by their place in windows.
        let divider: Divider
        // start is where the press was.
        let start: SnapPoint
    }

    // message is the private thread message that carries a step of the drag in wParam: start, apply
    // or release. The hook has WM_APP + 2 and the buttons WM_APP + 3.
    static let message = UINT(WM_APP) + 4
    // start, apply and release are the steps the message carries.
    static let start = WPARAM(0)
    static let apply = WPARAM(1)
    static let release = WPARAM(2)

    // app holds the engine, the windows and the hook's last point.
    private unowned let app: App
    // pending is the drag a taken press found, which the loop starts when its message arrives.
    private var pending: Drag?
    // drag is the edge being moved, nil when none is.
    private(set) var drag: Drag?
    // latest is the pointer's place still to apply, nil once applied.
    private var latest: SnapPoint?

    // init builds the edge drag for app.
    init(app: App) {
        self.app = app
    }

    // takes reports whether a press of the numbered button at p starts a shared edge drag: the left
    // button, the edge resize keys held and nothing else, and an edge two windows share under p.
    // Anchored, stashed, fullscreen windows and file panels never take part. The hook calls it, so it
    // only reads, keeps the drag for the loop and posts the message that starts it.
    func takes(_ number: Int, at p: POINT) -> Bool {
        guard number == WinMouseHook.left, WinMouseHook.swallowing, drag == nil, pending == nil else { return false }
        let anchors = app.engine.anchors
        guard !anchors.choices.paused, Hover.holds(Modifiers.now(), anchors.choices.overlay.edgeResize) else {
            return false
        }
        let pool = WinWindows.scan(screens: Screens.current(minAspect: app.minAspect)).windows.filter {
            !$0.isFilePanel && !$0.isFullScreen && !anchors.pinned($0) && !anchors.stashed.contains($0.id)
        }
        let at = Point(x: Double(p.x), y: Double(p.y))
        guard let d = SharedEdges.divider(at: at, frames: pool.map(\.frame)) else { return false }
        let order = (d.before + d.after).sorted()
        let place = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        pending = Drag(
            windows: order.map { pool[$0] },
            divider: Divider(
                before: d.before.compactMap { place[$0] }, after: d.after.compactMap { place[$0] },
                vertical: d.vertical),
            start: SnapPoint(at.x, at.y))
        _ = PostThreadMessageW(GetCurrentThreadId(), Self.message, Self.start, 0)
        return true
    }

    // freed hears that the hook swallowed the release of the numbered button and posts the release.
    // The hook calls it, so it only posts.
    func freed(_ number: Int) {
        guard number == WinMouseHook.left else { return }
        _ = PostThreadMessageW(GetCurrentThreadId(), Self.message, Self.release, 0)
    }

    // deliver runs the step msg carries when it is the edge drag's message and reports whether it was.
    func deliver(_ msg: MSG) -> Bool {
        guard msg.message == Self.message, msg.hwnd == nil else { return false }
        switch msg.wParam {
        case Self.start:
            begin()
        case Self.apply:
            place()
        case Self.release:
            end()
        default:
            break
        }
        return true
    }

    // moved notes the pointer's place while an edge is moved and asks the loop to apply it once the
    // moves queued before it are read, so a fast drag never backs up the queue.
    func moved(_ p: SnapPoint) {
        guard drag != nil else { return }
        let waiting = latest != nil
        latest = p
        if !waiting {
            _ = PostThreadMessageW(GetCurrentThreadId(), Self.message, Self.apply, 0)
        }
    }

    // begin starts the pending drag: each window's frame is kept for undo, and the tiler learns the
    // press holds them, so they float once the button comes up.
    private func begin() {
        guard let d = pending else { return }
        pending = nil
        for w in d.windows {
            app.engine.anchors.save(w)
        }
        drag = d
        app.engine.tiler.grab(all: d.windows.map(\.id))
    }

    // place moves every window along the edge for the pointer's latest place.
    private func place() {
        guard let d = drag, let p = latest else { return }
        latest = nil
        let delta = d.divider.vertical ? p.x - d.start.x : p.y - d.start.y
        for (w, f) in zip(d.windows, SharedEdges.resize(d.windows.map(\.frame), d.divider, delta: delta)) {
            app.windows.move(w.id, to: f)
        }
    }

    // end applies the hook's last point and ends the drag.
    private func end() {
        guard drag != nil else { return }
        latest = app.mouse.point ?? latest
        place()
        drag = nil
        app.engine.tiler.mouseUp()
        app.engine.wake()
    }
}
