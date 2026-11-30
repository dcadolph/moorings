import AppKit

// Probe is the app the selftest, the Mac contracts and the bench move instead of a stock app. Its
// windows are plain titled windows with no document behind them, so it never asks to save, never
// reopens a window from before, and always quits when asked. It opens one window at launch, another
// on Command-N, on a Dock reopen with no window showing, or on the new-window distributed
// notification, and an open panel on Command-O. The hang distributed notification sleeps its main
// thread, so the selftest can check that a hung app does not stall Moorings. The latency
// notification times links that move its key window, for the bench, the walk notification drives a
// scripted desk for the use measure, and the drags notification posts the use measure's real drags.
@MainActor
final class Probe: NSObject, NSApplicationDelegate, NSWindowDelegate {
    // newWindow is the distributed notification that asks the probe for another window.
    static let newWindow = Notification.Name("com.dcadolph.moorings.probe.new-window")
    // hang is the distributed notification that sleeps the main thread for its seconds entry. With a
    // pid entry only the probe with that process identifier hangs.
    static let hang = Notification.Name("com.dcadolph.moorings.probe.hang")
    // hangSeconds is how long a hang lasts when the request names no seconds.
    static let hangSeconds = 6.0
    // size is the frame size each new window opens at.
    static let size = NSSize(width: 500, height: 350)
    // minimum is the smallest frame size a window may take.
    static let minimum = NSSize(width: 240, height: 160)

    // windows holds the open windows so they stay alive until closed.
    private var windows: [NSWindow] = []
    // count numbers the windows made, for their titles and their cascade.
    private var count = 0
    // latency is the latency run in progress, kept alive until it replies.
    private var latency: LatencyRun?
    // walk is the walk in progress, kept alive until it replies.
    private var walk: WalkRun?
    // drags is the drag run in progress, kept alive until it replies.
    private var drags: DragRun?

    // applicationWillFinishLaunching turns off window restore before AppKit reads it.
    func applicationWillFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.set(false, forKey: "NSQuitAlwaysKeepsWindows")
    }

    // applicationDidFinishLaunching builds the menu, listens for new-window requests and opens the
    // launch window.
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Self.menu()
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(requested), name: Self.newWindow, object: nil,
            suspensionBehavior: .deliverImmediately)
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(hung), name: Self.hang, object: nil, suspensionBehavior: .deliverImmediately)
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(timed), name: Latency.request, object: nil,
            suspensionBehavior: .deliverImmediately)
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(walked), name: Walk.request, object: nil,
            suspensionBehavior: .deliverImmediately)
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(dragged), name: Drags.request, object: nil,
            suspensionBehavior: .deliverImmediately)
        newWindow(nil)
        NSApp.activate()
    }

    // applicationShouldHandleReopen opens a window when the probe is reopened with none showing.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows {
            newWindow(nil)
        }
        return true
    }

    // applicationShouldTerminateAfterLastWindowClosed keeps the probe running with no window, as a
    // document app does.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // applicationSupportsSecureRestorableState is true so AppKit does not warn about restore, which
    // the probe never does.
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    // requested opens a window for a distributed new-window request.
    @objc private func requested(_ note: Notification) {
        newWindow(nil)
    }

    // hung sleeps the main thread, so the probe answers no event and no accessibility request until
    // the hang ends.
    @objc private func hung(_ note: Notification) {
        if let pid = note.userInfo?["pid"] as? String, pid != String(ProcessInfo.processInfo.processIdentifier) {
            return
        }
        let asked = (note.userInfo?["seconds"] as? String).flatMap(Double.init) ?? Self.hangSeconds
        Thread.sleep(forTimeInterval: min(max(asked, 0), 30))
    }

    // timed runs a latency request on the key window, or the newest one, and posts the result line.
    // A request while a run is in progress, or one with no window or a bad field, gets an error line.
    @objc private func timed(_ note: Notification) {
        let info = note.userInfo
        guard latency == nil, let n = (info?["n"] as? String).flatMap(Int.init), n > 0,
            let left = (info?["left"] as? String).flatMap(URL.init(string:)),
            let right = (info?["right"] as? String).flatMap(URL.init(string:)),
            let w = NSApp.keyWindow ?? windows.last
        else {
            Self.reply("error bad request, a run in progress, or no window", to: Latency.done)
            return
        }
        let run = LatencyRun(window: w)
        latency = run
        Task {
            let line = await run.run(n, left: left, right: right)
            latency = nil
            Self.reply(line, to: Latency.done)
        }
    }

    // walked runs a walk on the key window, or the newest one, switching to the app the request
    // names, and posts the count line. A bad request or one while a walk runs gets an error line.
    @objc private func walked(_ note: Notification) {
        let info = note.userInfo
        guard walk == nil, let seconds = (info?["seconds"] as? String).flatMap(Int.init), seconds > 0,
            let other = (info?["other"] as? String).flatMap({
                NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)
            }),
            let w = NSApp.keyWindow ?? windows.last
        else {
            Self.reply("error bad request, a walk in progress, or no window", to: Walk.done)
            return
        }
        let run = WalkRun(window: w, other: other) { [unowned self] in open() }
        walk = run
        Task {
            let line = await run.run(seconds: seconds)
            walk = nil
            Self.reply(line, to: Walk.done)
        }
    }

    // dragged runs a drag run in its own window and posts the count line. A bad request or one while
    // a run is in progress gets an error line.
    @objc private func dragged(_ note: Notification) {
        guard drags == nil, let seconds = (note.userInfo?["seconds"] as? String).flatMap(Int.init),
            seconds >= Drags.every
        else {
            Self.reply("error bad request or a drag run in progress", to: Drags.done)
            return
        }
        let run = DragRun()
        drags = run
        Task {
            let line = await run.run(seconds: seconds)
            drags = nil
            Self.reply(line, to: Drags.done)
        }
    }

    // reply posts a result line under name for the waiting command.
    private static func reply(_ line: String, to name: Notification.Name) {
        DistributedNotificationCenter.default().postNotificationName(
            name, object: nil, userInfo: ["line": line], deliverImmediately: true)
    }

    // newWindow opens another window below and right of the last one and brings it forward.
    @objc func newWindow(_ sender: Any?) {
        open()
    }

    // open opens another window below and right of the last one, brings it forward and returns it.
    @discardableResult
    private func open() -> NSWindow {
        count += 1
        let w = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.isRestorable = false
        w.minSize = Self.minimum
        w.title = "Probe \(count)"
        w.delegate = self
        w.center()
        let step = CGFloat((count - 1) % 8) * 24
        w.setFrameOrigin(NSPoint(x: w.frame.minX + step, y: w.frame.minY - step))
        windows.append(w)
        w.makeKeyAndOrderFront(nil)
        return w
    }

    // openPanel shows an open panel as its own window, the way a document app's Open does.
    @objc func openPanel(_ sender: Any?) {
        NSOpenPanel().begin { _ in }
    }

    // windowWillClose drops the closing window.
    func windowWillClose(_ notification: Notification) {
        guard let w = notification.object as? NSWindow else { return }
        windows.removeAll { $0 === w }
    }

    // menu builds the app and File menus with the shortcuts the selftest presses.
    static func menu() -> NSMenu {
        let bar = NSMenu()
        let app = NSMenu()
        app.addItem(withTitle: "Quit Probe", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = app
        let file = NSMenu(title: "File")
        file.addItem(withTitle: "New Window", action: #selector(newWindow(_:)), keyEquivalent: "n")
        file.addItem(withTitle: "Open", action: #selector(openPanel(_:)), keyEquivalent: "o")
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        bar.addItem(withTitle: "File", action: nil, keyEquivalent: "").submenu = file
        return bar
    }
}

// cpuSeconds returns the user plus system CPU seconds of the process with pid, nil when it cannot be
// read. rusage_info_v4 counts in Mach absolute time units, which are not nanoseconds on Apple silicon.
func cpuSeconds(_ pid: pid_t) -> Double? {
    var info = rusage_info_v4()
    let err = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
    }
    guard err == 0 else { return nil }
    var base = mach_timebase_info_data_t()
    mach_timebase_info(&base)
    return Double(info.ri_user_time + info.ri_system_time) * Double(base.numer) / Double(base.denom) / 1e9
}

// The --cpu mode prints a process's CPU seconds for the bench and exits without opening a window.
let args = CommandLine.arguments
if args.count == 3, args[1] == "--cpu" {
    guard let pid = pid_t(args[2]), let secs = cpuSeconds(pid) else {
        FileHandle.standardError.write(Data("probe: cannot read the CPU time of pid \(args[2])\n".utf8))
        exit(1)
    }
    print(String(format: "%.6f", secs))
    exit(0)
}

// The --latency mode asks the running probe to time n left and right links and prints its line.
if args.count == 5, args[1] == "--latency" {
    guard let n = Int(args[2]), n > 0 else {
        FileHandle.standardError.write(Data("probe: --latency needs a positive count\n".utf8))
        exit(2)
    }
    exit(MainActor.assumeIsolated { Latency.ask(n: n, left: args[3], right: args[4]) })
}

// The --walk mode asks the running probe for a walk of seconds, switching to the app with bundle id
// other, and prints its count line.
if args.count == 4, args[1] == "--walk" {
    guard let seconds = Int(args[2]), seconds > 0 else {
        FileHandle.standardError.write(Data("probe: --walk needs a positive count of seconds\n".utf8))
        exit(2)
    }
    exit(MainActor.assumeIsolated { Walk.ask(seconds: seconds, other: args[3]) })
}

// The --drags mode asks the running probe for a drag run of seconds and prints its count line.
if args.count == 3, args[1] == "--drags" {
    guard let seconds = Int(args[2]), seconds > 0 else {
        FileHandle.standardError.write(Data("probe: --drags needs a positive count of seconds\n".utf8))
        exit(2)
    }
    exit(MainActor.assumeIsolated { Drags.ask(seconds: seconds) })
}

// The --displays mode adds, arranges and takes away virtual displays on the commands it reads, for
// the display scenarios.
if args.count == 2, args[1] == "--displays" {
    exit(MainActor.assumeIsolated { Displays.serve() })
}

MainActor.assumeIsolated {
    let probe = Probe()
    NSApplication.shared.delegate = probe
    NSApplication.shared.setActivationPolicy(.regular)
    NSApplication.shared.run()
}
