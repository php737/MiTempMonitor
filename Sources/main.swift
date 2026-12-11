import AppKit
import SwiftUI

final class WindowState: ObservableObject {
    private static let pinnedKey = "windowIsPinned"
    private static let compactKey = "windowIsCompact"

    @Published var isPinned: Bool {
        didSet {
            UserDefaults.standard.set(isPinned, forKey: Self.pinnedKey)
            onPinChange?(isPinned)
        }
    }

    @Published var isCompact: Bool {
        didSet {
            UserDefaults.standard.set(isCompact, forKey: Self.compactKey)
            if isCompact {
                showSettings = false
            }
            onCompactChange?(isCompact)
        }
    }

    @Published var showSettings: Bool = false
    @Published var customMinutesText: String = "5"
    @Published var validationError: String? = nil

    var onPinChange: ((Bool) -> Void)?
    var onCompactChange: ((Bool) -> Void)?

    init() {
        self.isPinned = UserDefaults.standard.bool(forKey: Self.pinnedKey)
        self.isCompact = UserDefaults.standard.bool(forKey: Self.compactKey)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let bleManager = BLEManager()
    let windowState = WindowState()
    var window: NSWindow?

    private let fullSize = NSSize(width: 320, height: 356)
    private let compactSize = NSSize(width: 276, height: 94)

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBar()

        let initialSize = windowState.isCompact ? compactSize : fullSize
        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "米家温湿度计 2"
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.hasShadow = true
        win.isMovableByWindowBackground = true

        let visualEffectView = NSVisualEffectView(frame: NSRect(origin: .zero, size: initialSize))
        visualEffectView.material = .hudWindow
        visualEffectView.blendingMode = .behindWindow
        visualEffectView.state = .active

        let hostingView = NSHostingView(rootView: ContentView(ble: bleManager, windowState: windowState))
        hostingView.sizingOptions = []
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        visualEffectView.addSubview(hostingView)

        NSLayoutConstraint.activate([
            hostingView.topAnchor.constraint(equalTo: visualEffectView.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: visualEffectView.bottomAnchor),
            hostingView.leadingAnchor.constraint(equalTo: visualEffectView.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: visualEffectView.trailingAnchor)
        ])

        win.contentView = visualEffectView
        win.setContentSize(initialSize)
        win.center()
        win.level = windowState.isPinned ? .floating : .normal

        windowState.onPinChange = { [weak win] pinned in
            win?.level = pinned ? .floating : .normal
        }

        windowState.onCompactChange = { [weak self, weak win] compact in
            guard let self = self, let win = win else { return }
            let targetContentSize = compact ? self.compactSize : self.fullSize
            let targetFrameSize = win.frameRect(forContentRect: NSRect(origin: .zero, size: targetContentSize)).size
            let oldFrame = win.frame
            let newOrigin = NSPoint(x: oldFrame.minX, y: oldFrame.maxY - targetFrameSize.height)
            let newFrame = NSRect(origin: newOrigin, size: targetFrameSize)
            win.setFrame(newFrame, display: true, animate: true)
        }

        win.makeKeyAndOrderFront(nil)
        self.window = win

        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        bleManager.shutdown()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    @objc private func triggerRefresh(_ sender: Any?) {
        bleManager.refreshNow()
    }

    @objc private func triggerScan(_ sender: Any?) {
        bleManager.scanForDevices()
    }

    @objc private func openSettings(_ sender: Any?) {
        if windowState.isCompact {
            windowState.isCompact = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.windowState.showSettings = true
            }
        } else {
            windowState.showSettings.toggle()
        }
    }

    @objc private func toggleCompact(_ sender: Any?) {
        windowState.isCompact.toggle()
    }

    @objc private func togglePin(_ sender: Any?) {
        windowState.isPinned.toggle()
    }

    private func setupMenuBar() {
        let mainMenu = NSMenu()

        // App Menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于米家温湿度计 2", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let settingsItem = NSMenuItem(title: "设置…", action: #selector(openSettings(_:)), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Actions Menu
        let actionMenuItem = NSMenuItem()
        let actionMenu = NSMenu(title: "操作")
        let refreshItem = NSMenuItem(title: "立即刷新", action: #selector(triggerRefresh(_:)), keyEquivalent: "r")
        refreshItem.target = self
        actionMenu.addItem(refreshItem)

        let scanItem = NSMenuItem(title: "扫描附近设备", action: #selector(triggerScan(_:)), keyEquivalent: "S")
        scanItem.target = self
        actionMenu.addItem(scanItem)

        actionMenuItem.submenu = actionMenu
        mainMenu.addItem(actionMenuItem)

        // Window Menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")

        let compactItem = NSMenuItem(title: "切换迷你模式", action: #selector(toggleCompact(_:)), keyEquivalent: "M")
        compactItem.target = self
        windowMenu.addItem(compactItem)

        let pinItem = NSMenuItem(title: "切换窗口置顶", action: #selector(togglePin(_:)), keyEquivalent: "P")
        pinItem.target = self
        windowMenu.addItem(pinItem)

        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.miniaturize(_:)), keyEquivalent: "m")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
