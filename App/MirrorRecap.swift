import SwiftUI

struct MirrorConsent: View {
    @AppStorage(MirrorChoice.key) private var choice = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ZStack {
                    ForEach(-1...1, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 24)
                            .fill(LinearGradient(colors: [Color.mist, Color.lakeInk], startPoint: .top, endPoint: .bottom))
                            .overlay(Image(systemName: "person.fill").font(.system(size: 62)).foregroundStyle(.white.opacity(0.75)))
                            .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(0.65)))
                            .frame(width: 106, height: 140).rotationEffect(.degrees(Double(index) * 12))
                            .offset(x: CGFloat(index) * 64, y: CGFloat(abs(index)) * 12)
                            .zIndex(index == 0 ? 1 : 0)
                    }
                }.frame(maxWidth: .infinity, minHeight: 185).accessibilityHidden(true)
                Text("Keep a mirror diary?").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text("Turn your verified mirror photos into a private timelapse. Either choice lets you finish your morning.")
                Label("Only on this iPhone. Encrypted, excluded from backups and never added to Photos.", systemImage: "lock.shield")
                Label("Faces are centered on device. If a face is unclear, the full frame is used.", systemImage: "viewfinder")
                Text("Review or delete frames in Mirror recap. Removing the app or your device passcode can make them unrecoverable.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Keep photos on this iPhone") { choice = "keep" }
                    .buttonStyle(.borderedProminent).controlSize(.large).tint(Color.mist).foregroundStyle(Color.lakeInk)
                    .accessibilityIdentifier("recap.optin")
                Button("Don’t keep photos") { choice = "discard" }
                    .buttonStyle(.bordered).controlSize(.large).accessibilityIdentifier("recap.decline")
            }.padding(25).frame(maxWidth: 490)
        }.background(LinearGradient(colors: [Color(rgb: 0x20464A), Color(rgb: 0x0B2025)], startPoint: .top, endPoint: .bottom))
        .foregroundStyle(.white).preferredColorScheme(.dark).interactiveDismissDisabled()
    }
}

struct MirrorRecap: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.isSceneCaptured) private var captured
    @AppStorage(MirrorChoice.key) private var choice = ""
    @State private var frames: [MirrorArchive.Frame] = []
    @State private var index = 0
    @State private var image: UIImage?
    @State private var playing = false
    @State private var interval = 0.6
    @State private var error: String?
    @State private var confirm: Removal?
    @State private var working = false
    enum Removal: String, Identifiable {
        case current = "Delete this photo?"
        case all = "Delete every mirror photo?"
        var id: String { rawValue }
    }
    private var frame: MirrorArchive.Frame? { frames.indices.contains(index) ? frames[index] : nil }
    private var visible: Bool { phase == .active && !captured }
    private var progressBinding: Binding<Double> {
        Binding(get: { Double(index) }, set: { value in
            playing = false
            index = Int(value)
        })
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Toggle("Keep new mirror photos", isOn: Binding(
                        get: { choice == "keep" },
                        set: { choice = $0 ? "keep" : "discard" }
                    )).tint(.mint).disabled(working)
                    Text(choice == "keep"
                        ? "Verified photos stay encrypted here, outside Photos and backups. Only the aligned frame is saved when a face is clear."
                        : "New photos are discarded after verification. Existing frames stay here until you delete them.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let error { Text(error).foregroundStyle(.orange) }
                    if let frame {
                        ZStack {
                            Color.black.opacity(0.3)
                            if !visible {
                                Label("View on your iPhone in private", systemImage: "eye.slash")
                            } else if let image {
                                Image(uiImage: image).resizable().scaledToFit().privacySensitive()
                                    .accessibilityLabel("Mirror photo \(index + 1) of \(frames.count)")
                            } else if error == nil { ProgressView() }
                        }.aspectRatio(0.8, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 28))
                        HStack {
                            Text(frame.date.formatted(date: .abbreviated, time: .omitted))
                            Spacer()
                            Text("\(index + 1) of \(frames.count)").monospacedDigit()
                        }.font(.headline)
                        if frames.count > 1 {
                            Slider(value: progressBinding,
                                   in: 0...Double(frames.count - 1), step: 1).accessibilityLabel("Photo")
                            Button(playing ? "Pause timelapse" : "Play timelapse", systemImage: playing ? "pause.fill" : "play.fill") {
                                playing.toggle()
                            }.buttonStyle(.borderedProminent).controlSize(.large).disabled(!visible)
                            Picker("Playback speed", selection: $interval) {
                                Text("Slow").tag(1.2)
                                Text("Normal").tag(0.6)
                                Text("Fast").tag(0.25)
                            }.pickerStyle(.segmented)
                        } else { Text("Add one more morning to start playback.").foregroundStyle(.secondary) }
                        Button("Delete this photo", systemImage: "trash", role: .destructive) {
                            playing = false
                            confirm = .current
                        }.frame(minHeight: 44).disabled(working || !visible)
                    } else if error == nil && !working {
                        ContentUnavailableView("No photos yet", systemImage: "photo.stack",
                            description: Text("Only verified mirror photos that you choose to keep appear here."))
                    }
                    if !frames.isEmpty || error != nil {
                        Button("Delete all mirror photos", role: .destructive) {
                            playing = false
                            confirm = .all
                        }.frame(minHeight: 44).disabled(working || !visible)
                    }
                    Text("Deleting photos leaves your routine history intact. Removing the app or your passcode can permanently remove access to this diary.")
                        .font(.footnote).foregroundStyle(.secondary)
                }.padding(20)
            }
            .navigationTitle("Mirror recap").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { await refresh() }
            .task(id: visible ? frame?.id : nil) {
                image = nil
                guard let frame, visible else { playing = false; return }
                do {
                    let photo = try await MirrorArchive.shared.image(frame)
                    if !Task.isCancelled && self.frame == frame && visible { image = photo }
                } catch {
                    if !Task.isCancelled { self.error = "Couldn’t unlock this photo. Try again on your iPhone."; playing = false }
                }
            }
            .task(id: playing ? interval : 0) {
                while playing && !Task.isCancelled && visible && frames.count > 1 {
                    do { try await Task.sleep(for: .seconds(interval)) } catch { return }
                    if playing && frames.count > 1 { index = (index + 1) % frames.count }
                }
            }
            .confirmationDialog(confirm?.rawValue ?? "Delete?", isPresented: Binding(
                get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible,
                presenting: confirm) { action in
                    Button(action == .all ? "Delete all photos" : "Delete photo", role: .destructive) {
                        let item = frame
                        working = true
                        image = nil
                        Task {
                            do {
                                if action == .all { try await MirrorArchive.shared.erase() }
                                else if let item { try await MirrorArchive.shared.remove(item) }
                                await refresh()
                            } catch { self.error = "Deletion couldn’t be confirmed. Try again."; working = false }
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: { _ in Text("This can’t be undone.") }
        }
    }
    private func refresh() async {
        defer { working = false }
        do {
            let all = try await MirrorArchive.shared.frames()
            index = min(index, max(0, all.count - 1))
            frames = all
            error = nil
        } catch { self.error = "Couldn’t read the private diary." }
    }
}
