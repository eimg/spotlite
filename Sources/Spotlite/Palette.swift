import AppKit
import SwiftUI
import SpotliteCore

enum Tool: String, CaseIterable {
    case emoji = "Emoji", random = "Random", ports = "Kill Port", calc = "Calculator"

    var icon: String {
        switch self {
        case .emoji: "face.smiling"
        case .random: "die.face.5"
        case .ports: "power"
        case .calc: "plus.forwardslash.minus"
        }
    }
    var color: Color {
        switch self {
        case .emoji: .orange
        case .random: .purple
        case .ports: .red
        case .calc: .teal
        }
    }
    var hint: String {
        switch self {
        case .emoji: "Search emoji"
        case .random: "Generate what?"
        case .ports: "Filter by port or process"
        case .calc: "Enter an expression"
        }
    }
}

struct EmojiRow: Identifiable {
    let id: Int
    let title: String?
    let items: [Emoji]
}

@MainActor
final class Palette: ObservableObject {
    @Published private(set) var tool: Tool?
    @Published private(set) var generator: Generator?
    @Published private(set) var text = ""
    @Published private(set) var index = 0
    @Published private(set) var values: [String] = []
    @Published private(set) var error: String?
    @Published private(set) var rows: [EmojiRow] = []
    @Published private(set) var pinnedEmoji = false
    @Published private(set) var ports: [Listener] = []
    @Published private(set) var terminationTarget: Listener?
    private var listeners: [Listener] = []
    @Published private(set) var busy = false
    @Published private(set) var notice: String?
    private var emojis: [Emoji] = []
    private var scanTask: Task<Void, Never>?
    var clipboard = NSPasteboard.general
    var preferences = UserDefaults.standard
    private var recent: [String] { preferences.stringArray(forKey: "RecentEmoji") ?? [] }
    static let columns = 10
    var dismiss: () -> Void = {}
    var resize: (CGFloat) -> Void = { _ in }
    var focus: (Bool) -> Void = { _ in }

    var query: String { text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    var tools: [Tool] {
        Tool.allCases.filter { query.isEmpty || $0.rawValue.lowercased().contains(query) || ($0 == .calc && "math".hasPrefix(query)) }
    }
    var generators: [Generator] {
        Generator.allCases.filter {
            query.isEmpty || $0.rawValue.lowercased().contains(query) ||
            ($0 == .password && "pwd".hasPrefix(query)) || ($0 == .number && "num".hasPrefix(query))
        }
    }
    private func filterPorts() {
        let filter = query.hasPrefix(":") ? String(query.dropFirst()) : query
        let matches = listeners.filter { $0.matches(filter) }
        let exact = matches.filter { String($0.port) == filter }
        ports = exact + matches.filter { String($0.port) != filter }
        // A prefix, name match, or shared port needs an explicit selection.
        terminationTarget = exact.count == 1 ? exact.first : nil
    }

    func updateListeners(_ list: [Listener], afterTermination: Bool = false) {
        let previous = terminationTarget
        let wasPopulated = !listeners.isEmpty
        listeners = list
        filterPorts()
        index = 0
        if afterTermination || wasPopulated {
            // A rescan must never silently arm a different process at the same row or port.
            if !afterTermination, let previous, let current = ports.firstIndex(of: previous) {
                index = current
                terminationTarget = previous
            } else {
                terminationTarget = nil
            }
        }
    }

    var selectedEmoji: Emoji? { emojis[safe: index] }
    var rowID: Int { rows.last(where: { $0.id <= index })?.id ?? 0 }
    var placeholder: String { generator?.hint ?? tool?.hint ?? "What do you need?" }
    var completion: String {
        guard !text.isEmpty else { return "" }
        let name: String?
        switch tool {
        case nil: name = tools[safe: index]?.rawValue
        case .random where generator == nil: name = generators[safe: index]?.rawValue
        default: name = nil
        }
        guard let name, name.lowercased().hasPrefix(text.lowercased()) else { return "" }
        return String(name.dropFirst(text.count))
    }
    var count: Int {
        switch tool {
        case nil: tools.count
        case .emoji: emojis.count
        case .random: generator == nil ? generators.count : values.count
        case .ports: ports.count
        case .calc: values.count
        }
    }

    func reset() {
        scanTask?.cancel()
        scanTask = nil
        busy = false
        notice = nil
        tool = nil
        generator = nil
        listeners = []
        ports = []
        terminationTarget = nil
        rows = []
        emojis = []
        edit("")
    }

    func edit(_ input: String) {
        text = input
        pinnedEmoji = false
        index = 0
        error = nil
        notice = nil
        values = []
        if tool == nil && Calculator.looksLikeMath(query) { tool = .calc }
        switch tool {
        case .ports: filterPorts()
        case .emoji:
            let sections = EmojiCatalog.shared.sections(query: query, recent: recent)
            var newRows: [EmojiRow] = []
            emojis = []
            for section in sections {
                for start in stride(from: 0, to: section.items.count, by: Self.columns) {
                    let slice = Array(section.items.dropFirst(start).prefix(Self.columns))
                    newRows.append(EmojiRow(id: emojis.count, title: start == 0 ? section.title : nil, items: slice))
                    emojis.append(contentsOf: slice)
                }
            }
            rows = newRows
        case .calc:
            if let answer = Calculator.result(text) { values = [answer] }
            else if !text.isEmpty { error = "Check the expression." }
        case .random:
            if let generator {
                switch generator.generate(text) {
                case .values(let results): values = results
                case .error(let message): error = message
                }
            }
        default: break
        }
    }

    func enter(_ selected: Tool) {
        reset()
        tool = selected
        edit("")
        if selected == .ports { refresh() }
        focus(false)
    }

    func enter(_ selected: Generator) {
        generator = selected
        edit("")
        focus(false)
    }

    func back() {
        if generator != nil { generator = nil; edit("") }
        else { reset() }
        focus(false)
    }

    func move(_ delta: Int, vertical: Bool = false) {
        guard count > 0 else { return }
        var target = index + delta
        let currentID = rowID
        if tool == .emoji && vertical, let current = rows.firstIndex(where: { $0.id == currentID }),
           let next = rows[safe: current + delta] {
            target = next.id + min(index - rows[current].id, next.items.count - 1)
        } else if tool == .emoji && vertical { return }
        index = min(max(target, 0), count - 1)
        if tool == .ports {
            terminationTarget = ports[safe: index]
            notice = nil
        }
        if pinnedEmoji { pickEmoji(index) }
    }

    var categoryRows: [EmojiRow] {
        guard rows.first?.title != "Results" else { return [] }
        return rows.filter { $0.title != nil }
    }

    func jump(to row: EmojiRow) {
        index = row.id
        pinnedEmoji = false
        text = ""
        focus(false)
    }

    func pickEmoji(_ position: Int) {
        guard let emoji = emojis[safe: position] else { return }
        index = position
        pinnedEmoji = true
        text = emoji.name
        focus(true)
    }

    func accept(_ position: Int? = nil, tab: Bool = false) {
        if let position { index = position }
        switch tool {
        case nil:
            if let item = tools[safe: index] { enter(item) }
        case .random where generator == nil:
            if let item = generators[safe: index] { enter(item) }
        case .ports:
            if let item = ports[safe: index] {
                edit(String(item.port))
                index = ports.firstIndex(of: item) ?? 0
                terminationTarget = item
                focus(true)
            }
        case .emoji:
            if tab { pickEmoji(index) }
            else if let item = selectedEmoji {
                let updated = [item.glyph] + recent.filter { $0 != item.glyph }
                if copy(item.glyph) {
                    preferences.set(Array(updated.prefix(Self.columns)), forKey: "RecentEmoji")
                }
            }
        default:
            if !tab, let value = values[safe: index] { copy(value) }
        }
    }

    @discardableResult
    private func copy(_ value: String) -> Bool {
        let item = NSPasteboardItem()
        item.setString(value, forType: .string)
        if generator == .password {
            // Clipboard managers may use this advisory marker to skip password history.
            item.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        }
        clipboard.clearContents()
        guard clipboard.writeObjects([item]) else {
            error = "Couldn’t copy. Try again."
            return false
        }
        dismiss()
        return true
    }

    func terminateSelection() {
        guard tool == .ports, !busy else { return }
        guard let target = terminationTarget, ports[safe: index] == target else {
            if !ports.isEmpty { notice = "Select a listener with Return first" }
            return
        }
        refresh(terminating: target)
    }

    private func refresh(terminating target: Listener? = nil) {
        guard tool == .ports, !busy else { return }
        busy = true
        error = nil
        notice = nil
        scanTask = Task {
            guard !Task.isCancelled else { return }
            let result = await Task.detached(priority: .userInitiated) {
                Result { () -> [Listener] in
                    if let target { try Ports.terminate(target); usleep(350_000) }
                    return try Ports.scan()
                }
            }.value
            guard !Task.isCancelled else { return }
            busy = false
            switch result {
            case .success(let list):
                updateListeners(list, afterTermination: target != nil)
                if let target {
                    notice = list.contains(target) ? "Sent SIGTERM · still listening" : "Stopped \(target.name) on :\(target.port)"
                }
            case .failure(let failure):
                updateListeners([])
                error = failure.localizedDescription
            }
        }
    }

    func handle(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.control, .option, .command, .shift])
        if flags == .command {
            if event.charactersIgnoringModifiers == "r" {
                if tool == .ports { refresh() }
                if generator != nil { edit(text) }
                return true
            }
            if [36, 76].contains(event.keyCode), tool == .ports {
                if !event.isARepeat { terminateSelection() }
                return true
            }
            if event.charactersIgnoringModifiers == "c" && (tool == .emoji || !values.isEmpty) {
                accept()
                return true
            }
        }
        guard flags.isEmpty else { return false }
        switch event.keyCode {
        case 53: dismiss()
        case 51 where text.isEmpty && tool != nil: back()
        case 36, 76, 48: if !event.isARepeat { accept(tab: event.keyCode == 48) }
        case 125: move(1, vertical: true)
        case 126: move(-1, vertical: true)
        case 123 where tool == .emoji: move(-1)
        case 124 where tool == .emoji: move(1)
        default: return false
        }
        return true
    }
}

extension Array {
    subscript(safe position: Int) -> Element? { indices.contains(position) ? self[position] : nil }
}
