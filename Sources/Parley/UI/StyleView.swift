import SwiftUI

struct StyleView: View {
    @EnvironmentObject var settings: Settings

    var body: some View {
        Page(title: "Style", subtitle: "Parley adapts how it writes to the app you're in.") {
            ForEach(AppCategory.allCases) { cat in
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 10) {
                            Image(systemName: cat.symbol)
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(cat.title).font(.headline)
                                Text(cat.examples).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        HStack(spacing: 10) {
                            ForEach(Tone.allCases) { tone in
                                ToneTile(tone: tone, selected: settings.tone(for: cat) == tone) {
                                    settings.tones[cat] = tone
                                }
                            }
                        }
                    }
                }
            }

            Card {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Custom instructions").font(.headline)
                    Text("Anything Parley should always do. For example: “Use British spelling.” “Never use em dashes.” “Sign emails as Alex.”")
                        .font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: $settings.customInstructions)
                        .font(.system(size: 13))
                        .frame(height: 90)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(.background, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator, lineWidth: 0.5))
                }
            }
        }
    }
}

private struct ToneTile: View {
    let tone: Tone
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(tone.title).font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.tertiary))
                }
                Text(tone.example).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(3).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
            .background(selected ? AnyShapeStyle(Theme.accentColor.opacity(0.1)) : AnyShapeStyle(Color.clear), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.separator), lineWidth: selected ? 1.5 : 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: selected)
    }
}
