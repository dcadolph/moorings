import Foundation
import WinSDK

import MooringsCore
import MooringsEngine
import MooringsTesting

// ProbeError is a bad probe command line.
enum ProbeError: Error, CustomStringConvertible {
    case missingValue(String)
    case badValue(String, String)
    case unknownFlag(String)

    // description says what was wrong with the command line.
    var description: String {
        switch self {
        case .missingValue(let flag): "\(flag) needs a value"
        case .badValue(let flag, let value): "\(flag) does not take \(value)"
        case .unknownFlag(let flag): "unknown flag \(flag)"
        }
    }
}

// ProbeOptions holds the probe command line.
struct ProbeOptions {
    // probe is the probe to run, or nil to run the app.
    var probe: String?
    // minAspect is the ratio a monitor needs to count as ultrawide. Only probes set it.
    var minAspect = Layout.minAspect
    // noDelta places without the border correction, the place probe's negative control.
    var noDelta = false
    // seconds is how long the moor probe runs its loop.
    var seconds = 10.0
    // minutes is how long the soak probe holds its pins.
    var minutes = 60
    // paused writes a paused choices file, the moor probe's negative control, and pauses the soak
    // probe through the engine once its pins have landed.
    var paused = false
    // leak makes the soak probe leak handles every minute, the negative control for its bounds.
    var leak = false
    // noFilter keeps every hooked event, the events probe's negative control.
    var noFilter = false
    // noApps builds the menu with no running apps, the menu probe's negative control.
    var noApps = false
    // pid names the process whose window the nudge probe moves.
    var pid: DWORD?
    // frame is where the nudge probe moves the window, or where the place probe places it.
    var frame: Frame?
    // screen replaces the monitor walk with one monitor of this size, so the runner acts as an
    // ultrawide.
    var screen: Size?
    // scale is the pixels per point of the --screen monitor.
    var scale = 1.0
    // right is the end of the image path of the app the moor probe holds in the right top slot, none
    // when empty.
    var right = ""
    // mode is the display mode the modes probe switches to.
    var mode: Size?
    // reset makes the modes probe restore the display mode kept in the registry.
    var reset = false
    // noHook runs the drag probe without the mouse hook, its negative control.
    var noHook = false
    // noKeys makes the edges probe drag the shared edge with no key held, its negative control.
    var noKeys = false
    // noSwallow lets the presses the buttons probe binds reach the window with no action, its negative
    // control.
    var noSwallow = false
    // other names the process of the window the buttons probe keeps in front for its click behind.
    var other: DWORD?
    // alt holds Alt through the drag probe's drop.
    var alt = false
    // activate leaves the footprint probe's window without its pass-through bits, its negative
    // control.
    var activate = false
    // noBadge writes the stack badge off, the badge probe's negative control.
    var noBadge = false
    // noTiling leaves tiling off, the tiling probe's negative control.
    var noTiling = false
    // cycleHold keeps the channel cycle's claim through a focus change until the next pass, the cycle
    // probe's negative control.
    var cycleHold = false
    // edit gives the stand probe's window an Edit control that holds its focus.
    var edit = false
    // anyRefusing lets the scenarios take a stand-in that does not outrank the probe as the window
    // that refuses every move, their refusing scenario's negative control.
    var anyRefusing = false
    // tie makes the workspace probe tie its workspace to the fake monitor and swap the monitor for
    // another size and back.
    var tie = false
    // launch makes the workspace probe close the app's window and reopen it through a recall.
    var launch = false
    // noRule runs the app rule probe without the rule, its negative control.
    var noRule = false
    // noAltGr runs every Ctrl+Alt chord as a shortcut even when AltGr types with it, the altgr probe's
    // negative control.
    var noAltGr = false
    // app is the end of the image path of the app whose window the probes act on: Notepad, or the
    // stand probe's window under the fake ultrawide, which Windows would not size past the desktop.
    var app = "\\notepad.exe"
    // scenarios names the scenarios the scenarios probe runs, every one when empty.
    var scenarios: [String] = []
    // report is the folder the scenarios probe writes its report and pictures into.
    var report = "scenarios"
    // skew widens the strip the scenarios expect by this many pixels, their negative control.
    var skew = 0.0
    // url is the release record the update probe asks for in place of GitHub's.
    var url: URL?
    // current is the version the update probe checks as, in place of the build's.
    var current: String?
    // standIn is the lowercased path of a browser the scenarios open in place of the stand probe's
    // window, nil for the stand probe.
    var standIn: String?
    // displays makes the scenarios probe run the display scenarios in place of the others.
    var displays = false
    // displayScript is the path of displays.ps1, which attaches the rigs the display scenarios ask
    // for, nil when the host changes no display.
    var displayScript: String?

    // init parses args, the command line without the program name.
    init(_ args: [String]) throws {
        var rest = args[...]
        while let flag = rest.popFirst() {
            switch flag {
            case "--probe":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                probe = value
            case "--scenarios":
                probe = "scenarios"
                while let name = rest.first, !name.hasPrefix("--") {
                    scenarios.append(name)
                    rest = rest.dropFirst()
                }
            case "--report":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                report = value
            case "--skew":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                guard let n = Double(value), n >= 0 else { throw ProbeError.badValue(flag, value) }
                skew = n
            case "--min-aspect":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                guard let n = Double(value), n > 0 else { throw ProbeError.badValue(flag, value) }
                minAspect = n
            case "--url":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                guard let u = URL(string: value), u.scheme != nil else { throw ProbeError.badValue(flag, value) }
                url = u
            case "--current":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                guard ReleaseVersion(value) != nil else { throw ProbeError.badValue(flag, value) }
                current = value
            case "--stand-in":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                guard FileManager.default.fileExists(atPath: value) else { throw ProbeError.badValue(flag, value) }
                standIn = value.lowercased()
            case "--no-delta":
                noDelta = true
            case "--paused":
                paused = true
            case "--leak":
                leak = true
            case "--no-filter":
                noFilter = true
            case "--no-apps":
                noApps = true
            case "--reset":
                reset = true
            case "--app":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                app = value.lowercased()
            case "--no-streams":
                break
            case "--no-hook":
                noHook = true
            case "--no-keys":
                noKeys = true
            case "--no-swallow":
                noSwallow = true
            case "--no-altgr":
                noAltGr = true
            case "--other":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                guard let n = DWORD(value) else { throw ProbeError.badValue(flag, value) }
                other = n
            case "--alt":
                alt = true
            case "--activate":
                activate = true
            case "--no-badge":
                noBadge = true
            case "--no-tiling":
                noTiling = true
            case "--cycle-hold":
                cycleHold = true
            case "--edit":
                edit = true
            case "--any-refusing":
                anyRefusing = true
            case "--displays":
                displays = true
            case "--display-script":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                guard FileManager.default.fileExists(atPath: value) else { throw ProbeError.badValue(flag, value) }
                displayScript = value
            case "--tie":
                tie = true
            case "--launch":
                launch = true
            case "--no-rule":
                noRule = true
            case "--screen", "--mode":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                guard let size = Size(value) else { throw ProbeError.badValue(flag, value) }
                if flag == "--screen" {
                    screen = size
                } else {
                    mode = size
                }
            case "--scale":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                guard let n = Double(value), n > 0 else { throw ProbeError.badValue(flag, value) }
                scale = n
            case "--right":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                right = value
            case "--seconds":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                guard let n = Double(value), n > 0 else { throw ProbeError.badValue(flag, value) }
                seconds = n
            case "--minutes":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                guard let n = Int(value), (1...340).contains(n) else { throw ProbeError.badValue(flag, value) }
                minutes = n
            case "--pid":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                guard let n = DWORD(value) else { throw ProbeError.badValue(flag, value) }
                pid = n
            case "--frame":
                guard let value = rest.popFirst() else { throw ProbeError.missingValue(flag) }
                let n = value.split(separator: ",").compactMap { Double($0) }
                guard n.count == 4, n[2] > 0, n[3] > 0 else { throw ProbeError.badValue(flag, value) }
                frame = Frame(x: n[0], y: n[1], w: n[2], h: n[3])
            default:
                throw ProbeError.unknownFlag(flag)
            }
        }
    }
}

// Size is a width and height in whole pixels, written WxH on the command line.
struct Size: Equatable {
    // w is the width.
    var w: Int
    // h is the height.
    var h: Int

    // init parses WxH, nil unless both are positive whole numbers.
    init?(_ text: String) {
        let parts = text.split(separator: "x")
        guard parts.count == 2, let w = Int(parts[0]), let h = Int(parts[1]), w > 0, h > 0 else {
            return nil
        }
        self.w = w
        self.h = h
    }

    // init builds a size from a width and height.
    init(w: Int, h: Int) {
        self.w = w
        self.h = h
    }
}
