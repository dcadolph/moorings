import Foundation
import Testing

import MooringsCore

@testable import Moorings

// The visits saved this boot load back, and visits stamped with another boot load as none, since
// window ids start over when the computer restarts.
@Test func testDefaultsStoreVisitsKeepToTheBoot() {
    let store = DefaultsStore(key: "moorings.visits.\(UUID().uuidString)") { _ in }
    defer { UserDefaults.standard.removeObject(forKey: store.visitsKey) }
    #expect(store.loadVisits() == nil)
    let visits = Visits(sunk: [42: "com.example.cameras"], visiting: ["com.example.cameras"])
    store.saveVisits(visits)
    #expect(store.loadVisits() == visits)
    #expect(DefaultsStore.boot() > 0)
    var stale = UserDefaults.standard.dictionary(forKey: store.visitsKey)!
    stale["boot"] = DefaultsStore.boot() - 60
    UserDefaults.standard.set(stale, forKey: store.visitsKey)
    #expect(store.loadVisits() == nil)
}
