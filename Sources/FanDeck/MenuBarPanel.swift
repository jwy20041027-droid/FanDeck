import SwiftUI
import AppKit
import FanDeckShared

struct MenuBarPanel: View {
    @EnvironmentObject private var model: FanDeckModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if !model.helperOnline {
                offlineBanner
            } else if model.safetyOverride {
                safetyNotice
            }

            modeSummary

            VStack(spacing: 9) {
                HStack(spacing: 9) {
                    MenuPresetTile(preset: .follow) { model.select(.follow) }
                    MenuPresetTile(preset: .low) { model.select(.low) }
                }
                HStack(spacing: 9) {
                    MenuPresetTile(preset: .medium) { model.select(.medium) }
                    MenuPresetTile(preset: .high) { model.select(.high) }
                }
            }

            footer
        }
        .padding(16)
        .frame(width: 340, alignment: .top)
        .background(
            ZStack {
                Theme.canvas
                LinearGradient(
                    colors: [Theme.mint.opacity(0.07), Color.clear, Theme.sky.opacity(0.06)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            }
        )
        .preferredColorScheme(.dark)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            LogoMark(size: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text("FanDeck")
                    .font(.system(size: 14.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text("双风扇转速控制")
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
            }
            Spacer(minLength: 6)
            HStack(spacing: 5) {
                Image(systemName: model.helperOnline ? "lock.open.fill" : "lock.fill")
                    .font(.system(size: 8.5, weight: .semibold))
                Text(model.helperOnline ? "已授权 · 常驻" : "未启用")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
            }
            .foregroundStyle(model.helperOnline ? Theme.success : Theme.amber)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule(style: .continuous).fill((model.helperOnline ? Theme.success : Theme.amber).opacity(0.11)))
            .overlay(Capsule(style: .continuous).strokeBorder((model.helperOnline ? Theme.success : Theme.amber).opacity(0.22), lineWidth: 1))
        }
    }

    private var offlineBanner: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "key.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.amber)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text("活跃风扇控制需要先启用常驻助手")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text("打开主窗口完成一次授权，之后从菜单栏或控制中心切换都不会再弹窗。")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Button("去授权") {
                openMainWindow()
                model.installHelper()
            }
            .buttonStyle(PrimaryButtonStyle(tint: Theme.mint, compact: true))
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.amber.opacity(0.09)))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.amber.opacity(0.24), lineWidth: 1))
    }

    private var safetyNotice: some View {
        HStack(spacing: 7) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.amber)
            Text("安全保护中：检测到转速异常，已恢复系统自动控制")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button("恢复") { model.select(.follow) }
                .buttonStyle(BareButtonStyle(tint: Theme.amber))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.amber.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.amber.opacity(0.24), lineWidth: 1))
    }

    // MARK: Current mode

    private var modeSummary: some View {
        let accent = model.helperOnline ? Theme.accent(model.displayedPreset) : Theme.amber
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Theme.accentWash(model.displayedPreset))
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(accent.opacity(0.28), lineWidth: 1)
                    Image(systemName: model.helperOnline ? model.displayedPreset.symbolName : "lock.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(accent)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 0) {
                    Text(model.helperOnline ? "当前模式" : "等待授权")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(1.0)
                        .foregroundStyle(Theme.textTertiary)
                    Text(model.modeTitle)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 6)

                if model.isSwitching {
                    ProgressView()
                        .controlSize(.small)
                        .tint(accent)
                } else {
                    VStack(alignment: .trailing, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(model.helperOnline && model.averageRPM > 0 ? model.averageRPM.formatted() : "—")
                                .font(.system(size: 23, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(model.helperOnline ? Theme.textPrimary : Theme.textTertiary)
                            Text("RPM")
                                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                .tracking(0.7)
                                .foregroundStyle(accent.opacity(0.9))
                        }
                        Text("两风扇平均")
                            .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
            }

            HStack(spacing: 5) {
                Image(systemName: model.isTargeted ? "scope" : "waveform.path.ecg")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(accent.opacity(0.9))
                Text(model.helperOnline ? model.modeSubtitle : "常驻助手尚未启用，档位暂不可写入")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(radius: 18, tint: accent, shadowed: false)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                openMainWindow()
            } label: {
                Label("打开主窗口", systemImage: "macwindow")
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))

            if model.helperOnline && model.helperNeedsUpdate {
                Button {
                    model.installHelper()
                } label: {
                    Label("更新助手", systemImage: "arrow.down.circle")
                }
                .buttonStyle(SecondaryButtonStyle(tint: Theme.mint, compact: true))
            }

            Spacer(minLength: 4)

            Button {
                Task { await model.manualRefresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 14, height: 14)
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))
            .help("刷新实时转速")

            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 14, height: 14)
            }
            .buttonStyle(SecondaryButtonStyle(tint: Theme.textSecondary, compact: true))
            .help("退出 FanDeck（不会改变已设定的风扇档位）")
        }
        .padding(.top, 1)
    }

    private func openMainWindow() {
        openWindow(id: "main")
        NSApp.activate()
    }
}

private struct MenuPresetTile: View {
    let preset: FanPreset
    let action: () -> Void
    @EnvironmentObject private var model: FanDeckModel
    @State private var hovering = false

    private var accent: Color { Theme.accent(preset) }
    private var isSelected: Bool { model.helperOnline && model.displayedPreset == preset }
    private var isPending: Bool { model.busyPreset == preset || model.pendingPreset == preset }
    private var isEnabled: Bool { !model.installing && !model.isSwitching }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(accent.opacity(isSelected ? 0.95 : 0.16))
                        Image(systemName: preset.symbolName)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(isSelected ? Color(red: 0.03, green: 0.07, blue: 0.09) : accent)
                    }
                    .frame(width: 24, height: 24)

                    Spacer()

                    if isPending {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(accent)
                            .scaleEffect(0.8)
                            .frame(width: 16, height: 16)
                    } else if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .heavy))
                            .foregroundStyle(Color(red: 0.03, green: 0.07, blue: 0.09))
                            .frame(width: 16, height: 16)
                            .background(Circle().fill(accent))
                    } else {
                        Circle()
                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 1.2)
                            .frame(width: 14, height: 14)
                    }
                }

                Spacer(minLength: 5)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if preset == .follow {
                        Text("跟随系统")
                            .font(.system(size: 14.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                    } else {
                        Text(model.speedText(for: preset))
                            .font(.system(size: 19, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Theme.textPrimary)
                        Text("RPM")
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .tracking(0.6)
                            .foregroundStyle(accent.opacity(0.9))
                    }
                }

                Text(preset == .follow ? "默认 · 由 macOS 自动调节" : "约 \(model.speedText(for: preset)) 转/分 · 双风扇")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .padding(.top, 2)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 78)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: isSelected
                                    ? [accent.opacity(0.25), Color.white.opacity(0.055)]
                                    : [Color.white.opacity(hovering && isEnabled ? 0.10 : 0.065), Color.white.opacity(0.028)],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            )
                        )
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(
                        isSelected ? accent.opacity(0.75) : Color.white.opacity(hovering && isEnabled ? 0.24 : 0.085),
                        lineWidth: isSelected ? 1.4 : 1
                    )
            }
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .opacity(model.installing ? 0.55 : (model.helperOnline ? 1 : 0.55))
            .animation(.easeOut(duration: 0.15), value: hovering)
            .animation(.easeInOut(duration: 0.2), value: isSelected)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { hovering = $0 }
        .help(preset == .follow ? "停止手动定速，恢复 macOS 自动风扇控制" : "将两个风扇的目标转速设为约 \(model.speedText(for: preset)) RPM")
    }
}
