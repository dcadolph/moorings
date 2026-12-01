import Foundation

import MooringsCore
import MooringsEngine

// FakeHost is the ContractHost over FakeWindows and a FakeClock: its windows allow 300 by 200 at the
// least, and waiting advances the clock in 10 ms steps.
public final class FakeHost: ContractHost {
    // windows is the store the host opens windows in.
    public let windows: FakeWindows
    // clock is the clock waiting advances.
    public let clock: FakeClock
    // source holds the displays.
    private let source: FakeScreens
    // keys receives the presses the host makes, nil when the host makes none.
    public var keys: FakeKeys?
    // store is the store the host rewrites from outside, nil when it rewrites none.
    public var store: FakeStore?
    // drag is the follower the host's drags feed, nil when the host drags nothing.
    public var drag: DragFollower?
    // opened lists the windows the host opened.
    private var opened: [WindowID] = []
    // returnsWindows is whether the fake system puts a window back on its display when that display
    // comes back, as macOS often does and Windows does when it remembers the monitor. Both ways are
    // run, since Moorings cannot know which a system will do.
    public var returnsWindows = true
    // minimizesWindows is whether the fake system minimizes each window on a display that goes away
    // and leaves it minimized when that display comes back, as Windows does by default, in place of
    // moving it to the main display.
    public var minimizesWindows = false
    // mainTakesWindows is whether the fake system moves each window on the old main display to the new
    // main display at the same offset when another display becomes main, though the old one stays
    // attached, as the Mac runner did when the Arzopa became main beside the Samsung.
    public var mainTakesWindows = false
    // parked is where Windows reports a minimized window: far off screen at the size of its caption.
    public static let parked = Frame(x: -32000, y: -32000, w: 160, h: 28)
    // pixels makes the fake system report frames as pixels at each display's scale, as Windows does,
    // in place of points, as the Mac does.
    public var pixels = false
    // started is the displays the host had before its first attach, nil until then.
    private var started: Screens?
    // names names each display now attached, in the order of the screens, so a display that only
    // moved or changed size keeps its windows.
    private var names: [String] = []
    // exiled holds each window the system moved off a display that went away: that display's name and
    // full frame, and the window's frame on it. A window mainTakesWindows moved is not held here, since
    // its display never went away.
    private var exiled: [WindowID: (name: String, display: Frame, frame: Frame)] = [:]

    // init builds a host on windows, clock and screens.
    public init(windows: FakeWindows, clock: FakeClock, screens: FakeScreens) {
        self.windows = windows
        self.clock = clock
        source = screens
    }

    // minimum is 300 by 200, the size every host window allows at the least.
    public var minimum: (w: Double, h: Double)? { (300, 200) }

    // now is the fake clock's time.
    public var now: Double { clock.now }

    // screens returns the fake displays.
    public func screens() -> Screens {
        source.current()
    }

    // open adds a host window, main only when it is the host's first.
    public func open() -> WindowID? {
        let id = windows.add(
            bundle: "contract.host", frame: Frame(x: 600, y: 300, w: 800, h: 600), isMain: opened.isEmpty,
            minW: 300, minH: 200)
        opened.append(id)
        return id
    }

    // openRefusing adds a window that refuses every move.
    public func openRefusing() -> WindowID? {
        let id = windows.add(bundle: "contract.refusing", frame: Frame(x: 700, y: 400, w: 500, h: 400), refuses: true)
        opened.append(id)
        return id
    }

    // wait advances the clock in 10 ms steps until done or the deadline.
    public func wait(until deadline: Double, _ done: () -> Bool) -> Bool {
        while !done() {
            guard clock.now < deadline else { return false }
            clock.advance(to: min(deadline, clock.now + 0.01))
        }
        return true
    }

    // finish closes every window the host opened.
    public func finish() {
        for id in opened {
            windows.close(id)
        }
        opened = []
        exiled = [:]
    }

    // press hands the press to keys, when the host has them.
    public func press(_ key: GrabKey) -> Bool {
        guard let keys else { return false }
        keys.press(key)
        return true
    }

    // knownApp is the app FakeApps knows by default.
    public var knownApp: String? { "contract.host" }

    // nudge moves the window 10 points right outside the store.
    public func nudge(_ id: WindowID) -> Bool {
        guard var f = windows.frame(id) else { return false }
        f.x += 10
        windows.nudge(id, to: f)
        return true
    }

    // touchChoices rewrites store with a gap of 3, when the host has one.
    public func touchChoices() -> Bool {
        guard let store else { return false }
        var c = Choices()
        c.gapPx = 3
        store.rewrite(c)
        return true
    }

    // spoilChoices spoils store with payload, when the host has one.
    public func spoilChoices(_ payload: Data) -> Bool {
        guard let store else { return false }
        store.spoil(payload)
        return true
    }

    // choicesAside is what store moved aside, when the host has one.
    public func choicesAside() -> Data? {
        store?.aside
    }
}

extension FakeHost: ScenarioHost {
    // dragSteps is how many pointer moves a fake drag makes.
    static let dragSteps = 20

    // drag moves the window by to minus from the way a person drags it by the title bar: the follower
    // hears the press at from, then at each step the window and the pointer move together, the clock
    // advances a thirtieth of a second, and the follower hears the point with held; then it hears the
    // release.
    public func drag(_ id: WindowID, from: Point, to: Point, held: Modifiers) -> Bool {
        guard let drag, let start = windows.frame(id) else { return false }
        let offset = Point(x: to.x - from.x, y: to.y - from.y)
        drag.began(window: id, moving: true, at: from)
        for i in 1...Self.dragSteps {
            let t = Double(i) / Double(Self.dragSteps)
            var f = start
            f.x += offset.x * t
            f.y += offset.y * t
            windows.nudge(id, to: f)
            clock.advance(by: 1.0 / 30)
            drag.moved(Point(x: from.x + offset.x * t, y: from.y + offset.y * t), held: held)
        }
        drag.ended(held: held)
        return true
    }

    // place moves the window to frame outside the store.
    public func place(_ id: WindowID, at frame: Frame) -> Bool {
        guard windows.frame(id) != nil else { return false }
        windows.nudge(id, to: frame)
        return true
    }

    // attach sets the displays to rig, or to the ones the host started with when rig is nil, the way
    // a system does. The new displays come first. Each window on a display that is still attached
    // moves with it, kept inside it when the display shrank. Each window on a display that went away
    // moves to the main display at the same offset, kept inside it, and when returnsWindows is set it
    // returns to where it sat once that display comes back. When minimizesWindows is set such a window
    // is minimized instead, read at parked as on Windows, and stays minimized. With no display left
    // nothing moves. The screen change is heard last, after the moves.
    public func attach(_ rig: DisplayRig?) -> Bool {
        if started == nil {
            started = source.screens
            names = source.screens.full.indices.map { "start \($0)" }
        }
        let old = source.screens
        let oldNames = names
        let new = rig?.screens(pixels: pixels) ?? started!
        names = rig.map { $0.panels.map(\.panel.name) } ?? started!.full.indices.map { "start \($0)" }
        source.screens = new
        for w in windows.windows where !w.minimized && exiled[w.id] == nil {
            guard let i = old.index(w.frame) else { continue }
            if let j = names.firstIndex(of: oldNames[i]) {
                let main = mainTakesWindows && i == 0 && j != 0
                let moved = Self.carry(w.frame, from: old.full[i], to: main ? new.usable[0] : new.full[j])
                if moved != w.frame {
                    windows.nudge(w.id, to: moved)
                }
                continue
            }
            if minimizesWindows, !new.full.isEmpty {
                windows.fold(w.id, at: Self.parked)
                continue
            }
            exiled[w.id] = (oldNames[i], old.full[i], w.frame)
            if let main = new.usable.first {
                windows.nudge(w.id, to: Self.carry(w.frame, from: old.full[i], to: main))
            }
        }
        for (id, e) in exiled.sorted(by: { $0.key < $1.key }) {
            guard let j = names.firstIndex(of: e.name) else { continue }
            exiled[id] = nil
            if returnsWindows, windows.frame(id) != nil {
                windows.nudge(id, to: Self.carry(e.frame, from: e.display, to: new.full[j]))
            }
        }
        windows.onEvent?(.screensChanged)
        return true
    }

    // carry moves f from display to the same offset from area's corner, shrunk to fit and kept inside.
    static func carry(_ f: Frame, from display: Frame, to area: Frame) -> Frame {
        let moved = Frame(x: area.x + f.x - display.x, y: area.y + max(0, f.y - display.y), w: f.w, h: f.h)
        return Geometry.clamp(moved, area)
    }
}
