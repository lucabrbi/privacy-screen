import XCTest

final class ShieldSettingsTests: XCTestCase {

    // MARK: Switching single modes

    func testEveryLaunchStartsWithEverythingOff() {
        let settings = ShieldSettings()
        XCTAssertTrue(settings.isEverythingOff)
        XCTAssertEqual(settings.activeModes, [])
        XCTAssertFalse(settings.dither.filter.isEnabled)
        XCTAssertFalse(settings.flicker.filter.isEnabled)
        XCTAssertTrue(settings.panelKinds.isEmpty)
    }

    func testModesSwitchIndependently() {
        var settings = ShieldSettings()
        settings.set(.dither, on: true)
        XCTAssertEqual(settings.activeModes, [.dither])

        settings.set(.flicker, on: true)
        XCTAssertEqual(settings.activeModes, [.dither, .flicker])

        settings.set(.dither, on: false)
        XCTAssertEqual(settings.activeModes, [.flicker])
        XCTAssertFalse(settings.isEverythingOff)
    }

    // MARK: Everything off and back on

    func testOffAndBackOnRestoresExactlyTheModesThatWereOn() {
        let combinations: [Set<ShieldMode>] = [[.dither], [.flicker], [.dither, .flicker]]
        for modes in combinations {
            var settings = ShieldSettings(on: modes)

            settings.turnEverythingOff()
            XCTAssertTrue(settings.isEverythingOff)

            settings.turnBackOn()
            XCTAssertEqual(settings.activeModes, modes)
        }
    }

    func testOffAndBackOnKeepsEveryOtherSetting() {
        var settings = ShieldSettings(on: [.dither, .flicker])
        settings.dither.strength = 0.31
        settings.dither.pattern = .rows
        settings.dither.filter.isEnabled = true
        settings.dither.filter.add(.mail)
        settings.flicker.noiseAmplitude = 0.42
        settings.panelKinds[7] = .oled
        let before = settings

        settings.toggleEverything()
        XCTAssertNotEqual(settings, before)
        settings.toggleEverything()
        XCTAssertEqual(settings, before)
    }

    func testThereIsSomethingToTurnBackOnOnlyAfterAModeWasOn() {
        var settings = ShieldSettings()
        XCTAssertFalse(settings.hasBeenOn)
        settings.set(.flicker, on: true)
        settings.turnEverythingOff()
        XCTAssertTrue(settings.hasBeenOn)
    }

    func testTogglingTurnsEverythingOffEvenIfOnlyOneModeIsOn() {
        for mode in ShieldMode.allCases {
            var settings = ShieldSettings(on: [mode])
            settings.toggleEverything()
            XCTAssertTrue(settings.isEverythingOff)
        }
    }

    func testTurningEverythingOffTwiceStillRemembersWhatWasOn() {
        var settings = ShieldSettings(on: [.dither, .flicker])
        settings.turnEverythingOff()
        settings.turnEverythingOff()
        settings.turnBackOn()
        XCTAssertEqual(settings.activeModes, [.dither, .flicker])
    }

    func testTurningBackOnWhileSomethingIsOnChangesNothing() {
        var settings = ShieldSettings(on: [.dither, .flicker])
        settings.set(.flicker, on: false)
        let before = settings
        settings.turnBackOn()
        XCTAssertEqual(settings, before)
    }

    // MARK: With no history

    func testFirstUseOfTheShortcutTurnsOnDitherOnly() {
        var settings = ShieldSettings()
        settings.toggleEverything()
        XCTAssertEqual(settings.activeModes, [.dither])
    }

    func testTurningOffWhenNothingWasEverOnLeavesNoHistory() {
        var settings = ShieldSettings()
        settings.turnEverythingOff()
        XCTAssertEqual(settings, ShieldSettings())
        settings.turnBackOn()
        XCTAssertEqual(settings.activeModes, [.dither])
    }

    /// Tries every sequence of seven steps that never switches flicker on. Its warning has to be accepted first, so
    /// no such sequence may start it.
    func testFlickerNeverStartsUnlessItWasSwitchedOnBefore() {
        let steps: [(inout ShieldSettings) -> Void] = [
            { $0.set(.dither, on: true) },
            { $0.set(.dither, on: false) },
            { $0.set(.flicker, on: false) },
            { $0.toggleEverything() }
        ]
        var reached = [ShieldSettings()]
        for _ in 1...7 {
            reached = reached.flatMap { settings in
                steps.map { step in
                    var next = settings
                    step(&next)
                    XCTAssertFalse(next.flicker.isOn)
                    return next
                }
            }
        }
        XCTAssertEqual(reached.count, 16_384)
    }

    // MARK: After switching modes off by hand

    // Turning back on brings back what was on last, however it was switched off. Someone who only ever used flicker
    // and switched it off in the panel would be puzzled to get the dither pattern instead.

    func testLastModeSwitchedOffByHandComesBack() {
        for mode in ShieldMode.allCases {
            var settings = ShieldSettings(on: [mode])
            settings.set(mode, on: false)
            settings.toggleEverything()
            XCTAssertEqual(settings.activeModes, [mode])
        }
    }

    func testModeDroppedEarlierDoesNotComeBack() {
        var settings = ShieldSettings(on: [.dither, .flicker])
        settings.set(.flicker, on: false)
        settings.set(.dither, on: false)
        settings.toggleEverything()
        XCTAssertEqual(settings.activeModes, [.dither], "Flicker was given up while dither stayed on")
    }

    func testNewerUseReplacesAnOlderMemory() {
        var settings = ShieldSettings(on: [.dither, .flicker])
        settings.turnEverythingOff()
        settings.set(.dither, on: true)
        settings.set(.dither, on: false)
        settings.toggleEverything()
        XCTAssertEqual(settings.activeModes, [.dither])
    }

    func testSwitchingAModeDirectlyIsRememberedToo() {
        var settings = ShieldSettings(on: [.dither, .flicker])
        settings.dither.isOn = false
        settings.flicker.isOn = false
        settings.toggleEverything()
        XCTAssertEqual(settings.activeModes, [.flicker])

        settings.dither.isOn = true
        settings.toggleEverything()
        settings.toggleEverything()
        XCTAssertEqual(settings.activeModes, [.dither, .flicker])
    }

    // MARK: Panel kinds

    func testPanelKindIsGuessedUntilTheUserCorrectsIt() {
        var settings = ShieldSettings()
        let tv = DisplayFacts.sample(id: 7, name: "LG TV")
        XCTAssertEqual(settings.panelKind(for: tv), .fastLCD)

        settings.panelKinds[7] = .oled
        XCTAssertEqual(settings.panelKind(for: tv), .oled)
        XCTAssertEqual(settings.panelKind(for: .sample(id: 8, name: "LG TV")), .fastLCD, "Other displays keep their guess")
    }
}

private extension ShieldSettings {
    init(on modes: Set<ShieldMode>) {
        self.init()
        for mode in modes { set(mode, on: true) }
    }
}
