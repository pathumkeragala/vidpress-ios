import SwiftUI

struct ProgressScreen: View {
    @Environment(AppModel.self) private var model
    let job: JobViewModel
    @State private var confirmCancel = false

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            ring
            stats
            Spacer()
            footer
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(job.state == .running)
        .interactiveDismissDisabled(job.state == .running)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: job.state) { _, state in
            if state == .completed { model.showResult() }
        }
        .sensoryFeedback(trigger: job.state) { _, new in
            switch new {
            case .completed: return .success
            case .failed: return .error
            case .cancelled: return .warning
            case .running: return nil
            }
        }
        .confirmationDialog("Cancel conversion?", isPresented: $confirmCancel, titleVisibility: .visible) {
            Button("Cancel Conversion", role: .destructive) { job.cancel() }
            Button("Keep Going", role: .cancel) {}
        }
    }

    private var title: String {
        switch job.state {
        case .running: return "Converting"
        case .completed: return "Done"
        case .failed: return "Failed"
        case .cancelled: return "Cancelled"
        }
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(Color.accentColor.opacity(0.15), lineWidth: 16)
            Circle()
                .trim(from: 0, to: job.fraction)
                .stroke(stateColor, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.3), value: job.fraction)
            VStack(spacing: 4) {
                Text("\(Int((job.fraction * 100).rounded(.down)))%")
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(job.engine.isEmpty ? "Preparing…" : job.engine)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 220, height: 220)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int(job.fraction * 100)) percent")
    }

    private var stateColor: Color {
        switch job.state {
        case .failed: return .red
        case .cancelled: return .gray
        default: return .accentColor
        }
    }

    @ViewBuilder private var stats: some View {
        switch job.state {
        case .running, .completed:
            Card {
                Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                    GridRow {
                        InfoPill(symbol: "stopwatch", title: "Elapsed", value: Format.duration(job.elapsed))
                        InfoPill(symbol: "hourglass", title: "Remaining", value: job.eta.map(Format.duration) ?? "–")
                        InfoPill(symbol: "gauge.with.dots.needle.67percent", title: "Speed",
                                 value: job.speed > 0 ? String(format: "%.2f×", job.speed) : "–")
                    }
                }
            }
        case .failed(let message):
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    Label("The conversion failed", systemImage: "xmark.octagon.fill")
                        .font(.headline).foregroundStyle(.red)
                    Text(message).font(.footnote.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
        case .cancelled:
            Card {
                Label("Conversion cancelled. No file was saved.", systemImage: "stop.circle")
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var footer: some View {
        switch job.state {
        case .running:
            VStack(spacing: 10) {
                Button(role: .destructive) {
                    confirmCancel = true
                } label: {
                    Text("Cancel").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                Text("You can switch apps briefly; keep VidPress open for long videos.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        case .failed, .cancelled:
            Button {
                model.path.removeLast()
            } label: {
                Text("Back to Settings").frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
        case .completed:
            EmptyView()
        }
    }
}
