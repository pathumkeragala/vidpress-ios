import Foundation

enum Format {
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "–" }
        let total = Int(seconds.rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    static func bitrate(kbps: Double) -> String {
        kbps >= 1000 ? String(format: "%.1f Mbps", kbps / 1000) : String(format: "%.0f kbps", kbps)
    }

    static func fps(_ value: Double) -> String {
        abs(value - value.rounded()) < 0.05 ? "\(Int(value.rounded())) fps" : String(format: "%.2f fps", value)
    }

    static func percent(_ change: Int) -> String {
        change > 0 ? "+\(change)%" : "\(change)%"
    }

    static func codec(_ name: String?) -> String {
        guard let name else { return "None" }
        switch name {
        case "h264": return "H.264"
        case "hevc": return "HEVC"
        case "prores": return "ProRes"
        case "mpeg4": return "MPEG-4"
        case "mpeg2": return "MPEG-2"
        case "aac": return "AAC"
        case "mp3": return "MP3"
        case "pcm": return "PCM"
        case "alac": return "ALAC"
        case "ac3": return "AC-3"
        case "eac3": return "E-AC-3"
        default: return name.uppercased()
        }
    }
}
