import SwiftUI
import VidPressCore

struct SettingsScreen: View {
    @Environment(AppModel.self) private var model
    let viewModel: SettingsViewModel

    @State private var showAdvanced = false
    @State private var preflightError: String?

    private var s: ConversionSettings { viewModel.settings }

    var body: some View {
        Form {
            Section {
                SourceInfoCard(source: viewModel.source)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                presetChips
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
            } header: {
                Text("Presets")
            }

            formatSection
            if s.outputMode == .video {
                videoSection
            }
            audioSection
            if s.outputMode == .video {
                compressionSection
            }

            if !viewModel.warnings.isEmpty {
                Section("Heads up") {
                    ForEach(viewModel.warnings) { NoticeRow(text: $0.message, style: .warning) }
                }
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { summaryBar }
        .sensoryFeedback(.selection, trigger: viewModel.activePreset)
        .sensoryFeedback(.warning, trigger: viewModel.corrections.count) { old, new in new > old }
        .alert("Can't start", isPresented: Binding(get: { preflightError != nil }, set: { if !$0 { preflightError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(preflightError ?? "")
        }
        .animation(.default, value: viewModel.corrections)
        .animation(.default, value: s.outputMode)
    }

    // MARK: Presets

    private var presetChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(ConversionPreset.allCases) { preset in
                    let selected = viewModel.activePreset == preset
                    Button {
                        viewModel.apply(preset: preset)
                    } label: {
                        Label(preset.displayName, systemImage: preset.symbolName)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(selected ? Color.accentColor : Color(.secondarySystemGroupedBackground), in: Capsule())
                            .foregroundStyle(selected ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: Format

    private var formatSection: some View {
        Section("Format") {
            Picker("Output", selection: viewModel.binding(\.outputMode)) {
                ForEach(OutputMode.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)

            if s.outputMode == .video {
                Picker("Container", selection: viewModel.binding(\.container)) {
                    ForEach(ContainerFormat.allCases) { Text($0.displayName).tag($0) }
                }
                if !s.container.isPhotosCompatible {
                    NoticeRow(text: "\(s.container.displayName) files can't be added to Photos. You'll be able to share them or save to Files.", style: .info)
                }
            } else {
                Picker("Audio format", selection: viewModel.binding(\.audioOnlyFormat)) {
                    ForEach(AudioOnlyFormat.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    // MARK: Video

    private var videoSection: some View {
        Section("Video") {
            Picker("Codec", selection: viewModel.binding(\.videoCodec)) {
                ForEach(viewModel.videoCodecs) { Text($0.displayName).tag($0) }
            }
            corrections(.videoCodec)

            Picker("Resolution", selection: viewModel.binding(\.resolution)) {
                ForEach(Resolution.allCases) { res in
                    Text(resolutionLabel(res)).tag(res)
                }
            }
            .disabled(s.videoCodec == .copy)

            Picker("Frame rate", selection: viewModel.binding(\.frameRate)) {
                ForEach(FrameRate.allCases) { Text($0.displayName).tag($0) }
            }
            .disabled(s.videoCodec == .copy)

            DisclosureGroup("Advanced", isExpanded: $showAdvanced) {
                // All profiles are listed; ones that don't apply to the codec are disabled.
                LabeledContent("Profile") {
                    Menu {
                        ForEach(EncodingProfile.allCases) { profile in
                            Button {
                                viewModel.update { $0.profile = profile }
                            } label: {
                                if profile == s.profile {
                                    Label(profile.displayName, systemImage: "checkmark")
                                } else {
                                    Text(profile.displayName)
                                }
                            }
                            .disabled(!viewModel.profiles.contains(profile))
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(s.profile.displayName)
                            Image(systemName: "chevron.up.chevron.down").font(.caption)
                        }
                    }
                    .disabled(viewModel.profiles.count <= 1)
                }
                corrections(.profile)

                Picker("Pixel format", selection: viewModel.binding(\.pixelFormat)) {
                    ForEach(viewModel.pixelFormats) { Text($0.displayName).tag($0) }
                }
                .disabled(viewModel.pixelFormats.count <= 1)
                corrections(.pixelFormat)
            }
        }
    }

    private func resolutionLabel(_ res: Resolution) -> String {
        guard let target = res.targetHeight else { return "Original (\(viewModel.source.info.shortSide)p)" }
        return target > viewModel.source.info.shortSide ? "\(res.displayName) ↑" : res.displayName
    }

    // MARK: Audio

    private var audioSection: some View {
        Section("Audio") {
            if s.outputMode == .video {
                Picker("Codec", selection: viewModel.binding(\.audioCodec)) {
                    ForEach(viewModel.audioCodecs) { Text($0.displayName).tag($0) }
                }
                .disabled(!viewModel.source.info.hasAudio)
                corrections(.audioCodec)
                if !viewModel.source.info.hasAudio {
                    NoticeRow(text: "This video has no audio track.")
                }
            }
            if s.effectiveAudioCodec.isLossy {
                Picker("Bitrate", selection: viewModel.binding(\.audioBitrateKbps)) {
                    ForEach(ConversionSettings.audioBitrateSteps, id: \.self) { Text("\($0) kbps").tag($0) }
                }
            }
        }
    }

    // MARK: Compression

    private var compressionSection: some View {
        Section {
            if s.videoCodec == .copy {
                NoticeRow(text: "Passthrough copies the video stream as-is: no quality loss, size stays about the same.")
            } else {
                if s.videoCodec.supportsCompressionModes {
                    Picker("Mode", selection: viewModel.binding(\.compressionMode)) {
                        ForEach(CompressionMode.allCases) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                if s.usesCRF {
                    highQualityControls
                } else {
                    bitrateControls
                }
            }
        } header: {
            Text("Compression")
        } footer: {
            if s.videoCodec.supportsCompressionModes && s.videoCodec != .copy {
                Text(s.compressionMode == .hardware
                     ? "Hardware (VideoToolbox) encoding is fast and battery-friendly."
                     : "Software \(s.videoCodec == .h264 ? "x264" : "x265") gives smaller files at the same quality, but encodes slower.")
            }
        }
    }

    private var bitrateControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Video bitrate")
                Spacer()
                TextField("Mbps", value: viewModel.binding(\.videoBitrateMbps), format: .number.precision(.fractionLength(1)))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 70)
                    .textFieldStyle(.roundedBorder)
                Text("Mbps").foregroundStyle(.secondary)
            }
            Slider(value: Binding(get: { bitrateToSlider(s.videoBitrateMbps) },
                                  set: { v in viewModel.update { $0.videoBitrateMbps = sliderToBitrate(v) } }),
                   in: 0...1) {
                Text("Video bitrate")
            } minimumValueLabel: {
                Text("Smaller").font(.caption2)
            } maximumValueLabel: {
                Text("Better").font(.caption2)
            }
            corrections(.videoBitrate)
        }
    }

    // Log-scale slider so 0.5–10 Mbps gets most of the travel.
    private func bitrateToSlider(_ mbps: Double) -> Double {
        let r = ConversionSettings.videoBitrateRange
        return log(mbps / r.lowerBound) / log(r.upperBound / r.lowerBound)
    }

    private func sliderToBitrate(_ v: Double) -> Double {
        let r = ConversionSettings.videoBitrateRange
        let raw = r.lowerBound * pow(r.upperBound / r.lowerBound, v)
        return raw < 10 ? (raw * 10).rounded() / 10 : raw.rounded()
    }

    private var highQualityControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            let range = viewModel.crfRange
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Quality")
                    Spacer()
                    Text("CRF \(s.crf)").monospacedDigit().foregroundStyle(.secondary)
                }
                Slider(value: Binding(get: { Double(s.crf) }, set: { v in viewModel.update { $0.crf = Int(v.rounded()) } }),
                       in: Double(range.lowerBound)...Double(range.upperBound), step: 1)
                HStack {
                    Text("Higher quality")
                    Spacer()
                    Text("Smaller file")
                }
                .font(.caption2).foregroundStyle(.secondary)
            }
            corrections(.crf)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Speed")
                    Spacer()
                    Text(s.preset.rawValue).foregroundStyle(.secondary)
                }
                Slider(value: Binding(get: { Double(EncoderPreset.allCases.count - 1 - s.preset.index) },
                                      set: { v in
                                          let index = EncoderPreset.allCases.count - 1 - Int(v.rounded())
                                          viewModel.update { $0.preset = EncoderPreset.allCases[index] }
                                      }),
                       in: 0...Double(EncoderPreset.allCases.count - 1), step: 1)
                HStack {
                    Text("Smaller file, slower")
                    Spacer()
                    Text("Faster encode = larger file")
                }
                .font(.caption2).foregroundStyle(.secondary)
            }
            NoticeRow(text: "Size estimate is approximate — it depends on how complex the footage is.")
        }
    }

    // MARK: Summary bar

    private var summaryBar: some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Estimated output")
                        .font(.caption).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("~\(Format.bytes(viewModel.estimate.bytes))")
                            .font(.title3.weight(.bold)).monospacedDigit()
                            .contentTransition(.numericText())
                        Text("(\(Format.percent(viewModel.percentChange)))")
                            .font(.subheadline.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(viewModel.percentChange <= 0 ? .green : .orange)
                        if viewModel.estimate.isApproximate {
                            Text("approx.").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                Spacer()
                Button {
                    if let problem = viewModel.diskSpaceProblem() {
                        preflightError = problem
                    } else {
                        model.startJob()
                    }
                } label: {
                    Label("Convert", systemImage: "arrow.triangle.2.circlepath")
                        .font(.headline)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(.bar)
        .animation(.snappy, value: viewModel.estimate.bytes)
    }

    @ViewBuilder
    private func corrections(_ field: SettingsCorrection.Field) -> some View {
        ForEach(viewModel.corrections(for: field)) { NoticeRow(text: $0.message) }
    }
}
