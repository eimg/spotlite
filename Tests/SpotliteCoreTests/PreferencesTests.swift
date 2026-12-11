import AppKit
import Carbon.HIToolbox
import XCTest
@testable import Spotlite

final class PreferencesTests: XCTestCase {
    @MainActor func testLaunchReason() async {
        let launch = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEOpenApplication),
                                            targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
                                            transactionID: AETransactionID(kAnyTransactionID))
        XCTAssertFalse(AppDelegate.launchedAtLogin(launch))
        launch.setParam(NSAppleEventDescriptor(enumCode: keyAELaunchedAsLogInItem), forKeyword: keyAEPropData)
        XCTAssertTrue(AppDelegate.launchedAtLogin(launch))
        XCTAssertFalse(AppDelegate.launchedAtLogin(nil))
    }

    @MainActor func testPreferencesWindow() async throws {
        guard ProcessInfo.processInfo.environment["SPOTLITE_TEST_WINDOW"] == "1" else {
            throw XCTSkip("Run with SPOTLITE_TEST_WINDOW=1 on a Mac with a GUI.")
        }
        _ = NSApplication.shared
        if let icon = NSImage(contentsOfFile: "dist/Spotlite.app/Contents/Resources/AppIcon.icns") {
            NSApp.applicationIconImage = icon
        }
        let domain = "SpotliteShortcutTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        let manager = ShortcutManager(defaults: defaults)
        let window = PreferencesWindow(shortcuts: manager, openPalette: {})
        defer {
            window.close()
            manager.stop()
            defaults.removePersistentDomain(forName: domain)
        }

        func key(_ code: Int, _ characters: String, flags: NSEvent.ModifierFlags = []) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                         windowNumber: window.windowNumber, context: nil, characters: characters,
                                         charactersIgnoringModifiers: characters, isARepeat: false, keyCode: UInt16(code))!
            window.sendEvent(event)
        }
        func snapshot(_ name: String) async throws {
            try await Task.sleep(for: .milliseconds(200))
            guard let directory = ProcessInfo.processInfo.environment["SPOTLITE_SCREENSHOTS"] else { return }
            let view = try XCTUnwrap(window.contentView)
            XCTAssertGreaterThan(view.bounds.height, 225)
            XCTAssertGreaterThan(view.bounds.width, 390)
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])?.write(
                to: URL(fileURLWithPath: directory).appendingPathComponent("\(name).png"))
        }
        window.present()
        try await snapshot("preferences")
        XCTAssertTrue(window.isVisible)
        XCTAssertEqual(manager.shortcut, .standard)
        manager.toggleRecording()
        key(kVK_ANSI_A, "a")
        XCTAssertTrue(manager.recording)
        XCTAssertNotNil(manager.warning)
        key(kVK_Escape, "\u{1b}")
        XCTAssertFalse(manager.recording)
        XCTAssertTrue(window.isVisible)

        manager.toggleRecording()
        key(kVK_ANSI_K, "k", flags: [.option, .command, .control, .shift])
        let first = manager.shortcut
        XCTAssertTrue(manager.active)
        XCTAssertEqual(first.label, "⌃⌥⇧⌘ K")
        XCTAssertEqual(ShortcutManager(defaults: defaults).shortcut, first)
        let competing = ShortcutManager(defaults: defaults)
        defer { competing.stop() }
        competing.assign(first)
        XCTAssertFalse(competing.active)
        XCTAssertNotNil(competing.warning)
        for code in [kVK_ANSI_C, kVK_ANSI_V, kVK_ANSI_R, kVK_Return] {
            XCTAssertTrue(Shortcut(code: UInt32(code), modifiers: UInt32(cmdKey), key: "Test").reserved)
        }
        manager.toggleRecording()
        key(kVK_ANSI_Q, "q", flags: .command)
        XCTAssertEqual(manager.shortcut, first)
        XCTAssertNotNil(manager.warning)
        XCTAssertTrue(manager.active)
        try await snapshot("conflict")
        manager.toggleRecording()
        try await snapshot("recording")
        key(kVK_ANSI_J, "j", flags: [.option, .command, .control, .shift])
        XCTAssertEqual(manager.shortcut.label, "⌃⌥⇧⌘ J")
        XCTAssertNil(manager.warning)
        competing.assign(first)
        XCTAssertTrue(competing.active)
        key(kVK_ANSI_W, "w", flags: .command)
        XCTAssertFalse(window.isVisible)
        XCTAssertTrue(manager.active)
        window.present()
        XCTAssertTrue(window.isVisible)
    }
}
