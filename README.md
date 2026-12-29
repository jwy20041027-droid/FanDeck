# FanDeck · 风扇四档调速

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-000000?logo=apple&logoColor=white)
![Swift 6.0](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
![Version 1.1.0](https://img.shields.io/badge/version-1.1.0-10b981)
[![Download 1.1.0](https://img.shields.io/badge/download-1.1.0-2563eb?logo=github)](https://github.com/jwy20041027-droid/FanDeck/releases/latest)
![Signing ad-hoc](https://img.shields.io/badge/signing-ad--hoc-f59e0b)
![Made by DeepSeekV4.1 & Roxyiiii](https://img.shields.io/badge/made%20by-DeepSeekV4.1%20%26%20Roxyiiii-6366f1)

FanDeck 是一个原生 macOS 风扇控制 App：默认不接管风扇，跟随系统；三个手动档的出厂目标约为 **2,500 / 3,500 / 5,500 RPM**，每一档都可以在主界面用滑块或 `±50` 微调，并自动记住，修改后立即生效。首次启用时通过原生管理员授权安装一个系统托管的常驻助手，之后切换档位、使用主窗口、菜单栏、控制中心或快捷指令都不会再弹出脚本或密码窗口。

主界面左侧以**静态数字**显示两个风扇的平均实时转速，同时显示只读的 **CPU / GPU / SSD / 电池温度与本机功率**；不再包含旋转表盘或数字滚动动效。

![FanDeck 主界面：实时转速、传感器与低速自定义 2,800 RPM](docs/screenshots/dashboard-custom-2800.webp)

> 要求：macOS 26 或更新版本；已在 macOS 27.3.1、Apple M2 Pro 双风扇上实测。当前为本机 ad-hoc 签名版本。
>
> **控制中心接入方式**：macOS 只允许 Apple 签名的原生控制中心控件（ControlWidget）出现在「编辑控制」列表里。当前这种本机签名构建会被系统 `chronod` 拒收，因此本版用系统自带的「**快捷指令** → 运行快捷指令」控件把 FanDeck 放进控制中心，全程仍不执行 Shell 脚本、不再弹授权。原生 `.appex` 源码保留在仓库中，但本地签名构建不可用。

## 协作署名

**FanDeck 由 DeepSeekV4.1 与 Roxyiiii 共同协作完成。**

- **DeepSeekV4.1**：架构设计、代码实现、测试验证与文档撰写。
- **Roxyiiii**：产品需求与体验反馈、实机验证与发布支持。

![Made by DeepSeekV4.1 & Roxyiiii](https://img.shields.io/badge/made%20by-DeepSeekV4.1%20%26%20Roxyiiii-6366f1)

## 直接使用

1. 前往 [Releases](https://github.com/jwy20041027-droid/FanDeck/releases/latest) 下载最新 `FanDeck-1.1.0.zip`，解压并把 `FanDeck.app` 拖进「应用程序」文件夹；本机也可以直接打开已安装的 `/Applications/FanDeck.app`。如果系统提示无法验证开发者，请右键 App 选择「打开」，或执行 `xattr -dr com.apple.quarantine /Applications/FanDeck.app`。
2. 首次打开或从旧版升级助手时，按界面提示完成**一次**管理员授权；助手就绪后显示 **「常驻助手在线」**，主界面会显示两个风扇的实时转速、五项传感器读数与四档按钮。
3. 在主窗口或菜单栏选择档位。想从控制中心切换，按下一节做一次性的快捷指令导入与控件添加。
4. 如果同时开着 Leaf 等其它控速工具，建议先退出它们或把它们的风扇控制交还系统；否则对方会把风扇重新写回自己的预设，本机实测中就出现过 FanDeck 处于「跟随系统」但 Leaf 仍把双风扇压在约 5,440 RPM 的情况，FanDeck 会如实把这种状态标成「外部控制」。

### 四个档位与自定义转速

| 档位 | 出厂目标 | 可调范围（本机） | 行为 |
| --- | --- | --- | --- |
| 跟随系统（默认） | 系统自动 | — | 不写入手动转速；切回此档会把两个风扇交还 macOS 自动控制（SMC 模式 0） |
| 低速 | 2,500 RPM | 2,317–6,800 RPM | 两个风扇同步按当前保存值定速 |
| 中速 | 3,500 RPM | 2,317–6,800 RPM | 两个风扇同步按当前保存值定速 |
| 高速 | 5,500 RPM | 2,317–6,800 RPM | 两个风扇同步按当前保存值定速 |

- 选中低速、中速或高速后，档位卡片下方会出现「自定义转速」条：拖动滑块（步进 50 RPM）、用 `−` / `+` 微调，再点 **「应用」**。只修改当前选中的档位；想恢复出厂值点 **「恢复默认」**。
- 范围由常驻助手根据本机风扇的 `minRPM…maxRPM` 自动算出（当前为 2,317–6,800 RPM）；超出范围的数值会被夹取到有效范围。
- 自定义值由常驻助手写入 `/Library/Application Support/FanDeck/state.json`，重新打开 App、切换档位或重启后都会保留；菜单栏面板、右键菜单、控制中心快捷指令都会读取并使用当前保存值。
- 实际转速受风扇惯性、负载和散热策略影响，会在目标附近小幅波动，通常几秒内稳定。

### 菜单栏

- 启动后屏幕右上角菜单栏会出现风扇图标，图标会随档位变化。
- **左键**点按：展开 FanDeck 控制面板，显示四档按钮（手动档显示当前自定义 RPM）、平均实时转速，可直接切档或打开主窗口。
- **右键**点按：快捷菜单，直接选择四档或退出；手动档标题同样显示当前 RPM。
- 关闭主窗口不会退出 App；点击 Dock 图标或右键菜单里的“打开 FanDeck 主窗口”可以重新打开。
- 如果图标被刘海/菜单栏空间隐藏，可在“系统设置 → 控制中心”的菜单栏项目里调整。

### 控制中心

FanDeck 附带四个已本地签名的快捷指令：**FanDeck 跟随系统 / FanDeck 低速 / FanDeck 中速 / FanDeck 高速**。每个快捷指令只做一件事：打开 `fandeck://<档位>`；FanDeck 收到链接后通过 XPC 让已授权的常驻助手切换到该档，并使用该档当前保存的自定义转速（不是写死的 2,500 / 3,500 / 5,500）。日常切换不执行 Shell 脚本、不打开终端、不再请求管理员授权。

1. 在主窗口点右上角 **「加入控制中心」**（或页脚「菜单栏与控制中心指引」）。在引导第 1 步逐个点四个档位按钮（按钮上会显示当前自定义 RPM），系统会打开「快捷指令」的导入预览；每个都点 **「添加快捷指令」**。
2. 点引导里的 **「打开控制中心设置」**（或  →「系统设置」→「控制中心」），进入编辑模式（「编辑控制项目…」/「编辑控制」）。
3. 在可添加的项目里找到「**快捷指令**」→ 添加「**运行快捷指令**」控件，按需添加四个，并分别绑定 **FanDeck 跟随系统 / FanDeck 低速 / FanDeck 中速 / FanDeck 高速**。也可以使用「显示菜单栏集合」把快捷指令放进菜单栏。
4. 回到控制中心点一下对应控件即可切档。若 FanDeck 当时没在运行，系统会先启动它；随后可关闭主窗口，让 App 留在菜单栏，之后的切换不会再弹许可窗口。

![控制中心与快捷指令引导](docs/screenshots/control-center-guide.webp)

说明：

- 快捷指令的「添加」确认和系统控制中心里添加控件的最后步骤必须由用户在系统界面点按，App 不能代点；完成后日常切档没有任何许可弹窗。
- 升级前导入过旧名快捷指令（**FanDeck 2500转 / 3500转 / 5500转**）的，旧快捷指令仍然可用：它打开的是同一个 `fandeck://low|medium|high` 链接，因此会自动使用新的自定义转速。可以继续保留，也可以删除旧版后按新名称重新导入，名称和引导保持一致。
- 当前 macOS 27.3.1 上的实测：本机已导入并运行旧名 **FanDeck 2500转**；把低速自定义为 2,800 RPM 后执行该快捷指令，FanDeck 从跟随系统切到低速，双风扇稳定在约 2,790 / 2,806 RPM，全程无脚本或管理员弹窗。四个新名 `.shortcut` 已重新生成签名并随 App 安装，但新文件的导入确认以及控制中心里手动添加控件的步骤无法由命令行代办，需要用户在系统界面点按。
- 若 macOS 提示快捷指令无法验证签名，请确认是在本机生成的签名；这些文件使用 `people-who-know-me` 本地签名，只适合在这台 Mac 上导入。重新生成命令见「从源码构建」。
- 不想用快捷指令时，菜单栏图标完全独立可用，无需任何导入。

## 为什么只授权一次

```
FanDeck.app（普通权限）
   ├─ 主窗口 / 菜单栏 ──────────────┐
   ├─ fandeck:// 链接处理 ──────────┼─ XPC ─▶ 常驻助手（LaunchDaemon，root）─▶ AppleSMC（控速 + 只读传感器）
   ├─ 控制中心「运行快捷指令」控件 ──┘（快捷指令只负责打开 fandeck:// 链接）
   └─ FanDeckCtl（调试 CLI）
```

- 首次安装或升级助手时，App 调用系统原生授权服务，以 root 身份把 `FanDeckHelper` 安装到 `/Library/PrivilegedHelperTools/`，并注册 LaunchDaemon `com.fandeck.FanDeck.helper`（`RunAtLoad` + `KeepAlive`）。**只有安装/升级助手或卸载助手时才需要管理员授权**；日常切档、自定义 RPM、看传感器都不需要。
- 此后所有请求都走 XPC，助手以 root 读写 AppleSMC；App、菜单栏和控制中心不再执行任何 Shell 脚本，也不调用 `osascript` 或再次请求管理员密码。快捷指令里只有「打开 URL」一个系统动作。
- 助手每秒检查一次手动档位并保持当前自定义目标；重新登录/重启后自动启动并恢复上次档位与自定义值。切回「跟随系统」后才交还自动控制。
- 安全回退：手动档运行时若任一风扇实际转速异常高于 `max(当前目标转速, 硬件上限) + 200 RPM`（本机上限 6,800，即高于 7,000 RPM），助手会停止手动写入、恢复系统自动控制、记录原因并把档位退回「跟随系统」，主界面显示提示。
- 升级助手二进制时系统会再要求一次管理员授权，这是替换 root 常驻服务的必要步骤；本次交付已将本机助手从 1.0.0 升级至 1.1.0。
- 卸载：在主窗口底部点击“卸载助手”（会要求管理员授权一次），卸载前会尽力把两个风扇切回系统自动。

## 实测记录

测试环境：Apple M2 Pro，双风扇，SMC 范围 2,317–6,800 RPM，macOS 27.3.1；安装后的常驻助手版本 **1.1.0**。通过已安装 App 的 XPC 接口（`FanDeckCtl`）和真实界面截图验证，正常切换全程未再弹授权窗口。

### 档位与自定义

| 测试项 | 目标 | 实测结果（F0 / F1） |
| --- | --- | --- |
| 低速（出厂值，1.0 阶段） | 2,500 | 约 2,490–2,530 RPM |
| 中速（出厂值，1.0 阶段） | 3,500 | 约 3,480–3,510 RPM |
| 高速（出厂值，1.0 阶段） | 5,500 | 约 5,430–5,570 RPM |
| 低速自定义（1.1） | 2,800 | 约 2,787–2,827 RPM；从跟随系统切入后约 7 秒收敛 |
| 高速越界输入（1.1） | 输入 9,000 | 助手夹取并保存为 6,800 RPM；当时低速生效，转速未被写入 6,800 |
| 低速恢复默认（1.1） | 2,500 | 生效后约 5 秒实测 2,500 / 2,502 RPM，界面不再显示“已自定义” |
| 跟随系统（1.1） | 系统自动 | 两风扇模式回到 0，CPU 降温后空闲可降至 0 RPM |

- 自定义持久化：`state.json` 中保存 `customRPMs`；把低速设为 2,800 后切到中速再切回低速，目标仍为 2,800，实测 2,789 / 2,795 RPM，界面显示「已自定义 RPM」。
- 恢复默认：验证结束后低速、高速已恢复为出厂值 2,500 / 5,500；档位已还原为「跟随系统」，两风扇模式均为 0。

### 传感器与界面

- 1.1.0 助手通过 AppleSMC 只读采样并随状态返回：某次低速自定义 2,800 RPM 截图读数 **CPU 75.9°C / GPU 46.8°C / SSD 31.7°C / 电池 28.8°C / 本机功率 31.0 W**；另一时刻命令行 `FanDeckCtl sensors` 读数为 CPU 75.0°C / GPU 43.7°C / SSD 31.8°C / 电池 29.2°C / 本机功率 27.6 W。界面每秒刷新一次，不参与任何控速。
- 主界面已移除原表盘动效，左侧静态显示平均实时转速 + 温度/功率卡片；下方档位卡片、菜单栏、引导预览的 RPM 文案均读取当前保存值。已截取并目视检查跟随系统、低速自定义 2,800 RPM 两种状态及新版控制中心引导。
- 验证边界：本机自动化测试宿主缺少辅助功能权限，无法自动点按 SwiftUI 滑块、按钮和菜单栏弹层；这些控件的实际逻辑通过同一 XPC 接口的 `FanDeckCtl set-rpm / set` 完整覆盖，界面布局与状态回显通过真实运行截图确认。

### 快捷指令与链接

- `fandeck://follow|low|medium|high` 在 App 已运行与冷启动两种情况下都能正确切档并通过 XPC 生效；冷启动 `fandeck://low` 实测约 2,315 / 2,328 RPM。
- 快捷指令端到端：本机已导入的旧名「FanDeck 2500转」在低速自定义为 2,800 RPM 时执行，FanDeck 由跟随系统切到低速，双风扇稳定在约 2,790 / 2,806 RPM，全程无弹窗；它使用的是**当前自定义转速**，不再固定为 2,500 RPM。
- 窗口唯一性：`Window` 场景保证重复打开链接只复用同一个主窗口；`fandeck://guide` 打开控制中心引导。
- 其它控速工具（Leaf）的冲突：测试时本机 Leaf 仍在运行并一度把双风扇设为 5,440 RPM；本版不尝试修改 Leaf，只保证自己的助手写入生效，并把被外部接管的状态显示为「外部控制」。请先退出 Leaf 的控速再使用 FanDeck。

## 从源码构建

```bash
cd FanDeck
zsh Packaging/build_app.sh
```

脚本用 SwiftPM 构建 release 版本，组装 `dist/FanDeck.app`（主程序、内嵌 root 助手、快捷指令、控制中心 `.appex`），并做 ad-hoc 签名与校验。源文件：

- `Sources/FanDeck/`：主界面（静态转速与传感器、档位卡片、自定义转速条）、菜单栏、授权和引导视图
- `Sources/FanDeckHelper/`：常驻助手、SMC 控速与传感器读取、状态持久化、安装/卸载/升级
- `Sources/FanDeckShared/`：XPC 协议、状态与遥测模型、SMC 接口、遥测读取器
- `Sources/FanDeckControl/`：控制中心四个原生控件（源码保留；本机 ad-hoc 签名下被系统拒收）
- `Sources/FanDeckAuth/`：一次性系统管理员授权桥接
- `Sources/FanDeckCtl/`：命令行调试/测试工具（不入包），支持 `status`、`set`、`set-rpm`、`sensors`、`probe`
- `Resources/Shortcuts/`：四个已本地签名的快捷指令（由 `scripts/make_shortcuts.py` 生成）

调试 CLI 示例：

```bash
.build/release/FanDeckCtl status
.build/release/FanDeckCtl sensors
.build/release/FanDeckCtl set-rpm low 2800     # 保存低速自定义值；若低速生效则立即应用
.build/release/FanDeckCtl set low --wait 6     # 切到低速并观察 6 秒
.build/release/FanDeckCtl set follow           # 交还 macOS 自动控制
```

初次运行会请求一次管理员密码，这是安装常驻助手所必需的唯一一次授权；助手二进制有变化需要升级时，重新安装也会再次要求一次授权。若同时运行其他控速工具（如 Leaf），建议先退出它们，以免互相覆盖手动转速。

重新生成快捷指令（`shortcuts sign` 需要访问用户级 Shortcuts 支持目录；在受限沙箱里会失败）：

```bash
cd FanDeck
python3 scripts/make_shortcuts.py
zsh Packaging/build_app.sh
```

如果希望原生 FanDeck 控件直接出现在控制中心，需要 Apple 签发的签名身份（例如 Developer ID Application，并按系统要求完成相应签名配置）重新签名主 App、`.appex` 和常驻助手，再更新安装；本机没有可用证书，因此这条路径未包含在本次交付中。
