import WinSDK

import MooringsCore
import MooringsEngine

extension Screens {
    // current reads the attached monitors. Only probes change minAspect.
    static func current(minAspect: Double = Layout.minAspect) -> Screens {
        let monitors = Monitor.all()
        return Screens(
            full: monitors.map(\.full), usable: monitors.map(\.usable), minAspect: minAspect,
            scales: monitors.map(\.scale))
    }

    // hostLine names the host, its kind, and its scale for the probes and the report.
    var hostLine: String {
        "host: \(host.map(String.init) ?? "none") ultrawide \(isUltrawide) scale \(hostScale)"
    }
}

// Insets is how far a window's rect reaches past its visible frame on each edge, the invisible
// resize border Windows 10 and 11 draw outside the frame.
struct Insets: Equatable {
    // left is the border width on the left edge.
    var left = 0.0
    // top is the border height on the top edge.
    var top = 0.0
    // right is the border width on the right edge.
    var right = 0.0
    // bottom is the border height on the bottom edge.
    var bottom = 0.0
}

// WinWindows reads and moves other apps' top-level windows through Win32.
final class WinWindows: WindowStore {
    // frameHost is the image that hosts every packaged app's frame window.
    static let frameHost = "applicationframehost.exe"
    // coreWindowClass is the class of a packaged app's content window inside its frame.
    static let coreWindowClass = "Windows.UI.Core.CoreWindow"
    // accessDenied is ERROR_ACCESS_DENIED, which SetWindowPos returns for an elevated window.
    static let accessDenied: DWORD = 5

    // deltas caches each window's insets from its last placement.
    private(set) var deltas: [WindowID: Insets] = [:]
    // elevated holds windows that refused a move with access denied this session.
    private(set) var elevated: Set<WindowID> = []
    // corrects is false only in the probe's negative control, which places without the insets.
    var corrects = true

    // move places the window's visible frame at frame, restoring it first when it is maximized.
    func move(_ id: WindowID, to frame: Frame) {
        guard let hwnd = Self.hwnd(id) else { return }
        if IsZoomed(hwnd) {
            _ = ShowWindow(hwnd, SW_RESTORE)
        }
        guard corrects else {
            place(hwnd, id, frame, Insets())
            return
        }
        let cached = deltas[id] ?? Self.insets(hwnd) ?? Insets()
        guard place(hwnd, id, frame, cached) else { return }
        guard let now = Self.insets(hwnd) else { return }
        deltas[id] = now
        if now != cached {
            place(hwnd, id, frame, now)
        }
    }

    // position moves the window's visible frame to x, y and keeps its size.
    func position(_ id: WindowID, x: Double, y: Double) {
        guard let f = frame(id) else { return }
        move(id, to: Frame(x: x, y: y, w: f.w, h: f.h))
    }

    // resize sizes the window's visible frame to w by h and keeps its origin.
    func resize(_ id: WindowID, w: Double, h: Double) {
        guard let f = frame(id) else { return }
        move(id, to: Frame(x: f.x, y: f.y, w: w, h: h))
    }

    // frame returns the window's visible frame, nil when it is gone.
    func frame(_ id: WindowID) -> Frame? {
        Self.hwnd(id).flatMap(Self.bounds)
    }

    // place sets hwnd's rect so its visible frame lands on frame given its insets, and reports
    // whether Windows took it. Access denied marks the window elevated.
    @discardableResult
    private func place(_ hwnd: HWND, _ id: WindowID, _ frame: Frame, _ d: Insets) -> Bool {
        let x = Int32((frame.x - d.left).rounded()), y = Int32((frame.y - d.top).rounded())
        let w = Int32((frame.w + d.left + d.right).rounded())
        let h = Int32((frame.h + d.top + d.bottom).rounded())
        if SetWindowPos(hwnd, nil, x, y, w, h, UINT(SWP_NOZORDER | SWP_NOACTIVATE)) {
            return true
        }
        if GetLastError() == Self.accessDenied {
            elevated.insert(id)
        }
        return false
    }

    // scan returns the movable windows on screens front-most first, and the focused one. Win32 reads
    // every window in one walk, so full changes nothing.
    func scan(_ screens: Screens, full: Bool) -> Scan {
        let read = Self.scan(screens: screens)
        return Scan(windows: read.windows, focused: read.focused)
    }

    // move places the window's visible frame at frame. Windows has no Enhanced UI or animation to
    // honor, so behavior and from change nothing.
    func move(_ id: WindowID, to frame: Frame, from: Frame?, behavior: Behaviors) {
        move(id, to: frame)
    }

    // raise brings the window to the foreground, joining the foreground thread's input when Windows
    // refuses the plain call.
    func raise(_ id: WindowID) {
        guard let hwnd = Self.hwnd(id) else { return }
        bringForward(hwnd)
    }

    // minimize sends the window to the taskbar.
    func minimize(_ id: WindowID) {
        guard let hwnd = Self.hwnd(id) else { return }
        _ = ShowWindow(hwnd, SW_MINIMIZE)
    }

    // isMinimized reports whether the window is minimized, false when it is gone.
    func isMinimized(_ id: WindowID) -> Bool {
        guard let hwnd = Self.hwnd(id) else { return false }
        return IsIconic(hwnd)
    }

    // minimized returns those of ids that are minimized.
    func minimized(_ ids: [WindowID]) -> [WindowID] {
        ids.filter { isMinimized($0) }
    }

    // unminimize shows the minimized window without activating it, then places it at frame.
    func unminimize(_ id: WindowID, to frame: Frame) {
        guard let hwnd = Self.hwnd(id), IsIconic(hwnd) else { return }
        _ = ShowWindow(hwnd, SW_SHOWNOACTIVATE)
        move(id, to: frame)
    }

    // close asks the window to close as its close button would.
    func close(_ id: WindowID) {
        guard let hwnd = Self.hwnd(id) else { return }
        _ = PostMessageW(hwnd, UINT(WM_CLOSE), 0, 0)
    }

    // refused lists the windows that refused a move as elevated.
    var refused: Set<WindowID> { elevated }

    // alive lists the ids of every top-level window.
    func alive() -> Set<WindowID> {
        Set(Self.topLevel().map(Self.id))
    }

    // ready is always true: Windows asks for no grant to move another app's window.
    var ready: Bool { true }

    // hit returns the top-level window under p, nil when the desktop or nothing is there.
    func hit(_ p: Point) -> WindowID? {
        guard let child = WindowFromPoint(POINT(x: LONG(p.x.rounded()), y: LONG(p.y.rounded()))),
            let top = GetAncestor(child, WinWatcher.root), top != GetDesktopWindow(), top != GetShellWindow()
        else { return nil }
        return Self.id(top)
    }

    // title returns the window's caption, nil when the window is gone or has none.
    func title(_ id: WindowID) -> String? {
        guard let hwnd = Self.hwnd(id), IsWindow(hwnd) else { return nil }
        var buffer = [WCHAR](repeating: 0, count: 512)
        let n = GetWindowTextW(hwnd, &buffer, Int32(buffer.count))
        guard n > 0 else { return nil }
        return String(decoding: buffer[0..<Int(n)], as: UTF16.self)
    }

    // exitFullScreen does nothing: Windows has no full screen mode a window can be asked to leave.
    func exitFullScreen(_ id: WindowID) {}

    // hwnd returns the handle behind id.
    static func hwnd(_ id: WindowID) -> HWND? {
        HWND(bitPattern: UInt(id))
    }

    // insets returns how far hwnd's rect reaches past its visible frame, nil when either is
    // unknown.
    static func insets(_ hwnd: HWND) -> Insets? {
        var r = RECT()
        guard GetWindowRect(hwnd, &r), let f = bounds(hwnd) else { return nil }
        let outer = Frame(r)
        let right = outer.x + outer.w - (f.x + f.w), bottom = outer.y + outer.h - (f.y + f.h)
        return Insets(left: f.x - outer.x, top: f.y - outer.y, right: right, bottom: bottom)
    }

    // scan returns the movable windows front-most first, and the foreground window among them.
    static func scan(screens: Screens) -> (windows: [WindowInfo], focused: WindowInfo?) {
        var windows: [WindowInfo] = []
        var mains: Set<String> = []
        for hwnd in topLevel() {
            guard var info = describe(hwnd, screens: screens) else { continue }
            info.isMain = mains.insert(info.bundle).inserted
            windows.append(info)
        }
        let focused = GetForegroundWindow().flatMap { fg in windows.first { $0.id == id(fg) } }
        return (windows, focused)
    }

    // id returns the window id of hwnd.
    static func id(_ hwnd: HWND) -> WindowID {
        WindowID(UInt(bitPattern: hwnd))
    }

    // describe returns what a pass needs to know about hwnd, nil when it is not a movable window.
    static func describe(_ hwnd: HWND, screens: Screens) -> WindowInfo? {
        guard IsWindowVisible(hwnd), !IsIconic(hwnd), GetWindow(hwnd, UINT(GW_OWNER)) == nil,
            !cloaked(hwnd), let frame = bounds(hwnd)
        else { return nil }
        let exStyle = GetWindowLongPtrW(hwnd, GWL_EXSTYLE)
        if exStyle & LONG_PTR(WS_EX_TOOLWINDOW) != 0 {
            return nil
        }
        let style = GetWindowLongPtrW(hwnd, GWL_STYLE)
        let caption = style & LONG_PTR(WS_CAPTION) == LONG_PTR(WS_CAPTION)
        let screen = screens.index(frame)
        let fills = screen.map { screens.full[$0] == frame } ?? false
        guard caption || fills, let bundle = bundle(hwnd) else { return nil }
        return WindowInfo(
            id: id(hwnd), bundle: bundle, frame: frame,
            onHost: screen != nil && screen == screens.host, isMain: false,
            isFullScreen: fills && !caption)
    }

    // topLevel returns every top-level window in z order, front-most first.
    static func topLevel() -> [HWND] {
        let found = HandleList()
        let context = LPARAM(Int(bitPattern: Unmanaged.passUnretained(found).toOpaque()))
        _ = EnumWindows(
            { hwnd, context in
                let raw = UnsafeRawPointer(bitPattern: Int(context))!
                if let hwnd {
                    Unmanaged<HandleList>.fromOpaque(raw).takeUnretainedValue().handles.append(hwnd)
                }
                return true
            }, context)
        return withExtendedLifetime(found) { found.handles }
    }

    // children returns every child window of parent.
    static func children(_ parent: HWND) -> [HWND] {
        let found = HandleList()
        let context = LPARAM(Int(bitPattern: Unmanaged.passUnretained(found).toOpaque()))
        _ = EnumChildWindows(
            parent,
            { hwnd, context in
                let raw = UnsafeRawPointer(bitPattern: Int(context))!
                if let hwnd {
                    Unmanaged<HandleList>.fromOpaque(raw).takeUnretainedValue().handles.append(hwnd)
                }
                return true
            }, context)
        return withExtendedLifetime(found) { found.handles }
    }

    // cloaked reports whether DWM hides hwnd, as it does windows on other virtual desktops and
    // suspended packaged apps.
    static func cloaked(_ hwnd: HWND) -> Bool {
        var value: DWORD = 0
        let size = DWORD(MemoryLayout<DWORD>.size)
        let attribute = DWORD(DWMWA_CLOAKED.rawValue)
        return DwmGetWindowAttribute(hwnd, attribute, &value, size) >= 0 && value != 0
    }

    // bounds returns hwnd's visible frame without the invisible resize border, nil when DWM has
    // none or it is empty.
    static func bounds(_ hwnd: HWND) -> Frame? {
        var r = RECT()
        let size = DWORD(MemoryLayout<RECT>.size)
        let attribute = DWORD(DWMWA_EXTENDED_FRAME_BOUNDS.rawValue)
        guard DwmGetWindowAttribute(hwnd, attribute, &r, size) >= 0,
            r.right > r.left, r.bottom > r.top
        else { return nil }
        return Frame(r)
    }

    // bundle returns the identity a slot stores for hwnd's app: the packaged app's user model id
    // when hwnd is a frame host window, else the lowercased image path.
    static func bundle(_ hwnd: HWND) -> String? {
        let pid = processID(hwnd)
        guard let image = image(pid) else { return nil }
        guard image.hasSuffix("\\" + frameHost) else { return image }
        for child in children(hwnd) where className(child) == coreWindowClass {
            let childPID = processID(child)
            if childPID != pid, let id = aumid(childPID) ?? self.image(childPID) {
                return id
            }
        }
        return image
    }

    // processID returns the id of the process that owns hwnd.
    static func processID(_ hwnd: HWND) -> DWORD {
        var pid: DWORD = 0
        _ = GetWindowThreadProcessId(hwnd, &pid)
        return pid
    }

    // image returns the lowercased full path of pid's executable, nil when it cannot be read.
    static func image(_ pid: DWORD) -> String? {
        guard let process = OpenProcess(DWORD(PROCESS_QUERY_LIMITED_INFORMATION), false, pid) else {
            return nil
        }
        defer { _ = CloseHandle(process) }
        var buffer = [WCHAR](repeating: 0, count: 32768)
        var size = DWORD(buffer.count)
        guard QueryFullProcessImageNameW(process, 0, &buffer, &size) else { return nil }
        return String(decoding: buffer[..<Int(size)], as: UTF16.self).lowercased()
    }

    // aumid returns pid's application user model id, nil when it is not a packaged app.
    static func aumid(_ pid: DWORD) -> String? {
        guard let process = OpenProcess(DWORD(PROCESS_QUERY_LIMITED_INFORMATION), false, pid) else {
            return nil
        }
        defer { _ = CloseHandle(process) }
        var length: UINT32 = 0
        _ = GetApplicationUserModelId(process, &length, nil)
        guard length > 1 else { return nil }
        var buffer = [WCHAR](repeating: 0, count: Int(length))
        guard GetApplicationUserModelId(process, &length, &buffer) == 0 else { return nil }
        return String(decoding: buffer[..<(Int(length) - 1)], as: UTF16.self)
    }

    // className returns hwnd's window class name.
    static func className(_ hwnd: HWND) -> String {
        var buffer = [WCHAR](repeating: 0, count: 256)
        let n = GetClassNameW(hwnd, &buffer, Int32(buffer.count))
        return String(decoding: buffer[..<Int(max(n, 0))], as: UTF16.self)
    }
}

// HandleList collects window handles inside an enumeration callback.
final class HandleList {
    // handles holds the handles found so far.
    var handles: [HWND] = []
}

// WinScreens is the Windows ScreenSource. Monitor.fake stands in for the monitors when a probe sets it.
final class WinScreens: ScreenSource {
    // minAspect is the ratio a monitor needs to count as ultrawide. Only probes change it.
    let minAspect: Double

    // init counts a monitor at least minAspect wide as ultrawide.
    init(minAspect: Double = Layout.minAspect) {
        self.minAspect = minAspect
    }

    // current reads the attached monitors.
    func current() -> Screens {
        Screens.current(minAspect: minAspect)
    }

    // quirks is .none: Windows has no notch or Stage Manager.
    func quirks(_ screens: Screens) -> ScreenQuirks {
        .none
    }

    // displaySetKey names each display in screens by its device name and full frame, sorted, so a
    // workspace tied to a set of monitors comes back only on those monitors, even when two sets share
    // their frames. A frame no attached monitor has keeps an empty device name.
    func displaySetKey(_ screens: Screens) -> String {
        let monitors = Monitor.all()
        return screens.full.map { f in
            "\(monitors.first { $0.full == f }?.device ?? "")@\(Workspaces.signature([f]))"
        }.sorted().joined(separator: " ")
    }

    // facts names each monitor from the device Windows lists for it and gives its frame in pixels and,
    // divided by its scale, in points. A frame no attached monitor has keeps its frame alone.
    func facts(_ screens: Screens) -> [DisplayFacts] {
        let monitors = Monitor.all()
        return screens.full.map { f in
            guard let m = monitors.first(where: { $0.full == f }) else {
                return DisplayFacts(points: f, pixelWidth: f.w, pixelHeight: f.h, scale: 1)
            }
            let device = Monitor.describe(m.device)
            let codes = DisplayFacts.pnp(device.id)
            let s = m.scale
            return DisplayFacts(
                name: device.name, vendor: codes.vendor, model: codes.model,
                points: Frame(x: f.x / s, y: f.y / s, w: f.w / s, h: f.h / s), pixelWidth: f.w, pixelHeight: f.h,
                scale: s)
        }
    }
}
