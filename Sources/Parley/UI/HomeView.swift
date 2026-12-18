import SwiftUI
import Charts

struct HomeView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var settings: Settings
    @Binding var section: Section

    var body: some View {
        Page(title: greeting, subtitle: "Speak naturally. Parley writes it properly, in any app.") {
            HStack(spacing: 14) {
                Stat(value: "\(store.totalWords.formatted())", label: "Words dictated", symbol: "text.word.spacing")
                Stat(value: "\(store.averageWPM)", label: "Words per minute", symbol: "speedometer")
                Stat(value: timeSaved, label: "Time saved", symbol: "hourglass")
                Stat(value: "\(store.dayStreak)", label: store.dayStreak == 1 ? "Day streak" : "Days streak", symbol: "flame")
            }

            HStack(alignment: .top, spacing: 14) {
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("This week").font(.headline)
                        Chart(store.lastSevenDays, id: \.date) { d in
                            BarMark(x: .value("Day", d.date, unit: .day), y: .value("Words", d.words))
                                .foregroundStyle(Theme.accent)
                                .cornerRadius(5)
                        }
                        .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.abbreviated)) } }
                        .frame(height: 140)
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("How to use").font(.headline)
                        Shortcut(keys: [settings.trigger.shortLabel], hold: true, text: "Hold to dictate, release to type")
                        Shortcut(keys: [settings.trigger.shortLabel, settings.trigger.shortLabel], hold: false, text: "Double-tap for hands-free")
                        Shortcut(keys: [settings.trigger.shortLabel, settings.trigger == .controlOption ? "⇧" : "⌃"], hold: true, text: "Command Mode: edit selected text")
                        Shortcut(keys: ["esc"], hold: false, text: "Cancel")
                    }
                }
                .frame(width: 330)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Recent").font(.headline)
                    Spacer()
                    if !store.history.isEmpty { Button("See all") { section = .history }.buttonStyle(.plain).foregroundStyle(Theme.accentColor) }
                }
                if store.history.isEmpty {
                    Card { EmptyState(symbol: "waveform", title: "Nothing yet",
                                      message: "Click into any text field, hold \(settings.trigger.title) and talk. Your dictations will show up here.") }
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(store.history.prefix(5).enumerated()), id: \.element.id) { i, t in
                            if i > 0 { Divider().padding(.leading, 98) }
                            HistoryRow(transcript: t, isExpanded: false) { section = .history }
                        }
                    }
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.separator.opacity(0.6), lineWidth: 0.5))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        let name = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        let part = h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening"
        return name.isEmpty ? part : "\(part), \(name)"
    }

    private var timeSaved: String {
        let m = store.minutesSaved
        return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
    }
}

private struct Stat: View {
    let value: String, label: String, symbol: String
    var body: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).foregroundStyle(Theme.accent).font(.system(size: 15, weight: .semibold))
                Text(value).font(.system(size: 24, weight: .bold, design: .rounded)).contentTransition(.numericText())
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct Shortcut: View {
    let keys: [String]; let hold: Bool; let text: String
    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 3) { ForEach(Array(keys.enumerated()), id: \.offset) { KeyCap(label: $0.element) } }
                .frame(width: 92, alignment: .leading)
            Text(text).font(.callout).foregroundStyle(.secondary)
        }
    }
}

extension DictationTrigger {
    var shortLabel: String {
        switch self {
        case .fn: "fn"
        case .rightOption: "right ⌥"
        case .rightCommand: "right ⌘"
        case .controlOption: "⌃⌥"
        }
    }
}
