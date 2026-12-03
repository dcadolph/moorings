import MooringsCore
import MooringsEngine

// Insets is the invisible border a platform adds around a window's visible frame.
public struct Insets: Equatable, Sendable {
    // left is the border on the left edge.
    public var left: Double
    // top is the border on the top edge.
    public var top: Double
    // right is the border on the right edge.
    public var right: Double
    // bottom is the border on the bottom edge.
    public var bottom: Double

    // init builds insets from each edge.
    public init(left: Double = 0, top: Double = 0, right: Double = 0, bottom: Double = 0) {
        self.left = left
        self.top = top
        self.right = right
        self.bottom = bottom
    }

    // grow returns f widened by the insets on every edge.
    public func grow(_ f: Frame) -> Frame {
        Frame(x: f.x - left, y: f.y - top, w: f.w + left + right, h: f.h + top + bottom)
    }
}

// FakeWindows is an in-memory WindowStore for engine tests and the contract suites.
public final class FakeWindows: WindowStore {
    // Window is one fake window.
    public struct Window: Equatable, Sendable {
        // id is the window's id.
        public var id: WindowID
        // bundle is the bundle ID of the window's app.
        public var bundle: String
        // frame is the window's frame.
        public var frame: Frame
        // isMain reports whether the window is its app's main window.
        public var isMain: Bool
        // minW is the narrowest the window lets itself be.
        public var minW: Double
        // minH is the shortest the window lets itself be.
        public var minH: Double
        // insets is the invisible border a move lands with.
        public var insets: Insets
        // refuses reports whether the window refuses every move.
        public var refuses: Bool
        // minimized reports whether the window is minimized.
        public var minimized: Bool
        // maxW is the widest the window lets itself be, 0 for no limit.
        public var maxW = 0.0
        // maxH is the tallest the window lets itself be, 0 for no limit.
        public var maxH = 0.0
        // title is the window's title.
        public var title: String
    }

    // Call is one call the store received.
    public enum Call: Equatable, Sendable {
        case scan(full: Bool)
        case move(WindowID, Frame, from: Frame?)
        case resize(WindowID, w: Double, h: Double)
        case position(WindowID, x: Double, y: Double)
        case raise(WindowID)
        case minimize(WindowID)
        case close(WindowID)
        case exitFullScreen(WindowID)
        case unminimize(WindowID, Frame)
    }

    // windows lists the windows front to back.
    public private(set) var windows: [Window] = []
    // focusedID is the focused window's id, nil when none is.
    public var focusedID: WindowID?
    // calls records every call in order.
    public private(set) var calls: [Call] = []
    // refused lists the windows that refused a move.
    public private(set) var refused: Set<WindowID> = []
    // ready reports whether the store may act; tests turn it off to model a missing grant.
    public var ready = true
    // ignoresMinimum makes moves skip the minimum size, only for the contract's negative control.
    public var ignoresMinimum = false
    // forgetsMinimized makes close do nothing to a minimized window, only for the contract's negative control.
    public var forgetsMinimized = false
    // onEvent is told each change to a window as it happens, for FakeEvents.
    public var onEvent: ((WindowEvent) -> Void)?
    // nextID is the id the next added window gets.
    private var nextID: WindowID = 1

    // init builds an empty store.
    public init() {}

    // add puts a window in front of the others and returns its id.
    @discardableResult
    public func add(
        bundle: String, frame: Frame, isMain: Bool = true, minW: Double = 0, minH: Double = 0,
        insets: Insets = Insets(), refuses: Bool = false, focus: Bool = false, title: String? = nil,
        maxW: Double = 0, maxH: Double = 0
    ) -> WindowID {
        let id = nextID
        nextID += 1
        var w = Window(
            id: id, bundle: bundle, frame: frame, isMain: isMain, minW: minW, minH: minH,
            insets: insets, refuses: refuses, minimized: false, title: title ?? "\(bundle) \(id)")
        w.maxW = maxW
        w.maxH = maxH
        windows.insert(w, at: 0)
        if focus {
            focusedID = id
        }
        onEvent?(.shown(id))
        return id
    }

    // nudge moves a window the way a person would, outside the store, and records no call.
    public func nudge(_ id: WindowID, to frame: Frame) {
        guard let i = index(id) else { return }
        windows[i].frame = frame
        onEvent?(.moved(id))
    }

    // window returns the fake window with id, nil when it is gone.
    public func window(_ id: WindowID) -> Window? {
        index(id).map { windows[$0] }
    }

    // answersFocused reports whether focused reads the focused window alone, as the Mac store does,
    // instead of leaving the caller to scan.
    public var answersFocused = false

    // focused returns the focused window as a scan would list it, without recording a scan, when
    // answersFocused is on.
    public func focused(_ screens: Screens) -> WindowInfo? {
        guard answersFocused else { return nil }
        return infos(screens).first { $0.id == focusedID }
    }

    // answersWindow reports whether window reads one window alone, as the Mac store does; tests turn
    // it off to model a store with no cheaper read than a scan.
    public var answersWindow = true

    // window returns the window with id as a scan would list it, without recording a scan, nil when
    // a scan would drop it or answersWindow is off.
    public func window(_ id: WindowID, screens: Screens) -> WindowInfo? {
        guard answersWindow else { return nil }
        return infos(screens).first { $0.id == id }
    }

    // scan lists the windows that are not minimized and overlap a screen, front to back.
    public func scan(_ screens: Screens, full: Bool) -> Scan {
        calls.append(.scan(full: full))
        let infos = infos(screens)
        return Scan(windows: infos, focused: infos.first { $0.id == focusedID })
    }

    // infos describes the windows a scan lists, front to back.
    private func infos(_ screens: Screens) -> [WindowInfo] {
        windows.compactMap { w -> WindowInfo? in
            guard !w.minimized, let i = screens.index(w.frame) else { return nil }
            return WindowInfo(
                id: w.id, bundle: w.bundle, frame: w.frame, onHost: i == screens.host,
                isMain: w.isMain)
        }
    }

    // frame returns the window's frame, nil when it is gone.
    public func frame(_ id: WindowID) -> Frame? {
        window(id)?.frame
    }

    // move lands the window at frame grown by its insets and held at its minimum size. A window
    // that refuses keeps its frame and joins refused.
    public func move(_ id: WindowID, to frame: Frame, from: Frame?, behavior: Behaviors) {
        calls.append(.move(id, frame, from: from))
        guard let i = index(id) else { return }
        guard !windows[i].refuses else {
            refused.insert(id)
            return
        }
        var f = frame
        if windows[i].maxW > 0 {
            f.w = min(f.w, windows[i].maxW)
        }
        if windows[i].maxH > 0 {
            f.h = min(f.h, windows[i].maxH)
        }
        if !ignoresMinimum {
            f.w = max(f.w, windows[i].minW)
            f.h = max(f.h, windows[i].minH)
        }
        windows[i].frame = windows[i].insets.grow(f)
        onEvent?(.moved(id))
    }

    // resize sets the window's size, held at its minimum, and keeps its top-left corner.
    public func resize(_ id: WindowID, w: Double, h: Double) {
        calls.append(.resize(id, w: w, h: h))
        guard let i = index(id), !windows[i].refuses else { return }
        windows[i].frame.w = max(w, windows[i].minW)
        windows[i].frame.h = max(h, windows[i].minH)
        onEvent?(.moved(id))
    }

    // position moves the window's top-left corner to x, y and keeps its size. A window that refuses
    // keeps its frame and joins refused.
    public func position(_ id: WindowID, x: Double, y: Double) {
        calls.append(.position(id, x: x, y: y))
        guard let i = index(id) else { return }
        guard !windows[i].refuses else {
            refused.insert(id)
            return
        }
        windows[i].frame.x = x
        windows[i].frame.y = y
        onEvent?(.moved(id))
    }

    // raise moves the window to the front and focuses it.
    public func raise(_ id: WindowID) {
        calls.append(.raise(id))
        guard let i = index(id) else { return }
        var w = windows.remove(at: i)
        w.minimized = false
        windows.insert(w, at: 0)
        focusedID = id
        onEvent?(.focused(id))
    }

    // minimize hides the window from scans and drops its focus.
    public func minimize(_ id: WindowID) {
        calls.append(.minimize(id))
        guard let i = index(id) else { return }
        windows[i].minimized = true
        if focusedID == id {
            focusedID = nil
        }
    }

    // isMinimized reports whether the window is minimized, false when it is gone.
    public func isMinimized(_ id: WindowID) -> Bool {
        index(id).map { windows[$0].minimized } ?? false
    }

    // minimized returns those of ids that are minimized, as the Mac answers.
    public func minimized(_ ids: [WindowID]) -> [WindowID] {
        ids.filter { isMinimized($0) }
    }

    // unminimize shows the minimized window at frame and leaves the focus where it is.
    public func unminimize(_ id: WindowID, to frame: Frame) {
        calls.append(.unminimize(id, frame))
        guard let i = index(id), windows[i].minimized else { return }
        windows[i].minimized = false
        windows[i].frame = frame
        onEvent?(.shown(id))
    }

    // fold minimizes the window from outside the store, as a system does, and records no call. at is
    // where the store then reads the window, as Windows parks a minimized window off screen, nil to
    // keep the frame it had.
    public func fold(_ id: WindowID, at: Frame? = nil) {
        guard let i = index(id) else { return }
        windows[i].minimized = true
        windows[i].frame = at ?? windows[i].frame
        if focusedID == id {
            focusedID = nil
        }
    }

    // close removes the window.
    public func close(_ id: WindowID) {
        calls.append(.close(id))
        guard let i = index(id), !(forgetsMinimized && windows[i].minimized) else { return }
        windows.removeAll { $0.id == id }
        if focusedID == id {
            focusedID = nil
        }
        onEvent?(.destroyed(id))
    }

    // hit returns the front-most window on screen whose frame holds p.
    public func hit(_ p: Point) -> WindowID? {
        windows.first { w in
            !w.minimized && p.x >= w.frame.x && p.x < w.frame.x + w.frame.w && p.y >= w.frame.y
                && p.y < w.frame.y + w.frame.h
        }?.id
    }

    // title returns the window's title, nil when it is gone.
    public func title(_ id: WindowID) -> String? {
        window(id)?.title
    }

    // exitFullScreen records the call; fake windows are never full screen.
    public func exitFullScreen(_ id: WindowID) {
        calls.append(.exitFullScreen(id))
    }

    // alive lists the ids of every window that still exists, minimized or not.
    public func alive() -> Set<WindowID> {
        Set(windows.map(\.id))
    }

    // index returns the position of the window with id, nil when it is gone.
    private func index(_ id: WindowID) -> Int? {
        windows.firstIndex { $0.id == id }
    }
}
