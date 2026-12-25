import XCTest

/// Reads the app's own source files and fails if one of them uses an API that could break the app's promises:
/// nothing leaves this Mac, nothing is saved, and nothing watches the user or needs a permission.
final class PrivacyRulesTests: XCTestCase {

    // MARK: The app itself

    func testTheAppUsesNoForbiddenAPI() throws {
        for path in try sourcePaths() {
            for violation in try SourceScan.violations(in: try source(of: path), path: path) {
                XCTFail("\(violation)")
            }
        }
    }

    func testTheAppImportsOnlyWhatItNeeds() throws {
        for path in try sourcePaths() where path.hasSuffix(".swift") {
            for module in try SourceScan.imports(in: try source(of: path)) {
                XCTAssertTrue(PrivacyRules.allowedImports.contains(module), "\(path) imports \(module)")
            }
        }
    }

    /// An exemption that is no longer used would be a gap in the rules.
    func testEveryExemptionIsStillNeeded() throws {
        for (path, calls) in PrivacyRules.exemptions {
            let code = try SourceScan.withoutComments(try source(of: path))
            for call in calls {
                XCTAssertTrue(code.contains(call), "\(path) no longer uses \(call)")
            }
        }
    }

    /// Without this, a moved folder or a missing permission would let the other tests pass without reading anything.
    func testTheScanFindsTheApp() throws {
        let paths = try sourcePaths()
        for expected in ["App/ShieldModel.swift", "Core/Tuning.swift", "Overlay/Shaders.metal"] {
            XCTAssertTrue(paths.contains(expected), "No \(expected) in \(appFolder.path)")
        }
    }

    // MARK: The lock

    /// Whatever ran before the lock could still write and connect.
    func testTheLockIsTheFirstThingThatHappens() throws {
        let code = try SourceScan.withoutComments(try source(of: "App/main.swift"))
        let statements = code.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("import ") }
        XCTAssertEqual(statements.first, "let lock = RuntimeLock.engage()")
        XCTAssertTrue(statements.contains("guard lock.isEngaged else {"), "The app must not run without the lock")
    }

    func testTheLockIsAppliedAndThenTried() throws {
        let code = try SourceScan.withoutComments(try source(of: "App/RuntimeLock.swift"))
        for call in ["SandboxLockApply()", "SandboxLockRefusesConnections()", "SandboxLockRefusesFiles()"] {
            XCTAssertTrue(code.contains(call), "\(call) is gone")
        }
    }

    func testBothSetsOfRulesBlockTheNetworkAndTheDisk() throws {
        let code = try SourceScan.withoutComments(try source(of: "App/SandboxLock.c"))
        for name in ["lockRules[] =", "essentialRules[] ="] {
            let start = try XCTUnwrap(code.range(of: name), "No \(name)")
            let rules = code[start.upperBound...].prefix { $0 != ";" }
            for what in ["network*", "file-write*", "user-preference-write", "process-fork"] {
                XCTAssertTrue(
                    rules.contains("DENY(\"\(what)") || rules.contains("(deny \(what)"),
                    "\(name) no longer blocks \(what)"
                )
            }
            XCTAssertEqual(rules.components(separatedBy: "(allow ").count - 1, 1, "Only the default may be allowed")
        }
        XCTAssertTrue(code.contains(
            #"ALLOW_HARMLESS_DEVICES "(allow file-write* (literal \"/dev/null\") (literal \"/dev/dtracehelper\"))""#
        ))
        XCTAssertTrue(code.contains("setrlimit(RLIMIT_FSIZE, &nothing)"))
    }

    // MARK: The scan

    func testEveryPatternFindsItsExample() throws {
        for api in PrivacyRules.forbidden {
            let source = "import AppKit\n\(api.example)\n"
            let found = try SourceScan.violations(in: source, path: "App/Example.swift")
            XCTAssertTrue(
                found.contains { $0.purpose == api.purpose && $0.line == 2 },
                "\(api.pattern) misses \(api.example)"
            )
        }
    }

    func testOrdinaryCodeIsNotReported() throws {
        let source = #"""
            import Carbon.HIToolbox
            RegisterEventHotKey(keyCode, modifiers, id, GetApplicationEventTarget(), 0, &hotKey)
            NSWorkspace.shared.frontmostApplication?.bundleIdentifier
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { $0 }
            ProcessInfo.processInfo.isLowPowerModeEnabled
            CGDisplayCopyDisplayMode(displayID)?.refreshRate
            window.sharingType = .readOnly
            window.isRestorable = false
            window.setFrameAutosaveName("")
            displayLink.add(to: runLoop, forMode: .common)
            Text(name).font(.system(size: 11)).accessibilityLabel("Strength")
            apps.append(contentsOf: others)
            URL(string: "x-apple.systempreferences:com.apple.preference.battery")
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            """#
        XCTAssertEqual(try SourceScan.violations(in: source, path: "App/Example.swift"), [])
    }

    func testViolationsNameTheFileAndTheLine() throws {
        let source = "/* two\n lines */\nlet a = 1 // one\nlet session = URLSession.shared\n"
        let found = try SourceScan.violations(in: source, path: "UI/Example.swift")
        XCTAssertEqual(
            found,
            [Violation(path: "UI/Example.swift", line: 4, text: "URLSession", purpose: "networking")]
        )
    }

    func testExemptionsCoverOnlyTheNamedCallsInTheNamedFile() throws {
        let source = "int probe = socket(AF_INET, SOCK_STREAM, 0); getaddrinfo(name, 0, 0, &list);"
        XCTAssertEqual(
            try SourceScan.violations(in: source, path: "App/SandboxLock.c").map(\.text),
            ["getaddrinfo("]
        )
        XCTAssertEqual(
            try SourceScan.violations(in: source, path: "App/Other.c").map(\.text),
            ["socket(", "getaddrinfo("]
        )
    }

    func testImportsAreFoundInEveryForm() throws {
        let source = """
            import AppKit
            import Carbon.HIToolbox // for the shortcut
            @preconcurrency import Metal
            internal import Network
            // import Network
              import struct Foundation.URL
            let important = 1
            """
        XCTAssertEqual(
            try SourceScan.imports(in: source),
            ["AppKit", "Carbon.HIToolbox", "Metal", "Network", "Foundation.URL"]
        )
    }

    // MARK: Comments and strings

    func testCommentsMayNameForbiddenAPIs() throws {
        for source in [
            "// Never uses UserDefaults.",
            "    // Nothing like \"UserDefaults\" here, see https://example.com",
            "let a = 1 // Not a URLSession, don't worry",
            "/// `print(` is not allowed either.\nlet a = 1",
            "/*\n NSLog(\"%@\", name)\n*/ let a = 1",
            "let a = 1 /* FileManager */ + 2 /* UserDefaults */"
        ] {
            XCTAssertEqual(try SourceScan.violations(in: source, path: "App/Example.swift"), [], source)
        }
    }

    func testNothingButACommentHidesCode() throws {
        for source in [
            "// a comment\nUserDefaults.standard",
            "/* a comment */ UserDefaults.standard",
            "/* one */ UserDefaults.standard /* two */",
            "/* one\n two */ UserDefaults.standard",
            #"let a = "//"; UserDefaults.standard"#,
            #"let a = "/*"; UserDefaults.standard; let b = "*/""#,
            #"let a = "\"//"; UserDefaults.standard"#,
            ##"let a = #"""//"#; UserDefaults.standard"##,
            #"let a = "\(name(of("b // c")) + "/*")"; UserDefaults.standard; let b = "*/""#,
            #"let a = URL(string: "x-apple://a"); UserDefaults.standard"#,
            #"char a = '"'; char *b = "//"; UserDefaults"#,
            "let a = \"\"\"\n    // \\(UserDefaults.standard)\n    \"\"\"",
            "<string>x://UserDefaults</string>"
        ] {
            let found = try SourceScan.violations(in: source, path: "App/Example.swift")
            XCTAssertEqual(found.map(\.text), ["UserDefaults"], source)
        }
    }

    func testAPIsNamedInStringsAreReported() throws {
        let source = #"NSClassFromString("NSUserDefaults")"#
        let found = try SourceScan.violations(in: source, path: "App/Example.swift")
        XCTAssertEqual(found.map(\.purpose), ["saving preferences"])
    }

    // MARK: Reading the source

    private let appFolder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("PrivacyScreen")

    private func source(of path: String) throws -> String {
        try String(contentsOf: appFolder.appendingPathComponent(path), encoding: .utf8)
    }

    /// Every file in the app's source folder except pictures and hidden files, relative to that folder.
    private func sourcePaths() throws -> [String] {
        let pictures: Set = ["png", "icns", "pdf"]
        return try FileManager.default.subpathsOfDirectory(atPath: appFolder.path).filter { path in
            let file = appFolder.appendingPathComponent(path)
            var isFolder: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: file.path, isDirectory: &isFolder)
            return exists && !isFolder.boolValue
                && !file.lastPathComponent.hasPrefix(".")
                && !pictures.contains(file.pathExtension)
        }
    }
}
