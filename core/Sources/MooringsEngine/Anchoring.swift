import MooringsCore

// Engine gains anchoring with a fit check: an app is tried at the size it would get before any
// other window moves, so the owner is asked what to do while the slot's apps are untouched.
extension Engine {
    // tryAnchor reports what to ask before anchoring bundle to key, or nil when it fits or cannot be
    // measured yet and may be anchored at once. When the app's size is not known and it has a window
    // on the host, that window is resized in place to the tile it would get, read back, and put back,
    // and any size it refused is learned for the app.
    public func tryAnchor(_ bundle: String, to key: SlotKey) -> FitOffer? {
        let screens = platform.screens.current()
        guard let i = anchors.stage(screens) else { return nil }
        let screen = screens.usable[i]
        let windows = platform.windows.scan(screens, full: true).windows
        if anchors.choices.appSizes[bundle] == nil,
            let w = windows.first(where: { $0.bundle == bundle && $0.isMain && $0.onHost })
                ?? windows.first(where: { $0.bundle == bundle && $0.onHost }),
            let trial = anchors.trialFrame(bundle, key, screen: screen, windows: windows)
        {
            platform.windows.move(w.id, to: trial, from: nil, behavior: anchors.choices.behavior)
            let got = platform.windows.frame(w.id)
            platform.windows.move(w.id, to: w.frame, from: nil, behavior: anchors.choices.behavior)
            if let got {
                let tol = Anchors.tolerance
                anchors.learn(
                    bundle, Floor(w: got.w > trial.w + tol ? got.w : 0, h: got.h > trial.h + tol ? got.h : 0))
                if anchors.takeSizesChanged() {
                    save()
                }
            }
        }
        return anchors.offer(bundle, into: key, screen: screen, windows: windows)
    }
}
