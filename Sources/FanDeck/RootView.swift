import SwiftUI
import FanDeckShared

struct RootView: View {
    @EnvironmentObject private var model: FanDeckModel

    var body: some View {
        ZStack(alignment: .top) {
            AppBackground()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 16) {
                    HeaderView()

                    if let error = model.actionError {
                        ActionErrorBanner(message: error) { model.dismissActionError() }
                    }
                    if model.safetyOverride {
                        SafetyBanner(reason: model.state?.safetyReason) { model.select(.follow) }
                    }

                    HeroSection()
                    ControlSection()
                    PermissionStrip()
                    FooterView()
                }
                .padding(.horizontal, 28)
                .padding(.top, 28)
                .padding(.bottom, 16)
                .frame(maxWidth: 1120)
                .frame(maxWidth: .infinity)
            }

            if let notice = model.notice {
                NoticeToast(text: notice, tint: Theme.accent(model.displayedPreset))
                    .padding(.top, 16)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(5)
            }
        }
        .frame(minWidth: 960, idealWidth: 1000, minHeight: 790, idealHeight: 820)
        .background(AppBackground())
        .preferredColorScheme(.dark)
        .task { model.start() }
        .sheet(isPresented: $model.showControlGuide) {
            ControlGuideView()
                .environmentObject(model)
        }
        .sheet(isPresented: $model.showUninstallConfirm) {
            UninstallConfirmView()
                .environmentObject(model)
        }
        .animation(.easeInOut(duration: 0.24), value: model.notice)
        .animation(.easeInOut(duration: 0.24), value: model.helperOnline)
        .animation(.easeInOut(duration: 0.24), value: model.installing)
        .animation(.easeInOut(duration: 0.24), value: model.installError)
        .animation(.easeInOut(duration: 0.24), value: model.actionError)
        .animation(.easeInOut(duration: 0.24), value: model.safetyOverride)
    }
}

// MARK: - Header

struct HeaderView: View {
    @EnvironmentObject private var model: FanDeckModel

    var body: some View {
        HStack(spacing: 11) {
            LogoMark(size: 34)

            VStack(alignment: .leading, spacing: 1) {
                Text("FANDECK")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(2.4)
                    .foregroundStyle(Theme.mint.opacity(0.88))
                Text("风扇控制台")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
            }

            Spacer(minLength: 12)

            StatusPill(
                text: model.statusPillText,
                tint: model.statusPillTint,
                icon: model.helperOnline ? "checkmark.circle.fill" : "lock.fill",
                pulsing: model.helperOnline && !model.safetyOverride
            )

            Button {
                model.showControlGuide = true
            } label: {
                Label("加入控制中心", systemImage: "switch.2")
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))
            .help("查看把 FanDeck 按钮加入控制中心的方法")

            Button {
                Task { await model.manualRefresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 14, height: 14)
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))
            .help("立即刷新实时转速")
        }
    }
}

struct ActionErrorBanner: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.coral)
            Text(message)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.white.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .help("关闭提示")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.coral.opacity(0.11)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.coral.opacity(0.28), lineWidth: 1))
    }
}

struct SafetyBanner: View {
    let reason: String?
    let onReset: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.amber)
            Text(reason ?? "检测到风扇转速异常，已自动恢复跟随系统")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button("恢复自动控制", action: onReset)
                .buttonStyle(SecondaryButtonStyle(tint: Theme.amber, compact: true))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.amber.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.amber.opacity(0.28), lineWidth: 1))
    }
}

struct NoticeToast: View {
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            Capsule(style: .continuous)
                .fill(Color(red: 0.075, green: 0.10, blue: 0.14).opacity(0.97))
        )
        .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.15), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 16, x: 0, y: 8)
    }
}

// MARK: - Hero

struct HeroSection: View {
    var body: some View {
        HStack(spacing: 18) {
            TelemetryCard()
                .frame(width: 404)
            VStack(spacing: 14) {
                CurrentModeCard()
                    .frame(height: 168)
                FansCard()
                    .frame(maxHeight: .infinity)
            }
        }
        .frame(height: 338)
    }
}

/// Left hero card: a static RPM readout plus live CPU/GPU/SSD/battery
/// temperatures and whole-machine power. Deliberately no spinning fan or
/// ticking gauge — just readable numbers that refresh once per second.
struct TelemetryCard: View {
    @EnvironmentObject private var model: FanDeckModel

    private var accent: Color { Theme.accent(model.displayedPreset) }

    private var rpmText: String {
        (model.helperOnline && model.averageRPM > 0)
            ? model.averageRPM.formatted(.number.grouping(.automatic))
            : "—"
    }

    private var targetText: String {
        guard model.helperOnline else { return "目标 · 未启用" }
        if model.safetyOverride { return "目标 · 自动保护" }
        if model.displayedPreset == .follow { return "目标 · 跟随系统" }
        return "目标 · \(model.speedText(for: model.displayedPreset)) RPM"
    }

    private var footerText: String {
        if !model.helperOnline { return "完成一次授权后显示实时转速" }
        if model.safetyOverride { return "系统保护中，未强制写入风扇" }
        if model.displayedPreset == .follow { return "由 macOS 自动调节 · 不写入 SMC" }
        return "两风扇平均 · 定速约 \(model.speedText(for: model.displayedPreset)) RPM"
    }

    private var sensorNote: String {
        if !model.helperOnline { return "启用常驻助手后显示传感器读数" }
        if model.helperNeedsUpdate { return "更新常驻助手后显示传感器读数" }
        return "本机传感器 · 每秒刷新"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(accent)
                        .frame(width: 5, height: 5)
                    Text("实时转速")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Text(targetText)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Capsule(style: .continuous).fill(accent.opacity(0.11)))
                    .overlay(Capsule(style: .continuous).strokeBorder(accent.opacity(0.24), lineWidth: 1))
            }

            Spacer(minLength: 4)

            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(rpmText)
                    .font(.system(size: 58, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(model.helperOnline ? Theme.textPrimary : Theme.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("RPM")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .tracking(1.0)
                    .foregroundStyle(accent.opacity(0.92))
            }

            Text("两风扇平均实时转速")
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textSecondary)

            HStack(spacing: 6) {
                Image(systemName: model.isTargeted ? "scope" : "waveform.path.ecg")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(accent.opacity(0.9))
                Text(footerText)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.top, 4)

            Spacer(minLength: 8)

            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 1)

            VStack(spacing: 7) {
                HStack(spacing: 7) {
                    TelemetryTile(icon: "cpu", label: "CPU 温度", value: model.cpuTempText, tint: Theme.mint)
                    TelemetryTile(icon: "display", label: "GPU 温度", value: model.gpuTempText, tint: Theme.sky)
                    TelemetryTile(icon: "internaldrive", label: "SSD 温度", value: model.ssdTempText, tint: Theme.violet)
                }
                HStack(spacing: 7) {
                    TelemetryTile(icon: "battery.75percent", label: "电池温度", value: model.batteryTempText, tint: Theme.success)
                    TelemetryTile(icon: "bolt.fill", label: "本机功率", value: model.systemPowerText, tint: Theme.amber)
                }
            }
            .padding(.top, 9)

            HStack(spacing: 4) {
                Image(systemName: "thermometer.medium")
                    .font(.system(size: 8.5, weight: .semibold))
                Text(sensorNote)
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.textTertiary)
            .padding(.top, 6)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassPanel(radius: 28, tint: accent)
    }
}

struct TelemetryTile: View {
    let icon: String
    let label: String
    let value: String
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(0.14))
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 27, height: 27)

            VStack(alignment: .leading, spacing: 0) {
                Text(label)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
                Text(value)
                    .font(.system(size: 15.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 47, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.white.opacity(0.042)))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.white.opacity(0.075), lineWidth: 1))
    }
}

struct CurrentModeCard: View {
    @EnvironmentObject private var model: FanDeckModel

    private var accent: Color { model.helperOnline ? Theme.accent(model.displayedPreset) : Theme.amber }
    private var iconName: String { model.helperOnline ? model.displayedPreset.symbolName : "lock.fill" }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Theme.accentWash(model.displayedPreset))
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(accent.opacity(0.28), lineWidth: 1)
                    Image(systemName: iconName)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(accent)
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 1) {
                    Text(model.helperOnline ? "当前模式" : "开始使用")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(Theme.textTertiary)
                    Text(model.modeTitle)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 6)

                if model.isSwitching {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(accent)
                        Text("切换中")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(accent)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule(style: .continuous).fill(accent.opacity(0.10)))
                } else {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(model.helperOnline ? "平均转速" : "等待连接")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(model.helperOnline && model.averageRPM > 0 ? model.averageRPM.formatted() : "—")
                                .font(.system(size: 27, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(model.helperOnline ? Theme.textPrimary : Theme.textTertiary)
                            Text("RPM")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .tracking(0.8)
                                .foregroundStyle(accent.opacity(0.9))
                        }
                    }
                }
            }

            Text(model.modeSubtitle)
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 1)

            HStack(spacing: 10) {
                MetricCell(icon: "scope", label: "目标转速", value: model.targetSummary, tint: accent)
                Rectangle()
                    .fill(Theme.hairline)
                    .frame(width: 1, height: 26)
                MetricCell(
                    icon: model.helperOnline ? "lock.open.fill" : "lock.fill",
                    label: "授权状态",
                    value: model.helperDescription,
                    tint: model.helperOnline ? Theme.success : Theme.amber
                )
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassPanel(radius: 24, tint: accent)
    }
}

struct MetricCell: View {
    let icon: String
    let label: String
    let value: String
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 23, height: 23)
                .background(Circle().fill(tint.opacity(0.12)))
                .overlay(Circle().strokeBorder(tint.opacity(0.18), lineWidth: 1))

            VStack(alignment: .leading, spacing: 0) {
                Text(label)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(0.5)
                    .foregroundStyle(Theme.textTertiary)
                Text(value)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FansCard: View {
    @EnvironmentObject private var model: FanDeckModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("双风扇遥测")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                HStack(spacing: 5) {
                    Circle()
                        .fill(model.helperOnline ? Theme.success : Theme.textTertiary)
                        .frame(width: 5, height: 5)
                    Text(model.helperOnline ? "LIVE · 0.8s 刷新" : "等待常驻助手")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .tracking(0.6)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .padding(.bottom, 9)

            if model.fans.isEmpty {
                VStack(spacing: 7) {
                    Image(systemName: "fanblades")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(Theme.textTertiary)
                    Text(model.helperOnline ? "正在读取风扇传感器…" : "启用常驻助手后，这里会显示每个风扇的实时转速")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 11) {
                    ForEach(Array(model.fans.enumerated()), id: \.element.id) { index, fan in
                        FanRowView(
                            fan: fan,
                            accent: index % 2 == 0 ? Theme.mint : Theme.sky,
                            statusText: model.fanStatusText(for: fan)
                        )
                        if index < model.fans.count - 1 {
                            Rectangle().fill(Theme.hairline).frame(height: 1)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassPanel(radius: 24, tint: Theme.sky)
    }
}

// MARK: - Presets

struct ControlSection: View {
    @EnvironmentObject private var model: FanDeckModel

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text("选择转速档位")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text("四档可调 · 三档手动均可自定义 RPM")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: model.helperOnline ? "lock.open.fill" : "lock.fill")
                        .font(.system(size: 9, weight: .semibold))
                    Text(model.helperOnline ? "已授权 · 切换档位不会弹窗" : "仅首次启用需要管理员授权")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(model.helperOnline ? Theme.mint.opacity(0.86) : Theme.amber.opacity(0.92))
            }

            HStack(spacing: 12) {
                ForEach(FanPreset.allCases) { preset in
                    PresetCard(preset: preset)
                }
            }

            if model.helperOnline, model.displayedPreset.isAdjustable {
                let preset = model.displayedPreset
                CustomRPMBar(
                    preset: preset,
                    currentRPM: model.rpm(for: preset) ?? preset.defaultRPM ?? 2500,
                    range: model.rpmRange,
                    helperNeedsUpdate: model.helperNeedsUpdate,
                    isBusy: model.isSwitching || model.installing,
                    onApply: { rpm in model.updateRPM(for: preset, rpm: rpm) },
                    onResetDefault: {
                        if let fallback = preset.defaultRPM {
                            model.updateRPM(for: preset, rpm: fallback)
                        }
                    }
                )
                .id(preset)
                .transition(.opacity)
            }
        }
    }
}

struct PresetCard: View {
    let preset: FanPreset
    @EnvironmentObject private var model: FanDeckModel
    @State private var hovering = false

    private var accent: Color { Theme.accent(preset) }
    private var isSelected: Bool { model.helperOnline && model.displayedPreset == preset }
    private var isPending: Bool { model.busyPreset == preset || model.pendingPreset == preset }
    private var canHover: Bool { model.helperOnline && !model.isSwitching && !model.installing }

    private var subtitle: String {
        let qualifier = isCustomized ? "已自定义 RPM" : "支持自定义 RPM"
        switch preset {
        case .follow: return "默认档 · 不修改系统风扇控制"
        case .low: return "安静散热 · \(qualifier)"
        case .medium: return "均衡散热 · \(qualifier)"
        case .high: return "强劲散热 · \(qualifier)"
        }
    }

    private var isCustomized: Bool { model.isCustomized(preset) }

    var body: some View {
        Button {
            model.select(preset)
        } label: {
            cardContent
        }
        .buttonStyle(.plain)
        .disabled(model.installing)
        .onHover { hovering = $0 }
        .help(preset == .follow ? "停止手动定速，恢复 macOS 自动风扇控制" : "将两个风扇的目标转速设为约 \(model.speedText(for: preset)) RPM · 选中后可在下方自定义")
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: isSelected
                                    ? [accent, Theme.accentSoft(preset)]
                                    : [accent.opacity(0.20), Theme.accentSoft(preset).opacity(0.10)],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            )
                        )
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(accent.opacity(isSelected ? 0.16 : 0.26), lineWidth: 1)
                    Image(systemName: preset.symbolName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isSelected ? Theme.canvas : accent)
                }
                .frame(width: 38, height: 38)

                Spacer()

                Text(String(format: "%02d", preset.number))
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(isSelected ? accent.opacity(0.92) : Theme.textTertiary)
            }

            Spacer(minLength: 8)

            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if preset == .follow {
                    Text("跟随系统")
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text("AUTO")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .tracking(1.0)
                        .foregroundStyle(accent.opacity(0.92))
                } else {
                    Text(model.speedText(for: preset))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                    Text("RPM")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .tracking(1.0)
                        .foregroundStyle(accent.opacity(0.92))
                }

                Spacer(minLength: 2)

                if isPending {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(accent)
                        .scaleEffect(0.8)
                        .frame(width: 22, height: 22)
                } else if isSelected {
                    ZStack {
                        Circle().fill(accent)
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(Color(red: 0.03, green: 0.07, blue: 0.09))
                    }
                    .frame(width: 20, height: 20)
                    .shadow(color: accent.opacity(0.40), radius: 6)
                } else {
                    Circle()
                        .strokeBorder(Color.white.opacity(0.17), lineWidth: 1.3)
                        .frame(width: 17, height: 17)
                }
            }

            Text(subtitle)
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.top, 5)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 142)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isSelected
                                ? [accent.opacity(0.22), Color.white.opacity(0.055)]
                                : [Color.white.opacity(hovering && canHover ? 0.10 : 0.060), Color.white.opacity(0.025)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
                if isSelected {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(RadialGradient(colors: [accent.opacity(0.20), .clear],
                                             center: .topLeading, startRadius: 4, endRadius: 220))
                }
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(
                    isSelected ? accent.opacity(0.78) : Color.white.opacity(hovering && canHover ? 0.24 : 0.085),
                    lineWidth: isSelected ? 1.5 : 1
                )
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: isSelected ? accent.opacity(0.24) : .black.opacity(0.20),
                radius: isSelected ? 18 : 12, x: 0, y: 8)
        .opacity(cardOpacity)
        .scaleEffect(hovering && canHover && !isSelected ? 1.012 : 1)
        .animation(.easeOut(duration: 0.18), value: hovering)
        .animation(.easeInOut(duration: 0.22), value: isSelected)
        .animation(.easeInOut(duration: 0.22), value: isPending)
    }

    private var cardOpacity: Double {
        if model.installing { return 0.55 }
        if !model.helperOnline { return 0.56 }
        if model.isSwitching && !isSelected { return 0.62 }
        return 1
    }
}

// MARK: - Custom RPM editor

struct CustomRPMBar: View {
    let preset: FanPreset
    let currentRPM: Int
    let range: ClosedRange<Int>
    let helperNeedsUpdate: Bool
    let isBusy: Bool
    let onApply: (Int) -> Void
    let onResetDefault: () -> Void

    @EnvironmentObject private var model: FanDeckModel
    @State private var draftRPM: Double

    init(preset: FanPreset, currentRPM: Int, range: ClosedRange<Int>, helperNeedsUpdate: Bool, isBusy: Bool,
         onApply: @escaping (Int) -> Void, onResetDefault: @escaping () -> Void) {
        self.preset = preset
        self.currentRPM = currentRPM
        self.range = range
        self.helperNeedsUpdate = helperNeedsUpdate
        self.isBusy = isBusy
        self.onApply = onApply
        self.onResetDefault = onResetDefault
        _draftRPM = State(initialValue: Double(min(max(currentRPM, range.lowerBound), range.upperBound)))
    }

    private var accent: Color { Theme.accent(preset) }
    private var draftInt: Int { Int(draftRPM.rounded()) }
    private var defaultRPM: Int { preset.defaultRPM ?? currentRPM }
    private var locked: Bool { helperNeedsUpdate || isBusy }
    private var canApply: Bool { !locked && draftInt != currentRPM }
    private var canReset: Bool { !locked && (currentRPM != defaultRPM || draftInt != defaultRPM) }

    private func step(_ delta: Int) {
        let next = draftInt + delta
        draftRPM = Double(min(max(next, range.lowerBound), range.upperBound))
    }

    private func resetDefault() {
        draftRPM = Double(min(max(defaultRPM, range.lowerBound), range.upperBound))
        if currentRPM != defaultRPM { onResetDefault() }
    }

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(accent.opacity(0.14))
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accent)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text("自定义「\(preset.title)」转速")
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    if model.isCustomized(preset) {
                        Text("已自定义")
                            .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule(style: .continuous).fill(accent.opacity(0.14)))
                    }
                }
                Text(helperNeedsUpdate
                     ? "请先点击上方「更新助手」以启用自定义转速"
                     : "范围 \(FanPreset.formatRPM(range.lowerBound))–\(FanPreset.formatRPM(range.upperBound)) RPM · 每步 50 · 仅对当前档位生效")
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            rpmStepButton("minus", delta: -50, disabled: locked || draftInt <= range.lowerBound)
            Slider(value: $draftRPM, in: Double(range.lowerBound)...Double(range.upperBound), step: 50)
                .tint(accent)
                .frame(width: 156)
                .disabled(locked)
            rpmStepButton("plus", delta: 50, disabled: locked || draftInt >= range.upperBound)

            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(FanPreset.formatRPM(draftInt))
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Text("RPM")
                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .foregroundStyle(accent.opacity(0.9))
            }
            .frame(width: 98, alignment: .trailing)

            Button("恢复默认") { resetDefault() }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .disabled(!canReset)
                .fixedSize()

            Button("应用") { onApply(draftInt) }
                .buttonStyle(PrimaryButtonStyle(tint: accent, compact: true))
                .disabled(!canApply)
                .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glassPanel(radius: 18, tint: accent, shadowed: false)
        .onChange(of: currentRPM) { _, newValue in
            draftRPM = Double(min(max(newValue, range.lowerBound), range.upperBound))
        }
    }

    private func rpmStepButton(_ symbol: String, delta: Int, disabled: Bool) -> some View {
        Button { step(delta) } label: {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .heavy))
                .foregroundStyle(disabled ? Theme.textTertiary.opacity(0.5) : Theme.textPrimary)
                .frame(width: 25, height: 25)
                .background(Circle().fill(Color.white.opacity(0.065)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(delta < 0 ? "降低 50 RPM" : "提高 50 RPM")
    }
}

// MARK: - Permission strip

struct PermissionStrip: View {
    @EnvironmentObject private var model: FanDeckModel

    var body: some View {
        if model.helperOnline {
            onlineStrip
        } else {
            offlineCard
        }
    }

    private var onlineStrip: some View {
        HStack(spacing: 11) {
            ZStack {
                Circle().fill(Theme.success.opacity(0.13))
                Image(systemName: "lock.open.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.success)
            }
            .frame(width: 34, height: 34)
            .overlay(Circle().strokeBorder(Theme.success.opacity(0.22), lineWidth: 1))

            VStack(alignment: .leading, spacing: 1) {
                Text("一次授权，长期有效")
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text("常驻助手已由系统托管 · 切换档位、菜单栏和控制中心都不会再弹出脚本许可")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }

            Spacer(minLength: 8)

            if model.installing {
                HStack(spacing: 7) {
                    ProgressView().controlSize(.mini).tint(Theme.mint)
                    Text(model.installStatus ?? "正在处理…")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
            } else {
                if model.helperNeedsUpdate {
                    Button {
                        model.installHelper()
                    } label: {
                        Label("更新助手", systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(PrimaryButtonStyle(tint: Theme.mint, compact: true))
                }
                Button {
                    model.showUninstallConfirm = true
                } label: {
                    Label("卸载助手", systemImage: "trash")
                }
                .buttonStyle(SecondaryButtonStyle(tint: Theme.textSecondary, compact: true))
                .help("卸载常驻助手，并立即恢复系统自动风扇控制")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassPanel(radius: 20, tint: Theme.success, shadowed: false)
    }

    private var offlineCard: some View {
        HStack(alignment: .center, spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.amber.opacity(0.22), Theme.coral.opacity(0.10)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Theme.amber.opacity(0.30), lineWidth: 1)
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Theme.amber)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text("只需授权一次，之后一直可用")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text("推荐")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(red: 0.05, green: 0.10, blue: 0.09))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule(style: .continuous).fill(Theme.mint))
                }
                Text(model.installStatus ?? "安装由系统托管的常驻助手（LaunchDaemon）。安装完成后，四档调速、菜单栏和控制中心都不再弹出脚本许可。")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let error = model.installError {
                    HStack(alignment: .top, spacing: 5) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.top, 1)
                        Text(error)
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(Theme.amber)
                    .padding(.top, 2)
                }
            }

            Spacer(minLength: 8)

            Button {
                model.installHelper()
            } label: {
                HStack(spacing: 7) {
                    if model.installing {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(Color(red: 0.03, green: 0.08, blue: 0.09))
                    } else {
                        Image(systemName: "key.fill")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    Text(model.installing ? "正在授权…" : (model.installError == nil ? "授权并启用" : "重新授权"))
                }
            }
            .buttonStyle(PrimaryButtonStyle(tint: Theme.mint))
            .disabled(model.installing)
            .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .glassPanel(radius: 22, tint: Theme.amber)
    }
}

struct FooterView: View {
    @EnvironmentObject private var model: FanDeckModel

    var body: some View {
        HStack(spacing: 8) {
            Text("FANDECK \(FanDeckConstants.version)")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(Theme.textTertiary)
            Circle().fill(Theme.textTertiary).frame(width: 2.5, height: 2.5)
            Text("退出应用后定速档位仍会保持 · 选择「跟随系统」即恢复自动")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
            Spacer()
            Button {
                model.showControlGuide = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "menubar.rectangle")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text("菜单栏与控制中心指引")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                }
            }
            .buttonStyle(BareButtonStyle(tint: Theme.textSecondary))
        }
        .padding(.horizontal, 4)
        .padding(.top, 2)
    }
}

struct UninstallConfirmView: View {
    @EnvironmentObject private var model: FanDeckModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "trash.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Theme.coral)
                VStack(alignment: .leading, spacing: 2) {
                    Text("卸载常驻助手？")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text("风扇会立即恢复由 macOS 自动控制，菜单栏和控制中心按钮将暂停工作。")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 8) {
                Spacer()
                Button("取消") { model.showUninstallConfirm = false }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(model.installing)
                Button("卸载并恢复自动") { model.uninstallHelper() }
                    .buttonStyle(PrimaryButtonStyle(tint: Theme.coral))
                    .disabled(model.installing)
            }
        }
        .padding(20)
        .frame(width: 420)
        .background(Theme.surface)
        .preferredColorScheme(.dark)
    }
}
