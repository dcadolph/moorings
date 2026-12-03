import MooringsCore

// WindowStore reads and moves the windows of one platform. The engine decides where a window goes;
// the store only reports and obeys.
public protocol WindowStore: AnyObject {
    // scan lists the windows on screens, front to back, with the focused one. full reads every
    // app; otherwise the adapter may read only the apps that changed since its last scan.
    func scan(_ screens: Screens, full: Bool) -> Scan
    // focused reads the focused window alone, as a scan would describe it, nil when the store has no
    // cheaper read than a scan or the window is not one a scan keeps; the caller then scans.
    func focused(_ screens: Screens) -> WindowInfo?
    // window reads the window with id alone, as a scan would describe it, nil when the store has no
    // cheaper read than a scan or the window is not one a scan keeps; the caller then scans.
    func window(_ id: WindowID, screens: Screens) -> WindowInfo?
    // frame returns the window's current frame, nil when it cannot be read.
    func frame(_ id: WindowID) -> Frame?
    // move places the window; from is its last read frame when known so an adapter can animate
    // or correct an invisible border. The adapter returns once the window answered, moved or not.
    func move(_ id: WindowID, to frame: Frame, from: Frame?, behavior: Behaviors)
    // resize sets the window's size and keeps its top-left corner.
    func resize(_ id: WindowID, w: Double, h: Double)
    // raise brings the window to the front and focuses it.
    func raise(_ id: WindowID)
    // minimize sends the window to the Dock or the taskbar.
    func minimize(_ id: WindowID)
    // close asks the window to close.
    func close(_ id: WindowID)
    // position moves the window's top-left corner to x, y and keeps its size.
    func position(_ id: WindowID, x: Double, y: Double)
    // refused lists the windows that refused a move this session (elevated on Windows, a
    // sandboxed or unmovable window on the Mac) so the engine never retries them.
    var refused: Set<WindowID> { get }
    // alive lists the ids that still exist, for pruning.
    func alive() -> Set<WindowID>
    // ready reports whether the store may act at all (AX trust on the Mac, always on Windows).
    var ready: Bool { get }
    // hit returns the window under p, in top-left coordinates, nil when no window is there.
    func hit(_ p: Point) -> WindowID?
    // title returns the window's title, nil when the window is gone or has none.
    func title(_ id: WindowID) -> String?
    // exitFullScreen asks the window to leave full screen; a platform without a full screen mode
    // does nothing.
    func exitFullScreen(_ id: WindowID)
    // isMinimized reports whether the window is minimized, which a scan leaves out.
    func isMinimized(_ id: WindowID) -> Bool
    // minimized returns those of ids that are minimized now, so a cover the owner sent to the Dock
    // comes back when its app comes to the front or the cycle reaches it.
    func minimized(_ ids: [WindowID]) -> [WindowID]
    // unminimize shows the minimized window again at frame without focusing it.
    func unminimize(_ id: WindowID, to frame: Frame)
    // owner returns the bundle of the app that owns the window with id, on screen or not, nil when the
    // store cannot tell.
    func owner(_ id: WindowID) -> String?
}

extension WindowStore {
    // focused has no cheaper read than a scan, so the caller scans.
    public func focused(_ screens: Screens) -> WindowInfo? { nil }

    // window has no cheaper read than a scan, so the caller scans.
    public func window(_ id: WindowID, screens: Screens) -> WindowInfo? { nil }

    // isMinimized is false on a platform that never minimizes a window for a display that left, as
    // macOS moves those windows to a display that stays.
    public func isMinimized(_ id: WindowID) -> Bool { false }

    // unminimize does nothing on a platform that never minimizes a window for a display that left.
    public func unminimize(_ id: WindowID, to frame: Frame) {}

    // owner cannot tell on a store with no way to ask.
    public func owner(_ id: WindowID) -> String? { nil }

    // position moves the window to x, y at the size it has now, for a store with no cheaper way.
    public func position(_ id: WindowID, x: Double, y: Double) {
        guard let f = frame(id) else { return }
        move(id, to: Frame(x: x, y: y, w: f.w, h: f.h), from: nil, behavior: Behaviors())
    }
}

// Scan is one read of the windows on screen.
public struct Scan: Sendable, Equatable {
    // windows lists the windows front to back.
    public var windows: [WindowInfo]
    // focused is the focused window, nil when none is.
    public var focused: WindowInfo?

    // init builds a scan from its windows and the focused one.
    public init(windows: [WindowInfo], focused: WindowInfo?) {
        self.windows = windows
        self.focused = focused
    }
}
