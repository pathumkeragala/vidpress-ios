import Foundation
import Observation
import VidPressCore

struct HistoryItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var fileName: String
    var sourceName: String
    var sourceBytes: Int64
    var outputBytes: Int64
    var duration: Double
    var settings: ConversionSettings
    var savedToPhotos: Bool = false

    var url: URL { FileStorage.outputsDirectory.appendingPathComponent(fileName) }
    var exists: Bool { FileManager.default.fileExists(atPath: url.path) }
    var isAudio: Bool { settings.outputMode == .audioOnly }

    var formatLabel: String {
        if isAudio { return settings.audioOnlyFormat.displayName }
        return "\(settings.container.displayName) · \(settings.videoCodec.displayName)"
    }
}

/// Persists the list of finished conversions as JSON in Application Support.
@MainActor
@Observable
final class HistoryStore {
    private(set) var items: [HistoryItem] = []

    init() { load() }

    func add(_ item: HistoryItem) {
        items.insert(item, at: 0)
        persist()
    }

    func update(_ item: HistoryItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index] = item
        persist()
    }

    func delete(_ item: HistoryItem) {
        FileStorage.remove(item.url)
        items.removeAll { $0.id == item.id }
        persist()
    }

    private func load() {
        guard let data = try? Data(contentsOf: FileStorage.historyFile),
              let decoded = try? JSONDecoder().decode([HistoryItem].self, from: data) else { return }
        items = decoded.filter(\.exists)
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: FileStorage.historyFile, options: .atomic)
    }
}
