import SwiftUI
import SpotliteCore

private struct SearchField: NSViewRepresentable {
    @ObservedObject var model: Palette

    class Coordinator: NSObject, NSTextFieldDelegate {
        let model: Palette
        init(_ model: Palette) { self.model = model }
        @MainActor func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            model.edit(field.stringValue)
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(model) }
    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 19)
        field.usesSingleLineMode = true
        field.lineBreakMode = .byClipping
        field.cell?.isScrollable = true
        field.delegate = context.coordinator
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setAccessibilityLabel("Spotlite input")
        model.focus = { [weak field, weak model] select in
            // Flush the editor before the next queued key event, even when SwiftUI hasn't redrawn yet.
            guard let field, let model, let window = field.window, window.isVisible else { return }
            if field.stringValue != model.text { field.stringValue = model.text }
            window.makeFirstResponder(field)
            if let editor = field.currentEditor() as? NSTextView {
                editor.isAutomaticQuoteSubstitutionEnabled = false
                editor.isAutomaticDashSubstitutionEnabled = false
                editor.isAutomaticTextReplacementEnabled = false
                editor.isContinuousSpellCheckingEnabled = false
                editor.setSelectedRange(select ? NSRange(location: 0, length: model.text.utf16.count)
                                               : NSRange(location: model.text.utf16.count, length: 0))
            }
        }
        return field
    }
    func updateNSView(_ field: NSTextField, context: Context) {
        if field.placeholderString != model.placeholder { field.placeholderString = model.placeholder }
        if field.stringValue != model.text { field.stringValue = model.text }
    }
}

struct PaletteView: View {
    @ObservedObject var model: Palette
    private let width: CGFloat = 536
    private var bodyHeight: CGFloat {
        switch model.tool {
        case .emoji: return 300
        case .ports: return model.count == 0 ? 84 : CGFloat(min(6, model.count)) * 46 + 16
        case .calc: return 78
        case .random where model.generator != nil:
            if model.generator == .lorem || model.generator == .password { return 112 }
            if model.count == 1 { return 82 }
            fallthrough
        default: return model.count == 0 ? 84 : CGFloat(model.count) * 46 + 16
        }
    }
    private var height: CGFloat { 64 + 1 + bodyHeight + 1 + 38 }
    var body: some View {
        VStack(spacing: 0) {
            header.frame(height: 64)
            Divider().frame(height: 1)
            results.frame(width: width, height: bodyHeight)
            Divider().frame(height: 1)
            footer.frame(height: 38)
        }
        .frame(width: width, height: height)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(.primary.opacity(0.12)))
        .onChange(of: height, initial: true) { _, newHeight in model.resize(newHeight) }
    }

    private var header: some View {
        HStack(spacing: 8) {
            if let tool = model.tool {
                chip(tool.rawValue, color: tool.color, icon: tool.icon) {
                    model.reset()
                    model.focus(false)
                }
                if let generator = model.generator {
                    chip(generator.rawValue, color: tool.color) { model.back() }
                }
            } else {
                Image(systemName: "magnifyingglass").font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.secondary).padding(.trailing, 3)
            }
            ZStack(alignment: .leading) {
                if !model.completion.isEmpty {
                    (Text(model.text).foregroundColor(.clear) + Text(model.completion).foregroundColor(.secondary.opacity(0.55)))
                        .font(.system(size: 19)).lineLimit(1).padding(.leading, 2).accessibilityHidden(true)
                }
                SearchField(model: model).frame(height: 24)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if model.pinnedEmoji, let selected = model.selectedEmoji {
                Text(selected.glyph).font(.system(size: 24))
            }
        }.padding(.horizontal, 18)
    }

    private func chip(_ title: String, color: Color, icon: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon) }
                Text(title).lineLimit(1)
                Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).opacity(0.7)
            }
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 9).frame(height: 28)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain).fixedSize().help("Remove \(title)")
    }

    @ViewBuilder private var results: some View {
        if let error = model.error { message(error) }
        else if model.count == 0 {
            switch model.tool {
            case .ports: message(model.busy ? "Reading TCP listeners…" : "No matching TCP listeners")
            case .emoji: message("No matching emoji")
            case .calc: message("Try (1250 + 350) × 1.05")
            case .random: message("No matching generators")
            case nil: message("No matching tools")
            }
        } else {
            switch model.tool {
            case .emoji: emojiGrid
            case .ports: portList
            case .calc: singleResult
            case .random where model.generator != nil && model.count == 1: singleResult
            default:
                VStack(spacing: 0) {
                    ForEach(0..<model.count, id: \.self) { i in
                        choice(i) {
                            if model.tool == nil, let tool = model.tools[safe: i] {
                                symbol(tool.icon, color: tool.color)
                                Text(tool.rawValue)
                            } else if model.generator == nil, let generator = model.generators[safe: i] {
                                symbol(generator.icon, color: .purple)
                                Text(generator.rawValue)
                            } else {
                                Text(model.values[safe: i] ?? "").padding(.leading, 5)
                            }
                            Spacer()
                            if i == model.index {
                                Image(systemName: "return").foregroundStyle(.secondary).font(.system(size: 13))
                            }
                        }
                    }
                }.padding(8)
            }
        }
    }

    private func symbol(_ name: String, color: Color) -> some View {
        Image(systemName: name).font(.system(size: 17, weight: .medium))
            .foregroundStyle(color).frame(width: 31, height: 31)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
    }
    private func message(_ title: String) -> some View {
        Text(title).foregroundStyle(.secondary).font(.system(size: 14))
    }

    private func choice<Content: View>(_ i: Int, @ViewBuilder content: () -> Content) -> some View {
        Button { model.accept(i) } label: {
            HStack(spacing: 12, content: content)
                .font(.system(size: 15, weight: .medium)).lineLimit(1)
                .padding(.horizontal, 12).frame(height: 46)
                .background(selection(i), in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func selection(_ i: Int) -> Color {
        model.index == i ? Color.accentColor.opacity(0.14) : .clear
    }

    private var singleResult: some View {
        Button { model.accept() } label: {
            HStack(spacing: 12) {
                if model.tool == .calc {
                    Image(systemName: "equal").foregroundStyle(.teal).font(.system(size: 20))
                }
                Text(model.values.first ?? "")
                    .font(.system(size: model.tool == .calc ? 27 : model.generator == .lorem ? 16 : 20,
                                  weight: .medium, design: model.generator == .lorem ? .default : .monospaced))
                    .lineLimit(4).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                Spacer(minLength: 2)
                Image(systemName: "doc.on.doc").foregroundStyle(.secondary)
            }
            .padding(.horizontal, 21).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain).help("Copy and close")
    }

    private var portList: some View {
        let ports = model.ports
        return ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(ports.enumerated()), id: \.element.id) { i, port in
                        choice(i) {
                            Circle().fill(.green).frame(width: 7, height: 7)
                            Text(":\(String(port.port))").monospacedDigit().frame(width: 69, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(port.name).truncationMode(.middle)
                                if let path = port.directory {
                                    Text(path).font(.system(size: 11)).foregroundStyle(.secondary).truncationMode(.middle)
                                }
                            }
                            Spacer()
                            Text("PID \(String(port.pid))").font(.system(size: 12)).foregroundStyle(.secondary)
                        }.id(i)
                    }
                }.padding(8)
            }.onChange(of: model.index) { _, i in scroll.scrollTo(i) }
                .onChange(of: model.text) { _, _ in scroll.scrollTo(model.index, anchor: .top) }
        }
    }

    private var emojiGrid: some View {
        ScrollViewReader { scroll in
            VStack(spacing: 0) {
                if !model.categoryRows.isEmpty {
                    HStack(spacing: 0) {
                        ForEach(model.categoryRows) { row in
                            let category = row.title ?? ""
                            Button {
                                model.jump(to: row)
                                scroll.scrollTo(row.id, anchor: .top)
                            } label: {
                                Image(systemName: categoryIcon(category))
                                    .font(.system(size: 15))
                                    .frame(maxWidth: .infinity, minHeight: 30)
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain).help(category).accessibilityLabel(category)
                        }
                    }.foregroundStyle(.secondary).padding(.horizontal, 15).padding(.top, 5)
                }
                emojiScroll(scroll)
            }
        }
    }

    private func categoryIcon(_ title: String) -> String {
        switch title {
        case "Recently Used": "clock"
        case "Smileys & Emotion": "face.smiling"
        case "People & Body": "hand.wave"
        case "Animals & Nature": "pawprint"
        case "Food & Drink": "fork.knife"
        case "Travel & Places": "car"
        case "Activities": "soccerball"
        case "Objects": "lightbulb"
        case "Symbols": "heart"
        default: "flag"
        }
    }

    private func emojiScroll(_ scroll: ScrollViewProxy) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(model.rows) { row in
                    VStack(alignment: .leading, spacing: 6) {
                        if let title = row.title {
                            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                                .padding(.leading, 9).padding(.top, 8)
                        }
                        HStack(spacing: 2) {
                            ForEach(Array(row.items.enumerated()), id: \.element.id) { i, emoji in
                                let position = row.id + i
                                Button { model.pickEmoji(position) } label: {
                                    Text(emoji.glyph).font(.system(size: 27))
                                        .frame(width: 49, height: 43)
                                        .background(selection(position), in: RoundedRectangle(cornerRadius: 9))
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain).help(emoji.name).accessibilityLabel(emoji.name)
                            }
                        }
                    }.id(row.id)
                }
            }.padding(.horizontal, 13).padding(.vertical, 6)
        }.onChange(of: model.rowID) { _, row in
            let isCategory = model.categoryRows.contains(where: { $0.id == row })
            scroll.scrollTo(row, anchor: isCategory ? .top : nil)
        }
            .onChange(of: model.text) { _, _ in
                if !model.pinnedEmoji { scroll.scrollTo(model.rowID, anchor: .top) }
            }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            if let notice = model.notice { Text(notice) }
            else if model.tool == .emoji { Text(model.selectedEmoji?.name ?? "Emoji") }
            else if model.tool == .ports { Text("TCP listeners") }
            else if let generator = model.generator {
                if generator == .password { Text("\(model.values.first?.count ?? 0) characters") }
                else if generator == .lorem { Text("\(model.values.first?.split(separator: " ").count ?? 0) words") }
                else { Text(generator.rawValue) }
            } else if model.tool == .calc {
                Text("Calculator")
            } else {
                Image(systemName: "arrow.up.arrow.down").font(.system(size: 11))
                Text("Navigate")
            }
            Spacer(minLength: 8)
            if model.tool == .ports || model.generator != nil {
                shortcut(model.tool == .ports ? "Refresh" : "Regenerate", "⌘R")
            }
            if model.tool == .ports {
                if model.terminationTarget != nil {
                    Button(action: model.terminateSelection) { shortcut("Terminate", "⌘↵") }
                        .buttonStyle(.plain).foregroundStyle(.red).disabled(model.busy)
                } else if model.count > 0 {
                    shortcut("Select", "↵")
                }
            } else if model.tool == nil || (model.tool == .random && model.generator == nil) {
                shortcut("Select", "⇥")
                shortcut("Open", "↵")
            } else {
                if model.tool == .emoji { shortcut("Select", "⇥") }
                shortcut("Copy", "↵")
            }
        }
        .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
        .padding(.horizontal, 18)
    }
    private func shortcut(_ label: String, _ key: String) -> some View {
        HStack(spacing: 5) {
            Text(label)
            Text(key).font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 5).frame(minWidth: 21, minHeight: 19)
                .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 5))
        }.fixedSize().padding(.leading, 6)
    }
}

extension Generator {
    var icon: String {
        switch self {
        case .name: "person"
        case .password: "key"
        case .number: "number"
        case .uuid: "barcode"
        case .email: "at"
        case .lorem: "text.alignleft"
        case .hex: "paintpalette"
        }
    }
}
