import AppKit
import XCTest
@testable import Spotlite

final class PanelTests: XCTestCase {
    @MainActor func testWindow() async throws {
        guard ProcessInfo.processInfo.environment["SPOTLITE_TEST_WINDOW"] == "1" else {
            throw XCTSkip("Run with SPOTLITE_TEST_WINDOW=1 on a Mac with a GUI.")
        }
        _ = NSApplication.shared
        let panel = LauncherPanel()
        let model = panel.model
        model.clipboard = NSPasteboard.withUniqueName()
        let domain = "SpotliteWindowTests.\(UUID().uuidString)"
        model.preferences = UserDefaults(suiteName: domain)!
        defer {
            panel.hide()
            model.clipboard.releaseGlobally()
            model.preferences.removePersistentDomain(forName: domain)
        }
        func waitForView() async throws { try await Task.sleep(for: .milliseconds(160)) }
        func capture(_ name: String) throws {
            guard let folder = ProcessInfo.processInfo.environment["SPOTLITE_SCREENSHOTS"] else { return }
            let view = try XCTUnwrap(panel.contentView)
            let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: rep)
            let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try data.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
        }
        func key(_ code: UInt16, _ text: String) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                         windowNumber: panel.windowNumber, context: nil, characters: text,
                                         charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
            panel.sendEvent(event)
        }
        panel.present()
        try await waitForView()
        try capture("home")
        XCTAssertTrue(panel.firstResponder is NSTextView)
        key(14, "e")
        key(46, "m")
        try await waitForView()
        XCTAssertEqual(model.text, "em")
        try capture("autocomplete")
        key(48, "\t")
        key(4, "h")
        try await waitForView()
        XCTAssertEqual(model.text, "h", "The tool prefix must not leak into the query")
        key(51, "\u{7f}")
        try await waitForView()
        XCTAssertEqual(model.tool, .emoji)
        try capture("emoji")
        let flags = try XCTUnwrap(model.categoryRows.last)
        model.jump(to: flags)
        try await waitForView()
        XCTAssertEqual(model.selectedEmoji?.category, "Flags")
        try capture("flags")
        model.jump(to: try XCTUnwrap(model.categoryRows.first))
        key(124, "")
        key(48, "\t")
        try await waitForView()
        XCTAssertTrue(model.pinnedEmoji)
        try capture("selection")
        let selected = model.selectedEmoji?.glyph
        key(36, "\r")
        try await waitForView()
        XCTAssertEqual(model.clipboard.string(forType: .string), selected)
        XCTAssertFalse(panel.isVisible)
        panel.present()
        try await waitForView()
        key(15, "r")
        key(36, "\r")
        try await waitForView()
        try capture("random")
        key(35, "p")
        key(36, "\r")
        try await waitForView()
        XCTAssertEqual(model.generator, .password)
        try capture("password")
        key(51, "\u{7f}")
        key(51, "\u{7f}")
        try await waitForView()
        XCTAssertNil(model.tool)
        key(18, "1")
        key(24, "+")
        key(19, "2")
        try await waitForView()
        XCTAssertEqual(model.values, ["3"])
        try capture("calculator")
        model.enter(.ports)
        try await waitForView()
        for _ in 0..<15 where model.busy { try await waitForView() }
        XCTAssertFalse(model.busy)
        XCTAssertNil(model.error)
        try capture("ports")
        key(53, "\u{1b}")
        XCTAssertFalse(panel.isVisible)
    }
}
