import Foundation

/// A separate file, never part of a SharedMemory.Ask, even when pairing later.
struct DeviceMemory {
    private struct Store: Codable {
        var items = [MemoryFact]()
        var summaries = false
        var allowChanges = true
    }
    private var store = Store()
    private let file: URL?
    private(set) var error: String?
    var items: [MemoryFact] { store.items }
    var summaries: Bool { store.summaries }
    var allowChanges: Bool { store.allowChanges }

    init(file: URL?) {
        self.file = file
        guard let file else { return }
        do {
            store = try JSONDecoder().decode(Store.self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            // First use.
        } catch {
            self.error = "Couldn’t open device memory. Reopen Kestrel before making changes."
        }
    }

    /// Keep the last good copy on any disk or decoding error.
    private mutating func commit(_ next: Store) -> String? {
        if let error { return error }
        if let file {
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                let data = try JSONEncoder().encode(next)
                #if os(iOS)
                try data.write(to: file, options: [.atomic, .completeFileProtection])
                #else
                try data.write(to: file, options: .atomic)
                #endif
            } catch { return "Couldn’t save device memory. Try again with the device unlocked." }
        }
        store = next
        return nil
    }

    mutating func configure(summaries: Bool, allowChanges: Bool) -> String? {
        var next = store
        next.summaries = summaries
        next.allowChanges = allowChanges
        return commit(next)
    }

    mutating func save(_ text: String, replacing id: String? = nil, recap: Date? = nil) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.utf16.count <= 500 else { return "Enter 1 to 500 characters." }
        var next = store
        if let id {
            guard next.items.contains(where: { $0.id == id }) else { return "That memory no longer exists." }
        }
        if next.items.contains(where: { $0.id != id && $0.text.caseInsensitiveCompare(value) == .orderedSame }) {
            return id == nil ? nil : "That memory already exists."
        }
        if let id, let index = next.items.firstIndex(where: { $0.id == id }) {
            next.items[index].text = value
        } else {
            if recap != nil {
                let older = next.items.indices.filter { next.items[$0].recapDate != nil }
                if older.count >= 100, let first = older.first { next.items.remove(at: first) }
            } else if next.items.lazy.filter({ $0.recapDate == nil }).count >= 1000 {
                return "Device memory is full. Delete a fact first."
            }
            next.items.append(.init(id: String(UUID().uuidString.prefix(12)).lowercased(), text: value, recapDate: recap))
        }
        return commit(next)
    }

    mutating func forget(_ id: String) -> String? {
        var next = store
        next.items.removeAll { id == "all" || $0.id == id }
        if id != "all", next.items.count == items.count { return "Nothing saved has that id." }
        return commit(next)
    }

    /// Accept only a short model-written recap, never the transcript, screen or raw plan.
    mutating func summarize(_ line: String, request: String, on date: Date = Date()) {
        guard summaries, let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let action = object["do"] as? String, ["answer", "done"].contains(action),
              let recap = object["recap"] as? String, recap.count <= 240, !recap.contains(where: \.isNewline),
              !Self.sensitive(request), !Self.sensitive(recap) else { return }
        _ = save(recap, recap: date)
    }

    static func sensitive(_ text: String) -> Bool {
        let pattern = #"\b(password|passcode|pin|otp|cvv|cvc|iban|secret|token|api[ _-]?key|verification code|codice di verifica|carta di credito|chiave api|parola d'ordine)\b|\d(?:[ -]?\d){5,}|[A-Za-z0-9_=-]{28,}"#
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Rank distinct words, preferring rarer matches and breaking ties by recency.
    /// Always leave a little room for new preferences and conversational follow-ups.
    static func relevant(_ items: [MemoryFact], to request: String) -> String {
        let ignored: Set<String> = ["the","and","you","can","for","what","was","are","that","owner",
                                    "have","remember","about","che","per","del","della","una","sono","come","ricordi"]
        func words(_ s: String) -> Set<String> {
            let plain = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            return Set(plain.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter {
                ($0.count >= 3 || $0.contains(where: \.isNumber)) && !ignored.contains($0)
            })
        }
        let query = words(request)
        let hits = items.map { words($0.text).intersection(query) }
        var counts = [String: Int]()
        for set in hits { for term in set { counts[term, default: 0] += 1 } }
        let scores = hits.map { set in set.reduce(0.0) { $0 + 1.0 / Double(counts[$1] ?? 1) } }
        let order = items.indices.sorted { scores[$0] == scores[$1] ? $0 > $1 : scores[$0] > scores[$1] }
        var lines = [String](), budget = 2200
        for index in order {
            if lines.count >= 10 || (scores[index] == 0 && lines.count >= 3) { break }
            let fact = items[index]
            let date = fact.recapDate.map { "Conversation \($0.formatted(date: .abbreviated, time: .omitted)): " } ?? ""
            let line = "[\(fact.id)] " + date + fact.text.split(whereSeparator: \.isNewline).joined(separator: " ")
            guard line.count + 1 <= budget else { continue }
            lines.append(line)
            budget -= line.count + 1
        }
        return lines.joined(separator: "\n")
    }
}
