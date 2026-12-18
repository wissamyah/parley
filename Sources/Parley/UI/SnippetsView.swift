import SwiftUI

struct SnippetsView: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.accentTheme) private var theme
    @State private var trigger = ""
    @State private var expansion = ""
    @State private var query = ""
    @State private var editingID: UUID?
    @State private var justAdded: UUID?
    @FocusState private var focus: Field?

    private enum Field { case trigger, expansion }

    private struct Template: Hashable { let trigger: String; let expansion: String; let symbol: String }
    private static let templates: [Template] = [
        .init(trigger: "my email", expansion: "you@example.com", symbol: "envelope"),
        .init(trigger: "my calendar link", expansion: "https://cal.com/you/30min", symbol: "calendar"),
        .init(trigger: "my address", expansion: "123 Main Street, City", symbol: "house"),
        .init(trigger: "my phone number", expansion: "+1 555 000 0000", symbol: "phone"),
        .init(trigger: "sign off", expansion: "Best regards,\nYour Name", symbol: "signature"),
        .init(trigger: "intro call", expansion: "Great to meet you! Would you be open to a quick 20-minute call this week? Here's my calendar: ", symbol: "video"),
    ]

    private var canAdd: Bool {
        !trigger.trimmingCharacters(in: .whitespaces).isEmpty && !expansion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var filtered: [Snippet] {
        query.isEmpty ? store.snippets : store.snippets.filter {
            $0.trigger.localizedCaseInsensitiveContains(query) || $0.expansion.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        Page(title: "Snippets", subtitle: "Say a short cue and Parley types the full text: links, addresses, sign-offs, templates.") {
            composer

            if store.snippets.isEmpty {
                emptyState
            } else {
                list
            }
        }
        .onAppear { focus = .trigger }
    }

    // MARK: Composer

    private var composer: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Theme.accent, in: Circle())
                Text("When I say").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                TextField("my calendar link", text: $trigger)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .semibold))
                    .focused($focus, equals: .trigger)
                    .onSubmit { focus = .expansion }
            }
            .padding(.horizontal, 14)
            .frame(height: 54)

            Rectangle().fill(.separator.opacity(0.6)).frame(height: 0.5).padding(.horizontal, 14)

            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "text.cursor")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(focus == .expansion ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.tertiary))
                    .frame(width: 30, height: 22)
                Text("type").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.top, 3)
                TextField("https://cal.com/you/30min", text: $expansion, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .lineLimit(1...8)
                    .focused($focus, equals: .expansion)
                    .padding(.top, 3)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            HStack(spacing: 6) {
                if !expansion.isEmpty {
                    Text("\(expansion.count) characters").foregroundStyle(.tertiary)
                } else {
                    KeyCap(label: "⌘↩")
                    Text("to add").foregroundStyle(.secondary)
                }
                Spacer()
                if !trigger.isEmpty || !expansion.isEmpty {
                    Button("Clear") { trigger = ""; expansion = ""; focus = .trigger }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                }
                Button(action: add) {
                    HStack(spacing: 5) {
                        Image(systemName: "plus").font(.system(size: 10, weight: .bold))
                        Text("Add snippet")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(canAdd ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.secondary.opacity(0.25)), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!canAdd)
                .keyboardShortcut(.return, modifiers: .command)
                .help("Add snippet (⌘↩)")
            }
            .font(.caption)
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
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
                Image(systemName: "text.bubble.fill").font(.system(size: 28)).foregroundStyle(Theme.accent)
            }
            VStack(spacing: 6) {
                Text("Stop typing the same things").font(.system(size: 17, weight: .semibold, design: .rounded))
                Text("Start from a template, fill in your details, and say the cue in any app.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 380)
            }
            VStack(spacing: 10) {
                Text("START FROM A TEMPLATE").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary).tracking(0.8)
                FlowLayout(spacing: 8) {
                    ForEach(Self.templates, id: \.self) { t in
                        TemplateChip(title: t.trigger, symbol: t.symbol) {
                            trigger = t.trigger
                            expansion = t.expansion
                            focus = .expansion
                        }
                    }
                }
                .frame(maxWidth: 520)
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

    private var list: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(store.snippets.count) \(store.snippets.count == 1 ? "snippet" : "snippets")").font(.headline)
                Spacer()
                SearchPill(text: $query)
            }
            ForEach(filtered) { s in
                SnippetCard(snippet: s,
                            isEditing: editingID == s.id,
                            highlighted: justAdded == s.id,
                            onEdit: { withAnimation(.snappy) { editingID = editingID == s.id ? nil : s.id } },
                            onDone: { withAnimation(.snappy) { editingID = nil } })
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            if filtered.isEmpty {
                Text("No snippets match “\(query)”.").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 20)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.snippets)
    }

    private func add() {
        guard canAdd else { return }
        let s = Snippet(trigger: trigger.trimmingCharacters(in: .whitespaces), expansion: expansion)
        store.snippets.insert(s, at: 0)
        justAdded = s.id
        trigger = ""; expansion = ""
        focus = .trigger
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { withAnimation { justAdded = nil } }
    }
}

// MARK: - Pieces

private struct SnippetCard: View {
    @EnvironmentObject var store: DataStore
    let snippet: Snippet
    let isEditing: Bool
    let highlighted: Bool
    let onEdit: () -> Void
    let onDone: () -> Void
    @State private var hovering = false
    @State private var draft: Snippet

    init(snippet: Snippet, isEditing: Bool, highlighted: Bool, onEdit: @escaping () -> Void, onDone: @escaping () -> Void) {
        self.snippet = snippet; self.isEditing = isEditing; self.highlighted = highlighted
        self.onEdit = onEdit; self.onDone = onDone
        _draft = State(initialValue: snippet)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "mic.fill").font(.system(size: 9, weight: .bold))
                    if isEditing {
                        TextField("Trigger", text: $draft.trigger).textFieldStyle(.plain).frame(minWidth: 120)
                    } else {
                        Text(snippet.trigger)
                    }
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Theme.accentColor.opacity(0.12), in: Capsule())

                Image(systemName: "arrow.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.tertiary)

                if !isEditing {
                    Text(snippet.expansion.replacingOccurrences(of: "\n", with: " ⏎ "))
                        .font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                }
                Spacer(minLength: 8)

                HStack(spacing: 4) {
                    if isEditing {
                        Button("Cancel") { draft = snippet; onDone() }.buttonStyle(.plain).foregroundStyle(.secondary).font(.caption)
                        Button("Save") { save() }
                            .buttonStyle(.plain).font(.caption.weight(.semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Theme.accent, in: Capsule())
                    } else {
                        CircleIcon(symbol: "doc.on.doc", help: "Copy text") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(snippet.expansion, forType: .string)
                        }
                        CircleIcon(symbol: "pencil", help: "Edit", action: onEdit)
                        CircleIcon(symbol: "trash", help: "Delete", destructive: true) {
                            store.snippets.removeAll { $0.id == snippet.id }
                        }
                    }
                }
                .opacity(hovering || isEditing ? 1 : 0)
            }

            if isEditing {
                TextField("Expansion", text: $draft.expansion, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .lineLimit(2...10)
                    .padding(10)
                    .background(.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator, lineWidth: 0.5))
            } else if snippet.expansion.contains("\n") || snippet.expansion.count > 70 {
                Text(snippet.expansion)
                    .font(.system(size: 12.5)).foregroundStyle(.secondary).lineLimit(3)
                    .padding(.leading, 2)
            }
        }
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(highlighted || isEditing ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.separator.opacity(hovering ? 1 : 0.6)),
                              lineWidth: highlighted || isEditing ? 1.5 : 0.5)
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { if !isEditing { onEdit() } }
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
        .onChange(of: isEditing) { _, editing in if editing { draft = snippet } }
    }

    private func save() {
        if let i = store.snippets.firstIndex(where: { $0.id == snippet.id }),
           !draft.trigger.trimmingCharacters(in: .whitespaces).isEmpty {
            store.snippets[i] = draft
        }
        onDone()
    }
}

private struct CircleIcon: View {
    let symbol: String
    let help: String
    var destructive = false
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                .frame(width: 26, height: 26)
                .foregroundStyle(hovering && destructive ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                .background(hovering ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering = $0 }
    }
}

private struct TemplateChip: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
                Text(title).font(.system(size: 12, weight: .medium))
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

/// The search field used across the app: matches the composers (soft fill, accent ring and glow on focus).
struct SearchPill: View {
    @Binding var text: String
    @Environment(\.accentTheme) private var theme
    var placeholder = "Filter"
    var width: CGFloat? = 220
    /// Adds ⌘F to focus the field. Turn off where another field already owns it (e.g. popovers).
    var shortcut = true
    @FocusState private var focused: Bool
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(focused ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.tertiary))
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($focused)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(.secondary)
                        .frame(width: 16, height: 16)
                        .background(.quaternary, in: Circle())
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
            } else if shortcut && !focused {
                Text("⌘F")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 5).padding(.vertical, 1.5)
                    .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 11)
        .frame(width: width, height: 32)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(focused ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.separator.opacity(hovering ? 1 : 0.7)),
                              lineWidth: focused ? 1.5 : 0.75)
        }
        .shadow(color: theme.color.opacity(focused ? 0.18 : 0), radius: 10, y: 3)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: focused)
        .animation(.easeOut(duration: 0.15), value: text.isEmpty)
        .background {
            if shortcut {
                Button("") { focused = true }.keyboardShortcut("f", modifiers: .command).opacity(0).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}
