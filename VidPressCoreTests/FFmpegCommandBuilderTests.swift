import XCTest
@testable import VidPressCore

final class FFmpegCommandBuilderTests: XCTestCase {

    // MARK: Helpers

    private func build(_ configure: (inout ConversionSettings) -> Void,
                       source: SourceMediaInfo = Fixtures.landscape) -> (ConversionSettings, [String]) {
        var s = ConversionSettings()
        configure(&s)
        let validated = CompatibilityMatrix.validate(s, source: source).settings
        let args = FFmpegCommandBuilder.arguments(settings: validated, source: source,
                                                  inputPath: Fixtures.input,
                                                  outputPath: Fixtures.output(validated.outputFileExtension))
        return (validated, args)
    }

    private func value(after flag: String, in args: [String], file: StaticString = #filePath, line: UInt = #line) -> String? {
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    private func assertCommon(_ args: [String], muxer: String, ext: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(Array(args.prefix(5)), ["-hide_banner", "-nostdin", "-y", "-i", "file:" + Fixtures.input], file: file, line: line)
        XCTAssertEqual(value(after: "-f", in: args), muxer, file: file, line: line)
        XCTAssertEqual(args.last, "file:" + Fixtures.output(ext), file: file, line: line)
    }

    // MARK: MP4

    func testMP4_H264_VideoToolbox_AAC() {
        let (_, args) = build { $0.container = .mp4; $0.videoCodec = .h264; $0.compressionMode = .hardware; $0.videoBitrateMbps = 6; $0.audioCodec = .aac }
        assertCommon(args, muxer: "mp4", ext: "mp4")
        XCTAssertEqual(value(after: "-c:v", in: args), "h264_videotoolbox")
        XCTAssertEqual(value(after: "-b:v", in: args), "6000k")
        XCTAssertNil(value(after: "-crf", in: args))
        XCTAssertEqual(value(after: "-c:a", in: args), "aac")
        XCTAssertEqual(value(after: "-movflags", in: args), "+faststart")
    }

    func testMP4_H264_x264_CRF() {
        let (_, args) = build { $0.container = .mp4; $0.videoCodec = .h264; $0.compressionMode = .highQuality; $0.crf = 21; $0.preset = .slow }
        XCTAssertEqual(value(after: "-c:v", in: args), "libx264")
        XCTAssertEqual(value(after: "-crf", in: args), "21")
        XCTAssertEqual(value(after: "-preset", in: args), "slow")
        XCTAssertEqual(value(after: "-pix_fmt", in: args), "yuv420p")
        XCTAssertNil(value(after: "-b:v", in: args))
    }

    func testMP4_HEVC_VideoToolbox_Main10() {
        let (_, args) = build { $0.container = .mp4; $0.videoCodec = .hevc; $0.compressionMode = .hardware; $0.profile = .main10 }
        XCTAssertEqual(value(after: "-c:v", in: args), "hevc_videotoolbox")
        XCTAssertEqual(value(after: "-profile:v", in: args), "main10")
        XCTAssertEqual(value(after: "-pix_fmt", in: args), "p010le")
        XCTAssertEqual(value(after: "-tag:v", in: args), "hvc1")
    }

    func testMP4_HEVC_x265() {
        let (_, args) = build { $0.container = .mp4; $0.videoCodec = .hevc; $0.compressionMode = .highQuality; $0.crf = 28 }
        XCTAssertEqual(value(after: "-c:v", in: args), "libx265")
        XCTAssertEqual(value(after: "-crf", in: args), "28")
        XCTAssertEqual(value(after: "-x265-params", in: args), "log-level=error")
        XCTAssertEqual(value(after: "-tag:v", in: args), "hvc1")
    }

    func testMP4_MPEG4_MP3() {
        let (_, args) = build { $0.container = .mp4; $0.videoCodec = .mpeg4; $0.videoBitrateMbps = 4; $0.audioCodec = .mp3; $0.audioBitrateKbps = 192 }
        XCTAssertEqual(value(after: "-c:v", in: args), "mpeg4")
        XCTAssertEqual(value(after: "-b:v", in: args), "4000k")
        XCTAssertEqual(value(after: "-maxrate", in: args), "8000k")
        XCTAssertEqual(value(after: "-c:a", in: args), "libmp3lame")
        XCTAssertEqual(value(after: "-b:a", in: args), "192k")
    }

    func testMP4_CopyHEVC_TagsHvc1() {
        let (_, args) = build { $0.container = .mp4; $0.videoCodec = .copy; $0.audioCodec = .copy }
        XCTAssertEqual(value(after: "-c:v", in: args), "copy")
        XCTAssertEqual(value(after: "-tag:v", in: args), "hvc1")
        XCTAssertEqual(value(after: "-c:a", in: args), "copy")
        XCTAssertNil(value(after: "-vf", in: args))
    }

    // MARK: MOV

    func testMOV_H264_PCM() {
        let (_, args) = build { $0.container = .mov; $0.videoCodec = .h264; $0.audioCodec = .pcm }
        assertCommon(args, muxer: "mov", ext: "mov")
        XCTAssertEqual(value(after: "-c:a", in: args), "pcm_s16le")
        XCTAssertNil(value(after: "-b:a", in: args), "PCM has no bitrate")
    }

    func testMOV_HEVC_VideoToolbox() {
        let (_, args) = build { $0.container = .mov; $0.videoCodec = .hevc; $0.compressionMode = .hardware }
        XCTAssertEqual(value(after: "-c:v", in: args), "hevc_videotoolbox")
        XCTAssertEqual(value(after: "-allow_sw", in: args), "1")
    }

    func testMOV_CopyProRes() {
        let (s, args) = build({ $0.container = .mov; $0.videoCodec = .copy; $0.audioCodec = .copy }, source: Fixtures.prores)
        XCTAssertEqual(s.videoCodec, .copy)
        XCTAssertEqual(value(after: "-c:v", in: args), "copy")
        XCTAssertNil(value(after: "-tag:v", in: args))
    }

    // MARK: MKV

    func testMKV_H264() {
        let (_, args) = build { $0.container = .mkv; $0.videoCodec = .h264 }
        assertCommon(args, muxer: "matroska", ext: "mkv")
        XCTAssertNil(value(after: "-movflags", in: args))
        XCTAssertNil(value(after: "-tag:v", in: args))
    }

    func testMKV_HEVC_x265() {
        let (_, args) = build { $0.container = .mkv; $0.videoCodec = .hevc; $0.compressionMode = .highQuality; $0.crf = 30 }
        XCTAssertEqual(value(after: "-c:v", in: args), "libx265")
        XCTAssertNil(value(after: "-tag:v", in: args))
    }

    func testMKV_MPEG2() {
        let (_, args) = build { $0.container = .mkv; $0.videoCodec = .mpeg2 }
        XCTAssertEqual(value(after: "-c:v", in: args), "mpeg2video")
    }

    func testMKV_MPEG4() {
        let (_, args) = build { $0.container = .mkv; $0.videoCodec = .mpeg4 }
        XCTAssertEqual(value(after: "-c:v", in: args), "mpeg4")
    }

    // MARK: AVI

    func testAVI_MPEG4_MP3() {
        let (_, args) = build { $0.container = .avi; $0.videoCodec = .mpeg4; $0.audioCodec = .mp3 }
        assertCommon(args, muxer: "avi", ext: "avi")
        XCTAssertEqual(value(after: "-c:v", in: args), "mpeg4")
        XCTAssertEqual(value(after: "-tag:v", in: args), "xvid")
        XCTAssertEqual(value(after: "-c:a", in: args), "libmp3lame")
    }

    func testAVI_H264() {
        let (_, args) = build { $0.container = .avi; $0.videoCodec = .h264; $0.audioCodec = .mp3 }
        XCTAssertEqual(value(after: "-c:v", in: args), "h264_videotoolbox")
    }

    // MARK: MPEG

    func testMPEG_MPEG2_MP2() {
        let (_, args) = build { $0.container = .mpeg; $0.videoCodec = .mpeg2; $0.audioCodec = .mp2 }
        assertCommon(args, muxer: "mpeg", ext: "mpg")
        XCTAssertEqual(value(after: "-c:v", in: args), "mpeg2video")
        XCTAssertEqual(value(after: "-c:a", in: args), "mp2")
    }

    func testMPEG_MPEG2_MP3() {
        let (_, args) = build { $0.container = .mpeg; $0.videoCodec = .mpeg2; $0.audioCodec = .mp3 }
        XCTAssertEqual(value(after: "-c:a", in: args), "libmp3lame")
    }

    // MARK: WMV

    func testWMV_WMV2_WMA() {
        let (_, args) = build { $0.container = .wmv; $0.videoCodec = .wmv2; $0.audioCodec = .wma }
        assertCommon(args, muxer: "asf", ext: "wmv")
        XCTAssertEqual(value(after: "-c:v", in: args), "wmv2")
        XCTAssertEqual(value(after: "-c:a", in: args), "wmav2")
    }

    func testWMV_WMV2_MP3() {
        let (_, args) = build { $0.container = .wmv; $0.videoCodec = .wmv2; $0.audioCodec = .mp3 }
        XCTAssertEqual(value(after: "-c:a", in: args), "libmp3lame")
    }

    // MARK: Audio only

    func testAudioOnly_MP3() {
        let (_, args) = build { $0.outputMode = .audioOnly; $0.audioOnlyFormat = .mp3; $0.audioBitrateKbps = 256 }
        assertCommon(args, muxer: "mp3", ext: "mp3")
        XCTAssertTrue(args.contains("-vn"))
        XCTAssertNil(value(after: "-c:v", in: args))
        XCTAssertEqual(value(after: "-c:a", in: args), "libmp3lame")
        XCTAssertEqual(value(after: "-b:a", in: args), "256k")
    }

    func testAudioOnly_AAC() {
        let (_, args) = build { $0.outputMode = .audioOnly; $0.audioOnlyFormat = .aac }
        assertCommon(args, muxer: "adts", ext: "aac")
        XCTAssertEqual(value(after: "-c:a", in: args), "aac")
    }

    func testAudioOnly_WAV() {
        let (_, args) = build { $0.outputMode = .audioOnly; $0.audioOnlyFormat = .wav }
        assertCommon(args, muxer: "wav", ext: "wav")
        XCTAssertEqual(value(after: "-c:a", in: args), "pcm_s16le")
        XCTAssertNil(value(after: "-b:a", in: args))
    }

    // MARK: Filters and geometry

    func testScaleLandscapeByHeight() {
        let (_, args) = build { $0.resolution = .p720 }
        XCTAssertEqual(value(after: "-vf", in: args), "scale=-2:720")
    }

    func testScalePortraitByShortSide() {
        let (_, args) = build({ $0.resolution = .p1080; $0.frameRate = .fps30 }, source: Fixtures.portrait4K)
        XCTAssertEqual(value(after: "-vf", in: args), "scale=1080:-2,fps=30")
    }

    func testOutputGeometryKeepsAspectAndEvenDims() {
        let size = OutputGeometry.outputSize(source: Fixtures.portrait4K, resolution: .p720)
        XCTAssertEqual(size.width, 720)
        XCTAssertEqual(size.height, 1280)
        let odd = SourceMediaInfo(duration: 1, width: 1918, height: 1080, fps: 30, videoCodec: "h264", videoBitrateKbps: 1, fileSizeBytes: 1)
        XCTAssertEqual(OutputGeometry.outputSize(source: odd, resolution: .p720).width % 2, 0)
    }

    func testOptionalAudioMapForSilentSource() {
        let (_, args) = build({ $0.container = .mp4 }, source: Fixtures.silent)
        XCTAssertTrue(args.contains("0:a:0?"), "audio map must be optional so silent clips don't fail")
    }

    // MARK: Path safety

    func testPathsAreDiscreteArgumentsWithFileProtocol() {
        let weird = "/tmp/My Clip; rm -rf ~ 'quote' -vf:evil.mov"
        let out = "/tmp/-out:put.mp4"
        let args = FFmpegCommandBuilder.arguments(settings: ConversionSettings(), source: Fixtures.landscape,
                                                  inputPath: weird, outputPath: out)
        XCTAssertEqual(value(after: "-i", in: args), "file:" + weird)
        XCTAssertEqual(args.last, "file:" + out)
        XCTAssertEqual(args.filter { $0.contains("My Clip") }.count, 1)
        XCTAssertTrue(FFmpegCommandBuilder.render(args).contains("'file:/tmp/My Clip; rm -rf ~ '\\''quote'\\'' -vf:evil.mov'"))
    }

    // MARK: Exhaustive coverage

    /// Every valid container × codec × mode combination produces a well-formed command.
    func testEveryValidCombinationBuilds() {
        for container in ContainerFormat.allCases {
            for codec in CompatibilityMatrix.videoCodecs(for: container) {
                for mode in CompressionMode.allCases {
                    for audio in CompatibilityMatrix.audioCodecs(for: container) {
                        var s = ConversionSettings()
                        s.container = container; s.videoCodec = codec; s.compressionMode = mode; s.audioCodec = audio
                        let result = CompatibilityMatrix.validate(s, source: Fixtures.landscape)
                        let args = FFmpegCommandBuilder.arguments(settings: result.settings, source: Fixtures.landscape,
                                                                  inputPath: "/in.mov", outputPath: "/out")
                        XCTAssertEqual(value(after: "-f", in: args), container.muxer)
                        XCTAssertNotNil(value(after: "-c:v", in: args))
                        XCTAssertNotNil(value(after: "-c:a", in: args))
                        XCTAssertEqual(args.filter { $0 == "-i" }.count, 1)
                    }
                }
            }
        }
    }

    // MARK: README samples (exact output)

    func testReadmeSample1_SmallForSharing() {
        var s = ConversionPreset.smallForSharing.settings
        s.videoBitrateMbps = 2.5
        let args = FFmpegCommandBuilder.arguments(settings: s, source: Fixtures.landscape, inputPath: "/in.mov", outputPath: "/out.mp4")
        XCTAssertEqual(FFmpegCommandBuilder.render(args),
            "ffmpeg -hide_banner -nostdin -y -i file:/in.mov -map 0:v:0 -map '0:a:0?' -sn -dn -c:v h264_videotoolbox -b:v 2500k -vf scale=-2:720,fps=30 -allow_sw 1 -c:a aac -b:a 128k -movflags +faststart -map_metadata 0 -f mp4 file:/out.mp4")
    }

    func testReadmeSample2_MKV_x265() {
        var s = ConversionSettings()
        s.container = .mkv; s.videoCodec = .hevc; s.compressionMode = .highQuality; s.crf = 26; s.preset = .slow; s.audioCodec = .copy
        let args = FFmpegCommandBuilder.arguments(settings: s, source: Fixtures.landscape, inputPath: "/in.mov", outputPath: "/out.mkv")
        XCTAssertEqual(FFmpegCommandBuilder.render(args),
            "ffmpeg -hide_banner -nostdin -y -i file:/in.mov -map 0:v:0 -map '0:a:0?' -sn -dn -c:v libx265 -crf 26 -preset slow -pix_fmt yuv420p -x265-params log-level=error -c:a copy -map_metadata 0 -f matroska file:/out.mkv")
    }

    func testReadmeSample3_WMV() {
        var s = ConversionSettings()
        s.container = .wmv; s.videoCodec = .wmv2; s.videoBitrateMbps = 4; s.resolution = .p720; s.audioCodec = .wma; s.audioBitrateKbps = 192
        let args = FFmpegCommandBuilder.arguments(settings: s, source: Fixtures.landscape, inputPath: "/in.mov", outputPath: "/out.wmv")
        XCTAssertEqual(FFmpegCommandBuilder.render(args),
            "ffmpeg -hide_banner -nostdin -y -i file:/in.mov -map 0:v:0 -map '0:a:0?' -sn -dn -c:v wmv2 -b:v 4000k -maxrate 8000k -bufsize 8000k -pix_fmt yuv420p -vf scale=-2:720 -g 250 -c:a wmav2 -b:a 192k -map_metadata 0 -f asf file:/out.wmv")
    }
}
