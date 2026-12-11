import AppKit
import XCTest
@testable import SpotliteCore
@testable import Spotlite

final class SpotliteTests: XCTestCase {
    func testArithmetic() {
        for (query, answer) in ["(1250 + 350) * 1.05": "1680", "2^3^2": "512", "100 × 12%": "12",
                               "−2^2": "-4", "1÷.5": "2", "0.1 + 0.2": "0.3", "2^-2": "0.25"] {
            XCTAssertEqual(Calculator.result(query), answer, query)
        }
        for query in ["1 2", "5/0", "1/0 + 2", "1+", "(", "1.2.3", "2^99999", "3+hello", String(repeating: "-", count: 600)] {
            XCTAssertNil(Calculator.result(query))
        }
    }

    func testPrecisionAndInvalidResults() {
        XCTAssertEqual(Calculator.result("123456789012345 + 1"), "123456789012346")
        XCTAssertEqual(Calculator.result("9007199254740992 + 1"), "9007199254740993")
        XCTAssertEqual(Calculator.result("0.3 - 0.2 - 0.1"), "0")
        XCTAssertEqual(Calculator.result("1/3*3"), "1")
        XCTAssertEqual(Calculator.result("100/3*3"), "100")
        XCTAssertEqual(Calculator.result("1/1000000000000000000"), "0.000000000000000001")
        XCTAssertNil(Calculator.result("10^-9999"))
        XCTAssertEqual(Calculator.result("9^0.5"), "3")
        XCTAssertEqual(Calculator.result("(-2)^3"), "-8")
        XCTAssertNil(Calculator.result("0^-1"))
        XCTAssertNil(Calculator.result("(-1)^0.5"))
        XCTAssertNil(Calculator.result("."))
    }

    func testEmoji() {
        let catalog = EmojiCatalog.shared
        XCTAssertEqual(catalog.all.count, 3944)
        XCTAssertEqual(catalog.categories.count, 9)
        XCTAssertEqual(catalog.sections(query: "❤", recent: []).first?.items.first?.glyph, "❤️")
        XCTAssertEqual(catalog.sections(query: "lol", recent: ["😂"]).first?.items.first?.glyph, "😂")
        XCTAssertEqual(catalog.sections(query: "flag: myanmar", recent: []).first?.items.first?.glyph, "🇲🇲")
        XCTAssertEqual(catalog.sections(query: "👍🏿", recent: []).first?.items.first?.glyph, "👍🏿")
        XCTAssertEqual(catalog.sections(query: "", recent: ["😊"]).first?.items.first?.glyph, "😊")
    }

    func testGenerators() {
        for length in [4, 20, 256] {
            guard case let .values(words) = Generator.password.generate(String(length)) else { return XCTFail() }
            XCTAssertEqual(words.first?.count, length)
            let value = words[0]
            XCTAssertTrue(value.contains(where: { $0.isNumber }))
            XCTAssertTrue(value.contains(where: { $0.isUppercase }))
            XCTAssertTrue(value.contains(where: { $0.isLowercase }))
            XCTAssertTrue(value.contains(where: { !$0.isLetter && !$0.isNumber }))
        }
        XCTAssertEqual(Generator.number.generate("-4 -4"), .values(["-4"]))
        for generator in Generator.allCases {
            guard case .values(let values) = generator.generate("") else { return XCTFail() }
            XCTAssertFalse(values.isEmpty)
        }
        for input in ["10 1", ",", "5,", "…", "10,,20", "1 2 3"] {
            if case .values = Generator.number.generate(input) { XCTFail("Accepted invalid range: \(input)") }
        }
        XCTAssertEqual(Generator.number.generate("10, 10"), .values(["10"]))
        if case .values = Generator.password.generate("0") { XCTFail() }
        if case .values = Generator.lorem.generate("600") { XCTFail() }
    }

    func testPortParser() {
        let text = "p10\ncnode\nf1\nn*:3000\nf2\nn[::1]:3000\np20\ncCode Helper\nf1\nn127.0.0.1:8080\n"
        let items = Ports.parse(text)
        XCTAssertEqual(items.map(\.port), [3000, 8080])
        XCTAssertEqual(items.last?.name, "Code Helper")
        XCTAssertEqual(items.first?.matches("300"), true)
    }

    @MainActor func testPortSelectionSurvivesOnlyTheSameListener() async {
        let model = Palette()
        let first = Listener(port: 3000, pid: 22, name: "node", started: 1)
        let second = Listener(port: 30001, pid: 23, name: "node", started: 2)
        let replacement = Listener(port: 3000, pid: 22, name: "node", started: 3)
        model.enter(.ports)
        defer { model.reset() }
        model.updateListeners([first, second])
        XCTAssertNil(model.terminationTarget)
        model.edit("300")
        XCTAssertNil(model.terminationTarget)
        model.edit(":3000")
        XCTAssertEqual(model.terminationTarget, first)
        model.updateListeners([replacement, second])
        XCTAssertNil(model.terminationTarget)
        model.accept()
        XCTAssertEqual(model.terminationTarget, replacement)
        model.updateListeners([second], afterTermination: true)
        XCTAssertNil(model.terminationTarget)
        model.edit("3000")
        XCTAssertNil(model.terminationTarget)
        model.edit("node")
        model.accept()
        XCTAssertEqual(model.terminationTarget, second)
        model.updateListeners([first, second])
        XCTAssertEqual(model.terminationTarget, second)
        model.updateListeners([first, replacement])
        model.edit("3000")
        XCTAssertNil(model.terminationTarget)
        model.move(1)
        XCTAssertEqual(model.terminationTarget, replacement)
    }

    func testStopOnlyTemporaryListener() throws {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        child.arguments = ["-I", "-c", "import socket,time; s=socket.socket(); s.bind(('127.0.0.1',0)); s.listen(); print(s.getsockname()[1],flush=True); time.sleep(15)"]
        let output = Pipe()
        child.standardOutput = output
        try child.run()
        defer { if child.isRunning { child.terminate() } }
        let port = try XCTUnwrap(Int(String(decoding: output.fileHandleForReading.availableData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)))
        let listener = try XCTUnwrap(Ports.scan().first { $0.pid == child.processIdentifier && $0.port == port })
        XCTAssertThrowsError(try Ports.terminate(Listener(port: port, pid: listener.pid, name: listener.name, started: 0)))
        try Ports.terminate(listener)
        child.waitUntilExit()
        XCTAssertEqual(child.terminationReason, .uncaughtSignal)
        XCTAssertEqual(child.terminationStatus, SIGTERM)
        XCTAssertThrowsError(try Ports.terminate(listener))
    }

    @MainActor func testPalette() async throws {
        let model = Palette()
        let domain = "SpotliteTests.\(UUID().uuidString)"
        model.preferences = UserDefaults(suiteName: domain)!
        model.clipboard = NSPasteboard.withUniqueName()
        defer {
            model.preferences.removePersistentDomain(forName: domain)
            model.clipboard.releaseGlobally()
        }
        var closed = false
        model.dismiss = { closed = true }
        model.edit("em")
        XCTAssertEqual(model.completion, "oji")
        model.accept(tab: true)
        XCTAssertEqual(model.tool, .emoji)
        XCTAssertTrue(model.text.isEmpty)
        model.edit("joy")
        model.accept(tab: true)
        XCTAssertFalse(closed)
        XCTAssertEqual(model.text, model.selectedEmoji?.name)
        let glyph = model.selectedEmoji?.glyph
        model.accept()
        XCTAssertEqual(model.clipboard.string(forType: .string), glyph)
        XCTAssertTrue(closed)
        model.reset()
        model.edit("ran")
        model.accept()
        model.edit("pwd")
        model.accept()
        model.edit("32")
        XCTAssertEqual(model.values.first?.count, 32)
        closed = false
        model.accept(tab: true)
        XCTAssertFalse(closed)
        model.accept()
        XCTAssertTrue(closed)
        let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
        XCTAssertTrue(model.clipboard.types?.contains(concealed) == true)
        XCTAssertEqual(model.clipboard.string(forType: .string), model.values.first)
        model.edit("")
        model.back()
        XCTAssertNil(model.generator)
        XCTAssertEqual(model.tool, .random)
        model.back()
        XCTAssertNil(model.tool)
        model.edit("5*22")
        XCTAssertEqual(model.tool, .calc)
        model.accept()
        XCTAssertEqual(model.clipboard.string(forType: .string), "110")
        XCTAssertFalse(model.clipboard.types?.contains(concealed) == true)
    }
}
