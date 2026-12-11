import AppKit
import SwiftUI

final class WindowState: ObservableObject {
    private static let pinnedKey = "windowIsPinned"

    @Published var isPinned: Bool {
        didSet {
            UserDefaults.standard.set(isPinned, forKey: Self.pinnedKey)
            onPinChange?(isPinned)
        }
    }

    var onPinChange: ((Bool) -> Void)?

    init() {
        self.isPinned = UserDefaults.standard.bool(forKey: Self.pinnedKey)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let bleManager = BLEManager()
    let windowState = WindowState()
    var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBar()

        let rootView = ContentView(ble: bleManager, windowState: windowState)
        let hostingController = NSHostingController(rootView: rootView)

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 355),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = "米家温湿度计 2"
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.contentViewController = hostingController
        win.setContentSize(NSSize(width: 340, height: 355))
        win.center()
        win.level = windowState.isPinned ? .floating : .normal

        windowState.onPinChange = { [weak win] pinned in
            win?.level = pinned ? .floating : .normal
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

    private func setupMenuBar() {
        let mainMenu = NSMenu()

        // App Menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于米家温湿度计 2", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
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
