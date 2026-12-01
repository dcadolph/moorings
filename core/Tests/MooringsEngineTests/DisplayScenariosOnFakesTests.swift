import Foundation

import MooringsCore
import MooringsEngine
import MooringsTesting
import Testing

// runDisplays runs every display scenario on a fresh ScenarioRig whose fake system puts windows back
// on a returning display when returns is set and minimizes the windows of a display that leaves when
// minimizes is set, prints each result's numbers and failures, writes the report to
// MOORINGS_REPORT_DIR when it is set, and returns the report. only limits the run to those names, and
// unplugged false turns off the part that shows minimized windows again, for the negative control.
private func runDisplays(
    returns: Bool, pixels: Bool = false, minimizes: Bool = false, mainTakes: Bool = false, only: Set<String> = [],
    unplugged: Bool = true
) throws -> ScenarioReport {
    let rig = ScenarioRig()
    rig.host.returnsWindows = returns
    rig.host.pixels = pixels
    rig.host.minimizesWindows = minimizes
    rig.host.mainTakesWindows = mainTakes
    rig.engine.unplugged.on = unplugged
    let host =
        "fakes, system "
        + (minimizes
            ? "minimizes windows" : returns ? "returns windows" : "keeps windows where it moved them")
        + (mainTakes ? ", new main takes windows" : "") + (pixels ? ", frames in pixels" : "")
    let results = Scenarios.run(rig.engine, host: rig.host, only: only, from: Scenarios.displays)
    let report = ScenarioReport(host: host, results: results)
    for r in report.results {
        print("display scenario \(r.name) [\(host)]: \(r.notes.joined(separator: "; "))")
        for f in r.failures {
            print("  FAIL \(f)")
        }
    }
    if let dir = ProcessInfo.processInfo.environment["MOORINGS_REPORT_DIR"] {
        let out = URL(fileURLWithPath: dir).appendingPathComponent(
            (minimizes ? "fakes-minimizes" : returns ? "fakes-returns" : "fakes-keeps")
                + (mainTakes ? "-maintakes" : "") + (pixels ? "-pixels" : ""))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try report.write(to: out)
    }
    return report
}

// Test 0: Every display scenario passes on the fakes when the system puts windows back on a
// returning display.
@Test func testDisplayScenariosSystemReturns() throws {
    let report = try runDisplays(returns: true)
    #expect(report.summary == "scenarios: \(Scenarios.displays.count) run, 0 failed")
    #expect(report.failures.isEmpty, "\(report.failures)")
}

// Test 1: Every display scenario passes on the fakes when the system leaves windows where it moved
// them, so Moorings alone brings them back.
@Test func testDisplayScenariosSystemKeeps() throws {
    let report = try runDisplays(returns: false)
    #expect(report.summary == "scenarios: \(Scenarios.displays.count) run, 0 failed")
    #expect(report.failures.isEmpty, "\(report.failures)")
}

// Test 1a: Every display scenario passes on the fakes with frames in pixels at each display's scale,
// as Windows reports them, with the system leaving windows where it moved them.
@Test func testDisplayScenariosInPixels() throws {
    let report = try runDisplays(returns: false, pixels: true)
    #expect(report.summary == "scenarios: \(Scenarios.displays.count) run, 0 failed")
    #expect(report.failures.isEmpty, "\(report.failures)")
}

// Test 1b: Every display scenario passes on the fakes when the system minimizes the windows of a
// display that leaves and leaves them minimized when it returns, as Windows does by default, in
// pixels as Windows reports them.
@Test func testDisplayScenariosSystemMinimizes() throws {
    let report = try runDisplays(returns: false, pixels: true, minimizes: true)
    #expect(report.summary == "scenarios: \(Scenarios.displays.count) run, 0 failed")
    #expect(report.failures.isEmpty, "\(report.failures)")
}

// Test 1d: Every display scenario passes on the fakes when the system moves the windows of the old
// main display to the new one though the old one stays attached, as the Mac runner did when the
// Arzopa became main beside the Samsung.
@Test func testDisplayScenariosNewMainTakesWindows() throws {
    for returns in [true, false] {
        let report = try runDisplays(returns: returns, mainTakes: true)
        #expect(report.summary == "scenarios: \(Scenarios.displays.count) run, 0 failed")
        #expect(report.failures.isEmpty, "\(report.failures)")
    }
}

// Test 1c: Negative control: with nothing showing the minimized windows again, the unplug and the
// tied recall fail when the system minimizes, as they did on the Windows runner.
@Test func testDisplayScenariosMinimizedFailWithoutUnplugged() throws {
    let names: Set = ["displayUltrawideUnplug", "displayTiedRecall"]
    let report = try runDisplays(returns: false, pixels: true, minimizes: true, only: names, unplugged: false)
    #expect(report.results.count == 2)
    #expect(report.results.allSatisfy { !$0.failures.isEmpty }, "\(report.results.map(\.failures))")
}

// Test 2: A host that cannot change its displays skips every display scenario that needs it, with
// the reason, and fails none.
@Test func testDisplayScenariosSkipWithoutAttach() {
    final class Fixed: ScenarioHost {
        let base: FakeHost
        init(_ base: FakeHost) { self.base = base }
        var minimum: (w: Double, h: Double)? { base.minimum }
        var now: Double { base.now }
        func screens() -> Screens { base.screens() }
        func open() -> WindowID? { base.open() }
        func openRefusing() -> WindowID? { base.openRefusing() }
        func wait(until deadline: Double, _ done: () -> Bool) -> Bool { base.wait(until: deadline, done) }
        func finish() { base.finish() }
        func press(_ key: GrabKey) -> Bool { base.press(key) }
        var knownApp: String? { base.knownApp }
        func nudge(_ id: WindowID) -> Bool { base.nudge(id) }
        func touchChoices() -> Bool { base.touchChoices() }
        func spoilChoices(_ payload: Data) -> Bool { base.spoilChoices(payload) }
        func choicesAside() -> Data? { base.choicesAside() }
        func place(_ id: WindowID, at frame: Frame) -> Bool { base.place(id, at: frame) }
        func drag(_ id: WindowID, from: Point, to: Point, held: Modifiers) -> Bool { false }
    }
    let rig = ScenarioRig()
    let results = Scenarios.run(rig.engine, host: Fixed(rig.host), from: Scenarios.displays)
    #expect(results.allSatisfy { $0.passed }, "\(results.flatMap(\.failures))")
    #expect(results.allSatisfy { $0.skipped == "the host cannot change its displays" }, "\(results.map(\.skipped))")
}

// Test 3: Negative control: the layout check expects the strip two points wider and fails the plug
// scenario with its rule.
@Test func testDisplayScenariosSkewFails() {
    let rig = ScenarioRig()
    let results = Scenarios.run(
        rig.engine, host: rig.host, only: ["displayPlugKeepsLayout"], skew: 2, from: Scenarios.displays)
    #expect(results.first?.failures.isEmpty == false)
}

// Test 4: The rigs place their displays against main and pick the host each names: the Samsung
// wherever it sits, and the Arzopa, the widest, when no ultrawide is attached.
@Test func testDisplayRigs() {
    let left = DisplayRig.withArzopa(.left).screens()
    #expect(left.full == [Frame(x: 0, y: 0, w: 5120, h: 1440), Frame(x: -1920, y: 0, w: 1920, h: 1080)])
    #expect(left.host == 0 && left.isUltrawide)
    let above = DisplayRig.withArzopa(.above).screens()
    #expect(above.full[1] == Frame(x: 1600, y: -1080, w: 1920, h: 1080))
    let mainOnly = DisplayRig(
        "Arzopa main", main: .arzopa, [.init(.ultrawide, .right)], barsEverywhere: false
    ).screens()
    #expect(mainOnly.usable == [Frame(x: 0, y: 25, w: 1920, h: 1055), Frame(x: 1920, y: 0, w: 5120, h: 1440)])
    #expect(mainOnly.host == 1)
    let laptop = DisplayRig("laptop", main: .laptop, [.init(.arzopa, .right)])
    #expect(laptop.expectHost == Panel.arzopa.name && laptop.screens().host == 1 && !laptop.screens().isUltrawide)
    #expect(DisplayRig.none.screens().full.isEmpty && DisplayRig.none.expectHost == nil)
}
