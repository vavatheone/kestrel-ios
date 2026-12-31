import AVFAudio
import SwiftUI
import UserNotifications

/// What to do once the page has closed. Setup needs the screen to itself.
enum SettingsStep { case signIn, plan, router, pair, test, check, guide, forget }

enum ActionButton {
    static let steps = "In iPhone Settings, open Action Button, swipe to Controls and choose Kestrel. Press it from any app to start a call and again to end it. You can also say “Hey Siri, start Kestrel.”"
}

enum ControlButton {
    static let steps = "Open Control Center, tap +, then Add a Control and choose Kestrel. Press it from any app and start talking. Press it again to end the call."
}

/// How answers sound. Kept on this phone.
enum SpeechChoice {
    static let speaks = "flight.speaks", speaker = "flight.speaker", strikes = "flight.voiceStrikes", listens = "flight.listensWhileSpeaking"
    static var aloud: Bool { UserDefaults.standard.bool(forKey: speaks) }
    /// The microphone stays open while Kestrel speaks.
    static var open: Bool { UserDefaults.standard.object(forKey: listens) as? Bool ?? true }
}

struct SettingsPage: View {
    let paired: Bool
    let signedIn: Bool
    let canSignIn: Bool
    let brain: Brain
    let changed: () -> Void
    let go: (SettingsStep) -> Void
    let signOut: () -> Void
    let close: () -> Void
    @Environment(\.scenePhase) private var scene
    @State private var microphone = AVAudioApplication.shared.recordPermission
    @State private var alerts: UNAuthorizationStatus?
    @State private var choosing = false
    @State private var helping = false
    @State private var updating = false
    @State private var mix = RouterSetup.saved
    @AppStorage(SharePanel.key) private var presses = true
    @AppStorage(ControlVPN.key) private var switchVPN = ControlVPN.defaultValue
    @AppStorage(CellularHandoff.preference) private var cellularShortcut = false
    /// iOS hasn't asked yet, or hasn't said.
    private var unknown: Bool { alerts == nil || alerts == .notDetermined }

    var body: some View {
        FlightPage(title: "Settings", close: close) {
            SettingsSummary(paired: paired, signedIn: signedIn, muted: microphone == .denied, brain: brain)
            FlightSection {
                Status(title: "This \(DeviceForm.name)", state: paired ? "Paired" : "Pair", good: paired,
                    id: "settings.pair") { go(.pair) }
                Button { choosing = true } label: {
                    FlightRow(title: "Your AI", note: "\(brain == .plan ? "Plans with \(brain.account)" : brain.routed ? "Your own mix with \(mix.hands.name)" : "Skydive by OpenAI")") { RowArrow() }
                }
                .buttonStyle(RowButton()).accessibilityIdentifier("settings.brain")
                if brain == .plan {
                    NavigationLink { MemoryPage(changed: changed) } label: {
                        FlightRow(title: "Memory", note: "Manage facts and conversation summaries") { RowArrow() }
                    }
                    .buttonStyle(RowButton()).accessibilityIdentifier("settings.memory")
                }
                Status(title: LocalizedStringKey(brain.account), state: signedIn ? "Connected" : "Connect", good: signedIn,
                    id: "account") { go(canSignIn ? .signIn : paired ? .guide : .pair) }
                Status(title: "Microphone", note: microphone == .undetermined ? "\(DeviceForm.os) asks when you start your first call" : nil, state: microphone == .granted ? "On" : microphone == .denied ? "Turn on" : nil,
                    good: microphone == .granted ? true : microphone == .denied ? false : nil, leaves: true, id: "settings.mic",
                    action: AppSettings.open)
                Status(title: "Notifications", note: "So \(brain.name) can ask you things while you use other apps",
                    state: alerts == .authorized ? "On" : unknown ? nil : "Turn on",
                    good: alerts == .authorized ? true : unknown ? nil : false, leaves: true, id: "notifications",
                    action: AppSettings.notifications)
            }
            SettingsVoice()
            FlightSection(title: "Starting and stopping") {
                Switch(title: "Share the screen for me", note: "Kestrel presses Share Entire Screen when a call starts", on: $presses)
                    .accessibilityIdentifier("flight.press")
                StayChoice(brain: brain)
                Switch(title: "Start on cellular with Shortcuts", note: "Runs Kestrel Cellular Start when controls need Airplane Mode", on: $cellularShortcut)
                    .accessibilityIdentifier("flight.cellularShortcut")
                DisclosureGroup {
                    Text("Create Kestrel Cellular Start in Shortcuts. Confirm Kestrel Cellular Start with Shortcut Input. If true, set Airplane Mode on, run Wait for Kestrel Controls with Shortcut Input, set Airplane Mode off, then run Finish Kestrel Cellular Start with Shortcut Input.")
                } label: {
                    FlightRow(title: "Set up the cellular shortcut")
                }
                .disclosureGroupStyle(FlightDisclosure())
                Outside(title: "Cellular guide", note: "Every step, with how to test it",
                    link: URL(string: "https://github.com/afreedy/kestrel-ios/blob/main/Docs/CellularShortcut.md")!)
                if !DeviceForm.pad {
                    DisclosureGroup { Text(ActionButton.steps) } label: {
                        FlightRow(title: "Action button", note: "Start a call with one press")
                    }
                    .disclosureGroupStyle(FlightDisclosure()).accessibilityIdentifier("flight.action")
                }
                DisclosureGroup { Text(ControlButton.steps) } label: {
                    FlightRow(title: "Control Center", note: "Start a call without leaving your app")
                }
                .disclosureGroupStyle(FlightDisclosure()).accessibilityIdentifier("flight.control")
                Switch(title: "Replace another VPN", note: "For calls from Control Center", on: $switchVPN)
                KeyboardChoice()
            }
            if paired {
                FlightSection(title: "Something not working?",
                    footer: "Checks use a local VPN that may disconnect another VPN. No screen sharing or call.") {
                    Step(title: "Check connection", note: "See if this \(DeviceForm.name) can be controlled", id: "check") { go(.check) }
                    Step(title: "Test one tap", note: "Watch Kestrel tap a target", id: "test") { go(.test) }
                    Step(title: "Pair again", note: "If \(DeviceForm.os) stopped accepting this pairing", id: "settings.repair") { go(.pair) }
                    Step(title: "Setup guide", note: "Go through setup from the start", id: "guide") { go(.guide) }
                    Outside(title: "Fix a problem", note: "Look up a code such as MD-31",
                        link: FlightFault.guide)
                }
            } else {
                FlightSection(title: "Something not working?") {
                    Step(title: "Setup guide", note: "Go through setup from the start", id: "guide") { go(.guide) }
                    Outside(title: "Fix a problem", note: "Look up a code such as MD-31",
                        link: FlightFault.guide)
                }
            }
            SettingsPrivacy(paired: paired, signedIn: signedIn, brain: brain, forget: { go(.forget) }, signOut: signOut)
            FlightSection(title: "About") {
                if let new = UpdateNews.shared.new {
                    Button { updating = true } label: { FlightRow(title: "Kestrel \(new.version) is out", note: "See how to install it") { RowArrow() } }
                        .buttonStyle(RowButton()).accessibilityIdentifier("flight.settings.update")
                }
                Button { helping = true } label: { FlightRow(title: "How it works") { RowArrow() } }
                    .buttonStyle(RowButton()).accessibilityIdentifier("flight.help")
                Outside(title: "The bird", note: "American Kestrel by Andy Reago & Chrissy McClarren, CC BY 2.0. Cut out and animated.",
                    link: URL(string: "https://commons.wikimedia.org/wiki/File:American_Kestrel_(32312986168).jpg")!)
            }
            if let over = Expiry.own {
                Text("Signed with a free Apple account. Install it again before \(over.formatted(date: .abbreviated, time: .shortened)) to keep using it.").font(.footnote).foregroundStyle(FlightPalette.detail)
                    .frame(maxWidth: .infinity).multilineTextAlignment(.center)
            }
            Text("Kestrel \(Bundle.main.version)").font(.footnote).foregroundStyle(FlightPalette.detail)
                .frame(maxWidth: .infinity).textSelection(.enabled)
        }
        .sheet(isPresented: $updating) { if let new = UpdateNews.shared.new { UpdatePage(release: new) { updating = false } } }
        .sheet(isPresented: $helping) { HelpPage { helping = false } }
        .sheet(isPresented: $choosing, onDismiss: { mix = .saved }) {
            YourAIPage(brain: brain, signIn: { choosing = false; go(.plan) }, changed: changed) { choosing = false }
        }
        .task(id: scene) {
            guard scene == .active else { return }
            microphone = AVAudioApplication.shared.recordPermission
            alerts = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        }
    }
}

/// The one answer most people open this page for.
private struct SettingsSummary: View {
    let paired: Bool
    let signedIn: Bool
    let muted: Bool
    let brain: Brain
    private var words: LocalizedStringKey {
        if !paired { return "Pair this \(DeviceForm.name) first" }
        if !signedIn { return "Connect \(brain.account) to start talking" }
        return muted ? "The microphone is off" : "Ready to go"
    }
    var body: some View {
        Text(words).font(FlightFont.serif(32)).tracking(-0.4).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
}

/// How long the screen stays shared once nothing is asked. iOS wants a yes for
/// every new session, so a longer one means fewer of those.
private struct StayChoice: View {
    let brain: Brain
    @AppStorage(QuietLimit.key) private var minutes = -1
    var body: some View {
        FlightRow(title: "Stay on between requests", note: "Starting again takes a few seconds") {
            Picker("Stay on between requests", selection: Binding(get: { QuietLimit.minutes(minutes, brain) }, set: { minutes = $0 })) {
                ForEach([2, 5, 15, 30, 60], id: \.self) { Text("\($0) min").tag($0) }
                Text("Until I stop it").tag(0)
            }
            .labelsHidden().tint(FlightPalette.action).accessibilityIdentifier("flight.stay")
        }
    }
}

/// Something that is either in order or one tap from it.
private struct Status: View {
    let title: LocalizedStringKey
    var note: LocalizedStringKey?
    let state: LocalizedStringKey?
    /// Nil while there is nothing to say yet.
    let good: Bool?
    var leaves = false
    let id: String
    let action: () -> Void

    private var row: some View {
        FlightRow(title: title, note: good == true ? nil : note) {
            if let state {
                HStack(spacing: 6) {
                    if good == true { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
                    Text(state)
                    if good == false { RowArrow(leaves: leaves) }
                }
                .font(.subheadline.weight(.medium)).foregroundStyle(good == true ? FlightPalette.good : FlightPalette.action)
            }
        }
    }
    var body: some View {
        if good == false {
            Button(action: action) { row }.buttonStyle(RowButton()).accessibilityIdentifier("flight." + id)
        } else {
            row.accessibilityElement(children: .combine)
        }
    }
}

private struct KeyboardChoice: View {
    @AppStorage(TypingLayout.preference) private var selected = TypingLayout.defaultID
    @State private var choosing = false
    @State private var query = ""

    var body: some View {
        Button { choosing = true } label: {
            FlightRow(title: "Keyboard", note: LocalizedStringKey(TypingLayout.selected(selected).name)) { RowArrow() }
        }
        .buttonStyle(RowButton()).accessibilityIdentifier("flight.keyboard")
        .sheet(isPresented: $choosing, onDismiss: { query = "" }) {
            NavigationStack {
                List {
                    Section {
                        choice(.screen)
                    } footer: {
                        Text("Taps the keys you see. Slower, but works in any language.")
                    }
                    Section("Match your \(DeviceForm.name)’s keyboard") {
                        ForEach(TypingLayout.layouts.filter {
                            query.isEmpty || $0.name.localizedStandardContains(query) || $0.id.hasPrefix(query.lowercased())
                        }) { choice($0) }
                    }
                }
                .navigationTitle("Keyboard")
                .searchable(text: $query, prompt: "Find a layout")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { choosing = false } } }
            }
        }
    }

    private func choice(_ layout: TypingLayout) -> some View {
        Button {
            selected = layout.id
            choosing = false
        } label: {
            HStack {
                Text(verbatim: layout.name).foregroundStyle(.primary)
                Spacer()
                if layout.id == selected { Image(systemName: "checkmark") }
            }
        }
        .accessibilityAddTraits(layout.id == selected ? .isSelected : [])
    }
}

private struct SettingsVoice: View {
    @AppStorage(SpeechChoice.speaks) private var speaks = false
    @AppStorage(SpeechChoice.listens) private var listens = true
    var body: some View {
        FlightSection(title: "Voice") {
            SpeakSwitch()
            if speaks {
                SpeakerChoice()
                Switch(title: "Listen while speaking", note: "Talk over the answers any time", on: $listens)
            }
            ContactNamesSwitch()
        }
    }
}

/// Asks for Contacts when it is turned on.
private struct ContactNamesSwitch: View {
    @AppStorage(PeopleNames.key) private var on = false
    @State private var refused = false
    var body: some View {
        Switch(title: "Use names from Contacts", note: refused ? "Allow Contacts for Kestrel in \(DeviceForm.os) Settings first" : "Helps Kestrel write people’s names right. Your contacts stay on this \(DeviceForm.name).",
            on: Binding(get: { on }, set: { want in
                refused = false
                guard want else { on = false; return }
                Task { on = await PeopleNames.allow(); refused = !on }
            }))
            .accessibilityIdentifier("flight.contacts")
    }
}

/// Each one says a few words when picked.
private struct SpeakerChoice: View {
    @Bindable private var voice = BetterVoice.shared
    var body: some View {
        if voice.state == .ready {
            FlightRow(title: "Who speaks", note: LocalizedStringKey(BetterVoice.speakers.first { $0.id == voice.speaker }?.about ?? "")) {
                Menu {
                    Picker("Who speaks", selection: $voice.speaker) {
                        ForEach(BetterVoice.speakers, id: \.id) { one in Text("\(one.name) · \(one.about)").tag(one.id) }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(BetterVoice.speakers.first { $0.id == voice.speaker }?.name ?? "")
                        Image(systemName: "chevron.up.chevron.down").font(.caption2).accessibilityHidden(true)
                    }
                    .foregroundStyle(FlightPalette.action)
                }
                .accessibilityIdentifier("flight.speaker")
            }
        }
    }
}

/// Turning it on gets the voice ready. Nobody has to decide about that.
struct SpeakSwitch: View {
    @AppStorage(SpeechChoice.speaks) private var speaks = false
    private let voice = BetterVoice.shared
    var body: some View {
        Switch(title: "Speak replies", note: speaks ? LocalizedStringKey(voice.note) : "Hear the answers", on: $speaks)
            .monospacedDigit()
            .accessibilityIdentifier("flight.speak")
            .onChange(of: speaks) { if speaks { voice.forgive() } }
            .task(id: speaks) { if speaks { voice.get() } }
    }
}

struct Switch: View {
    let title: LocalizedStringKey
    let note: LocalizedStringKey
    @Binding var on: Bool
    var body: some View {
        FlightRow(title: title, note: note) {
            Toggle(title, isOn: $on).labelsHidden().tint(FlightPalette.good)
        }
    }
}

private struct Step: View {
    let title: LocalizedStringKey
    let note: LocalizedStringKey
    let id: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            FlightRow(title: title, note: note) { RowArrow() }
        }
        .buttonStyle(RowButton()).accessibilityIdentifier("flight." + id)
    }
}

private struct Outside: View {
    let title: LocalizedStringKey
    var note: LocalizedStringKey?
    let link: URL
    var body: some View {
        Link(destination: link) {
            FlightRow(title: title, note: note) { RowArrow(leaves: true) }
        }
        .buttonStyle(RowButton())
    }
}

private struct SettingsPrivacy: View {
    let paired: Bool
    let signedIn: Bool
    let brain: Brain
    let forget: () -> Void
    let signOut: () -> Void
    @State private var leaving = false
    @State private var removing = false
    var body: some View {
        FlightSection(title: "Account and privacy",
            footer: brain != .skydive
                ? "What your calls send and cost is under Your AI. Kestrel is an independent app."
                : "Calls use your ChatGPT allowance. Kestrel is an independent app. Its experimental sign-in may appear as Codex.") {
            Outside(title: "Privacy", note: "What is shared, and with whom",
                link: URL(string: "https://github.com/afreedy/kestrel-ios/blob/main/PRIVACY.md")!)
            if signedIn {
                Button { leaving = true } label: {
                    FlightRow(title: "Sign out of \(brain.account)")
                }
                .buttonStyle(RowButton()).accessibilityIdentifier("flight.logout")
                .confirmationDialog("Sign out of Kestrel?", isPresented: $leaving, titleVisibility: .visible) {
                    Button("Sign out", role: .destructive, action: signOut)
                }
            }
            if paired {
                Button { removing = true } label: {
                    FlightRow(title: "Remove pairing")
                }
                .buttonStyle(RowButton()).accessibilityIdentifier("flight.forget")
                .confirmationDialog("Remove the pairing and local VPN?", isPresented: $removing, titleVisibility: .visible) {
                    Button("Remove pairing", role: .destructive, action: forget)
                } message: {
                    Text("Kestrel can’t control this \(DeviceForm.name) until you pair again.")
                }
            }
        }
    }
}

private extension Bundle {
    var version: String {
        let read = { (key: String) in self.object(forInfoDictionaryKey: key) as? String ?? "" }
        return "\(read("CFBundleShortVersionString")) (\(read("CFBundleVersion")))"
    }
}
