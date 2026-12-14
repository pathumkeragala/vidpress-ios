import SwiftUI
import VidPressCore

/// Rounded card container used across screens.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct InfoPill: View {
    let symbol: String
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(title, systemImage: symbol)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Thumbnail + metadata grid for the source video.
struct SourceInfoCard: View {
    let source: SourceVideo

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    thumbnail
                    VStack(alignment: .leading, spacing: 4) {
                        Text(source.name)
                            .font(.headline)
                            .lineLimit(2)
                        Text(Format.bytes(source.info.fileSizeBytes))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if source.info.isHDR {
                            Text("HDR")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.orange.opacity(0.2), in: Capsule())
                                .foregroundStyle(.orange)
                        }
                    }
                    Spacer(minLength: 0)
                }
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                    GridRow {
                        InfoPill(symbol: "clock", title: "Duration", value: Format.duration(source.info.duration))
                        InfoPill(symbol: "aspectratio", title: "Resolution", value: "\(source.info.width)×\(source.info.height)")
                    }
                    GridRow {
                        InfoPill(symbol: "film.stack", title: "Frame rate", value: Format.fps(source.info.fps))
                        InfoPill(symbol: "speedometer", title: "Bitrate",
                                 value: Format.bitrate(kbps: source.info.videoBitrateKbps + (source.info.audioBitrateKbps ?? 0)))
                    }
                    GridRow {
                        InfoPill(symbol: "video", title: "Video codec", value: Format.codec(source.info.videoCodec))
                        InfoPill(symbol: "waveform", title: "Audio codec", value: Format.codec(source.info.audioCodec))
                    }
                }
            }
        }
    }

    @ViewBuilder private var thumbnail: some View {
        Group {
            if let image = source.thumbnail {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "film").font(.title).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.tertiarySystemFill))
            }
        }
        .frame(width: 96, height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Inline explanation shown under a control.
struct NoticeRow: View {
    enum Style { case info, warning }
    let text: String
    var style: Style = .info

    var body: some View {
        Label {
            Text(text).font(.footnote)
        } icon: {
            Image(systemName: style == .info ? "wand.and.stars" : "exclamationmark.triangle.fill")
                .foregroundStyle(style == .info ? Color.accentColor : .orange)
        }
        .foregroundStyle(.secondary)
    }
}
