import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor
final class LauncherPanel: NSPanel {
    let model = Palette()
    var openPreferences: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 536, height: 304),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
        title = "Spotlite"
        model.dismiss = { [weak self] in self?.hide() }
        model.resize = { [weak self] height in
            guard let self, self.frame.height != height else { return }
            var box = self.frame
            box.origin.y = box.maxY - height
            box.size.height = height
            self.setFrame(box, display: true)
            self.invalidateShadow()
        }
        let host = NSHostingView(rootView: PaletteView(model: model))
        host.sizingOptions = []
        contentView = host
    }

    func present() {
        model.reset()
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
            let area = screen.visibleFrame
            let top = area.maxY - min(area.height * 0.25, max(0, area.height - 460))
            setFrameTopLeftPoint(NSPoint(x: (area.midX - frame.width / 2).rounded(), y: top.rounded()))
        }
        makeKeyAndOrderFront(nil)
        model.focus(false)
        // On first presentation SwiftUI may attach the search field on the next run-loop turn.
        if !(firstResponder is NSTextView) {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isKeyWindow, !(self.firstResponder is NSTextView) else { return }
                self.model.focus(false)
            }
        }
    }

    func hide() {
        guard isVisible else { return }
        orderOut(nil)
        model.reset()
    }

    override func resignKey() {
        super.resignKey()
        hide()
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, (firstResponder as? NSTextView)?.hasMarkedText() != true {
            if event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
               event.charactersIgnoringModifiers == "," {
                openPreferences?()
                return
            }
            if model.handle(event) { return }
            if event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
               let editor = firstResponder as? NSTextView {
                switch event.charactersIgnoringModifiers {
                case "a": editor.selectAll(nil); return
                case "x": editor.cut(nil); return
                case "v": editor.pasteAsPlainText(nil); return
                case "c": editor.copy(nil); return
                case "z": editor.undoManager?.undo(); return
                default: break
                }
            }
        }
        super.sendEvent(event)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let shortcuts = ShortcutManager()
    private lazy var panel: LauncherPanel = {
        let panel = LauncherPanel()
        panel.openPreferences = { [weak self] in self?.showPreferences() }
        return panel
    }()
    private lazy var preferences = PreferencesWindow(shortcuts: shortcuts) { [weak self] in
        self?.showPalette()
    }

    static func launchedAtLogin(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem ||
               event.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem) != nil
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let login = Self.launchedAtLogin(NSAppleEventManager.shared().currentAppleEvent)
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async {
                (NSApp.delegate as? AppDelegate)?.togglePalette()
            }
            return noErr
        }, 1, &type, nil, nil)
        if installed == noErr { shortcuts.start() }
        else {
            let alert = NSAlert()
            alert.messageText = "Spotlite couldn’t start the global shortcut."
            alert.informativeText = "Quit and reopen Spotlite to try again."
            alert.runModal()
        }
        if ProcessInfo.processInfo.arguments.contains("--show") { showPalette() }
        else if !login || !shortcuts.active { showPreferences() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPreferences()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    private func showPreferences() {
        panel.hide()
        preferences.present()
    }

    private func showPalette() {
        if preferences.isVisible { preferences.close() }
        panel.present()
    }

    private func togglePalette() {
        if shortcuts.recording { shortcuts.cancelRecording() }
        else if panel.isVisible { panel.hide() }
        else { showPalette() }
    }
}

@main
struct SpotliteApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        if let id = Bundle.main.bundleIdentifier,
           let running = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: {
               $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
           }) {
            if let url = running.bundleURL { NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
            return
        }
        let delegate = AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
