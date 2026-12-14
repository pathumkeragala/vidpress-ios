import XCTest
@testable import VidPressCore

final class SizeEstimatorTests: XCTestCase {

    func testBitrateFormulaIncludesTwoPercentOverhead() {
        // (2000 + 128) kbps × 60 s / 8 = 15,960,000 B; × 1.02 = 16,279,200 B
        XCTAssertEqual(SizeEstimator.bitrateBasedBytes(videoKbps: 2000, audioKbps: 128, duration: 60), 16_279_200)
    }

    func testZeroDuration() {
        XCTAssertEqual(SizeEstimator.bitrateBasedBytes(videoKbps: 5000, audioKbps: 128, duration: 0), 0)
    }

    func testEstimateTracksBitrateLive() {
        var s = ConversionSettings()
        s.videoCodec = .h264
        s.audioCodec = .aac
        s.audioBitrateKbps = 128
        s.videoBitrateMbps = 2
        let low = SizeEstimator.estimate(settings: s, source: Fixtures.landscape)
        s.videoBitrateMbps = 4
        let high = SizeEstimator.estimate(settings: s, source: Fixtures.landscape)
        XCTAssertEqual(low.bytes, 16_279_200)
        XCTAssertGreaterThan(high.bytes, low.bytes)
        XCTAssertFalse(low.isApproximate)
    }

    func testPercentChange() {
        let e = SizeEstimator.Estimate(bytes: 36, isApproximate: false, videoKbps: 0, audioKbps: 0)
        XCTAssertEqual(e.percentChange(from: 100), -64)
        XCTAssertEqual(e.percentChange(from: 0), 0)
    }

    func testCRFHigherMeansSmaller() {
        let a = SizeEstimator.crfVideoKbps(width: 1920, height: 1080, fps: 30, codec: .h264, crf: 20)
        let b = SizeEstimator.crfVideoKbps(width: 1920, height: 1080, fps: 30, codec: .h264, crf: 26)
        XCTAssertEqual(a / b, 2, accuracy: 0.001, "+6 CRF halves the bitrate")
    }

    func testCRFReferenceBitrateIsPlausible() {
        let kbps = SizeEstimator.crfVideoKbps(width: 1920, height: 1080, fps: 30, codec: .h264, crf: 23)
        XCTAssertTrue((3000...7000).contains(kbps), "1080p30 CRF23 ≈ 3–7 Mbps, got \(kbps)")
    }

    func testHEVCMoreEfficientThanH264AtDefaults() {
        let h264 = SizeEstimator.crfVideoKbps(width: 1920, height: 1080, fps: 30, codec: .h264, crf: 23)
        let hevc = SizeEstimator.crfVideoKbps(width: 1920, height: 1080, fps: 30, codec: .hevc, crf: 28)
        XCTAssertLessThan(hevc, h264)
    }

    func testSlowerPresetSmaller() {
        let fast = SizeEstimator.crfVideoKbps(width: 1280, height: 720, fps: 30, codec: .h264, crf: 23, preset: .ultrafast)
        let slow = SizeEstimator.crfVideoKbps(width: 1280, height: 720, fps: 30, codec: .h264, crf: 23, preset: .veryslow)
        XCTAssertLessThan(slow, fast)
    }

    func testResolutionAndFpsScaleCRFEstimate() {
        let p720 = SizeEstimator.crfVideoKbps(width: 1280, height: 720, fps: 30, codec: .h264, crf: 23)
        let p1080 = SizeEstimator.crfVideoKbps(width: 1920, height: 1080, fps: 30, codec: .h264, crf: 23)
        let p1080_60 = SizeEstimator.crfVideoKbps(width: 1920, height: 1080, fps: 60, codec: .h264, crf: 23)
        XCTAssertLessThan(p720, p1080)
        XCTAssertLessThan(p1080, p1080_60)
    }

    func testCRFEstimateIsApproximate() {
        var s = ConversionSettings()
        s.videoCodec = .hevc
        s.compressionMode = .highQuality
        s.crf = 28
        let e = SizeEstimator.estimate(settings: s, source: Fixtures.landscape)
        XCTAssertTrue(e.isApproximate)
        XCTAssertLessThan(e.bytes, Fixtures.landscape.fileSizeBytes)
    }

    func testCopyUsesSourceBitrate() {
        var s = ConversionSettings()
        s.videoCodec = .copy
        s.audioCodec = .copy
        let e = SizeEstimator.estimate(settings: s, source: Fixtures.landscape)
        XCTAssertEqual(e.videoKbps, 12_000)
        XCTAssertEqual(e.audioKbps, 128)
    }

    func testAudioOnlyWAVUsesPCMRate() {
        var s = ConversionSettings()
        s.outputMode = .audioOnly
        s.audioOnlyFormat = .wav
        let e = SizeEstimator.estimate(settings: s, source: Fixtures.landscape)
        XCTAssertEqual(e.audioKbps, 1536)
        XCTAssertEqual(e.bytes, 11_520_000) // 1536 kbps × 60 s / 8
    }

    func testAudioOnlyMP3() {
        var s = ConversionSettings()
        s.outputMode = .audioOnly
        s.audioOnlyFormat = .mp3
        s.audioBitrateKbps = 192
        let e = SizeEstimator.estimate(settings: s, source: Fixtures.landscape)
        XCTAssertEqual(e.videoKbps, 0)
        XCTAssertEqual(e.audioKbps, 192)
    }

    func testSilentSourceAddsNoAudio() {
        var s = ConversionSettings()
        s.audioCodec = .aac
        let e = SizeEstimator.estimate(settings: s, source: Fixtures.silent)
        XCTAssertEqual(e.audioKbps, 0)
    }

    func testSuggestedBitrateDecreasesWithResolution() {
        let uhd = SizeEstimator.suggestedBitrateMbps(shortSide: 2160, fps: 30, codec: .h264)
        let hd = SizeEstimator.suggestedBitrateMbps(shortSide: 720, fps: 30, codec: .h264)
        let hevc = SizeEstimator.suggestedBitrateMbps(shortSide: 2160, fps: 30, codec: .hevc)
        XCTAssertGreaterThan(uhd, hd)
        XCTAssertLessThan(hevc, uhd)
    }
}
