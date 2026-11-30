import MooringsCore

// Panel is one display a rig attaches, sized in points the way the system reports it.
public struct Panel: Equatable, Sendable, Codable {
    // name names the physical display, such as the Samsung ultrawide or the Arzopa, the same in
    // every mode and rotation, so a system keeps a display's windows on it when only its size changes.
    public var name: String
    // w is the width in points.
    public var w: Double
    // h is the height in points.
    public var h: Double
    // scale is how many pixels make one point, 2 for a Retina mode.
    public var scale: Double
    // bar is the height of the menu bar or taskbar the display keeps at its top when it has one.
    public var bar: Double

    // init builds a panel of w by h points at scale with a bar points tall.
    public init(_ name: String, _ w: Double, _ h: Double, scale: Double = 1, bar: Double = 25) {
        self.name = name
        self.w = w
        self.h = h
        self.scale = scale
        self.bar = bar
    }

    // ultrawide is the owner's 49 inch Samsung at its native 5120 by 1440.
    public static let ultrawide = Panel("Samsung ultrawide", 5120, 1440)
    // ultrawideScaled is the same Samsung in the scaled mode that looks like 3840 by 1080.
    public static let ultrawideScaled = Panel("Samsung ultrawide", 3840, 1080, scale: 1.33)
    // ultrawide3440 is a 34 inch 3440 by 1440 ultrawide, the friend's kind.
    public static let ultrawide3440 = Panel("3440x1440 ultrawide", 3440, 1440)
    // arzopa is the owner's portable 1920 by 1080 monitor on USB-C.
    public static let arzopa = Panel("Arzopa portable", 1920, 1080)
    // arzopaPortrait is the Arzopa turned on its side.
    public static let arzopaPortrait = Panel("Arzopa portable", 1080, 1920)
    // laptop is a 14 inch MacBook Pro's built-in display at its default scaled size, notched.
    public static let laptop = Panel("MacBook Pro built-in", 1512, 982, scale: 2, bar: 38)
}

// Place says where a panel sits against the rig's main panel.
public enum Place: String, Equatable, Sendable, Codable {
    // left puts the panel's right edge on the main panel's left edge, tops level.
    case left
    // right puts the panel's left edge on the main panel's right edge, tops level.
    case right
    // above centers the panel over the main panel.
    case above
    // below centers the panel under the main panel.
    case below
}

// DisplayRig is a set of displays: the main one at the origin with the menu bar, the others placed
// against it. Frames come out in the global top-left points every Screens uses.
public struct DisplayRig: Equatable, Sendable, Codable {
    // name says what the rig is in the report.
    public var name: String
    // main is the display with the menu bar, at the origin.
    public var main: Panel?
    // others lists every other display with where it sits against main.
    public var others: [Placed]
    // barsEverywhere is true when every display keeps a bar, the macOS default with separate Spaces,
    // and false when only main does.
    public var barsEverywhere: Bool
    // expectHost names the panel that must host, nil when no display is attached.
    public var expectHost: String?

    // Placed is one display placed against main.
    public struct Placed: Equatable, Sendable, Codable {
        // panel is the display.
        public var panel: Panel
        // place is where it sits.
        public var place: Place

        // init places panel at place.
        public init(_ panel: Panel, _ place: Place) {
            self.panel = panel
            self.place = place
        }
    }

    // init builds a rig with main at the origin and others placed against it.
    public init(
        _ name: String, main: Panel?, _ others: [Placed] = [], barsEverywhere: Bool = true, expectHost: String? = nil
    ) {
        self.name = name
        self.main = main
        self.others = others
        self.barsEverywhere = barsEverywhere
        self.expectHost = expectHost ?? main.map { Self.host([$0] + others.map(\.panel)) }
    }

    // host names the panel of list that hosts: the widest ultrawide, else the widest.
    static func host(_ list: [Panel]) -> String {
        let wide = list.filter { $0.w / $0.h >= Layout.minAspect }.max { $0.w / $0.h < $1.w / $1.h }
        return (wide ?? list.max { $0.w < $1.w })?.name ?? ""
    }

    // panels lists every display, main first, with its full frame.
    public var panels: [(panel: Panel, full: Frame)] {
        guard let main else { return [] }
        var out = [(main, Frame(x: 0, y: 0, w: main.w, h: main.h))]
        for o in others {
            let p = o.panel
            let f: Frame
            switch o.place {
            case .left: f = Frame(x: -p.w, y: 0, w: p.w, h: p.h)
            case .right: f = Frame(x: main.w, y: 0, w: p.w, h: p.h)
            case .above: f = Frame(x: ((main.w - p.w) / 2).rounded(), y: -p.h, w: p.w, h: p.h)
            case .below: f = Frame(x: ((main.w - p.w) / 2).rounded(), y: main.h, w: p.w, h: p.h)
            }
            out.append((p, f))
        }
        return out
    }

    // screens returns the rig as the system would report it: each full frame, and each usable frame
    // below its bar, with the host picked by the same rule every platform uses. With pixels set the
    // frames are read as pixels at each panel's scale, as Windows reports them, and in points
    // otherwise, as the Mac does.
    public func screens(minAspect: Double = Layout.minAspect, pixels: Bool = false) -> Screens {
        let all = panels
        let usable = all.enumerated().map { i, p in
            let bar = i == 0 || barsEverywhere ? p.panel.bar : 0
            return Frame(x: p.full.x, y: p.full.y + bar, w: p.full.w, h: p.full.h - bar)
        }
        let scales = pixels ? all.map(\.panel.scale) : []
        return Screens(full: all.map(\.full), usable: usable, minAspect: minAspect, scales: scales)
    }

    // full returns the full frame of the panel named name, nil when the rig has none.
    public func full(_ name: String) -> Frame? {
        panels.first { $0.panel.name == name }?.full
    }

    // none is every display gone, the way a desk Mac or a closed laptop sees a sleeping monitor.
    public static let none = DisplayRig("no display attached", main: nil)
    // ultrawide is the Samsung alone.
    public static let ultrawide = DisplayRig("ultrawide alone", main: .ultrawide)
    // arzopa is the Arzopa alone, the way the desk looks with the Samsung unplugged.
    public static let arzopa = DisplayRig("Arzopa alone", main: .arzopa)

    // withArzopa returns the Samsung as main with the Arzopa at place.
    public static func withArzopa(_ place: Place) -> DisplayRig {
        DisplayRig("ultrawide main, Arzopa \(place.rawValue)", main: .ultrawide, [Placed(.arzopa, place)])
    }

    // arrangements lists every rig the host pick and the plug scenarios walk.
    public static let arrangements: [DisplayRig] = [
        .ultrawide,
        withArzopa(.right), withArzopa(.left), withArzopa(.above), withArzopa(.below),
        DisplayRig("Arzopa main, ultrawide right", main: .arzopa, [Placed(.ultrawide, .right)]),
        DisplayRig(
            "Arzopa main, ultrawide right, bar on main only", main: .arzopa, [Placed(.ultrawide, .right)],
            barsEverywhere: false),
        DisplayRig("ultrawide main, Arzopa portrait right", main: .ultrawide, [Placed(.arzopaPortrait, .right)]),
        DisplayRig(
            "laptop main, ultrawide above, Arzopa right", main: .laptop,
            [Placed(.ultrawide, .above), Placed(.arzopa, .right)]),
        DisplayRig("laptop main, Arzopa right", main: .laptop, [Placed(.arzopa, .right)]),
        .arzopa,
        DisplayRig("ultrawide scaled to 3840x1080", main: .ultrawideScaled),
        DisplayRig("3440x1440 ultrawide, Arzopa left", main: .ultrawide3440, [Placed(.arzopa, .left)]),
        DisplayRig(
            "ultrawide main at 125 percent, Arzopa right at 150 percent",
            main: Panel("Samsung ultrawide", 5120, 1440, scale: 1.25),
            [Placed(Panel("Arzopa portable", 1920, 1080, scale: 1.5), .right)]),
    ]
}
