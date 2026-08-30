#if os(macOS)
    import AppKit
    import LLMChatKit
    import SwiftUI

    // MARK: - Settings Child Window

    /// Borderless-chrome child window hosting the settings shell — sized slightly
    /// smaller than the main window and centered over it (no popover arrow nub).
    @MainActor
    final class SettingsWindowController {
        static let shared = SettingsWindowController()

        private var window: NSWindow?

        func toggle(parent: NSWindow?, appState: AppState) {
            if let window, window.isVisible {
                window.orderOut(nil)
                return
            }

            let controller = NSHostingController(
                rootView: AppSettingsView(onClose: { [weak self] in
                    self?.window?.performClose(nil)
                })
                .environment(appState)
            )

            let window = NSWindow(contentViewController: controller)
            window.styleMask = [.titled, .closable]
            window.styleMask.insert(.fullSizeContentView)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.title = "Settings"
            window.isReleasedWhenClosed = false
            window.level = .floating

            if let parent {
                let size = NSSize(
                    width: max(720, parent.frame.width * 0.85),
                    height: max(560, parent.frame.height * 0.92)
                )
                window.setContentSize(size)
                window.setFrameOrigin(NSPoint(
                    x: parent.frame.midX - size.width / 2,
                    y: parent.frame.midY - size.height / 2
                ))
            } else {
                window.center()
            }

            window.makeKeyAndOrderFront(nil)
            self.window = window
        }
    }

#endif
