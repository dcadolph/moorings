import Foundation
import WinSDK

import MooringsCore
import MooringsEngine
import MooringsTesting

// fitNames are the names the fit probe shows for its apps.
let fitNames = ["iterm": "iTerm", "bw": "Bitwarden", "wyze": "Wyze"]

// fitOffer returns the offer for Wyze, 600 tall, anchored to the left top beside iTerm and
// Bitwarden on a 1920 x 1040 display, which misses on height, so Move, Replace and Cover all work.
func fitOffer() -> FitOffer? {
    var choices = Choices(slots: [.leftTop: ["iterm", "bw"]], widths: Widths(left: 27, right: 35))
    choices.appSizes = ["bw": Floor(w: 0, h: 300), "wyze": Floor(w: 0, h: 600)]
    let screen = Frame(x: 0, y: 0, w: 1920, h: 1040)
    return Anchors(choices: choices).offer("wyze", into: .leftTop, screen: screen, windows: [])
}

// probeFit prints the choices the core offers for a misfit, then shows the real fit dialog once per
// choice, picks that choice's radio button and presses Anchor, and prints the choice the dialog gave
// back. It shows it twice more: Anchor alone, which gives the preferred choice, and Cancel, which
// gives none.
func probeFit(_ opts: ProbeOptions) -> Int32 {
    guard let offer = fitOffer() else {
        print("fit: no offer")
        return 1
    }
    let name = { (b: String) in fitNames[b] ?? b }
    print("question: \(offer.question(name))")
    print("headline: \(offer.headline(name))")
    for (i, choice) in offer.choices.enumerated() {
        print("offer \(i): \(offer.title(choice, name))")
    }
    print("offer preferred: \(offer.title(offer.choices[offer.preferred], name))")
    let picked = { (label: String, radio: Int32?, button: Int32) in
        let choice = FitDialog.ask(offer, name: name, owner: nil) { dialog in
            var text = [WCHAR](repeating: 0, count: 64)
            let n = GetWindowTextW(dialog, &text, Int32(text.count))
            print("dialog window: \(String(decoding: text[..<Int(max(0, n))], as: UTF16.self))")
            if let radio {
                _ = PostMessageW(dialog, FitDialog.clickRadio, WPARAM(radio), 0)
            }
            _ = PostMessageW(dialog, FitDialog.clickButton, WPARAM(button), 0)
        }
        print("dialog \(label): \(choice.map { offer.title($0, name) } ?? "none")")
    }
    for i in offer.choices.indices {
        picked("\(i)", FitDialog.firstRadio + Int32(i), FitDialog.anchor)
    }
    picked("enter", nil, FitDialog.anchor)
    picked("cancel", nil, Int32(IDCANCEL))
    return 0
}

// probeStayMenu binds show-menu to menuChord on a fresh choices file, shows the tray and brings the
// app's front window forward with the pointer at menuPointer. A second thread presses the chord,
// clicks Slots, Left top and the app in the menu that opens, then prints the entries of the menu
// open after the click, the folder the tray opens again, cancels it, and prints whether a menu is
// still up. The saved left top slot is printed last.
func probeStayMenu(_ opts: ProbeOptions) -> Int32 {
    let screens = Screens.current(minAspect: opts.minAspect)
    guard let pad = WinWindows.scan(screens: screens).windows.first(where: { $0.bundle.hasSuffix(opts.app) }),
        let hwnd = WinWindows.hwnd(pad.id)
    else {
        print("staymenu: no window of \(opts.app)")
        return 1
    }
    let store = Store()
    var choices = Choices()
    choices.shortcuts[Keymaps.menuName] = menuChord
    do {
        try store.save(choices)
    } catch {
        print("staymenu: \(error)")
        return 1
    }
    let app = App(store: store, minAspect: opts.minAspect)
    let tray = Tray(app: app)
    defer { tray.hide() }
    guard tray.show(), let trayWindow = tray.window else {
        print("staymenu: no tray")
        return 1
    }
    app.hotkeys.bind(Bindings(app.engine.anchors.choices).map, runnable: app.engine.actions.supports)
    defer { app.hotkeys.unbind() }
    _ = bringForward(hwnd)
    _ = SetCursorPos(menuPointer.x, menuPointer.y)
    let loop = GetCurrentThreadId()
    let trayBits = UInt(bitPattern: trayWindow)
    let padName = Tray.appName(pad.bundle)
    Thread {
        Sleep(1000)
        _ = press([0x11, 0x12, 0x10, 0x78])
        var menu = openMenu()
        for title in ["Slots", "Left top"] {
            guard let at = menu, let i = items(at).firstIndex(where: { $0.title.hasPrefix(title) }) else { break }
            click(at, i)
            menu = GetSubMenu(at, Int32(i))
        }
        if let at = menu, let i = items(at).firstIndex(where: { $0.title == padName }) {
            print("clicked: \(padName)")
            click(at, i)
        } else {
            print("clicked: none")
        }
        Sleep(2000)
        if let again = openMenu() {
            for item in items(again) {
                print("reopened: [\(item.checked ? "x" : " ")] \(item.title)")
            }
        } else {
            print("reopened: none")
        }
        if let owner = HWND(bitPattern: trayBits) {
            _ = PostMessageW(owner, UINT(WM_CANCELMODE), 0, 0)
        }
        Sleep(1000)
        print("menu after: \(openMenu() == nil ? "closed" : "open")")
        _ = PostThreadMessageW(loop, UINT(WM_QUIT), 0, 0)
    }.start()
    app.run(until: App.now + opts.seconds)
    print("saved left top: \((store.load().choices.slots[.leftTop] ?? []).map(Tray.appName).joined(separator: ", "))")
    return 0
}

// openMenu waits up to three seconds for a popup menu window on screen and returns its menu, the
// deepest one when a folder is open, since Windows keeps hidden menu windows of the same class.
private func openMenu() -> HMENU? {
    for _ in 0..<30 {
        var found: HMENU?
        var popup = FindWindowExW(nil, nil, wide("#32768"), nil)
        while let window = popup {
            if IsWindowVisible(window), found == nil,
                let menu = HMENU(bitPattern: Int(SendMessageW(window, UINT(MN_GETHMENU), 0, 0)))
            {
                found = menu
            }
            popup = FindWindowExW(nil, window, wide("#32768"), nil)
        }
        if let found {
            return found
        }
        Sleep(100)
    }
    return nil
}

// items returns the title and check mark of each entry of menu, an empty title for a separator.
private func items(_ menu: HMENU) -> [(title: String, checked: Bool)] {
    (0..<max(0, GetMenuItemCount(menu))).map { i in
        var text = [WCHAR](repeating: 0, count: 256)
        let n = GetMenuStringW(menu, UINT(i), &text, Int32(text.count), UINT(MF_BYPOSITION))
        let state = GetMenuState(menu, UINT(i), UINT(MF_BYPOSITION))
        let title = String(decoding: text[..<Int(max(0, n))], as: UTF16.self)
        return (title: title, checked: state & UINT(MF_CHECKED) != 0)
    }
}

// click presses the left button on entry i of menu, which must be on screen, and waits half a second
// for what it opens.
private func click(_ menu: HMENU, _ i: Int) {
    var r = RECT()
    guard GetMenuItemRect(nil, menu, UINT(i), &r) else { return }
    let x = (r.left + r.right) / 2, y = (r.top + r.bottom) / 2
    sendMouse(x, y, 0)
    Sleep(150)
    sendMouse(x, y, 0x0002)
    Sleep(50)
    sendMouse(x, y, 0x0004)
    Sleep(500)
}
