#if !targetEnvironment(simulator)
#error("Never build the isolated Flight doubles on a device")
#endif
import SwiftUI

// No account, browser, microphone, screen share, network or native input code.
struct AuthorizationPage: Identifiable {
    let url: URL
    let id = UUID()
}
struct LoginSheet: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Button("Close offline sign-in") { dismiss() }.accessibilityIdentifier("test.closeLogin")
    }
}
@MainActor @Observable final class OfflineAccount {
    var browserURL: URL?
}
// The device self-check is not part of this target.
struct SelfCheckView: View {
    let kind: Int
    let model: FlightModel
    let live: FlightLive
    var body: some View {
        if kind == 1 {
            NavigationStack {
                FlightView(model: model).navigationTitle("Test one tap").navigationBarTitleDisplayMode(.inline)
            }.task { try? await Task.sleep(for: .milliseconds(500)); model.test() }
        } else {
            Color.white.sheet(isPresented: .constant(true)) { FaultSheet(fault: .notFound, report: FlightPath.sample(.notFound)) }
        }
    }
}
/// Stills of screens that otherwise need taps to reach.
enum SelfCheck {
    static var requested: Int? {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("--test-open-tap") ? 1 : args.contains("--test-open-report") ? 2 : nil
    }
}

/// No key and no network here.
@MainActor enum ProviderDesk {
    private static var saved = Set<ProviderKind>()
    static func ready(_ kind: ProviderKind) -> Bool { saved.contains(kind) }
    static func save(_ text: String, for kind: ProviderKind, sharedMemory: Bool = false) async -> String? {
        guard text.hasPrefix("test-") else { return "That isn’t a key." }
        saved.insert(kind)
        return nil
    }
    static func address(of link: String) -> String? { link.hasPrefix("test-") ? "192.168.1.20" : nil }
    static func remove(_ kind: ProviderKind) -> String? { saved.remove(kind); return nil }
    static var memoryMode = MemoryMode.computer
    static var summaries = false, allowChanges = true
    static var local = [MemoryFact]()
    static var shared = [MemoryFact(id: "1", text: "The owner's name is Jun.")]
    static var current: [MemoryFact] {
        get { memoryMode == .device ? local : shared }
        set { if memoryMode == .device { local = newValue } else { shared = newValue } }
    }
    static func configure(summaries: Bool, allowChanges: Bool) -> String? {
        self.summaries = summaries
        self.allowChanges = allowChanges
        return nil
    }
    static func saveMemory(_ text: String, replacing id: String?) async -> String? {
        current.removeAll { $0.id == id }
        current.append(MemoryFact(id: UUID().uuidString, text: text))
        return nil
    }
    static func memory() async -> (facts: [MemoryFact], note: String?) { (current, nil) }
    static func forget(_ id: String) async -> String? {
        current.removeAll { id == "all" || $0.id == id }
        return nil
    }
    static func models(_ kind: ProviderKind) async -> [ModelChoice] {
        [ModelChoice(id: "claude:sonnet", name: "Sonnet", maker: "Claude Code", efforts: ["low", "medium", "high"]),
         ModelChoice(id: "antigravity:gemini-4-carbon", name: "Gemini Carbon", maker: "Antigravity", efforts: ["low", "medium", "high"]),
         ModelChoice(id: "careful", name: "Careful", efforts: ["none", "low"])]
    }
    static func accounts() async -> MacAccounts {
        MacAccounts.saved.known = [MacAccount(maker: "codex", service: "Codex", account: "main", name: "Personal", email: "me@example.com", plan: "Plus"),
                                   MacAccount(maker: "codex", service: "Codex", account: "work", name: "Work", email: "me@work.example", plan: "Team"),
                                   MacAccount(maker: "claude", service: "Claude Code", account: "main", name: "Main", email: "me@example.com", plan: "Pro")]
        return .saved
    }
    static func test(_ kind: ProviderKind) async -> String { "Works. First step after 1.2 seconds." }
}
enum RouterVault { static func read() -> String? { nil } }
enum RouterProbe {
    enum Outcome { case hit(seconds: Double), turned(pixels: Bool), missed, failed(String) }
    static func run(_ setup: RouterSetup) async -> Outcome { .hit(seconds: 1.2) }
}

/// The button in Control Center is not part of this target.
@MainActor enum ControlHost {
    static let setup = FlightModel(), live = FlightLive()
    static func press(_ target: CallDestination) async throws {}
    static func toggle() async throws -> Bool { false }
}

@MainActor final class FlightLive: ObservableObject {
    let account = OfflineAccount()
    let controls = CallControlSync(save: { _ in true }, reload: {}, requestIdleRead: { false }, idleWasRead: { true }, retry: {})
    @Published var phase: SoloPhase = .idle
    @Published var brain = Brain.plan
    func use(_ next: Brain) { brain = next }
    func refresh() {}
    func connect(key: String) async -> String? { "OpenRouter didn’t accept that key." }
    @Published var signedIn = ProcessInfo.processInfo.arguments.contains("--test-signed-in")
    @Published var signingIn = false
    @Published var fault: FlightFault? = ProcessInfo.processInfo.arguments.contains("--test-error") ? .vpnLost : nil
    var report: String { FlightPath.sample(fault) }
    var status = ""
    var level: Float = 0
    var events = 0
    var activeSeconds = 0
    var lastAnswer: String?
    @Published var ask: OwnerAsk?
    @Published var dive = DiveLog()
    @Published var heard: String?
    func allow(_ yes: Bool) { ask = nil; lastAnswer = yes ? "You said yes." : "You said no." }
    func reply(_ words: String) -> Bool { lastAnswer = "You wrote: " + words; objectWillChange.send(); return true }
    @Published var needsPairing=false
    private var didRepair=false
    private var didFail=false
    /// Setup checks by itself as it opens, which would clear the failure to look at.
    private var frozen=false
    @Published var installedHere=false
    @Published var checked=false
    var checking=false
    @Published var readyForLogin=false
    @Published var supportStep:SupportStep = .idle
    // Frozen presentation states for the disposable simulator. The production
    // target does not include this file or any launch-argument handlers.
    init() {
        let args = ProcessInfo.processInfo.arguments
        // Setup left unfinished by an earlier test starts a check by itself.
        if args.contains("--test-not-found") { UserDefaults.standard.set(true, forKey: "flight.completedSetup") }
        // Tests share one simulator, so a test that needs unfinished setup says so.
        if args.contains("--test-unfinished") { UserDefaults.standard.set(false, forKey: "flight.completedSetup") }
        // The same goes for one that needs the provider a new owner has.
        if args.contains("--test-first-provider") { ProviderBook.saved = ProviderBook() }
        guard let idx = args.firstIndex(of: "--test-preview"), args.indices.contains(idx + 1) else { return }
        let state = args[idx + 1]
        let completed = ["ready", "update", "warming", "sharing", "listening", "question", "asking", "reply", "interrupted", "diving", "surfaced", "hearing", "held"].contains(state)
        // Any entry of the catalogue, such as fault-31.
        if state.hasPrefix("fault-") {
            UserDefaults.standard.set(false, forKey:"flight.completedSetup")
            fault = FlightFault.all.first { state == "fault-\($0.code)" }
            precondition(fault != nil, "Unknown fault")
            if fault?.fix == .prepare { supportStep = .offer }
            frozen = true
            return
        }
        UserDefaults.standard.set(completed, forKey:"flight.completedSetup")
        switch state {
        case "guest", "paired", "ready": break
        case "update":
            let file = NewRelease.File(url: NewRelease.page, sha256: "", size: 1)
            UpdateNews.shared.pretend(NewRelease(build: 1_000, version: "1.0 alpha 5", mac: nil, windows: nil, ios: file))
        case "warming":
            phase = .waking
            status = "Starting the local connection…"
        case "sharing": phase = .sharing
        case "listening", "question", "asking":
            if state == "question" { lastAnswer = "The 7:30 and 8:15 tables are both free. Which one should I book?" }
            if state == "asking" { ask = OwnerAsk(["title": "Send “Running ten minutes late” to Sam in Messages"]) }
            phase = .live
            activeSeconds = 24
            level = 0.58
            events = 3
        case "diving", "surfaced":
            brain = .plan
            dive = DiveLog(asked: "Turn on dark mode")
            for step in ["Open Settings", "Tap Appearance"] { dive.start(step); dive.end(fine: true) }
            dive.start("Tap Dark")
            if state == "diving" { phase = .live; activeSeconds = 7; level = 0.2 }
            else { dive.end(fine: true); dive.over = true; lastAnswer = "Dark mode is on." }
        case "hearing": phase = .live; activeSeconds = 3; level = 0.6; heard = "Turn on dark"
        case "held":
            brain = .plan; phase = .live; activeSeconds = 9
            dive = DiveLog(asked: "Turn on dark mode"); dive.start("Open Settings"); dive.end(fine: true); dive.paused = true
        case "reply":
            lastAnswer = "83 × 17 is 1,411."
        case "interrupted":
            activeSeconds = 24
            fault = .vpnLost
        case "reconnect":
            needsPairing = true
            fault = .pairingRejected
        case "prepare": supportStep = .offer
        case "preparing", "signing", "installing", "verifying":
            phase = .waking
            checking = true
            switch state {
            case "signing": supportStep = .signing
            case "installing": supportStep = .installing
            case "verifying": supportStep = .verifying
            default: supportStep = .downloading(65)
            }
        case "finished", "connect":
            installedHere = true
            checked = true
            readyForLogin = true
        default: preconditionFailure("Unknown preview state")
        }
    }

    func pairingChanged(){if needsPairing {didRepair=true}; fault=nil; needsPairing=false;readyForLogin=false;checked=false;supportStep = .idle}
    func checkConnection(){
        if frozen {frozen=false;return}
        fault=nil
        if !didRepair && ProcessInfo.processInfo.arguments.contains("--test-repair") {
            needsPairing=true;fault = .pairingRejected
        } else if !didFail && ProcessInfo.processInfo.arguments.contains("--test-not-found") {
            didFail=true;fault = .notFound
        } else if ProcessInfo.processInfo.arguments.contains("--test-missing"){
            // The real app carries on into the download by itself.
            supportStep = .offer
            prepareControls()
        }else{
            checked=true; readyForLogin=true
        }
    }
    func prepareControls(){
        precondition(phase == .idle && supportStep == .offer)
        if ProcessInfo.processInfo.arguments.contains("--test-progress") {
            phase = .waking;checking=true;supportStep = .downloading(65)
            return
        }
        fault=nil;installedHere=true; supportStep = .idle;checked=true;readyForLogin=true
    }
    func foreground() {}
    func locked() { stop() }
    func start() {
        precondition(signedIn && !signingIn && phase == .idle)
        phase = .sharing
    }
    func stop() { phase = .idle;checking=false;supportStep = .idle }
    func signIn(_ next: Brain? = nil) {
        precondition(!signedIn && !signingIn && phase == .idle)
        if let next { use(next) }
        signingIn = true
        account.browserURL = URL(string: "about:blank")
    }
    func cancelSignIn() { signingIn = false; account.browserURL = nil }
    func signOut() { signedIn = false }
    func dismissError() { fault = nil }
    func clear() { lastAnswer = nil; checked = false; dismissError() }
}

/// The page about the computer only asks whether it can be reached from outside.
struct MacPair {
    static var saved: MacPair?
    var away: String?
}
