import AVKit
import SwiftUI
import VidPressCore

struct ResultScreen: View {
    @Environment(AppModel.self) private var model
    let item: HistoryItem
    let sourceThumbnail: UIImage?
    let onSaved: () -> Void
    let isFreshResult: Bool

    @State private var player: AVPlayer?
    @State private var saveState: SaveState = .idle
    @State private var showExporter = false

    enum SaveState: Equatable {
        case idle, saving, saved
        case failed(String)
    }

    private var change: Int {
        guard item.sourceBytes > 0 else { return 0 }
        return Int(((Double(item.outputBytes) - Double(item.sourceBytes)) / Double(item.sourceBytes) * 100).rounded())
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                preview
                sizeComparison
                actions
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(isFreshResult ? "Done" : item.fileName)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isFreshResult)
        .toolbar {
            if isFreshResult {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { model.startOver() }
                        .fontWeight(.semibold)
                }
            }
        }
        .onAppear {
            if item.savedToPhotos { saveState = .saved }
            if player == nil, item.exists { player = AVPlayer(url: item.url) }
        }
        .onDisappear { player?.pause() }
        .sheet(isPresented: $showExporter) {
            DocumentExporter(url: item.url).ignoresSafeArea()
        }
        .sensoryFeedback(.success, trigger: saveState) { _, new in new == .saved }
    }

    @ViewBuilder private var preview: some View {
        if let player {
            VideoPlayer(player: player)
                .frame(maxWidth: .infinity)
                .aspectRatio(item.isAudio ? 2 : 16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay {
                    if item.isAudio {
                        Image(systemName: "waveform").font(.system(size: 40)).foregroundStyle(.secondary)
                            .allowsHitTesting(false)
                    }
                }
        } else {
            Card {
                Label("This file is no longer available.", systemImage: "exclamationmark.triangle")
            }
        }
    }

    private var sizeComparison: some View {
        Card {
            VStack(spacing: 14) {
                HStack {
                    sizeColumn(title: "Before", bytes: item.sourceBytes, emphasized: false)
                    Image(systemName: "arrow.right").foregroundStyle(.tertiary)
                    sizeColumn(title: "After", bytes: item.outputBytes, emphasized: true)
                }
                Text(change <= 0 ? "\(abs(change))% smaller" : "\(change)% larger")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(change <= 0 ? .green : .orange)
                Text(item.formatLabel)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func sizeColumn(title: String, bytes: Int64, emphasized: Bool) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(Format.bytes(bytes))
                .font(emphasized ? .title2.weight(.bold) : .title3)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var actions: some View {
        VStack(spacing: 12) {
            if item.settings.canSaveToPhotos {
                Button {
                    Task { await saveToPhotos() }
                } label: {
                    Group {
                        switch saveState {
                        case .saving: ProgressView()
                        case .saved: Label("Saved to Photos", systemImage: "checkmark.circle.fill")
                        default: Label("Save to Photos", systemImage: "photo.on.rectangle.angled")
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .disabled(saveState == .saving || saveState == .saved || !item.exists)

                if case .failed(let message) = saveState {
                    NoticeRow(text: message, style: .warning)
                }
            } else {
                NoticeRow(text: item.isAudio
                          ? "Audio files can't be saved to Photos. Share the file or save it to Files."
                          : "Photos doesn't support \(item.settings.container.displayName) files. Share the file or save it to Files.",
                          style: .info)
            }

            HStack(spacing: 12) {
                ShareLink(item: item.url) {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.bordered)

                Button {
                    showExporter = true
                } label: {
                    Label("Save to Files", systemImage: "folder")
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.bordered)
            }
            .disabled(!item.exists)
        }
    }

    private func saveToPhotos() async {
        saveState = .saving
        do {
            try await PhotoLibraryService().save(videoAt: item.url)
            saveState = .saved
            onSaved()
        } catch {
            saveState = .failed(error.localizedDescription)
        }
    }
}
