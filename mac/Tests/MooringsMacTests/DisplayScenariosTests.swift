import AppKit
import ApplicationServices
import Foundation
import Testing

import MooringsCore
import MooringsEngine
import MooringsTesting

@testable import Moorings

// Inbox splits the probe's output into lines on the pipe's own queue, under a lock, so the lines
// arrive while the test waits in a nested run loop that may never drain the main queue.
final class Inbox: @unchecked Sendable {
    // lock guards buffer and lines.
    private let lock = NSLock()
    // buffer holds bytes not yet split into lines.
    private var buffer = Data()
    // lines lists the lines read and not yet taken.
    private var lines: [String] = []

    // take splits data into lines.
    func take(_ data: Data) {
        lock.lock()
        defer { lock.unlock() }
        buffer.append(data)
        while let n = buffer.firstIndex(of: 0x0A) {
            lines.append(String(decoding: buffer[..<n], as: UTF8.self))
            buffer.removeSubrange(...n)
        }
    }

    // next takes the first line, nil when none has come.
    func next() -> String? {
        lock.lock()
        defer { lock.unlock() }
        return lines.isEmpty ? nil : lines.removeFirst()
    }
}

// DisplayServer runs the probe in its --displays mode and sends it one rig at a time.
@MainActor
final class DisplayServer {
    // process is the probe serving the displays.
    private let process = Process()
    // input carries the commands.
    private let input = Pipe()
    // output carries the answers.
    private let output = Pipe()
    // inbox holds the answer lines read and not yet taken.
    private let inbox = Inbox()
    // log lists every answer, for the report.
    private(set) var log: [String] = []
    // pid is the probe's process id, so the host never takes this probe for the one that opens
    // windows.
    var pid: pid_t { process.processIdentifier }

    // init starts the probe at url in its --displays mode and waits for its ready line, nil when it
    // never says ready.
    init?(probe url: URL) {
        process.executableURL = url
        process.arguments = ["--displays"]
        process.standardInput = input
        process.standardOutput = output
        let inbox = inbox
        output.fileHandleForReading.readabilityHandler = { h in
            inbox.take(h.availableData)
        }
        do {
            try process.run()
        } catch {
            return nil
        }
        guard let ready = answer(within: 10), ready == "ready" else {
            process.terminate()
            return nil
        }
    }

    // answer waits up to seconds for the next answer line.
    private func answer(within seconds: Double) -> String? {
        let until = Date(timeIntervalSinceNow: seconds)
        while Date() < until {
            if let line = inbox.next() {
                log.append(line)
                return line
            }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
        }
        return nil
    }

    // attach sends the rig's displays and returns the probe's answer.
    func attach(_ rig: DisplayRig) -> String {
        let panels = rig.panels.map {
            Displays.Want(
                name: $0.panel.name, x: $0.full.x, y: $0.full.y, w: $0.full.w, h: $0.full.h, scale: $0.panel.scale)
        }
        guard let json = try? JSONEncoder().encode(Displays.Rig(panels: panels)) else { return "error encode" }
        input.fileHandleForWriting.write(Data(("attach " + String(decoding: json, as: UTF8.self) + "\n").utf8))
        return answer(within: 20) ?? "error no answer in 20 s"
    }

    // stop tells the probe to take every display away and waits for it to quit.
    func stop() {
        input.fileHandleForWriting.write(Data("quit\n".utf8))
        let until = Date(timeIntervalSinceNow: 5)
        while process.isRunning, Date() < until {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        if process.isRunning {
            process.terminate()
        }
    }
}

// Displays mirrors the probe's wire types, so the host encodes exactly what the probe decodes.
enum Displays {
    // Want is one display: its name and its frame in global top-left points, and its scale.
    struct Want: Codable {
        // name names the physical display.
        var name: String
        // x is the left edge.
        var x: Double
        // y is the top edge.
        var y: Double
        // w is the width.
        var w: Double
        // h is the height.
        var h: Double
        // scale is pixels per point.
        var scale: Double
    }

    // Rig is the displays one attach asks for.
    struct Rig: Codable {
        // panels lists the displays.
        var panels: [Want]
    }
}

extension MacHost {
    // server is the probe serving virtual displays, started by the first attach.
    static var server: DisplayServer?

    // attach asks the probe for the rig's displays, or for none of its own when rig is nil, then
    // waits up to 5 s for this process to list them. A rig with no display cannot be attached here,
    // since the system always keeps at least one.
    func attach(_ rig: DisplayRig?) -> Bool {
        if rig?.main == nil, rig != nil {
            return false
        }
        if Self.server == nil {
            guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.probe) else { return false }
            Self.server = DisplayServer(probe: app.appendingPathComponent("Contents/MacOS/MooringsProbe"))
        }
        guard let server = Self.server else { return false }
        let answer = server.attach(rig ?? DisplayRig("the host's own display", main: nil))
        print("display server: \(rig?.name ?? "own display"): \(answer)")
        guard answer.hasPrefix("attached") else {
            return false
        }
        let want = rig.map { $0.panels.map(\.full) } ?? []
        _ = wait(until: now + 5) { want.isEmpty || Set(screens().full.map { "\($0)" }) == Set(want.map { "\($0)" }) }
        return true
    }
}

// The Mac engine runs every display scenario on virtual displays the probe adds and takes away. It
// rearranges every display the system has and moves real windows, so it runs only when
// MOORINGS_DISPLAY_SCENARIOS is 1: on a hosted runner, or on the owner's Mac by script at night on
// his word. Without Accessibility access, or with Moorings running, it is skipped. The report goes
// to MOORINGS_REPORT_DIR/mac when that is set.
@Test(
    .enabled(
        if: ProcessInfo.processInfo.environment["MOORINGS_DISPLAY_SCENARIOS"] == "1",
        "MOORINGS_DISPLAY_SCENARIOS is not 1"),
    .enabled(if: AXIsProcessTrusted(), "this test host has no Accessibility access")
) @MainActor func testMacDisplayScenarios() throws {
    if let why = MacHost.unready() {
        Issue.record("\(why)")
        return
    }
    // Unbuffered, so the lines written before a runner stops the run still reach its log.
    setvbuf(stdout, nil, _IONBF, 0)
    _ = NSApplication.shared
    let store = Windows()
    let host = MacHost(store: store)
    let defaults = DefaultsStore(key: "moorings.displays.\(UUID().uuidString)") { _ in }
    defer {
        UserDefaults.standard.removeObject(forKey: defaults.key)
        UserDefaults.standard.removeObject(forKey: defaults.asideKey)
        MacHost.server?.stop()
        MacHost.server = nil
    }
    let banner = BannerPanel()
    let platform = Platform(
        windows: store, screens: MacScreens(), overlay: Footprint(),
        notifier: MacNotifier { banner.show($0, $1, palette: .harbor) }, clock: MacClock(), store: defaults,
        pointer: MacPointer(), keys: MacKeys(Hotkeys { _ in }), apps: MacApps(), log: MacLog(), timers: MacTimers(),
        events: MacEvents(store: store), grid: GridPanel(), badge: BadgePanel())
    let engine = Engine(platform: platform, features: .all)
    host.drag = engine.drag
    // Each failure prints as it is recorded, so a run the runner stops still says why.
    let results = Scenarios.run(engine, host: host, from: Scenarios.displays) { print("  FAIL now \($0)") }
    let report = ScenarioReport(host: "mac", results: results)
    for r in report.results {
        print("display scenario \(r.name): \(r.skipped.map { "skipped, \($0)" } ?? r.notes.joined(separator: "; "))")
        for f in r.failures {
            print("  FAIL \(f)")
        }
    }
    print("Mac display \(report.summary)")
    if let dir = ProcessInfo.processInfo.environment["MOORINGS_REPORT_DIR"] {
        let out = URL(fileURLWithPath: dir).appendingPathComponent("mac")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try report.write(to: out)
    }
    #expect(report.failures.isEmpty, "\(report.failures)")
}

// The display server starts the probe, reads its ready line through the pipe, and stops it again.
// Starting and quitting adds no display, so it runs wherever the probe is installed.
@Test(
    .enabled(
        if: NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.dcadolph.moorings.probe") != nil,
        "the probe is not installed")
) @MainActor func testDisplayServerSaysReady() throws {
    let app = try #require(NSWorkspace.shared.urlForApplication(withBundleIdentifier: MacHost.probe))
    let server = try #require(DisplayServer(probe: app.appendingPathComponent("Contents/MacOS/MooringsProbe")))
    server.stop()
    #expect(server.log == ["ready"])
}
