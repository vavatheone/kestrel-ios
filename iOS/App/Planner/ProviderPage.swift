import SwiftUI
import UIKit

/// Which service plans the steps.
struct ProviderSections: View {
    /// Leaves this page to sign in with ChatGPT.
    let signIn: () -> Void
    let changed: () -> Void
    @State private var book = ProviderBook.saved
    @State private var accounts = MacAccounts.saved

    var body: some View {
        if ProviderDesk.ready(book.chosen) {
            FlightSection(title: "Model", footer: "Less thinking means quicker steps.") {
                ModelRows(kind: book.chosen, setup: $book[book.chosen]).padding(.vertical, 6)
            }
            .id("\(book.chosen) \(accounts.chosen)")
        }
        if book.chosen == .mac, ProviderDesk.ready(.mac) { MacAccountRows(accounts: $accounts, model: book[.mac].model) }
        FlightSection(title: "Who plans", footer: "\(book.chosen.maker) gets a picture of your screen and your words as text. Your voice stays on this \(DeviceForm.name).") {
            ForEach(ProviderKind.allCases, id: \.self) { kind in
                NavigationLink { ProviderDetail(kind: kind, book: $book, signIn: signIn, changed: changed) } label: {
                    FlightRow(title: LocalizedStringKey(kind.name), note: LocalizedStringKey(kind.note)) {
                        Text(book.chosen == kind ? "In use" : ProviderDesk.ready(kind) ? "Connected" : "").font(.subheadline.weight(.medium)).foregroundStyle(FlightPalette.good)
                        RowArrow()
                    }
                }
                .buttonStyle(RowButton()).accessibilityIdentifier("provider." + kind.rawValue)
            }
        }
        FlightSection(footer: "Takes over when the first is out of allowance or can’t be reached. It then gets your screen too.") {
            LabeledContent("Backup") {
                Picker("Backup", selection: $book.backup) {
                    Text("None").tag(ProviderKind?.none)
                    ForEach(ProviderKind.allCases.filter { $0 != book.chosen && ProviderDesk.ready($0) }, id: \.self) { Text($0.name).tag(ProviderKind?.some($0)) }
                }
                .labelsHidden().accessibilityIdentifier("provider.backup")
            }
            .padding(.vertical, 6)
        }
        .onChange(of: book) { _, next in ProviderBook.saved = next; changed() }
    }
}

/// Which sign-in on the Mac answers, for each service there.
private struct MacAccountRows: View {
    @Binding var accounts: MacAccounts
    /// Such as "codex:gpt-6.3-astra".
    let model: String
    var body: some View {
        FlightSection(title: "Accounts on your computer", footer: "These are signed in on your computer. To add one, open Kestrel Settings there.") {
            if accounts.known.isEmpty { Text("Looking on your computer…").font(.subheadline).foregroundStyle(FlightPalette.detail).padding(.vertical, 14) }
            ForEach(accounts.makers, id: \.self) { maker in row(maker) }
        }
        .task { accounts = await ProviderDesk.accounts() }
    }
    private func row(_ maker: String) -> some View {
        let all = accounts.of(maker), use = accounts.use(maker)
        return FlightRow(title: LocalizedStringKey(all[0].service), note: "\(use.map { [$0.one.note, model.hasPrefix(maker + ":") ? "In use" : ""].filter { !$0.isEmpty }.joined(separator: " · ") } ?? "Signed out on your computer. Pick another.")") {
            if all.count < 2, let use { Text(use.one.name).font(.subheadline).foregroundStyle(FlightPalette.detail) } else { Menu {
                Picker(all[0].service, selection: Binding(get: { use?.one.account ?? "" }, set: { accounts.chosen[maker] = $0; MacAccounts.saved = accounts })) {
                    ForEach(all) { one in Text([one.name, one.note].filter { !$0.isEmpty }.joined(separator: " · ")).tag(one.account) }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(use?.one.name ?? "Pick").lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2).accessibilityHidden(true)
                }
                .foregroundStyle(FlightPalette.ink)
            }
            .accessibilityIdentifier("account." + maker) }
        }
    }
}

/// Which model, and how hard it thinks. Only levels that model has.
private struct ModelRows: View {
    let kind: ProviderKind
    @Binding var setup: ProviderSetup
    @State private var list = [ModelChoice]()
    @State private var asking = false
    private var chosen: ModelChoice? { list.first { $0.id == setup.model } }
    private var makers: [String] { list.reduce(into: []) { if !$0.contains($1.maker) { $0.append($1.maker) } } }
    private var efforts: [String] { chosen?.efforts ?? ["low", "medium", "high"] }

    var body: some View {
        LabeledContent("Model") {
            Menu {
                if setup.model.isEmpty { Text("Quickest") }
                if makers.count > 1 {
                    // One list of everything would bury the last service.
                    ForEach(makers, id: \.self) { maker in Menu(maker.isEmpty ? "Others" : maker) { picker(list.filter { $0.maker == maker }) } }
                } else { picker(list) }
            } label: { value(chosen.map { $0.maker.isEmpty ? $0.name : "\($0.name) · \($0.maker)" } ?? (setup.model.isEmpty ? "Quickest" : setup.model)) }
                .disabled(list.isEmpty).accessibilityIdentifier("model.pick")
        }
        .frame(minHeight: 44)
        LabeledContent("Thinking") {
            Menu {
                Picker("Thinking", selection: $setup.effort) {
                    Text(ModelChoice.level(nil)).tag(String?.none)
                    ForEach(efforts, id: \.self) { Text(ModelChoice.level($0)).tag(String?.some($0)) }
                }
            } label: { value(ModelChoice.level(setup.effort)) }
                .disabled(efforts.isEmpty).accessibilityIdentifier("model.effort")
        }
        .frame(minHeight: 44)
        .onChange(of: setup.model) {
            // A level the new model doesn't have would be refused.
            if let efforts = chosen?.efforts, let effort = setup.effort, !efforts.contains(effort) { setup.effort = efforts.first }
        }
        .task {
            list = ModelChoice.known(kind)
            asking = true
            list = await ProviderDesk.models(kind)
            asking = false
        }
        if asking, list.isEmpty { ProgressView().frame(maxWidth: .infinity) }
    }
    private func picker(_ models: [ModelChoice]) -> some View {
        Picker("Model", selection: $setup.model) { ForEach(models) { Text($0.name).tag($0.id) } }.pickerStyle(.inline).labelsHidden()
    }
    private func value(_ words: String) -> some View {
        HStack(spacing: 5) {
            Text(words).lineLimit(1).truncationMode(.middle)
            Image(systemName: "chevron.up.chevron.down").font(.caption2).accessibilityHidden(true)
        }
        .foregroundStyle(FlightPalette.ink)
    }
}

private let cellularGuide = URL(string: "https://github.com/afreedy/kestrel-ios/blob/main/Docs/CellularShortcut.md")!

private struct ProviderDetail: View {
    let kind: ProviderKind
    @Binding var book: ProviderBook
    let signIn: () -> Void
    let changed: () -> Void
    @State private var secret = ""
    @State private var note: String?
    @State private var working = false
    @State private var ready = false
    @State private var leaving = false

    var body: some View {
        Form {
            Section {
                if ready {
                    Button(book.chosen == kind ? "In use" : "Use this") { book.chosen = kind; if book.backup == kind { book.backup = nil } }
                        .disabled(book.chosen == kind).accessibilityIdentifier("provider.use")
                    Button(working ? "Working…" : "Test") { run { await ProviderDesk.test(kind) } }.disabled(working).accessibilityIdentifier("provider.test")
                }
                if let note { Text(note).accessibilityIdentifier("provider.note") }
            }
            if kind == .mac, ready {
                let far = MacPair.saved?.away != nil
                Section {
                    LabeledContent("Away from home", value: far ? "Ready" : "Off").accessibilityIdentifier("provider.away")
                    if far { Link("Set up calls on cellular", destination: cellularGuide).accessibilityIdentifier("provider.cellular") }
                } footer: {
                    Text(far ? "Kestrel reaches your computer from any network while it’s awake and online."
                         : "In Kestrel Settings on your computer, turn on Use it away from home. Then tap Test here, on the same Wi-Fi.")
                }
            }
            if kind == .chatGPT {
                if !ready { Button("Continue with ChatGPT") { book.chosen = .chatGPT; ProviderBook.saved = book; signIn() }.accessibilityIdentifier("provider.signin") }
            } else {
                Section {
                    if kind.needsAddress {
                        TextField("http://my-mac.local:11434/v1", text: $book[kind].base).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                            .accessibilityIdentifier("provider.address")
                    }
                    SecureField(kind == .mac ? "Link from your computer" : kind.needsAddress ? "Key, if it needs one" : "API key", text: $secret).accessibilityIdentifier("provider.key")
                    Button("Paste") { secret = UIPasteboard.general.string ?? "" }
                    Button("Save") { run { let trouble = await ProviderDesk.save(secret, for: kind); if trouble == nil { secret = "" }; return trouble ?? "Saved." } }
                        .disabled(secret.isEmpty || working).accessibilityIdentifier("provider.save")
                } footer: {
                    if kind == .mac { Text("On your computer, open Kestrel Settings, choose Show code under iPhone & iPad, and scan it with this \(DeviceForm.name)’s camera. Or copy the link there and paste it here.") }
                    if kind == .openCodeGo { Text("In the OpenCode Console, open Go subscription and copy its API key.") }
                }
            }
            Section("Model") {
                TextField(kind == .chatGPT ? "Quickest one on your plan" : "Model", text: $book[kind].model).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("provider.model")
                if ready { ModelRows(kind: kind, setup: $book[kind]) }
            }
            if ready, kind != .compatible {
                Button("Disconnect", role: .destructive) { leaving = true }.accessibilityIdentifier("provider.remove")
                    .confirmationDialog("Disconnect \(kind.name)?", isPresented: $leaving, titleVisibility: .visible) {
                        Button("Disconnect", role: .destructive) { note = ProviderDesk.remove(kind); refresh() }.accessibilityIdentifier("provider.remove.sure")
                    } message: {
                        Text(kind == .mac ? "You’ll need a new link from your computer to connect again." : "You’ll need to connect it again to use it.")
                    }
            }
        }
        .scrollContentBackground(.hidden).background { FlightPalette.paper.ignoresSafeArea() }
        .navigationTitle(kind.name).navigationBarTitleDisplayMode(.inline)
        .onChange(of: book) { refresh() }
        .task { refresh() }
    }
    private func refresh() { ProviderBook.saved = book; ready = ProviderDesk.ready(kind); changed() }
    private func run(_ work: @escaping () async -> String) {
        working = true
        note = nil
        Task { note = await work(); working = false; refresh() }
    }
}

struct MemoryPage: View {
    let changed: () -> Void
    @State private var mode = ProviderDesk.memoryMode
    @State private var summaries = ProviderDesk.summaries
    @State private var allowChanges = ProviderDesk.allowChanges
    @State private var paired = ProviderDesk.ready(.mac)
    @State private var busy = false
    @State private var note = ""
    @State private var facts = [MemoryFact]()
    @State private var query = ""
    @State private var editing: MemoryFact?
    @State private var clear = false
    @State private var problem: String?

    private var visible: [MemoryFact] {
        facts.reversed().filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        Form {
            Section {
                Picker("Storage", selection: $mode) {
                    Text("Off").tag(MemoryMode.off)
                    Text("This device").tag(MemoryMode.device)
                    Text("Computer").tag(MemoryMode.computer)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("memory.mode")
                if mode == .device {
                    Toggle("Let AI add and forget facts", isOn: $allowChanges)
                    Toggle("Save conversation summaries", isOn: $summaries)
                }
            } header: { Text("Memory") } footer: {
                switch mode {
                case .off:
                    Text("Saved items stay in storage. Kestrel won’t use or sync them. Start a new call to leave earlier context behind.")
                case .device:
                    Text("Stored here, separate from computer memory. Your chosen AI receives selected items with requests. Summaries are optional short notes from the AI and can be inaccurate.")
                case .computer:
                    Text("Sync facts and learned routes with your paired computer. Device-only items stay separate. Your chosen AI receives selected facts.")
                }
            }
            if mode == .computer { connection }
            if !note.isEmpty { Text(note).foregroundStyle(.secondary) }
            if mode == .device || (mode == .computer && paired) { list }
        }
        .disabled(busy)
        .scrollContentBackground(.hidden).background { FlightPalette.paper.ignoresSafeArea() }
        .navigationTitle("Memory").navigationBarTitleDisplayMode(.inline)
        .onChange(of: mode) { _, value in
            facts = []; note = ""; query = ""
            ProviderDesk.memoryMode = value
        }
        .onChange(of: summaries) { _, _ in configure() }
        .onChange(of: allowChanges) { _, _ in configure() }
        .task(id: mode) { await load() }
        .refreshable { await load() }
        .sheet(item: $editing) { item in
            MemoryEditor(item: item, shared: mode == .computer) {
                editing = nil
                await load()
            }
        }
        .confirmationDialog(mode == .device ? "Delete all device facts and summaries?" : "Delete all shared facts on every device?",
                            isPresented: $clear, titleVisibility: .visible) {
            Button("Delete all", role: .destructive) { forget("all") }
        }
        .alert("Memory", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") { problem = nil }
        } message: { Text(problem ?? "") }
    }

    private var list: some View {
        Section {
            Button { editing = MemoryFact(id: "", text: "") } label: {
                Label("Add memory", systemImage: "plus.circle")
            }.accessibilityIdentifier("memory.add")
            if !facts.isEmpty {
                TextField("Search memories", text: $query)
                    .accessibilityIdentifier("memory.search")
            }
            ForEach(visible) { fact in
                Button { editing = fact } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        if let date = fact.recapDate {
                            Text("Summary · \(date.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Text(fact.text).foregroundStyle(.primary).multilineTextAlignment(.leading)
                    }
                }
                .swipeActions {
                    Button("Delete", role: .destructive) { forget(fact.id) }
                }
            }
            if facts.isEmpty {
                Text("Nothing saved yet.").foregroundStyle(.secondary)
            } else if visible.isEmpty {
                Text("No matching memories.").foregroundStyle(.secondary)
            }
            if !facts.isEmpty && query.isEmpty {
                Button(mode == .device ? "Delete all device memories" : "Delete all shared facts", role: .destructive) { clear = true }
            }
        } header: { Text("Saved items (\(facts.count))") } footer: {
            Text("Tap an item to edit it or swipe left to delete. Avoid saving passwords and other secrets.")
        }
        .accessibilityIdentifier("memory.facts")
    }

    private var connection: some View {
        Section {
            Text(paired
                 ? "Connected to your computer."
                 : "In Kestrel Settings on your computer, turn on Shared memory. Then show a code, copy its link and paste it here.")
            PasteButton(payloadType: String.self) { links in
                guard let link = links.first else { return }
                busy = true
                Task {
                    let error = await ProviderDesk.save(link, for: .mac, sharedMemory: true)
                    paired = ProviderDesk.ready(.mac)
                    if let error { note = error } else { changed(); await load() }
                    busy = false
                }
            }
            .accessibilityLabel(paired ? "Replace pairing link" : "Paste link")
            .accessibilityIdentifier("memory.paste")
            if busy { ProgressView() }
        }
    }

    private func configure() {
        if let error = ProviderDesk.configure(summaries: summaries, allowChanges: allowChanges) {
            summaries = ProviderDesk.summaries
            allowChanges = ProviderDesk.allowChanges
            problem = error
        }
    }

    private func forget(_ id: String) {
        busy = true
        Task {
            problem = await ProviderDesk.forget(id)
            await load()
            busy = false
        }
    }

    private func load() async {
        let start = mode
        guard start != .off, start == .device || paired else { return }
        let found = await ProviderDesk.memory()
        guard !Task.isCancelled, start == mode else { return }
        facts = found.facts
        note = found.note ?? ""
    }
}

private struct MemoryEditor: View {
    let item: MemoryFact
    let shared: Bool
    let saved: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var problem: String?
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What should Kestrel remember?", text: $draft, axis: .vertical)
                        .lineLimit(4...10).accessibilityIdentifier("memory.text")
                } footer: {
                    Text(shared ? "Saved on all paired devices." : "Saved on this device.")
                    Text("\(draft.utf16.count) / 500")
                }
                if let problem { Text(problem).foregroundStyle(.red) }
            }
            .navigationTitle(item.id.isEmpty ? "Add memory" : "Edit memory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        busy = true
                        Task {
                            problem = await ProviderDesk.saveMemory(draft, replacing: item.id.isEmpty ? nil : item.id)
                            if problem == nil { await saved() }
                            busy = false
                        }
                    }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.utf16.count > 500)
                    .accessibilityIdentifier("memory.save")
                }
            }
            .disabled(busy)
        }
        .interactiveDismissDisabled(busy)
        .onAppear { draft = item.text }
    }
}

/// Opened by a link or a scanned code. Anyone can make one, and whoever answers it
/// gets pictures of the screen, so nothing is saved before the owner agrees.
struct ComputerLinkPage: View {
    /// Empty when setup opens this to say where to find the code.
    @State var link: String
    let changed: () -> Void
    let close: () -> Void
    @State private var working = false
    @State private var connected = false
    @State private var trouble: String?

    var body: some View {
        FlightPage(title: connected ? "Connected" : link.isEmpty ? "Your computer" : "Connect to this computer?", id: "link.close", close: close) {
            if link.isEmpty {
                FlightSection(footer: "Your computer stays on and online while you use Kestrel. It plans with the AI you’re signed in to there.") {
                    FlightRow(title: "1. Open Kestrel on your Mac or PC", note: "Sign in to your AI there. You don’t need to sign in on this \(DeviceForm.name).")
                    FlightRow(title: "2. Choose Show code", note: "It’s in Kestrel Settings, under iPhone & iPad.")
                    FlightRow(title: "3. Scan it with this \(DeviceForm.name)’s Camera app", note: "Tap the link it finds. Stay on the same Wi-Fi.")
                }
                PasteButton(payloadType: String.self) { links in link = links.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
                    .accessibilityLabel("Paste link").accessibilityIdentifier("link.paste")
            } else if let address = ProviderDesk.address(of: link) {
                FlightSection(footer: connected ? nil : "Only connect if you just opened this from Kestrel on your own computer. During a call it gets pictures of your screen and your words.") {
                    LabeledContent("Address", value: address).padding(.vertical, 14)
                }
                if let trouble { Text(trouble).foregroundStyle(FlightPalette.ink).accessibilityIdentifier("link.trouble") }
                if connected {
                    Text("Kestrel now plans with the AI on that computer. Change it any time under Your AI.\n\nTo share facts, select Computer in Settings → Memory here and turn on Shared memory in Kestrel Settings on the computer. To use it on other networks too, turn on Use it away from home there. Both are off until you do.").foregroundStyle(FlightPalette.ink).accessibilityIdentifier("link.connected")
                } else {
                    Button(working ? "Connecting…" : "Connect") {
                        working = true
                        trouble = nil
                        Task {
                            trouble = await ProviderDesk.save(link, for: .mac)
                            working = false
                            guard trouble == nil else { return }
                            var book = ProviderBook.saved
                            book.chosen = .mac
                            if book.backup == .mac { book.backup = nil }
                            ProviderBook.saved = book
                            connected = true
                            changed()
                        }
                    }
                    .buttonStyle(FlightButton()).disabled(working).accessibilityIdentifier("link.connect")
                }
            } else {
                Text("That link is incomplete. Show the code on your computer again.").foregroundStyle(FlightPalette.ink).accessibilityIdentifier("link.trouble")
            }
        }
    }
}

/// The same choices from setup, before anything else is connected.
struct ProviderPage: View {
    let signIn: () -> Void
    let changed: () -> Void
    let close: () -> Void
    var body: some View {
        FlightPage(title: "Your AI", id: "providers.done", close: close) { ProviderSections(signIn: signIn, changed: changed) }
    }
}
