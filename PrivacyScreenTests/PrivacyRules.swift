import Foundation

/// An API the app must not use, and a line of code that proves the pattern finds it.
struct ForbiddenAPI: Sendable {
    let purpose: String
    let pattern: String
    let example: String
}

/// What the app promises never to do, written as patterns to look for in its source.
///
/// This catches a mistake while the app is being changed. It is not what keeps the promise while the app runs:
/// `RuntimeLock` does that, by having the system refuse network access and disk writes.
enum PrivacyRules {

    static let forbidden = networking + writingFiles + preferences + logging + watchingInput + screenCapture
        + cameraAndMicrophone + accessibility + webViews + otherPermissions + otherPrograms

    /// The only modules the app may import. Some of them still contain forbidden APIs, which is why the patterns are
    /// needed as well.
    static let allowedImports: Set = [
        "AppKit", "Carbon.HIToolbox", "Foundation", "IOKit.graphics", "MediaAccessibility", "Metal", "Observation",
        "QuartzCore", "SwiftUI"
    ]

    /// The runtime lock proves that it works by trying what it should block. Only this file may make only these calls.
    static let exemptions: [String: Set<String>] = [
        "App/SandboxLock.c": ["socket(", "mkstemp("]
    ]

    private static let networking = apis("networking", [
        (#"\b(NS)?URL(Session|Request|Connection|Download|Protocol)\w*"#, "URLSession.shared.dataTask(with: url)"),
        (#"\bNW[A-Z]\w+|\bnw_\w+"#, "NWConnection(host: host, port: 443, using: .tls)"),
        (#"\bCF(Socket|HTTP|Network|Host|NetService|StreamCreatePair)\w*"#, "CFSocketCreate(nil, 0, 0, 0, 0, nil, nil)"),
        (#"\b(socket|socketpair|getaddrinfo|gethostbyname|sendto)\s*\("#, "socket(AF_INET, SOCK_STREAM, 0)"),
        (#"\bgetStreamsToHost"#, "Stream.getStreamsToHost(withName: name, port: 80, inputStream: nil, outputStream: nil)"),
        (#"\b(NS)?NetService\w*"#, "NetService(domain: domain, type: type, name: name)"),
        (#"\b(CKContainer|MCSession|DNSService\w+)\b"#, "CKContainer.default()"),
        (#"\b(NS)?Host\s*[.(]"#, "Host.current().names"),
        (#"(?i)\b\w*url\.(lines|resourceBytes)\b"#, "for try await line in url.lines"),
        (#"\bAsyncImage\b"#, "AsyncImage(url: url)"),
        (#"\bNSUserActivity\b|\.userActivity\s*\("#, "NSUserActivity(activityType: type)"),
        // These also accept web addresses, and the app has no files of its own to read.
        (#"\b(NS)?(Data|String|Image|XMLParser)\s*\(\s*contentsOf"#, "Data(contentsOf: url)"),
        // Property lists name Apple's document type by its address, without ever loading it.
        (#"\bhttps?://(?!www\.apple\.com/DTDs/)"#, #"URL(string: "https://example.com")"#),
        (#"\bNSAppTransportSecurity\b|\bcom\.apple\.security\.network\b"#, "<key>NSAppTransportSecurity</key>")
    ])

    private static let writingFiles = apis("writing files", [
        (#"\bFileManager\b"#, "FileManager.default.createFile(atPath: path, contents: data)"),
        (#"\bFileHandle\b"#, "FileHandle(forWritingAtPath: path)"),
        (#"\bOutputStream\b"#, "OutputStream(toFileAtPath: path, append: true)"),
        (#"\.write\s*\(\s*to"#, "try data.write(to: url)"),
        (#"\b(fopen|freopen|fdopen|fwrite|creat|mkdir|mkstemps?)\s*\("#, #"fopen(path, "w")"#),
        (#"\bO_(WRONLY|RDWR|CREAT|APPEND|TRUNC)\b"#, "open(path, O_CREAT)"),
        (#"\bNS(Open|Save)Panel\b"#, "NSSavePanel().runModal()"),
        (#"\bfile(Exporter|Importer|Mover)\b"#, ".fileExporter(isPresented: $isPresented, document: document)"),
        (#"\bNSDocument\w*"#, "final class Document: NSDocument"),
        (#"\bNSKeyedArchiver\b"#, "NSKeyedArchiver.archivedData(withRootObject: object, requiringSecureCoding: true)"),
        (#"\bNSPersistent\w+|\bModelContainer\b"#, "NSPersistentContainer(name: name)"),
        (#"\bMTL(CaptureManager|BinaryArchive)\w*"#, "MTLCaptureManager.shared().startCapture(with: descriptor)"),
        (#"\bmakeBinaryArchive\b"#, "device.makeBinaryArchive(descriptor: descriptor)")
    ])

    private static let preferences = apis("saving preferences", [
        (#"UserDefaults\b"#, "UserDefaults.standard.set(true, forKey: key)"),
        (#"\bCFPreferences\w+"#, "CFPreferencesSetAppValue(key, value, kCFPreferencesCurrentApplication)"),
        (#"\bAppStorage\b"#, #"@AppStorage("strength") var strength = 0.5"#),
        (#"\bSceneStorage\b"#, #"@SceneStorage("tab") var tab = 0"#),
        (#"\bNSUbiquitousKeyValueStore\b"#, "NSUbiquitousKeyValueStore.default"),
        (#"\bSecItem(Add|Update)\b"#, "SecItemAdd(query, nil)"),
        // An empty name or nil switches autosaving off, which is fine.
        (#"\b\w*[aA]utosaveName\s*[=(]\s*(?!nil\b|"")"#, #"window.setFrameAutosaveName("Panel")"#),
        (#"\bisRestorable\s*=\s*true\b"#, "window.isRestorable = true"),
        (#"\brestorationClass\b|\bNSWindowRestoration\b"#, "window.restorationClass = Restorer.self"),
        (#"\b(encode|invalidate)RestorableState\b"#, "invalidateRestorableState()")
    ])

    private static let logging = apis("logging", [
        (#"\bNSLogv?\b"#, #"NSLog("%@", name)"#),
        (#"\bos_(log|signpost)\w*"#, #"os_log("started")"#),
        (#"\bOS(Log|Signposter)\w*"#, "OSLog(subsystem: subsystem, category: category)"),
        (#"\bLogger\b"#, "Logger(subsystem: subsystem, category: category)"),
        (#"\b(print|debugPrint|dump|_printChanges)\s*\("#, "print(value)"),
        (#"\b(printf|fprintf|vfprintf|puts|fputs|perror|v?syslog)\s*\("#, #"fprintf(stderr, "failed")"#)
    ])

    private static let watchingInput = apis("watching input", [
        // Covers event taps and reading or posting events. The one shortcut uses RegisterEventHotKey instead.
        (#"\bCGEvent\w*"#, "CGEvent.tapCreate(tap: tap, place: place, options: options, eventsOfInterest: mask)"),
        (#"\baddGlobalMonitorForEvents\b"#, "NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: handler)"),
        (#"\bGetEventMonitorTarget\b"#, "InstallEventHandler(GetEventMonitorTarget(), handler, 1, &type, nil, nil)"),
        (#"\bIOHID\w+"#, "IOHIDManagerCreate(kCFAllocatorDefault, 0)"),
        (#"\bGetKeys\s*\("#, "GetKeys(&keys)"),
        (#"\bNSEvent\.(mouseLocation|modifierFlags|pressedMouseButtons)\b"#, "NSEvent.modifierFlags.contains(.shift)")
    ])

    private static let screenCapture = apis("screen capture", [
        (#"\bSC(Stream|ShareableContent|Screenshot|Content)\w*"#, "SCShareableContent.current"),
        (#"\bCGDisplay(CreateImage|Stream)\w*"#, "CGDisplayCreateImage(displayID)"),
        (#"\bCGWindowList\w+"#, "CGWindowListCreateImage(.null, .optionAll, 0, [])"),
        (#"\bRPScreenRecorder\b"#, "RPScreenRecorder.shared()"),
        (#"\bscreencapture\b"#, #"["/usr/sbin/screencapture"]"#)
    ])

    private static let cameraAndMicrophone = apis("camera or microphone", [
        (#"\bAV(Capture|Audio)\w+"#, "AVCaptureDevice.default(for: .video)"),
        (#"\bAudio(Unit|Queue|Object|Device)\w*"#, "AudioQueueStart(queue, nil)"),
        (#"\bCMIO\w+"#, "CMIOObjectGetPropertyData(object, &address, 0, nil, size, &used, &value)"),
        (#"\bcom\.apple\.security\.device\."#, "<key>com.apple.security.device.camera</key>")
    ])

    private static let accessibility = apis("the accessibility API", [
        // Labels for VoiceOver are fine. These functions read or control other apps.
        (#"\bk?AX[A-Z]\w+"#, "AXIsProcessTrusted()")
    ])

    private static let webViews = apis("web views", [
        (#"\bWK[A-Z]\w+"#, "WKWebView(frame: .zero)"),
        (#"\bWeb(View|Page)\b"#, "WebView(url: url)"),
        (#"\bSFSafari\w+"#, "SFSafariApplication.openWindow(with: url)")
    ])

    private static let otherPermissions = apis("something macOS asks permission for", [
        (#"\bUN(UserNotification|Notification|MutableNotification)\w*"#, "UNUserNotificationCenter.current()"),
        (#"\bNSAppleScript\b|\bOSAScript\b"#, "NSAppleScript(source: source)"),
        (#"\b(CLLocationManager|CBCentralManager|EKEventStore|CNContactStore|PHPhotoLibrary)\b"#, "CLLocationManager()"),
        (#"\bSM(AppService|LoginItemSetEnabled)\b"#, "SMAppService.mainApp.register()"),
        (#"\bNSPasteboard\b"#, "NSPasteboard.general.string(forType: .string)"),
        (#"\b\w+UsageDescription\b"#, "<key>NSCameraUsageDescription</key>")
    ])

    private static let otherPrograms = apis("starting other programs", [
        (#"\bProcess\s*\(|\bNSTask\b"#, "Process().run()"),
        (#"\bProcess\.run\b"#, "Process.run(url, arguments: [])"),
        (#"\b(posix_spawnp?|popen|execvp?|execve|fork)\s*\("#, #"popen("curl", "r")"#),
        (#"(?<!\.)\bsystem\s*\("#, #"system("curl")"#)
    ])

    private static func apis(_ purpose: String, _ list: [(pattern: String, example: String)]) -> [ForbiddenAPI] {
        list.map { ForbiddenAPI(purpose: purpose, pattern: $0.pattern, example: $0.example) }
    }
}
