import XCTest
@testable import VidPressCore

final class CompatibilityMatrixTests: XCTestCase {

    private func validate(_ configure: (inout ConversionSettings) -> Void,
                          source: SourceMediaInfo? = Fixtures.landscape) -> (ConversionSettings, [SettingsCorrection]) {
        var s = ConversionSettings()
        configure(&s)
        let r = CompatibilityMatrix.validate(s, source: source)
        return (r.settings, r.corrections)
    }

    func testWMVForcesWMV2AndWMA() {
        let (s, c) = validate { $0.container = .wmv; $0.videoCodec = .h264; $0.audioCodec = .aac }
        XCTAssertEqual(s.videoCodec, .wmv2)
        XCTAssertEqual(s.audioCodec, .wma)
        XCTAssertEqual(c.map(\.field), [.videoCodec, .audioCodec])
    }

    func testAVIRejectsHEVC() {
        let (s, c) = validate { $0.container = .avi; $0.videoCodec = .hevc; $0.audioCodec = .mp3 }
        XCTAssertEqual(s.videoCodec, .mpeg4)
        XCTAssertTrue(c.first?.message.contains("AVI") == true)
    }

    func testAVIRejectsAAC() {
        let (s, _) = validate { $0.container = .avi; $0.videoCodec = .mpeg4; $0.audioCodec = .aac }
        XCTAssertEqual(s.audioCodec, .mp3)
    }

    func testMPEGForcesMPEG2AndMP2() {
        let (s, _) = validate { $0.container = .mpeg; $0.videoCodec = .h264; $0.audioCodec = .aac }
        XCTAssertEqual(s.videoCodec, .mpeg2)
        XCTAssertEqual(s.audioCodec, .mp2)
    }

    func testCopyWithResizeFallsBackToEncode() {
        let (s, c) = validate { $0.container = .mp4; $0.videoCodec = .copy; $0.resolution = .p720 }
        XCTAssertEqual(s.videoCodec, .h264)
        XCTAssertTrue(c.contains { $0.message.contains("Resizing") })
    }

    func testCopyProResIntoMP4FallsBack() {
        let (s, _) = validate({ $0.container = .mp4; $0.videoCodec = .copy }, source: Fixtures.prores)
        XCTAssertEqual(s.videoCodec, .h264)
    }

    func testCopyProResIntoMOVAllowed() {
        let (s, c) = validate({ $0.container = .mov; $0.videoCodec = .copy; $0.audioCodec = .copy }, source: Fixtures.prores)
        XCTAssertEqual(s.videoCodec, .copy)
        XCTAssertEqual(s.audioCodec, .copy)
        XCTAssertTrue(c.isEmpty)
    }

    func testCopyPCMAudioIntoMP4Switches() {
        let (s, c) = validate({ $0.container = .mp4; $0.audioCodec = .copy }, source: Fixtures.prores)
        XCTAssertEqual(s.audioCodec, .aac)
        XCTAssertEqual(c.last?.field, .audioCodec)
    }

    func testProfilesPerCodec() {
        XCTAssertEqual(CompatibilityMatrix.profiles(for: .h264, mode: .hardware), [.default, .baseline, .main, .high])
        XCTAssertEqual(CompatibilityMatrix.profiles(for: .hevc, mode: .hardware), [.default, .main, .main10])
        XCTAssertFalse(CompatibilityMatrix.profiles(for: .hevc, mode: .highQuality).contains(.main10), "x265 build is 8-bit")
        XCTAssertEqual(CompatibilityMatrix.profiles(for: .mpeg2, mode: .hardware), [.default])
    }

    func testInvalidProfileReset() {
        let (s, c) = validate { $0.videoCodec = .hevc; $0.profile = .high }
        XCTAssertEqual(s.profile, .default)
        XCTAssertEqual(c.first?.field, .profile)
    }

    func testVideoToolboxPixelFormats() {
        XCTAssertEqual(CompatibilityMatrix.pixelFormats(for: .hevc, mode: .hardware, profile: .main10), [.default, .p010le])
        XCTAssertFalse(CompatibilityMatrix.pixelFormats(for: .h264, mode: .hardware, profile: .default).contains(where: \.isTenBit))
    }

    func testTenBitOnlyWithHEVCMain10() {
        for codec in VideoCodec.allCases {
            for mode in CompressionMode.allCases {
                for profile in CompatibilityMatrix.profiles(for: codec, mode: mode) {
                    let formats = CompatibilityMatrix.pixelFormats(for: codec, mode: mode, profile: profile)
                    if formats.contains(where: \.isTenBit) {
                        XCTAssertEqual(codec, .hevc)
                        XCTAssertEqual(profile, .main10)
                    }
                }
            }
        }
    }

    func testTenBitPixelFormatWithH264Reset() {
        let (s, c) = validate { $0.videoCodec = .h264; $0.pixelFormat = .yuv420p10le }
        XCTAssertEqual(s.pixelFormat, .default)
        XCTAssertTrue(c.first?.message.contains("10-bit") == true)
    }

    func testX264HighProfileDisallows444() {
        let (s, _) = validate { $0.videoCodec = .h264; $0.compressionMode = .highQuality; $0.profile = .high; $0.pixelFormat = .yuv444p }
        XCTAssertEqual(s.pixelFormat, .default)
    }

    func testCRFClampedPerCodec() {
        let (s, c) = validate { $0.videoCodec = .hevc; $0.compressionMode = .highQuality; $0.crf = 18 }
        XCTAssertEqual(s.crf, 20)
        XCTAssertEqual(c.first?.field, .crf)
        XCTAssertEqual(CompatibilityMatrix.crfRange(for: .h264), 18...35)
    }

    func testAudioBitrateClamped() {
        let (s, _) = validate { $0.audioBitrateKbps = 1000 }
        XCTAssertEqual(s.audioBitrateKbps, 320)
        let (low, _) = validate { $0.audioBitrateKbps = 32 }
        XCTAssertEqual(low.audioBitrateKbps, 96)
    }

    func testValidSettingsProduceNoCorrections() {
        let (_, c) = validate { $0.container = .mp4; $0.videoCodec = .h264; $0.audioCodec = .aac }
        XCTAssertTrue(c.isEmpty)
    }

    func testValidationIsIdempotentForAllCombinations() {
        for container in ContainerFormat.allCases {
            for codec in VideoCodec.allCases {
                for audio in AudioCodec.allCases {
                    for pix in PixelFormat.allCases {
                        var s = ConversionSettings()
                        s.container = container; s.videoCodec = codec; s.audioCodec = audio; s.pixelFormat = pix
                        let first = CompatibilityMatrix.validate(s, source: Fixtures.landscape).settings
                        let second = CompatibilityMatrix.validate(first, source: Fixtures.landscape)
                        XCTAssertEqual(first, second.settings)
                        XCTAssertTrue(second.corrections.isEmpty, "\(container) \(codec) \(audio) \(pix)")
                        XCTAssertTrue(CompatibilityMatrix.videoCodecs(for: container).contains(first.videoCodec))
                        XCTAssertTrue(CompatibilityMatrix.audioCodecs(for: container).contains(first.audioCodec))
                    }
                }
            }
        }
    }

    func testUpscaleWarning() {
        var s = ConversionSettings()
        s.resolution = .p2160
        let w = CompatibilityMatrix.warnings(for: s, source: Fixtures.landscape)
        XCTAssertEqual(w.map(\.kind), [.upscale])
    }

    func testNoUpscaleWarningForPortraitShortSide() {
        var s = ConversionSettings()
        s.resolution = .p1440
        XCTAssertTrue(CompatibilityMatrix.warnings(for: s, source: Fixtures.portrait4K).isEmpty)
    }

    func testFrameRateIncreaseWarning() {
        var s = ConversionSettings()
        s.frameRate = .fps60
        XCTAssertEqual(CompatibilityMatrix.warnings(for: s, source: Fixtures.landscape).map(\.kind), [.frameRateIncrease])
    }

    func testPhotosCompatibility() {
        XCTAssertTrue(ContainerFormat.mp4.isPhotosCompatible)
        XCTAssertTrue(ContainerFormat.mov.isPhotosCompatible)
        for c in [ContainerFormat.mkv, .avi, .mpeg, .wmv] { XCTAssertFalse(c.isPhotosCompatible) }
        var audio = ConversionSettings()
        audio.outputMode = .audioOnly
        XCTAssertFalse(audio.canSaveToPhotos)
    }
}
