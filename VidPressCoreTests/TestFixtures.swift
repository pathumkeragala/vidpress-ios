import VidPressCore

enum Fixtures {
    /// 1080p30 landscape iPhone HEVC clip, 60 s, 12 Mbps, AAC audio.
    static let landscape = SourceMediaInfo(duration: 60, width: 1920, height: 1080, fps: 30, videoCodec: "hevc",
                                           videoBitrateKbps: 12_000, audioCodec: "aac", audioBitrateKbps: 128,
                                           audioSampleRate: 48_000, audioChannels: 2, fileSizeBytes: 91_000_000)

    /// 4K60 portrait H.264 clip, rotated 90°.
    static let portrait4K = SourceMediaInfo(duration: 30, width: 2160, height: 3840, fps: 60, videoCodec: "h264",
                                            videoBitrateKbps: 45_000, audioCodec: "aac", audioBitrateKbps: 192,
                                            audioSampleRate: 44_100, audioChannels: 2, fileSizeBytes: 170_000_000,
                                            rotationDegrees: 90)

    /// ProRes .mov with PCM audio.
    static let prores = SourceMediaInfo(duration: 10, width: 1920, height: 1080, fps: 24, videoCodec: "prores",
                                        videoBitrateKbps: 147_000, audioCodec: "pcm", audioBitrateKbps: 1536,
                                        audioSampleRate: 48_000, audioChannels: 2, fileSizeBytes: 186_000_000)

    /// Silent 720p clip.
    static let silent = SourceMediaInfo(duration: 20, width: 1280, height: 720, fps: 30, videoCodec: "h264",
                                        videoBitrateKbps: 5_000, fileSizeBytes: 12_500_000)

    static let input = "/private/var/mobile/tmp/Imports/in.mov"
    static func output(_ ext: String) -> String { "/private/var/mobile/tmp/Working/out.\(ext)" }
}
