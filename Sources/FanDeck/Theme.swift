import SwiftUI
import FanDeckShared

enum Theme {
    static let canvas = Color(red: 0.028, green: 0.040, blue: 0.062)
    static let canvasLift = Color(red: 0.050, green: 0.070, blue: 0.102)
    static let surface = Color(red: 0.078, green: 0.102, blue: 0.140)
    static let mint = Color(red: 0.36, green: 0.94, blue: 0.80)
    static let sky = Color(red: 0.38, green: 0.73, blue: 1.00)
    static let amber = Color(red: 1.00, green: 0.68, blue: 0.40)
    static let coral = Color(red: 1.00, green: 0.45, blue: 0.38)
    static let violet = Color(red: 0.68, green: 0.60, blue: 1.00)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.66)
    static let textTertiary = Color.white.opacity(0.42)
    static let hairline = Color.white.opacity(0.09)
    static let success = Color(red: 0.40, green: 0.93, blue: 0.68)

    static func accent(_ preset: FanPreset) -> Color {
        switch preset {
        case .follow: return Color(red: 0.66, green: 0.75, blue: 0.88)
        case .low: return mint
        case .medium: return sky
        case .high: return coral
        }
    }

    static func accentSoft(_ preset: FanPreset) -> Color {
        switch preset {
        case .follow: return violet
        case .low: return Color(red: 0.30, green: 0.70, blue: 0.95)
        case .medium: return Color(red: 0.55, green: 0.58, blue: 1.00)
        case .high: return amber
        }
    }

    static func accentGradient(_ preset: FanPreset) -> LinearGradient {
        LinearGradient(colors: [accent(preset), accentSoft(preset)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func accentWash(_ preset: FanPreset) -> LinearGradient {
        LinearGradient(colors: [accent(preset).opacity(0.20), accentSoft(preset).opacity(0.06), .clear],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.canvasLift, Theme.canvas, Color(red: 0.023, green: 0.032, blue: 0.052)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle()
                .fill(RadialGradient(colors: [Theme.mint.opacity(0.15), .clear], center: .center, startRadius: 0, endRadius: 360))
                .frame(width: 720, height: 720)
                .offset(x: -390, y: -280)
                .blur(radius: 28)
            Circle()
                .fill(RadialGradient(colors: [Theme.sky.opacity(0.14), .clear], center: .center, startRadius: 0, endRadius: 330))
                .frame(width: 660, height: 660)
                .offset(x: 430, y: 270)
                .blur(radius: 34)
            Circle()
                .fill(RadialGradient(colors: [Theme.coral.opacity(0.08), .clear], center: .center, startRadius: 0, endRadius: 260))
                .frame(width: 520, height: 520)
                .offset(x: 380, y: -300)
                .blur(radius: 44)
            GrainOverlay()
                .opacity(0.035)
        }
        .ignoresSafeArea()
    }
}

struct GrainOverlay: View {
    var body: some View {
        Canvas { context, size in
            var generator = SeededGenerator(seed: 0xFADE)
            for _ in 0..<1500 {
                let x = Double.random(in: 0...max(size.width, 1), using: &generator)
                let y = Double.random(in: 0...max(size.height, 1), using: &generator)
                let radius = Double.random(in: 0.4...1.1, using: &generator)
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: radius, height: radius)),
                             with: .color(.white))
            }
        }
        .allowsHitTesting(false)
    }
}

struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
