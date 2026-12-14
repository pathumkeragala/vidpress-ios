import Foundation

// MARK: - Output mode

public enum OutputMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case video
    case audioOnly

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .video: return "Video"
        case .audioOnly: return "Extract audio only"
        }
    }
}

// MARK: - Container

public enum ContainerFormat: String, Codable, CaseIterable, Identifiable, Sendable {
    case mp4, mov, mkv, avi, mpeg, wmv

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .mp4: return "MP4"
        case .mov: return "MOV"
        case .mkv: return "MKV"
        case .avi: return "AVI"
        case .mpeg: return "MPEG"
        case .wmv: return "WMV"
        }
    }

    public var fileExtension: String {
        switch self {
        case .mp4: return "mp4"
        case .mov: return "mov"
        case .mkv: return "mkv"
        case .avi: return "avi"
        case .mpeg: return "mpg"
        case .wmv: return "wmv"
        }
    }

    /// FFmpeg muxer name passed to `-f`.
    public var muxer: String {
        switch self {
        case .mp4: return "mp4"
        case .mov: return "mov"
        case .mkv: return "matroska"
        case .avi: return "avi"
        case .mpeg: return "mpeg"
        case .wmv: return "asf"
        }
    }

    /// Whether the Photos app can import this container.
    public var isPhotosCompatible: Bool { self == .mp4 || self == .mov }

    /// Container-level overhead used by the size estimator (fraction of payload).
    public var overheadFraction: Double {
        switch self {
        case .mpeg: return 0.04   // PS pack headers are heavier
        case .avi, .wmv: return 0.03
        default: return 0.02
        }
    }
}

// MARK: - Video codec

public enum VideoCodec: String, Codable, CaseIterable, Identifiable, Sendable {
    case copy, h264, hevc, mpeg4, mpeg2, wmv2

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .copy: return "Copy (passthrough)"
        case .h264: return "H.264"
        case .hevc: return "HEVC (H.265)"
        case .mpeg4: return "MPEG-4 Part 2"
        case .mpeg2: return "MPEG-2"
        case .wmv2: return "WMV2"
        }
    }

    /// True for codecs that support the hardware / x26x compression modes.
    public var supportsCompressionModes: Bool { self == .h264 || self == .hevc }

    /// Relative bitrate needed for the same visual quality (H.264 = 1.0).
    public var efficiency: Double {
        switch self {
        case .copy, .h264: return 1.0
        case .hevc: return 0.6
        case .mpeg4: return 1.5
        case .mpeg2: return 2.2
        case .wmv2: return 1.7
        }
    }
}

// MARK: - Audio codec

public enum AudioCodec: String, Codable, CaseIterable, Identifiable, Sendable {
    case copy, aac, mp3, pcm, mp2, wma

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .copy: return "Keep original"
        case .aac: return "AAC"
        case .mp3: return "MP3"
        case .pcm: return "WAV (PCM)"
        case .mp2: return "MP2"
        case .wma: return "WMA"
        }
    }

    public var encoder: String? {
        switch self {
        case .copy: return nil
        case .aac: return "aac"
        case .mp3: return "libmp3lame"
        case .pcm: return "pcm_s16le"
        case .mp2: return "mp2"
        case .wma: return "wmav2"
        }
    }

    public var isLossy: Bool {
        switch self {
        case .aac, .mp3, .mp2, .wma: return true
        case .copy, .pcm: return false
        }
    }
}

/// Output format for "Extract audio only".
public enum AudioOnlyFormat: String, Codable, CaseIterable, Identifiable, Sendable {
    case mp3, aac, wav

    public var id: String { rawValue }
    public var displayName: String { rawValue.uppercased() }
    public var fileExtension: String { rawValue }

    public var codec: AudioCodec {
        switch self {
        case .mp3: return .mp3
        case .aac: return .aac
        case .wav: return .pcm
        }
    }

    public var muxer: String {
        switch self {
        case .mp3: return "mp3"
        case .aac: return "adts"
        case .wav: return "wav"
        }
    }
}

// MARK: - Resolution

public enum Resolution: String, Codable, CaseIterable, Identifiable, Sendable {
    case original, p2160, p1440, p1080, p960, p720

    public var id: String { rawValue }

    /// Target length of the *short* side of the frame (height for landscape video).
    public var targetHeight: Int? {
        switch self {
        case .original: return nil
        case .p2160: return 2160
        case .p1440: return 1440
        case .p1080: return 1080
        case .p960: return 960
        case .p720: return 720
        }
    }

    public var displayName: String {
        switch self {
        case .original: return "Original"
        case .p2160: return "4K (2160p)"
        case .p1440: return "2K (1440p)"
        case .p1080: return "FHD (1080p)"
        case .p960: return "960p"
        case .p720: return "HD (720p)"
        }
    }
}

// MARK: - Frame rate

public enum FrameRate: String, Codable, CaseIterable, Identifiable, Sendable {
    case original, fps60, fps30, fps24

    public var id: String { rawValue }

    public var value: Int? {
        switch self {
        case .original: return nil
        case .fps60: return 60
        case .fps30: return 30
        case .fps24: return 24
        }
    }

    public var displayName: String {
        if let value { return "\(value) fps" }
        return "Original"
    }
}

// MARK: - Profile

public enum EncodingProfile: String, Codable, CaseIterable, Identifiable, Sendable {
    case `default`, baseline, main, high, main10

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .default: return "Default"
        case .baseline: return "Baseline"
        case .main: return "Main"
        case .high: return "High"
        case .main10: return "Main10"
        }
    }

    /// Value passed to `-profile:v`.
    public var ffmpegValue: String? {
        switch self {
        case .default: return nil
        case .baseline: return "baseline"
        case .main: return "main"
        case .high: return "high"
        case .main10: return "main10"
        }
    }
}

// MARK: - Pixel format

public enum PixelFormat: String, Codable, CaseIterable, Identifiable, Sendable {
    case `default`, yuv420p, yuv420p10le, nv12, p010le, yuv422p, yuv444p

    public var id: String { rawValue }

    public var displayName: String { self == .default ? "Default" : rawValue }

    public var isTenBit: Bool { self == .yuv420p10le || self == .p010le }
}

// MARK: - Compression

public enum CompressionMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case hardware
    case highQuality

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .hardware: return "Default"
        case .highQuality: return "High Quality"
        }
    }
}

/// x264 / x265 speed presets, fastest first.
public enum EncoderPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case ultrafast, superfast, veryfast, faster, fast, medium, slow, slower, veryslow

    public var id: String { rawValue }
    public var index: Int { Self.allCases.firstIndex(of: self)! }

    /// Size multiplier relative to `medium` (faster presets compress worse).
    public var sizeFactor: Double {
        switch self {
        case .ultrafast: return 1.9
        case .superfast: return 1.55
        case .veryfast: return 1.3
        case .faster: return 1.15
        case .fast: return 1.07
        case .medium: return 1.0
        case .slow: return 0.95
        case .slower: return 0.92
        case .veryslow: return 0.9
        }
    }
}
