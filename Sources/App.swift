import AppKit
import Combine
import SwiftUI

@MainActor private final class LicensePage: ObservableObject {
    let text: String? = Bundle.main.url(forResource: "LICENSE", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    @Published var visible = false
}

private struct MainWindow: View {
    @ObservedObject var model: AuditModel
    @ObservedObject var license: LicensePage
    @FocusState private var closeFocused: Bool

    var body: some View {
        AuditView(model: model)
            .disabled(license.visible)
            .accessibilityHidden(license.visible)
            .overlay {
                if license.visible, let text = license.text {
                    VStack(spacing: 0) {
                        HStack(spacing: 11) {
                            LensMark().frame(width: 34, height: 34)
                            Text(model.language("MIT License", "MIT 许可证")).font(.title2.bold())
                            Spacer()
                            Button(model.language("Done", "完成")) { license.visible = false }
                                .keyboardShortcut(.cancelAction)
                                .focused($closeFocused)
                                .onAppear { closeFocused = true }
                        }.padding(.horizontal, 24).padding(.vertical, 12)
                        Divider()
                        ScrollView {
                            Text(
                                text.components(separatedBy: "\n\n").dropFirst()
                                    .map { $0.replacingOccurrences(of: "\n", with: " ") }
                                    .joined(separator: "\n\n")
                            )
                            .font(.system(size: 14)).lineSpacing(5).textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 650, alignment: .leading)
                            .padding(28).frame(maxWidth: .infinity)
                        }.background(Color(nsColor: .controlBackgroundColor))
                    }.background(Color(nsColor: .windowBackgroundColor))
                }
            }
    }
}

@MainActor final class Delegate: NSObject, NSApplicationDelegate {
    private let model = AuditModel()
    private let license = LicensePage()
    private var window: NSWindow?
    private var languageChange: AnyCancellable?
    private func menu(_ l: Language) {
        let main = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let item = NSMenu(title: title)
            main.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = item
            return item
        }
        let app = submenu("Clipboard Lens")
        app.addItem(
            withTitle: l("About Clipboard Lens", "关于 Clipboard Lens"),
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        if license.text != nil {
            app.addItem(
                withTitle: l("MIT License", "MIT 许可证"), action: #selector(showLicense),
                keyEquivalent: ""
            ).target = self
        }
        app.addItem(.separator())
        app.addItem(
            withTitle: l("Hide Clipboard Lens", "隐藏 Clipboard Lens"),
            action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(
            withTitle: l("Quit Clipboard Lens", "退出 Clipboard Lens"),
            action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let file = submenu(l("File", "文件"))
        let open = file.addItem(
            withTitle: l("Open Log…", "打开日志…"), action: #selector(openLog), keyEquivalent: "o")
        open.target = self
        file.addItem(
            withTitle: l("Close Window", "关闭窗口"), action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w")
        let edit = submenu(l("Edit", "编辑"))
        edit.addItem(withTitle: l("Undo", "撤销"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: l("Redo", "重做"), action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: l("Cut", "剪切"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: l("Copy", "拷贝"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: l("Paste", "粘贴"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(
            withTitle: l("Select All", "全选"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let view = submenu(l("View", "显示"))
        for (idx, page) in Page.allCases.enumerated() {
            let item = view.addItem(
                withTitle: page.title(l), action: #selector(switchPage(_:)), keyEquivalent: String(idx + 1))
            item.target = self
            item.tag = idx
        }
        let lang = submenu(l("Language", "语言"))
        for (idx, value) in Language.allCases.enumerated() {
            let item = lang.addItem(
                withTitle: value.title, action: #selector(switchLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.tag = idx
            item.state = l == value ? .on : .off
        }
        NSApp.mainMenu = main
    }
    @objc private func showLicense() {
        window?.makeFirstResponder(nil)
        license.visible = true
    }
    @objc private func openLog() {
        guard !model.history.busy else { return }
        if model.history.selectFile(model.source, language: model.language) {
            license.visible = false
            model.page = .history
        }
    }
    @objc private func switchLanguage(_ item: NSMenuItem) { model.language = Language.allCases[item.tag] }
    @objc private func switchPage(_ item: NSMenuItem) {
        license.visible = false
        model.page = Page.allCases[item.tag]
    }
    func applicationDidFinishLaunching(_ note: Notification) {
        languageChange = model.$language.sink { [weak self] l in self?.menu(l) }
        let area = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 900, height: 750)
        let size = NSSize(
            width: min(840, max(680, area.width - 30)), height: min(620, max(480, area.height - 64)))
        let w = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .miniaturizable, .closable, .resizable], backing: .buffered, defer: false)
        w.title = "Clipboard Lens"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.titlebarSeparatorStyle = .none
        w.isReleasedWhenClosed = false
        let args = CommandLine.arguments
        var initialFile: URL?
        if let idx = args.firstIndex(of: "--history-file"), args.indices.contains(idx + 1) {
            initialFile = URL(fileURLWithPath: args[idx + 1])
            model.page = .history
        } else if args.contains("--history") {
            model.page = .history
        }
        if let url = initialFile { model.history.loadFile(url, source: model.source) }
        let view = NSHostingView(rootView: MainWindow(model: model, license: license))
        view.sizingOptions = []
        view.frame = NSRect(origin: .zero, size: size)
        w.contentView = view
        w.contentMinSize = NSSize(width: 680, height: 480)
        w.setContentSize(size)
        w.center()
        w.setFrameAutosaveName("ClipboardLensMain")
        w.makeKeyAndOrderFront(nil)
        window = w
        NSApp.activate(ignoringOtherApps: true)
        if model.page != .history { model.start() }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
        model.history.cancel()
    }
}
@main enum Launch {
    @MainActor static func main() {
        MonitorCheck.runReaderIfRequested()
        let app = NSApplication.shared
        let delegate = Delegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}
