import XCTest

/// The expected numbers were worked out separately from the code, for a viewer 50 cm away.
final class ViewingOpticsTests: XCTestCase {

    private struct Example {
        let display: DisplayFacts
        let pattern: DitherPattern
        let cell: Int
        let cyclesPerDegree: Double
    }

    /// What asking for 26 cycles per degree gives on real displays.
    private let examples = [
        Example(display: .macBookPro, pattern: .checkerboard, cell: 2, cyclesPerDegree: 30.854),
        Example(display: .macBookPro, pattern: .columns, cell: 2, cyclesPerDegree: 21.817),
        Example(display: .macBookProMoreSpace, pattern: .checkerboard, cell: 3, cyclesPerDegree: 24.489),
        Example(display: .macBookProMoreSpace, pattern: .rows, cell: 2, cyclesPerDegree: 25.974),
        Example(display: .studioDisplay5K, pattern: .checkerboard, cell: 2, cyclesPerDegree: 26.481),
        Example(display: .studioDisplay5K, pattern: .columns, cell: 1, cyclesPerDegree: 37.450),
        Example(display: .monitor4K27, pattern: .checkerboard, cell: 2, cyclesPerDegree: 19.800),
        Example(display: .monitor4K27, pattern: .rows, cell: 1, cyclesPerDegree: 28.002),
        Example(display: .monitor1440p27, pattern: .checkerboard, cell: 1, cyclesPerDegree: 26.481),
        Example(display: .monitor1440p27, pattern: .columns, cell: 1, cyclesPerDegree: 18.725),
        Example(display: .monitor1080p24, pattern: .checkerboard, cell: 1, cyclesPerDegree: 22.351),
        Example(display: .monitor1080p24, pattern: .rows, cell: 1, cyclesPerDegree: 15.805)
    ]

    /// From a large TV to a denser panel than any Mac has.
    private let densities = [60.0, 92, 109, 163, 218, 254, 302.4, 600]

    func testPixelsPerDegreeOnRealDisplays() {
        let expected = [254: 87.269, 218: 74.900, 163: 56.003, 109: 37.450, 92: 31.609]
        for (density, pixels) in expected {
            let result = ViewingOptics.pixelsPerDegree(pixelsPerInch: Double(density), distanceCM: 50)
            XCTAssertEqual(result, pixels, accuracy: 0.001, "\(density) ppi")
        }
    }

    func testTheSamePatternLooksTwiceAsFineFromTwiceAsFar() {
        let near = ViewingOptics.pixelsPerDegree(pixelsPerInch: 254, distanceCM: 50)
        let far = ViewingOptics.pixelsPerDegree(pixelsPerInch: 254, distanceCM: 100)
        XCTAssertEqual(far, near * 2, accuracy: 0.001)
    }

    func testCellSizesOnRealDisplays() {
        for example in examples {
            let cell = ViewingOptics.cellPixels(
                cyclesPerDegree: 26,
                pattern: example.pattern,
                display: example.display
            )
            XCTAssertEqual(cell, example.cell, "\(example.display.name), \(example.pattern)")
        }
    }

    func testReportedFinenessIsWhatTheRoundedCellReallyGives() {
        for example in examples {
            let real = ViewingOptics.cyclesPerDegree(
                cellPixels: example.cell,
                pattern: example.pattern,
                display: example.display
            )
            XCTAssertEqual(
                real,
                example.cyclesPerDegree,
                accuracy: 0.001,
                "\(example.display.name), \(example.pattern)"
            )
        }
    }

    func testCheckerboardIsFinerThanStripesWithTheSameCells() {
        let checkerboard = ViewingOptics.cyclesPerDegree(cellPixels: 2, pattern: .checkerboard, display: .macBookPro)
        let stripes = ViewingOptics.cyclesPerDegree(cellPixels: 2, pattern: .columns, display: .macBookPro)
        XCTAssertEqual(checkerboard / stripes, 2.0.squareRoot(), accuracy: 0.000_001)
        XCTAssertEqual(
            ViewingOptics.cyclesPerDegree(cellPixels: 2, pattern: .rows, display: .macBookPro),
            stripes
        )
    }

    func testCellsAreNeverSmallerThanTheDisplayCanShow() {
        for density in densities {
            for pattern in DitherPattern.allCases {
                for wanted in stride(from: 8.0, through: 60, by: 0.5) {
                    let native = ViewingOptics.cellPixels(
                        cyclesPerDegree: wanted,
                        pattern: pattern,
                        display: .sample(pixelsPerInch: density)
                    )
                    let scaled = ViewingOptics.cellPixels(
                        cyclesPerDegree: wanted,
                        pattern: pattern,
                        display: .sample(pixelsPerInch: density, isScaled: true)
                    )
                    XCTAssertGreaterThanOrEqual(native, 1)
                    XCTAssertEqual(scaled, max(2, native), "Scaling only rules out one-pixel cells")
                }
            }
        }
    }

    func testCellsAreTheNearestWholeSize() {
        for pattern in DitherPattern.allCases {
            for cell in 2...12 {
                let exact = ViewingOptics.cyclesPerDegree(cellPixels: cell, pattern: pattern, display: .macBookPro)
                for wantedCell in [Double(cell) - 0.49, Double(cell), Double(cell) + 0.49] {
                    let result = ViewingOptics.cellPixels(
                        cyclesPerDegree: exact * Double(cell) / wantedCell,
                        pattern: pattern,
                        display: .macBookPro
                    )
                    XCTAssertEqual(result, cell, "A cell of \(wantedCell) pixels, \(pattern)")
                }
            }
        }
    }

    func testAskingForAFinerPatternNeverMakesTheCellsLarger() {
        for density in densities {
            let cells = stride(from: 8.0, through: 60, by: 0.5).map { wanted in
                ViewingOptics.cellPixels(
                    cyclesPerDegree: wanted,
                    pattern: .checkerboard,
                    display: .sample(pixelsPerInch: density)
                )
            }
            XCTAssertEqual(cells, cells.sorted(by: >), "\(density) ppi")
        }
    }

    func testUnusableNumbersGiveTheSmallestCellInsteadOfACrash() {
        for wanted in [0, -5, Double.nan, .infinity] {
            XCTAssertEqual(
                ViewingOptics.cellPixels(cyclesPerDegree: wanted, pattern: .checkerboard, display: .macBookPro),
                1
            )
        }
        for density in [0, -100, Double.nan, .infinity] {
            XCTAssertEqual(
                ViewingOptics.cellPixels(
                    cyclesPerDegree: 26,
                    pattern: .columns,
                    display: .sample(pixelsPerInch: density, isScaled: true)
                ),
                2
            )
        }
    }

    func testWholePixelsRoundsToTheNearestAndKeepsTheMinimum() {
        XCTAssertEqual(ViewingOptics.wholePixels(5.0, atLeast: 1), 5)
        XCTAssertEqual(ViewingOptics.wholePixels(4.4, atLeast: 1), 4)
        XCTAssertEqual(ViewingOptics.wholePixels(2.5, atLeast: 1), 3)
        XCTAssertEqual(ViewingOptics.wholePixels(0.2, atLeast: 1), 1)
        XCTAssertEqual(ViewingOptics.wholePixels(1.2, atLeast: 2), 2)
        XCTAssertEqual(ViewingOptics.wholePixels(.nan, atLeast: 1), 1)
        XCTAssertEqual(ViewingOptics.wholePixels(1e30, atLeast: 1), 1)
    }
}
