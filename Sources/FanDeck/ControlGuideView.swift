import SwiftUI
import FanDeckShared

struct ControlGuideView: View {
    @EnvironmentObject private var model: FanDeckModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 11) {
                    LogoMark(size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("把 FanDeck 放进控制中心")
                            .font(.system(size: 19, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        Text("借助系统自带的「快捷指令」控件，一次添加，随时切换四档转速（三档支持自定义 RPM）")
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Color.white.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                    .help("关闭")
                }
                .padding(.horizontal, 24)
                .padding(.top, 22)
                .padding(.bottom, 14)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        ControlPreviewCard()
                        QuickMenuBarHint()
                        GuideStep(
                            number: "1",
                            title: "把 4 个 FanDeck 快捷指令导入「快捷指令」App",
                            detail: "点下面四个按钮，每点一个，系统会打开「快捷指令」的导入预览；请点「添加快捷指令」。每个快捷指令只做一件事：打开 fandeck://… 链接，把档位交给 FanDeck。低速、中速、高速会使用你在主界面保存的自定义转速。之前导入过旧版以数字命名的快捷指令？可以删除后按新名称重新导入。",
                            tint: Theme.sky
                        ) {
                            VStack(alignment: .leading, spacing: 8) {
                                GuideImportRow()
                                Button {
                                    model.openShortcutsApp()
                                } label: {
                                    Label("打开「快捷指令」App", systemImage: "arrow.up.forward.app")
                                }
                                .buttonStyle(SecondaryButtonStyle(compact: true))
                            }
                        }
                        GuideStep(
                            number: "2",
                            title: "打开「控制中心」设置",
                            detail: "点击下方按钮直接前往；也可以从屏幕左上角  →「系统设置」→「控制中心」进入。",
                            tint: Theme.mint
                        ) {
                            Button {
                                model.openControlCenterSettings()
                            } label: {
                                Label("打开控制中心设置", systemImage: "slider.horizontal.3")
                            }
                            .buttonStyle(PrimaryButtonStyle(tint: Theme.mint, compact: true))
                        }
                        GuideStep(
                            number: "3",
                            title: "添加「运行快捷指令」控件",
                            detail: "在「控制中心」设置页进入编辑模式（「编辑控制项目…」或「编辑控制」）。在可添加的项目里找到「快捷指令」，添加「运行快捷指令」控件，并分别选择 FanDeck 跟随系统 / 低速 / 中速 / 高速。也可以把快捷指令放进「菜单栏集合」。",
                            tint: Theme.violet
                        )
                        GuideStep(
                            number: "4",
                            title: "完成，点按即切换",
                            detail: "之后在控制中心或菜单栏点一下对应控件即可切档，三档会使用当前保存的自定义转速，不会再弹出脚本许可，也不会再次请求管理员授权。首次点按时若 FanDeck 尚未运行，系统会自动启动它。",
                            tint: Theme.coral
                        )
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 18)
                }

                HStack(spacing: 10) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textTertiary)
                    Text("当前是本机签名构建，macOS 只允许 Apple 签名的原生控件出现在控制中心，所以这里用系统「快捷指令」控件接入；全程不执行 Shell 脚本。不同系统版本的入口名称可能略有差异。")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("知道了") { dismiss() }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 13)
                .background(Color.black.opacity(0.18))
                .overlay(alignment: .top) {
                    Rectangle().fill(Theme.hairline).frame(height: 1)
                }
            }
        }
        .frame(width: 640, height: 740)
        .preferredColorScheme(.dark)
    }
}

private struct GuideImportRow: View {
    @EnvironmentObject private var model: FanDeckModel

    var body: some View {
        HStack(spacing: 7) {
            ForEach(FanPreset.allCases) { preset in
                Button {
                    model.importShortcut(for: preset)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: preset.symbolName)
                            .font(.system(size: 10.5, weight: .bold))
                        Text(preset == .follow ? "跟随系统" : "\(preset.title) \(model.speedText(for: preset))")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    .foregroundStyle(Theme.accent(preset))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Theme.accent(preset).opacity(0.13))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Theme.accent(preset).opacity(0.32), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .help("导入快捷指令 FanDeck \(preset == .follow ? "跟随系统" : preset.title)")
            }
        }
    }
}

private struct ControlPreviewCard: View {
    @EnvironmentObject private var model: FanDeckModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "switch.2")
                        .font(.system(size: 11, weight: .semibold))
                    Text("控制中心里的效果预览")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                }
                .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("快捷指令控件 · 实时预览")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(0.7)
                    .foregroundStyle(Theme.textTertiary)
            }

            HStack(spacing: 9) {
                ForEach(FanPreset.allCases) { preset in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Image(systemName: preset.symbolName)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.accent(preset))
                            Spacer()
                            if preset == .follow {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 8, weight: .heavy))
                                    .foregroundStyle(Color(red: 0.03, green: 0.07, blue: 0.09))
                                    .frame(width: 15, height: 15)
                                    .background(Circle().fill(Theme.accent(.follow)))
                            }
                        }
                        Spacer(minLength: 6)
                        Text(preset == .follow ? "跟随系统" : model.speedText(for: preset))
                            .font(.system(size: preset == .follow ? 16 : 20, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Theme.textPrimary)
                        Text(preset == .follow ? "AUTO" : "RPM")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                            .tracking(1.0)
                            .foregroundStyle(Theme.accent(preset).opacity(0.9))
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 92)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: preset == .follow
                                        ? [Theme.accent(.follow).opacity(0.20), Color.white.opacity(0.04)]
                                        : [Color.white.opacity(0.075), Color.white.opacity(0.03)],
                                    startPoint: .topLeading, endPoint: .bottomTrailing
                                )
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(
                                preset == .follow ? Theme.accent(.follow).opacity(0.55) : Color.white.opacity(0.09),
                                lineWidth: 1
                            )
                    )
                }
            }

            Text("在控制中心添加四个「运行快捷指令」控件，分别绑定 FanDeck 跟随系统 / 低速 / 中速 / 高速；三档转速会跟随你在主界面保存的自定义值。菜单栏常驻风扇图标，点按即可切换档位。")
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(radius: 22, tint: Theme.sky, shadowed: false)
    }
}

private struct QuickMenuBarHint: View {
    var body: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.mint.opacity(0.14))
                Image(systemName: "menubar.rectangle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.mint)
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text("菜单栏图标已经自动就位")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text("屏幕右上角菜单栏中的风扇图标就是 FanDeck，点按即可展开四档按钮，不需要额外设置。")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(radius: 18, tint: Theme.mint, shadowed: false)
    }
}

private struct GuideStep<Accessory: View>: View {
    let number: String
    let title: String
    let detail: String
    let tint: Color
    @ViewBuilder let accessory: () -> Accessory

    init(number: String, title: String, detail: String, tint: Color,
         @ViewBuilder accessory: @escaping () -> Accessory) {
        self.number = number
        self.title = title
        self.detail = detail
        self.tint = tint
        self.accessory = accessory
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(red: 0.03, green: 0.07, blue: 0.09))
                .frame(width: 24, height: 24)
                .background(Circle().fill(tint))

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text(detail)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)
                accessory()
                    .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(radius: 18, tint: tint, shadowed: false)
    }
}

private extension GuideStep where Accessory == EmptyView {
    init(number: String, title: String, detail: String, tint: Color) {
        self.init(number: number, title: title, detail: detail, tint: tint) { EmptyView() }
    }
}
