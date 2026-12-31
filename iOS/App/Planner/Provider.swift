import Foundation

/// Whose model plans the steps. Each one streams text, and that is all a plan needs.
enum ProviderKind: String, CaseIterable, Codable, Sendable {
    /// The owner's ChatGPT plan, through OpenAI's sign-in for apps like this one.
    case chatGPT
    /// Claude Code, Codex or Antigravity on the owner's Mac, signed in there as usual.
    case mac
    case openAI, claude, gemini, openRouter, openCodeGo
    /// Any address that speaks the same language as OpenAI's chat completions.
    case compatible

    var name: String {
        switch self {
        case .chatGPT: "ChatGPT plan"
        case .mac: "Your computer"
        case .openAI: "OpenAI API"
        case .claude: "Claude API"
        case .gemini: "Gemini API"
        case .openRouter: "OpenRouter"
        case .openCodeGo: "OpenCode Go"
        case .compatible: "Other server"
        }
    }
    var note: String {
        switch self {
        case .chatGPT: "Uses your ChatGPT subscription"
        case .mac: "Claude, Codex or Antigravity, signed in on your Mac or PC"
        case .openAI, .claude, .gemini, .openRouter, .openCodeGo: "Your own API key"
        case .compatible: "Ollama, LM Studio or anything similar"
        }
    }
    /// Who gets the picture of the screen.
    var maker: String {
        switch self {
        case .chatGPT, .openAI: "OpenAI"
        case .mac: "Your computer, and the service it is signed in to,"
        case .claude: "Anthropic"
        case .gemini: "Google"
        case .openRouter: "OpenRouter"
        case .openCodeGo: "OpenCode"
        case .compatible: "The server you chose"
        }
    }
    var base: String {
        switch self {
        case .chatGPT, .openAI: "https://api.openai.com/v1"
        case .claude: "https://api.anthropic.com/v1"
        case .gemini: "https://generativelanguage.googleapis.com/v1beta"
        case .openRouter: "https://openrouter.ai/api/v1"
        // Go keys only work on Go's address, not the pay-as-you-go Console one.
        case .openCodeGo: "https://opencode.ai/inference/go/openai/v1"
        case .compatible, .mac: ""
        }
    }
    /// Quick models, since every step waits for one. Empty means the first the
    /// service offers.
    var model: String {
        switch self {
        case .chatGPT, .compatible: ""
        case .mac: "claude:sonnet"
        case .openAI: "gpt-6.1-terra"
        case .claude: "claude-sonnet-5-6"
        case .gemini: "gemini-3.6-flash"
        case .openRouter: "anthropic/claude-sonnet-5.6"
        case .openCodeGo: "deepseek-v4.1-flash"
        }
    }
    var needsAddress: Bool { self == .compatible }
}

struct ProviderSetup: Codable, Equatable, Sendable {
    var model: String
    var base: String
    /// How long it thinks. Nil leaves the service's own choice.
    var effort: String?
    init(_ kind: ProviderKind) {
        model = kind.model
        base = kind.base
        effort = switch kind { case .openAI, .chatGPT: "none"; case .claude, .openRouter, .openCodeGo, .mac: "low"; case .gemini: "minimal"; case .compatible: nil }
    }
}

/// A model somebody can pick, with how hard it can think.
struct ModelChoice: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    /// Whose subscription answers, when a service offers several.
    var maker = ""
    var efforts = [String]()

    /// The last list a service gave, so names are there before it answers again.
    static func known(_ kind: ProviderKind) -> [Self] {
        UserDefaults.standard.data(forKey: "models." + kind.rawValue).flatMap { try? JSONDecoder().decode([Self].self, from: $0) } ?? []
    }
    static func keep(_ list: [Self], _ kind: ProviderKind) {
        if !list.isEmpty { UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: "models." + kind.rawValue) }
    }
    /// How hard to think, in words.
    static func level(_ effort: String?) -> String {
        switch effort {
        case nil: "Its own choice"
        case "none": "None"
        case "xhigh": "Extra high"
        case let word?: word.prefix(1).uppercased() + word.dropFirst()
        }
    }
}
extension ProviderBook {
    /// What answers now, for a small label.
    var label: String {
        let model = self[chosen].model
        guard let choice = ModelChoice.known(chosen).first(where: { $0.id == model }) else { return chosen.name }
        // Whose allowance it is matters once there is more than one.
        guard chosen == .mac, let account = MacAccounts.saved.use(String(model.prefix { $0 != ":" })), account.several else { return choice.name }
        return "\(choice.name) · \(account.one.name)"
    }
}

/// One sign-in on the Mac. The Mac tells its name, never a token or a folder.
struct MacAccount: Codable, Equatable, Identifiable, Sendable {
    /// Such as "codex", the way its models' names begin.
    var maker: String
    var service: String
    var account: String
    var name: String
    var email = ""
    var plan = ""
    var id: String { maker + ":" + account }
    var note: String { [email, plan].filter { !$0.isEmpty }.joined(separator: " · ") }
}
/// The Mac's accounts as it last told them, and the one to use for each service.
struct MacAccounts: Codable, Equatable, Sendable {
    var known = [MacAccount]()
    var chosen = [String: String]()
    var makers: [String] { known.reduce(into: []) { if !$0.contains($1.maker) { $0.append($1.maker) } } }
    func of(_ maker: String) -> [MacAccount] { known.filter { $0.maker == maker } }
    /// The one in use. A choice that has gone is still what the Mac is asked for, and it says so.
    func use(_ maker: String) -> (one: MacAccount, several: Bool)? {
        let all = of(maker), id = chosen[maker] ?? "main"
        return (all.first { $0.account == id } ?? (chosen[maker] == nil ? all.first : nil)).map { ($0, all.count > 1) }
    }
    private static let slot = "macAccounts"
    static var saved: Self {
        get { UserDefaults.standard.data(forKey: slot).flatMap { try? JSONDecoder().decode(Self.self, from: $0) } ?? Self() }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: slot) }
    }
}

/// What its owner set up. Keys are in the Keychain, not here.
struct ProviderBook: Codable, Equatable {
    var chosen = ProviderKind.chatGPT
    /// Takes over when the chosen one is out of allowance or can't be reached.
    var backup: ProviderKind?
    private var setups = [String: ProviderSetup]()
    subscript(kind: ProviderKind) -> ProviderSetup {
        get { setups[kind.rawValue] ?? ProviderSetup(kind) }
        set { setups[kind.rawValue] = newValue }
    }
    /// In the order they are asked.
    var order: [ProviderKind] { [chosen] + (backup.map { $0 == chosen ? [] : [$0] } ?? []) }

    private static let slot = "providers"
    static var saved: Self {
        get { UserDefaults.standard.data(forKey: slot).flatMap { try? JSONDecoder().decode(Self.self, from: $0) } ?? Self() }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: slot) }
    }
}

enum MemoryMode: String, Sendable { case off, device, computer }

struct MemoryFact: Codable, Equatable, Identifiable, Sendable {
    var id: String, text: String
    // Only device-local recaps carry a date. Never included in bridge requests.
    var recapDate: Date? = nil
}

/// One question to a model: the rules, what was said and done, and the screen.
struct ModelTurn: Sendable {
    struct Message: Equatable, Sendable, Codable {
        var owner: Bool
        var text: String
        var image: Data?
        init(owner: Bool, _ text: String, image: Data? = nil) { self.owner = owner; self.text = text; self.image = image }
    }
    var rules: String
    var messages: [Message]
    var session: String? = nil

    /// Prefix-cache-friendly compaction: preserves byte-identical history until the
    /// high-water mark (`> 60`), then drops an even-aligned block of old turns so
    /// the subsequent ~10 turns enjoy uninterrupted prefix cache hits without
    /// churning the prefix on every turn. Always keeps the active request at index 0.
    static func shortened(_ all: [Message], keeping request: Message?) -> [Message] {
        guard all.count > 60 else { return all }
        var rest = Array(all.suffix(40))
        while let first = rest.first, !first.owner { rest.removeFirst() }
        // Keep an even pair alignment so assistant/user cache breakpoints stay stable.
        if rest.count % 2 == 1, rest.count > 2 { rest.removeFirst(); while let first = rest.first, !first.owner { rest.removeFirst() } }
        guard let request, !rest.contains(request) else { return rest }
        return [request, Message(owner: false, #"{"do":"look"}"#)] + rest
    }
}

struct ProviderFault: Error, Equatable {
    enum Kind: Equatable, Sendable { case key, allowance, busy, model, request, service, unreachable }
    var kind: Kind
    /// A status or fixed code for the report. Never words from the service.
    var code: String
    /// Another service could still answer this.
    var passes: Bool { kind != .request }
}

/// How each service wants to be asked, and how its answer is read. No network here.
enum ProviderWire {
    static func request(_ kind: ProviderKind, _ setup: ProviderSetup, key: String, _ turn: ModelTurn) throws -> URLRequest {
        let body: [String: Any], path: String
        func messages(_ part: (ModelTurn.Message) -> [String: Any]) -> [[String: Any]] { turn.messages.map(part) }
        func picture(_ data: Data) -> String { "data:image/jpeg;base64," + data.base64EncodedString() }
        switch kind {
        case .chatGPT, .openAI:
            path = "/responses"
            var fields: [String: Any] = ["model": setup.model, "stream": true, "store": false, "instructions": turn.rules, "input": messages { message in
                var content: [[String: Any]] = [["type": message.owner ? "input_text" : "output_text", "text": message.text]]
                if let image = message.image { content.append(["type": "input_image", "image_url": picture(image)]) }
                return ["type": "message", "role": message.owner ? "user" : "assistant", "content": content]
            }]
            if let effort = setup.effort { fields["reasoning"] = ["effort": effort] }
            // A plan's requests refuse these fields.
            if kind == .openAI {
                fields["max_output_tokens"] = 4096
                if let session = turn.session, !session.isEmpty { fields["prompt_cache_key"] = session }
            }
            body = fields
        case .claude:
            path = "/messages"
            // Two rolling ephemeral breakpoints: one on the prior assistant turn (always
            // byte-identical to the previous call's cached prefix) and one on the newest
            // completed assistant turn, maximizing automatic prefix cache hits across turns.
            let cacheAt = turn.messages.count >= 2 ? turn.messages.count - 2 : -1
            let prevCacheAt = turn.messages.count >= 4 ? turn.messages.count - 4 : -1
            var fields: [String: Any] = ["model": setup.model, "stream": true, "max_tokens": 4096,
                                         "system": [["type": "text", "text": turn.rules, "cache_control": ["type": "ephemeral"]] as [String: Any]],
                                         "messages": turn.messages.enumerated().map { index, message -> [String: Any] in
                var content = [[String: Any]]()
                if let image = message.image { content.append(["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": image.base64EncodedString()]]) }
                var textPart: [String: Any] = ["type": "text", "text": message.text]
                if index == cacheAt || index == prevCacheAt { textPart["cache_control"] = ["type": "ephemeral"] }
                content.append(textPart)
                return ["role": message.owner ? "user" : "assistant", "content": content]
            }]
            if let effort = setup.effort { fields["output_config"] = ["effort": effort] }
            body = fields
        case .gemini:
            path = "/models/\(setup.model):streamGenerateContent?alt=sse"
            var fields: [String: Any] = ["systemInstruction": ["parts": [["text": turn.rules]]], "contents": messages { message in
                var parts: [[String: Any]] = [["text": message.text]]
                if let image = message.image { parts.append(["inlineData": ["mimeType": "image/jpeg", "data": image.base64EncodedString()]]) }
                return ["role": message.owner ? "user" : "model", "parts": parts]
            }]
            if let effort = setup.effort { fields["generationConfig"] = ["thinkingConfig": ["thinkingLevel": effort]] }
            body = fields
        case .openRouter, .compatible, .openCodeGo:
            path = "/chat/completions"
            let lowerModel = setup.model.lowercased()
            let anthropicCache = kind == .openRouter && (lowerModel.contains("anthropic/") || lowerModel.contains("claude"))
            let cacheAt = anthropicCache && turn.messages.count >= 2 ? turn.messages.count - 2 : -1
            let prevCacheAt = anthropicCache && turn.messages.count >= 4 ? turn.messages.count - 4 : -1
            let systemMsg: [String: Any] = anthropicCache
                ? ["role": "system", "content": [["type": "text", "text": turn.rules, "cache_control": ["type": "ephemeral"]] as [String: Any]]]
                : ["role": "system", "content": turn.rules]
            var fields: [String: Any] = ["model": setup.model, "stream": true, "messages": [systemMsg] + turn.messages.enumerated().map { index, message -> [String: Any] in
                let role = message.owner ? "user" : "assistant"
                if let image = message.image {
                    var textPart: [String: Any] = ["type": "text", "text": message.text]
                    if index == cacheAt || index == prevCacheAt { textPart["cache_control"] = ["type": "ephemeral"] }
                    return ["role": "user", "content": [textPart, ["type": "image_url", "image_url": ["url": picture(image)]]] as [[String: Any]]]
                }
                if index == cacheAt || index == prevCacheAt {
                    return ["role": role, "content": [["type": "text", "text": message.text, "cache_control": ["type": "ephemeral"]] as [String: Any]]]
                }
                return ["role": role, "content": message.text]
            }]
            if let effort = setup.effort { fields[kind == .openRouter ? "reasoning" : "reasoning_effort"] = kind == .openRouter ? ["effort": effort] as Any : effort }
            body = fields
        case .mac: throw ProviderFault(kind: .request, code: "no-address")
        }
        var request = try address(kind, setup, key: key, path, session: turn.session)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Deterministic sorted JSON keys preserve byte-identical automatic prefix caching.
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        return request
    }
    /// The models a key can use.
    static func list(_ kind: ProviderKind, _ setup: ProviderSetup, key: String) throws -> URLRequest { try address(kind, setup, key: key, kind == .gemini ? "/models?pageSize=200" : kind == .claude ? "/models?limit=100" : "/models") }

    private static func address(_ kind: ProviderKind, _ setup: ProviderSetup, key: String, _ path: String, session: String? = nil) throws -> URLRequest {
        // A key only ever goes to its own service. Only "Other server" has a free address.
        var base = kind.needsAddress ? setup.base.trimmingCharacters(in: .whitespacesAndNewlines) : kind.base
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + path), let host = url.host(), !host.isEmpty, allowed(url, key: key) else { throw ProviderFault(kind: .request, code: "address") }
        var request = URLRequest(url: url, timeoutInterval: 30)
        switch kind {
        case .claude:
            request.setValue(key, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        case .gemini: request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        default: if !key.isEmpty { request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization") }
        }
        if kind == .openRouter { request.setValue("Kestrel", forHTTPHeaderField: "X-Title") }
        if kind == .openCodeGo {
            // Go pins each conversation to the node holding its prompt cache and refuses requests without a stable session ID.
            let stable = session?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let id = stable.isEmpty ? UUID().uuidString : stable
            request.setValue(id.hasPrefix("ses_") ? id : "ses_" + id, forHTTPHeaderField: "x-opencode-session")
            let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
            request.setValue("Kestrel/" + version, forHTTPHeaderField: "User-Agent")
        }
        return request
    }
    /// Pictures of the screen don't cross the internet in the clear.
    static func allowed(_ url: URL, key: String) -> Bool {
        if url.scheme == "https" { return true }
        guard url.scheme == "http", let host = url.host()?.lowercased() else { return false }
        if host == "localhost" || host.hasSuffix(".local") || !host.contains(".") && !host.contains(":") { return true }
        let parts = host.split(separator: ".").compactMap { UInt8($0) }
        guard parts.count == 4, host.split(separator: ".").count == 4 else { return false }
        return parts[0] == 10 || parts[0] == 127 || parts[0] == 192 && parts[1] == 168 || parts[0] == 172 && (16...31).contains(parts[1])
    }

    enum Event: Equatable { case text(String), done }
    /// Reads one line of a stream. Nil is something to skip.
    static func read(_ kind: ProviderKind, _ line: String) throws -> Event? {
        guard line.hasPrefix("data:") else { return nil }
        let data = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if data == "[DONE]" { return .done }
        guard let event = (try? JSONSerialization.jsonObject(with: Data(data.utf8))) as? [String: Any] else { return nil }
        switch kind {
        case .chatGPT, .openAI:
            switch event["type"] as? String {
            case "response.output_text.delta": return (event["delta"] as? String).map(Event.text)
            case "response.completed": return .done
            case "response.failed", "response.incomplete", "error":
                let inner = (event["response"] as? [String: Any])?["error"] as? [String: Any] ?? event["error"] as? [String: Any] ?? event
                throw fault(200, code: inner["code"] as? String)
            default: return nil
            }
        case .claude:
            switch event["type"] as? String {
            case "content_block_delta": return ((event["delta"] as? [String: Any])?["text"] as? String).map(Event.text)
            case "message_stop": return .done
            case "error": throw fault(200, code: (event["error"] as? [String: Any])?["type"] as? String)
            default: return nil
            }
        case .gemini:
            if let error = event["error"] as? [String: Any] { throw fault(error["code"] as? Int ?? 500, code: error["status"] as? String) }
            let parts = (((event["candidates"] as? [[String: Any]])?.first?["content"]) as? [String: Any])?["parts"] as? [[String: Any]] ?? []
            // Thoughts are not the answer.
            let text = parts.filter { $0["thought"] as? Bool != true }.compactMap { $0["text"] as? String }.joined()
            return text.isEmpty ? nil : .text(text)
        case .openRouter, .compatible, .openCodeGo:
            if let error = event["error"] as? [String: Any] { throw fault(error["code"] as? Int ?? 500, code: error["type"] as? String) }
            let delta = ((event["choices"] as? [[String: Any]])?.first?["delta"]) as? [String: Any]
            guard let text = delta?["content"] as? String, !text.isEmpty else { return nil }
            return .text(text)
        case .mac: return nil
        }
    }
    static func fault(_ status: Int, body: Data) -> ProviderFault {
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        let error = json?["error"] as? [String: Any]
        return fault(status, code: error?["code"] as? String ?? error?["type"] as? String ?? error?["status"] as? String)
    }
    static func fault(_ status: Int, code: String?) -> ProviderFault {
        let name = String((code ?? "").filter { $0.isLetter || $0.isNumber || $0 == "_" }.prefix(60))
        let kind: ProviderFault.Kind = switch name {
        case "subscription_sharing_usage_limit_exceeded", "insufficient_quota", "billing_error", "usage_limit_reached", "GoUsageLimitError", "FreeUsageLimitError": .allowance
        case "subscription_sharing_invalid_user", "subscription_sharing_user_not_eligible", "chatpass_v2_scope_not_authorized", "invalid_api_key", "authentication_error", "permission_error", "UNAUTHENTICATED", "PERMISSION_DENIED": .key
        case "subscription_sharing_usage_unavailable", "overloaded_error", "rate_limit_error", "rate_limit_exceeded", "UNAVAILABLE", "RESOURCE_EXHAUSTED", "server_is_overloaded": .busy
        case "model_not_found", "not_found_error", "NOT_FOUND": .model
        default:
            switch status {
            case 401, 403: .key
            case 402: .allowance
            case 404: .model
            case 429, 503, 529: .busy
            case 400, 413, 422: .request
            default: .service
            }
        }
        return ProviderFault(kind: kind, code: name.isEmpty ? "HTTP \(status)" : name)
    }

    /// Names, identifiers and, where the service says, how hard each model can think.
    static func choices(_ kind: ProviderKind, _ data: Data) -> [ModelChoice] {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [] }
        let plain = ["none", "low", "medium", "high"]
        switch kind {
        case .chatGPT:
            return (json["models"] as? [[String: Any]] ?? []).filter { $0["visibility"] as? String == "list" }
                .compactMap { item in (item["slug"] as? String).map { ModelChoice(id: $0, name: item["display_name"] as? String ?? $0, efforts: plain) } }
        case .gemini:
            return (json["models"] as? [[String: Any]] ?? []).filter { ($0["supportedGenerationMethods"] as? [String])?.contains("generateContent") ?? true }
                .compactMap { item in (item["name"] as? String).map { ModelChoice(id: String($0.trimmingPrefix("models/")), name: item["displayName"] as? String ?? $0, efforts: ["minimal", "low", "medium", "high"]) } }
        case .openCodeGo:
            // Kestrel plans from pictures of the screen, so text-only, embedding and decision models don't fit.
            return (json["data"] as? [[String: Any]] ?? []).compactMap { item -> ModelChoice? in
                guard let id = item["id"] as? String else { return nil }
                if let type = item["type"] as? String, type != "chat" { return nil }
                if let input = (item["modalities"] as? [String: Any])?["input"] as? [String], !input.contains(where: { $0.hasPrefix("image") }) { return nil }
                let efforts = (((item["capabilities"] as? [String: Any])?["reasoning"] as? [String: Any])?["effort"] as? [String]) ?? []
                return ModelChoice(id: id, name: item["name"] as? String ?? id, efforts: efforts)
            }
        default:
            return (json["data"] as? [[String: Any]] ?? []).compactMap { item in
                (item["id"] as? String).map { ModelChoice(id: $0, name: item["display_name"] as? String ?? item["name"] as? String ?? $0, efforts: plain) }
            }
        }
    }
    /// Names and identifiers out of a list of models.
    static func models(_ kind: ProviderKind, _ data: Data) -> [(id: String, name: String)] {
        choices(kind, data).map { (id: $0.id, name: $0.name) }
    }
}
