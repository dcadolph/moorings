import MooringsCore

// ChoicesStore loads and saves the user's choices.
public protocol ChoicesStore: AnyObject {
    // load returns the saved choices, or the defaults when none are saved. Saved choices it cannot
    // read load as the defaults with the reason, and the store moves them aside so they are not lost.
    func load() -> Loaded
    // save writes choices.
    func save(_ choices: Choices) throws
    // changed reports whether the saved choices moved under the store since load or save last read
    // them; a store nothing else writes reports false.
    func changed() -> Bool
    // loadVisits returns the visits saveVisits kept since the computer last started, nil when it kept
    // none or the computer restarted since.
    func loadVisits() -> Visits?
    // saveVisits keeps visits until the computer restarts.
    func saveVisits(_ visits: Visits)
}

extension ChoicesStore {
    // loadVisits has nothing kept on a store that keeps no visits.
    public func loadVisits() -> Visits? { nil }

    // saveVisits keeps nothing on a store that keeps no visits.
    public func saveVisits(_ visits: Visits) {}
}
