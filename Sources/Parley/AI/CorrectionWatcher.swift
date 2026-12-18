import AppKit
import ApplicationServices

/// After text is inserted, looks at the field a few seconds later. If the user fixed the spelling of a word
/// (e.g. "Kubernetes" for "cooper netties"), that word is added to the dictionary automatically.
@MainActor
final class CorrectionWatcher {
    static let shared = CorrectionWatcher()
    private var task: Task<Void, Never>?

    func watch(inserted: String) {
        task?.cancel()
        guard Settings.shared.autoLearnWords, TextInserter.hasAccessibility,
              let field = Self.focusedElement() else { return }
        let insertedWords = Self.words(inserted)
        guard !insertedWords.isEmpty else { return }

        task = Task { [weak self] in
            for delay in [6.0, 15.0] {
                try? await Task.sleep(for: .seconds(delay))
                if Task.isCancelled { return }
                guard let value = Self.value(field) else { return }
                self?.learn(from: insertedWords, now: Self.words(value))
            }
        }
    }

    private func learn(from inserted: [String], now: [String]) {
        let nowSet = Set(now.map { $0.lowercased() })
        let insertedSet = Set(inserted.map { $0.lowercased() })
        let removed = inserted.filter { !nowSet.contains($0.lowercased()) }
        let added = now.filter { !insertedSet.contains($0.lowercased()) }
        guard !removed.isEmpty, removed.count <= 3, !added.isEmpty else { return }

        for old in removed {
            // Pick the new word that looks most like a respelling of the old one.
            let best = added.map { ($0, Self.similarity(old.lowercased(), $0.lowercased())) }.max { $0.1 < $1.1 }
            guard let (word, score) = best, score >= 0.45, word.count >= 3, word != old else { continue }
            let looksSpecial = word.first?.isUppercase == true || word.contains(where: { $0.isNumber }) || word.dropFirst().contains(where: { $0.isUppercase })
            if looksSpecial || score >= 0.6 {
                DataStore.shared.addWord(word, soundsLike: old, auto: true)
            }
        }
    }

    // MARK: Helpers

    private static func words(_ s: String) -> [String] {
        s.components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_'")).inverted).filter { $0.count > 1 }
    }

    private static func similarity(_ a: String, _ b: String) -> Double {
        let a = Array(a), b = Array(b)
        if a.isEmpty || b.isEmpty { return 0 }
        var prev = Array(0...b.count)
        for i in 1...a.count {
            var cur = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return 1 - Double(prev[b.count]) / Double(max(a.count, b.count))
    }

    private static func focusedElement() -> AXUIElement? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute as CFString, &v) == .success,
              let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    private static func value(_ el: AXUIElement) -> String? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXValueAttribute as CFString, &v) == .success else { return nil }
        return v as? String
    }
}
