import AVFoundation
import Foundation
import VidPressCore
#if canImport(ffmpegkit)
import ffmpegkit
#elseif !targetEnvironment(simulator)
// Device builds must link FFmpegKit; only the simulator compile check may build without it.
#error("ffmpegkit module not found. Run scripts/build-ffmpegkit.sh before building for a device.")
#endif

struct TranscodeProgress: Sendable, Equatable {
    var fraction: Double        // 0…1
    var processedSeconds: Double
    var speed: Double           // × realtime
}

enum TranscodeEvent: Sendable {
    case started(engine: String, arguments: [String])
    case progress(TranscodeProgress)
    case completed(URL)
    case failed(String)
    case cancelled
}

struct TranscodeJob: Sendable {
    let inputURL: URL
    let outputURL: URL
    let settings: ConversionSettings
    let source: SourceMediaInfo

    /// MP4/MOV + H.264/HEVC stream copy can use AVFoundation's hardware passthrough export.
    var canUseAVFoundationPassthrough: Bool {
        settings.outputMode == .video
            && (settings.container == .mp4 || settings.container == .mov)
            && settings.videoCodec == .copy
            && ["h264", "hevc"].contains(source.videoCodec)
            && (settings.audioCodec == .copy || !source.hasAudio)
            && settings.resolution == .original
            && settings.frameRate == .original
    }
}

/// Runs one conversion at a time on FFmpegKit (or AVFoundation for passthrough) and
/// reports progress as an `AsyncStream`. Cancelling the consuming task cancels the session.
actor TranscodeService {

    enum ServiceError: LocalizedError {
        case engineUnavailable
        var errorDescription: String? { "The FFmpeg engine isn't bundled in this build." }
    }

    private var currentSessionId: Int?
    private var currentExport: AVAssetExportSession?
    private var isCancelled = false

    func run(_ job: TranscodeJob) -> AsyncStream<TranscodeEvent> {
        AsyncStream { continuation in
            let task = Task {
                await self.execute(job, continuation: continuation)
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
                Task { await self.cancel() }
            }
        }
    }

    func cancel() {
        isCancelled = true
        #if canImport(ffmpegkit)
        if let id = currentSessionId { FFmpegKit.cancel(id) }
        #endif
        currentExport?.cancelExport()
    }

    // MARK: - Execution

    private func execute(_ job: TranscodeJob, continuation: AsyncStream<TranscodeEvent>.Continuation) async {
        isCancelled = false
        try? FileManager.default.removeItem(at: job.outputURL)

        if job.canUseAVFoundationPassthrough {
            await runPassthrough(job, continuation: continuation)
        } else {
            await runFFmpeg(job, continuation: continuation)
        }
        currentSessionId = nil
        currentExport = nil
    }

    private func runFFmpeg(_ job: TranscodeJob, continuation: AsyncStream<TranscodeEvent>.Continuation) async {
        let args = FFmpegCommandBuilder.arguments(settings: job.settings, source: job.source,
                                                  inputPath: job.inputURL.path, outputPath: job.outputURL.path)
        continuation.yield(.started(engine: "FFmpeg", arguments: args))

        #if canImport(ffmpegkit)
        let duration = max(job.source.duration, 0.001)
        let logTail = LogTail()

        let result: (success: Bool, cancelled: Bool) = await withCheckedContinuation { done in
            let session = FFmpegKit.execute(withArgumentsAsync: args, withCompleteCallback: { session in
                let code = session?.getReturnCode()
                done.resume(returning: (ReturnCode.isSuccess(code), ReturnCode.isCancel(code)))
            }, withLogCallback: { log in
                if let message = log?.getMessage() { logTail.append(message) }
            }, withStatisticsCallback: { stats in
                guard let stats else { return }
                let seconds = stats.getTime() / 1000
                let fraction = min(max(seconds / duration, 0), 1)
                continuation.yield(.progress(TranscodeProgress(fraction: fraction, processedSeconds: seconds,
                                                               speed: stats.getSpeed())))
            })
            if let id = session?.getSessionId() {
                Task { await self.setSession(id) }
            }
        }

        if result.cancelled || isCancelled {
            try? FileManager.default.removeItem(at: job.outputURL)
            continuation.yield(.cancelled)
        } else if result.success, FileManager.default.fileExists(atPath: job.outputURL.path) {
            continuation.yield(.progress(TranscodeProgress(fraction: 1, processedSeconds: duration, speed: 0)))
            continuation.yield(.completed(job.outputURL))
        } else {
            try? FileManager.default.removeItem(at: job.outputURL)
            continuation.yield(.failed(logTail.summary()))
        }
        #else
        continuation.yield(.failed(ServiceError.engineUnavailable.localizedDescription))
        #endif
    }

    private func setSession(_ id: Int) {
        currentSessionId = id
        #if canImport(ffmpegkit)
        if isCancelled { FFmpegKit.cancel(id) }
        #endif
    }

    private func runPassthrough(_ job: TranscodeJob, continuation: AsyncStream<TranscodeEvent>.Continuation) async {
        let asset = AVURLAsset(url: job.inputURL)
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            await runFFmpeg(job, continuation: continuation)
            return
        }
        export.outputURL = job.outputURL
        export.outputFileType = job.settings.container == .mov ? .mov : .mp4
        export.shouldOptimizeForNetworkUse = true
        currentExport = export
        continuation.yield(.started(engine: "AVFoundation passthrough", arguments: []))

        let start = Date()
        let poller = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                let p = Double(export.progress)
                let elapsed = Date().timeIntervalSince(start)
                let processed = p * job.source.duration
                continuation.yield(.progress(TranscodeProgress(fraction: p, processedSeconds: processed,
                                                               speed: elapsed > 0 ? processed / elapsed : 0)))
            }
        }
        await export.export()
        poller.cancel()

        switch export.status {
        case .completed:
            continuation.yield(.progress(TranscodeProgress(fraction: 1, processedSeconds: job.source.duration, speed: 0)))
            continuation.yield(.completed(job.outputURL))
        case .cancelled:
            try? FileManager.default.removeItem(at: job.outputURL)
            continuation.yield(.cancelled)
        default:
            // Fall back to FFmpeg stream copy if AVFoundation refuses the file.
            try? FileManager.default.removeItem(at: job.outputURL)
            if isCancelled {
                continuation.yield(.cancelled)
            } else {
                await runFFmpeg(job, continuation: continuation)
            }
        }
    }
}

/// Thread-safe ring buffer of the last FFmpeg log lines, used for error messages.
final class LogTail: @unchecked Sendable {
    private var lines: [String] = []
    private let lock = NSLock()
    private let limit = 40

    func append(_ text: String) {
        lock.lock(); defer { lock.unlock() }
        for line in text.split(whereSeparator: \.isNewline) where !line.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.append(String(line))
        }
        if lines.count > limit { lines.removeFirst(lines.count - limit) }
    }

    func summary() -> String {
        lock.lock(); defer { lock.unlock() }
        let interesting = lines.filter { $0.localizedCaseInsensitiveContains("error") || $0.localizedCaseInsensitiveContains("invalid") }
        let chosen = interesting.isEmpty ? Array(lines.suffix(4)) : Array(interesting.suffix(4))
        return chosen.isEmpty ? "Conversion failed." : chosen.joined(separator: "\n")
    }
}
