import SwiftUI

struct DictionaryView: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.accentTheme) private var theme
    @EnvironmentObject var settings: Settings
    @State private var term = ""
    @State private var soundsLike = ""
    @State private var query = ""
    @State private var justAdded: UUID?
    @FocusState private var focus: Field?

    private enum Field { case term, soundsLike }

    private static let suggestions = ["OpenRouter", "Kubernetes", "SwiftUI", "Supabase", "Figma", "PostgreSQL", "Notion", "TypeScript"]

    private var canAdd: Bool { !term.trimmingCharacters(in: .whitespaces).isEmpty }

    private var filtered: [DictionaryEntry] {
        query.isEmpty ? store.dictionary : store.dictionary.filter {
            $0.term.localizedCaseInsensitiveContains(query) || $0.soundsLike.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        Page(title: "Dictionary", subtitle: "Names, brands and jargon Parley should always spell your way. They also help the speech model hear them.") {
            VStack(alignment: .leading, spacing: 12) {
                composer
                HStack(spacing: 6) {
                    KeyCap(label: "↩")
                    Text("to add").foregroundStyle(.secondary)
                    Text("·").foregroundStyle(.tertiary)
                    KeyCap(label: "⇥")
                    Text("for “sounds like”").foregroundStyle(.secondary)
                    Spacer()
                    AutoLearnToggle(isOn: $settings.autoLearnWords)
                }
                .font(.caption)
                .padding(.horizontal, 4)
            }

            if store.dictionary.isEmpty {
                emptyState
            } else {
                wordList
            }
        }
        .onAppear { focus = .term }
    }

    // MARK: Composer

    private var composer: some View {
        HStack(spacing: 0) {
            Image(systemName: "plus")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Theme.accent, in: Circle())
                .padding(.leading, 12)

            TextField("Add a word or phrase", text: $term)
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .medium))
                .focused($focus, equals: .term)
                .padding(.horizontal, 12)
                .onSubmit(add)

            Rectangle().fill(.separator).frame(width: 1, height: 26)

            HStack(spacing: 7) {
                Image(systemName: "ear")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(focus == .soundsLike ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.tertiary))
                TextField("Sounds like (optional)", text: $soundsLike)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($focus, equals: .soundsLike)
                    .onSubmit(add)
            }
            .padding(.horizontal, 14)
            .frame(width: 250)

            Button(action: add) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(canAdd ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.secondary.opacity(0.25)), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canAdd)
            .help("Add to dictionary")
            .padding(.trailing, 10)
        }
        .frame(height: 56)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(focus != nil ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.separator.opacity(0.7)),
                              lineWidth: focus != nil ? 1.5 : 0.75)
        }
        .shadow(color: theme.color.opacity(focus != nil ? 0.18 : 0), radius: 14, y: 4)
        .animation(.easeOut(duration: 0.18), value: focus)
        .animation(.easeOut(duration: 0.15), value: canAdd)
    }

    // MARK: Empty state

    private var emptyState: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().fill(Theme.accentColor.opacity(0.12)).frame(width: 72, height: 72)
                Image(systemName: "character.book.closed.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Theme.accent)
            }
            VStack(spacing: 6) {
                Text("Teach Parley your words").font(.system(size: 17, weight: .semibold, design: .rounded))
                Text("People's names, products, places and acronyms that a speech model wouldn't know.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }
            VStack(spacing: 10) {
                Text("QUICK ADD").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary).tracking(0.8)
                FlowLayout(spacing: 8) {
                    ForEach(Self.suggestions, id: \.self) { word in
                        SuggestionChip(word: word) { store.addWord(word) }
                    }
                }
                .frame(maxWidth: 480)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.separator.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
        }
    }

    // MARK: List

    private var wordList: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("\(store.dictionary.count) \(store.dictionary.count == 1 ? "word" : "words")")
                    .font(.headline)
                let learned = store.dictionary.filter(\.addedAutomatically).count
                if learned > 0 {
                    Label("\(learned) learned", systemImage: "sparkles")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Theme.accentColor.opacity(0.12), in: Capsule())
                }
                Spacer()
                SearchPill(text: $query)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 10)], spacing: 10) {
                ForEach(filtered) { entry in
                    WordChip(entry: entry, highlighted: entry.id == justAdded)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: store.dictionary)

            if filtered.isEmpty {
                Text("No words match “\(query)”.").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 20)
            }
        }
    }

    private func add() {
        guard canAdd else { return }
        store.addWord(term, soundsLike: soundsLike)
        justAdded = store.dictionary.first?.id
        term = ""; soundsLike = ""
        focus = .term
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { withAnimation { justAdded = nil } }
    }
}

// MARK: - Pieces

private struct AutoLearnToggle: View {
    @Binding var isOn: Bool
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").foregroundStyle(isOn ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.tertiary))
            Text("Learn from my corrections").foregroundStyle(.secondary)
            Toggle("", isOn: $isOn).labelsHidden().toggleStyle(.switch).controlSize(.mini)
        }
        .help("When you fix a word Parley got wrong, it's added here automatically.")
    }
}

private struct SuggestionChip: View {
    let word: String
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "plus").font(.system(size: 9, weight: .bold))
                Text(word).font(.system(size: 12, weight: .medium))
            }
            .padding(.horizontal, 11).padding(.vertical, 6)
            .foregroundStyle(hovering ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .background(hovering ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.background.secondary), in: Capsule())
            .overlay(Capsule().strokeBorder(.separator.opacity(hovering ? 0 : 0.8), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
    }
}

private struct WordChip: View {
    @EnvironmentObject var store: DataStore
    let entry: DictionaryEntry
    var highlighted = false
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Text(String(entry.term.prefix(1)).uppercased())
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.accent)
                .frame(width: 30, height: 30)
                .background(Theme.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(entry.term).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    if entry.addedAutomatically {
                        Image(systemName: "sparkles").font(.caption2).foregroundStyle(Theme.accent).help("Learned from your corrections")
                    }
                }
                Text(entry.soundsLike.isEmpty ? "Exact spelling" : "sounds like “\(entry.soundsLike)”")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button { store.dictionary.removeAll { $0.id == entry.id } } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                    .frame(width: 20, height: 20)
                    .background(.quaternary, in: Circle())
            }
            .buttonStyle(.plain)
            .opacity(hovering ? 1 : 0)
            .help("Remove")
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(highlighted ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.separator.opacity(hovering ? 1 : 0.6)),
                              lineWidth: highlighted ? 1.5 : 0.5)
        }
        .scaleEffect(hovering ? 1.015 : 1)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
    }
}

/// Wraps children onto new lines, centred (for suggestion chips).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(for: subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(for: subviews, width: bounds.width) {
            var x = bounds.midX - row.width / 2
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func rows(for subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].items.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].items.isEmpty {
                rows.append(Row())
            }
            let last = rows.count - 1
            rows[last].width += rows[last].items.isEmpty ? size.width : size.width + spacing
            rows[last].height = max(rows[last].height, size.height)
            rows[last].items.append(i)
        }
        return rows
    }
}
