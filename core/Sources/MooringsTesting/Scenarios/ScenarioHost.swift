import MooringsCore
import MooringsEngine

// ScenarioHost is what a scenario needs from the platform beyond a ContractHost: putting a window
// where a person would from outside the store, and a picture of the screen for the report.
public protocol ScenarioHost: ContractHost {
    // place moves the window with id to frame from outside the store, the way a person or the app
    // itself would, and reports whether the host could.
    func place(_ id: WindowID, at frame: Frame) -> Bool
    // grab returns the point a person would press to drag the window with id and frame f by its
    // title bar, nil when the host finds none.
    func grab(_ id: WindowID, frame f: Frame) -> Point?
    // drag presses on the window with id at from, moves the pointer to to with the keys in held down,
    // and lets go, the way a person drags a window by its title bar, so the engine's drag follower
    // hears it the way the platform's pointer stream tells it. It reports whether the host could.
    func drag(_ id: WindowID, from: Point, to: Point, held: Modifiers) -> Bool
    // shot saves a picture of the screen under name and returns where it went, nil when the host
    // takes none.
    func shot(_ name: String) -> String?
    // attach makes the attached displays the ones rig names, the way plugging and unplugging cables
    // would, or puts back the displays the host started with when rig is nil. The system then moves
    // the windows a gone display held, as it would. It reports whether the host could, and returns
    // once the system reports the new displays.
    func attach(_ rig: DisplayRig?) -> Bool
}

extension ScenarioHost {
    // grab returns Scenarios.grab of f, for a host that cannot ask the window.
    public func grab(_ id: WindowID, frame f: Frame) -> Point? {
        Scenarios.grab(f)
    }

    // shot takes no picture.
    public func shot(_ name: String) -> String? {
        nil
    }

    // attach changes no display, for a host that cannot.
    public func attach(_ rig: DisplayRig?) -> Bool {
        false
    }
}
