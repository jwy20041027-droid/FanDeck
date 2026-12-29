import SwiftUI
import AppKit
import Combine
import FanDeckShared

@main
struct FanDeckApp: App {
    @StateObject private var model = FanDeckModel()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // A single Window scene (not WindowGroup): repeated `open`/URL-scheme
        // requests must reuse the existing window instead of spawning new
        // copies of the main UI.
        Window("FanDeck", id: "main") {
            RootView()
                .environmentObject(model)
                .onAppear {
                    appDelegate.attach(model: model)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 1000, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var model: FanDeckModel?
    private var iconTimer: Timer?
    private var lastMenuBarSymbol: String = ""
    private var pendingURLPreset: FanPreset?
    private var pendingShowGuide = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        setupStatusItem()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            showMainWindow()
        }
        return true
    }

    // MARK: URL scheme (Shortcuts controls)

    /// Handles `fandeck://follow`, `fandeck://low`, `fandeck://medium` and
    /// `fandeck://high`. The URL is delivered to the already-running app
    /// through LaunchServices, so a Control Center / Shortcuts tap does not
    /// need a shell script, password or a new admin authorization.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if url.scheme?.lowercased() == "fandeck", url.host?.lowercased() == "guide" {
                if let model {
                    showMainWindow()
                    model.showControlGuide = true
                } else {
                    pendingShowGuide = true
                }
            } else if let preset = FanPreset.from(url: url) {
                if let model {
                    model.openExternalPreset(preset)
                } else {
                    pendingURLPreset = preset
                }
            } else {
                continue
            }
        }
    }

    // MARK: Status item

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let config = NSImage.SymbolConfiguration(pointSize: 14.5, weight: .medium)
            let image = NSImage(systemSymbolName: "fanblades", accessibilityDescription: "FanDeck")?.withSymbolConfiguration(config)
            image?.isTemplate = true
            button.image = image
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "FanDeck 风扇控制"
        }
        statusItem = item
    }

    func attach(model: FanDeckModel) {
        guard self.model == nil else { return }
        self.model = model

        let host = NSHostingController(rootView: MenuBarPanel().environmentObject(model))
        host.sizingOptions = [.preferredContentSize]
        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        pop.contentViewController = host
        let fitted = host.sizeThatFits(in: CGSize(width: 340, height: 900))
        pop.contentSize = NSSize(width: 340, height: max(360, fitted.height))
        popover = pop

        refreshStatusItemIcon()
        iconTimer?.invalidate()
        iconTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshStatusItemIcon()
            }
        }
        if pendingShowGuide {
            pendingShowGuide = false
            showMainWindow()
            model.showControlGuide = true
        } else if let pending = pendingURLPreset {
            pendingURLPreset = nil
            model.openExternalPreset(pending)
        }
    }

    private func refreshStatusItemIcon() {
        guard let button = statusItem?.button else { return }
        let online = model?.helperOnline ?? false
        let symbol = online ? (model?.menuBarSymbol ?? "fanblades") : "fanblades"
        if symbol != lastMenuBarSymbol || button.image == nil {
            lastMenuBarSymbol = symbol
            let config = NSImage.SymbolConfiguration(pointSize: 14.5, weight: .medium)
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "FanDeck")?.withSymbolConfiguration(config)
            image?.isTemplate = true
            button.image = image
        }
        if online, let model {
            button.toolTip = "FanDeck · \(model.modeTitle) · 平均 \(model.averageRPM) RPM"
        } else {
            button.toolTip = "FanDeck · 未启用常驻助手"
        }
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        guard let popover, let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            refreshStatusItemIcon()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    // MARK: Right-click menu

    private func showContextMenu() {
        popover?.performClose(nil)
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false

        let online = model?.helperOnline == true
        let current = online ? model?.displayedPreset : nil
        let canChange = online && model?.installing != true && model?.isSwitching != true

        for preset in FanPreset.allCases {
            let rpm = preset.isAdjustable ? model?.rpm(for: preset) : nil
            let item = NSMenuItem(title: preset.menuTitle(rpm: rpm), action: #selector(menuSelectPreset(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = preset.rawValue
            item.state = (current == preset) ? .on : .off
            item.isEnabled = canChange
            item.image = NSImage(systemSymbolName: preset.symbolName, accessibilityDescription: nil)
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let open = NSMenuItem(title: "打开 FanDeck 主窗口", action: #selector(menuOpenWindow), keyEquivalent: "")
        open.target = self
        open.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)
        menu.addItem(open)

        let refresh = NSMenuItem(title: "刷新实时转速", action: #selector(menuRefresh), keyEquivalent: "")
        refresh.target = self
        refresh.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
        menu.addItem(refresh)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "退出 FanDeck", action: #selector(menuQuit), keyEquivalent: "")
        quit.target = self
        quit.image = NSImage(systemSymbolName: "power", accessibilityDescription: nil)
        menu.addItem(quit)

        statusItem?.menu = menu
        statusItem?.button?.performClick(nil)
    }

    func menuDidClose(_ menu: NSMenu) {
        statusItem?.menu = nil
    }

    @objc private func menuSelectPreset(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let preset = FanPreset(rawValue: raw) else { return }
        model?.select(preset)
    }

    @objc private func menuOpenWindow() {
        showMainWindow()
    }

    @objc private func menuRefresh() {
        Task { await model?.manualRefresh() }
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    private func showMainWindow() {
        if let window = NSApp.windows.first(where: { $0.canBecomeMain && !($0 is NSPanel) }) {
            window.makeKeyAndOrderFront(nil)
        }
        NSApp.activate()
    }
}

extension FanPreset {
    static func from(url: URL) -> FanPreset? {
        guard url.scheme?.lowercased() == "fandeck" else { return nil }
        if let host = url.host?.lowercased(), let preset = FanPreset(rawValue: host) {
            return preset
        }
        let component = url.pathComponents.first(where: { $0 != "/" })?.lowercased() ?? ""
        return FanPreset(rawValue: component)
    }
}
