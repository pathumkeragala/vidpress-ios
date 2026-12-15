# VidPress

An offline video converter and compressor for iPhone. You pick a video from Photos or Files, choose a container, codec, resolution and quality, and VidPress converts it on the device with FFmpeg and Apple's VideoToolbox hardware encoder. It makes no network calls and has no analytics.

[![Build unsigned IPA](https://github.com/pathumkeragala/vidpress-ios/actions/workflows/build-ipa.yml/badge.svg)](https://github.com/pathumkeragala/vidpress-ios/actions/workflows/build-ipa.yml)

## Features

- **Input:** pick from the photo library (PHPicker) or the Files app. A source card shows the thumbnail, duration, resolution, fps, video and audio codec, bitrate and file size.
- **Containers:** MP4, MOV, MKV, AVI, MPEG (.mpg), WMV.
- **Video codecs:** H.264, HEVC (H.265), MPEG-4 Part 2, MPEG-2, WMV2, and Copy (passthrough) when the source codec fits the container.
- **Audio:** keep original, AAC, MP3, WAV (PCM), MP2 or WMA where the container needs them. Bitrate runs from 96 to 320 kbps. *Extract audio only* outputs .mp3, .aac or .wav.
- **Resolution:** Original, 4K, 1440p, 1080p, 960p, 720p. Scaling targets the short side, so portrait clips also get "1080p". The aspect ratio is kept (`-2`), rotation is respected, and upscaling shows a warning.
- **Frame rate:** Original, 60, 30, 24 fps. Raising the frame rate above the source shows a warning.
- **Advanced** (collapsed by default): encoding profile (Baseline/Main/High for H.264, Main/Main10 for HEVC) and pixel format. Options are filtered by what the selected encoder supports.
- **Compression:**
  - *Default:* hardware VideoToolbox encoder with a bitrate slider and a numeric field (0.5–100 Mbps). It's fast and easy on the battery.
  - *High Quality:* software x264/x265. A CRF quality slider (x264 18–35, x265 20–38) and a speed slider (preset from ultrafast to veryslow).
- **Live size estimate:** the bottom bar always shows `Estimated output: ~123 MB (-64%)` and updates while you drag the sliders. CRF estimates are labelled *approx.*
- **Presets:** Small for sharing, Balanced, Max quality.
- **Auto-correction:** invalid combinations are fixed straight away, with a short explanation under the control (for example, WMV forces WMV2 + WMA/MP3).
- **Progress screen:** percent from FFmpeg statistics, elapsed time, ETA, speed ×, and Cancel. The job keeps running in the background through `BGContinuedProcessingTask` on iOS 26+, or `beginBackgroundTask` on older versions. Free disk space is checked before the job starts.
- **Fast path:** an MP4/MOV stream copy of H.264/HEVC uses AVFoundation's passthrough export.
- **Result:** before/after size, an AVPlayer preview, Save to Photos (add-only permission), Share, and Save to Files. Formats that Photos can't import (MKV, AVI, WMV, MPEG, audio) say so and offer Share or Files instead. Every output is kept in **History**.
- Dark Mode, Dynamic Type, SF Symbols, haptics, portrait and landscape.

## Screenshots

| Home | Settings | Progress | Result |
|------|----------|----------|--------|
| _coming soon_ | _coming soon_ | _coming soon_ | _coming soon_ |

## Format / codec compatibility

| Container | Video codecs | Audio codecs | Photos? |
|-----------|--------------|--------------|---------|
| MP4  | H.264, HEVC, MPEG-4, Copy | AAC, MP3, Copy | ✅ |
| MOV  | H.264, HEVC, MPEG-4, Copy (incl. ProRes) | AAC, MP3, PCM, Copy | ✅ |
| MKV  | H.264, HEVC, MPEG-4, MPEG-2, Copy | AAC, MP3, PCM, Copy | ❌ |
| AVI  | MPEG-4 (Xvid tag), H.264, Copy | MP3, PCM, Copy | ❌ |
| MPEG | MPEG-2 | MP2, MP3 | ❌ |
| WMV  | WMV2 | WMA (wmav2), MP3 | ❌ |
| Audio only | n/a | MP3, AAC (ADTS), WAV (PCM s16le) | ❌ |

| Encoder | Profiles | Pixel formats |
|---------|----------|---------------|
| h264_videotoolbox | Baseline, Main, High | nv12, yuv420p |
| hevc_videotoolbox | Main, Main10 | nv12, yuv420p; **p010le (Main10 only)** |
| libx264 | Baseline, Main, High | yuv420p; yuv422p/yuv444p with profile Default |
| libx265 (8-bit build) | Main | yuv420p; yuv422p/yuv444p with profile Default |
| mpeg4, wmv2 | n/a | yuv420p |
| mpeg2video | n/a | yuv420p, yuv422p |

You only get 10-bit output from HEVC Main10 on the hardware encoder.

## Architecture

```
VidPressCore/            pure Swift framework, unit-tested on the simulator
  ConversionSettings     Codable settings + presets + SourceMediaInfo
  CompatibilityMatrix    container ↔ video ↔ audio ↔ profile ↔ pixel format, validate() + warnings()
  FFmpegCommandBuilder   settings → [String] argv (no shell strings, file: protocol for paths)
  SizeEstimator          bitrate formula + CRF heuristic
VidPress/                SwiftUI app (MVVM, @Observable, async/await)
  Services/              MediaProbeService (AVFoundation), TranscodeService (actor, FFmpegKit + AVFoundation passthrough),
                         PhotoLibraryService, HistoryStore, BackgroundTaskManager, FileStorage
  ViewModels/            AppModel, SettingsViewModel, JobViewModel
  Views/                 Home → Settings → Progress → Result
```

The size estimate is `(videoKbps + audioKbps) × duration / 8 × (1 + ~2 % container overhead)`. In CRF mode it uses `width × height × fps × 0.075 bpp × codec efficiency × 2^-(CRF − ref)/6 × preset factor`, so treat it as approximate.

### Sample commands

These come from `FFmpegCommandBuilder`, and unit tests check the output exactly.

**Small for sharing** (MP4, H.264 VideoToolbox, 720p30, 2.5 Mbps, AAC 128k):
```
ffmpeg -hide_banner -nostdin -y -i file:/in.mov -map 0:v:0 -map '0:a:0?' -sn -dn -c:v h264_videotoolbox -b:v 2500k -vf scale=-2:720,fps=30 -allow_sw 1 -c:a aac -b:a 128k -movflags +faststart -map_metadata 0 -f mp4 file:/out.mp4
```

**MKV, x265 CRF 26, preset slow, audio copied:**
```
ffmpeg -hide_banner -nostdin -y -i file:/in.mov -map 0:v:0 -map '0:a:0?' -sn -dn -c:v libx265 -crf 26 -preset slow -pix_fmt yuv420p -x265-params log-level=error -c:a copy -map_metadata 0 -f matroska file:/out.mkv
```

**WMV, WMV2 4 Mbps 720p, WMA 192k:**
```
ffmpeg -hide_banner -nostdin -y -i file:/in.mov -map 0:v:0 -map '0:a:0?' -sn -dn -c:v wmv2 -b:v 4000k -maxrate 8000k -bufsize 8000k -pix_fmt yuv420p -vf scale=-2:720 -g 250 -c:a wmav2 -b:a 192k -map_metadata 0 -f asf file:/out.wmv
```

## Media engine

FFmpeg comes from **[FFmpegKitNext](https://github.com/arthenica/ffmpeg-kit-next)** (the official continuation of the retired FFmpegKit), built **from source** as iOS arm64 XCFrameworks by [`scripts/build-ffmpegkit.sh`](scripts/build-ffmpegkit.sh):

```
./ios.sh --arch=arm64 --xcframework --target=17.0 \
  --enable-lib-ios-videotoolbox --enable-lib-ios-audiotoolbox --enable-lib-ios-zlib \
  --enable-lib-ios-bzip2 --enable-lib-ios-libiconv --enable-lib-lame \
  --enable-gpl --enable-lib-x264 --enable-lib-x265
```

The native encoders (mpeg4, mpeg2video, wmv2, aac, mp2, wmav2, pcm_s16le) and the mp4/mov/matroska/avi/mpeg/asf muxers are part of FFmpeg's default build.

## Install the unsigned IPA (sideloading)

1. Download `VidPress-unsigned.ipa` from the latest [Release](https://github.com/pathumkeragala/vidpress-ios/releases). You can also take it from the Artifacts of a green Codemagic build ([`codemagic.yaml`](codemagic.yaml)), or from the `VidPress-unsigned-ipa` artifact of a green GitHub [Actions run](https://github.com/pathumkeragala/vidpress-ios/actions).
2. Sign and install it with an Apple ID:
   - **[Sideloadly](https://sideloadly.io)** (Windows/macOS): connect the iPhone, drop in the IPA, enter your Apple ID, and click Start.
   - **[AltStore](https://altstore.io)**: install AltServer on your computer, then open the IPA with AltStore on the phone.
3. On the iPhone, trust the developer profile in **Settings › General › VPN & Device Management**. On iOS 16+ also turn on **Developer Mode**.
4. **With a free Apple ID the app expires after 7 days.** Re-sign it with Sideloadly, or let AltStore refresh it. A paid developer account lasts a year.

## Build locally

Requirements: macOS with Xcode 16+ (iOS 17 SDK or newer), [Homebrew](https://brew.sh), and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen autoconf automake libtool pkg-config gettext cmake bison meson ninja nasm yasm gperf ragel texinfo autogen wget gnu-sed xz
./scripts/build-ffmpegkit.sh          # first build takes 30–90 min; output goes to ./Frameworks
xcodegen generate
open VidPress.xcodeproj               # set your team, run on a device (arm64 only)
```

Run the unit tests (no FFmpeg needed):

```bash
xcodegen generate
xcodebuild test -project VidPress.xcodeproj -scheme VidPressCore -destination 'platform=iOS Simulator,name=iPhone 16'
```

There are two equivalent CI pipelines. [`codemagic.yaml`](codemagic.yaml) runs on Codemagic's Apple Silicon Macs and is the one used for releases. GitHub Actions ([`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml)) depends on hosted macOS runner availability; it the tests, builds FFmpegKitNext (cached on version + flags + Xcode), archives with `CODE_SIGNING_ALLOWED=NO`, and packages `Payload/VidPress.app` into `VidPress-unsigned.ipa`. On `v*` tags it also attaches the IPA to a GitHub Release.

### CI on a self-hosted Mac

GitHub-hosted macOS runners can be scarce. To build on your own Mac instead:

1. Install Xcode (with the iOS Simulator runtime) and [Homebrew](https://brew.sh). The workflow installs the brew packages it needs.
2. Register the Mac under **Settings › Actions › Runners › New self-hosted runner** (macOS), and start it with `./run.sh` from a terminal, so it gets your PATH.
3. Set the repository variable `MACOS_RUNNER` to `["self-hosted","macOS"]`. Delete the variable to go back to `macos-latest`.

When `MACOS_RUNNER` is set, pull-request builds skip the macOS jobs, so code from forks never runs on your machine.

## License

**GPL-3.0.** See [LICENSE](LICENSE). The bundled FFmpeg is built with `--enable-gpl` and links x264 and x265, which are GPL, so the whole app is distributed under the GPL-3.0.

> ⚠️ The GPL build is **not App Store-compatible**. The App Store's terms add restrictions that conflict with the GPL.

### Switching to an LGPL / VideoToolbox-only build

```bash
FFMPEGKIT_VARIANT=lgpl ./scripts/build-ffmpegkit.sh
```

This drops `--enable-gpl --enable-lib-x264 --enable-lib-x265`. FFmpeg is then LGPL-2.1+, and LAME is LGPL. After that, also:

1. Hide the *High Quality* (x264/x265) mode, for example by making `CompressionMode.allCases` return only `.hardware`. Hardware H.264/HEVC, MPEG-4, MPEG-2 and WMV2 keep working.
2. Keep FFmpeg as dynamic frameworks (the default here) so users can replace the LGPL libraries, and include the LGPL notices and source offer.
3. Relicense the app's own code as you see fit.
