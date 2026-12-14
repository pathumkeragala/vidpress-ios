import Foundation

/// Output frame geometry, shared by the command builder and the size estimator.
public enum OutputGeometry {
    /// Rotation-corrected output size. Scaling targets the short side so portrait clips
    /// get the same "1080p" as landscape ones; the long side keeps the aspect ratio (rounded to even).
    public static func outputSize(source: SourceMediaInfo, resolution: Resolution) -> (width: Int, height: Int) {
        guard let target = resolution.targetHeight else { return (source.width, source.height) }
        if source.isPortrait {
            let h = evenRound(Double(source.height) * Double(target) / Double(max(source.width, 1)))
            return (target, h)
        } else {
            let w = evenRound(Double(source.width) * Double(target) / Double(max(source.height, 1)))
            return (w, target)
        }
    }

    static func evenRound(_ v: Double) -> Int {
        let r = Int(v.rounded())
        return r % 2 == 0 ? r : r + 1
    }
}

/// Turns `ConversionSettings` into an FFmpeg argument vector.
///
/// Pure function. Paths are passed as discrete arguments (never concatenated into a shell
/// string) and prefixed with the `file:` protocol so names containing `:` or starting with `-`
/// can't be misread as options or protocols.
public enum FFmpegCommandBuilder {

    public static func arguments(settings: ConversionSettings,
                                 source: SourceMediaInfo?,
                                 inputPath: String,
                                 outputPath: String) -> [String] {
        var args: [String] = ["-hide_banner", "-nostdin", "-y", "-i", fileURI(inputPath)]

        if settings.outputMode == .audioOnly {
            let format = settings.audioOnlyFormat
            args += ["-vn", "-sn", "-dn", "-map", "0:a:0"]
            args += audioArguments(codec: format.codec, bitrateKbps: settings.audioBitrateKbps)
            args += ["-f", format.muxer, fileURI(outputPath)]
            return args
        }

        args += ["-map", "0:v:0", "-map", "0:a:0?", "-sn", "-dn"]
        args += videoArguments(settings: settings, source: source)
        args += audioArguments(codec: settings.audioCodec, bitrateKbps: settings.audioBitrateKbps)

        if settings.container == .mp4 || settings.container == .mov {
            args += ["-movflags", "+faststart"]
        }
        args += ["-map_metadata", "0", "-f", settings.container.muxer, fileURI(outputPath)]
        return args
    }

    /// Human-readable rendering (for logs and the README). Not used to execute anything.
    public static func render(_ args: [String]) -> String {
        (["ffmpeg"] + args.map(quoteForDisplay)).joined(separator: " ")
    }

    // MARK: - Video

    static func videoArguments(settings s: ConversionSettings, source: SourceMediaInfo?) -> [String] {
        guard let encoder = s.videoEncoder else {
            var copy = ["-c:v", "copy"]
            if (s.container == .mp4 || s.container == .mov), source?.videoCodec.lowercased() == "hevc" {
                copy += ["-tag:v", "hvc1"]
            }
            return copy
        }

        var args = ["-c:v", encoder]

        // Rate control.
        if s.usesCRF {
            args += ["-crf", String(s.crf), "-preset", s.preset.rawValue]
        } else {
            let kbps = Int((s.videoBitrateMbps * 1000).rounded())
            args += ["-b:v", "\(kbps)k"]
            if !s.isHardwareEncoder {
                args += ["-maxrate", "\(kbps * 2)k", "-bufsize", "\(kbps * 2)k"]
            }
        }

        // Profile.
        if let profile = s.profile.ffmpegValue {
            args += ["-profile:v", profile]
        }

        // Pixel format.
        if let pixFmt = resolvedPixelFormat(s) {
            args += ["-pix_fmt", pixFmt]
        }

        // Filters: scale (short side, keep aspect, even dims) and frame rate.
        var filters: [String] = []
        if let target = s.resolution.targetHeight {
            if let source, source.isPortrait {
                filters.append("scale=\(target):-2")
            } else {
                filters.append("scale=-2:\(target)")
            }
        }
        if let fps = s.frameRate.value {
            filters.append("fps=\(fps)")
        }
        if !filters.isEmpty {
            args += ["-vf", filters.joined(separator: ",")]
        }

        // Encoder-specific extras.
        switch encoder {
        case "libx265":
            args += ["-x265-params", "log-level=error"]
        case "h264_videotoolbox", "hevc_videotoolbox":
            args += ["-allow_sw", "1"]
        case "mpeg4", "wmv2", "mpeg2video":
            args += ["-g", "250"]
        default:
            break
        }

        if s.videoCodec == .hevc && (s.container == .mp4 || s.container == .mov) {
            args += ["-tag:v", "hvc1"] // required for Apple players / Photos
        }
        if s.videoCodec == .mpeg4 && s.container == .avi {
            args += ["-tag:v", "xvid"]
        }
        return args
    }

    /// Explicit `-pix_fmt`, or a safe default for encoders that need one.
    static func resolvedPixelFormat(_ s: ConversionSettings) -> String? {
        if s.pixelFormat != .default { return s.pixelFormat.rawValue }
        switch s.videoEncoder {
        case "hevc_videotoolbox" where s.profile == .main10: return "p010le"
        case "libx264", "libx265", "mpeg4", "mpeg2video", "wmv2": return "yuv420p"
        default: return nil
        }
    }

    // MARK: - Audio

    static func audioArguments(codec: AudioCodec, bitrateKbps: Int) -> [String] {
        guard let encoder = codec.encoder else { return ["-c:a", "copy"] }
        var args = ["-c:a", encoder]
        if codec.isLossy {
            args += ["-b:a", "\(bitrateKbps)k"]
        }
        return args
    }

    // MARK: - Helpers

    static func fileURI(_ path: String) -> String {
        path.hasPrefix("file:") ? path : "file:" + path
    }

    static func quoteForDisplay(_ arg: String) -> String {
        let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_./:=+,"))
        if !arg.isEmpty && arg.unicodeScalars.allSatisfy({ safe.contains($0) }) { return arg }
        return "'" + arg.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
