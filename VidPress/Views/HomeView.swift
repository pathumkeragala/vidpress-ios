import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var showSourceChoice = false
    @State private var showPhotoPicker = false
    @State private var showFileImporter = false

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(spacing: 24) {
                header
                selectButton
                recentJobs
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("VidPress")
        .confirmationDialog("Select a video", isPresented: $showSourceChoice) {
            Button("Photo Library") { showPhotoPicker = true }
            Button("Files") { showFileImporter = true }
        }
        .sheet(isPresented: $showPhotoPicker) {
            VideoPicker { result in
                showPhotoPicker = false
                handle(result)
            }
            .ignoresSafeArea()
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.movie, .video, .audiovisualContent]) { result in
            switch result {
            case .success(let url):
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                handle(Result { (url: try FileStorage.copyToImports(url), name: url.lastPathComponent) })
            case .failure(let error):
                model.importError = error.localizedDescription
            }
        }
        .alert("Couldn't open video", isPresented: Binding(get: { model.importError != nil },
                                                          set: { if !$0 { model.importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.importError ?? "")
        }
        .overlay {
            if model.isImporting {
                ProgressView("Reading video…")
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .sensoryFeedback(.selection, trigger: showSourceChoice)
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: "film.stack.fill")
                .font(.system(size: 44))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Convert and compress videos on your iPhone. Nothing leaves your device.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    private var selectButton: some View {
        Button {
            showSourceChoice = true
        } label: {
            Label("Select Video", systemImage: "plus.circle.fill")
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 64)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 20))
        .disabled(model.isImporting)
    }

    @ViewBuilder private var recentJobs: some View {
        if !model.history.items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Recent")
                    .font(.title3.weight(.semibold))
                ForEach(model.history.items) { item in
                    NavigationLink(value: Route.history(item.id)) {
                        HistoryRow(item: item)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        ShareLink(item: item.url)
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            model.history.delete(item)
                        }
                    }
                }
            }
        } else {
            Card {
                Label("Converted videos will appear here.", systemImage: "clock.arrow.circlepath")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func handle(_ result: Result<(url: URL, name: String), Error>?) {
        guard let result else { return }
        switch result {
        case .success(let picked):
            Task { await model.loadSource(at: picked.url, displayName: picked.name) }
        case .failure(let error):
            model.importError = error.localizedDescription
        }
    }
}

struct HistoryRow: View {
    let item: HistoryItem

    var body: some View {
        Card {
            HStack(spacing: 14) {
                Image(systemName: item.isAudio ? "waveform" : "film")
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .frame(width: 44, height: 44)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.fileName).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text("\(item.formatLabel) · \(Format.bytes(item.outputBytes))")
                        .font(.caption).foregroundStyle(.secondary)
                    Text(item.date, style: .relative)
                        .font(.caption2).foregroundStyle(.tertiary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
        }
    }
}
