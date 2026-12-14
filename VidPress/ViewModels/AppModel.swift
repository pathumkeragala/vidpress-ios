import SwiftUI
import Observation
import VidPressCore

/// An imported source video with its probed metadata.
struct SourceVideo: Identifiable {
    let id = UUID()
    let url: URL
    let name: String
    let info: SourceMediaInfo
    let thumbnail: UIImage?
}

enum Route: Hashable {
    case settings
    case progress
    case result
    case history(HistoryItem.ID)
}

/// Root state: navigation, the current source, and the active job.
@MainActor
@Observable
final class AppModel {
    var path: [Route] = []
    let history = HistoryStore()

    var source: SourceVideo?
    var settingsModel: SettingsViewModel?
    var job: JobViewModel?

    var isImporting = false
    var importError: String?

    private let probe = MediaProbeService()

    init() {
        // Leftovers from a previous run (e.g. the app was killed mid-job).
        FileStorage.cleanTemporaryFiles()
    }

    /// Probes a file that has already been copied into the app's tmp directory.
    func loadSource(at url: URL, displayName: String) async {
        isImporting = true
        defer { isImporting = false }
        do {
            let info = try await probe.probe(url: url)
            let thumbnail = await probe.thumbnail(url: url)
            if let old = source { FileStorage.remove(old.url) }
            let video = SourceVideo(url: url, name: displayName, info: info, thumbnail: thumbnail)
            source = video
            settingsModel = SettingsViewModel(source: video)
            path = [.settings]
        } catch {
            FileStorage.remove(url)
            importError = error.localizedDescription
        }
    }

    func startJob() {
        guard let source, let settingsModel else { return }
        let job = JobViewModel(source: source, settings: settingsModel.settings, history: history)
        self.job = job
        path.append(.progress)
        job.start()
    }

    func showResult() {
        guard path.last == .progress else { return }
        path.removeLast()
        path.append(.result)
    }

    func startOver() {
        job = nil
        path = []
        if let source { FileStorage.remove(source.url) }
        source = nil
        settingsModel = nil
    }
}
