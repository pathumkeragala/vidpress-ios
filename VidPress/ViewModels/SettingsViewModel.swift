import SwiftUI
import Observation
import VidPressCore

/// Owns the conversion settings for one source. Every change is validated by
/// `CompatibilityMatrix` and re-estimated by `SizeEstimator` synchronously, so the
/// summary bar updates live while sliders are dragged.
@MainActor
@Observable
final class SettingsViewModel {
    let source: SourceVideo

    private(set) var settings: ConversionSettings
    private(set) var corrections: [SettingsCorrection] = []
    private(set) var warnings: [SettingsWarning] = []
    private(set) var estimate: SizeEstimator.Estimate
    private(set) var activePreset: ConversionPreset?

    init(source: SourceVideo) {
        self.source = source
        var initial = ConversionSettings()
        let suggested = SizeEstimator.suggestedBitrateMbps(shortSide: source.info.shortSide, fps: source.info.fps, codec: .h264)
        let sourceMbps = source.info.videoBitrateKbps / 1000
        initial.videoBitrateMbps = Self.roundBitrate(sourceMbps > 0 ? min(suggested, sourceMbps * 0.6) : suggested)
        if source.info.audioCodec == "aac" { initial.audioCodec = .copy }
        let validated = CompatibilityMatrix.validate(initial, source: source.info)
        self.settings = validated.settings
        self.estimate = SizeEstimator.estimate(settings: validated.settings, source: source.info)
        self.warnings = CompatibilityMatrix.warnings(for: validated.settings, source: source.info)
    }

    // MARK: Derived option lists

    var videoCodecs: [VideoCodec] { CompatibilityMatrix.videoCodecs(for: settings.container) }
    var audioCodecs: [AudioCodec] { CompatibilityMatrix.audioCodecs(for: settings.container) }
    var profiles: [EncodingProfile] { CompatibilityMatrix.profiles(for: settings.videoCodec, mode: settings.compressionMode) }
    var pixelFormats: [PixelFormat] {
        CompatibilityMatrix.pixelFormats(for: settings.videoCodec, mode: settings.compressionMode, profile: settings.profile)
    }
    var crfRange: ClosedRange<Int> { CompatibilityMatrix.crfRange(for: settings.videoCodec) }

    var percentChange: Int { estimate.percentChange(from: source.info.fileSizeBytes) }

    func corrections(for field: SettingsCorrection.Field) -> [SettingsCorrection] {
        corrections.filter { $0.field == field }
    }

    // MARK: Mutation

    func binding<Value>(_ keyPath: WritableKeyPath<ConversionSettings, Value>) -> Binding<Value> {
        Binding(get: { self.settings[keyPath: keyPath] },
                set: { newValue in self.update { $0[keyPath: keyPath] = newValue } })
    }

    func update(_ mutate: (inout ConversionSettings) -> Void) {
        let old = settings
        var proposed = settings
        mutate(&proposed)
        guard proposed != old else { return }

        // Helpful follow-ups: keep bitrate/CRF sensible when the "shape" of the job changes.
        if proposed.videoCodec != old.videoCodec, proposed.videoCodec.supportsCompressionModes {
            proposed.crf = CompatibilityMatrix.defaultCRF(for: proposed.videoCodec)
        }
        if proposed.resolution != old.resolution || proposed.videoCodec != old.videoCodec {
            let shortSide = proposed.resolution.targetHeight ?? source.info.shortSide
            let fps = proposed.frameRate.value.map(Double.init) ?? source.info.fps
            let codec = proposed.videoCodec == .copy ? .h264 : proposed.videoCodec
            proposed.videoBitrateMbps = Self.roundBitrate(SizeEstimator.suggestedBitrateMbps(shortSide: shortSide, fps: fps, codec: codec))
        }

        apply(proposed)
        activePreset = nil
    }

    func apply(preset: ConversionPreset) {
        var s = preset.settings
        // Never upscale through a preset.
        if let target = s.resolution.targetHeight, target > source.info.shortSide { s.resolution = .original }
        if let fps = s.frameRate.value, Double(fps) > source.info.fps + 0.5 { s.frameRate = .original }
        if preset != .maxQuality {
            let shortSide = s.resolution.targetHeight ?? source.info.shortSide
            let suggested = SizeEstimator.suggestedBitrateMbps(shortSide: shortSide, fps: Double(s.frameRate.value ?? Int(source.info.fps)), codec: s.videoCodec)
            s.videoBitrateMbps = Self.roundBitrate(min(s.videoBitrateMbps, suggested))
        }
        apply(s)
        activePreset = preset
    }

    private func apply(_ proposed: ConversionSettings) {
        let result = CompatibilityMatrix.validate(proposed, source: source.info)
        settings = result.settings
        corrections = result.corrections
        warnings = CompatibilityMatrix.warnings(for: result.settings, source: source.info)
        estimate = SizeEstimator.estimate(settings: result.settings, source: source.info)
    }

    // MARK: Pre-flight

    /// Returns an error message when there isn't enough free space for the output.
    func diskSpaceProblem() -> String? {
        guard let free = FileStorage.availableCapacity() else { return nil }
        let needed = Int64(Double(estimate.bytes) * 1.5) + 200_000_000
        guard free < needed else { return nil }
        let fmt = ByteCountFormatter.string(fromByteCount: needed, countStyle: .file)
        let have = ByteCountFormatter.string(fromByteCount: free, countStyle: .file)
        return "Not enough free space. About \(fmt) is needed, but only \(have) is available."
    }

    static func roundBitrate(_ mbps: Double) -> Double {
        let clamped = min(max(mbps, ConversionSettings.videoBitrateRange.lowerBound), ConversionSettings.videoBitrateRange.upperBound)
        return (clamped * 10).rounded() / 10
    }
}
