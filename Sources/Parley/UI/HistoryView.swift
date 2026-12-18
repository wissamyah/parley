import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct HistoryView: View {
    @EnvironmentObject var store: DataStore
    @State private var query = ""
    @State private var filter: Filter = .all
    @State private var expanded: UUID?
    @State private var limit = 150
    @State private var confirmClear = false

    enum Filter: String, CaseIterable { case all = "All", dictation = "Dictation", command = "Command" }

    private var filtered: [Transcript] {
        store.history.filter { t in
            switch filter {
            case .all: true
            case .dictation: t.mode == .dictation
            case .command: t.mode == .command
            }
        }
        .filter { t in
            query.isEmpty || t.polished.localizedCaseInsensitiveContains(query) || t.raw.localizedCaseInsensitiveContains(query)
                || (t.appName ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    private func groups(_ items: ArraySlice<Transcript>) -> [(label: String, items: [Transcript])] {
        let cal = Calendar.current
        let byDay = Dictionary(grouping: items) { cal.startOfDay(for: $0.date) }
        return byDay.keys.sorted(by: >).map { day in
            let label = cal.isDateInToday(day) ? "Today"
                : cal.isDateInYesterday(day) ? "Yesterday"
                : day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
            return (label, byDay[day]!.sorted { $0.date > $1.date })
        }
    }

    var body: some View {
        let items = filtered
        Page(title: "History", subtitle: "Everything you've dictated is stored only on this Mac.") {
            toolbar(count: items.count)

            if items.isEmpty {
                EmptyState(symbol: query.isEmpty ? "clock" : "magnifyingglass",
                           title: query.isEmpty ? "No history yet" : "No matches",
                           message: query.isEmpty ? "Your dictations will appear here." : "Nothing matches “\(query)”.")
                    .background {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(.separator.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                    }
            }

            LazyVStack(alignment: .leading, spacing: 22, pinnedViews: []) {
                ForEach(groups(items.prefix(limit)), id: \.label) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Text(group.label).font(.system(size: 13, weight: .semibold))
                            Text("\(group.items.count)")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6).padding(.vertical, 1.5)
                                .background(.quaternary, in: Capsule())
                        }
                        .padding(.leading, 4)

                        VStack(spacing: 0) {
                            ForEach(Array(group.items.enumerated()), id: \.element.id) { i, t in
                                if i > 0 { Divider().padding(.leading, 98) }
                                HistoryRow(transcript: t, isExpanded: expanded == t.id) {
                                    withAnimation(.snappy(duration: 0.25)) { expanded = expanded == t.id ? nil : t.id }
                                }
                            }
                        }
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.separator.opacity(0.6), lineWidth: 0.5))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }

            if items.count > limit {
                Button("Show \(min(150, items.count - limit)) more") { limit += 150 }
                    .buttonStyle(.pill)
                    .frame(maxWidth: .infinity)
            }
        }
        .confirmationDialog("Delete all history?", isPresented: $confirmClear) {
            Button("Delete All", role: .destructive) { store.clearHistory() }
        } message: { Text("This removes every saved transcript. It can't be undone.") }
        .onChange(of: query) { _, _ in limit = 150 }
        .onChange(of: filter) { _, _ in limit = 150 }
    }

    private func toolbar(count: Int) -> some View {
        HStack(spacing: 10) {
            SearchPill(text: $query, placeholder: "Search transcripts", width: 260)
            SegmentedPills(selection: $filter, options: Filter.allCases.map { ($0, $0.rawValue) })
            Spacer()
            Text("\(count) \(count == 1 ? "entry" : "entries")").font(.caption).foregroundStyle(.secondary)
            Menu {
                Button("Export as Text…", systemImage: "square.and.arrow.up") { export() }
                Divider()
                Button("Clear History…", systemImage: "trash", role: .destructive) { confirmClear = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator.opacity(0.7), lineWidth: 0.75))
                    .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(store.history.isEmpty)
        }
    }

    private func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Parley History.txt"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let text = filtered.map { t in
            "[\(t.date.formatted(date: .abbreviated, time: .shortened))] \(t.appName ?? "")\n\(t.polished)"
        }.joined(separator: "\n\n")
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }
}

// MARK: - Row

struct HistoryRow: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var controller: DictationController
    let transcript: Transcript
    let isExpanded: Bool
    let toggle: () -> Void
    @State private var hovering = false
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                Text(transcript.date.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 50, alignment: .leading)
                    .padding(.top, 3)

                AppIcon(bundleID: transcript.bundleID)
                    .frame(width: 22, height: 22)

                VStack(alignment: .leading, spacing: 4) {
                    if transcript.mode == .command {
                        Label("Command", systemImage: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    Text(transcript.polished)
                        .font(.system(size: 13.5))
                        .lineSpacing(2)
                        .lineLimit(isExpanded ? nil : 2)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 1)

                actions
                    .opacity(hovering || isExpanded ? 1 : 0)
            }

            if isExpanded { details.padding(.leading, 84).padding(.top, 12) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(hovering || isExpanded ? AnyShapeStyle(.quaternary.opacity(0.35)) : AnyShapeStyle(.clear))
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
        .onHover { h in withAnimation(.easeOut(duration: 0.1)) { hovering = h } }
    }

    private var actions: some View {
        HStack(spacing: 2) {
            RowIcon(symbol: copied ? "checkmark" : "doc.on.doc", help: "Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(transcript.polished, forType: .string)
                withAnimation { copied = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { withAnimation { copied = false } }
            }
            RowIcon(symbol: "chevron.down", help: isExpanded ? "Collapse" : "Details", action: toggle)
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            if transcript.raw != transcript.polished {
                VStack(alignment: .leading, spacing: 4) {
                    Label("What was heard", systemImage: "waveform")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(transcript.raw)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            HStack(spacing: 14) {
                Meta(symbol: "app", text: transcript.appName ?? "Unknown app")
                Meta(symbol: "text.word.spacing", text: "\(transcript.wordCount) words")
                Meta(symbol: "timer", text: String(format: "%.1fs", transcript.duration))
                if let lang = transcript.language { Meta(symbol: "globe", text: lang.uppercased()) }
                Spacer()
                Button("Delete", systemImage: "trash") { store.delete(transcript) }
                    .buttonStyle(PillButtonStyle(kind: .destructive, compact: true))
            }
        }
    }
}

private struct Meta: View {
    let symbol: String; let text: String
    var body: some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
    }
}

private struct RowIcon: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 26, height: 26)
                .foregroundStyle(.secondary)
                .background(hovering ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering = $0 }
    }
}

/// The real icon of the app a dictation went into.
struct AppIcon: View {
    let bundleID: String?
    private static var cache: [String: NSImage] = [:]

    var body: some View {
        if let image = Self.icon(for: bundleID) {
            Image(nsImage: image).resizable().interpolation(.high)
        } else {
            Image(systemName: "app.fill").resizable().foregroundStyle(.quaternary)
        }
    }

    private static func icon(for id: String?) -> NSImage? {
        guard let id else { return nil }
        if let cached = cache[id] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        cache[id] = image
        return image
    }
}

/// A segmented control that matches the search field (32 pt, rounded rectangle, sliding accent thumb).
struct SegmentedPills<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(Value, String)]
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, title in
                Button { withAnimation(.snappy(duration: 0.22)) { selection = value } } label: {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(selection == value ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                        .padding(.horizontal, 12).frame(height: 26)
                        .background {
                            if selection == value {
                                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.accent)
                                    .matchedGeometryEffect(id: "thumb", in: ns)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .frame(height: 32)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator.opacity(0.7), lineWidth: 0.75))
    }
}
