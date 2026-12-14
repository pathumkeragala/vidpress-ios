import AVFoundation
import UIKit
import VidPressCore

/// Reads source metadata and thumbnails with AVFoundation.
struct MediaProbeService {

    enum ProbeError: LocalizedError {
        case noVideoTrack
        var errorDescription: String? { "This file doesn't contain a video track that iOS can read." }
    }

    func probe(url: URL) async throws -> SourceMediaInfo {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let duration = try await asset.load(.duration).seconds
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw ProbeError.noVideoTrack
        }

        let (naturalSize, transform, fps, dataRate, formats) = try await videoTrack.load(
            .naturalSize, .preferredTransform, .nominalFrameRate, .estimatedDataRate, .formatDescriptions)

        let rotated = naturalSize.applying(transform)
        let width = Int(abs(rotated.width).rounded())
        let height = Int(abs(rotated.height).rounded())
        let angle = atan2(transform.b, transform.a) * 180 / .pi
        let rotation = (Int(angle.rounded()) + 360) % 360

        var codec = "unknown"
        var isHDR = false
        if let desc = formats.first {
            codec = Self.videoCodecName(CMFormatDescriptionGetMediaSubType(desc))
            if let transfer = CMFormatDescriptionGetExtension(desc, extensionKey: kCMFormatDescriptionExtension_TransferFunction) as? String {
                isHDR = transfer == (kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG as String)
                    || transfer == (kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ as String)
            }
        }

        var audioCodec: String?
        var audioKbps: Double?
        var sampleRate: Double?
        var channels: Int?
        if let audioTrack = try await asset.loadTracks(withMediaType: .audio).first {
            let (aRate, aFormats) = try await audioTrack.load(.estimatedDataRate, .formatDescriptions)
            audioKbps = aRate > 0 ? Double(aRate) / 1000 : nil
            if let desc = aFormats.first {
                audioCodec = Self.audioCodecName(CMFormatDescriptionGetMediaSubType(desc))
                if let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc)?.pointee {
                    sampleRate = asbd.mSampleRate
                    channels = Int(asbd.mChannelsPerFrame)
                }
            } else {
                audioCodec = "unknown"
            }
        }

        let fileSize = Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        var videoKbps = Double(dataRate) / 1000
        if videoKbps <= 0, duration > 0 {
            videoKbps = max(Double(fileSize) * 8 / duration / 1000 - (audioKbps ?? 0), 0)
        }

        return SourceMediaInfo(duration: duration, width: width, height: height, fps: Double(fps),
                               videoCodec: codec, videoBitrateKbps: videoKbps,
                               audioCodec: audioCodec, audioBitrateKbps: audioKbps,
                               audioSampleRate: sampleRate, audioChannels: channels,
                               fileSizeBytes: fileSize, rotationDegrees: rotation, isHDR: isHDR)
    }

    func thumbnail(url: URL, maxDimension: CGFloat = 600) async -> UIImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxDimension, height: maxDimension)
        let time = CMTime(seconds: 0.5, preferredTimescale: 600)
        guard let cgImage = try? await generator.image(at: time).image else { return nil }
        return UIImage(cgImage: cgImage)
    }

    static func videoCodecName(_ subtype: FourCharCode) -> String {
        switch subtype {
        case kCMVideoCodecType_H264: return "h264"
        case kCMVideoCodecType_HEVC, kCMVideoCodecType_HEVCWithAlpha, fourCC("hev1"): return "hevc"
        case kCMVideoCodecType_MPEG4Video: return "mpeg4"
        case kCMVideoCodecType_MPEG2Video: return "mpeg2"
        case kCMVideoCodecType_AppleProRes422, kCMVideoCodecType_AppleProRes422HQ,
             kCMVideoCodecType_AppleProRes422LT, kCMVideoCodecType_AppleProRes422Proxy,
             kCMVideoCodecType_AppleProRes4444, kCMVideoCodecType_AppleProRes4444XQ,
             kCMVideoCodecType_AppleProResRAW, kCMVideoCodecType_AppleProResRAWHQ: return "prores"
        default: return fourCCString(subtype)
        }
    }

    static func audioCodecName(_ subtype: FourCharCode) -> String {
        switch subtype {
        case kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2, kAudioFormatMPEG4AAC_LD: return "aac"
        case kAudioFormatMPEGLayer3: return "mp3"
        case kAudioFormatMPEGLayer2: return "mp2"
        case kAudioFormatLinearPCM: return "pcm"
        case kAudioFormatAppleLossless: return "alac"
        case kAudioFormatAC3: return "ac3"
        case kAudioFormatEnhancedAC3: return "eac3"
        case kAudioFormatOpus: return "opus"
        case kAudioFormatFLAC: return "flac"
        default: return fourCCString(subtype)
        }
    }

    static func fourCC(_ s: String) -> FourCharCode {
        s.utf8.reduce(0) { ($0 << 8) | FourCharCode($1) }
    }

    static func fourCCString(_ code: FourCharCode) -> String {
        let bytes = [24, 16, 8, 0].map { UInt8((code >> $0) & 0xFF) }
        let s = String(bytes: bytes, encoding: .ascii)?.trimmingCharacters(in: .whitespaces) ?? "?"
        return s.isEmpty ? "?" : s.lowercased()
    }
}
