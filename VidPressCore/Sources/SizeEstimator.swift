import Foundation

/// Output size prediction. Pure; recomputed on every settings change (including slider drags).
public enum SizeEstimator {

    public struct Estimate: Equatable, Sendable {
        public let bytes: Int64
        /// True for CRF-based estimates, which depend on content complexity.
        public let isApproximate: Bool
        public let videoKbps: Double
        public let audioKbps: Double

        /// Signed change versus the source, e.g. -64 for a 64 % reduction.
        public func percentChange(from sourceBytes: Int64) -> Int {
            guard sourceBytes > 0 else { return 0 }
            return Int(((Double(bytes) - Double(sourceBytes)) / Double(sourceBytes) * 100).rounded())
        }
    }

    /// Default container overhead (~2 %).
    public static let defaultOverhead = 0.02

    /// size ≈ (videoKbps + audioKbps) × duration / 8, plus container overhead.
    public static func bitrateBasedBytes(videoKbps: Double, audioKbps: Double, duration: Double,
                                         overhead: Double = defaultOverhead) -> Int64 {
        guard duration > 0 else { return 0 }
        let payloadBytes = (videoKbps + audioKbps) * 1000 * duration / 8
        return Int64((payloadBytes * (1 + overhead)).rounded())
    }

    /// Bits per pixel per frame produced by x264 at CRF 23, `medium`, for typical phone footage.
    static let referenceBitsPerPixel = 0.075

    /// CRF heuristic: resolution × fps × codec efficiency × CRF (bitrate halves every +6 CRF).
    public static func crfVideoKbps(width: Int, height: Int, fps: Double, codec: VideoCodec,
                                    crf: Int, preset: EncoderPreset = .medium) -> Double {
        let pixelsPerSecond = Double(width * height) * max(fps, 1)
        // Larger frames compress better per pixel.
        let resolutionFactor = pow(Double(1920 * 1080) / max(Double(width * height), 1), 0.15)
        // x265 at its default CRF 28 ≈ x264 at CRF 23 in quality; the efficiency factor covers it.
        let referenceCRF = Double(CompatibilityMatrix.defaultCRF(for: codec))
        let crfFactor = pow(2, -(Double(crf) - referenceCRF) / 6)
        let codecFactor = codec.efficiency
        let bps = pixelsPerSecond * referenceBitsPerPixel * resolutionFactor * crfFactor * codecFactor * preset.sizeFactor
        return bps / 1000
    }

    public static func audioKbps(for codec: AudioCodec, settings: ConversionSettings, source: SourceMediaInfo?) -> Double {
        switch codec {
        case .copy:
            guard let source, source.hasAudio else { return 0 }
            return source.audioBitrateKbps ?? 128
        case .pcm:
            let rate = source?.audioSampleRate ?? 48_000
            let channels = Double(source?.audioChannels ?? 2)
            return rate * channels * 16 / 1000
        default:
            if settings.outputMode == .video, let source, !source.hasAudio { return 0 }
            return Double(settings.audioBitrateKbps)
        }
    }

    public static func estimate(settings s: ConversionSettings, source: SourceMediaInfo) -> Estimate {
        let audio = audioKbps(for: s.effectiveAudioCodec, settings: s, source: source)

        if s.outputMode == .audioOnly {
            let overhead = s.audioOnlyFormat == .wav ? 0.0 : 0.01
            let bytes = bitrateBasedBytes(videoKbps: 0, audioKbps: audio, duration: source.duration, overhead: overhead)
            return Estimate(bytes: bytes, isApproximate: false, videoKbps: 0, audioKbps: audio)
        }

        let video: Double
        var approximate = false
        if s.videoCodec == .copy {
            video = source.videoBitrateKbps
        } else if s.usesCRF {
            let size = OutputGeometry.outputSize(source: source, resolution: s.resolution)
            let fps = s.frameRate.value.map(Double.init) ?? source.fps
            video = crfVideoKbps(width: size.width, height: size.height, fps: fps,
                                 codec: s.videoCodec, crf: s.crf, preset: s.preset)
            approximate = true
        } else {
            video = s.videoBitrateMbps * 1000
        }

        let bytes = bitrateBasedBytes(videoKbps: video, audioKbps: audio, duration: source.duration,
                                      overhead: s.container.overheadFraction)
        return Estimate(bytes: bytes, isApproximate: approximate, videoKbps: video, audioKbps: audio)
    }

    /// Reasonable starting bitrate (Mbps) for a resolution, used when presets or resolution change.
    public static func suggestedBitrateMbps(shortSide: Int, fps: Double, codec: VideoCodec) -> Double {
        let base: Double
        switch shortSide {
        case 2000...: base = 35
        case 1400..<2000: base = 16
        case 1000..<1400: base = 8
        case 900..<1000: base = 6
        default: base = 4
        }
        let fpsFactor = fps > 40 ? 1.5 : 1.0
        let value = base * fpsFactor * codec.efficiency
        return (value * 2).rounded() / 2
    }
}
