import XCTest
@testable import QuietLockCore

@MainActor
private final class MemoryInputSourceService: InputSourceServing {
    var sources = [InputSource(id: "abc", name: "ABC"), InputSource(id: "pinyin", name: "Pinyin")]
    var currentID: String? = "pinyin"
    var isSecureInputActive = false
    var ignoresSelection = false
    var selections: [String] = []
    private var onChange: (@MainActor () -> Void)?

    func select(id: String) {
        selections.append(id)
        if !ignoresSelection { currentID = id }
    }

    func startObserving(_ onChange: @escaping @MainActor () -> Void) { self.onChange = onChange }

    func switchExternally(to id: String) {
        currentID = id
        onChange?()
    }
}

@MainActor
final class InputSourceLockTests: XCTestCase {
    private var service: MemoryInputSourceService!
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUp() async throws {
        suite = "com.quietlock.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        service = MemoryInputSourceService()
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private func startedModel() -> InputSourceLockModel {
        let model = InputSourceLockModel(service: service, defaults: defaults)
        model.start()
        return model
    }

    func testUnlockedNeverSwitches() {
        let model = startedModel()
        service.switchExternally(to: "abc")
        XCTAssertFalse(model.isLocked)
        XCTAssertEqual(model.current?.id, "abc")
        XCTAssertEqual(service.selections, [])
    }

    func testTurningOnLocksCurrentSourceAndRevertsChanges() {
        let model = startedModel()
        model.setLocked(true)
        XCTAssertEqual(model.lockedID, "pinyin")
        XCTAssertEqual(service.selections, [])
        service.switchExternally(to: "abc")
        XCTAssertEqual(service.selections, ["pinyin"])
        XCTAssertEqual(model.current?.id, "pinyin")
    }

    func testTurningOffStopsReverting() {
        let model = startedModel()
        model.setLocked(true)
        model.setLocked(false)
        service.switchExternally(to: "abc")
        XCTAssertEqual(service.selections, [])
    }

    func testPickingSourceLocksAndSwitchesToIt() {
        let model = startedModel()
        model.lock(to: "abc")
        XCTAssertEqual(model.lockedID, "abc")
        XCTAssertEqual(service.currentID, "abc")
    }

    func testLockSurvivesRelaunchAndIsEnforcedAtStart() {
        startedModel().setLocked(true)
        service.currentID = "abc"
        let relaunched = startedModel()
        XCTAssertEqual(relaunched.lockedID, "pinyin")
        XCTAssertEqual(service.currentID, "pinyin")
    }

    func testTurningOffIsPersisted() {
        let model = startedModel()
        model.setLocked(true)
        model.setLocked(false)
        XCTAssertFalse(startedModel().isLocked)
    }

    func testSecureInputDefersEnforcement() {
        let model = startedModel()
        model.setLocked(true)
        service.isSecureInputActive = true
        service.switchExternally(to: "abc")
        XCTAssertEqual(service.selections, [])
        XCTAssertFalse(model.isEnforced)
        service.isSecureInputActive = false
        model.refresh()
        XCTAssertEqual(service.selections, ["pinyin"])
        XCTAssertTrue(model.isEnforced)
    }

    func testRemovedSourceIsNotSelectedButLockIsKept() {
        let model = startedModel()
        model.setLocked(true)
        service.sources.removeAll { $0.id == "pinyin" }
        service.switchExternally(to: "abc")
        XCTAssertEqual(service.selections, [])
        XCTAssertTrue(model.isLocked)
        XCTAssertNil(model.lockedSource)
    }

    func testRepeatedRevertsAreLimitedThenResume() {
        let model = startedModel()
        model.setLocked(true)
        service.ignoresSelection = true
        service.currentID = "abc"
        let start = Date()
        for _ in 0..<20 { model.refresh(now: start) }
        XCTAssertEqual(service.selections.count, 5)
        service.ignoresSelection = false
        model.refresh(now: start.addingTimeInterval(3))
        XCTAssertEqual(service.currentID, "pinyin")
    }
}
