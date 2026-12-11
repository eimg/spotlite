import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class PreferencesWindow: NSWindow {
    private let shortcuts: ShortcutManager

    init(shortcuts: ShortcutManager, openPalette: @escaping () -> Void) {
        self.shortcuts = shortcuts
        super.init(contentRect: .init(x: 0, y: 0, width: 402, height: 255),
                   styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        title = "Spotlite"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        isRestorable = false
        collectionBehavior = [.moveToActiveSpace]
        let root = PreferencesView(shortcuts: shortcuts, openPalette: openPalette)
        let host = NSHostingView(rootView: root)
        contentView = host
        setContentSize(host.intrinsicContentSize)
        center()
    }

    func present() {
        shortcuts.cancelRecording()
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
    }

    override func resignKey() {
        shortcuts.cancelRecording()
        super.resignKey()
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            if shortcuts.recording { shortcuts.record(event); return }
            if event.modifierFlags.intersection([.option, .command, .shift, .control]) == .command {
                switch event.charactersIgnoringModifiers {
                case "w": performClose(nil); return
                case "q": NSApp.terminate(nil); return
                default: break
                }
            }
            if event.keyCode == 53 { performClose(nil); return }
        }
        super.sendEvent(event)
    }
}

private struct PreferencesView: View {
    @ObservedObject var shortcuts: ShortcutManager
    let openPalette: () -> Void
    @State private var status = SMAppService.mainApp.status
    @State private var loginError: String?

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Spotlite").font(.system(size: 20, weight: .semibold))
                    Text("Preferences").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
            }
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    icon("keyboard", color: .blue)
                    Text("Palette shortcut")
                    Spacer()
                    if shortcuts.shortcut != .standard && !shortcuts.recording {
                        Button { shortcuts.assign(.standard) } label: {
                            Image(systemName: "arrow.counterclockwise")
                        }.buttonStyle(.borderless).help("Restore ⌥ Space")
                        .accessibilityLabel("Restore Option Space")
                    }
                    Button { shortcuts.toggleRecording() } label: {
                        Text(shortcuts.recording ? "Press keys…" : shortcuts.shortcut.label)
                            .font(.system(size: 13, weight: .medium))
                            .frame(minWidth: 82)
                    }
                    .controlSize(.large)
                    .help(shortcuts.recording ? "Press Escape to cancel" : "Record a shortcut")
                    .accessibilityLabel("Change palette shortcut")
                    .accessibilityValue(shortcuts.shortcut.label)
                }.frame(height: 52)
                Divider().padding(.leading, 35)
                HStack(spacing: 10) {
                    icon("power", color: .purple)
                    Text("Start at login")
                    Spacer()
                    Toggle("Start at login", isOn: Binding(get: { status == .enabled }, set: setLogin))
                        .labelsHidden().toggleStyle(.switch)
                }.frame(height: 52)
            }
            .padding(.horizontal, 13)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)))
            if let message = shortcuts.warning ?? loginError {
                Text(message).font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            } else if shortcuts.recording {
                Text("Include ⌘, ⌥ or ⌃. Press Esc to cancel.").font(.callout).foregroundStyle(.secondary)
            } else if status == .requiresApproval {
                Button("Allow Spotlite in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    .buttonStyle(.link)
            }
            HStack {
                Button("Quit Spotlite") { NSApp.terminate(nil) }.buttonStyle(.borderless).foregroundStyle(.secondary)
                Spacer()
                Button("Open Palette", action: openPalette).buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 22).padding(.top, 30).padding(.bottom, 20)
        .frame(width: 408)
        .fixedSize()
        .background(Color(nsColor: .windowBackgroundColor))
        .ignoresSafeArea()
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            status = SMAppService.mainApp.status
        }
    }

    private func icon(_ name: String, color: Color) -> some View {
        Image(systemName: name).font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
            .frame(width: 25, height: 25).background(color.gradient, in: RoundedRectangle(cornerRadius: 6))
    }

    private func setLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        loginError = nil
        do {
            if enabled {
                if service.status != .requiresApproval { try service.register() }
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            } else { try service.unregister() }
        } catch { loginError = error.localizedDescription }
        status = service.status
    }
}
