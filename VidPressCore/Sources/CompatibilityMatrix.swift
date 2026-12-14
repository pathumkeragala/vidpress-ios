import Foundation

/// An automatic change applied to keep settings valid, shown inline next to the affected control.
public struct SettingsCorrection: Equatable, Hashable, Sendable, Identifiable {
    public enum Field: String, Sendable { case videoCodec, audioCodec, profile, pixelFormat, audioBitrate, crf, videoBitrate }
    public let field: Field
    public let message: String
    public var id: String { field.rawValue + message }

    public init(field: Field, message: String) {
        self.field = field
        self.message = message
    }
}

/// A non-blocking caution (e.g. upscaling) — settings are left as chosen.
public struct SettingsWarning: Equatable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable { case upscale, frameRateIncrease, hdrToSDR, passthroughHardware }
    public let kind: Kind
    public let message: String
    public var id: String { kind.rawValue }
}

/// Container ↔ video codec ↔ audio codec ↔ profile ↔ pixel format rules. Pure and deterministic.
public enum CompatibilityMatrix {

    // MARK: Container ↔ codecs

    public static func videoCodecs(for container: ContainerFormat) -> [VideoCodec] {
        switch container {
        case .mp4, .mov: return [.copy, .h264, .hevc, .mpeg4]
        case .mkv: return [.copy, .h264, .hevc, .mpeg4, .mpeg2]
        case .avi: return [.copy, .mpeg4, .h264]
        case .mpeg: return [.mpeg2]
        case .wmv: return [.wmv2]
        }
    }

    public static func defaultVideoCodec(for container: ContainerFormat) -> VideoCodec {
        switch container {
        case .mp4, .mov, .mkv: return .h264
        case .avi: return .mpeg4
        case .mpeg: return .mpeg2
        case .wmv: return .wmv2
        }
    }

    public static func audioCodecs(for container: ContainerFormat) -> [AudioCodec] {
        switch container {
        case .mp4: return [.copy, .aac, .mp3]
        case .mov: return [.copy, .aac, .mp3, .pcm]
        case .mkv: return [.copy, .aac, .mp3, .pcm]
        case .avi: return [.copy, .mp3, .pcm]
        case .mpeg: return [.mp2, .mp3]
        case .wmv: return [.wma, .mp3]
        }
    }

    public static func defaultAudioCodec(for container: ContainerFormat) -> AudioCodec {
        switch container {
        case .mp4, .mov, .mkv: return .aac
        case .avi: return .mp3
        case .mpeg: return .mp2
        case .wmv: return .wma
        }
    }

    /// Source video codecs that can be stream-copied into `container` without re-encoding.
    public static func canCopyVideo(sourceCodec: String?, into container: ContainerFormat) -> Bool {
        guard let codec = sourceCodec?.lowercased() else { return false }
        switch container {
        case .mp4: return ["h264", "hevc", "mpeg4"].contains(codec)
        case .mov: return ["h264", "hevc", "mpeg4", "prores"].contains(codec)
        case .mkv: return ["h264", "hevc", "mpeg4", "mpeg2", "prores"].contains(codec)
        case .avi: return ["h264", "mpeg4"].contains(codec)
        case .mpeg: return codec == "mpeg2"
        case .wmv: return codec == "wmv2"
        }
    }

    /// Source audio codecs that can be stream-copied into `container`.
    public static func canCopyAudio(sourceCodec: String?, into container: ContainerFormat) -> Bool {
        guard let codec = sourceCodec?.lowercased() else { return true } // no audio: nothing to copy
        switch container {
        case .mp4: return ["aac", "mp3", "alac", "ac3", "eac3"].contains(codec)
        case .mov: return ["aac", "mp3", "alac", "pcm", "ac3", "eac3"].contains(codec)
        case .mkv: return ["aac", "mp3", "alac", "pcm", "ac3", "eac3", "opus", "flac"].contains(codec)
        case .avi: return ["mp3", "pcm", "ac3"].contains(codec)
        case .mpeg: return ["mp2", "mp3", "ac3"].contains(codec)
        case .wmv: return ["wma", "mp3"].contains(codec)
        }
    }

    // MARK: Codec ↔ profile ↔ pixel format

    public static func profiles(for codec: VideoCodec, mode: CompressionMode) -> [EncodingProfile] {
        switch codec {
        case .h264: return [.default, .baseline, .main, .high]
        case .hevc:
            // The bundled x265 is an 8-bit build; 10-bit HEVC is produced by VideoToolbox only.
            return mode == .hardware ? [.default, .main, .main10] : [.default, .main]
        default: return [.default]
        }
    }

    /// Pixel formats the chosen encoder accepts with the given profile.
    public static func pixelFormats(for codec: VideoCodec, mode: CompressionMode, profile: EncodingProfile) -> [PixelFormat] {
        switch codec {
        case .copy:
            return [.default]
        case .h264:
            if mode == .hardware { return [.default, .nv12, .yuv420p] }
            // x264: 4:2:2 / 4:4:4 need High 4:2:2 / High 4:4:4 Predictive, i.e. profile left on Default.
            return profile == .default ? [.default, .yuv420p, .yuv422p, .yuv444p] : [.default, .yuv420p]
        case .hevc:
            if mode == .hardware {
                return profile == .main10 ? [.default, .p010le] : [.default, .nv12, .yuv420p]
            }
            return profile == .default ? [.default, .yuv420p, .yuv422p, .yuv444p] : [.default, .yuv420p]
        case .mpeg4, .wmv2:
            return [.default, .yuv420p]
        case .mpeg2:
            return [.default, .yuv420p, .yuv422p]
        }
    }

    public static func crfRange(for codec: VideoCodec) -> ClosedRange<Int> {
        codec == .hevc ? 20...38 : 18...35
    }

    public static func defaultCRF(for codec: VideoCodec) -> Int {
        codec == .hevc ? 28 : 23
    }

    // MARK: Validation

    /// Returns settings that are guaranteed to be a valid combination, plus an explanation of every change.
    public static func validate(_ input: ConversionSettings, source: SourceMediaInfo?) -> (settings: ConversionSettings, corrections: [SettingsCorrection]) {
        var s = input
        var corrections: [SettingsCorrection] = []

        // Audio bitrate is always clamped, regardless of mode.
        let clampedAudio = min(max(s.audioBitrateKbps, ConversionSettings.audioBitrateRange.lowerBound),
                               ConversionSettings.audioBitrateRange.upperBound)
        if clampedAudio != s.audioBitrateKbps {
            corrections.append(.init(field: .audioBitrate, message: "Audio bitrate must be between 96 and 320 kbps."))
            s.audioBitrateKbps = clampedAudio
        }

        if s.outputMode == .audioOnly {
            return (s, corrections)
        }

        let vRange = ConversionSettings.videoBitrateRange
        let clampedVideo = min(max(s.videoBitrateMbps, vRange.lowerBound), vRange.upperBound)
        if clampedVideo != s.videoBitrateMbps {
            corrections.append(.init(field: .videoBitrate, message: "Video bitrate must be between 0.5 and 100 Mbps."))
            s.videoBitrateMbps = clampedVideo
        }

        // 1. Container ↔ video codec.
        if !videoCodecs(for: s.container).contains(s.videoCodec) {
            let replacement = defaultVideoCodec(for: s.container)
            corrections.append(.init(field: .videoCodec,
                message: "\(s.container.displayName) can't hold \(s.videoCodec.displayName) video, switched to \(replacement.displayName)."))
            s.videoCodec = replacement
        }

        // 2. Passthrough only when nothing needs to touch the frames.
        if s.videoCodec == .copy {
            var reason: String?
            if !canCopyVideo(sourceCodec: source?.videoCodec, into: s.container) {
                let name = source?.videoCodec.uppercased() ?? "this"
                reason = "\(name) video can't be copied into \(s.container.displayName)"
            } else if s.resolution != .original {
                reason = "Resizing needs re-encoding"
            } else if s.frameRate != .original {
                reason = "Changing frame rate needs re-encoding"
            }
            if let reason {
                let replacement = defaultVideoCodec(for: s.container)
                corrections.append(.init(field: .videoCodec, message: "\(reason), switched to \(replacement.displayName)."))
                s.videoCodec = replacement
            }
        }

        // 3. Profile.
        let allowedProfiles = profiles(for: s.videoCodec, mode: s.compressionMode)
        if !allowedProfiles.contains(s.profile) {
            if s.profile != .default {
                corrections.append(.init(field: .profile,
                    message: "\(s.profile.displayName) profile isn't available for \(encoderLabel(s)), reset to Default."))
            }
            s.profile = .default
        }

        // 4. Pixel format.
        let allowedFormats = pixelFormats(for: s.videoCodec, mode: s.compressionMode, profile: s.profile)
        if !allowedFormats.contains(s.pixelFormat) {
            if s.pixelFormat != .default {
                let why = s.pixelFormat.isTenBit ? " (10-bit needs HEVC Main10 on the hardware encoder)" : ""
                corrections.append(.init(field: .pixelFormat,
                    message: "\(s.pixelFormat.rawValue) isn't supported by \(encoderLabel(s))\(why), reset to Default."))
            }
            s.pixelFormat = .default
        }

        // 5. CRF range for the software encoders.
        if s.videoCodec.supportsCompressionModes {
            let range = crfRange(for: s.videoCodec)
            if !range.contains(s.crf) {
                s.crf = min(max(s.crf, range.lowerBound), range.upperBound)
                corrections.append(.init(field: .crf, message: "Quality adjusted to the \(range.lowerBound)–\(range.upperBound) range of this encoder."))
            }
        }

        // 6. Container ↔ audio codec.
        if !audioCodecs(for: s.container).contains(s.audioCodec) {
            let replacement = defaultAudioCodec(for: s.container)
            corrections.append(.init(field: .audioCodec,
                message: "\(s.container.displayName) doesn't support \(s.audioCodec.displayName) audio, switched to \(replacement.displayName)."))
            s.audioCodec = replacement
        } else if s.audioCodec == .copy, let source, !canCopyAudio(sourceCodec: source.audioCodec, into: s.container) {
            let replacement = defaultAudioCodec(for: s.container)
            corrections.append(.init(field: .audioCodec,
                message: "Original \(source.audioCodec?.uppercased() ?? "") audio can't go into \(s.container.displayName), switched to \(replacement.displayName)."))
            s.audioCodec = replacement
        }

        return (s, corrections)
    }

    /// Cautions that don't change the settings.
    public static func warnings(for s: ConversionSettings, source: SourceMediaInfo?) -> [SettingsWarning] {
        guard let source, s.outputMode == .video else { return [] }
        var result: [SettingsWarning] = []
        if let target = s.resolution.targetHeight, target > source.shortSide {
            result.append(.init(kind: .upscale,
                message: "\(s.resolution.displayName) is larger than the source (\(source.shortSide)p). The video will be upscaled, which adds size but no detail."))
        }
        if let fps = s.frameRate.value, Double(fps) > source.fps + 0.5 {
            result.append(.init(kind: .frameRateIncrease,
                message: "Source is \(Int(source.fps.rounded())) fps. Converting to \(fps) fps duplicates frames and won't look smoother."))
        }
        if source.isHDR && s.videoCodec != .copy && !(s.profile == .main10 || s.pixelFormat.isTenBit) {
            result.append(.init(kind: .hdrToSDR,
                message: "The source is HDR. 8-bit output may look washed out; choose HEVC Main10 to keep 10-bit."))
        }
        return result
    }

    private static func encoderLabel(_ s: ConversionSettings) -> String {
        guard s.videoCodec.supportsCompressionModes else { return s.videoCodec.displayName }
        return s.compressionMode == .hardware ? "\(s.videoCodec.displayName) (hardware)" : (s.videoCodec == .h264 ? "x264" : "x265")
    }
}
