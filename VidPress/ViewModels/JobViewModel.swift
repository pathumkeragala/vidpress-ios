import SwiftUI
import Observation
import VidPressCore

/// Drives one conversion: progress, ETA, cancellation, background time, history.
@MainActor
@Observable
final class JobViewModel {
    enum State: Equatable {
        case running
        case completed
        case failed(String)
        case cancelled
    }

    let source: SourceVideo
    let settings: ConversionSettings

    private(set) var state: State = .running
    private(set) var fraction: Double = 0
    private(set) var speed: Double = 0
    private(set) var elapsed: TimeInterval = 0
    private(set) var engine = ""
    private(set) var historyItem: HistoryItem?
    private(set) var outputURL: URL?

    private let service = TranscodeService()
    private let background = BackgroundTaskManager()
    private let history: HistoryStore
    private var task: Task<Void, Never>?
    private var startDate = Date()

    init(source: SourceVideo, settings: ConversionSettings, history: HistoryStore) {
        self.source = source
        self.settings = settings
        self.history = history
    }

    var eta: TimeInterval? {
        guard fraction > 0.02, fraction < 1 else { return nil }
        return elapsed * (1 - fraction) / fraction
    }

    var outputBytes: Int64 { historyItem?.outputBytes ?? 0 }

    func start() {
        startDate = Date()
        let workingURL = FileStorage.workingURL(extension: settings.outputFileExtension)
        let job = TranscodeJob(inputURL: source.url, outputURL: workingURL, settings: settings, source: source.info)

        background.begin(title: "Converting \(source.name)") { [weak self] in
            self?.cancel()
        }

        task = Task { [weak self, service] in
            let stream = await service.run(job)
            let clock = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    if let self { self.elapsed = Date().timeIntervalSince(self.startDate) }
                    try? await Task.sleep(for: .milliseconds(500))
                }
            }
            for await event in stream {
                self?.handle(event)
            }
            clock.cancel()
        }
    }

    func cancel() {
        guard state == .running else { return }
        Task { await service.cancel() }
    }

    private func handle(_ event: TranscodeEvent) {
        switch event {
        case .started(let engine, let arguments):
            self.engine = engine
            if !arguments.isEmpty { print(FFmpegCommandBuilder.render(arguments)) }
        case .progress(let progress):
            fraction = progress.fraction
            if progress.speed > 0 { speed = progress.speed }
            elapsed = Date().timeIntervalSince(startDate)
            background.update(fraction: fraction, subtitle: "\(Int(fraction * 100))% complete")
        case .completed(let url):
            finish(url)
        case .failed(let message):
            state = .failed(message)
            background.end(success: false)
        case .cancelled:
            state = .cancelled
            background.end(success: false)
        }
    }

    private func finish(_ workingURL: URL) {
        elapsed = Date().timeIntervalSince(startDate)
        do {
            let base = (source.name as NSString).deletingPathExtension + " (VidPress)"
            let kept = try FileStorage.keepOutput(workingURL, baseName: base)
            outputURL = kept
            let item = HistoryItem(date: Date(), fileName: kept.lastPathComponent, sourceName: source.name,
                                   sourceBytes: source.info.fileSizeBytes, outputBytes: FileStorage.fileSize(kept),
                                   duration: source.info.duration, settings: settings)
            history.add(item)
            historyItem = item
            fraction = 1
            state = .completed
            background.end(success: true)
        } catch {
            state = .failed(error.localizedDescription)
            background.end(success: false)
        }
    }

    func markSavedToPhotos() {
        guard var item = historyItem else { return }
        item.savedToPhotos = true
        history.update(item)
        historyItem = item
    }
}
