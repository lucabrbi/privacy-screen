import XCTest

final class DisplayFactsTests: XCTestCase {

    func testBuiltInDisplaysAreTakenForSlowLCDs() {
        for rows in [1964, 2234, nil] {
            XCTAssertEqual(builtIn(nativePixelsHigh: rows).likelyPanelKind, .slowLCD)
        }
    }

    func testOLEDMacBookProsAreRecognizedByTheirPanelSize() {
        XCTAssertEqual(builtIn(nativePixelsHigh: 1986).likelyPanelKind, .oled, "14-inch")
        XCTAssertEqual(builtIn(nativePixelsHigh: 2266).likelyPanelKind, .oled, "16-inch")
    }

    func testThePanelSizeOnlyMattersForBuiltInDisplays() {
        var external = DisplayFacts.sample(name: "Monitor")
        external.nativePixelsHigh = 1986
        XCTAssertEqual(external.likelyPanelKind, .fastLCD)
    }

    func testDisplaysNamedOLEDAreTakenForOLED() {
        for name in ["LG ULTRAGEAR OLED", "Odyssey OLED G8", "27in qd-oled", "Oled Monitor"] {
            XCTAssertEqual(DisplayFacts.sample(name: name).likelyPanelKind, .oled, name)
        }
        XCTAssertEqual(DisplayFacts.sample(name: "Built-in PROLED XDR Display", isBuiltIn: true).likelyPanelKind, .oled)
    }

    func testOtherExternalDisplaysAreTakenForFastLCDs() {
        for name in ["LG ULTRAGEAR", "Studio Display", ""] {
            XCTAssertEqual(DisplayFacts.sample(name: name).likelyPanelKind, .fastLCD, name)
        }
    }

    func testSlowerPanelsGetMoreNoise() {
        XCTAssertGreaterThan(PanelKind.slowLCD.noiseGain, PanelKind.fastLCD.noiseGain)
        XCTAssertGreaterThan(PanelKind.fastLCD.noiseGain, PanelKind.oled.noiseGain)
    }

    private func builtIn(nativePixelsHigh: Int?) -> DisplayFacts {
        var display = DisplayFacts.macBookPro
        display.nativePixelsHigh = nativePixelsHigh
        return display
    }
}
