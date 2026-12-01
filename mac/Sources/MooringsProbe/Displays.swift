import AppKit
import CoreGraphics
import ObjectiveC

// Displays is the probe's --displays mode: it adds virtual displays to the system on command, so the
// display scenarios can plug, unplug, rearrange and rescale an ultrawide and a portable monitor on a
// machine that has neither, such as a hosted macOS runner. It reads one command per line on stdin:
// "attach" followed by a rig as JSON, or "quit". It answers each attach with one line on stdout,
// "attached" and the frame of every display the system lists, or "error" and why. A display stays
// while the rig names it, changes mode when only its size changes, and goes when the rig drops it,
// which the system sees as the cable coming out. Any display that is not the probe's, such as the
// runner's own screen, mirrors the rig's main display so only the rig's displays are listed. The
// classes are CoreGraphics' CGVirtualDisplay family, which have no public header, reached through
// the Objective-C runtime. The probe never ships inside Moorings.
@MainActor
enum Displays {
    // Want is one display a rig asks for, in the global top-left points every Screens uses.
    struct Want: Codable, Equatable {
        // name names the physical display, the same across modes, so a rescale keeps the display.
        var name: String
        // x is the left edge.
        var x: Double
        // y is the top edge.
        var y: Double
        // w is the width in points.
        var w: Double
        // h is the height in points.
        var h: Double
        // scale is how many pixels make one point; 2 asks for a Retina mode.
        var scale: Double
    }

    // Rig is the displays one attach asks for, the main display at the origin.
    struct Rig: Codable {
        // panels lists the displays.
        var panels: [Want]
    }

    // Live is one virtual display the probe holds. Releasing it takes the display away.
    final class Live {
        // want is what the display was last set to.
        var want: Want
        // display is the CGVirtualDisplay object.
        let display: NSObject
        // id is the display's CoreGraphics id.
        let id: CGDirectDisplayID
        // most is the largest mode in pixels the display was made to take.
        let most: (w: Double, h: Double)

        // init holds display with id, set to want, made to take modes up to most.
        init(want: Want, display: NSObject, id: CGDirectDisplayID, most: (w: Double, h: Double)) {
            self.want = want
            self.display = display
            self.id = id
            self.most = most
        }
    }

    // live lists the displays the probe holds, in the order the rig named them.
    static var live: [Live] = []
    // seconds is how long an attach waits for the system to list the displays it asked for.
    static let seconds = 8.0
    // quiet is how long the probe lets the system settle after a display leaves, before it changes
    // the arrangement again.
    static let quiet = 0.3
    // listing is how long the probe waits for the system to list a new display's modes.
    static let listing = 2.0
    // largest holds the largest size in pixels each named display has been made to take. The system
    // remembers a monitor's last mode by its identity and restores it when the monitor comes back, and
    // a display made too small for that mode never comes online, so a display made again takes at
    // least every size it took before, as one physical panel does.
    static var largest: [String: (w: Double, h: Double)] = [:]
    // biggest holds the mode with the most pixels each named display has been made at, a size it
    // really took, unlike largest, which takes the widest and the tallest from different modes.
    static var biggest: [String: (w: Double, h: Double)] = [:]

    // serve answers commands on stdin until quit or the end of input, then takes every display away.
    static func serve() -> Int32 {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        guard classes() != nil else {
            say("error this system has no CGVirtualDisplay")
            return 1
        }
        say("ready")
        while let line = readLine() {
            if line == "quit" {
                break
            }
            guard line.hasPrefix("attach "),
                let rig = try? JSONDecoder().decode(Rig.self, from: Data(line.dropFirst(7).utf8))
            else {
                say("error unknown command: \(line)")
                continue
            }
            say(attach(rig))
        }
        live = []
        pump(1)
        return 0
    }

    // say writes line to stdout at once.
    static func say(_ line: String) {
        print(line)
        fflush(stdout)
    }

    // pump runs the main run loop for seconds, so the system's display notices arrive.
    static func pump(_ seconds: Double) {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
    }

    // attach makes the displays the rig names, arranges them, mirrors every other display onto the
    // rig's main one, waits for the system to list them, and returns the answer line. A display whose
    // new mode is larger than it was made to take is unplugged and made again, since applying such a
    // mode makes the system drop the display. A display that refuses its mode is let go, so the probe
    // holds only displays the system still has. Every display let go is gone from the system before
    // the arrangement changes again, since arranging while one is still leaving has ended the session.
    static func attach(_ rig: Rig) -> String {
        let dropped = live.filter { l in !rig.panels.contains { $0.name == l.want.name } }.map(\.id)
        live.removeAll { dropped.contains($0.id) }
        guard gone(dropped) else { return "error a dropped display never went away" }
        var later: [(Live, Want)] = []
        for want in rig.panels {
            if let i = live.firstIndex(where: { $0.want.name == want.name }), fits(want, live[i]) {
                let l = live[i]
                if l.want.w != want.w || l.want.h != want.h || l.want.scale != want.scale {
                    guard apply(want, to: l.display) else {
                        let old = live.remove(at: i).id
                        _ = gone([old])
                        return "error \(want.name) refused the mode"
                    }
                }
                l.want = want
                continue
            }
            if let i = live.firstIndex(where: { $0.want.name == want.name }) {
                let old = live.remove(at: i).id
                guard gone([old]) else { return "error \(want.name) never went away" }
            }
            guard let l = make(want) else { return "error \(want.name) could not be made" }
            live.append(l)
            if l.want != want {
                later.append((l, want))
            }
        }
        live.sort { a, b in
            rig.panels.firstIndex { $0.name == a.want.name }! < rig.panels.firstIndex { $0.name == b.want.name }!
        }
        let ids = Set(live.map(\.id))
        guard wait({ ids.isSubset(of: Set(online())) }) else { return "error the displays never came online" }
        for (l, want) in later {
            guard apply(want, to: l.display) else { return "error \(want.name) refused the mode" }
            l.want = want
        }
        for l in live where CGDisplayBounds(l.id).size != CGSize(width: l.want.w, height: l.want.h) {
            if let error = choose(l) {
                return "error \(error)"
            }
        }
        if let error = arrange() {
            return "error \(error)"
        }
        let want = live.map { CGRect(x: $0.want.x, y: $0.want.y, width: $0.want.w, height: $0.want.h) }
        let shown = wait({ listed().count == max(1, live.count) && (live.isEmpty || Set(listed()) == Set(want)) })
        let frames = listed().map { "\(Int($0.minX)),\(Int($0.minY)) \(Int($0.width))x\(Int($0.height))" }
        return (shown ? "attached " : "error the system lists ") + frames.joined(separator: "; ")
    }

    // wait pumps the run loop until done or within seconds run out, and reports whether done came.
    static func wait(within: Double = seconds, _ done: () -> Bool) -> Bool {
        let until = Date(timeIntervalSinceNow: within)
        while !done() {
            guard Date() < until else { return false }
            pump(0.05)
        }
        return true
    }

    // gone waits until none of ids is online, then lets the system settle, and reports whether they
    // left in time.
    static func gone(_ ids: [CGDirectDisplayID]) -> Bool {
        if ids.isEmpty {
            return true
        }
        guard wait({ Set(online()).isDisjoint(with: ids) }) else { return false }
        pump(quiet)
        return true
    }

    // online lists every display the system has online.
    static func online() -> [CGDirectDisplayID] {
        var n: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &n) == .success, n > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(n))
        guard CGGetOnlineDisplayList(n, &ids, &n) == .success else { return [] }
        return Array(ids.prefix(Int(n)))
    }

    // listed returns the frame of every screen AppKit lists, in global top-left points.
    static func listed() -> [CGRect] {
        NSScreen.screens.compactMap { s in
            (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map {
                CGDisplayBounds($0.uint32Value)
            }
        }
    }

    // arrange puts each live display at its origin and mirrors every other active display onto the
    // one at the origin, in one configuration for this session. With no live display it changes
    // nothing, since the system stops a mirror by itself when the display it mirrored goes, and has
    // refused an explicit stop. It returns why it failed, nil when it did not.
    static func arrange() -> String? {
        guard let main = live.first(where: { $0.want.x == 0 && $0.want.y == 0 })?.id else {
            return live.isEmpty ? nil : "no display at the origin"
        }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else { return "no configuration" }
        for l in live {
            CGConfigureDisplayOrigin(config, l.id, Int32(l.want.x), Int32(l.want.y))
        }
        let mine = Set(live.map(\.id))
        for other in online() where !mine.contains(other) {
            CGConfigureDisplayMirrorOfDisplay(config, other, main)
        }
        let done = CGCompleteDisplayConfiguration(config, .forSession)
        return done == .success ? nil : "the arrangement was refused: \(done.rawValue)"
    }

    // choose sets l's display to the mode its want names. The system can pick another mode the
    // display offers: the one with one pixel per point on a Retina display, or the one it remembers
    // for that monitor. A new display's modes can take a moment to be listed, and a mode can be listed
    // without being usable on the desktop, so it waits for a usable match. The switch can finish
    // after the system reports an error, so the display's size decides. It returns why it failed,
    // nil when it did not.
    static func choose(_ l: Live) -> String? {
        let px = pixels(l.want)
        let size = CGSize(width: l.want.w, height: l.want.h)
        let options = [kCGDisplayShowDuplicateLowResolutionModes as String: true] as CFDictionary
        let exact = { (m: CGDisplayMode) in
            m.width == Int(l.want.w) && m.height == Int(l.want.h) && m.pixelWidth == Int(px.w)
                && m.pixelHeight == Int(px.h) && m.isUsableForDesktopGUI()
        }
        var modes: [CGDisplayMode] = []
        _ = wait(within: listing) {
            modes = (CGDisplayCopyAllDisplayModes(l.id, options) as? [CGDisplayMode]) ?? []
            return modes.contains(where: exact) || CGDisplayBounds(l.id).size == size
        }
        if CGDisplayBounds(l.id).size == size {
            return nil
        }
        let show = { (m: CGDisplayMode) in
            "\(m.width)x\(m.height)@\(m.pixelWidth)x\(m.pixelHeight)\(m.isUsableForDesktopGUI() ? "" : " unusable")"
        }
        let now = CGDisplayCopyDisplayMode(l.id).map(show) ?? "none"
        guard let mode = modes.first(where: exact) else {
            let listed = modes.isEmpty ? "no modes listed" : modes.map(show).joined(separator: ", ")
            return "\(l.want.name) offers no \(Int(size.width))x\(Int(size.height)) mode at \(Int(px.w)) pixels: "
                + "now \(now); \(listed)"
        }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else { return "no configuration" }
        CGConfigureDisplayWithDisplayMode(config, l.id, mode, nil)
        let done = CGCompleteDisplayConfiguration(config, .forSession)
        guard wait({ CGDisplayBounds(l.id).size == size }) else {
            return "\(l.want.name) never took \(show(mode)): now \(now), the switch returned \(done.rawValue)"
        }
        return nil
    }

    // Classes are the four CGVirtualDisplay classes.
    typealias Classes = (
        descriptor: NSObject.Type, display: NSObject.Type, settings: NSObject.Type, mode: NSObject.Type
    )

    // classes looks up the CGVirtualDisplay classes, nil when the system has none.
    static func classes() -> Classes? {
        guard let d = NSClassFromString("CGVirtualDisplayDescriptor") as? NSObject.Type,
            let v = NSClassFromString("CGVirtualDisplay") as? NSObject.Type,
            let s = NSClassFromString("CGVirtualDisplaySettings") as? NSObject.Type,
            let m = NSClassFromString("CGVirtualDisplayMode") as? NSObject.Type
        else { return nil }
        return (d, v, s, m)
    }

    // allocated sends alloc to cls and returns the new object, whose ownership the init it is passed
    // to takes.
    static func allocated(_ cls: AnyClass) -> AnyObject {
        (cls as AnyObject).perform(NSSelectorFromString("alloc")).takeUnretainedValue()
    }

    // pixels returns want's size in pixels, twice its points for a Retina mode.
    static func pixels(_ want: Want) -> (w: Double, h: Double) {
        let k = want.scale >= 2 ? 2.0 : 1.0
        return (want.w * k, want.h * k)
    }

    // fits reports whether want's mode is no larger than l was made to take.
    static func fits(_ want: Want, _ l: Live) -> Bool {
        let px = pixels(want)
        return px.w <= l.most.w && px.h <= l.most.h
    }

    // make creates the display want names with one mode, nil when the system refuses it. A name made
    // again smaller than it ever was never comes online at the smaller size, while one made at its
    // biggest size does and then takes the smaller mode, so such a display is made at its biggest size
    // and attach sets want once it is online. The Live it returns holds the size it was made at.
    static func make(_ want: Want) -> Live? {
        guard let c = classes() else { return nil }
        let px = pixels(want)
        let before = largest[want.name] ?? px
        let most = (w: max(px.w, before.w), h: max(px.h, before.h))
        largest[want.name] = most
        let big = biggest[want.name].flatMap { $0.w * $0.h > px.w * px.h ? $0 : nil } ?? px
        biggest[want.name] = big
        let k = px.w / want.w
        var first = want
        first.w = big.w / k
        first.h = big.h / k
        let d = c.descriptor.init()
        d.setValue(DispatchQueue.main, forKey: "queue")
        d.setValue("Moorings \(want.name)", forKey: "name")
        d.setValue(NSNumber(value: UInt32(most.w)), forKey: "maxPixelsWide")
        d.setValue(NSNumber(value: UInt32(most.h)), forKey: "maxPixelsHigh")
        // A Retina panel is as dense as a 14-inch MacBook Pro's, since the system offers a display it
        // sees as sparse its mode with one pixel per point first. Others are a desk monitor's density.
        // The size follows the largest mode, so a display made again keeps the same physical size.
        let ppi = want.scale >= 2 ? 254.0 : 110.0
        let mm = NSSize(width: most.w / ppi * 25.4, height: most.h / ppi * 25.4)
        d.setValue(NSValue(size: mm), forKey: "sizeInMillimeters")
        d.setValue(NSNumber(value: UInt32(0x4D4F)), forKey: "vendorID")
        let tag = stable(want.name)
        d.setValue(NSNumber(value: tag & 0xFFFF), forKey: "productID")
        d.setValue(NSNumber(value: tag >> 16 | 1), forKey: "serialNum")
        typealias Init = @convention(c) (AnyObject, Selector, AnyObject) -> Unmanaged<AnyObject>?
        let sel = NSSelectorFromString("initWithDescriptor:")
        guard let imp = class_getMethodImplementation(c.display, sel),
            let object = unsafeBitCast(imp, to: Init.self)(allocated(c.display), sel, d)?.takeRetainedValue(),
            let made = object as? NSObject,
            apply(first, to: made),
            let id = (made.value(forKey: "displayID") as? NSNumber)?.uint32Value, id != 0
        else { return nil }
        return Live(want: first, display: made, id: id, most: most)
    }

    // stable hashes name with FNV-1a, so a display made again under the same name carries the same
    // product and serial numbers and the system sees the same monitor plugged back in.
    static func stable(_ name: String) -> UInt32 {
        name.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
    }

    // apply gives display one mode of want's size in points, a Retina one at scale 2, and reports
    // whether the system took it.
    static func apply(_ want: Want, to display: NSObject) -> Bool {
        guard let c = classes() else { return false }
        typealias ModeInit = @convention(c) (AnyObject, Selector, UInt32, UInt32, Double) -> Unmanaged<AnyObject>?
        let sel = NSSelectorFromString("initWithWidth:height:refreshRate:")
        let make = { (imp: IMP) in
            unsafeBitCast(imp, to: ModeInit.self)(allocated(c.mode), sel, UInt32(want.w), UInt32(want.h), 60)
        }
        guard let imp = class_getMethodImplementation(c.mode, sel), let mode = make(imp)?.takeRetainedValue() else {
            return false
        }
        let settings = c.settings.init()
        settings.setValue([mode], forKey: "modes")
        settings.setValue(NSNumber(value: UInt32(want.scale >= 2 ? 1 : 0)), forKey: "hiDPI")
        typealias Apply = @convention(c) (AnyObject, Selector, AnyObject) -> Bool
        let applySel = NSSelectorFromString("applySettings:")
        guard let applyImp = class_getMethodImplementation(type(of: display), applySel) else { return false }
        return unsafeBitCast(applyImp, to: Apply.self)(display, applySel, settings)
    }
}
