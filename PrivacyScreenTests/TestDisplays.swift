import Foundation

// Displays used by several tests. This target compiles the Core files itself and has no host app.
extension DisplayFacts {
    static func sample(
        id: UInt32 = 1,
        name: String = "Test display",
        refreshHz: Double = 120,
        pixelsPerInch: Double = 254,
        pixelsPerPoint: Double = 2,
        isBuiltIn: Bool = false,
        isScaled: Bool = false
    ) -> DisplayFacts {
        DisplayFacts(
            id: id,
            name: name,
            refreshHz: refreshHz,
            pixelsPerInch: pixelsPerInch,
            pixelsPerInchIsGuess: false,
            pixelsPerPoint: pixelsPerPoint,
            isBuiltIn: isBuiltIn,
            isScaled: isScaled
        )
    }

    static let macBookPro = sample(name: "Built-in Liquid Retina XDR Display", pixelsPerInch: 254, isBuiltIn: true)
    /// "More Space" on a 14-inch MacBook Pro draws 3600 pixels across a panel that has 3024.
    static let macBookProMoreSpace = sample(
        name: "Built-in Liquid Retina XDR Display",
        pixelsPerInch: 302.4,
        isBuiltIn: true,
        isScaled: true
    )
    static let studioDisplay5K = sample(name: "Studio Display", refreshHz: 60, pixelsPerInch: 218)
    static let monitor4K27 = sample(name: "4K 27-inch", pixelsPerInch: 163)
    static let monitor1440p27 = sample(name: "1440p 27-inch", pixelsPerInch: 109, pixelsPerPoint: 1)
    static let monitor1080p24 = sample(name: "1080p 24-inch", refreshHz: 60, pixelsPerInch: 92, pixelsPerPoint: 1)
    static let monitor4K32 = sample(name: "4K 32-inch", pixelsPerInch: 138)
    static let television4K42 = sample(name: "4K 42-inch", pixelsPerInch: 105)
}

extension AppIdentity {
    static let mail = AppIdentity(bundleID: "com.apple.mail", name: "Mail")
    static let notes = AppIdentity(bundleID: "com.apple.Notes", name: "Notes")
}
