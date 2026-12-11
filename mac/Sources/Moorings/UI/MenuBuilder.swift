import AppKit

import MooringsCore
import MooringsEngine

// ActionItem is a menu item that runs a closure when chosen. It answers the menu's validation with
// the enabled flag it was built with, since a menu that enables its items itself would otherwise turn
// on every item whose target answers the action.
@MainActor
final class ActionItem: NSMenuItem, NSMenuItemValidation {
    // run is what choosing the item does.
    private let run: @MainActor () -> Void
    // allowed is whether the item can be chosen.
    let allowed: Bool
    // rebuild builds the menu's items afresh, for an item that keeps the menu open.
    static var rebuild: (@MainActor () -> [NSMenuItem])?
    // open is the menu a staying item was last clicked in, closed when an action needs a dialog.
    private static weak var open: NSMenu?

    // init builds an item with a title, a hover hint and an action. An item that stays keeps the
    // menu open when clicked and shows the change in place.
    init(
        _ title: String, tip: String, checked: Bool = false, enabled: Bool = true, stays: Bool = false,
        run: @escaping @MainActor () -> Void
    ) {
        self.run = run
        allowed = enabled
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        toolTip = tip
        state = checked ? .on : .off
        isEnabled = enabled
        if stays {
            view = StayView(self)
        }
    }

    // stay runs the item and rebuilds the open menu in place once the click is done.
    func stay() {
        guard let menu else { return }
        let top = MenuPatch.root(menu)
        Self.open = top
        run()
        // The menu is only touched on the main thread, where the run loop runs this block.
        nonisolated(unsafe) let menuTop = top
        RunLoop.main.perform(inModes: [.common, .eventTracking]) {
            MainActor.assumeIsolated {
                guard Self.open === menuTop, let fresh = Self.rebuild?() else { return }
                MenuPatch.patch(menuTop, fresh)
            }
        }
    }

    // closeOpen closes the menu a staying item was clicked in, so a dialog can show.
    static func closeOpen() {
        open?.cancelTracking()
        open = nil
    }

    // init is unused: items are built in code.
    required init(coder: NSCoder) {
        fatalError("ActionItem is built in code")
    }

    // validateMenuItem keeps the item enabled only when it was built enabled.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        allowed
    }

    // fire runs the item's action.
    @objc private func fire() {
        run()
    }
}

// MenuBuilder builds the menu bar menu from the current state: the anchor toggle, Re-moor now, the
// frontmost app's entry, Cast off, the Anchored apps, Widths and Heights folders, Launch at login
// and Quit.
@MainActor
struct MenuBuilder {
    // castTip is the hover hint on Cast off this window.
    static let castTip =
        "Let this window cover the strips, even a pinned app. It stays free until you close it "
        + "or click again, then it returns to the channel."

    // app is the running app delegate.
    let app: AppDelegate

    // anchors is the layout the menu shows and changes.
    private var anchors: Anchors { app.engine.anchors }

    // updateLine returns the line the top of the menu shows for an update, nil when there is none: the
    // download under way, the staged update, the step that refused one, or a newer release. Choosing
    // the staged update runs installNow. Choosing a newer release runs updateNow, or opens its page
    // when updateNow is nil because this copy cannot replace itself.
    static func updateLine(
        _ state: UpdateState, release: ReleaseInfo?, installNow: @escaping @MainActor () -> Void,
        updateNow: (@MainActor () -> Void)?
    ) -> NSMenuItem? {
        let page = release?.page ?? AppDelegate.releasesPage
        switch state {
        case .downloading(let tag):
            return ActionItem(
                "Downloading \(tag)", tip: "Moorings is fetching and verifying the update.", enabled: false
            ) {}
        case .verified(let tag):
            return ActionItem(
                "\(tag) ready, installs when you're idle",
                tip: "Choose it to restart into the update now. Otherwise Moorings restarts into it after "
                    + "half a minute without keyboard or mouse input.", run: installNow)
        case .installing(let tag):
            return ActionItem("Installing \(tag)", tip: "Moorings is restarting into the update.", enabled: false) {}
        case .refused(let step, let tag):
            return ActionItem(
                "\(tag) could not be verified (\(step.rawValue))",
                tip: "Moorings did not install it. Open the release page to download it yourself."
            ) {
                NSWorkspace.shared.open(page)
            }
        case .idle:
            guard let release else { return nil }
            if let updateNow {
                return ActionItem(
                    "Update to \(release.tag) now",
                    tip: "Download the release, verify its Apple signature and notarization, and restart into it.",
                    run: updateNow)
            }
            return ActionItem("Update available: \(release.tag)", tip: "Open the release page to download it.") {
                NSWorkspace.shared.open(release.page)
            }
        }
    }

    // updateChoices returns the two update checkboxes. Installing on its own needs the automatic
    // check, so its box is disabled while the check is off.
    static func updateChoices(
        check: Bool, install: Bool, toggleCheck: @escaping @MainActor () -> Void,
        toggleInstall: @escaping @MainActor () -> Void
    ) -> [NSMenuItem] {
        [
            ActionItem(
                "Check for updates automatically",
                tip: "Look for a new release every few hours and offer it here.", checked: check, run: toggleCheck),
            ActionItem(
                "Install updates automatically",
                tip: "Download a new release, verify its Apple signature and notarization, and restart into it "
                    + "when you're idle.", checked: check && install, enabled: check, run: toggleInstall),
        ]
    }

    // items returns the top-level entries.
    func items() -> [NSMenuItem] {
        var out: [NSMenuItem] = []
        let app = self.app
        var updateNow: (@MainActor () -> Void)?
        if app.updater.canReplace {
            updateNow = { app.updateNow() }
        }
        let line = Self.updateLine(
            app.updater.state, release: app.updater.release, installNow: { app.updater.installNow() },
            updateNow: updateNow)
        if let line {
            out.append(line)
            out.append(.separator())
        }
        if !app.windows.trusted {
            out.append(
                ActionItem(
                    "⚠ Grant Accessibility access",
                    tip: "Moorings needs Accessibility access before it can move windows. This opens "
                        + "Privacy & Security."
                ) {
                    NSWorkspace.shared.open(AppDelegate.accessibilityPane)
                })
            out.append(.separator())
        }
        let paused = anchors.choices.paused
        if paused {
            out.append(
                ActionItem(
                    "Paused: nothing is held",
                    tip: "Moorings moves no windows until you choose Resume Moorings.", enabled: false
                ) {})
        }
        out.append(
            ActionItem(
                paused ? "⚓ Resume Moorings (hold the layout)" : "⚓ Pause Moorings (windows stay put)",
                tip: paused
                    ? "Hold anchored apps in their slots and free windows in the channel again."
                    : "Stop holding windows so you can arrange them freely."
            ) {
                anchors.choices.paused.toggle()
                app.engine.save()
            })
        out.append(
            ActionItem(
                "Re-moor now",
                tip: "Put every anchored window back in its slot and every free window "
                    + "in the channel, including windows left alone for fighting their place.", enabled: !paused
            ) {
                anchors.remoorNow()
                app.engine.wake()
                app.engine.moor()
            })
        let screens = Screens.current()
        let scan = app.windows.scan(screens)
        let focused = scan.focused
        if let front = frontItem() {
            out.append(front)
        }
        out.append(castItem(focused, wide: anchors.stage(screens).map { screens.usable[$0] }))
        let pinned = scan.windows.filter { anchors.pinned($0) }
        for w in pinned where anchors.isReleased(w.id) {
            out.append(
                ActionItem(
                    "Re-moor \(appName(w.bundle))",
                    tip: "Put \(appName(w.bundle)) back in its slot. It was "
                        + "let go when you moved it by hand.", enabled: !paused
                ) {
                    anchors.remoor(w.id)
                    app.engine.wake()
                    app.engine.moor()
                })
        }
        out.append(.separator())
        out.append(folder("Anchored apps", anchoredItems(shows: Set(scan.windows.map(\.bundle)))))
        out.append(folder("Channel", channelItems()))
        out.append(folder("Window", windowItems()))
        out.append(folder("Lift", liftItems(pinned)))
        out.append(folder("Workspaces", workspaceItems()))
        out.append(folder("Profiles", profileItems()))
        if screens.isUltrawide {
            out.append(folder("Widths", widthItems(screens.hostFrame)))
        }
        out.append(folder("Heights", heightItems()))
        out.append(.separator())
        out.append(
            ActionItem(
                "Settings…",
                tip: "Shortcuts, custom sizes, workspaces, layout and settings "
                    + "export and import."
            ) {
                app.settings.show()
            })
        out.append(
            ActionItem("Start Moorings at login", tip: "Open Moorings when you log in.", checked: app.launchAtLogin) {
                if let error = app.setLaunchAtLogin(!app.launchAtLogin) {
                    app.notify("Couldn't change the login item", error)
                }
            })
        out.append(
            ActionItem("Check for Updates…", tip: "Ask GitHub for the latest release right away.") {
                app.checkUpdateNow()
            })
        out += Self.updateChoices(
            check: anchors.choices.checkUpdates, install: anchors.choices.installUpdates,
            toggleCheck: {
                anchors.choices.checkUpdates.toggle()
                app.engine.save()
                app.updateChoicesChanged()
            },
            toggleInstall: {
                anchors.choices.installUpdates.toggle()
                app.engine.save()
                app.updateChoicesChanged()
            })
        out.append(.separator())
        if let tip = AppDelegate.supportURL {
            out.append(
                ActionItem("Tip the harbormaster…", tip: "Moorings is free. A tip keeps the harbor running.") {
                    NSWorkspace.shared.open(tip)
                })
        }
        out.append(
            ActionItem(
                "Quit Moorings",
                tip: "Stop Moorings until you open it again from Applications or "
                    + "next log in. Your slots, widths and heights are kept."
            ) {
                app.quit()
            })
        return out
    }

    // folder returns a submenu entry titled title holding items.
    private func folder(_ title: String, _ items: [NSMenuItem], id: String? = nil) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        entry.identifier = NSUserInterfaceItemIdentifier(id ?? String(title.prefix { $0 != ":" }))
        let menu = NSMenu()
        for item in items {
            menu.addItem(item)
        }
        entry.submenu = menu
        return entry
    }

    // label returns a disabled entry that only informs.
    private func label(_ title: String, tip: String) -> NSMenuItem {
        ActionItem(title, tip: tip, enabled: false) {}
    }

    // appName returns the display name of the app with bundle, the bundle itself when not found.
    private func appName(_ bundle: String) -> String {
        if bundle.isEmpty {
            return "Empty"
        }
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first,
            let name = running.localizedName
        {
            return name
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { return bundle }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    // frontItem builds the entry for the frontmost app, or nil when there is none: Unanchor while it
    // holds a place in a slot, else Anchor with the four slots to pick from.
    private func frontItem() -> NSMenuItem? {
        guard let front = NSWorkspace.shared.frontmostApplication, let bundle = front.bundleIdentifier,
            bundle != Bundle.main.bundleIdentifier
        else { return nil }
        let name = front.localizedName ?? bundle
        if let at = anchors.slot(of: bundle) {
            var items = moveItems(bundle, name: name, from: at)
            items.append(.separator())
            items.append(
                ActionItem(
                    "Unanchor \(name)", tip: "Free the place \(name) holds. Its window stays where it is.", stays: true
                ) {
                    anchors.unanchor(bundle)
                    app.engine.save()
                    notifyPaused("\(name) is unanchored")
                })
            return folder("\(name) in \(at.title.lowercased())", items)
        }
        let targets = SlotKey.allCases.map { key in
            let current = anchors.apps(key)
            let full = current.count >= SlotKey.capacity
            let tip =
                current.isEmpty
                ? "Anchor \(name) to this empty slot."
                : full
                    ? "This slot holds \(SlotKey.capacity) apps. Unanchor one to make room."
                    : "Anchor \(name) here beside \(names(current))."
            return ActionItem(key.title + (full ? " (full)" : ""), tip: tip, enabled: !full, stays: true) {
                asking(key, bundle) {
                    anchors.add(key, bundle)
                    app.engine.save()
                }
            } as NSMenuItem
        }
        return folder("Anchor \(name)", targets)
    }

    // names joins the names of bundles for a menu title or hint.
    private func names(_ bundles: [String]) -> String {
        bundles.map(appName).joined(separator: ", ")
    }

    // castItem builds the Cast off entry for the focused window, checked while it is cast off and
    // disabled with the reason when it cannot be.
    private func castItem(_ focused: WindowInfo?, wide: Frame?) -> NSMenuItem {
        let on = focused.map { anchors.isCastOff($0.id) } ?? false
        let why = on ? nil : anchors.castReason(focused, host: wide)
        return ActionItem("Cast off this window", tip: why ?? Self.castTip, checked: on, enabled: why == nil) {
            anchors.toggleCastOff(focused, host: wide)
            app.engine.wake()
            app.engine.moor()
        }
    }

    // runningApps returns the running apps that can be anchored, sorted by name: Dock apps, and apps
    // in shows, which have no Dock icon but show a document window.
    private func runningApps(shows: Set<String>) -> [(bundle: String, name: String)] {
        var seen: Set<String> = []
        var out: [(bundle: String, name: String)] = []
        for running in NSWorkspace.shared.runningApplications {
            guard let bundle = running.bundleIdentifier, bundle != Bundle.main.bundleIdentifier,
                running.activationPolicy == .regular || shows.contains(bundle), seen.insert(bundle).inserted
            else { continue }
            out.append((bundle, running.localizedName ?? bundle))
        }
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    // anchoredItems builds the Anchored apps folder: a row per slot that opens Empty, a folder per
    // app in the slot to move or unanchor it, the running apps to add and a file browser, then
    // Unanchor all apps. A slot holds up to SlotKey.capacity apps side by side, in the order listed.
    // A row names how many windows its slot holds when it holds more than one. shows holds the apps
    // with a document window.
    private func anchoredItems(shows: Set<String>) -> [NSMenuItem] {
        let picks = anchors.assignments()
        let apps = runningApps(shows: shows)
        let running = Set(apps.map(\.bundle))
        var out: [NSMenuItem] = []
        for key in SlotKey.allCases {
            let current = picks[key] ?? []
            let full = current.count >= SlotKey.capacity
            var choices: [NSMenuItem] =
                current.isEmpty ? [ActionItem("Empty", tip: "This slot is free.", checked: true) {}, .separator()] : []
            for (i, bundle) in current.enumerated() {
                choices.append(
                    placeItem(
                        bundle, at: i, of: current, stacked: anchors.stacked.contains(key),
                        running: running.contains(bundle)))
            }
            choices.append(.separator())
            let addTip =
                full
                ? "This slot holds \(SlotKey.capacity) apps. Unanchor one to make room."
                : current.isEmpty
                    ? "Anchor this app to the slot and bring its window there."
                    : "Add this app to the slot beside \(names(current)) and bring its window there."
            for entry in apps where !current.contains(entry.bundle) {
                choices.append(
                    ActionItem(entry.name, tip: addTip, enabled: !full, stays: true) { lock(key, entry.bundle) })
            }
            choices.append(.separator())
            choices.append(
                ActionItem(
                    "Choose app…",
                    tip: full
                        ? addTip
                        : "Pick any app in Applications, running or not, and open it in this slot.",
                    enabled: !full
                ) {
                    chooseApp(key)
                })
            if current.count > 1 {
                choices.append(.separator())
                choices.append(
                    ActionItem(
                        "Unanchor all \(current.count) apps",
                        tip: "Free this slot. The windows of \(names(current)) stay where they are.", stays: true
                    ) {
                        anchors.assign(key, "")
                        app.engine.save()
                    })
            }
            let held = anchors.slotWindows(key).count
            let title = current.isEmpty ? "Empty" : names(current)
            out.append(folder("\(key.title): \(title)" + (held > 1 ? " (\(held) windows)" : ""), choices))
        }
        out.append(
            ActionItem(
                "Unanchor all apps",
                tip: "Empty every slot so no app is held. Pause Moorings pauses "
                    + "instead.", enabled: picks.values.contains { !$0.isEmpty }
            ) {
                anchors.clearSlots()
                app.engine.save()
                notifyPaused("Every slot is empty")
            })
        return out
    }

    // placeItem builds the folder for bundle, the app at index i of the apps of its slot: show it
    // when the slot has no room and it waits in the Dock, put it back in its corner when it was
    // dragged, swap it with the other app, or move it a place up, down, left or right as stacked says
    // the slot lays its apps, or unanchor it. running says whether the app is open.
    private func placeItem(_ bundle: String, at i: Int, of apps: [String], stacked: Bool, running: Bool) -> NSMenuItem {
        let name = appName(bundle)
        let count = apps.count
        let down = anchors.isDown(bundle)
        var items: [NSMenuItem] = []
        if down {
            items.append(
                ActionItem(
                    "Show \(name)",
                    tip: "\(name) waits in the Dock because this corner has no room for it. Show brings it up "
                        + "over the corner until you click an app it covers."
                ) {
                    app.engine.activated(bundle)
                })
        }
        if anchors.choices.spots[bundle] != nil {
            items.append(
                ActionItem(
                    "Back to its corner",
                    tip: "Forget where you dragged \(name), so it comes up in its corner next time.", stays: true
                ) {
                    anchors.clearSpot(bundle)
                    app.engine.save()
                    app.engine.wake()
                })
        }
        if !items.isEmpty {
            items.append(.separator())
        }
        if count == 2 {
            let other = appName(apps[1 - i])
            items.append(
                ActionItem(
                    "Swap with \(other)", tip: "Trade places with \(other) in this corner.", stays: true
                ) {
                    anchors.shift(bundle, by: i == 0 ? 1 : -1)
                    app.engine.save()
                })
            items.append(.separator())
        } else if count > 2 {
            let words = Anchors.orderWords(stacked: stacked)
            for (word, steps, enabled) in [(words.back, -1, i > 0), (words.ahead, 1, i < count - 1)] {
                items.append(
                    ActionItem(
                        "Move \(word)", tip: "Move \(name) one place \(word) in this corner.", enabled: enabled,
                        stays: true
                    ) {
                        anchors.shift(bundle, by: steps)
                        app.engine.save()
                    })
            }
            items.append(.separator())
        }
        items.append(
            ActionItem(
                "Cover the slot",
                tip: "Let \(name) take the whole slot over its other apps. Clicking one of them sends \(name) to "
                    + "the Dock, and switching to \(name) brings it back. Option-click its green button does the same.",
                checked: anchors.isCover(bundle), stays: true
            ) {
                anchors.toggleCover(bundle)
                app.engine.save()
            })
        if let at = anchors.slot(of: bundle) {
            items.append(.separator())
            items.append(contentsOf: moveItems(bundle, name: name, from: at))
            items.append(.separator())
        }
        items.append(
            ActionItem("Unanchor", tip: "Free the place \(name) holds. Its window stays where it is.", stays: true) {
                anchors.unanchor(bundle)
                app.engine.save()
                notifyPaused("\(name) is unanchored")
            })
        let title = running ? (down ? "\(name) (in the Dock)" : name) : "\(name) (not running)"
        let entry = folder(title, items, id: bundle)
        entry.state = .on
        entry.toolTip =
            running
            ? "\(name) is anchored here."
            : "\(name) is anchored here but not running. Its first window will take its place."
        return entry
    }

    // moveItems builds a Move to entry for each slot but from, the slot bundle holds now. Each moves
    // the app there without unanchoring it, asking first when it does not fit, and keeps it a cover
    // if it covers. A full slot is listed but disabled.
    private func moveItems(_ bundle: String, name: String, from: SlotKey) -> [NSMenuItem] {
        SlotKey.allCases.filter { $0 != from }.map { key in
            let current = anchors.apps(key)
            let full = current.count >= SlotKey.capacity
            let place = key.title.lowercased()
            let tip =
                full
                ? "This slot holds \(SlotKey.capacity) apps. Unanchor one to make room."
                : current.isEmpty
                    ? "Move \(name) from \(from.title.lowercased()) to the empty \(place) slot."
                    : "Move \(name) from \(from.title.lowercased()) to \(place), beside \(names(current))."
            return ActionItem("Move to \(place)" + (full ? " (full)" : ""), tip: tip, enabled: !full, stays: true) {
                asking(key, bundle) {
                    guard anchors.add(key, bundle) else { return }
                    app.engine.save()
                    app.engine.wake()
                    notifyPaused("\(name) is moved to the \(place) slot")
                }
            } as NSMenuItem
        }
    }

    // lock adds bundle to the slot key and opens it behind the menu, which stays open for more
    // changes. While paused it says the app will not move there until Resume Moorings.
    private func lock(_ key: SlotKey, _ bundle: String) {
        asking(key, bundle) {
            guard anchors.lock(key, bundle, now: AppDelegate.now) else { return }
            app.engine.save()
            app.open(bundle, background: true)
            notifyPaused("\(appName(bundle)) is anchored to the \(key.title.lowercased()) slot")
        }
    }

    // asking runs anchor when bundle fits key. When it does not, it asks the owner what to do after
    // the menu closes, carries out the choice, and leaves everything as it was on Cancel.
    private func asking(_ key: SlotKey, _ bundle: String, anchor: @escaping () -> Void) {
        guard let offer = app.engine.tryAnchor(bundle, to: key) else {
            anchor()
            return
        }
        ActionItem.closeOpen()
        DispatchQueue.main.async { [self] in
            FitDialog.ask(offer, name: appName) { choice in
                guard let choice, anchors.resolve(choice, offer) else { return }
                app.engine.save()
                app.open(bundle, background: false)
            }
        }
    }

    // notifyPaused shows a banner saying change waits for Resume Moorings, when Moorings is paused.
    private func notifyPaused(_ change: String) {
        if let body = Self.pausedNotice(paused: anchors.choices.paused, change: change) {
            app.notify("Moorings is paused", body)
        }
    }

    // pausedNotice returns the banner body for a slot change made while paused, nil when Moorings is
    // not paused.
    static func pausedNotice(paused: Bool, change: String) -> String? {
        guard paused else { return nil }
        return "\(change), but nothing moves while paused. Choose Resume Moorings in the menu to apply it."
    }

    // chooseApp asks for an app in Applications and locks it in the slot key.
    private func chooseApp(_ key: SlotKey) {
        let panel = NSOpenPanel()
        panel.title = "Choose an app to anchor"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let bundle = Bundle(url: url)?.bundleIdentifier, !bundle.isEmpty else {
            app.logger.notice("\(url.path, privacy: .public) is not an app with a bundle ID")
            return
        }
        lock(key, bundle)
    }

    // workspaceItems builds the Workspaces folder: Save workspace, then a folder per saved workspace
    // to recall, tie to the displays attached now, or delete it.
    private func workspaceItems() -> [NSMenuItem] {
        var out: [NSMenuItem] = [
            ActionItem(
                "Save workspace…",
                tip: "Save the slots, widths, heights and where each free "
                    + "window sits under a name."
            ) {
                if let name = NamePrompt.ask() {
                    app.engine.workspaces.saveWorkspace(name)
                }
            }
        ]
        let names = anchors.choices.workspaces.keys.sorted()
        if !names.isEmpty {
            out.append(.separator())
        }
        for name in names {
            let tied = app.engine.workspaces.tied(name)
            out.append(
                folder(
                    name,
                    [
                        ActionItem("Recall", tip: "Put this workspace's layout back.", enabled: !anchors.choices.paused)
                        {
                            app.engine.workspaces.recall(name)
                        },
                        ActionItem(
                            "Recall with these displays",
                            tip: "Recall this workspace whenever the displays attached now "
                                + "are plugged in.", checked: tied
                        ) {
                            app.engine.workspaces.tie(name)
                        },
                        ActionItem("Delete", tip: "Forget this workspace.") {
                            app.engine.workspaces.delete(name)
                        },
                    ]))
        }
        return out
    }

    // profileItems builds the Profiles folder: Save current as profile, then an entry per profile that
    // switches to it, checked on the active one.
    private func profileItems() -> [NSMenuItem] {
        var out: [NSMenuItem] = [
            ActionItem(
                "Save current as profile…",
                tip: "Save the shortcuts, snapping, behavior, "
                    + "menu and app rules under a name. Settings > Workspaces picks the workspaces it recalls."
            ) {
                if let name = NamePrompt.ask(
                    "Save profile",
                    "Name these settings. Switching to the profile later "
                        + "brings them back, and anchored apps stay where they are.")
                {
                    app.engine.workspaces.saveProfile(name)
                }
            }
        ]
        let profiles = anchors.choices.profiles
        if !profiles.isEmpty {
            out.append(.separator())
        }
        for p in profiles {
            out.append(
                ActionItem(
                    p.name, tip: "Switch to this profile.", checked: anchors.choices.activeProfile == p.name,
                    enabled: !anchors.choices.paused
                ) {
                    app.engine.workspaces.applyProfile(p.name)
                })
        }
        return out
    }

    // liftItems builds the Lift folder: an entry per pin with a window, checked while lifted, then
    // the two fullscreen switches.
    private func liftItems(_ pinned: [WindowInfo]) -> [NSMenuItem] {
        var out: [NSMenuItem] = pinned.map { w in
            ActionItem(
                appName(w.bundle),
                tip: "Lift this app over its strip and the channel, or lower it back. Its "
                    + "green button does the same.", checked: anchors.isLifted(w.id),
                enabled: !anchors.choices.paused
            ) {
                anchors.toggleLift(id: w.id)
                if anchors.isLifted(w.id) {
                    app.windows.raise(w.id)
                }
                app.engine.wake()
                app.engine.moor()
            }
        }
        if out.isEmpty {
            out.append(label("No anchored app has a window", tip: "Anchor an app to lift it here."))
        }
        out.append(.separator())
        out.append(
            ActionItem(
                "Fullscreen fills the channel",
                tip: "Turn native fullscreen on a free window into a "
                    + "channel fill, so the strips stay in view.", checked: anchors.choices.fullscreenFills
            ) {
                anchors.choices.fullscreenFills.toggle()
                app.engine.save()
            })
        out.append(
            ActionItem(
                "Fullscreen keeps anchored apps in their slots",
                tip: "Send an anchored app that goes "
                    + "native fullscreen back to its slot.", checked: anchors.choices.pinFullscreenFills
            ) {
                anchors.choices.pinFullscreenFills.toggle()
                app.engine.save()
            })
        return out
    }

    // gapPresets lists the gaps in points the Gap folder offers.
    static let gapPresets: [Double] = [0, 4, 8, 12, 16]

    // chainTip is the hover hint on every chain entry.
    static let chainTip =
        "Run the next step of this chain. Pressing it again on the same window runs the step "
        + "after."

    // channelItems builds the Channel folder: fit and fill every channel window, walk them, line up
    // the front two or three, and undo. Each entry shows its shortcut.
    private func channelItems() -> [NSMenuItem] {
        let bindings = Bindings(anchors.choices)
        let paused = anchors.choices.paused
        var out = anchors.choices.menu.visible(Tile.channelNames).map { name -> NSMenuItem in
            var title = Keymaps.label(name)
            if let sc = bindings.map[name] {
                title += "  " + sc.text
            }
            return ActionItem(title, tip: ActionRunner.hints[name] ?? "", enabled: !paused) {
                app.engine.actions.run(name)
            }
        }
        out.append(.separator())
        for n in Organizer.tidyCounts {
            out.append(
                ActionItem(
                    "Tidy \(n) front windows",
                    tip: "Line up the \(n) front-most free windows "
                        + "side by side in the channel, keeping their order.", enabled: !paused
                ) {
                    app.engine.organizer.tidy(n)
                })
        }
        out.append(.separator())
        out.append(undoTidyItem())
        return out
    }

    // undoTidyItem returns the entry that puts back every window a fill, fit, tidy or window action
    // moved.
    private func undoTidyItem() -> NSMenuItem {
        ActionItem(
            "Undo tidy",
            tip: "Put back every window a fill, fit, tidy or window action moved, where it "
                + "was before the first move.", enabled: !anchors.choices.paused && anchors.canUndo
        ) {
            app.engine.organizer.undo()
        }
    }

    // windowItems builds the Window folder: the pinned actions, a folder per action family, the custom
    // sizes, the chains, the keymap, the gap, and the switch that turns the shortcuts off in the front
    // app. Each entry shows its shortcut, so the menu doubles as the cheat sheet. Hidden actions are
    // left out, and a folder left empty is dropped.
    private func windowItems() -> [NSMenuItem] {
        let bindings = Bindings(anchors.choices)
        let paused = anchors.choices.paused
        let menu = anchors.choices.menu
        let entry = { (name: String, hint: String?) -> NSMenuItem in
            var title = Keymaps.label(name)
            if let sc = bindings.map[name] {
                title += "  " + sc.text
            }
            return ActionItem(title, tip: hint ?? ActionRunner.hints[name] ?? "", enabled: !paused) {
                app.engine.actions.run(name)
            }
        }
        let entries = { (names: [String], hint: String?) -> [NSMenuItem] in
            menu.visible(names).map { entry($0, hint) }
        }
        var out: [NSMenuItem] = []
        let pinned = menu.pinned(app.engine.actions.runnable)
        if !pinned.isEmpty {
            out += pinned.map { entry($0, $0.hasPrefix(Chain.prefix) ? Self.chainTip : nil) }
            out.append(.separator())
        }
        for fam in ActionRunner.families {
            if fam.groups.isEmpty {
                let items = entries(fam.names, fam.hint)
                if !items.isEmpty {
                    out.append(folder(fam.title, items))
                }
            } else {
                let groups = fam.groups.compactMap { g -> NSMenuItem? in
                    let items = entries(g.names, fam.hint)
                    return items.isEmpty ? nil : folder(g.title, items)
                }
                if !groups.isEmpty {
                    out.append(folder(fam.title, groups))
                }
            }
        }
        var custom = entries(bindings.sizes.map(\.name), "Resize the front window to this size.")
        if custom.isEmpty {
            custom = [label("No custom sizes", tip: "Add sizes in Settings to list them here.")]
        }
        out.append(folder("Custom sizes", custom))
        var chains = entries(anchors.choices.chains.map(\.actionName), Self.chainTip)
        if chains.isEmpty {
            chains = [label("No chains", tip: "Add chains in Settings, Menu tab, to list them here.")]
        }
        out.append(folder("Chains", chains))
        var organize = entries(Tile.names.filter { !Tile.channelNames.contains($0) }, nil)
        organize.append(.separator())
        organize.append(undoTidyItem())
        out.append(folder("Organize", organize))
        var tiling = entries(
            Tiling.modeNames,
            "Keep the free windows of each display in this layout as windows come and go. "
                + "A window you drag floats until you choose a layout again.")
        let active = Keymaps.label(Tiling.modePrefix + anchors.choices.tiling.mode.rawValue)
        for item in tiling where item.title == active || item.title.hasPrefix(active + "  ") {
            item.state = .on
        }
        tiling.append(.separator())
        tiling += entries([Tiling.cycleName, "grow-main", "shrink-main"], nil)
        tiling += entries(Tiling.focusNames, "Bring the nearest window that way to the front.")
        tiling += entries(Tiling.swapNames, "Trade places with the nearest window that way. Anchored windows stay.")
        out.append(folder("Tiling", tiling))
        out.append(.separator())
        out.append(
            ActionItem(
                "Snap windows by dragging",
                tip: "Drag a window to a display edge or corner to snap it "
                    + "there. Hold Option over a strip on the ultrawide to anchor its app.",
                checked: anchors.choices.snap
            ) {
                anchors.choices.snap.toggle()
                app.engine.save()
            })
        out.append(
            folder(
                "Keymap",
                Keymap.allCases.map { km in
                    ActionItem(
                        km.rawValue.capitalized,
                        tip: "Use \(km.rawValue.capitalized)'s shortcuts for the window actions.",
                        checked: anchors.choices.keymap == km.rawValue
                    ) {
                        anchors.choices.keymap = km.rawValue
                        anchors.choices.shortcuts = [:]
                        app.engine.save()
                    } as NSMenuItem
                }))
        out.append(
            folder(
                "Gap",
                Self.gapPresets.map { px in
                    ActionItem(
                        px == 0 ? "No gap" : String(format: "%.0f pt", px),
                        tip: "Leave this many points around a window a window action places.",
                        checked: anchors.choices.gapPx == px
                    ) {
                        anchors.choices.gapPx = px
                        app.engine.save()
                    } as NSMenuItem
                }))
        if let front = NSWorkspace.shared.frontmostApplication, let bundle = front.bundleIdentifier,
            bundle != Bundle.main.bundleIdentifier
        {
            let name = front.localizedName ?? bundle
            let on = anchors.choices.ignores.contains(bundle)
            out.append(
                ActionItem(
                    "Ignore shortcuts in \(name)",
                    tip: "Turn the window shortcuts off while \(name) is in "
                        + "front, so its own shortcuts work.", checked: on
                ) {
                    if on {
                        anchors.choices.ignores.removeAll { $0 == bundle }
                    } else {
                        anchors.choices.ignores.append(bundle)
                    }
                    app.engine.save()
                })
        }
        return out
    }

    // widthItems builds the Widths folder: a status label for the shared display, a label per empty side and per
    // side held wider by its app, the Adjust strips action, and a Presets folder holding the built-in presets,
    // the saved presets and the save and remove actions.
    private func widthItems(_ wide: Frame?) -> [NSMenuItem] {
        let w = anchors.widths
        let use = wide != nil ? anchors.inUse(wide) : w
        var out = [
            label(
                String(
                    format: "Left %.0f%% · Channel %.0f%% · Right %.0f%%", use.left,
                    100 - use.left - use.right, use.right),
                tip: "How the display is shared right now.")
        ]
        for side in anchors.emptySides() {
            out.append(
                label(
                    "\(side == .left ? "Left" : "Right") side empty: part of the channel",
                    tip: "Nothing is anchored on this side, so free windows use it until an app is."))
        }
        for side in [Side.left, .right] where anchors.minWidth(side) > 0 && wide != nil {
            let name = anchors.minBy[side].map { appName($0) } ?? "An app"
            out.append(
                label(
                    String(
                        format: "%@ %.0f%% in use: %@ needs %.0f pt", side == .left ? "Left" : "Right",
                        side == .left ? use.left : use.right, name, anchors.minWidth(side)),
                    tip: "This app will not shrink to the chosen width, so its strip is wider."))
        }
        out.append(adjustStripsItem())
        let held = { (side: Side, pct: Double) -> Bool in
            guard let wide else { return false }
            return Layout.held(minPoints: anchors.minWidth(side), screenWidth: wide.w, pct: pct)
        }
        let presetItem = { (preset: Widths, tip: String) -> NSMenuItem in
            ActionItem(
                String(format: "Left %.0f%%, right %.0f%%", preset.left, preset.right), tip: tip,
                checked: preset == w, enabled: !held(.left, preset.left) && !held(.right, preset.right)
            ) {
                anchors.setWidths(preset)
                app.engine.save()
            }
        }
        var presets = Layout.presets.map { presetItem($0, "Set both strips to these shares of the display.") }
        let owned = anchors.choices.widthPresets
        if !owned.isEmpty {
            presets.append(.separator())
            presets += owned.map { presetItem($0, "Set both strips to this saved pair of shares.") }
        }
        presets.append(.separator())
        presets.append(
            ActionItem(
                "Save current as preset",
                tip: "Keep the current strip widths in this list for later.",
                enabled: !Layout.presets.contains(w) && !owned.contains(w)
            ) {
                anchors.choices.widthPresets.append(w)
                app.engine.save()
            })
        presets.append(
            ActionItem(
                "Remove current preset", tip: "Delete the current strip widths from the saved list.",
                enabled: owned.contains(w)
            ) {
                anchors.choices.widthPresets.removeAll { $0 == w }
                app.engine.save()
            })
        out.append(folder("Presets", presets))
        return out
    }

    // adjustStripsItem builds the action that opens the on-screen strip editor.
    private func adjustStripsItem() -> NSMenuItem {
        ActionItem(
            "Adjust strips…",
            tip: "Step, type or drag each strip's edge and row line on screen. "
                + "Windows follow as you go."
        ) {
            app.strips.show()
        }
    }

    // heightItems builds the Heights folder: the Adjust strips action, a label per side, the taller and
    // shorter steppers, and a folder of presets per side.
    private func heightItems() -> [NSMenuItem] {
        let h = anchors.heights
        var out: [NSMenuItem] = [adjustStripsItem()]
        for (name, side) in [("Left", Side.left), ("Right", .right)] {
            out.append(
                label(
                    String(format: "%@ top %g%%, bottom %g%%", name, h[side], 100 - h[side]),
                    tip: "How this strip's height splits between its two rows."))
        }
        for (title, side, delta) in [
            ("Left top taller", Side.left, Layout.heightStep),
            ("Left top shorter", .left, -Layout.heightStep),
            ("Right top taller", .right, Layout.heightStep),
            ("Right top shorter", .right, -Layout.heightStep),
        ] {
            let (pct, ok) = Layout.topStepped(h, side, delta)
            out.append(
                ActionItem(
                    title,
                    tip: String(
                        format: "Move the line between the top and bottom rows by %g "
                            + "percent.", Layout.heightStep), enabled: ok
                ) {
                    anchors.setTop(side, pct)
                    app.engine.save()
                })
        }
        for (name, side) in [("Left", Side.left), ("Right", .right)] {
            let presets = Layout.heightPresets.map { pct in
                ActionItem(
                    String(format: "Top %.0f%%, bottom %.0f%%", pct, 100 - pct),
                    tip: "Split this strip's height between its rows at these shares.", checked: pct == h[side]
                ) {
                    anchors.setTop(side, pct)
                    app.engine.save()
                } as NSMenuItem
            }
            out.append(folder("\(name) side", presets))
        }
        return out
    }
}
