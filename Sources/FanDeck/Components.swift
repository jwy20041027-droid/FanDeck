import SwiftUI
import FanDeckShared

// MARK: - Surfaces & buttons

extension View {
    func glassPanel(radius: CGFloat = 24, tint: Color? = nil, shadowed: Bool = true) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self
            .background {
                ZStack {
                    shape.fill(
                        LinearGradient(colors: [Color.white.opacity(0.078), Color.white.opacity(0.028)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    if let tint {
                        shape.fill(
                            LinearGradient(colors: [tint.opacity(0.15), tint.opacity(0.025), .clear],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                    }
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.045), Color.white.opacity(0.09)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
            }
            .clipShape(shape)
            .shadow(color: .black.opacity(shadowed ? 0.28 : 0), radius: 22, x: 0, y: 14)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.mint
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 12 : 13, weight: .semibold, design: .rounded))
            .foregroundStyle(Color(red: 0.03, green: 0.08, blue: 0.09).opacity(configuration.isPressed ? 0.72 : 1))
            .padding(.horizontal, compact ? 13 : 16)
            .padding(.vertical, compact ? 8 : 10)
            .background {
                Capsule(style: .continuous)
                    .fill(LinearGradient(colors: [tint, tint.opacity(0.80)], startPoint: .top, endPoint: .bottom))
            }
            .overlay {
                Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.30), lineWidth: 1)
            }
            .shadow(color: tint.opacity(configuration.isPressed ? 0.12 : 0.30), radius: 12, x: 0, y: 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = .white
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 12 : 13, weight: .semibold, design: .rounded))
            .foregroundStyle(tint.opacity(configuration.isPressed ? 0.65 : 0.94))
            .padding(.horizontal, compact ? 12 : 14)
            .padding(.vertical, compact ? 8 : 9)
            .background {
                Capsule(style: .continuous).fill(Color.white.opacity(configuration.isPressed ? 0.13 : 0.065))
            }
            .overlay {
                Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct BareButtonStyle: ButtonStyle {
    var tint: Color = Theme.textSecondary
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(tint.opacity(configuration.isPressed ? 0.55 : 0.92))
            .contentShape(Rectangle())
    }
}

struct LogoMark: View {
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .fill(LinearGradient(colors: [Theme.mint, Theme.sky], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
            Image(systemName: "fanblades.fill")
                .font(.system(size: size * 0.52, weight: .semibold))
                .foregroundStyle(Color(red: 0.03, green: 0.08, blue: 0.11))
        }
        .frame(width: size, height: size)
        .shadow(color: Theme.mint.opacity(0.28), radius: 10, x: 0, y: 5)
    }
}

struct StatusPill: View {
    let text: String
    var tint: Color = Theme.success
    var icon: String = "checkmark.circle.fill"
    var pulsing: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            if pulsing {
                Circle().fill(tint).frame(width: 6, height: 6)
                    .shadow(color: tint.opacity(0.8), radius: 4)
            } else {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule(style: .continuous).fill(tint.opacity(0.11)))
        .overlay(Capsule(style: .continuous).strokeBorder(tint.opacity(0.25), lineWidth: 1))
    }
}

struct HoverIconButton: View {
    let icon: String
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(hovering ? Theme.textPrimary : Theme.textSecondary)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.white.opacity(hovering ? 0.10 : 0.055)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering = $0 }
    }
}

// MARK: - Fan telemetry

struct FanRowView: View {
    let fan: FanReading
    let accent: Color
    let statusText: String

    private var progress: Double {
        guard fan.maxRPM > fan.minRPM else { return 0.5 }
        return min(max((fan.actualRPM - fan.minRPM) / (fan.maxRPM - fan.minRPM), 0), 1)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 11) {
            Text("F\(fan.index)")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(accent)
                .frame(width: 30, height: 24)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(accent.opacity(0.13)))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(accent.opacity(0.22), lineWidth: 1))

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("风扇 \(fan.index + 1)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 4)
                    Text("\(Int(fan.actualRPM.rounded()))")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                    Text("RPM")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(0.6)
                        .foregroundStyle(Theme.textTertiary)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.07))
                        Capsule()
                            .fill(LinearGradient(colors: [accent.opacity(0.62), accent], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(5, geo.size.width * progress))
                            .shadow(color: accent.opacity(0.35), radius: 4, x: 0, y: 0)
                    }
                }
                .frame(height: 4)

                HStack(spacing: 4) {
                    Text(statusText)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer(minLength: 4)
                    Text("范围 \(Int(fan.minRPM.rounded()))–\(Int(fan.maxRPM.rounded()))")
                        .foregroundStyle(Theme.textTertiary)
                }
                .font(.system(size: 9.5, weight: .medium, design: .rounded))
            }
        }
    }
}
