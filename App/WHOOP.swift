import AppIntents
import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

enum JournalCheckError: LocalizedError {
    case busy, noTask, unreadable, expired, unavailable, unconfirmed
    var errorDescription: String? {
        switch self {
        case .busy: "A check is already running. Try again in a moment."
        case .noTask: "Open Wake in Off Pillow to see which checks are due."
        case .unreadable: "Show the full My Journal row on WHOOP Home."
        case .expired: "Your routine changed during the check. Open Wake and try again."
        case .unavailable: "On-device image checks are unavailable. Check Apple Intelligence in Settings."
        case .unconfirmed: "Couldn’t confirm a saved entry. Show Today and yesterday’s green check in My Journal on WHOOP Home."
        }
    }
}

enum JournalScreenshot {
    static func verify(_ data: Data, for day: Date) async throws {
        guard CGImageSourceCreateWithData(data as CFData, nil) != nil else { throw JournalCheckError.unreadable }
        guard (try? JournalRow.accepts(data, day: day)) == true else { throw JournalCheckError.unconfirmed }
    }
}

#if !SCREEN_TIME
struct VerifyWHOOPJournal: AppIntent {
    static let title: LocalizedStringResource = "Verify WHOOP Journal"
    static let description = IntentDescription("Check a WHOOP Journal screenshot on this iPhone without saving it.")
    static let supportedModes: IntentModes = .background
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication
    @Parameter(title: "Screenshot", supportedContentTypes: [.image])
    var screenshot: IntentFile
    static var parameterSummary: some ParameterSummary {
        Summary("Verify WHOOP Journal in \(\.$screenshot)")
    }
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        guard OffPillowDevice.isSupported else { throw JournalCheckError.unavailable }
        let text = try await BrushStore.shared.verifyJournal(screenshot.data)
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}
#endif

struct WHOOPSetup: View {
    @Environment(BrushStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var selection: PhotosPickerItem?
    @State private var issue: String?
    @State private var loading = false

    var body: some View {
        NavigationStack {
            List {
                if let h = store.list.first(where: { $0.id == id }) {
                    Section("Your entry") {
                        Label(h.journalLabel(store.now), systemImage: "calendar")
                            .font(.title3.weight(.semibold))
                        Text("WHOOP’s morning prompt covers the day before you woke up. On WHOOP Home, select Today and scroll to My Journal. Yesterday needs a green check. Today can be empty.")
                    }
                }
                Section("In WHOOP") {
                    Text("With all seven weekdays visible, press and hold your configured Action Button. Off Pillow checks the screenshot on this iPhone without adding it to Photos.")
                    if let url = Bundle.main.url(forResource: "Check WHOOP", withExtension: "shortcut") {
                        ShareLink(item: url) {
                            Label("Save Check WHOOP to Files", systemImage: "square.and.arrow.up")
                        }
                    }
                    Text("One-time setup • Open Check WHOOP in Files and add the shortcut. In Settings → Action Button, select Shortcut → Check WHOOP.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Without the shortcut") {
                    Text("Take a screenshot in WHOOP, choose Copy and Delete, then paste it here. You can also choose a screenshot you already saved.")
                    PasteButton(supportedContentTypes: [.image]) { providers in
                        guard let provider = providers.first else { return }
                        loading = true
                        provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                            Task { @MainActor in await check(data) }
                        }
                    }
                    PhotosPicker(selection: $selection, matching: .screenshots) {
                        Label("Choose existing screenshot", systemImage: "photo")
                    }
                    if loading || store.checking { ProgressView("Checking on this iPhone…") }
                    if let issue { Text(issue).foregroundStyle(.orange) }
                }
                .disabled(loading || store.checking)
                Section {
                    Text("Off Pillow records a completion time only. It doesn’t keep your screenshot or journal answers. Any existing copy in Photos stays there.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("WHOOP Journal").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .onChange(of: selection) { _, item in
                guard let item else { return }
                loading = true
                Task {
                    defer { selection = nil }
                    await check(try? await item.loadTransferable(type: Data.self))
                }
            }
        }
    }

    @MainActor private func check(_ data: Data?) async {
        defer { loading = false }
        issue = nil
        do {
            guard let data else { throw JournalCheckError.unreadable }
            _ = try await store.verifyJournal(data, id: id)
        } catch let error as JournalCheckError {
            issue = error.localizedDescription
        } catch {
            issue = "Couldn’t read the journal. Try a clear screenshot of My Journal."
        }
    }
}
