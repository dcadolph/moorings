import AppKit
import ApplicationServices

import MooringsCore
import MooringsEngine
import os

// axWindowID reads the CGWindowID behind a window element. It is private to the system but has
// been stable since macOS 10.6, and every window manager relies on it.
@_silgen_name("_AXUIElementGetWindow")
private func axWindowID(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

extension Screens {
    // current reads the attached screens.
    static func current() -> Screens {
        let screens = NSScreen.screens
        let primary = screens.first?.frame.height ?? 0
        let flip = { (r: NSRect) in Frame(x: r.minX, y: primary - r.maxY, w: r.width, h: r.height) }
        let full = screens.map { flip($0.frame) }
        return Screens(full: full, usable: screens.map { flip($0.visibleFrame) })
    }
}

// Windows reads and moves other apps' windows through Accessibility.
@MainActor
final class Windows {
    // timeout caps how long one Accessibility call to a busy app may block the main thread.
    static let timeout: Float = 0.25
    // retryTimeout caps the scan's call to an app that failed its last scan, other than the front app,
    // so asking whether a hung app has recovered never holds the main thread long enough for the
    // system to turn the event taps off.
    static let retryTimeout: Float = 0.05

    // roundTrips counts the Accessibility calls this process has made that cross to another
    // process, so a caller can read it before and after a phase and take the difference.
    static var roundTrips = 0

    // logger writes the scan summary at debug level.
    private let logger = Logger(subsystem: "com.dcadolph.moorings", category: "windows")

    // elements maps each window a scan or read has seen to its element, kept until the window is gone
    // or its app quits, so a minimized window or one on another Space can still be acted on.
    private(set) var elements: [WindowID: AXUIElement] = [:]
    // confirmed holds each window the last scan kept, plus any read alone since, with the system
    // uptime at which the window server last showed it at the normal layer and owned by its app. An
    // app can move its own window off that layer (Float on Top) with no Accessibility notification,
    // so focused trusts a confirmation only for PassPlan.fullSeconds, the same gap the pass plan
    // allows between full reads, and asks the window server again after it.
    private var confirmed: [WindowID: Double] = [:]
    // listedAt is when the window server gave the list the last scan used, by system uptime, which a
    // scan that carries the list keeps.
    private var listedAt = -Double.infinity
    // zooms caches each window's green button rect with the frame it was read at, so it is asked
    // for again only when the window's size changes. The button sits in the title bar at a fixed
    // offset from the window's corner until the window's size or layout changes, and a full screen
    // toggle changes the size, so on a pure move the cached rect moves with the window exactly.
    private var zooms: [WindowID: (frame: Frame, rect: Frame?)] = [:]
    // apps caches the app element for each process.
    private var apps: [pid_t: AXUIElement] = [:]
    // idOf caches the id of each window element a scan read. A window element's id never changes
    // while the element is valid, so asking again each scan is a round trip spent on nothing. An app
    // a scan reads gets its entries from that read alone, so a closed window's entry goes with it.
    private var idOf: [AXUIElement: WindowID] = [:]
    // RunningApp is what a scan needs from one running app, cached so a pass asks the app nothing.
    private struct RunningApp {
        // app is the running app.
        let app: NSRunningApplication
        // bundle is the app's bundle id, which does not change while it runs.
        let bundle: String?
        // hidden is whether the app was hidden when a full pass last asked.
        var hidden: Bool
    }

    // running caches the running app for each process with an on-screen window, so a scan never walks
    // every running app and asks each for its process identifier.
    private var running: [pid_t: RunningApp] = [:]
    // scanned holds the processes the last scan read windows from.
    private(set) var scanned: Set<pid_t> = []
    // last holds each process's windows from the last scan, carried through a pass the app is too
    // busy to answer or that does not read it.
    private var last: [pid_t: [WindowInfo]] = [:]
    // listed holds each process's on-screen window frames from the window server at the last scan.
    private var listed: [pid_t: [WindowID: Frame]] = [:]
    // slow holds the processes whose last window read could not complete.
    private var slow: Set<pid_t> = []
    // stalls holds when each process last failed to answer an Accessibility call in time, by system
    // uptime, cleared when a scan reads it again.
    private(set) var stalls: [pid_t: Double] = [:]
    // misses holds how many scans in a row each process failed to answer, so a hung app is asked less
    // often the longer it stays hung.
    private(set) var misses: [pid_t: Int] = [:]
    // lastPlan is which apps the last scan read.
    private(set) var lastPlan: PassPlan = .full
    // focus is the front app and its focused window at the last scan that read the front app, so a
    // scan that carries the front app keeps its focus.
    private var focus: (pid: pid_t, id: WindowID?)?

    // lastFront is the last app other than moorings to come to the front, as the activation
    // notifications tell it.
    var lastFront: pid_t?
    // refusedIDs holds the windows whose position or size Accessibility reported it cannot set.
    private(set) var refusedIDs: Set<WindowID> = []
    // appWoke holds when each app last sent a window event or had a window moved by an action.
    var appWoke: [pid_t: Double] = [:]
    // echoes holds the frame a placement asked for each window, with when it did and where it read
    // back, so the window's own move events and the pass after read nothing the placement already
    // read. move sets it for a move from a known frame, which only placements make.
    var echoes: [WindowID: (frame: Frame, at: Double, read: Frame?)] = [:]
    // lastFull is when the last scan that read every app ran.
    private(set) var lastFull = -Double.infinity
    // Listing is one window on the window server list: its id, its owner and its frame.
    typealias Listing = (id: WindowID, pid: pid_t, frame: Frame)
    // list asks the window server for its list, front-most first.
    private let list: @MainActor () -> [Listing]
    // lookup asks the window server for one window as list would show it, nil when list would not.
    private let lookup: @MainActor (WindowID) -> Listing?
    // listing is the list the last scan used, which a pass woken by an action's own move carries.
    private var listing: [Listing] = []
    // lastScan is when the last scan ran, by system uptime.
    private var lastScan = -Double.infinity
    // readBack holds where each window placed since the last scan read back, so a carried list puts
    // it there.
    private var readBack: [WindowID: Frame] = [:]

    // init asks the window server for its list with list and for one window with lookup.
    init(
        list: @escaping @MainActor () -> [Listing] = Windows.onScreen,
        lookup: @escaping @MainActor (WindowID) -> Listing? = Windows.onScreen
    ) {
        self.list = list
        self.lookup = lookup
    }

    // front returns the front app, or the one before moorings when a link brought moorings forward.
    private var front: pid_t? {
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        return pid == ProcessInfo.processInfo.processIdentifier ? lastFront : pid
    }

    // trusted reports whether moorings has Accessibility access.
    var trusted: Bool { AXIsProcessTrusted() }

    // scan returns the movable windows on screen, front-most first, and the focused one. decide
    // picks the apps read through Accessibility from the window server's frames by process now, at
    // the last scan, the slow processes and the front app. Any app not read before is always read,
    // and every other app is carried from the last scan at its window server frames. The front app
    // is carried with its focus only when the last scan that read it saw it in front. carry uses the
    // last window server list, with the windows placed since at their new frames, instead of a new one.
    // tracked takes the front app from the activation notifications instead of asking LaunchServices.
    func scan(
        _ screens: Screens, carry: Bool = false, tracked: Bool = false,
        decide: (
            _ listed: [pid_t: [WindowID: Frame]], _ previous: [pid_t: [WindowID: Frame]], _ slow: Set<pid_t>,
            _ front: pid_t?
        ) -> PassPlan = { _, _, _, _ in .full }
    ) -> (windows: [WindowInfo], focused: WindowInfo?) {
        let tripsBefore = Self.roundTrips
        let startedAt = DispatchTime.now().uptimeNanoseconds
        let order = carry ? carried() : list()
        let rank = Dictionary(order.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { a, _ in a })
        let pids = Set(order.map(\.pid))
        var found: [WindowInfo] = []
        var seen: [WindowID: AXUIElement] = [:]
        var focusedID: WindowID?
        var byPid: [pid_t: [WindowInfo]] = [:]
        var readPids: Set<pid_t> = []
        var fresh: [AXUIElement: WindowID] = [:]
        scanned = []
        let front = tracked ? (lastFront ?? front) : front
        let frames = Dictionary(order.map { ($0.id, $0.frame) }, uniquingKeysWith: { a, _ in a })
        var now: [pid_t: [WindowID: Frame]] = [:]
        for w in order {
            now[w.pid, default: [:]][w.id] = w.frame
        }
        let plan = decide(now, listed, slow, front)
        listed = now
        listing = order
        lastScan = ProcessInfo.processInfo.systemUptime
        if !carry {
            listedAt = lastScan
        }
        readBack = [:]
        lastPlan = plan
        running = running.filter { pids.contains($0.key) }
        let me = ProcessInfo.processInfo.processIdentifier
        for pid in pids where pid != me {
            if running[pid] == nil, let app = NSRunningApplication(processIdentifier: pid) {
                running[pid] = RunningApp(app: app, bundle: app.bundleIdentifier, hidden: app.isHidden)
            } else if plan == .full, let app = running[pid]?.app {
                running[pid]?.hidden = app.isHidden
            }
            guard let cached = running[pid], let bundle = cached.bundle, !cached.hidden else { continue }
            let carry = { [self] in
                let carried = WindowInfo.carrying(last[pid] ?? [], frames: frames)
                for w in carried {
                    seen[w.id] = elements[w.id]
                }
                byPid[pid] = carried
                found += carried
            }
            // An app that failed to answer is not asked again until its stall lapses, so a hung app
            // costs one timeout per stall instead of one per scan. The front app is always asked.
            if stalled(pid), pid != front {
                carry()
                continue
            }
            if case let .apps(reads) = plan, !reads.contains(pid), let kept = last[pid],
                pid != front || focus?.pid == pid
            {
                if pid == front {
                    focusedID = focus?.id
                }
                let carried = WindowInfo.carrying(kept, frames: frames)
                for w in carried {
                    seen[w.id] = elements[w.id]
                }
                byPid[pid] = carried
                found += carried
                continue
            }
            let app = appElement(pid)
            scanned.insert(pid)
            let retry = misses[pid] != nil && pid != front
            if retry {
                AXUIElementSetMessagingTimeout(app, Self.retryTimeout)
            }
            let answer = Self.appWindows(app)
            if retry {
                AXUIElementSetMessagingTimeout(app, Self.timeout)
            }
            guard let read = answer else {
                slow.insert(pid)
                misses[pid, default: 0] += 1
                stall(pid)
                carry()
                continue
            }
            slow.remove(pid)
            stalls[pid] = nil
            misses[pid] = nil
            readPids.insert(pid)
            let windowID = { [self] (el: AXUIElement) -> WindowID? in
                if let known = fresh[el] ?? idOf[el] {
                    fresh[el] = known
                    return known
                }
                let asked = Self.id(el)
                fresh[el] = asked
                return asked
            }
            let main = read.main.flatMap(windowID)
            for el in read.windows {
                guard let id = windowID(el), rank[id] != nil,
                    let info = info(el, id: id, bundle: bundle, isMain: id == main, screens: screens)
                else { continue }
                seen[id] = el
                found.append(info)
                byPid[pid, default: []].append(info)
            }
            if pid == front {
                focusedID = read.focused.flatMap(windowID)
                focus = (pid, focusedID)
            }
        }
        idOf = idOf.filter { !readPids.contains(Self.pid($0.key) ?? -1) }.merging(fresh) { _, new in new }
        found = WindowInfo.promotingLone(found)
        last = byPid
        elements.merge(seen) { _, new in new }
        confirmed = Dictionary(uniqueKeysWithValues: seen.keys.map { ($0, max(confirmed[$0] ?? listedAt, listedAt)) })
        zooms = zooms.filter { seen[$0.key] != nil }
        found.sort { rank[$0.id, default: .max] < rank[$1.id, default: .max] }
        if let focusedID, let i = found.firstIndex(where: { $0.id == focusedID }) {
            found.insert(found.remove(at: i), at: 0)
        }
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - startedAt) / 1_000_000
        let planWord: String
        switch plan {
        case .full: planWord = "full"
        case let .apps(reads): planWord = "apps \(reads.count)"
        }
        let trips = Self.roundTrips - tripsBefore
        let ms = String(format: "%.1f", elapsed)
        let apps = scanned.count
        logger.debug(
            "scan \(planWord, privacy: .public) apps \(apps) windows \(found.count) trips \(trips) ms \(ms, privacy: .public)"
        )
        return (found, found.first { $0.id == focusedID })
    }

    // focused reads the front app's focused window alone, without a scan, and caches its element so
    // it can be moved. It returns nil when the window is not one a scan would keep, anything cannot be
    // read, or the front app is stalled, and the caller then scans. It skips the window server lookup
    // for a window confirmed within PassPlan.fullSeconds: the element came from the front app, so the
    // owner matches, and only the layer can have changed since, which an app does with no notification.
    func focused(_ screens: Screens) -> WindowInfo? {
        guard let pid = front, pid != ProcessInfo.processInfo.processIdentifier, !stalled(pid),
            let el = ask(appElement(pid), kAXFocusedWindowAttribute, pid: pid), let id = Self.id(el)
        else { return nil }
        let at = confirmed[id] ?? -.infinity
        let trusted = ProcessInfo.processInfo.systemUptime - at < PassPlan.fullSeconds
        return read(el, id: id, pid: pid, screens: screens, trusted: trusted)
    }

    // window reads the window with id alone, without a scan, when the store holds its element, and
    // returns nil otherwise or when it cannot be read. It always asks the window server, since menus
    // and clicks name a window they chose and a window a scan dropped may be named there.
    func window(_ id: WindowID, screens: Screens) -> WindowInfo? {
        guard let el = elements[id], let pid = Self.pid(el) else { return nil }
        return read(el, id: id, pid: pid, screens: screens)
    }

    // read describes window el with id of the app with pid as a scan would, and caches its element.
    // It returns nil when the app is hidden, stalled or has no bundle id, or when a scan would drop the
    // window. trusted skips asking the window server whether the window is on screen at the normal
    // layer and owned by pid, which focused passes only inside the confirmation bound. A lookup that
    // passes confirms the window again.
    private func read(_ el: AXUIElement, id: WindowID, pid: pid_t, screens: Screens, trusted: Bool = false)
        -> WindowInfo?
    {
        let looked = ProcessInfo.processInfo.systemUptime
        guard !stalled(pid), trusted || lookup(id)?.pid == pid else { return nil }
        if running[pid] == nil, let app = NSRunningApplication(processIdentifier: pid) {
            running[pid] = RunningApp(app: app, bundle: app.bundleIdentifier, hidden: app.isHidden)
        }
        guard let cached = running[pid], let bundle = cached.bundle, !cached.hidden else { return nil }
        let main = ask(appElement(pid), kAXMainWindowAttribute, pid: pid).flatMap { Self.id($0) }
        guard !stalled(pid), let info = info(el, id: id, bundle: bundle, isMain: id == main, screens: screens)
        else { return nil }
        elements[id] = el
        if !trusted {
            confirmed[id] = looked
        }
        return info
    }

    // explain returns one line per app with on-screen windows saying what the scan reads from it,
    // and why each of its windows is kept or dropped.
    func explain(_ screens: Screens) -> [String] {
        let order = list()
        let rank = Set(order.map(\.id))
        let pids = Set(order.map(\.pid))
        var out: [String] = []
        for running in NSWorkspace.shared.runningApplications where pids.contains(running.processIdentifier) {
            let bundle = running.bundleIdentifier ?? "?"
            let app = appElement(running.processIdentifier)
            let start = Date()
            var raw: CFTypeRef?
            Windows.roundTrips += 1
            let err = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &raw)
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            let els = raw as? [AXUIElement] ?? []
            let cg = order.filter { $0.pid == running.processIdentifier }.map(\.id)
            out.append(
                "app \(bundle) pid=\(running.processIdentifier) hidden=\(running.isHidden) ax=\(err.rawValue) \(ms)ms axWindows=\(els.count) cgWindows=\(cg)"
            )
            for el in els {
                guard let id = Self.id(el) else {
                    out.append("  drop: no window id")
                    continue
                }
                let why: String
                let traits = rank.contains(id) ? Self.traits(el).traits : WindowTraits()
                if !rank.contains(id) {
                    why = "drop: not on screen"
                } else if traits.role != kAXWindowRole {
                    why = "drop: role \(traits.role ?? "nil")"
                } else if !traits.document {
                    why = "drop: subrole \(traits.subrole ?? "nil")"
                } else if traits.minimized {
                    why = "drop: minimized"
                } else if traits.frame == nil {
                    why = "drop: no frame"
                } else {
                    why = "keep"
                }
                out.append("  window \(id) \(why)")
            }
        }
        return out
    }

    // move puts the window with id at frame with the writes MoveSteps picks from current, the frame
    // the window has now when the caller just read it. Without it, size goes first and again last, so
    // a window crossing displays lands at the size asked for.
    func move(_ id: WindowID, to frame: Frame, from current: Frame? = nil) {
        guard let el = elements[id] else { return }
        var size = CGSize(width: frame.w, height: frame.h)
        var origin = CGPoint(x: frame.x, y: frame.y)
        guard let sizeValue = AXValueCreate(.cgSize, &size), let originValue = AXValueCreate(.cgPoint, &origin) else {
            return
        }
        for step in MoveSteps.steps(from: current, to: frame) {
            Windows.roundTrips += 1
            let err =
                switch step {
                case .size: AXUIElementSetAttributeValue(el, kAXSizeAttribute as CFString, sizeValue)
                case .position: AXUIElementSetAttributeValue(el, kAXPositionAttribute as CFString, originValue)
                }
            if err == .attributeUnsupported {
                refusedIDs.insert(id)
            }
        }
    }

    // position moves the window with id so its top-left corner is at x and y, leaving its size alone.
    func position(_ id: WindowID, x: Double, y: Double) {
        var origin = CGPoint(x: x, y: y)
        guard let el = elements[id], let value = AXValueCreate(.cgPoint, &origin) else { return }
        Windows.roundTrips += 1
        AXUIElementSetAttributeValue(el, kAXPositionAttribute as CFString, value)
    }

    // resize sets the size of the window with id and leaves its position to whatever is moving it.
    func resize(_ id: WindowID, w: Double, h: Double) {
        var size = CGSize(width: w, height: h)
        guard let el = elements[id], let value = AXValueCreate(.cgSize, &size) else { return }
        Windows.roundTrips += 1
        AXUIElementSetAttributeValue(el, kAXSizeAttribute as CFString, value)
    }

    // enhancedUIKey is the app attribute VoiceOver and some apps set, which makes an app animate its
    // own resizing and land off the frame asked for.
    static let enhancedUIKey = "AXEnhancedUserInterface" as CFString

    // slide moves the window with id from start to frame through Behavior.steps over
    // Behavior.animationTime, then lands it exactly with move(_:to:enhancedUI:).
    func slide(_ id: WindowID, from start: Frame, to frame: Frame, enhancedUI mode: EnhancedUIMode) {
        let steps = Behavior.steps(from: start, to: frame)
        let pause = Behavior.animationTime / Double(steps.count - 1)
        for f in steps.dropFirst().dropLast() {
            move(id, to: f)
            Thread.sleep(forTimeInterval: pause)
        }
        move(id, to: frame, enhancedUI: mode)
    }

    // move puts the window with id at frame with its app's Enhanced UI off for the move, and turns it
    // back on afterward when mode says to. current is the frame the window has now, when known.
    func move(_ id: WindowID, to frame: Frame, enhancedUI mode: EnhancedUIMode, from current: Frame? = nil) {
        var pid: pid_t = 0
        guard let el = elements[id], AXUIElementGetPid(el, &pid) == .success else {
            move(id, to: frame, from: current)
            return
        }
        let app = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        Windows.roundTrips += 1
        let on =
            AXUIElementCopyAttributeValue(app, Self.enhancedUIKey, &value) == .success
            && (value as? Bool) == true
        if on {
            Windows.roundTrips += 1
            AXUIElementSetAttributeValue(app, Self.enhancedUIKey, kCFBooleanFalse)
        }
        move(id, to: frame, from: current)
        guard on else { return }
        let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        if Behavior.restoresEnhancedUI(mode, bundle: bundle, assistive: NSWorkspace.shared.isVoiceOverEnabled) {
            Windows.roundTrips += 1
            AXUIElementSetAttributeValue(app, Self.enhancedUIKey, kCFBooleanTrue)
        }
    }

    // dropEnhancedUI turns off the Enhanced UI of the app with pid.
    static func dropEnhancedUI(_ pid: pid_t) {
        Windows.roundTrips += 1
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), enhancedUIKey, kCFBooleanFalse)
    }

    // frame reads where the window with id is now, nil when it cannot be read. A window placed since
    // the last scan keeps the frame read, for a carried list.
    func frame(_ id: WindowID) -> Frame? {
        guard let f = elements[id].flatMap({ Self.frame($0) }) else { return nil }
        echoes[id]?.read = f
        if let e = echoes[id], e.at > lastScan {
            readBack[id] = f
        }
        return f
    }

    // carried returns the last window server list with each window placed since the last scan where
    // it read back, or where it was asked to go when it was not read.
    private func carried() -> [Listing] {
        listing.map { w in
            guard let e = echoes[w.id], e.at > lastScan else { return w }
            return (w.id, w.pid, readBack[w.id] ?? e.frame)
        }
    }

    // close presses the close button of the window with id.
    func close(_ id: WindowID) {
        guard let el = elements[id], let button = Self.element(el, kAXCloseButtonAttribute) else { return }
        Windows.roundTrips += 1
        AXUIElementPerformAction(button, kAXPressAction as CFString)
    }

    // cancel presses the Cancel button of the open or save panel with id and reports whether it
    // found one. Keys posted to the app miss the panel, which is served out of process.
    func cancel(_ id: WindowID) -> Bool {
        guard let el = elements[id],
            let button = Self.descendant(
                el, depth: 8,
                where: {
                    Self.string($0, kAXIdentifierAttribute) == "CancelButton"
                })
        else { return false }
        Windows.roundTrips += 1
        return AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
    }

    // descendant returns the first element under el, breadth first and at most depth levels down,
    // that match accepts.
    private static func descendant(_ el: AXUIElement, depth: Int, where match: (AXUIElement) -> Bool) -> AXUIElement? {
        var level = array(el, kAXChildrenAttribute)
        for _ in 0..<depth where !level.isEmpty {
            if let found = level.first(where: match) {
                return found
            }
            level = level.flatMap { array($0, kAXChildrenAttribute) }
        }
        return nil
    }

    // minimize sends the window with id to the Dock.
    func minimize(_ id: WindowID) {
        guard let el = elements[id] else { return }
        Windows.roundTrips += 1
        AXUIElementSetAttributeValue(el, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
    }

    // unminimize brings the window with id back from the Dock without activating its app, then
    // places it at frame. A window this session never read, such as one Moorings minimized before it
    // restarted, is found through its app first. A window it cannot find or bring back is logged.
    func unminimize(_ id: WindowID, to frame: Frame) {
        let cached = elements[id] != nil
        guard let el = elements[id] ?? adopt(id) else {
            let pid = Self.ownerPid(id)
            logger.notice(
                "window \(id): restore found no element, owner \(pid.map(String.init) ?? "unlisted", privacy: .public), stalled \(pid.map(self.stalled) ?? false)"
            )
            return
        }
        Windows.roundTrips += 1
        let err = AXUIElementSetAttributeValue(el, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        if err != .success {
            logger.notice("window \(id): restore refused, error \(err.rawValue), cached \(cached)")
        }
        move(id, to: frame)
    }

    // minimized returns those of ids whose Accessibility element says minimized, one read each,
    // skipping a window whose app is stalled.
    func minimized(_ ids: [WindowID]) -> [WindowID] {
        ids.filter { id in
            guard let el = elements[id] ?? adopt(id) else { return false }
            var raw: CFTypeRef?
            Windows.roundTrips += 1
            let err = AXUIElementCopyAttributeValue(el, kAXMinimizedAttribute as CFString, &raw)
            return err == .success && (raw as? Bool) == true
        }
    }

    // adopt finds the element of the window with id through the app that owns it, caches it, and
    // returns it, or nil when the window server no longer lists the window or its app is stalled.
    private func adopt(_ id: WindowID) -> AXUIElement? {
        guard let pid = Self.ownerPid(id), !stalled(pid),
            let found = Self.appWindows(appElement(pid))?.windows.first(where: { Self.id($0) == id })
        else { return nil }
        elements[id] = found
        return found
    }

    // owner returns the bundle of the app that owns the window with id, on screen or not, nil when the
    // window server does not list it or the app has no bundle id.
    func owner(_ id: WindowID) -> String? {
        Self.ownerPid(id).flatMap { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier }
    }

    // ownerPid returns the process that owns the window with id, on screen or not, nil when the window
    // server does not list it. Asking for the one window answers only for a window on screen, so a
    // minimized window or one on another Space is found in the full list.
    nonisolated static func ownerPid(_ id: WindowID) -> pid_t? {
        let one = CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(id)) as? [[String: Any]]
        if let pid = one?.first?[kCGWindowOwnerPID as String] as? pid_t {
            return pid
        }
        let all =
            CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        let entry = all?.first { ($0[kCGWindowNumber as String] as? WindowID) == id }
        return entry?[kCGWindowOwnerPID as String] as? pid_t
    }

    // title returns the title of the window with id, nil when the window is gone or its title is empty.
    func title(_ id: WindowID) -> String? {
        elements[id].flatMap { Self.string($0, kAXTitleAttribute) }.flatMap { $0.isEmpty ? nil : $0 }
    }

    // hit returns the window under p, in top-left coordinates, nil when no window is there. The window
    // of a stalled app is named from the window server list without asking the app.
    func hit(_ p: Point) -> WindowID? {
        if let top = top(at: CGPoint(x: p.x, y: p.y)), stalled(top.pid) {
            return top.id
        }
        return hit(CGPoint(x: p.x, y: p.y))?.id
    }

    // exitFullScreen asks the window with id to leave native fullscreen.
    func exitFullScreen(_ id: WindowID) {
        guard let el = elements[id] else { return }
        Windows.roundTrips += 1
        AXUIElementSetAttributeValue(el, "AXFullScreen" as CFString, kCFBooleanFalse)
    }

    // front returns the on-screen windows at the normal layer with their frames, front-most first.
    static func front() -> [(id: WindowID, frame: Frame)] {
        let list =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        return list.compactMap { entry in
            guard entry[kCGWindowLayer as String] as? Int == 0,
                let id = entry[kCGWindowNumber as String] as? WindowID,
                let bounds = entry[kCGWindowBounds as String] as? [String: Double],
                let x = bounds["X"], let y = bounds["Y"], let w = bounds["Width"], let h = bounds["Height"]
            else { return nil }
            return (id, Frame(x: x, y: y, w: w, h: h))
        }
    }

    // hit reads the element at p and the window it belongs to: the window's id, frame and green button
    // and the element's role. It returns nil when no window is there or the app whose window is on top
    // at p is stalled. It caches the window's element so window(_:screens:) can read it alone, as a
    // drag's first read does; that read applies the scan's keep rule, so caching confirms nothing.
    func hit(_ p: CGPoint) -> (id: WindowID, frame: Frame, button: Frame?, role: String?)? {
        guard let el = element(at: p, owner: top(at: p)?.pid) else { return nil }
        let role = Self.string(el, kAXRoleAttribute)
        guard let win = role == kAXWindowRole ? el : Self.element(el, kAXWindowAttribute), let id = Self.id(win),
            let frame = Self.frame(win)
        else { return nil }
        elements[id] = win
        return (id, frame, Self.element(win, kAXZoomButtonAttribute).flatMap { Self.frame($0) }, role)
    }

    // button reads the element at p and returns its window's id and the element's subrole, which names
    // a title bar button. top is the window on top at p. It returns nil when no window is there or
    // top's app is stalled.
    func button(_ p: CGPoint, top: WindowID) -> (id: WindowID, subrole: String?)? {
        guard let el = element(at: p, owner: lookup(top)?.pid), let win = Self.element(el, kAXWindowAttribute),
            let id = Self.id(win)
        else { return nil }
        return (id, Self.string(el, kAXSubroleAttribute))
    }

    // element asks for the element at p through the system-wide element, unless owner, the app whose
    // window is on top at p, is stalled. An owner that cannot answer in time is marked stalled.
    private func element(at p: CGPoint, owner: pid_t?) -> AXUIElement? {
        if let owner, stalled(owner) {
            return nil
        }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, Self.timeout)
        var found: AXUIElement?
        Windows.roundTrips += 1
        let err = AXUIElementCopyElementAtPosition(system, Float(p.x), Float(p.y), &found)
        if err == .cannotComplete, let owner {
            stall(owner)
        }
        return err == .success ? found : nil
    }

    // top returns the window on top at p on the window server list, nil when none is there.
    private func top(at p: CGPoint) -> Listing? {
        list().first {
            p.x >= $0.frame.x && p.x < $0.frame.x + $0.frame.w && p.y >= $0.frame.y && p.y < $0.frame.y + $0.frame.h
        }
    }

    // stallSeconds is how long a process that failed to answer in time is not asked again.
    static let stallSeconds = Pace.busySeconds
    // maxStallSeconds is the longest a hung app goes unasked by the scan.
    static let maxStallSeconds = 30.0

    // stallLength returns how long a process that failed misses scans in a row goes unasked:
    // stallSeconds, doubled for each miss after the first, at most maxStallSeconds.
    static func stallLength(_ misses: Int) -> Double {
        min(stallSeconds * pow(2, Double(max(misses - 1, 0))), maxStallSeconds)
    }

    // stalled reports whether the process with pid failed to answer an Accessibility call in time
    // within its stall length. Nothing asks it while stalled, the scan included unless it is the front
    // app, so a hung app costs one timeout per stall instead of one per call.
    func stalled(_ pid: pid_t) -> Bool {
        stalls[pid].map { ProcessInfo.processInfo.systemUptime - $0 < Self.stallLength(misses[pid] ?? 1) } ?? false
    }

    // stalledCount is how many processes are stalled now.
    var stalledCount: Int {
        stalls.keys.filter { stalled($0) }.count
    }

    // stall marks the process with pid as failing to answer in time at uptime at.
    func stall(_ pid: pid_t, at: Double = ProcessInfo.processInfo.systemUptime) {
        stalls[pid] = at
    }

    // ask returns an element attribute of el, which belongs to the process with pid, and marks the
    // process stalled when it cannot answer in time.
    private func ask(_ el: AXUIElement, _ attribute: String, pid: pid_t) -> AXUIElement? {
        var v: CFTypeRef?
        Windows.roundTrips += 1
        let err = AXUIElementCopyAttributeValue(el, attribute as CFString, &v)
        if err == .cannotComplete {
            stall(pid)
        }
        guard err == .success, let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(v, to: AXUIElement.self)
    }

    // raiseSettle is how long in seconds raise waits after activating an app before it raises the
    // window again, because activation can bring the app's previous main window back in front.
    static let raiseSettle = 0.15

    // raise brings the window with id to the front and activates its app. It makes the window its
    // app's main window and raises it, activates the app, then does both again once activation has
    // settled, since activating an app brings its main window forward.
    func raise(_ id: WindowID) {
        guard let el = elements[id] else { return }
        Self.makeFront(el)
        var pid: pid_t = 0
        guard AXUIElementGetPid(el, &pid) == .success,
            let app = NSRunningApplication(processIdentifier: pid)
        else { return }
        app.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.raiseSettle) {
            Self.makeFront(el)
        }
    }

    // makeFront makes el its app's main window and raises it.
    private static func makeFront(_ el: AXUIElement) {
        Windows.roundTrips += 1
        AXUIElementSetAttributeValue(el, kAXMainAttribute as CFString, kCFBooleanTrue)
        Windows.roundTrips += 1
        AXUIElementPerformAction(el, kAXRaiseAction as CFString)
    }

    // listed returns the id of every window in the window server's list, on any Space, with whether
    // it is on screen.
    static func listed() -> [WindowID: Bool] {
        let list =
            CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        var out: [WindowID: Bool] = [:]
        for entry in list ?? [] {
            guard let id = entry[kCGWindowNumber as String] as? WindowID else { continue }
            out[id] = entry[kCGWindowIsOnscreen as String] as? Bool ?? false
        }
        return out
    }

    // living returns the ids in listed less the off-screen ones destroyed reports. An app such as
    // TextEdit keeps a closed window in the window server's list until it quits, so the list alone
    // cannot tell a closed window from one minimized or on another Space.
    nonisolated static func living(_ listed: [WindowID: Bool], destroyed: (WindowID) -> Bool) -> Set<WindowID> {
        Set(listed.compactMap { id, onscreen in onscreen || !destroyed(id) ? id : nil })
    }

    // destroyed reports whether el belongs to a closed window. A closed window's element answers
    // every read as invalid, while one minimized or on another Space still answers.
    static func destroyed(_ el: AXUIElement) -> Bool {
        var value: CFTypeRef?
        Windows.roundTrips += 1
        return AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &value) == .invalidUIElement
    }

    // forget drops the cached elements, windows and frames of a process that quit.
    func forget(_ pid: pid_t) {
        elements = elements.filter { Self.pid($0.value).map { $0 != pid } ?? false }
        idOf = idOf.filter { Self.pid($0.key).map { $0 != pid } ?? false }
        apps[pid] = nil
        last[pid] = nil
        listed[pid] = nil
        slow.remove(pid)
        stalls[pid] = nil
        misses[pid] = nil
    }

    // pid returns the process that owns the window with id, nil when the store holds no element for it.
    func pid(_ id: WindowID) -> pid_t? {
        var pid: pid_t = 0
        guard let el = elements[id], AXUIElementGetPid(el, &pid) == .success else { return nil }
        return pid
    }

    // pid returns the process that owns el, nil when it cannot be read.
    static func pid(_ el: AXUIElement) -> pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(el, &pid) == .success ? pid : nil
    }

    // appElement returns the cached element for pid, with a short messaging timeout.
    private func appElement(_ pid: pid_t) -> AXUIElement {
        if let el = apps[pid] {
            return el
        }
        let el = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(el, Self.timeout)
        apps[pid] = el
        return el
    }

    // info describes window el, or returns nil when moorings may not move it: it is not a document
    // window, it is minimized, or its frame cannot be read. isMain is whether the app names el its
    // main window, which an app reports even while it is not active.
    private func info(_ el: AXUIElement, id: WindowID, bundle: String, isMain: Bool, screens: Screens) -> WindowInfo? {
        let (traits, zoomButton) = Self.traits(el)
        guard traits.movable, let frame = traits.frame else { return nil }
        var zoom = zooms[id]
        if let cached = zoom, cached.frame.w == frame.w, cached.frame.h == frame.h {
            if cached.frame != frame {
                let dx = frame.x - cached.frame.x, dy = frame.y - cached.frame.y
                zoom = (frame, cached.rect.map { Frame(x: $0.x + dx, y: $0.y + dy, w: $0.w, h: $0.h) })
                zooms[id] = zoom
            }
        } else {
            zoom = (frame, zoomButton.flatMap { Self.frame($0) })
            zooms[id] = zoom
        }
        return WindowInfo(
            id: id,
            bundle: bundle,
            frame: frame,
            onHost: screens.host != nil && screens.index(frame) == screens.host,
            isMain: isMain,
            isFilePanel: traits.filePanel,
            isFullScreen: traits.fullScreen,
            zoomRect: zoom?.rect
        )
    }

    // keeps reports whether the last scan kept the window with id.
    func keeps(_ id: WindowID?) -> Bool {
        id.map { confirmed[$0] != nil } ?? false
    }

    // backdate moves the confirmation of the window with id seconds into the past, so a test can
    // reach the end of the bound without waiting for it.
    func backdate(_ id: WindowID, by seconds: Double) {
        confirmed[id]? -= seconds
    }

    // eligible reports whether a scan would keep el by its kind: a document window or a file panel.
    static func eligible(_ el: AXUIElement) -> Bool {
        document(el) || filePanel(el)
    }

    // document reports whether el is a document window by the rule in WindowTraits, asking for the
    // zoom button only for a dialog.
    private static func document(_ el: AXUIElement) -> Bool {
        let subrole = string(el, kAXSubroleAttribute)
        let zoom = subrole == kAXDialogSubrole && element(el, kAXZoomButtonAttribute) != nil
        return WindowTraits(subrole: subrole, hasZoomButton: zoom).document
    }

    // filePanel reports whether el is an open or save panel, which AppKit names by AXIdentifier.
    private static func filePanel(_ el: AXUIElement) -> Bool {
        WindowTraits(identifier: string(el, kAXIdentifierAttribute)).filePanel
    }

    // traitNames are the attributes traits asks for, in the order it reads the answers.
    private static let traitNames = [
        kAXRoleAttribute, kAXSubroleAttribute, kAXMinimizedAttribute, kAXPositionAttribute, kAXSizeAttribute,
        "AXFullScreen", kAXZoomButtonAttribute, kAXIdentifierAttribute,
    ]

    // traits reads what decides whether el may be moved, and its zoom button, in one Accessibility
    // call. An attribute el lacks comes back as an error in its place and counts as missing. When the
    // app rejects the call as a whole, each attribute is asked on its own, unless it could not answer in
    // time, when every attribute counts as missing rather than wait out one timeout each.
    static func traits(_ el: AXUIElement) -> (traits: WindowTraits, zoomButton: AXUIElement?) {
        var raw: CFArray?
        let values: [CFTypeRef?]
        Windows.roundTrips += 1
        let err = AXUIElementCopyMultipleAttributeValues(el, traitNames as CFArray, [], &raw)
        if err == .success, let list = raw as [AnyObject]?, list.count == traitNames.count {
            values = list.map { present($0) }
        } else if err == .cannotComplete {
            values = traitNames.map { _ in nil }
        } else {
            values = traitNames.map { value(el, $0) }
        }
        let zoom = values[6].flatMap {
            CFGetTypeID($0) == AXUIElementGetTypeID() ? unsafeDowncast($0, to: AXUIElement.self) : nil
        }
        let traits = WindowTraits(
            role: values[0] as? String,
            subrole: values[1] as? String,
            minimized: values[2] as? Bool ?? false,
            fullScreen: values[5] as? Bool ?? false,
            identifier: values[7] as? String,
            hasZoomButton: zoom != nil,
            frame: frame(position: values[3], size: values[4])
        )
        return (traits, zoom)
    }

    // appNames are the attributes appWindows reads from an app in one round trip, in this order.
    private static let appNames = [kAXWindowsAttribute, kAXMainWindowAttribute, kAXFocusedWindowAttribute]

    // appWindows reads app's windows, main window and focused window in one round trip instead of
    // three, with the rule traits uses for what each slot holds. It returns nil when the app cannot
    // answer in time, which stalls it once per scan as a single read would, and reads the three one
    // at a time when the batched call fails for any other reason.
    static func appWindows(_ app: AXUIElement) -> (windows: [AXUIElement], main: AXUIElement?, focused: AXUIElement?)? {
        var raw: CFArray?
        Windows.roundTrips += 1
        let err = AXUIElementCopyMultipleAttributeValues(app, appNames as CFArray, [], &raw)
        let values: [CFTypeRef?]
        if err == .success, let list = raw as [AnyObject]?, list.count == appNames.count {
            values = list.map { present($0) }
        } else if err == .cannotComplete {
            return nil
        } else {
            var one: CFTypeRef?
            Windows.roundTrips += 1
            if AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &one) == .cannotComplete {
                return nil
            }
            values = [one, value(app, kAXMainWindowAttribute), value(app, kAXFocusedWindowAttribute)]
        }
        let element = { (v: CFTypeRef?) -> AXUIElement? in
            v.flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? unsafeDowncast($0, to: AXUIElement.self) : nil }
        }
        return (values[0] as? [AXUIElement] ?? [], element(values[1]), element(values[2]))
    }

    // present returns v, or nil when it is the error or null a multiple-attribute read puts in place of
    // an attribute it could not read.
    private static func present(_ v: AnyObject) -> CFTypeRef? {
        if v is NSNull {
            return nil
        }
        if CFGetTypeID(v) == AXValueGetTypeID(), AXValueGetType(unsafeDowncast(v, to: AXValue.self)) == .axError {
            return nil
        }
        return v
    }

    // onScreen returns the on-screen windows at the normal layer, front-most first, with their
    // owners and frames.
    static func onScreen() -> [Listing] {
        let list =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        return list.compactMap { entry in
            guard entry[kCGWindowLayer as String] as? Int == 0,
                let id = entry[kCGWindowNumber as String] as? WindowID,
                let pid = entry[kCGWindowOwnerPID as String] as? pid_t,
                let b = entry[kCGWindowBounds as String] as? [String: Double]
            else { return nil }
            return (id, pid, Frame(x: b["X"] ?? 0, y: b["Y"] ?? 0, w: b["Width"] ?? 0, h: b["Height"] ?? 0))
        }
    }

    // onScreen returns the window with id as onScreen() would list it, nil when it would not: off
    // screen, not at the normal layer, or gone. It asks the window server for that window alone.
    static func onScreen(_ id: WindowID) -> Listing? {
        guard
            let entry = (CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(id)) as? [[String: Any]])?
                .first,
            entry[kCGWindowNumber as String] as? WindowID == id, entry[kCGWindowLayer as String] as? Int == 0,
            entry[kCGWindowIsOnscreen as String] as? Bool == true,
            let pid = entry[kCGWindowOwnerPID as String] as? pid_t,
            let b = entry[kCGWindowBounds as String] as? [String: Double]
        else { return nil }
        return (id, pid, Frame(x: b["X"] ?? 0, y: b["Y"] ?? 0, w: b["Width"] ?? 0, h: b["Height"] ?? 0))
    }

    // id returns the window id of el.
    static func id(_ el: AXUIElement) -> WindowID? {
        var id: CGWindowID = 0
        Windows.roundTrips += 1
        return axWindowID(el, &id) == .success && id != 0 ? WindowID(id) : nil
    }

    // value returns an attribute of el.
    private static func value(_ el: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        Windows.roundTrips += 1
        return AXUIElementCopyAttributeValue(el, attribute as CFString, &value) == .success ? value : nil
    }

    // string returns a string attribute of el.
    private static func string(_ el: AXUIElement, _ attribute: String) -> String? {
        value(el, attribute) as? String
    }

    // bool returns a boolean attribute of el, false when it cannot be read.
    private static func bool(_ el: AXUIElement, _ attribute: String) -> Bool {
        value(el, attribute) as? Bool ?? false
    }

    // element returns an element attribute of el.
    private static func element(_ el: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let v = value(el, attribute), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(v, to: AXUIElement.self)
    }

    // array returns an element list attribute of el.
    private static func array(_ el: AXUIElement, _ attribute: String) -> [AXUIElement] {
        value(el, attribute) as? [AXUIElement] ?? []
    }

    // frame returns el's position and size in global top-left coordinates.
    static func frame(_ el: AXUIElement) -> Frame? {
        frame(position: value(el, kAXPositionAttribute), size: value(el, kAXSizeAttribute))
    }

    // frame makes a frame from a position and a size value, nil when either is missing or not a point
    // and a size.
    private static func frame(position: CFTypeRef?, size: CFTypeRef?) -> Frame? {
        guard let p = position, let s = size,
            CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID()
        else { return nil }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(p, to: AXValue.self), .cgPoint, &origin),
            AXValueGetValue(unsafeDowncast(s, to: AXValue.self), .cgSize, &size)
        else { return nil }
        return Frame(x: origin.x, y: origin.y, w: size.width, h: size.height)
    }
}

// Windows is the Mac WindowStore. Its witnesses run on the main actor, where the engine lives.
extension Windows: @preconcurrency WindowStore {
    // scan reads every app when full, otherwise the apps PassPlan picks: those that woke or changed
    // since the last scan, the front app, and every app when a full read is due. A scan that is not
    // full takes the front app from the activation notifications, since an activation wakes a full
    // one.
    func scan(_ screens: Screens, full: Bool) -> Scan {
        let t = ProcessInfo.processInfo.systemUptime
        appWoke = appWoke.filter { t - $0.value < Pace.settleSeconds }
        echoes = echoes.filter { t - $0.value.at < Pace.settleSeconds }
        let echoed = echoes.mapValues(\.frame)
        let carry = PassPlan.carries(
            now: t, forced: full, lastFull: lastFull, lastScan: lastScan, woke: appWoke,
            placed: echoes.mapValues(\.at), listed: Set(listing.map(\.id)))
        let read = scan(screens, carry: carry, tracked: !full) { [self] listed, previous, slow, front in
            PassPlan.plan(
                now: t, forced: full, lastFull: lastFull, woke: appWoke,
                listed: listed, previous: previous, slow: slow, front: front, echoes: echoed)
        }
        if lastPlan == .full {
            lastFull = t
        }
        return Scan(windows: read.windows, focused: read.focused)
    }

    // move places the window. A move with no last frame is a hold or a step back and goes plain, as
    // the passes always moved; a placement from its last frame handles the app's Enhanced UI as
    // behavior says, and slides there when behavior animates.
    func move(_ id: WindowID, to frame: Frame, from: Frame?, behavior: Behaviors) {
        guard let from else {
            move(id, to: frame)
            return
        }
        echoes[id] = (frame, ProcessInfo.processInfo.systemUptime, nil)
        if behavior.animate {
            slide(id, from: from, to: frame, enhancedUI: behavior.enhancedUI)
        } else {
            move(id, to: frame, enhancedUI: behavior.enhancedUI, from: from)
        }
    }

    // refused lists the windows Accessibility would not move or size.
    var refused: Set<WindowID> { refusedIDs }

    // alive lists the ids of every window on any space, and drops the elements of windows that are
    // gone. An off-screen window whose element this store holds counts only while the element still
    // answers. One it never held counts while the window server lists it.
    func alive() -> Set<WindowID> {
        let held = elements
        let ids = Self.living(Self.listed()) { id in held[id].map(Self.destroyed) ?? false }
        elements = elements.filter { ids.contains($0.key) }
        idOf = idOf.filter { ids.contains($0.value) }
        return ids
    }

    // ready reports whether moorings has Accessibility access.
    var ready: Bool { trusted }
}

// MacScreens is the Mac ScreenSource: the attached displays plus the notch and Stage Manager reads.
@MainActor
final class MacScreens: @preconcurrency ScreenSource {
    // ttl is how long a quirks read is reused for the same screens, so one burst of actions reads
    // the system once.
    static let ttl: Duration = .seconds(2)

    // read reads the quirks for the given screens.
    private let read: (Screens) -> ScreenQuirks
    // now reads the clock that ages a cached read.
    private let now: () -> ContinuousClock.Instant
    // cached holds the last read, the frames it was read for, and when.
    private var cached: (full: [Frame], at: ContinuousClock.Instant, quirks: ScreenQuirks)?

    // init builds a MacScreens that reads the system.
    convenience init() {
        self.init(read: MacScreens.system, now: { .now })
    }

    // init builds a MacScreens with the given reader and clock.
    init(read: @escaping (Screens) -> ScreenQuirks, now: @escaping () -> ContinuousClock.Instant) {
        self.read = read
        self.now = now
    }

    // current reads the attached screens.
    func current() -> Screens {
        Screens.current()
    }

    // quirks returns the last read while the screens match and it is under ttl old, else reads again.
    func quirks(_ screens: Screens) -> ScreenQuirks {
        let t = now()
        if let c = cached, c.full == screens.full, c.at.duration(to: t) < Self.ttl {
            return c.quirks
        }
        let q = read(screens)
        cached = (screens.full, t, q)
        return q
    }

    // facts reads each display's name, maker and model numbers, pixels, and scale from the NSScreen
    // whose frame it is. A display gone since screens was read keeps its frame alone.
    func facts(_ screens: Screens) -> [DisplayFacts] {
        let all = NSScreen.screens
        let primary = all.first?.frame.height ?? 0
        return screens.full.map { full in
            guard
                let s = all.first(where: {
                    Frame(x: $0.frame.minX, y: primary - $0.frame.maxY, w: $0.frame.width, h: $0.frame.height) == full
                })
            else { return DisplayFacts(points: full, pixelWidth: full.w, pixelHeight: full.h, scale: 1) }
            let scale = s.backingScaleFactor
            let number = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            let id = number.map { CGDirectDisplayID($0.uint32Value) }
            let mode = id.flatMap { CGDisplayCopyDisplayMode($0) }
            return DisplayFacts(
                name: s.localizedName, vendor: id.map { String(CGDisplayVendorNumber($0)) } ?? "",
                model: id.map { String(CGDisplayModelNumber($0)) } ?? "", points: full,
                pixelWidth: mode.map { Double($0.pixelWidth) } ?? full.w * scale,
                pixelHeight: mode.map { Double($0.pixelHeight) } ?? full.h * scale, scale: scale)
        }
    }

    // system reads the notched screens, the screens showing the Stage Manager strip and its side.
    private static func system(_ screens: Screens) -> ScreenQuirks {
        let right = Self.stageOnRight()
        let notched = Set(NSScreen.screens.indices.filter { NSScreen.screens[$0].safeAreaInsets.top > 0 })
        return ScreenQuirks(notched: notched, staged: Self.staged(screens.full, right: right), stageOnRight: right)
    }

    // windowManagerDefaults holds the WindowManager defaults, kept so a read does not build them.
    private static let windowManagerDefaults = UserDefaults(suiteName: "com.apple.WindowManager")
    // dockDefaults holds the Dock defaults, kept so a read does not build them.
    private static let dockDefaults = UserDefaults(suiteName: "com.apple.dock")

    // windowManager reads a Stage Manager setting from the WindowManager defaults.
    private static func windowManager(_ key: String) -> Bool? {
        windowManagerDefaults?.object(forKey: key) as? Bool
    }

    // stageOnRight reports whether the Stage Manager strip sits on the right: with the Dock on the
    // left, or with the Dock at the bottom in a right-to-left language.
    private static func stageOnRight() -> Bool {
        switch dockDefaults?.string(forKey: "orientation") {
        case "left": true
        case "right": false
        default: Locale.current.language.characterDirection == .rightToLeft
        }
    }

    // staged lists the screens showing the Stage Manager strip: Stage Manager is on, the strip is not
    // set to hide, and at least two WindowManager windows sit at the screen's strip edge. One alone
    // can be the window being dragged.
    private static func staged(_ full: [Frame], right: Bool) -> Set<Int> {
        guard windowManager("GloballyEnabled") == true, windowManager("AutoHide") != true else { return [] }
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        var counts: [Int: Int] = [:]
        for entry in list where entry[kCGWindowOwnerName as String] as? String == "WindowManager" {
            guard let b = entry[kCGWindowBounds as String] as? [String: Double],
                let x = b["X"], let y = b["Y"], let w = b["Width"], let h = b["Height"]
            else { continue }
            let rows = full.indices.filter { full[$0].y <= y && y + h <= full[$0].y + full[$0].h }
            let edge = { (i: Int) in right ? abs(full[i].x + full[i].w - (x + w)) : abs(x - full[i].x) }
            if let i = rows.min(by: { edge($0) < edge($1) }) {
                counts[i, default: 0] += 1
            }
        }
        return Set(counts.filter { $0.value >= 2 }.keys)
    }
}
