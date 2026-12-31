import Foundation

/// What the settings page can do with a service. Interface tests replace this
/// file, so the page never touches a real key or network there.
@MainActor enum ProviderDesk {
    static func ready(_ kind: ProviderKind) -> Bool { ProviderVault.ready(kind) }
    /// Says what was wrong, or nothing once it is saved.
    static func save(_ text: String, for kind: ProviderKind, sharedMemory: Bool = false) async -> String? {
        do {
            if kind == .mac {
                let link = try MacPair(text)
                let pair: MacPair
                do { pair = try await link.traded(id: device, name: DeviceForm.name) } catch {
                    return switch (error as? ProviderFault)?.kind {
                    case .key: "That code was already used, or ran out. Show a new one on your computer."
                    case .busy: "Your computer is busy, or has no room for another device. You can remove one there."
                    default: link.away == nil ? "Couldn’t reach your computer. Is Kestrel running there, on the same Wi-Fi?" : "Couldn’t reach your computer. Is it awake, online and running Kestrel?"
                    }
                }
                // The code is spent now, so this is kept whatever comes next.
                try ProviderVault.write(try JSONEncoder().encode(pair), kind.rawValue)
                if sharedMemory, (try? await SharedMemory.ask(.init(), through: pair))?.on != true {
                    return "Connected. Now turn on Shared memory in Kestrel Settings on your computer."
                }
            } else { try ProviderVault.save(text, for: kind) }
            return nil
        } catch { return (error as? GlideError)?.message ?? "Couldn’t save it." }
    }
    /// So pairing again replaces this device on the computer's list instead of adding another.
    private static var device: String {
        if let id = UserDefaults.standard.string(forKey: "computer.device") { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: "computer.device")
        return id
    }
    /// Where a link leads, or nothing when it isn’t one of ours.
    static func address(of link: String) -> String? { (try? MacPair(link))?.host }
    static func remove(_ kind: ProviderKind) -> String? {
        do { try ProviderVault.remove(kind); return nil } catch { return (error as? GlideError)?.message ?? "Couldn’t remove it." }
    }
    static var memoryMode: MemoryMode {
        get { SharedMemory.phone.mode }
        set {
            SharedMemory.phone.select(newValue)
            UserDefaults.standard.set(newValue.rawValue, forKey: "memory.mode")
        }
    }
    static var summaries: Bool { SharedMemory.phone.device.summaries }
    static var allowChanges: Bool { SharedMemory.phone.device.allowChanges }
    static func configure(summaries: Bool, allowChanges: Bool) -> String? {
        SharedMemory.phone.configure(summaries: summaries, allowChanges: allowChanges)
    }
    static func saveMemory(_ text: String, replacing id: String?) async -> String? {
        await SharedMemory.phone.remember(text, replacing: id, owner: true)
    }
    /// The saved facts, or why there are none to show.
    static func memory() async -> (facts: [MemoryFact], note: String?) {
        let notes = SharedMemory.phone
        if notes.mode == .device { return (notes.facts, notes.device.error) }
        if notes.mode == .off { return ([], nil) }
        await notes.sync()
        let note: String? = switch notes.state {
        case .off: "Shared memory is off. Turn it on in Kestrel Settings on your computer."
        case .unreachable, .unknown: "Couldn’t reach your computer. This is the copy on this \(DeviceForm.name)."
        case .on, .unpaired: nil
        }
        return (notes.facts, note)
    }
    static func forget(_ id: String) async -> String? { await SharedMemory.phone.forget(id, owner: true) }
    static func models(_ kind: ProviderKind) async -> [ModelChoice] {
        let list = (try? await ModelLine.choices(kind)) ?? []
        ModelChoice.keep(list, kind)
        return list.isEmpty ? ModelChoice.known(kind) : list
    }
    /// Who is signed in on the Mac. The last answer stays when it can't be reached.
    static func accounts() async -> MacAccounts {
        guard let pair = MacPair.saved else { return MacAccounts() }
        do {
            for try await answer in MacLink.ask(pair, kind: "accounts", nil, model: "", effort: nil) {
                if case .accounts(let list) = answer, !list.isEmpty { MacAccounts.saved.known = list }
            }
        } catch {}
        return .saved
    }
    /// One real question with a small picture, timed.
    static func test(_ kind: ProviderKind) async -> String {
        var book = ProviderBook.saved
        book.chosen = kind
        book.backup = nil
        let line = ModelLine(book), start = ContinuousClock.now
        defer { line.close() }
        var reader = PlanReader(), first: Duration?
        do {
            let turn = ModelTurn(rules: PlanPrompt.rules(), messages: [.init(owner: true, "The owner says: tap the 6\nThe screen now:", image: ProviderPicture.keypad())])
            for try await text in line.ask(turn) {
                for raw in reader.add(text) {
                    first = first ?? ContinuousClock.now - start
                    guard case .tap(let target) = try PlanStep.read(raw).act, let spot = target.spot else { return "It answered, but didn’t tap." }
                    return ProviderPicture.six.contains(spot) ? String(format: "Works. First step after %.1f seconds.", first! / .seconds(1)) : "It answered, but tapped the wrong place."
                }
            }
            return "It answered, but not with a plan."
        } catch { return PlanCall.explain(error as? ProviderFault ?? ProviderFault(kind: .service, code: "test"), kind).message }
    }
}

extension SharedMemory {
    /// The one copy on this iPhone or iPad, for calls and for Settings.
    static let phone = SharedMemory(
        file: .applicationSupportDirectory.appending(path: "memory.json"),
        mode: UserDefaults.standard.string(forKey: "memory.mode").flatMap(MemoryMode.init(rawValue:))
            ?? (MacPair.saved == nil ? .off : .computer)
    ) { ask in
        guard let pair = MacPair.saved else { return nil }
        return try await SharedMemory.ask(ask, through: pair)
    }
}
