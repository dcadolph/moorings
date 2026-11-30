import MooringsCore
import MooringsEngine

// The display scenarios plug, unplug, rearrange and rescale displays under a pinned window and a free
// one, and prove the layout comes back each time. Every host that can change its displays runs the
// same steps with the same numbers: the fakes, the Mac on virtual displays, and Windows on the
// Virtual Display Driver.
extension Scenarios {
    // settleSeconds is how long a display change may take to settle: the system's own moves, the
    // pass that answers them, and a workspace recall's settle.
    static let settleSeconds = 4.0
    // wiggles is how many times the cable wiggle plugs or unplugs the Arzopa.
    static let wiggles = 6
    // wiggleSeconds is the time between two wiggles.
    static let wiggleSeconds = 0.15

    // displays lists every display scenario by name with the features it needs, in the order run
    // runs them.
    public static let displays: [(name: String, needs: Engine.Features, run: @Sendable (Stage) -> Void)] = [
        ("displayHostPick", [], displayHostPick),
        ("displayPlugKeepsLayout", [], displayPlugKeepsLayout),
        ("displayOsShuffle", [], displayOsShuffle),
        ("displayCableWiggle", [], displayCableWiggle),
        ("displayRescale", [], displayRescale),
        ("displayUltrawideUnplug", [], displayUltrawideUnplug),
        ("displaySleepWake", [], displaySleepWake),
        ("displayTiedRecall", .workspaces, displayTiedRecall),
    ]

    // displayHostPick attaches every arrangement and proves the display the rig names hosts: the
    // ultrawide wherever it sits and whichever display is main, and the widest display when no
    // ultrawide is attached.
    static func displayHostPick(_ s: Stage) {
        for rig in DisplayRig.arrangements {
            guard s.attach(rig) else { return }
            let screens = s.host.screens()
            let want = rig.expectHost.flatMap(rig.full)
            let got = screens.host.map { screens.full[$0] }
            let name = rig.expectHost ?? "none"
            s.measure("\(rig.name): \(screens.full.count) displays, host \(got.map(spot) ?? "none")")
            if screens.full.count != rig.panels.count {
                s.fail("the host lists every display a rig attaches", "\(rig.name): \(screens.full.count) listed")
            }
            if !Contract.near(got, want) {
                s.fail(
                    "the display a rig names hosts",
                    "\(rig.name): want \(name) at \(Contract.show(want)), got \(Contract.show(got))")
            }
        }
        _ = s.attach(nil)
    }

    // displayPlugKeepsLayout pins a window and keeps a free one in the channel on the ultrawide, then
    // plugs the Arzopa in each arrangement and unplugs it again. Each time the pin must sit on its
    // strip and the free window in the channel within the settle time, and when the host's usable
    // frame did not change, neither window may move at all.
    static func displayPlugKeepsLayout(_ s: Stage) {
        guard s.attach(.ultrawide), let (pin, free) = s.pinAndFree() else { return }
        let rigs = DisplayRig.arrangements.filter { $0.expectHost == Panel.ultrawide.name && $0.others.count == 1 }
        for rig in rigs {
            for (step, target) in [(rig.name, rig), ("\(rig.name), unplugged", DisplayRig.ultrawide)] {
                let before = s.host.screens().hostFrame
                let t0 = s.host.now
                let k = s.moves.count
                guard s.attach(target) else { return }
                guard s.layoutHolds(pin, free, step) else { return }
                let moved = s.movesSince(k, pin.id, free.id)
                s.measure("\(step): last move \(seconds(s.lastMove(k, after: t0))) s after the change, \(moved) moves")
                if Contract.near(before, s.host.screens().hostFrame), moved > 0 {
                    s.fail(
                        "a display change that leaves the host's area alone moves no window",
                        "\(step): \(s.whoMoved(k, pin, free))")
                }
            }
        }
        _ = s.attach(nil)
    }

    // displayOsShuffle proves a pin the system moves during a display change, with the host left the
    // same, goes back to its strip and is not let go as if dragged by hand.
    static func displayOsShuffle(_ s: Stage) {
        guard s.attach(DisplayRig.withArzopa(.right)), let (pin, free) = s.pinAndFree() else { return }
        s.hold(graceSeconds)
        let arzopa = s.host.screens().full.first { $0.w == Panel.arzopa.w && $0.h == Panel.arzopa.h }
        let away = arzopa.map { Frame(x: $0.x + 100, y: $0.y + 100, w: 600, h: 400) }
        guard let away, s.place(pin.id, at: away, "pin moved by the system") else { return }
        guard s.attach(DisplayRig.withArzopa(.left)) else { return }
        guard s.layoutHolds(pin, free, "Arzopa moved from the right to the left") else { return }
        if s.engine.anchors.isReleased(pin.id) {
            s.fail("a pin the system moves during a display change stays anchored", "released")
        }
        _ = s.attach(nil)
    }

    // displayCableWiggle plugs and unplugs the Arzopa six times, 150 ms apart, as a loose cable does,
    // and proves neither window moves, since the host never changed, and the layout holds after.
    static func displayCableWiggle(_ s: Stage) {
        guard s.attach(.ultrawide), let (pin, free) = s.pinAndFree() else { return }
        let k = s.moves.count
        let passes0 = s.passes.count
        for k in 0..<wiggles {
            guard s.attach(k % 2 == 0 ? DisplayRig.withArzopa(.right) : .ultrawide) else { return }
            s.hold(wiggleSeconds)
        }
        guard s.layoutHolds(pin, free, "after the wiggle") else { return }
        s.hold(1)
        let moved = s.movesSince(k, pin.id, free.id)
        s.measure("\(wiggles) wiggles: \(s.passes.count - passes0) passes, \(moved) moves")
        if moved > 0 {
            s.fail("a cable wiggle on a display that does not host moves no window", s.whoMoved(k, pin, free))
        }
        if s.engine.anchors.isReleased(pin.id) {
            s.fail("a cable wiggle lets no pin go", "released")
        }
        _ = s.attach(nil)
    }

    // displayRescale switches the ultrawide to its scaled mode and back, and proves the strip keeps its
    // share of the screen and the free window stays in the channel.
    static func displayRescale(_ s: Stage) {
        guard s.attach(.ultrawide), let (pin, free) = s.pinAndFree() else { return }
        guard let share = s.share(pin.id) else { return }
        for (step, rig) in [
            ("scaled to 3840x1080", DisplayRig("ultrawide scaled to 3840x1080", main: .ultrawideScaled)),
            ("back to 5120x1440", DisplayRig.ultrawide),
        ] {
            guard s.attach(rig), s.layoutHolds(pin, free, step), let now = s.share(pin.id) else { return }
            s.measure("\(step): strip share \(percent(now)), was \(percent(share))")
            if abs(now - share) > 0.005 {
                s.fail(
                    "a rescaled host keeps the strip's share within half a percent",
                    "\(step): \(percent(now)) vs \(percent(share))")
            }
        }
        _ = s.attach(nil)
    }

    // displayUltrawideUnplug unplugs the ultrawide with the Arzopa attached, proves the Arzopa takes
    // over anchoring, then plugs the ultrawide back and proves the pin and the free window return to
    // where they were on it.
    static func displayUltrawideUnplug(_ s: Stage) {
        let both = DisplayRig.withArzopa(.right)
        guard s.attach(both), let (pin, free) = s.pinAndFree() else { return }
        let was = (s.frame(pin.id), s.frame(free.id))
        guard s.attach(.arzopa), s.layoutHolds(pin, free, "ultrawide unplugged, Arzopa hosts") else { return }
        s.note("pin on the Arzopa", s.frame(pin.id))
        guard s.attach(both), s.layoutHolds(pin, free, "ultrawide plugged back") else { return }
        s.comesBack([(pin.id, was.0), (free.id, was.1)], "ultrawide plugged back")
        _ = s.attach(nil)
    }

    // displaySleepWake sleeps the displays two ways, every display gone and only the externals gone
    // with the laptop open, the first only on a host that can take every display away, and proves nothing moves while no display is attached and every window is
    // back where it was after the wake.
    static func displaySleepWake(_ s: Stage) {
        let desk = DisplayRig(
            "laptop main, ultrawide above, Arzopa right", main: .laptop,
            [.init(.ultrawide, .above), .init(.arzopa, .right)])
        for (step, rig, asleep) in [
            ("every display asleep", DisplayRig.withArzopa(.right), DisplayRig.none),
            ("externals asleep, laptop open", desk, DisplayRig("laptop alone", main: .laptop)),
        ] {
            guard s.attach(rig), let (pin, free) = s.pinAndFree() else { return }
            let was = (s.frame(pin.id), s.frame(free.id))
            s.hold(reactSeconds)
            if asleep.main != nil {
                guard s.attach(asleep) else { return }
            } else if !s.host.attach(asleep) {
                s.measure("\(step): not run, this host always keeps one display")
                s.host.finish()
                continue
            }
            let k = s.moves.count
            s.hold(settleSeconds)
            if asleep.main == nil, s.movesSince(k, pin.id, free.id) > 0 {
                s.fail("nothing moves while no display is attached", s.whoMoved(k, pin, free))
            }
            guard s.attach(rig), s.layoutHolds(pin, free, "\(step), awake") else { return }
            s.comesBack([(pin.id, was.0), (free.id, was.1)], "\(step), awake")
            s.host.finish()
        }
        _ = s.attach(nil)
    }

    // displayTiedRecall puts a free window on the Arzopa, saves a workspace tied to the two displays,
    // unplugs the Arzopa and plugs it back, and proves the window returns to its frame on the Arzopa.
    static func displayTiedRecall(_ s: Stage) {
        let both = DisplayRig.withArzopa(.right)
        guard s.attach(both), let pad = s.open("window on the Arzopa") else { return }
        let screens = s.host.screens()
        guard let arzopa = screens.usable.first(where: { $0.w == Panel.arzopa.w }) else {
            s.fail("the host lists the Arzopa", "\(screens.usable)")
            return
        }
        let spot = Frame(x: arzopa.x + 200, y: arzopa.y + 100, w: 900, h: 600)
        guard s.place(pad.id, at: spot, "window on the Arzopa"),
            s.host.wait(until: s.host.now + 1, { Contract.near(s.frame(pad.id), spot) })
        else {
            s.fail("the store reads the window on the Arzopa within 1 s", Contract.show(s.frame(pad.id)))
            return
        }
        s.engine.workspaces.saveWorkspace("displays")
        s.engine.workspaces.tie("displays")
        guard s.attach(.ultrawide) else { return }
        s.hold(settleSeconds)
        s.note("window with the Arzopa unplugged", s.frame(pad.id))
        guard s.attach(both) else { return }
        let back = s.host.wait(until: s.host.now + settleSeconds) { Contract.near(s.frame(pad.id), spot) }
        s.note("window with the Arzopa back", s.frame(pad.id))
        if !back {
            s.fail(
                "a workspace tied to two displays puts a window back on the Arzopa when it returns",
                "want \(spot), got \(Contract.show(s.frame(pad.id)))")
        }
        _ = s.attach(nil)
    }

    // spot writes a frame as its origin and size in whole units, such as 0,0 5120x1440.
    static func spot(_ f: Frame) -> String {
        "\(Int(f.x)),\(Int(f.y)) \(Int(f.w))x\(Int(f.h))"
    }

    // percent writes a share as a percent to two places.
    static func percent(_ v: Double) -> String {
        String(format: "%.2f%%", v * 100)
    }
}

extension Stage {
    // attach changes the host's displays to rig, or records that the host cannot change displays and
    // skips the scenario.
    func attach(_ rig: DisplayRig?) -> Bool {
        guard host.attach(rig) else {
            if rig != nil, failures.isEmpty {
                skip("the host cannot change its displays")
            }
            return false
        }
        return true
    }

    // pinAndFree pins one window to the left strip and puts a second window of the same app in the
    // channel, which with slot stacks off is free, lets the desk settle as it would between two display
    // changes, and returns both.
    func pinAndFree() -> (pin: WindowInfo, free: WindowInfo)? {
        guard let (pad, _, _) = pin(), let free = open("free window"), let u = host.screens().hostFrame else {
            return nil
        }
        let ch = engine.anchors.channel(u)
        let f = Frame(x: ch.x + 100, y: ch.y + 80, w: min(900, ch.w - 200), h: min(600, ch.h - 160))
        guard place(free.id, at: f, "free window in the channel"),
            host.wait(until: host.now + 1, { Contract.near(frame(free.id), f) })
        else {
            fail("the store reads the free window in the channel within 1 s", Contract.show(frame(free.id)))
            return nil
        }
        hold(Scenarios.settleSeconds)
        return (pad, free)
    }

    // layoutHolds gives the passes a second to answer a display change, then waits up to the settle
    // time for the pin to sit on the left strip of the host the
    // displays now have and the free window inside its channel, with every window's top edge on a
    // display, and records why when it does not.
    func layoutHolds(_ pin: WindowInfo, _ free: WindowInfo, _ step: String) -> Bool {
        var why = ""
        hold(Scenarios.reactSeconds)
        let held = host.wait(until: host.now + Scenarios.settleSeconds) {
            let screens = host.screens()
            guard let u = screens.hostFrame else {
                why = "no host"
                return false
            }
            let ch = engine.anchors.channel(u)
            let strip = Frame(x: u.x, y: u.y, w: ch.x - u.x + skew, h: u.h)
            let p = frame(pin.id)
            let f = frame(free.id)
            guard Contract.near(p, strip) else {
                why = "pin \(Contract.show(p)), strip \(strip)"
                return false
            }
            guard let f, f.x >= ch.x - 1, f.x + f.w <= ch.x + ch.w + 1, f.y >= u.y - 1, f.y + f.h <= u.y + u.h + 1
            else {
                why = "free \(Contract.show(f)), channel \(ch)"
                return false
            }
            guard let off = [p, f].first(where: { !onDisplay($0, screens) }) else { return true }
            why = "\(Contract.show(off)) has its top edge on no display"
            return false
        }
        note("\(step): pin", frame(pin.id))
        note("\(step): free", frame(free.id))
        guard held else {
            fail("the layout holds within \(Int(Scenarios.settleSeconds)) s of a display change", "\(step): \(why)")
            return false
        }
        return true
    }

    // comesBack waits up to the settle time for each window to be back at the frame it had before,
    // and records a failure for each that is not.
    func comesBack(_ windows: [(WindowID, Frame?)], _ step: String) {
        let t0 = host.now
        let back = host.wait(until: t0 + Scenarios.settleSeconds) {
            windows.allSatisfy { Contract.near(frame($0.0), $0.1) }
        }
        if back {
            measure("\(step): every window back \(Scenarios.seconds(host.now - t0)) s after the layout held")
        }
        for (id, was) in windows where !Contract.near(frame(id), was) {
            fail(
                "a window comes back where it was when its display returns",
                "\(step): window \(id) was \(Contract.show(was)), now \(Contract.show(frame(id)))")
        }
    }

    // movesSince counts the moves a pass made on ids after the first k moves recorded.
    func movesSince(_ k: Int, _ ids: WindowID...) -> Int {
        moves.dropFirst(k).filter { ids.contains($0.id) }.count
    }

    // whoMoved names how many moves a pass made on the pin and on the free window after the first k.
    func whoMoved(_ k: Int, _ pin: WindowInfo, _ free: WindowInfo) -> String {
        "pin \(movesSince(k, pin.id)), free \(movesSince(k, free.id))"
    }

    // lastMove returns how long after t the last move after the first k came, zero when none came.
    func lastMove(_ k: Int, after t: Double) -> Double {
        moves.dropFirst(k).last.map { max(0, $0.t - t) } ?? 0
    }

    // share returns the pin's width as a share of the host's usable width.
    func share(_ id: WindowID) -> Double? {
        guard let f = frame(id), let u = host.screens().hostFrame, u.w > 0 else { return nil }
        return f.w / u.w
    }

    // onDisplay reports whether f's top edge, where its title bar is, lies on a display.
    func onDisplay(_ f: Frame?, _ screens: Screens) -> Bool {
        guard let f else { return false }
        let top = Frame(x: f.x, y: f.y, w: f.w, h: 1)
        return screens.index(top) != nil
    }
}
