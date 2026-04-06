import SwiftUI

struct PulsingRecordIndicator: View {
    var isActive: Bool = true
    var size: CGFloat = 82
    var haloSize: CGFloat = 124

    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle()
                .fill(AppTheme.Colors.brandYellow.opacity(isActive ? 0.2 : 0.08))
                .frame(width: haloSize, height: haloSize)
                .scaleEffect(pulse ? 1.1 : 0.92)

            Circle()
                .fill(AppTheme.Colors.brandYellow)
                .frame(width: size, height: size)
                .overlay(
                    Image(systemName: "mic.fill")
                        .font(.system(size: size * 0.34, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.82))
                )
                .shadow(color: AppTheme.Colors.brandYellow.opacity(0.45), radius: isActive ? 14 : 0, x: 0, y: 0)
        }
        .onAppear {
            pulse = isActive
        }
        .onChange(of: isActive) { active in
            pulse = active
        }
        .animation(isActive ? .easeInOut(duration: 0.95).repeatForever(autoreverses: true) : .easeOut(duration: 0.25), value: pulse)
    }
}

struct LiveWaveformIndicator: View {
    let averagePowerLevel: Float
    let isRecording: Bool

    @State private var samples: [CGFloat] = Array(repeating: 0.1, count: 21)

    var body: some View {
        ZStack {
            HStack(alignment: .center, spacing: 5) {
                ForEach(Array(samples.enumerated()), id: \.offset) { _, sample in
                    Capsule()
                        .fill(waveColor(for: sample))
                        .frame(width: 6, height: barHeight(for: sample))
                }
            }

            PulsingRecordIndicator(
                isActive: isRecording,
                size: 64,
                haloSize: 102
            )
        }
        .frame(maxWidth: .infinity)
        .frame(height: 150)
        .onAppear {
            pushSample(level: normalizedLevel(from: averagePowerLevel))
        }
        .onChange(of: averagePowerLevel) { newLevel in
            pushSample(level: normalizedLevel(from: newLevel))
        }
        .onChange(of: isRecording) { active in
            if !active {
                withAnimation(.easeOut(duration: 0.2)) {
                    samples = Array(repeating: 0.1, count: 21)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isRecording ? "Live voice waveform" : "Recording standby")
    }

    private func pushSample(level: CGFloat) {
        let bounded = max(0.08, min(level, 1))
        let variation = CGFloat.random(in: -0.07...0.07)
        let next = max(0.08, min(bounded + variation, 1))
        let updated = Array(samples.dropFirst()) + [next]
        withAnimation(.easeOut(duration: 0.12)) {
            samples = updated
        }
    }

    private func normalizedLevel(from power: Float) -> CGFloat {
        guard isRecording else { return 0.08 }
        let clipped = max(-50, min(power, 0))
        let normalized = (clipped + 50) / 50
        return CGFloat(normalized)
    }

    private func barHeight(for sample: CGFloat) -> CGFloat {
        14 + (sample * 78)
    }

    private func waveColor(for sample: CGFloat) -> Color {
        sample > 0.42 ? AppTheme.Colors.brandYellow : AppTheme.Colors.brandYellow.opacity(0.45)
    }
}
