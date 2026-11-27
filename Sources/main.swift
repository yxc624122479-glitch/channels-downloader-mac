import AppKit
import Darwin

let downloads = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)
let programPreference = "downloadProgramPath"

func configuredExecutable() -> URL? {
    guard let path = UserDefaults.standard.string(forKey: programPreference) else { return nil }
    return validExecutable(URL(fileURLWithPath: path))
}

func validExecutable(_ url: URL) -> URL? {
    let resolved = url.resolvingSymlinksInPath()
    let manager = FileManager.default
    var isDirectory: ObjCBool = false
    guard resolved.lastPathComponent == "wx_video_download",
          manager.fileExists(atPath: resolved.path, isDirectory: &isDirectory),
          !isDirectory.boolValue,
          manager.isExecutableFile(atPath: resolved.path) else { return nil }
    return resolved
}

struct Services {
    let api: Set<pid_t>
    let proxy: Set<pid_t>

    func runningPID(for executable: URL) -> pid_t? {
        api.intersection(proxy).first { belongsToDownloader($0, executable: executable) }
    }

    func startingPID(for executable: URL) -> pid_t? {
        api.union(proxy).first { belongsToDownloader($0, executable: executable) }
    }

    var portsOccupied: Bool { !api.isEmpty || !proxy.isEmpty }

    static func inspect() -> Services {
        Services(api: listeners(2022), proxy: listeners(2023))
    }

    private static func listeners(_ port: Int) -> Set<pid_t> {
        let command = Process()
        let output = Pipe()
        command.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        command.arguments = ["-t", "-nP", "-iTCP:\(port)", "-sTCP:LISTEN"]
        command.standardOutput = output
        command.standardError = FileHandle.nullDevice
        do {
            try command.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            command.waitUntilExit()
            return Set(String(decoding: data, as: UTF8.self).split(whereSeparator: \.isWhitespace).compactMap { pid_t($0) })
        } catch {
            return []
        }
    }
}

func belongsToDownloader(_ pid: pid_t, executable: URL) -> Bool {
    var buffer = [CChar](repeating: 0, count: 4096)
    guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return false }
    return String(cString: buffer) == executable.path
}

final class DesktopApp: NSObject, NSApplicationDelegate {
    private let caption = NSTextField(labelWithString: "正在检查本地服务…")
    private let detail = NSTextField(wrappingLabelWithString: "")
    private let action = NSButton(title: "启动下载器", target: nil, action: nil)
    private var window: NSWindow!
    private var process: Process?
    private var executable = configuredExecutable()
    private var services = Services(api: [], proxy: [])
    private var pendingSince: Date?
    private var stoppingPID: pid_t?
    private var timer: Timer?
    private var lastError: String?
    private var awaitingQuit = false
    private var inspecting = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let icon = NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: nil)!
        let iconView = NSImageView(image: icon)
        iconView.symbolConfiguration = .init(pointSize: 41, weight: .regular)
        iconView.contentTintColor = .controlAccentColor
        let heading = NSTextField(labelWithString: "视频号下载器")
        heading.font = .systemFont(ofSize: 23, weight: .semibold)
        caption.font = .systemFont(ofSize: 15, weight: .medium)
        detail.font = .systemFont(ofSize: 13)
        detail.textColor = .secondaryLabelColor
        detail.maximumNumberOfLines = 0

        action.target = self
        action.action = #selector(toggle)
        action.isEnabled = false
        action.bezelStyle = .rounded
        action.controlSize = .large
        let folder = NSButton(title: "打开下载文件夹", target: self, action: #selector(showDownloads))
        folder.bezelStyle = .rounded
        folder.controlSize = .large
        let buttons = NSStackView(views: [action, folder])
        buttons.orientation = .horizontal
        buttons.spacing = 10
        let stack = NSStackView(views: [iconView, heading, caption, detail, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.setCustomSpacing(22, after: detail)
        stack.edgeInsets = NSEdgeInsets(top: 25, left: 27, bottom: 24, right: 27)
        stack.translatesAutoresizingMaskIntoConstraints = false

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 262),
                          styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "视频号下载器"
        window.isReleasedWhenClosed = false
        let content = window.contentView!
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor),
            detail.widthAnchor.constraint(equalToConstant: 366)
        ])
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let process, process.isRunning else { return .terminateNow }
        awaitingQuit = true
        requestStop(process.processIdentifier)
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            guard let self, self.awaitingQuit else { return }
            self.awaitingQuit = false
            sender.reply(toApplicationShouldTerminate: false)
            self.window.makeKeyAndOrderFront(nil)
        }
        return .terminateLater
    }

    private func refresh() {
        guard !inspecting else { return }
        inspecting = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let current = Services.inspect()
            DispatchQueue.main.async {
                guard let self else { return }
                self.inspecting = false
                self.services = current
                self.render()
            }
        }
    }

    private func render() {
        guard let executable else {
            show("尚未选择下载器", "请先选择从上游发行页获取并解压的下载器程序。", button: "选择程序…", enabled: true)
            return
        }
        if let pid = stoppingPID {
            if !belongsToDownloader(pid, executable: executable) {
                stoppingPID = nil
                pendingSince = nil
            } else if let since = pendingSince, Date().timeIntervalSince(since) > 9 {
                stoppingPID = nil
                pendingSince = nil
                lastError = "服务尚未退出，可以再试一次。"
            } else {
                show("正在停止下载器…", "等待服务正常退出。", button: "停止下载器", enabled: false)
                return
            }
        }
        if services.runningPID(for: executable) != nil {
            pendingSince = nil
            show("下载器已运行", lastError ?? "用完后可点「停止下载器」。", button: "停止下载器", enabled: true)
        } else if services.startingPID(for: executable) != nil || process?.isRunning == true {
            let started = pendingSince ?? Date()
            pendingSince = started
            let waited = Date().timeIntervalSince(started)
            show("正在启动下载器…",
                 waited > 12 ? "启动时间较长，可停止后从终端运行上游程序查看错误。" : "等待本地服务就绪。",
                 button: "停止下载器", enabled: true)
        } else if services.portsOccupied {
            show("本地端口已被占用", "请先结束占用 2022 或 2023 端口的应用。", button: "启动下载器", enabled: false)
        } else if FileManager.default.isExecutableFile(atPath: executable.path) {
            pendingSince = nil
            show("下载器未运行", lastError ?? "需要使用时，点击「启动下载器」。", button: "启动下载器", enabled: true)
        } else {
            show("找不到下载器程序", "请重新选择上游程序。", button: "选择程序…", enabled: true)
        }
    }

    private func show(_ status: String, _ message: String, button: String, enabled: Bool) {
        caption.stringValue = status
        detail.stringValue = message
        action.title = button
        action.isEnabled = enabled
        action.bezelColor = button == "启动下载器" && enabled ? .controlAccentColor : nil
    }

    @objc private func toggle() {
        lastError = nil
        guard let executable, validExecutable(executable) != nil else {
            chooseExecutable()
            return
        }
        if let pid = services.runningPID(for: executable) ?? services.startingPID(for: executable) ?? process?.processIdentifier,
           belongsToDownloader(pid, executable: executable) {
            requestStop(pid)
            return
        }
        guard !services.portsOccupied, process?.isRunning != true else {
            refresh()
            return
        }
        let child = Process()
        child.executableURL = executable
        child.currentDirectoryURL = executable.deletingLastPathComponent()
        child.standardInput = FileHandle.nullDevice
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        child.terminationHandler = { [weak self] exited in
            DispatchQueue.main.async {
                guard let self, self.process === exited else { return }
                let wasStopping = self.stoppingPID != nil || self.awaitingQuit
                self.process = nil
                self.stoppingPID = nil
                self.pendingSince = nil
                if !wasStopping && exited.terminationStatus != 0 {
                    self.lastError = "服务已退出。可从终端运行上游程序查看错误。"
                }
                if self.awaitingQuit {
                    NSApp.reply(toApplicationShouldTerminate: true)
                    return
                }
                self.refresh()
            }
        }
        do {
            try child.run()
            process = child
            pendingSince = Date()
            render()
            refresh()
        } catch {
            lastError = "启动失败。请确认原程序仍可运行。"
            render()
        }
    }

    private func requestStop(_ pid: pid_t) {
        guard let executable, belongsToDownloader(pid, executable: executable), kill(pid, SIGINT) == 0 else {
            lastError = "没有向下载器发出停止信号，请检查当前状态。"
            refresh()
            return
        }
        stoppingPID = pid
        pendingSince = Date()
        render()
        refresh()
    }

    @objc func chooseExecutable() {
        guard process?.isRunning != true, stoppingPID == nil else { return }
        let panel = NSOpenPanel()
        panel.title = "选择上游下载器"
        panel.message = "请选择从上游发行页解压得到的 wx_video_download 程序。"
        panel.prompt = "选择"
        panel.directoryURL = executable?.deletingLastPathComponent() ?? downloads
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            guard let chosen = validExecutable(url) else {
                let alert = NSAlert()
                alert.messageText = "请选择可执行的 wx_video_download 文件"
                alert.beginSheetModal(for: self.window)
                return
            }
            self.executable = chosen
            UserDefaults.standard.set(chosen.path, forKey: programPreference)
            self.lastError = nil
            self.render()
            self.refresh()
        }
    }

    @objc private func showDownloads() {
        NSWorkspace.shared.open(downloads)
    }
}

let arguments = CommandLine.arguments
if arguments.count == 3, arguments[1] == "--check-installation" {
    guard let executable = validExecutable(URL(fileURLWithPath: arguments[2])) else {
        print("请选择可执行的 wx_video_download 文件。")
        exit(1)
    }
    let services = Services.inspect()
    print("下载器程序可用；识别到现有服务：\(services.runningPID(for: executable) != nil)")
    exit(0)
}
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = DesktopApp()
let mainMenu = NSMenu()
let applicationItem = NSMenuItem()
mainMenu.addItem(applicationItem)
let applicationMenu = NSMenu()
applicationItem.submenu = applicationMenu
applicationMenu.addItem(withTitle: "选择下载器程序…", action: #selector(DesktopApp.chooseExecutable), keyEquivalent: "o").target = delegate
applicationMenu.addItem(.separator())
applicationMenu.addItem(withTitle: "退出视频号下载器", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
app.mainMenu = mainMenu
app.delegate = delegate
app.run()
