import Foundation

/// File locations: imports and in-progress outputs live in tmp; finished outputs move to
/// Documents/Outputs (visible in the Files app) so History can play and share them.
enum FileStorage {
    static var importsDirectory: URL { makeDir(FileManager.default.temporaryDirectory.appendingPathComponent("Imports", isDirectory: true)) }
    static var workingDirectory: URL { makeDir(FileManager.default.temporaryDirectory.appendingPathComponent("Working", isDirectory: true)) }
    static var outputsDirectory: URL { makeDir(URL.documentsDirectory.appendingPathComponent("Outputs", isDirectory: true)) }
    static var historyFile: URL { makeDir(URL.applicationSupportDirectory).appendingPathComponent("history.json") }

    @discardableResult
    private static func makeDir(_ url: URL) -> URL {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Copies an imported file into tmp so it outlives the picker's sandbox extension.
    static func copyToImports(_ url: URL) throws -> URL {
        let destination = importsDirectory.appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(url.pathExtension.isEmpty ? "mov" : url.pathExtension)
        try FileManager.default.copyItem(at: url, to: destination)
        return destination
    }

    static func workingURL(extension ext: String) -> URL {
        workingDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
    }

    /// Moves a finished output into Documents/Outputs with a readable, unique name.
    static func keepOutput(_ url: URL, baseName: String) throws -> URL {
        let safeBase = baseName.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        var destination = outputsDirectory.appendingPathComponent(safeBase).appendingPathExtension(url.pathExtension)
        var counter = 2
        while FileManager.default.fileExists(atPath: destination.path) {
            destination = outputsDirectory.appendingPathComponent("\(safeBase) \(counter)").appendingPathExtension(url.pathExtension)
            counter += 1
        }
        try FileManager.default.moveItem(at: url, to: destination)
        return destination
    }

    static func cleanTemporaryFiles() {
        for dir in [importsDirectory, workingDirectory] {
            try? FileManager.default.removeItem(at: dir)
        }
    }

    static func remove(_ url: URL?) {
        guard let url else { return }
        try? FileManager.default.removeItem(at: url)
    }

    static func availableCapacity() -> Int64? {
        let values = try? URL.documentsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }

    static func fileSize(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }
}
