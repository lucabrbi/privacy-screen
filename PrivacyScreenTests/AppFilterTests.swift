import XCTest

final class AppFilterTests: XCTestCase {

    func testDisabledFilterAllowsEveryAppAndAnUnknownOne() {
        var filter = AppFilter()
        XCTAssertTrue(filter.allows(.mail))
        XCTAssertTrue(filter.allows(nil))

        filter.add(.notes)
        XCTAssertTrue(filter.allows(.mail), "A list only matters once the filter is enabled")
        XCTAssertTrue(filter.allows(nil))
    }

    func testEnabledFilterWithAnEmptyListAllowsNoApp() {
        var filter = AppFilter()
        filter.isEnabled = true
        XCTAssertFalse(filter.allows(.mail))
        XCTAssertFalse(filter.allows(nil))
    }

    func testEnabledFilterAllowsOnlyListedApps() {
        var filter = AppFilter()
        filter.isEnabled = true
        filter.add(.mail)
        XCTAssertTrue(filter.allows(.mail))
        XCTAssertFalse(filter.allows(.notes))
    }

    func testUnknownFrontmostAppNeverMatchesAnEnabledFilter() {
        var filter = AppFilter()
        filter.isEnabled = true
        filter.add(.mail)
        XCTAssertFalse(filter.allows(nil))
    }

    func testAppsAreMatchedByBundleIDNotByName() {
        var filter = AppFilter()
        filter.isEnabled = true
        filter.add(.mail)
        XCTAssertTrue(filter.allows(AppIdentity(bundleID: "com.apple.mail", name: "Courrier")))
        XCTAssertFalse(filter.allows(AppIdentity(bundleID: "com.example.other", name: "Mail")))
    }

    func testAddingAnAppTwiceKeepsOneEntry() {
        var filter = AppFilter()
        filter.add(.mail)
        filter.add(.notes)
        filter.add(AppIdentity(bundleID: "com.apple.mail", name: "Courrier"))
        XCTAssertEqual(filter.apps, [.mail, .notes])
    }

    func testRemovingAnAppGoesByBundleIDAndLeavesTheOthers() {
        var filter = AppFilter()
        filter.add(.mail)
        filter.add(.notes)
        filter.remove(AppIdentity(bundleID: "com.apple.mail", name: "Courrier"))
        XCTAssertEqual(filter.apps, [.notes])

        filter.remove(.mail)
        XCTAssertEqual(filter.apps, [.notes], "Removing an app that is not listed changes nothing")
    }

    func testDisablingTheFilterKeepsItsList() {
        var filter = AppFilter()
        filter.isEnabled = true
        filter.add(.mail)
        filter.isEnabled = false
        XCTAssertEqual(filter.apps, [.mail])
    }
}
