import Foundation
import Combine

/// History, dictionary and snippets, saved as JSON in ~/Library/Application Support/Parley.
@MainActor
final class DataStore: ObservableObject {
    static let shared = DataStore()

    @Published var history: [Transcript] = [] { didSet { save(history, "history.json") } }
    @Published var dictionary: [DictionaryEntry] = [] { didSet { save(dictionary, "dictionary.json") } }
    @Published var snippets: [Snippet] = [] { didSet { save(snippets, "snippets.json") } }

    static let folder: URL = {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Parley", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    private init() {
        history = load("history.json") ?? []
        dictionary = load("dictionary.json") ?? []
        snippets = load("snippets.json") ?? []
    }

    // MARK: History

    func add(_ t: Transcript) {
        guard Settings.shared.keepHistory else { return }
        history.insert(t, at: 0)
        if history.count > 5000 { history.removeLast(history.count - 5000) }
    }

    func delete(_ t: Transcript) { history.removeAll { $0.id == t.id } }
    func clearHistory() { history.removeAll() }

    // MARK: Dictionary

    func addWord(_ term: String, soundsLike: String = "", auto: Bool = false) {
        let clean = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !dictionary.contains(where: { $0.term.caseInsensitiveCompare(clean) == .orderedSame }) else { return }
        dictionary.insert(DictionaryEntry(term: clean, soundsLike: soundsLike, addedAutomatically: auto), at: 0)
    }

    // MARK: Stats

    var totalWords: Int { history.reduce(0) { $0 + $1.wordCount } }

    /// Average speaking pace across dictations, in words per minute.
    var averageWPM: Int {
        let spoken = history.filter { $0.mode == .dictation && $0.duration > 1 }
        let words = spoken.reduce(0) { $0 + $1.wordCount }
        let minutes = spoken.reduce(0) { $0 + $1.duration } / 60
        return minutes > 0 ? Int(Double(words) / minutes) : 0
    }

    /// Minutes saved versus typing at 40 wpm.
    var minutesSaved: Int {
        let typing = Double(totalWords) / 40
        let speaking = history.reduce(0) { $0 + $1.duration } / 60
        return max(0, Int(typing - speaking))
    }

    /// Consecutive days, ending today or yesterday, with at least one dictation.
    var dayStreak: Int {
        let cal = Calendar.current
        let days = Set(history.map { cal.startOfDay(for: $0.date) })
        var day = cal.startOfDay(for: Date())
        if !days.contains(day) { day = cal.date(byAdding: .day, value: -1, to: day)! }
        var n = 0
        while days.contains(day) { n += 1; day = cal.date(byAdding: .day, value: -1, to: day)! }
        return n
    }

    /// Word counts for the last 7 days, oldest first.
    var lastSevenDays: [(date: Date, words: Int)] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<7).reversed().map { offset in
            let day = cal.date(byAdding: .day, value: -offset, to: today)!
            let words = history.filter { cal.isDate($0.date, inSameDayAs: day) }.reduce(0) { $0 + $1.wordCount }
            return (day, words)
        }
    }

    // MARK: Files

    private func save<T: Encodable>(_ value: T, _ name: String) {
        let url = Self.folder.appendingPathComponent(name)
        DispatchQueue.global(qos: .utility).async {
            if let data = try? JSONEncoder().encode(value) { try? data.write(to: url, options: .atomic) }
        }
    }

    private func load<T: Decodable>(_ name: String) -> T? {
        guard let data = try? Data(contentsOf: Self.folder.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
