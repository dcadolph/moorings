import Foundation
import WinSDK

import MooringsCore
import MooringsEngine
import MooringsTesting

// edgeLeft and edgeRight are where the edges probe puts its two windows, sharing the edge at x 450.
let edgeLeft = Frame(x: 100, y: 150, w: 350, h: 300)
let edgeRight = Frame(x: 450, y: 150, w: 350, h: 300)

// probeEdges sets the edge resize keys to Ctrl and Alt on a fresh choices file, puts the first two
// windows of the app from other processes side by side at edgeLeft and edgeRight, and runs the pass
// loop while another thread holds Ctrl and Alt, presses on the shared edge, drags it 80 px right and
// lets go. Under --no-keys it holds no key. It prints both frames before and after.
func probeEdges(_ opts: ProbeOptions) -> Int32 {
    let me = GetCurrentProcessId()
    let found = WinWindows.scan(screens: .current(minAspect: opts.minAspect)).windows.filter {
        $0.bundle.hasSuffix(opts.app) && WinWindows.hwnd($0.id).map(WinWindows.processID) != me
    }
    guard found.count >= 2 else {
        print("edges: want two windows of \(opts.app), found \(found.count)")
        return 1
    }
    let store = Store()
    var choices = Choices()
    choices.overlay.edgeResize = [.ctrl, .alt]
    do {
        try store.save(choices)
    } catch {
        print("edges: \(error)")
        return 1
    }
    let app = App(store: store, minAspect: opts.minAspect)
    let a = found[0].id, b = found[1].id
    app.windows.move(a, to: edgeLeft)
    app.windows.move(b, to: edgeRight)
    Sleep(300)
    print("before a: \(app.windows.frame(a).map(pixels) ?? "gone")")
    print("before b: \(app.windows.frame(b).map(pixels) ?? "gone")")
    let y = Int32(edgeLeft.y + edgeLeft.h / 2)
    let edge = Int32(edgeRight.x)
    let keys: [WORD] = opts.noKeys ? [] : [0x11, 0x12]
    Thread {
        Sleep(1000)
        dragInput(from: (edge, y), to: (edge + 80, y), keys: keys)
    }.start()
    app.run(until: App.now + opts.seconds)
    print("after a: \(app.windows.frame(a).map(pixels) ?? "gone")")
    print("after b: \(app.windows.frame(b).map(pixels) ?? "gone")")
    print("hook slowest: \(WinMouseHook.slowest) ms")
    return 0
}
