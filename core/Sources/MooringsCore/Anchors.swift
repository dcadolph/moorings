import Foundation

// WindowID is a window's id: the CGWindowID on macOS and the HWND on Windows, stable for the life
// of the window.
public typealias WindowID = UInt64

// SlotKey names one of the four slots, two per strip.
public enum SlotKey: String, CaseIterable, Codable, Sendable {
    // capacity is the most apps one slot holds, side by side as tiles.
    public static let capacity = 3
    case leftTop = "left-top"
    case leftBottom = "left-bottom"
    case rightTop = "right-top"
    case rightBottom = "right-bottom"

    // side is the strip the slot sits in.
    public var side: Side { self == .leftTop || self == .leftBottom ? .left : .right }

    // row is the slot's row within its strip.
    public var row: Row { self == .leftTop || self == .rightTop ? .top : .bottom }

    // title is the slot's menu label.
    public var title: String {
        switch self {
        case .leftTop: "Left top"
        case .leftBottom: "Left bottom"
        case .rightTop: "Right top"
        case .rightBottom: "Right bottom"
        }
    }
}

// SlotPart is the share of a slot an action gave one of the slot's windows.
public struct SlotPart: Equatable, Sendable {
    // name is the action that chose the part.
    public var name: String
    // unit is the part in fractions of the slot: x and y from the slot's origin, w and h of its size.
    public var unit: Frame

    // init builds a part.
    public init(name: String, unit: Frame) {
        self.name = name
        self.unit = unit
    }

    // frame returns the part's frame inside area.
    public func frame(in area: Frame) -> Frame {
        Frame(x: area.x + unit.x * area.w, y: area.y + unit.y * area.h, w: unit.w * area.w, h: unit.h * area.h)
    }
}

// Pin is one anchored app and the slot it was chosen for.
public struct Pin: Equatable, Sendable {
    // bundle is the app's bundle ID.
    public var bundle: String
    // slot is the slot the app was put in.
    public var slot: SlotKey
    // tile is the app's place among the slot's apps, counted from zero.
    public var tile: Int

    // init builds a pin.
    public init(bundle: String, slot: SlotKey, tile: Int = 0) {
        self.bundle = bundle
        self.slot = slot
        self.tile = tile
    }
}

// Choices holds what the owner picked and moorings saves: the slots, the widths, the heights, and
// whether the anchor is weighed. Cast off is never part of it.
public struct Choices: Equatable, Sendable, Codable {
    // slots maps each chosen slot to its apps' bundle IDs in tile order. A missing slot is empty.
    public var slots: [SlotKey: [String]]
    // widths is the chosen strip widths, nil until one is chosen.
    public var widths: Widths?
    // heights is the chosen top row heights, nil until one is chosen.
    public var heights: Heights?
    // widthPresets lists the width pairs the owner saved as presets, in the order saved.
    public var widthPresets: [Widths] = []
    // paused reports whether the anchor is weighed, so nothing is held.
    public var paused: Bool
    // fullscreenFills reports whether native fullscreen on a free window is turned into a channel fill.
    public var fullscreenFills: Bool
    // pinFullscreenFills reports whether native fullscreen on a pinned window is sent back to its slot.
    public var pinFullscreenFills: Bool
    // keymap names the built-in shortcut set.
    public var keymap: String = Keymap.rectangle.rawValue
    // shortcuts maps an action to the shortcut chosen for it, nil to turn its shortcut off.
    public var shortcuts: [String: StoredShortcut?] = [:]
    // sizes lists the custom sizes, each with an optional shortcut.
    public var sizes: [StoredSize] = []
    // gapPx is the gap in points window actions leave around a window.
    public var gapPx: Double = 0
    // ignores lists the apps whose windows the shortcuts leave alone while they are in front.
    public var ignores: [String] = []
    // snap reports whether dragging a window to an edge snaps it.
    public var snap: Bool = true
    // workspaces holds the saved workspaces by name.
    public var workspaces: [String: Workspace] = [:]
    // checkUpdates reports whether moorings looks for a new release every few hours.
    public var checkUpdates: Bool = true
    // installUpdates reports whether moorings downloads, verifies and installs a newer release on its
    // own. It takes effect only while checkUpdates is on.
    public var installUpdates: Bool = true
    // mouseButtons maps an extra mouse button, numbered from 2, to the action it runs.
    public var mouseButtons: [String: String] = [:]
    // buttonClicks maps a title bar button and modifier, such as red+option, to the action a click
    // runs instead of the button's own. Empty keeps every button as macOS and moorings ship it.
    public var buttonClicks: [String: String] = [:]
    // behavior holds the window action behavior choices.
    public var behavior: Behaviors = Behaviors()
    // snapping holds the drag snap configuration and footprint style.
    public var snapping: SnapChoices = SnapChoices()
    // stacking holds the cycling overlap offset and stack badge choices.
    public var stacking: StackChoices = StackChoices()
    // overlay holds the trigger key and grid size of the overlay that throws a window.
    public var overlay: OverlayChoices = OverlayChoices()
    // tiling holds the auto tiling mode and the main pane's share.
    public var tiling: TilingChoices = TilingChoices()
    // chains holds the saved action chains.
    public var chains: [Chain] = []
    // menu holds the menu order and the hidden actions.
    public var menu: MenuChoices = MenuChoices()
    // appRules holds the per-app rules applied when an app's first window appears.
    public var appRules: [AppRule] = []
    // profiles holds the saved profiles.
    public var profiles: [Profile] = []
    // activeProfile names the profile last applied, nil when none is.
    public var activeProfile: String?
    // slotStacks reports whether a slot holds every window of its app on the ultrawide, stacked,
    // instead of the main window alone.
    public var slotStacks: Bool = true
    // channelCycle reports whether Control-Left and Control-Right walk the channel's windows while the
    // front window fills the channel.
    public var channelCycle: Bool = true
    // appSizes holds the smallest size each anchored app's windows were seen to keep, by bundle, so a
    // relaunched app gets a tile it fits on the first pass. Moorings learns it; the owner never sets it.
    public var appSizes: [String: Floor] = [:]
    // appMaxes holds the largest size each anchored app's windows were seen to take, by bundle, 0 on
    // an axis with no known limit, so a window is never asked for more than it takes.
    public var appMaxes: [String: Floor] = [:]
    // covers lists the anchored apps the owner set to cover their whole slot, over the slot's tiles,
    // until another app of the slot comes to the front.
    public var covers: [String] = []
    // spots holds, by bundle, where the owner last dragged a left-out app he brought back, so its next
    // visit opens there.
    public var spots: [String: Frame] = [:]
    // toldPutAway lists the apps whose first trip back to the Dock after a visit the owner was told
    // of, so the banner shows once per app.
    public var toldPutAway: [String] = []

    // init builds a set of choices.
    public init(
        slots: [SlotKey: [String]] = [:], widths: Widths? = nil, heights: Heights? = nil, paused: Bool = false,
        fullscreenFills: Bool = true, pinFullscreenFills: Bool = false
    ) {
        self.slots = slots
        self.widths = widths
        self.heights = heights
        self.paused = paused
        self.fullscreenFills = fullscreenFills
        self.pinFullscreenFills = pinFullscreenFills
    }

    // CodingKeys names the saved fields.
    private enum CodingKeys: String, CodingKey {
        case slots, widths, heights, widthPresets, paused, fullscreenFills, pinFullscreenFills, keymap, shortcuts,
            sizes, gapPx
        case ignores, snap, workspaces, checkUpdates, installUpdates, mouseButtons, behavior, snapping, stacking
        case chains, menu, appRules, buttonClicks, profiles, activeProfile, overlay, tiling, slotStacks
        case channelCycle, appSizes, appMaxes, covers, spots, toldPutAway
    }

    // init decodes saved choices, skipping unknown slots and keeping what else is readable.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let raw = (try? c.decodeIfPresent([String: [String]].self, forKey: .slots)) ?? [:]
        slots = Dictionary(uniqueKeysWithValues: raw.compactMap { k, v in SlotKey(rawValue: k).map { ($0, v) } })
        widths = try? c.decodeIfPresent(Widths.self, forKey: .widths)
        heights = try? c.decodeIfPresent(Heights.self, forKey: .heights)
        widthPresets = (try? c.decodeIfPresent([Widths].self, forKey: .widthPresets)) ?? []
        paused = (try? c.decodeIfPresent(Bool.self, forKey: .paused)) ?? false
        fullscreenFills = (try? c.decodeIfPresent(Bool.self, forKey: .fullscreenFills)) ?? true
        pinFullscreenFills = (try? c.decodeIfPresent(Bool.self, forKey: .pinFullscreenFills)) ?? false
        keymap = (try? c.decodeIfPresent(String.self, forKey: .keymap)) ?? Keymap.rectangle.rawValue
        shortcuts = (try? c.decodeIfPresent([String: StoredShortcut?].self, forKey: .shortcuts)) ?? [:]
        sizes = (try? c.decodeIfPresent([StoredSize].self, forKey: .sizes)) ?? []
        gapPx = (try? c.decodeIfPresent(Double.self, forKey: .gapPx)) ?? 0
        ignores = (try? c.decodeIfPresent([String].self, forKey: .ignores)) ?? []
        snap = (try? c.decodeIfPresent(Bool.self, forKey: .snap)) ?? true
        workspaces = (try? c.decodeIfPresent([String: Workspace].self, forKey: .workspaces)) ?? [:]
        checkUpdates = (try? c.decodeIfPresent(Bool.self, forKey: .checkUpdates)) ?? true
        installUpdates = (try? c.decodeIfPresent(Bool.self, forKey: .installUpdates)) ?? true
        mouseButtons = (try? c.decodeIfPresent([String: String].self, forKey: .mouseButtons)) ?? [:]
        buttonClicks = (try? c.decodeIfPresent([String: String].self, forKey: .buttonClicks)) ?? [:]
        behavior = (try? c.decodeIfPresent(Behaviors.self, forKey: .behavior)) ?? Behaviors()
        snapping = (try? c.decodeIfPresent(SnapChoices.self, forKey: .snapping)) ?? SnapChoices()
        stacking = (try? c.decodeIfPresent(StackChoices.self, forKey: .stacking)) ?? StackChoices()
        overlay = (try? c.decodeIfPresent(OverlayChoices.self, forKey: .overlay)) ?? OverlayChoices()
        tiling = (try? c.decodeIfPresent(TilingChoices.self, forKey: .tiling)) ?? TilingChoices()
        chains = (try? c.decodeIfPresent([Chain].self, forKey: .chains)) ?? []
        menu = (try? c.decodeIfPresent(MenuChoices.self, forKey: .menu)) ?? MenuChoices()
        appRules = (try? c.decodeIfPresent([AppRule].self, forKey: .appRules)) ?? []
        profiles = (try? c.decodeIfPresent([Profile].self, forKey: .profiles)) ?? []
        activeProfile = try? c.decodeIfPresent(String.self, forKey: .activeProfile)
        slotStacks = (try? c.decodeIfPresent(Bool.self, forKey: .slotStacks)) ?? true
        channelCycle = (try? c.decodeIfPresent(Bool.self, forKey: .channelCycle)) ?? true
        appSizes = (try? c.decodeIfPresent([String: Floor].self, forKey: .appSizes)) ?? [:]
        appMaxes = (try? c.decodeIfPresent([String: Floor].self, forKey: .appMaxes)) ?? [:]
        covers = (try? c.decodeIfPresent([String].self, forKey: .covers)) ?? []
        spots = (try? c.decodeIfPresent([String: Frame].self, forKey: .spots)) ?? [:]
        toldPutAway = (try? c.decodeIfPresent([String].self, forKey: .toldPutAway)) ?? []
    }

    // encode writes the choices with slots keyed by slot name.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(Dictionary(uniqueKeysWithValues: slots.map { ($0.key.rawValue, $0.value) }), forKey: .slots)
        try c.encodeIfPresent(widths, forKey: .widths)
        try c.encodeIfPresent(heights, forKey: .heights)
        try c.encode(widthPresets, forKey: .widthPresets)
        try c.encode(paused, forKey: .paused)
        try c.encode(fullscreenFills, forKey: .fullscreenFills)
        try c.encode(pinFullscreenFills, forKey: .pinFullscreenFills)
        try c.encode(keymap, forKey: .keymap)
        try c.encode(shortcuts, forKey: .shortcuts)
        try c.encode(sizes, forKey: .sizes)
        try c.encode(gapPx, forKey: .gapPx)
        try c.encode(ignores, forKey: .ignores)
        try c.encode(snap, forKey: .snap)
        try c.encode(workspaces, forKey: .workspaces)
        try c.encode(checkUpdates, forKey: .checkUpdates)
        try c.encode(installUpdates, forKey: .installUpdates)
        try c.encode(mouseButtons, forKey: .mouseButtons)
        try c.encode(buttonClicks, forKey: .buttonClicks)
        try c.encode(behavior, forKey: .behavior)
        try c.encode(snapping, forKey: .snapping)
        try c.encode(stacking, forKey: .stacking)
        try c.encode(overlay, forKey: .overlay)
        try c.encode(tiling, forKey: .tiling)
        try c.encode(chains, forKey: .chains)
        try c.encode(menu, forKey: .menu)
        try c.encode(appRules, forKey: .appRules)
        try c.encode(profiles, forKey: .profiles)
        try c.encodeIfPresent(activeProfile, forKey: .activeProfile)
        try c.encode(slotStacks, forKey: .slotStacks)
        try c.encode(channelCycle, forKey: .channelCycle)
        if !appSizes.isEmpty {
            try c.encode(appSizes, forKey: .appSizes)
        }
        if !appMaxes.isEmpty {
            try c.encode(appMaxes, forKey: .appMaxes)
        }
        if !covers.isEmpty {
            try c.encode(covers, forKey: .covers)
        }
        if !spots.isEmpty {
            try c.encode(spots, forKey: .spots)
        }
        if !toldPutAway.isEmpty {
            try c.encode(toldPutAway, forKey: .toldPutAway)
        }
    }

    // restoringDefaults returns the default choices with the owner's own data kept: anchored apps, strip
    // sizes and width presets, the pause state, ignored apps, custom sizes, saved workspaces, chains, app rules and profiles.
    public func restoringDefaults() -> Choices {
        var c = Choices(slots: slots, widths: widths, heights: heights, paused: paused)
        c.widthPresets = widthPresets
        c.ignores = ignores
        c.sizes = sizes
        c.workspaces = workspaces
        c.chains = chains
        c.appRules = appRules
        c.profiles = profiles
        return c
    }

    // renameChain renames the chain at index to name and moves its shortcut, mouse buttons, button
    // clicks and menu entries to the new action name. It does nothing when index is out of range or another chain
    // already has the name.
    public mutating func renameChain(at index: Int, to name: String) {
        guard chains.indices.contains(index), !chains.contains(where: { $0.name == name }) else { return }
        let old = chains[index].actionName
        chains[index].name = name
        let new = chains[index].actionName
        if let sc = shortcuts.removeValue(forKey: old) {
            shortcuts[new] = sc
        }
        mouseButtons = mouseButtons.mapValues { $0 == old ? new : $0 }
        buttonClicks = buttonClicks.mapValues { $0 == old ? new : $0 }
        menu.order = menu.order.map { $0 == old ? new : $0 }
    }

    // encode returns choices as sorted JSON for saving.
    public static func encode(_ choices: Choices) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(choices)
    }

    // decode returns saved choices, or the defaults with the reason when data is empty or not
    // readable. A field that cannot be read takes its default and the rest still load, so a field
    // from a newer or older version never costs the others.
    public static func decode(_ data: Data) -> Loaded {
        guard !data.isEmpty else {
            return Loaded(choices: Choices(), fallback: "the saved choices are empty")
        }
        do {
            return Loaded(choices: try JSONDecoder().decode(Choices.self, from: data))
        } catch {
            return Loaded(choices: Choices(), fallback: "the saved choices are not readable: \(reason(error))")
        }
    }

    // reason writes a decoding error as its one-line description.
    private static func reason(_ error: Error) -> String {
        switch error {
        case DecodingError.dataCorrupted(let c), DecodingError.typeMismatch(_, let c),
            DecodingError.valueNotFound(_, let c), DecodingError.keyNotFound(_, let c):
            return c.debugDescription
        default:
            return "\(error)"
        }
    }
}

// Loaded is what a store read: the choices, and why they are the defaults when the saved ones could
// not be read.
public struct Loaded: Equatable, Sendable {
    // choices is what loaded, the defaults after a fallback.
    public var choices: Choices
    // fallback says why the saved choices were not used, nil when they were or none were saved.
    public var fallback: String?

    // init builds a load result.
    public init(choices: Choices, fallback: String? = nil) {
        self.choices = choices
        self.fallback = fallback
    }
}

// WindowInfo is what one pass knows about a movable window.
public struct WindowInfo: Equatable, Sendable {
    // id is the window's id.
    public var id: WindowID
    // bundle is the bundle ID of the window's app.
    public var bundle: String
    // frame is the window's frame in global top-left coordinates.
    public var frame: Frame
    // onHost reports whether the window is on the host display.
    public var onHost: Bool
    // isMain reports whether the window is its app's main window.
    public var isMain: Bool
    // isFilePanel reports whether the window is an open or save panel.
    public var isFilePanel: Bool
    // isFullScreen reports whether the window is in native fullscreen.
    public var isFullScreen: Bool
    // zoomRect is the window's green button rect, nil when the window did not report one.
    public var zoomRect: Frame?

    // init builds a window description.
    public init(
        id: WindowID, bundle: String, frame: Frame, onHost: Bool, isMain: Bool,
        isFilePanel: Bool = false, isFullScreen: Bool = false, zoomRect: Frame? = nil
    ) {
        self.id = id
        self.bundle = bundle
        self.frame = frame
        self.onHost = onHost
        self.isMain = isMain
        self.isFilePanel = isFilePanel
        self.isFullScreen = isFullScreen
        self.zoomRect = zoomRect
    }

    // promotingLone marks an app's one on-screen window as its main window when the app names none
    // of its on-screen windows main, so a pin holds an app whose main window is off screen. An open
    // or save panel is never promoted.
    public static func promotingLone(_ windows: [WindowInfo]) -> [WindowInfo] {
        var counts: [String: Int] = [:]
        var hasMain: Set<String> = []
        for w in windows where !w.isFilePanel {
            counts[w.bundle, default: 0] += 1
            if w.isMain {
                hasMain.insert(w.bundle)
            }
        }
        return windows.map { w in
            guard !w.isMain, !w.isFilePanel, counts[w.bundle] == 1, !hasMain.contains(w.bundle) else { return w }
            var out = w
            out.isMain = true
            return out
        }
    }

    // carrying returns the windows of last still on screen, each moved to its frame in frames with
    // its green button alongside, for an app too busy to answer a pass.
    public static func carrying(_ last: [WindowInfo], frames: [WindowID: Frame]) -> [WindowInfo] {
        last.compactMap { w in
            guard let f = frames[w.id] else { return nil }
            var out = w
            out.frame = f
            out.zoomRect = w.zoomRect.map {
                Frame(x: $0.x + f.x - w.frame.x, y: $0.y + f.y - w.frame.y, w: $0.w, h: $0.h)
            }
            return out
        }
    }
}

// Scene is what one pass sees.
public struct Scene: Sendable {
    // screen is the host display's usable frame, nil when none is attached.
    public var screen: Frame?
    // usable lists every display's usable frame, so a pin moved to another display's tiling layout
    // is found there. Empty means the host's alone.
    public var usable: [Frame]
    // isUltrawide reports whether the host display is an ultrawide.
    public var isUltrawide: Bool
    // hostScale is how many of the host's frame units make one point.
    public var hostScale: Double
    // windows lists the movable windows on every screen, front-most first.
    public var windows: [WindowInfo]
    // focused is the focused window's id, nil when none.
    public var focused: WindowID?
    // mouseHeld reports whether the primary mouse button is down.
    public var mouseHeld: Bool
    // now is the time of the pass in seconds.
    public var now: Double

    // init builds a scene.
    public init(
        screen: Frame?, usable: [Frame] = [], isUltrawide: Bool = true, hostScale: Double = 1,
        windows: [WindowInfo], focused: WindowID? = nil, mouseHeld: Bool = false, now: Double
    ) {
        self.screen = screen
        self.usable = usable
        self.isUltrawide = isUltrawide
        self.hostScale = hostScale
        self.windows = windows
        self.focused = focused
        self.mouseHeld = mouseHeld
        self.now = now
    }
}

// Edges names the edges a move keeps in place when a window will not shrink to fit.
public struct Edges: Equatable, Sendable {
    // right keeps the right edge instead of the left.
    public var right = false
    // bottom keeps the bottom edge instead of the top.
    public var bottom = false

    // init builds a set of edges.
    public init(right: Bool = false, bottom: Bool = false) {
        self.right = right
        self.bottom = bottom
    }
}

// Move is one window change a pass asks for.
public struct Move: Equatable, Sendable {
    // id is the window to move.
    public var id: WindowID
    // frame is where it goes, grown to any size the window is known to keep.
    public var frame: Frame
    // target is the frame the layout wants before any known minimum size is applied.
    public var target: Frame
    // anchor is the edges kept in place when the window will not shrink.
    public var anchor: Edges
    // exitFullScreen asks for the window to leave native fullscreen instead of a frame change.
    public var exitFullScreen: Bool
    // minimize asks for the window to go to the Dock or taskbar instead of a frame change.
    public var minimize = false
    // restore asks for the minimized window to come back at frame without taking focus.
    public var restore = false

    // init builds a move.
    public init(
        id: WindowID, frame: Frame, target: Frame? = nil, anchor: Edges = Edges(), exitFullScreen: Bool = false,
        minimize: Bool = false, restore: Bool = false
    ) {
        self.id = id
        self.frame = frame
        self.target = target ?? frame
        self.anchor = anchor
        self.exitFullScreen = exitFullScreen
        self.minimize = minimize
        self.restore = restore
    }
}

// Anchors holds the chosen layout and decides where each window belongs: pins in their slots on
// the ultrawide and free windows in the channel between the strips.
public final class Anchors {
    // tolerance is how many points a frame may drift before it is corrected.
    public static let tolerance = 2.0
    // burstMoves moves of one window inside burstSeconds put it on hold for holdSeconds.
    static let burstMoves = 4
    // burstSeconds is the window in which moves count toward a hold.
    static let burstSeconds = 10.0
    // holdSeconds is how long a window that fights its place is left alone.
    static let holdSeconds = 60.0
    // titleBand is how much of a free window's top stays on the channel when it hangs off the bottom.
    static let titleBand = 40.0
    // openSeconds is how long an anchored app being opened keeps its strip before its window shows.
    static let openSeconds = 30.0
    // minTile is the fewest points wide, or tall, a tile is made when apps share a slot.
    static let minTile = 320.0

    // Clamp records a window the channel narrowed: its own width and the width it was given.
    struct Clamp {
        // natural is the window's width before the clamp.
        var natural: Double
        // set is the width the clamp gave it.
        var set: Double
    }

    // Burst counts recent moves of one window to the same target.
    struct Burst {
        // target is the frame the moves aimed at.
        var target: Frame
        // moves is how many moves were made since since.
        var moves: Int
        // since is when the count started.
        var since: Double
        // holdUntil is when a hold ends, nil when none.
        var holdUntil: Double?
    }

    // choices is what the owner picked. The app saves it after each change.
    public var choices: Choices
    // clamped records the windows the channel narrowed.
    var clamped: [WindowID: Clamp] = [:]
    // lastChannel is the channel of the last pass, nil before the first.
    var lastChannel: Frame?
    // castOff holds the windows let free over the strips.
    var castOff: Set<WindowID> = []
    // stashed holds the windows parked at a screen edge, which the channel never pulls back in.
    public var stashed: Set<WindowID> = []
    // savedAt maps each window an action, an organize or a recall moved to when it last did, so the
    // display memory leaves a window the owner placed while a display was away where it is.
    public internal(set) var savedAt: [WindowID: Double] = [:]
    // bursts counts recent moves per window.
    var bursts: [WindowID: Burst] = [:]
    // holders maps each pinned bundle to its pin's holder, the window the menu and remoor name.
    var holders: [String: WindowID] = [:]
    // held maps each window a pin held in the last pass to the pin's bundle.
    var held: [WindowID: String] = [:]
    // holdAreas maps each window a pin held in the last pass to the frame the pin keeps it in.
    var holdAreas: [WindowID: Frame] = [:]
    // parts maps each held window an action placed inside its slot to that part of the slot.
    var parts: [WindowID: SlotPart] = [:]
    // openedAt maps an app moorings opened to when, so it keeps its strip while it opens.
    var openedAt: [String: Double] = [:]
    // present holds the bundles whose pinned window showed in the last pass, nil before one.
    var present: Set<String>?
    // now is the time of the last pass.
    var now = 0.0
    // lifted holds the pins lifted over their strip and the channel.
    var lifted: Set<WindowID> = []
    // released holds the pins let go after the owner moved them by hand.
    var released: Set<WindowID> = []
    // placed records where each pin was last put and when.
    var placed: [WindowID: PinPlacement] = [:]
    // zoom holds each window's green button rect as of the last pass.
    var zoom: [WindowID: ZoomSpot] = [:]
    // filled records where a free window's green button click filled the channel, and from where.
    var filled: [WindowID: ZoomFill] = [:]
    // saved records each window's frame before moorings first moved it with an action.
    var saved: [WindowID: Frame] = [:]
    // history holds the frames each window was moved away from, for undo-move and redo-move.
    public var history = History()
    // floors records the smallest size each window was seen to keep.
    var floors: [WindowID: Floor] = [:]
    // sizesChanged reports whether an app's learned size or a visit spot changed since takeSizesChanged
    // last ran.
    var sizesChanged = false
    // shortfall keeps, by window, the frame a window was last asked for and what it took when it fell
    // short, so a largest size is learned only when the same shortfall shows twice.
    var shortfall: [WindowID: (asked: Frame, got: Frame)] = [:]
    // leftOut holds the anchored apps the last pass found no room for in their slot's tiles.
    public internal(set) var leftOut: Set<String> = []
    // stacked holds the slots whose apps the last pass laid top to bottom rather than side by side.
    public internal(set) var stacked: Set<SlotKey> = []
    // sunk holds the windows moorings minimized because their app was left out, by bundle. They are
    // out of every scene, so only prune by alive forgets them.
    var sunk: [WindowID: String] = [:]
    // visiting holds the left-out apps the owner brought back up. A left-out app is in the Dock
    // unless it visits. A visit ends when he focuses a window it sits on, when its window lands in
    // a tile of its own, or when the app has no window left or is unanchored.
    public internal(set) var visiting: Set<String> = []
    // sinking holds, by window, when Moorings last minimized it, so the window shrinking into the
    // Dock is never read as the owner moving it.
    var sinking: [WindowID: Double] = [:]
    // rising holds, by window, when Moorings last asked a sunk window back from the Dock, so a restore
    // the platform missed is asked again once sinkSeconds pass.
    var rising: [WindowID: Double] = [:]
    // sinkSeconds is how long after Moorings minimizes a window the pass leaves it alone.
    static let sinkSeconds = 1.5
    // coverDown holds the cover apps whose windows moorings minimized so the slot's tiles show.
    var coverDown: Set<String> = []
    // coverSeen maps the cover windows a pass has seen while they live to their app, so a new one that
    // opens behind is sent down, one back from the Dock is not, and one the owner minimized comes back
    // when its app comes to the front.
    var coverSeen: [WindowID: String] = [:]
    // lastFocused is the window that was focused at the last pass, so only a change of focus ends a
    // visit.
    var lastFocused: WindowID?
    // visitOverlap is how far, in points each way, a visiting window must sit over a tiled window
    // before focus there sends the visitor back to the Dock.
    static let visitOverlap = 48.0
    // lastFront is the app that was in front at the last pass that knew one.
    var lastFront: String?
    // activatedApp is the app the platform last said came to the front, read once by the next pass.
    public var activatedApp: String?
    // dragging reports whether a pass saw the mouse button down since the last pass that acted.
    var dragging = false
    // pointerDragged reports whether the pointer traveled with a button down since the last pass that
    // acted, so only a pin the owner dragged is released, never one that shifts on its own.
    var pointerDragged = false
    // shortcutHeld reports whether a key a window shortcut holds is down now: Control, Option or Fn.
    var shortcutHeld = false
    // shortcutPressed reports whether such a key went down since the last pass that acted.
    var shortcutPressed = false
    // handMoved reports whether the pass under way may take a pin off its place as the owner's own
    // move: the pointer dragged, or a shortcut key was held, since the last pass that acted.
    var handMoved = false
    // tilingAreas is the usable frames the pass under way matches native tiling layouts in.
    var tilingAreas: [Frame] = []
    // seenAt records where each free window was left by the last pass that acted.
    var seenAt: [WindowID: Frame] = [:]
    // hung holds the free windows the owner dropped by hand, which may hang off the channel bottom.
    var hung: Set<WindowID> = []
    // pendingFill records when each window was asked to leave native fullscreen.
    var pendingFill: [WindowID: Double] = [:]
    // minPoints is the widest floor among the pins on each side.
    var minPoints: [Side: Double] = [:]
    // minBy names the bundle whose floor sets minPoints on each side.
    public internal(set) var minBy: [Side: String] = [:]
    // justPutAway lists the visiting apps the last pass sent back to the Dock for the first time, each
    // with the app the owner focused, for the app to tell the owner where they went.
    public internal(set) var justPutAway: [(app: String, by: String)] = []
    // justReleased lists the pins the last pass let go, for the app to tell the owner.
    public internal(set) var justReleased: [WindowID] = []
    // justWaiting lists the anchored apps the last pass started holding back because the host is too
    // narrow for both sides, for the app to tell the owner once.
    public internal(set) var justWaiting: [String] = []
    // lastWaiting is the side that waited in the last pass, nil when none.
    var lastWaiting: Side?
    // hostIsUltrawide reports whether the last pass's host was an ultrawide.
    public internal(set) var hostIsUltrawide = true
    // hostPoints is the usable width in points of the last pass's host, zero before the first pass.
    var hostPoints = 0.0
    // hostScale is how many of the last pass's host's frame units make one point.
    var hostScale = 1.0

    // init builds Anchors from saved choices.
    public init(choices: Choices = Choices()) {
        self.choices = choices
    }

    // widths returns the strip widths in effect.
    public var widths: Widths { Layout.widths(saved: choices.widths, config: nil).0 }

    // heights returns the top row heights in effect.
    public var heights: Heights {
        let saved = PartialHeights(left: choices.heights?.left, right: choices.heights?.right)
        return Layout.heights(saved: saved, config: PartialHeights()).0
    }

    // hostWidths returns the strip widths the host gives a held side: the chosen widths on an
    // ultrawide, else Layout.hostPair when both sides hold and Layout.hostWidth when one does.
    func hostWidths() -> Widths {
        if hostIsUltrawide {
            return widths
        }
        if emptySides().isEmpty {
            return Layout.hostPair
        }
        return Widths(left: Layout.hostWidth, right: Layout.hostWidth)
    }

    // setWidths saves a width pair, ignoring one that leaves no channel and any while the host is a
    // normal display, whose widths are fixed.
    public func setWidths(_ w: Widths) {
        if hostIsUltrawide, Layout.validSplit(w) {
            choices.widths = w
        }
    }

    // setTop saves side's top row height, ignoring one that leaves a row under the minimum.
    public func setTop(_ side: Side, _ pct: Double) {
        guard Layout.validTop(pct) else { return }
        var h = heights
        h[side] = pct
        choices.heights = h
    }

    // assignments returns the apps in each slot in tile order, empty for an empty slot.
    public func assignments() -> [SlotKey: [String]] {
        Dictionary(uniqueKeysWithValues: SlotKey.allCases.map { ($0, apps($0)) })
    }

    // apps returns the apps in the slot key in tile order, at most SlotKey.capacity, with blanks
    // and repeats dropped.
    public func apps(_ key: SlotKey) -> [String] {
        var seen: Set<String> = []
        let list = (choices.slots[key] ?? []).filter { !$0.isEmpty && seen.insert($0).inserted }
        return Array(list.prefix(SlotKey.capacity))
    }

    // slot returns the slot bundle is anchored in, nil when it is not anchored.
    public func slot(of bundle: String) -> SlotKey? {
        pins().first { $0.bundle == bundle }?.slot
    }

    // pins returns the anchored apps in slot order, then tile order. A bundle in two slots keeps the
    // first.
    public func pins() -> [Pin] {
        var seen: Set<String> = []
        var out: [Pin] = []
        for key in SlotKey.allCases {
            var tile = 0
            for bundle in apps(key) where seen.insert(bundle).inserted {
                out.append(Pin(bundle: bundle, slot: key, tile: tile))
                tile += 1
            }
        }
        return out
    }

    // assign makes bundle the only app in the slot key, and "" empties the slot. An app already in
    // another slot moves.
    public func assign(_ key: SlotKey, _ bundle: String) {
        unanchor(bundle)
        choices.slots[key] = bundle.isEmpty ? [] : [bundle]
    }

    // add puts bundle last in the slot key and reports whether it is there. An app already in
    // another slot moves there, still a cover if it was one, and forgets the spot it was dragged to
    // in its old slot. A full slot takes nothing.
    @discardableResult
    public func add(_ key: SlotKey, _ bundle: String) -> Bool {
        guard !bundle.isEmpty else { return false }
        if apps(key).contains(bundle) {
            return true
        }
        guard apps(key).count < SlotKey.capacity else { return false }
        let moving = slot(of: bundle) != nil
        let cover = isCover(bundle)
        unanchor(bundle)
        choices.slots[key] = apps(key) + [bundle]
        if cover {
            choices.covers.append(bundle)
        }
        if moving {
            clearSpot(bundle)
        }
        return true
    }

    // holds reports whether a pin held the window with id at the last pass.
    public func holds(_ id: WindowID) -> Bool {
        held[id] != nil
    }

    // coverWindows returns the windows of bundle a pass has seen as its cover and Moorings did not sink,
    // in id order, so its app coming to the front can ask which of them the owner minimized. It is
    // empty when bundle is no cover, is anchored to no slot, or has a window up, so a second window he
    // sent down stays, and an app taken out of its slot is never raised again.
    public func coverWindows(_ bundle: String) -> [WindowID] {
        guard isCover(bundle), slot(of: bundle) != nil,
            !held.contains(where: { $0.value == bundle && sunk[$0.key] == nil })
        else { return [] }
        return coverSeen.filter { $0.value == bundle && sunk[$0.key] == nil }.map(\.key).sorted()
    }

    // raiseCover marks the windows in minimized, cover windows of bundle the owner sent to the Dock
    // himself, as sunk by Moorings, so the next pass brings them back with the ones it sank. It marks
    // nothing while paused or when bundle is anchored to no slot.
    public func raiseCover(_ bundle: String, minimized: [WindowID]) {
        guard !choices.paused, slot(of: bundle) != nil else { return }
        for id in minimized where coverSeen[id] == bundle && sunk[id] == nil {
            sunk[id] = bundle
        }
    }

    // isCover reports whether bundle covers its slot. An app in no slot covers nothing, whatever the
    // saved covers say.
    public func isCover(_ bundle: String) -> Bool {
        choices.covers.contains(bundle) && slot(of: bundle) != nil
    }

    // toggleCover makes the anchored app bundle cover its slot, or puts it back among the slot's
    // tiles, and reports whether it covers now. An app not anchored never covers.
    @discardableResult
    public func toggleCover(_ bundle: String) -> Bool {
        coverDown.remove(bundle)
        if isCover(bundle) {
            choices.covers.removeAll { $0 == bundle }
            return false
        }
        guard slot(of: bundle) != nil else { return false }
        choices.covers.append(bundle)
        return true
    }

    // unanchor takes bundle out of every slot.
    public func unanchor(_ bundle: String) {
        guard !bundle.isEmpty else { return }
        for key in SlotKey.allCases where choices.slots[key]?.contains(bundle) ?? false {
            choices.slots[key] = choices.slots[key]?.filter { $0 != bundle }
        }
        choices.covers.removeAll { $0 == bundle }
        coverDown.remove(bundle)
    }

    // shift moves bundle by steps among the apps of its slot, earlier when steps is negative, and
    // reports whether it moved.
    @discardableResult
    public func shift(_ bundle: String, by steps: Int) -> Bool {
        guard let key = slot(of: bundle) else { return false }
        var list = apps(key)
        guard let i = list.firstIndex(of: bundle) else { return false }
        let j = min(max(i + steps, 0), list.count - 1)
        guard j != i else { return false }
        list.remove(at: i)
        list.insert(bundle, at: j)
        choices.slots[key] = list
        return true
    }

    // orderWords names the two ways an app moves among the apps of a slot that lays them top to
    // bottom when stacked, or side by side when not: toward the slot's start, then toward its end.
    public static func orderWords(stacked: Bool) -> (back: String, ahead: String) {
        stacked ? ("up", "down") : ("left", "right")
    }

    // clearSlots empties every slot.
    public func clearSlots() {
        setSlots(Dictionary(uniqueKeysWithValues: SlotKey.allCases.map { ($0, []) }))
    }

    // setSlots replaces every slot with slots. A cover stays a cover only when it stays in the same
    // slot, so no app is left marked as a cover once it is out of its slot.
    public func setSlots(_ slots: [SlotKey: [String]]) {
        let was = Dictionary(choices.covers.compactMap { b in slot(of: b).map { (b, $0) } }) { a, _ in a }
        choices.slots = slots
        choices.covers = choices.covers.filter { b in was[b].map { slot(of: b) == $0 } ?? false }
        coverDown = coverDown.filter(choices.covers.contains)
    }

    // lock adds bundle to the slot key and marks it opening, so it keeps its strip while the app
    // opens its window. It reports whether the slot took the app.
    @discardableResult
    public func lock(_ key: SlotKey, _ bundle: String, now: Double) -> Bool {
        guard add(key, bundle) else { return false }
        openedAt[bundle] = now
        return true
    }

    // launch marks every anchored app opening, so each keeps its strip through the first pass.
    public func launch(now: Double) {
        for pin in pins() {
            openedAt[pin.bundle] = now
        }
    }

    // opening returns the anchored apps still waiting for a window, in slot order. An app Moorings
    // sent to the Dock is not waiting, since opening it would bring its window back up.
    public func opening() -> [String] {
        pins().map(\.bundle).filter { openedAt[$0] != nil && !sunk.values.contains($0) }
    }

    // remoorNow forgets the windows on hold, the learned sizes, the visit spots, the releases and the
    // lifts, so the next pass places everything again. keepAppSizes keeps what each app was seen to
    // keep and where the owner left each visitor, for a display change rather than the owner asking.
    public func remoorNow(keepAppSizes: Bool = false) {
        if !keepAppSizes && !(choices.appSizes.isEmpty && choices.appMaxes.isEmpty && choices.spots.isEmpty) {
            choices.appSizes = [:]
            choices.appMaxes = [:]
            choices.spots = [:]
            sizesChanged = true
        }
        bursts = [:]
        floors = [:]
        placed = [:]
        released = []
        lifted = []
    }

    // holdsSpace reports whether bundle's pin keeps its strip: its window showed, moorings sent it to
    // the Dock, no pass ran yet, or moorings opened it moments ago.
    func holdsSpace(_ bundle: String) -> Bool {
        if present?.contains(bundle) ?? true || sunk.values.contains(bundle) {
            return true
        }
        guard let started = openedAt[bundle] else { return false }
        return now - started <= Self.openSeconds
    }

    // keepsStrip reports whether bundle's pin keeps its strip in the layout. On an ultrawide every pin
    // does, open or not, so an app that quits leaves its strip empty and nothing in the channel moves
    // when it quits or comes back. On a normal display a pin keeps it only while holdsSpace does,
    // since a strip there is a large share of the screen.
    func keepsStrip(_ bundle: String) -> Bool {
        hostIsUltrawide || holdsSpace(bundle)
    }

    // closedSides returns the sides of an ultrawide whose pins all have no window, so their strips
    // sit empty. A free window the owner moves there is left alone.
    func closedSides(_ pins: [Pin]) -> [Side] {
        guard hostIsUltrawide else { return [] }
        return [Side.left, .right].filter { side in
            let on = pins.filter { $0.slot.side == side }
            return !on.isEmpty && !on.contains { holdsSpace($0.bundle) }
        }
    }

    // room returns channel ch on screen widened over the closed sides, where free windows may sit
    // but Moorings never moves one.
    static func room(_ ch: Frame, _ screen: Frame, closed: [Side]) -> Frame {
        var r = ch
        if closed.contains(.left) {
            r.w += r.x - screen.x
            r.x = screen.x
        }
        if closed.contains(.right) {
            r.w = screen.x + screen.w - r.x
        }
        return r
    }

    // strayed reports whether frame f sits in room but outside channel ch, so the owner moved it into
    // an empty strip and it stays there.
    static func strayed(_ f: Frame, _ ch: Frame, _ room: Frame, open: Bool) -> Bool {
        room != ch && Actions.near(keep(f, room, open: open), f, tolerance: tolerance)
            && !Actions.near(keep(f, ch, open: open), f, tolerance: tolerance)
    }

    // stage returns the display moorings lays out: the host when it is an ultrawide or an app is
    // anchored, else nil, so a normal display with nothing anchored behaves like any other display.
    public func stage(_ screens: Screens) -> Int? {
        screens.isUltrawide || !pins().isEmpty ? screens.host : nil
    }

    // waitingSide returns the side whose anchored apps wait in the channel as free windows: the right
    // when the host is a normal display narrower than three times Layout.hostThirdPoints and both
    // sides keep their strip, else nil. The left always holds, since no anchor time is kept.
    public func waitingSide() -> Side? {
        guard !hostIsUltrawide, hostPoints < 3 * Layout.hostThirdPoints else { return nil }
        let held = Set(pins().filter { holdsSpace($0.bundle) }.map(\.slot.side))
        return held.count == 2 ? .right : nil
    }

    // activePins returns the pins in slot order less those on the waiting side.
    public func activePins() -> [Pin] {
        let waiting = waitingSide()
        return pins().filter { $0.slot.side != waiting }
    }

    // emptySides returns the sides with no anchored app keeping its strip, which the channel takes.
    // A waiting side is empty.
    public func emptySides() -> [Side] {
        let held = Set(activePins().filter { keepsStrip($0.bundle) }.map(\.slot.side))
        return [Side.left, .right].filter { !held.contains($0) }
    }

    // splitSides returns the sides where both slots hold an anchored app keeping its strip, so each
    // slot takes a row.
    public func splitSides() -> [Side] {
        let held = Set(activePins().filter { keepsStrip($0.bundle) }.map(\.slot))
        return [Side.left, .right].filter { side in held.filter { $0.side == side }.count > 1 }
    }

    // inUse returns the strip widths in use: the host's widths, with 0 for an empty side. On screen,
    // each held side grows to fit the widest pin there that will not shrink, while the channel keeps
    // at least Layout.minChannelPct, and on a normal display at least Layout.hostThirdPoints.
    public func inUse(_ screen: Frame? = nil) -> Widths {
        let w = hostWidths()
        let empty = emptySides()
        let left = empty.contains(.left) ? 0 : w.left
        let right = empty.contains(.right) ? 0 : w.right
        guard let screen, screen.w > 0 else { return Widths(left: left, right: right) }
        let grow = { (side: Side, pct: Double) -> Double in
            pct > 0 ? max(0, ((self.minPoints[side] ?? 0) + 0.5) * 100 / screen.w - pct) : 0
        }
        var gl = grow(.left, left)
        var gr = grow(.right, right)
        let floorPct =
            hostIsUltrawide
            ? Layout.minChannelPct : max(Layout.minChannelPct, Layout.hostThirdPoints * hostScale * 100 / screen.w)
        let room = max(0, 100 - floorPct - left - right)
        if gl + gr > room {
            let total = gl + gr
            gl = gl * room / total
            gr = gr * room / total
        }
        return Widths(left: left + gl, right: right + gr)
    }

    // channel returns the channel on screen, the host display's usable frame.
    public func channel(_ screen: Frame) -> Frame {
        let w = inUse(screen)
        return Geometry.regions(screen, w.left, w.right).channel
    }

    // slotFrame returns where the slot key sits on screen at its side's width, the chosen width when
    // the side is empty.
    public func slotFrame(_ screen: Frame, _ key: SlotKey) -> Frame {
        strip(screen, key.side, key.row)
    }

    // strip returns row of the strip on side, the whole strip when row is nil, at the side's width,
    // the host's width when the side is empty.
    func strip(_ screen: Frame, _ side: Side, _ row: Row?) -> Frame {
        let use = inUse(screen)
        let host = hostWidths()
        let pct = side == .left ? (use.left > 0 ? use.left : host.left) : (use.right > 0 ? use.right : host.right)
        return Geometry.slot(screen, side, row, pct, topPct: heights[side])
    }

    // rows returns the row of each held pin, nil when its slot has the side to itself.
    func rows(_ held: [Pin]) -> [String: Row?] {
        var out: [String: Row?] = [:]
        for side in [Side.left, .right] {
            let list = held.filter { $0.slot.side == side }
            let whole = Set(list.map(\.slot)).count == 1
            for pin in list {
                out[pin.bundle] = whole ? nil : pin.slot.row
            }
        }
        return out
    }

    // tiles returns the frame each of held's apps takes in area, keyed by bundle, and the apps left
    // out. Walking held in tile order, an app joins while every joined app still gets minTile points
    // or its known size along the area's longer side, and its known size across fits the area. The
    // joined apps share the longer side, equal but for an app known to keep a larger size, which
    // takes that size while the others share the rest. A lone app takes the whole area even when it
    // is too big for it.
    func tiles(_ held: [Pin], _ area: Frame, windows: [WindowInfo]) -> (frames: [String: Frame], out: [String]) {
        let list = held.sorted { $0.tile < $1.tile }.map(\.bundle)
        guard list.count > 1 else { return (Dictionary(uniqueKeysWithValues: list.map { ($0, area) }), []) }
        let across = area.w >= area.h
        let total = across ? area.w : area.h
        let crossTotal = across ? area.h : area.w
        var joined: [String] = []
        var need: [Double] = []
        var out: [String] = []
        for bundle in list {
            let known = knownSize(bundle, windows)
            let along = max(Self.minTile * hostScale, across ? known.w : known.h)
            if (across ? known.h : known.w) > crossTotal + Self.tolerance
                || Self.share(total, need + [along]) == nil
            {
                out.append(bundle)
                continue
            }
            joined.append(bundle)
            need.append(along)
        }
        if joined.isEmpty {
            joined = [out.removeFirst()]
        }
        guard joined.count > 1, let sizes = Self.share(total, need) else {
            return ([joined[0]: area], out)
        }
        var frames: [String: Frame] = [:]
        var at = 0.0
        for (i, bundle) in joined.enumerated() {
            let lo = (across ? area.x : area.y) + at.rounded()
            at += sizes[i]
            let hi =
                i == joined.count - 1
                ? (across ? area.x + area.w : area.y + area.h) : (across ? area.x : area.y) + at.rounded()
            frames[bundle] =
                across
                ? Frame(x: lo, y: area.y, w: hi - lo, h: area.h) : Frame(x: area.x, y: lo, w: area.w, h: hi - lo)
        }
        return (frames, out)
    }

    // coversToLower returns the cover apps to send down because front, a tiled app of their slot,
    // just came to the front. Only a change of front lowers a cover, so one the owner brings back
    // stays up.
    func coversToLower(_ front: String?, _ pins: [Pin]) -> Set<String> {
        guard let front, front != lastFront, !isCover(front), !leftOut.contains(front),
            let slot = pins.first(where: { $0.bundle == front })?.slot
        else { return [] }
        let covers = pins.filter { $0.slot == slot && isCover($0.bundle) && !coverDown.contains($0.bundle) }
        return Set(covers.map(\.bundle))
    }

    // visitsToEnd returns the visiting apps to send back to the Dock because the owner just focused a
    // tiled window that one of their windows sits over by visitOverlap points each way.
    func visitsToEnd(_ scene: Scene) -> Set<String> {
        guard let id = scene.focused, id != lastFocused, let bundle = held[id], !isCover(bundle),
            !leftOut.contains(bundle), let focused = scene.windows.first(where: { $0.id == id })
        else { return [] }
        return visiting.filter { app in
            scene.windows.contains { $0.bundle == app && Self.overlaps($0.frame, focused.frame, by: Self.visitOverlap) }
        }
    }

    // visitTarget returns where visiting window w of bundle belongs: the spot the owner last dragged
    // the app to, while that lies on screen, or else target. A move after the mouse was down makes
    // w's frame the new spot, and a move he did not make is put back rather than read as a release.
    func visitTarget(
        _ w: WindowInfo, _ bundle: String, _ target: Frame, _ anchor: Edges, _ screen: Frame, dropped: Bool
    ) -> Frame {
        if let last = placed[w.id], now - last.t > Self.releaseGrace,
            !Actions.near(w.frame, last.at, tolerance: Self.tolerance),
            !Actions.near(w.frame, fit(w.id, last.target, anchor), tolerance: Self.tolerance)
        {
            if dropped {
                choices.spots[bundle] = w.frame
                sizesChanged = true
                placed[w.id] = PinPlacement(target: w.frame, at: w.frame, t: now)
            } else {
                placed[w.id]?.at = w.frame
            }
        }
        guard let spot = choices.spots[bundle], Self.within(spot, screen) else { return target }
        return spot
    }

    // isDown reports whether bundle is left out of its slot and sits in the Dock, not visiting.
    public func isDown(_ bundle: String) -> Bool {
        leftOut.contains(bundle) && !visiting.contains(bundle) && sunk.values.contains(bundle)
    }

    // clearSpot forgets where the owner dragged bundle, so its next visit opens in its slot's corner.
    public func clearSpot(_ bundle: String) {
        choices.spots[bundle] = nil
    }

    // visits returns what Moorings keeps of its Dock and its visits across its own restart.
    public var visits: Visits {
        Visits(sunk: sunk, visiting: visiting.sorted())
    }

    // resume takes back the windows Moorings sank and the apps the owner brought back, as kept before
    // Moorings restarted.
    public func resume(_ kept: Visits) {
        sunk.merge(kept.sunk) { $1 }
        visiting.formUnion(kept.visiting)
    }

    // overlaps reports whether a and b share at least by points across and by points down.
    static func overlaps(_ a: Frame, _ b: Frame, by: Double) -> Bool {
        let across = min(a.x + a.w, b.x + b.w) - max(a.x, b.x)
        let down = min(a.y + a.h, b.y + b.h) - max(a.y, b.y)
        return across >= by && down >= by
    }

    // knownSize returns the largest size bundle's held windows were seen to keep, or its saved size
    // when none is held yet.
    func knownSize(_ bundle: String, _ windows: [WindowInfo]) -> Floor {
        let kept = windows.filter { $0.bundle == bundle && held[$0.id] == bundle }.compactMap { floors[$0.id] }
        guard !kept.isEmpty else { return choices.appSizes[bundle] ?? Floor(w: 0, h: 0) }
        return Floor(w: kept.map(\.w).max() ?? 0, h: kept.map(\.h).max() ?? 0)
    }

    // share splits total into one size per entry of need, equal but never under an entry's need,
    // the larger needs taken first and the rest shared equally. It is nil when the needs do not fit.
    static func share(_ total: Double, _ need: [Double]) -> [Double]? {
        guard !need.isEmpty, need.reduce(0, +) <= total + tolerance else { return nil }
        var fixed: [Int: Double] = [:]
        while true {
            let rest = total - fixed.values.reduce(0, +)
            let open = need.indices.filter { fixed[$0] == nil }
            guard !open.isEmpty else { break }
            let each = rest / Double(open.count)
            let over = open.filter { need[$0] > each }
            if over.isEmpty {
                return need.indices.map { fixed[$0] ?? each }
            }
            for i in over {
                fixed[i] = need[i]
            }
        }
        return need.indices.map { fixed[$0] ?? 0 }
    }

    // pinsWindow reports whether pin holds w. The pin's holder is the window it already holds, or
    // else the app's main window, which it then keeps. With slotStacks on, the pin also holds every
    // other window of the app on the ultrawide, stacked in the slot; with it off they are kept in the
    // channel like any free window. An open or save panel is never held.
    func pinsWindow(_ pin: Pin, _ w: WindowInfo) -> Bool {
        if let held = holders[pin.bundle] {
            if held == w.id {
                return true
            }
        } else if w.isMain && !w.isFilePanel && !w.isFullScreen {
            holders[pin.bundle] = w.id
            return true
        }
        return choices.slotStacks && w.onHost && !w.isFilePanel
    }

    // claim gives each pin without a holder the front-most window of its app that lies inside the
    // pin's strip, so the window the owner sees anchored keeps the pin when the old holder closed or
    // moorings just started. A pin with no window there is left to pinsWindow, which takes the main
    // window.
    func claim(_ windows: [WindowInfo], _ pins: [Pin], _ screen: Frame) {
        for pin in pins where holders[pin.bundle] == nil {
            let area = strip(screen, pin.slot.side, nil)
            let w = windows.first {
                $0.bundle == pin.bundle && $0.onHost && !$0.isFilePanel && !$0.isFullScreen
                    && Self.within($0.frame, area)
            }
            if let w {
                holders[pin.bundle] = w.id
            }
        }
    }

    // within reports whether frame f lies inside area, give or take tolerance on each edge.
    static func within(_ f: Frame, _ area: Frame) -> Bool {
        f.x >= area.x - tolerance && f.y >= area.y - tolerance
            && f.x + f.w <= area.x + area.w + tolerance && f.y + f.h <= area.y + area.h + tolerance
    }

    // slotWindows returns the windows the pins in slot key held in the last pass, in id order.
    public func slotWindows(_ key: SlotKey) -> [WindowID] {
        let list = Set(apps(key))
        return held.filter { list.contains($0.value) }.keys.sorted()
    }

    // actionArea returns the area a position action on the window with id works in: the frame its
    // pin held it in during the last pass, else area.
    public func actionArea(_ id: WindowID, else area: Frame) -> Frame {
        holdAreas[id] ?? area
    }

    // holdPart keeps the held window with id at frame, the part of its slot an action named name
    // chose, until the window closes or the part is cleared. It reports whether the window is held.
    @discardableResult
    public func holdPart(_ id: WindowID, _ name: String, _ frame: Frame) -> Bool {
        guard let area = holdAreas[id], area.w > 0, area.h > 0 else { return false }
        let unit = Frame(
            x: (frame.x - area.x) / area.w, y: (frame.y - area.y) / area.h,
            w: frame.w / area.w, h: frame.h / area.h)
        parts[id] = SlotPart(name: name, unit: unit)
        placed[id] = nil
        return true
    }

    // clearPart gives the window with id its whole slot again on the next pass, and reports whether
    // it had a part.
    @discardableResult
    public func clearPart(_ id: WindowID) -> Bool {
        guard parts.removeValue(forKey: id) != nil else { return false }
        placed[id] = nil
        return true
    }

    // part returns the part of its slot the window with id is held at, nil for the whole slot.
    public func part(_ id: WindowID) -> SlotPart? {
        parts[id]
    }

    // nextSlotWindow returns the window after id, or before it when backward, wrapping at the ends,
    // nil when id is not held or is alone. In a slot with a cover window up or in docked, the walk is
    // the whole slot, since the cover hides the tiles: each tiled app's windows in tile order, then
    // the cover's. Otherwise it is the windows held in the same tile as id in the last pass. docked
    // holds the cover windows the platform says are minimized.
    public func nextSlotWindow(after id: WindowID, backward: Bool = false, docked: Set<WindowID> = []) -> WindowID? {
        guard let bundle = held[id], let area = holdAreas[id] else { return nil }
        let list =
            slot(of: bundle).flatMap { coverWalk($0, docked: docked) }
            ?? holdAreas.filter { $0.value == area }.keys.sorted()
        guard list.count > 1, let i = list.firstIndex(of: id) else { return nil }
        return list[(i + (backward ? list.count - 1 : 1)) % list.count]
    }

    // coverWalk returns the windows the cycle walks in key when an app there covers it: the windows
    // held for each tiled app that is not left out, in tile order, then each cover's windows that are
    // up or in docked, in id order. It is nil when no cover of key has such a window.
    func coverWalk(_ key: SlotKey, docked: Set<WindowID>) -> [WindowID]? {
        let list = apps(key)
        let covers = list.filter(isCover).flatMap { b in
            Set(held.filter { $0.value == b && sunk[$0.key] == nil }.keys)
                .union(docked.filter { coverSeen[$0] == b }).sorted()
        }
        guard !covers.isEmpty else { return nil }
        let tiled = list.filter { !isCover($0) && !leftOut.contains($0) }.flatMap { b in
            held.filter { $0.value == b }.keys.sorted()
        }
        return tiled + covers
    }

    // dockedCovers returns the cover windows of the slot holding id that may be in the Dock: seen as
    // a cover, and sunk or not held in the last pass. The platform confirms which are minimized, so a
    // closed window, or one on another Space, is never walked to.
    public func dockedCovers(near id: WindowID) -> [WindowID] {
        guard let bundle = held[id], let key = slot(of: bundle) else { return [] }
        let covers = Set(apps(key).filter(isCover))
        return coverSeen.filter { covers.contains($0.value) && (held[$0.key] == nil || sunk[$0.key] != nil) }
            .map(\.key).sorted()
    }

    // downCover returns the app of id when id is a cover window in the Dock, one Moorings sank or the
    // last pass did not hold, so the cycle brings it back before raising it. It is nil for any other
    // window.
    public func downCover(_ id: WindowID) -> String? {
        held[id] == nil || sunk[id] != nil ? coverSeen[id] : nil
    }

    // pin returns the pin for bundle, or nil when the app is not anchored or its side waits.
    func pin(_ bundle: String) -> Pin? {
        activePins().first { $0.bundle == bundle }
    }

    // pinned reports whether a pin holds w.
    public func pinned(_ w: WindowInfo) -> Bool {
        guard let pin = pin(w.bundle) else { return false }
        return pinsWindow(pin, w)
    }

    // hasCastOff reports whether any window is cast off.
    public var hasCastOff: Bool { !castOff.isEmpty }

    // isCastOff reports whether the window with id is cast off.
    public func isCastOff(_ id: WindowID) -> Bool {
        castOff.contains(id)
    }

    // castReason returns why w cannot be cast off, or nil when it can. host is the host display's
    // usable frame, nil when none is attached.
    public func castReason(_ w: WindowInfo?, host: Frame?) -> String? {
        guard let w else { return "There is no focused window to cast off." }
        if host == nil || !w.onHost {
            return "Only windows on the anchoring display are held in the channel."
        }
        if pinned(w) {
            return "Pinned windows stay in their slot."
        }
        return nil
    }

    // toggleCastOff lets free window w cover the strips, or puts it back under the channel rules,
    // and reports whether it changed.
    @discardableResult
    public func toggleCastOff(_ w: WindowInfo?, host: Frame?) -> Bool {
        if let w, castOff.remove(w.id) != nil {
            return true
        }
        guard let w, castReason(w, host: host) == nil else { return false }
        castOff.insert(w.id)
        return true
    }

    // prune forgets cast-off, stashed and saved windows that no longer exist, so a later window with
    // a reused id is held in the channel and undo is not offered for a closed window.
    public func prune(alive: Set<WindowID>) {
        castOff.formIntersection(alive)
        stashed.formIntersection(alive)
        saved = saved.filter { alive.contains($0.key) }
        sunk = sunk.filter { alive.contains($0.key) }
        shortfall = shortfall.filter { alive.contains($0.key) }
        sinking = sinking.filter { alive.contains($0.key) }
        rising = rising.filter { alive.contains($0.key) }
        coverSeen = coverSeen.filter { alive.contains($0.key) }
        parts = parts.filter { alive.contains($0.key) }
        savedAt = savedAt.filter { alive.contains($0.key) }
    }

    // place returns a move of w to frame unless it is already there. A window that keeps moving
    // away from the same frame is left alone for holdSeconds.
    func place(_ w: WindowInfo, _ target: Frame, _ anchor: Edges = Edges()) -> Move? {
        let frame = fit(w.id, target, anchor)
        var b = bursts[w.id]
        if let current = b, !Actions.near(current.target, frame, tolerance: Self.tolerance) {
            b = nil
        }
        if let until = b?.holdUntil, now < until {
            return nil
        }
        if Actions.near(w.frame, frame, tolerance: Self.tolerance) {
            return nil
        }
        var burst = b ?? Burst(target: frame, moves: 0, since: now)
        burst.holdUntil = nil
        if now - burst.since > Self.burstSeconds {
            burst.moves = 0
            burst.since = now
        }
        burst.moves += 1
        if burst.moves >= Self.burstMoves {
            burst.moves = 0
            burst.since = now
            burst.holdUntil = now + Self.holdSeconds
        }
        bursts[w.id] = burst
        return Move(id: w.id, frame: frame, target: target, anchor: anchor)
    }

    // spans reports whether frame f reaches past both edges of channel ch, as a window macOS zoomed
    // to the whole display does.
    static func spans(_ f: Frame, _ ch: Frame) -> Bool {
        f.x < ch.x - tolerance && f.x + f.w > ch.x + ch.w + tolerance
    }

    // keep returns f no wider or taller than channel ch and between its side edges. Below ch's top
    // it stays where it is when open, so a window the owner dragged down hangs off the screen as
    // macOS allows with at least titleBand of its top on the channel. Otherwise f is kept wholly
    // inside ch, so an app that grows its own window past the bottom keeps its controls on screen.
    static func keep(_ f: Frame, _ ch: Frame, open: Bool) -> Frame {
        var k = Geometry.clamp(f, ch)
        if open {
            k.y = max(ch.y, min(f.y, ch.y + ch.h - min(k.h, titleBand)))
        }
        return k
    }

    // drop marks free window w as hung when it moved since the last pass while the mouse button was
    // down, so the owner dragged it, and clears the mark when anything else moved it. It records
    // where w is now; settle overwrites that with any move it makes.
    func drop(_ w: WindowInfo, dropped: Bool) {
        if let last = seenAt[w.id], !Actions.near(last, w.frame, tolerance: Self.tolerance) {
            if dropped {
                hung.insert(w.id)
            } else {
                hung.remove(w.id)
            }
        }
        seenAt[w.id] = w.frame
    }

    // settle keeps free window w inside channel ch, and lets a window the channel once narrowed grow
    // back toward its own width when the channel widens. A zoomed window is the owner's own request,
    // so pulling it back never counts toward a hold. When the channel moved from old, a window on
    // its old edges that the channel did not narrow follows them: one filling it keeps filling it,
    // and one on a single edge slides with that edge at its own width. A window in hung may hang
    // off the bottom.
    func settle(_ w: WindowInfo, _ ch: Frame, zoomed: Bool = false, old: Frame? = nil) -> Move? {
        let open = hung.contains(w.id)
        if zoomed {
            bursts[w.id] = nil
        }
        let narrowed = clamped[w.id].map { abs(w.frame.w - $0.set) <= Self.tolerance } ?? false
        if let old, !narrowed, !Actions.near(old, ch, tolerance: Self.tolerance) {
            let left = abs(w.frame.x - old.x) <= Self.tolerance
            let right = abs(w.frame.x + w.frame.w - (old.x + old.w)) <= Self.tolerance
            if left || right {
                var f = w.frame
                if left && right {
                    f.x = ch.x
                    f.w = ch.w
                } else {
                    f.x = left ? ch.x : ch.x + ch.w - f.w
                }
                clamped[w.id] = nil
                return place(w, Self.keep(f, ch, open: open))
            }
        }
        var c = clamped[w.id]
        if let current = c, abs(w.frame.w - current.set) > Self.tolerance {
            c = nil
        }
        var f = w.frame
        if let c {
            f.w = c.natural
        }
        let want = Self.keep(f, ch, open: open)
        clamped[w.id] = want.w < f.w ? Clamp(natural: f.w, set: want.w) : nil
        return place(w, want)
    }

    // weigh lets go of what the pins hold: their placements and the windows they held in the last
    // pass. The pass that pauses Moorings calls it, so resume places every pin afresh.
    public func weigh() {
        placed = [:]
        held = [:]
        holdAreas = [:]
    }

    // moor returns the moves that put every pin in its slot, or over the channel while lifted, and
    // every free window on the ultrawide in the channel. An anchored app's other windows are free
    // windows, and an open or save panel is never moved. A pin the owner moved off its place, by a
    // pointer drag, a shortcut or a native tiling layout, is released and left alone. Native
    // fullscreen is turned back into a slot or a channel fill when the choices say so. Nothing
    // moves while paused, while the mouse button is down, or without an ultrawide.
    public func moor(_ scene: Scene) -> [Move] {
        justReleased = []
        justPutAway = []
        justWaiting = []
        hostIsUltrawide = scene.isUltrawide
        hostScale = scene.hostScale
        hostPoints = (scene.screen?.w ?? 0) / scene.hostScale
        if choices.paused {
            weigh()
            return []
        }
        if scene.mouseHeld {
            dragging = true
        }
        guard !scene.mouseHeld, let screen = scene.screen else { return [] }
        let dropped = dragging
        dragging = false
        handMoved = pointerDragged || shortcutPressed || shortcutHeld
        pointerDragged = false
        shortcutPressed = false
        tilingAreas = scene.usable.isEmpty ? [screen] : scene.usable
        now = scene.now
        let all = pins()
        var shown: Set<String> = []
        held = [:]
        holdAreas = [:]
        holders = holders.filter { id in scene.windows.contains { $0.id == id.value } }
        claim(scene.windows, all, screen)
        for w in scene.windows {
            if let pin = pin(w.bundle, in: all), pinsWindow(pin, w) {
                shown.insert(pin.bundle)
                held[w.id] = pin.bundle
                if floors[w.id] == nil, let known = choices.appSizes[pin.bundle] {
                    floors[w.id] = known
                }
            }
        }
        present = shown
        for bundle in shown {
            openedAt[bundle] = nil
        }
        let waiting = waitingSide()
        if let waiting, lastWaiting == nil {
            justWaiting = all.filter { $0.slot.side == waiting && holdsSpace($0.bundle) }.map(\.bundle)
        }
        lastWaiting = waiting
        let pins = all.filter { $0.slot.side != waiting }
        held = held.filter { id in pins.contains { $0.bundle == id.value } }
        let rows = rows(pins.filter { keepsStrip($0.bundle) })
        for w in scene.windows {
            doubt(w)
        }
        measure(scene.windows, pins)
        let use = inUse(screen)
        let h = heights
        let ch = Geometry.regions(screen, use.left, use.right).channel
        let kept = pins.filter { keepsStrip($0.bundle) }
        var tileAreas: [String: Frame] = [:]
        leftOut = []
        stacked = []
        for key in SlotKey.allCases {
            let inSlot = kept.filter { $0.slot == key }
            guard let first = inSlot.first else { continue }
            let pct = key.side == .left ? use.left : use.right
            let area = Geometry.slot(screen, key.side, rows[first.bundle] ?? nil, pct, topPct: h[key.side])
            if area.w < area.h {
                stacked.insert(key)
            }
            let laid = tiles(inSlot.filter { !isCover($0.bundle) }, area, windows: scene.windows)
            tileAreas.merge(laid.frames) { $1 }
            for pin in inSlot where isCover(pin.bundle) {
                tileAreas[pin.bundle] = area
            }
            for bundle in laid.out {
                tileAreas[bundle] = area
            }
            leftOut.formUnion(laid.out)
        }
        let room = Self.room(ch, screen, closed: closedSides(pins))
        let old = lastChannel
        lastChannel = ch
        var moves: [Move] = []
        var seen: Set<WindowID> = []
        let front = activatedApp ?? scene.focused.flatMap { id in scene.windows.first { $0.id == id }?.bundle }
        if let app = activatedApp, leftOut.contains(app), sunk.values.contains(app) {
            visiting.insert(app)
        }
        activatedApp = nil
        let ending = visitsToEnd(scene)
        visiting.subtract(ending)
        if let id = scene.focused, let by = held[id] {
            for app in ending.sorted() where !choices.toldPutAway.contains(app) {
                choices.toldPutAway.append(app)
                sizesChanged = true
                justPutAway.append((app, by))
            }
        }
        lastFocused = scene.focused
        var landed: Set<String> = []
        let lowering = coversToLower(front, pins)
        if let front, front != lastFront, isCover(front) {
            coverDown.remove(front)
        }
        lastFront = front ?? lastFront
        for w in scene.windows {
            seen.insert(w.id)
            if let pin = pin(w.bundle, in: pins), pinsWindow(pin, w) {
                if let t = sinking[w.id], now - t < Self.sinkSeconds {
                    continue
                }
                // A window Moorings sank that shows again without Moorings asking was brought back by
                // the owner, so its app visits.
                if sunk[w.id] != nil, rising[w.id] == nil, leftOut.contains(pin.bundle) {
                    visiting.insert(pin.bundle)
                }
                sunk[w.id] = nil
                rising[w.id] = nil
                // Only the window the pin held is sent back from native fullscreen. Another window
                // of the app, such as a video player's fullscreen window, is left alone.
                if w.isFullScreen {
                    if choices.pinFullscreenFills, holders[pin.bundle] == w.id,
                        let exit = leaveFullScreen(w)
                    {
                        moves.append(exit)
                    }
                    continue
                }
                pendingFill[w.id] = nil
                castOff.remove(w.id)
                clamped[w.id] = nil
                if leftOut.contains(pin.bundle), !visiting.contains(pin.bundle), front == pin.bundle {
                    visiting.insert(pin.bundle)
                }
                if leftOut.contains(pin.bundle), !visiting.contains(pin.bundle) {
                    sunk[w.id] = pin.bundle
                    sinking[w.id] = now
                    moves.append(Move(id: w.id, frame: w.frame, minimize: true))
                    continue
                }
                if isCover(pin.bundle) {
                    let opened = coverSeen.updateValue(pin.bundle, forKey: w.id) == nil && lastFront != pin.bundle
                    if opened || lowering.contains(pin.bundle) {
                        sunk[w.id] = pin.bundle
                        sinking[w.id] = now
                        coverDown.insert(pin.bundle)
                        moves.append(Move(id: w.id, frame: w.frame, minimize: true))
                        continue
                    }
                    coverDown.remove(pin.bundle)
                }
                let side = pin.slot.side
                let row = rows[pin.bundle] ?? nil
                let pct = side == .left ? use.left : use.right
                let area = tileAreas[pin.bundle] ?? Geometry.slot(screen, side, row, pct, topPct: h[side])
                holdAreas[w.id] = area
                var target =
                    lifted.contains(w.id)
                    ? Geometry.lift(screen, side, use.left, use.right)
                    : parts[w.id].map { $0.frame(in: area) } ?? area
                let anchor = Edges(right: side == .right, bottom: row == .bottom)
                if leftOut.contains(pin.bundle), !lifted.contains(w.id) {
                    target = visitTarget(w, pin.bundle, target, anchor, screen, dropped: dropped)
                }
                let bound =
                    holders[pin.bundle] == w.id && w.onHost ? Geometry.lift(screen, side, use.left, use.right) : nil
                if let move = moorPin(w, target, anchor, bound: bound) {
                    moves.append(move)
                } else if visiting.contains(pin.bundle), !leftOut.contains(pin.bundle), !released.contains(w.id) {
                    landed.insert(pin.bundle)
                }
            } else if w.onHost, !w.isFilePanel {
                // A window no pin holds has no slot place to keep, so a later hold starts fresh
                // instead of reading its time in the channel as a move by hand.
                placed[w.id] = nil
                parts[w.id] = nil
                released.remove(w.id)
                if sinking[w.id].map({ now - $0 >= Self.sinkSeconds }) ?? true {
                    sunk[w.id] = nil
                    rising[w.id] = nil
                }
                cap(w.id, ch)
                drop(w, dropped: dropped)
                if w.isFullScreen {
                    if choices.fullscreenFills, let exit = leaveFullScreen(w) {
                        moves.append(exit)
                    }
                } else if let started = pendingFill[w.id] {
                    pendingFill[w.id] = nil
                    clamped[w.id] = nil
                    if let move = now - started <= Self.pendingSeconds ? place(w, ch) : settle(w, ch) {
                        moves.append(move)
                    }
                } else if stashed.contains(w.id) {
                    clamped[w.id] = nil
                } else if castOff.contains(w.id) {
                    // A cast-off window loses its clamped width, so it never grows back to it later.
                    clamped[w.id] = nil
                    cacheZoom(w, w.frame, free: true)
                } else if !(w.id == scene.focused && Self.spans(w.frame, ch)),
                    Self.strayed(w.frame, ch, room, open: hung.contains(w.id))
                {
                    clamped[w.id] = nil
                    cacheZoom(w, w.frame, free: true)
                } else if let move = settle(w, ch, zoomed: w.id == scene.focused && Self.spans(w.frame, ch), old: old) {
                    seenAt[w.id] = move.frame
                    moves.append(move)
                } else {
                    cacheZoom(w, w.frame, free: true)
                }
            }
        }
        let anchored = Set(all.map(\.bundle))
        if choices.spots.keys.contains(where: { !anchored.contains($0) }) {
            choices.spots = choices.spots.filter { anchored.contains($0.key) }
            sizesChanged = true
        }
        visiting = visiting.filter { bundle in
            anchored.contains(bundle) && !landed.contains(bundle)
                && (scene.windows.contains { $0.bundle == bundle } || sunk.values.contains(bundle))
        }
        for (id, bundle) in sunk.sorted(by: { $0.key < $1.key })
        where !seen.contains(id) && (!leftOut.contains(bundle) || visiting.contains(bundle))
            && !coverDown.contains(bundle)
        {
            if let asked = rising[id], now - asked < Self.sinkSeconds {
                continue
            }
            rising[id] = now
            let saved = visiting.contains(bundle) ? choices.spots[bundle] : nil
            let spot = saved.flatMap { Self.within($0, screen) ? $0 : nil }
            moves.append(Move(id: id, frame: spot ?? tileAreas[bundle] ?? ch, restore: true))
        }
        clamped = clamped.filter { seen.contains($0.key) }
        bursts = bursts.filter { seen.contains($0.key) }
        holders = holders.filter { seen.contains($0.value) }
        pendingFill = pendingFill.filter { seen.contains($0.key) }
        floors = floors.filter { seen.contains($0.key) }
        placed = placed.filter { seen.contains($0.key) }
        zoom = zoom.filter { seen.contains($0.key) }
        filled = filled.filter { seen.contains($0.key) }
        seenAt = seenAt.filter { seen.contains($0.key) }
        hung.formIntersection(seen)
        released.formIntersection(seen)
        lifted.formIntersection(seen)
        return moves
    }

    // pin returns the pin in pins for bundle, or nil.
    private func pin(_ bundle: String, in pins: [Pin]) -> Pin? {
        pins.first { $0.bundle == bundle }
    }
}

// Visits is what Moorings keeps of its Dock and its visits across its own restart: the windows it
// sank, by bundle, and the left-out apps the owner brought back.
public struct Visits: Codable, Equatable, Sendable {
    // sunk maps each window Moorings sent to the Dock to its app's bundle.
    public var sunk: [WindowID: String]
    // visiting lists the left-out apps the owner brought back up.
    public var visiting: [String]

    // init builds visits from the sunk windows and the visiting apps.
    public init(sunk: [WindowID: String] = [:], visiting: [String] = []) {
        self.sunk = sunk
        self.visiting = visiting
    }
}
