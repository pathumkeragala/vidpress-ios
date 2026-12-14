import Foundation

/// Every user-facing knob for a conversion job. Pure value type; validated by `CompatibilityMatrix`.
public struct ConversionSettings: Codable, Equatable, Hashable, Sendable {
    public var outputMode: OutputMode = .video
    public var container: ContainerFormat = .mp4
    public var videoCodec: VideoCodec = .h264
    public var audioCodec: AudioCodec = .aac
    public var audioOnlyFormat: AudioOnlyFormat = .mp3
    public var audioBitrateKbps: Int = 160

    public var resolution: Resolution = .original
    public var frameRate: FrameRate = .original
    public var profile: EncodingProfile = .default
    public var pixelFormat: PixelFormat = .default

    public var compressionMode: CompressionMode = .hardware
    /// Target video bitrate in Mbps (used by VideoToolbox and native encoders).
    public var videoBitrateMbps: Double = 8
    /// Constant rate factor for x264 / x265 (High Quality mode).
    public var crf: Int = 23
    public var preset: EncoderPreset = .medium

    public init() {}

    public static let audioBitrateRange: ClosedRange<Int> = 96...320
    public static let audioBitrateSteps: [Int] = [96, 128, 160, 192, 256, 320]
    public static let videoBitrateRange: ClosedRange<Double> = 0.5...100

    /// True when the video stream is encoded with a CRF (x264 / x265) rather than a target bitrate.
    public var usesCRF: Bool {
        outputMode == .video && compressionMode == .highQuality && videoCodec.supportsCompressionModes
    }

    /// The FFmpeg encoder name for the current video codec + mode, or nil for passthrough.
    public var videoEncoder: String? {
        switch videoCodec {
        case .copy: return nil
        case .h264: return compressionMode == .hardware ? "h264_videotoolbox" : "libx264"
        case .hevc: return compressionMode == .hardware ? "hevc_videotoolbox" : "libx265"
        case .mpeg4: return "mpeg4"
        case .mpeg2: return "mpeg2video"
        case .wmv2: return "wmv2"
        }
    }

    public var isHardwareEncoder: Bool { videoEncoder?.hasSuffix("_videotoolbox") ?? false }

    /// Effective audio codec, accounting for audio-only mode.
    public var effectiveAudioCodec: AudioCodec {
        outputMode == .audioOnly ? audioOnlyFormat.codec : audioCodec
    }

    public var outputFileExtension: String {
        outputMode == .audioOnly ? audioOnlyFormat.fileExtension : container.fileExtension
    }

    /// Whether the produced file can be added to the Photos library.
    public var canSaveToPhotos: Bool {
        outputMode == .video && container.isPhotosCompatible
    }
}

/// Metadata about the source video, read with AVFoundation.
public struct SourceMediaInfo: Codable, Equatable, Hashable, Sendable {
    public var duration: Double
    /// Displayed (rotation-corrected) frame size.
    public var width: Int
    public var height: Int
    public var fps: Double
    /// Normalised codec name: "h264", "hevc", "prores", "mpeg4" … or a FourCC.
    public var videoCodec: String
    public var videoBitrateKbps: Double
    public var audioCodec: String?
    public var audioBitrateKbps: Double?
    public var audioSampleRate: Double?
    public var audioChannels: Int?
    public var fileSizeBytes: Int64
    public var rotationDegrees: Int
    public var isHDR: Bool

    public init(duration: Double, width: Int, height: Int, fps: Double, videoCodec: String,
                videoBitrateKbps: Double, audioCodec: String? = nil, audioBitrateKbps: Double? = nil,
                audioSampleRate: Double? = nil, audioChannels: Int? = nil, fileSizeBytes: Int64,
                rotationDegrees: Int = 0, isHDR: Bool = false) {
        self.duration = duration
        self.width = width
        self.height = height
        self.fps = fps
        self.videoCodec = videoCodec
        self.videoBitrateKbps = videoBitrateKbps
        self.audioCodec = audioCodec
        self.audioBitrateKbps = audioBitrateKbps
        self.audioSampleRate = audioSampleRate
        self.audioChannels = audioChannels
        self.fileSizeBytes = fileSizeBytes
        self.rotationDegrees = rotationDegrees
        self.isHDR = isHDR
    }

    public var hasAudio: Bool { audioCodec != nil }
    public var isPortrait: Bool { height > width }
    /// Length of the short side — what "1080p" refers to for both orientations.
    public var shortSide: Int { min(width, height) }
}

/// One-tap starting points shown as chips on the settings screen.
public enum ConversionPreset: String, CaseIterable, Identifiable, Sendable {
    case smallForSharing, balanced, maxQuality

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .smallForSharing: return "Small for sharing"
        case .balanced: return "Balanced"
        case .maxQuality: return "Max quality"
        }
    }

    public var symbolName: String {
        switch self {
        case .smallForSharing: return "paperplane"
        case .balanced: return "scale.3d"
        case .maxQuality: return "sparkles"
        }
    }

    public var settings: ConversionSettings {
        var s = ConversionSettings()
        switch self {
        case .smallForSharing:
            s.container = .mp4
            s.videoCodec = .h264
            s.compressionMode = .hardware
            s.resolution = .p720
            s.frameRate = .fps30
            s.videoBitrateMbps = 2.5
            s.audioCodec = .aac
            s.audioBitrateKbps = 128
        case .balanced:
            s.container = .mp4
            s.videoCodec = .hevc
            s.compressionMode = .hardware
            s.resolution = .p1080
            s.videoBitrateMbps = 6
            s.audioCodec = .aac
            s.audioBitrateKbps = 160
        case .maxQuality:
            s.container = .mov
            s.videoCodec = .hevc
            s.compressionMode = .highQuality
            s.crf = 20
            s.preset = .slow
            s.resolution = .original
            s.audioCodec = .aac
            s.audioBitrateKbps = 256
        }
        return s
    }
}
