import MooringsCore

// DisplayMemory remembers where each free window sat under each set of displays, and when a set it has
// seen comes back, such as the Arzopa plugged in again or the monitors waking, it puts every free
// window back where it sat there. A window the owner dragged or placed with an action while the
// displays were different stays where the owner put it, and a workspace tied to the set, or one
// marked to come back on any change, recalls in its place. It needs no saved workspace.
public final class DisplayMemory {
    // sets is how many sets of displays the memory keeps, the most recently seen first.
    static let sets = 8

    // platform reads and moves the windows and the displays, and logs.
    private let platform: Platform
    // anchors names the pinned windows and when an action last moved each window.
    private let anchors: Anchors
    // settle waits for the displays to stay unchanged before putting windows back.
    private let settle: any Scheduler
    // frames maps each set of displays, by its key, to where each free window last sat under it.
    private var frames: [String: [WindowID: Frame]] = [:]
    // order lists the keys in frames, the most recently seen first.
    private var order: [String] = []
    // current is the key of the set the memory records under, empty while a change is settling.
    private var current: String
    // hosts maps each set's key to the full frame of the display that hosted under it.
    private var hosts: [String: Frame] = [:]
    // leftAt maps each set's key to when the displays last left it.
    private var leftAt: [String: Double] = [:]
    // left is the key of the set the displays last left, empty before the first change.
    private var left = ""
    // last maps each window to its frame at the last pass, to see the owner drag it.
    private var last: [WindowID: Frame] = [:]
    // draggedAt maps each window the owner dragged to when the drag ended.
    private var draggedAt: [WindowID: Double] = [:]

    // init builds a memory on platform and anchors, recording under the displays attached now.
    public init(platform: Platform, anchors: Anchors) {
        self.platform = platform
        self.anchors = anchors
        settle = platform.timers.scheduler()
        current = platform.screens.displaySetKey(platform.screens.current())
    }

    // remembered returns where the memory holds each window under the set with key, for the tests.
    public func remembered(_ key: String) -> [WindowID: Frame] {
        frames[key] ?? [:]
    }

    // seen records each free window in list under the displays in screens after a pass, once the
    // displays have settled into a set, and notes a window the owner dragged. A pass while no
    // display is attached or while a change settles records nothing, so the system's own moves never
    // overwrite where a window sat.
    public func seen(_ list: [WindowInfo], screens: Screens, held: Bool) {
        let free = list.filter { !$0.isFilePanel && !$0.isFullScreen && !anchors.pinned($0) }
        for w in free {
            if held, let f = last[w.id], !Actions.near(f, w.frame, tolerance: Actions.tolerance) {
                draggedAt[w.id] = platform.clock.now
            }
            last[w.id] = w.frame
        }
        guard !screens.full.isEmpty, !current.isEmpty,
            platform.screens.displaySetKey(screens) == current
        else { return }
        record(free, screens)
    }

    // record keeps where each free window in list sits under the current set and which display in
    // screens hosts it, and makes that set the most recently seen.
    private func record(_ free: [WindowInfo], _ screens: Screens) {
        var kept = frames[current] ?? [:]
        for w in free where !anchors.stashed.contains(w.id) {
            kept[w.id] = w.frame
        }
        frames[current] = kept
        hosts[current] = screens.host.map { screens.full[$0] }
        order.removeAll { $0 == current }
        order.insert(current, at: 0)
        for key in order.dropFirst(Self.sets) {
            frames[key] = nil
            hosts[key] = nil
        }
        order = Array(order.prefix(Self.sets))
    }

    // screensChanged stops recording and puts the windows back once the displays have stayed unchanged
    // for the workspaces' settle time, so a burst of changes from a wake or a loose cable settles once.
    public func screensChanged() {
        if !current.isEmpty {
            leftAt[current] = platform.clock.now
            left = current
        }
        current = ""
        settle.schedule(at: platform.clock.now + WorkspaceKeeper.settleSeconds) { [weak self] in
            self?.restore()
        }
    }

    // restore records under the set of displays attached now and puts each free window back: where it
    // last sat under that set when the memory has seen it there, or else, when the system moved it off
    // a host that is still attached, where it sat on that host. It leaves a window the owner dragged
    // or placed with an action since the displays changed, and moves nothing when a workspace will
    // recall for the set or Moorings is paused. It returns how many windows it moved.
    @discardableResult
    func restore() -> Int {
        let screens = platform.screens.current()
        guard !screens.full.isEmpty else { return 0 }
        let key = platform.screens.displaySetKey(screens)
        current = key
        let list = platform.windows.scan(screens, full: true).windows
        let free = list.filter { !$0.isFilePanel && !$0.isFullScreen && !anchors.pinned($0) }
        guard !anchors.choices.paused, !recalls(key) else {
            record(free, screens)
            return 0
        }
        var moved = 0
        var now: [WindowInfo] = []
        for var w in free {
            if let f = target(w, key, screens), !Actions.near(w.frame, f, tolerance: Actions.tolerance) {
                platform.windows.move(w.id, to: f, from: nil, behavior: anchors.choices.behavior)
                w.frame = f
                moved += 1
            }
            now.append(w)
        }
        record(now, screens)
        if moved > 0 {
            platform.log.note(.organize, "display memory put \(moved) windows back where they sat on these displays")
        }
        return moved
    }

    // target returns where free window w goes back under the set with key, nil when it stays: where it
    // last sat under that set, or else its spot on the host under the set the displays left, carried
    // to the same offset on that host, when the host is attached again at the same size and the system
    // moved w off it. A stashed window, and one the owner dragged or placed with an action since the
    // displays left the set, stays.
    private func target(_ w: WindowInfo, _ key: String, _ screens: Screens) -> Frame? {
        guard !anchors.stashed.contains(w.id) else { return nil }
        if let f = frames[key]?[w.id] {
            return owned(w.id, since: leftAt[key]) ? nil : f
        }
        guard let was = hosts[left], let f = frames[left]?[w.id], let i = screens.host,
            Self.holds(was, f), !owned(w.id, since: leftAt[left])
        else { return nil }
        let host = screens.full[i]
        guard host.w == was.w, host.h == was.h, !Self.holds(host, w.frame) else { return nil }
        return Frame(x: host.x + f.x - was.x, y: host.y + f.y - was.y, w: f.w, h: f.h)
    }

    // owned reports whether the owner dragged the window with id or placed it with an action since
    // time since, and always when since is nil, since the displays never left that set.
    private func owned(_ id: WindowID, since: Double?) -> Bool {
        guard let since else { return true }
        return (draggedAt[id] ?? -.infinity) >= since || (anchors.savedAt[id] ?? -.infinity) >= since
    }

    // holds reports whether display holds the center of frame f.
    static func holds(_ display: Frame, _ f: Frame) -> Bool {
        let x = f.x + f.w / 2
        let y = f.y + f.h / 2
        return x >= display.x && x < display.x + display.w && y >= display.y && y < display.y + display.h
    }

    // recalls reports whether a workspace recalls when the set with key comes back: one tied to it, or
    // one marked to come back on any change.
    private func recalls(_ key: String) -> Bool {
        let all = anchors.choices.workspaces
        return all.values.contains { $0.setup == key } || !Workspaces.recalling(all).isEmpty
    }

    // dragged notes that the owner dragged the window with id, so a set of displays coming back
    // leaves it where the owner put it.
    public func dragged(_ id: WindowID) {
        draggedAt[id] = platform.clock.now
    }

    // prune forgets the windows that are gone.
    public func prune(alive: Set<WindowID>) {
        for key in frames.keys {
            frames[key] = frames[key]?.filter { alive.contains($0.key) }
        }
        last = last.filter { alive.contains($0.key) }
        draggedAt = draggedAt.filter { alive.contains($0.key) }
    }
}
