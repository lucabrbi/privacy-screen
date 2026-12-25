import AppKit

/// Shows short notes at the top of a display, above the overlay. They let clicks through and go away by themselves.
///
/// Notifications of macOS would need the user's permission, and macOS would keep them in a list.
@MainActor
final class NoticePresenter {

    private struct Notice {
        let message: String
        let window: NSWindow
        let timer: Timer
    }

    /// The width of a comfortable line of text, in points.
    private static let textWidth: CGFloat = 360

    /// Distance to the menu bar, in points.
    private static let margin: CGFloat = 16

    /// What is on screen now, by display. A newer notice replaces the one before it.
    private var notices: [CGDirectDisplayID: Notice] = [:]

    init() {}

    /// Without a display ID, or if that display is gone, the notice appears on the main screen.
    func show(_ message: String, on displayID: UInt32?) {
        let wanted = NSScreen.screens.first { $0.displayID == displayID }
        guard let screen = wanted ?? NSScreen.main ?? NSScreen.screens.first, let id = screen.displayID else { return }
        // The same words can appear on several displays at once, but hearing them once is enough.
        let isNews = !notices.values.contains { $0.message == message }
        remove(from: id)
        let window = Self.makeWindow(message, on: screen)
        let timer = Timer(timeInterval: Self.readingTime(of: message), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.fadeOut(on: id) }
        }
        // In the common modes the timer also fires while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        notices[id] = Notice(message: message, window: window, timer: timer)
        window.orderFrontRegardless()
        if isNews { speak(message) }
    }

    /// An unhurried reader takes about a third of a second per word, after a moment to notice that something appeared.
    private static func readingTime(of message: String) -> TimeInterval {
        3 + Double(message.split(separator: " ").count) / 3
    }

    // MARK: Going away

    private func remove(from id: CGDirectDisplayID) {
        guard let notice = notices.removeValue(forKey: id) else { return }
        notice.timer.invalidate()
        notice.window.close()
    }

    private func fadeOut(on id: CGDirectDisplayID) {
        guard let window = notices.removeValue(forKey: id)?.window else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            window.animator().alphaValue = 0
        } completionHandler: {
            MainActor.assumeIsolated { window.close() }
        }
    }

    // MARK: VoiceOver

    private func speak(_ message: String) {
        NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested, userInfo: [
            .announcement: message,
            .priority: NSAccessibilityPriorityLevel.high.rawValue
        ])
    }

    // MARK: Looks

    private static func makeWindow(_ message: String, on screen: NSScreen) -> NSWindow {
        let content = makeContent(message)
        let size = content.fittingSize
        // The visible frame leaves out the menu bar and the notch.
        let area = screen.visibleFrame
        let origin = NSPoint(x: (area.midX - size.width / 2).rounded(), y: area.maxY - margin - size.height)
        let window = OverlayWindow(frame: NSRect(origin: origin, size: size))
        window.contentView = content
        window.level = NSWindow.Level(rawValue: window.level.rawValue + 1)
        window.hasShadow = true
        return window
    }

    /// A solid panel in the system's own colors, so that the text stays readable in light and dark and over any effect.
    private static func makeContent(_ message: String) -> NSView {
        // The app has no Dock icon and often no window, so the notice has to say who is speaking.
        let title = NSTextField(labelWithString: "Privacy Screen")
        title.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        let text = NSTextField(wrappingLabelWithString: message)
        text.preferredMaxLayoutWidth = textWidth

        let stack = NSStackView(views: [title, text])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false

        let panel = NSBox()
        panel.boxType = .custom
        panel.cornerRadius = 10
        panel.fillColor = .windowBackgroundColor
        panel.borderColor = .separatorColor
        panel.contentViewMargins = .zero
        panel.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: panel.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -12),
            stack.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16)
        ])
        return panel
    }
}
