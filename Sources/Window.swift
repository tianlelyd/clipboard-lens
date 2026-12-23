import AppKit
import SwiftUI

enum Palette {
    static let accent = Color(red: 0.018, green: 0.48, blue: 0.46)
    static let muted = Color.primary.opacity(0.05)
    static let line = Color.primary.opacity(0.095)
    static func ink(_ mode: ColorScheme) -> Color {
        mode == .dark ? Color(red: 0.36, green: 0.86, blue: 0.77) : Color(red: 0.0, green: 0.39, blue: 0.37)
    }
}
struct Glyph: View {
    let icon: String
    let title: String
    var active = false
    @State private var hover = false
    var body: some View {
        Image(systemName: icon).font(.system(size: 15, weight: .medium))
            .foregroundStyle(active ? Color.primary : Color.secondary)
            .frame(width: 30, height: 30)
            .background(
                hover || active ? Palette.muted : Color.clear, in: RoundedRectangle(cornerRadius: 8)
            )
            .contentShape(Rectangle()).onHover { hover = $0 }.accessibilityLabel(title).help(title)
    }
}
struct AuditView: View {
    @ObservedObject var model: AuditModel
    var body: some View {
        Dashboard(model: model, history: model.history, language: model.language)
            .environment(\.locale, model.language.locale)
            .tint(Palette.accent)
    }
}
struct Dashboard: View {
    @ObservedObject var model: AuditModel
    @ObservedObject var history: HistoryModel
    let language: Language
    @Environment(\.colorScheme) private var scheme
    @FocusState private var searching: Bool
    @State private var filtersOpen = false
    @State private var showInfo = false
    @State private var askClear = false
    @State private var historyGroups = false
    private var l: Language { language }
    private var ink: Color { Palette.ink(scheme) }
    private var archive: Bool { model.page == .history }
    private var grouped: Bool { model.page == .processes || (archive && historyGroups) }
    private var filter: Binding<ActivityFilter> { archive ? $model.historyFilter : $model.liveFilter }
    private var data: [Reading] { archive ? Array(history.items.reversed()) : model.reads }
    private var alert: Phrase { model.issue.isEmpty ? model.notice : model.issue }
    var body: some View {
        let source = data
        let visible = filter.wrappedValue.apply(source)
        let rows = ActivityRow.rows(visible, grouped: grouped)
        let selection = visible.first { $0.id == model.selected }
        VStack(spacing: 0) {
            header
            toolbar
            Divider()
            if archive { historyTools } else if model.toolsOpen { ToolsPanel(model: model, l: l) }
            if !archive && model.checkStatus != .idle { checkBanner }
            if !archive && !alert.isEmpty {
                Text(alert[l]).font(.callout).foregroundStyle(
                    model.issue.isEmpty ? Color.secondary : Color.orange
                )
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22).padding(
                    .vertical, 7)
            }
            if filter.wrappedValue.hasRules { activeFilters }
            if rows.isEmpty {
                empty
            } else {
                Records(
                    rows: rows, grouped: grouped, selected: model.selected, language: l,
                    markers: archive ? [] : model.markers
                ) { r in
                    model.selected = model.selected == r.id ? nil : r.id
                }
            }
            if let current = selection {
                Inspector(reading: current, l: l, filter: filter, close: { model.selected = nil }) {
                    if archive { historyGroups = false } else { model.page = .activity }
                    model.selected = nil
                }
            }
            footer(visible: visible, limited: source.count >= 1000)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { if archive { history.loadIfNeeded(model.source) } }
        .onChange(of: model.page) { _, page in
            if page == .history { history.loadIfNeeded(model.source) }
            searching = false
            filtersOpen = false
        }
        .onChange(of: history.message[.en]) { _, _ in
            if archive {
                model.selected = nil
                model.historyFilter = ActivityFilter()
            }
        }
        .onChange(of: filter.wrappedValue) { _, _ in model.selected = nil }
        .alert(l("Clear this session?", "清空本轮记录？"), isPresented: $askClear) {
            Button(l("Clear", "清空"), role: .destructive) { model.reset() }
            Button(l("Cancel", "取消"), role: .cancel) {}
        } message: {
            Text(
                l(
                    "Clears live events, test markers and the scratch field. Your clipboard is unchanged.",
                    "清除实时记录、测试标记和试写框内容，保留当前剪贴板。"))
        }
    }
    private var checkBanner: some View {
        let state = model.checkStatus
        let failed = state == .failed || state == .unconfirmed
        return HStack(spacing: 9) {
            if state == .testing {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: failed ? "exclamationmark.circle" : "checkmark.circle.fill")
                    .foregroundStyle(failed ? Color.orange : ink)
            }
            Text(state.message(l)).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button {
                model.dismissCheck()
            } label: {
                Glyph(
                    icon: "xmark", title: state == .testing ? l("Cancel check", "取消自检") : l("Dismiss", "关闭")
                )
            }.buttonStyle(.plain)
        }.font(.system(size: 12)).padding(.horizontal, 22).padding(.vertical, 4)
            .background((failed ? Color.orange : ink).opacity(0.07))
    }
    private var header: some View {
        HStack(spacing: 11) {
            LensMark().frame(width: 34, height: 34)
            Text("Clipboard Lens").font(.system(size: 21, weight: .semibold, design: .rounded)).tracking(
                -0.4)
            Spacer()
            if model.running {
                HStack(spacing: 7) {
                    Circle().fill(ink).frame(width: 6, height: 6)
                    Text(l("Live", "观察中")).fontWeight(.medium)
                    if let end = model.endTime { Text(end, style: .timer).monospacedDigit().fixedSize() }
                }.font(.system(size: 12)).foregroundStyle(ink)
            }
            Button {
                if model.running {
                    model.stop()
                } else {
                    if archive { model.page = .activity }
                    model.start()
                }
            } label: {
                let t = model.running ? l("Pause", "暂停") : l("Start", "开始")
                HStack(spacing: 5) {
                    Image(systemName: model.running ? "pause.fill" : "play.fill").font(
                        .system(size: 10, weight: .medium))
                    Text(t)
                }.font(.system(size: 12, weight: .medium))
                    .foregroundStyle(model.running ? Color.primary : .white)
                    .padding(.horizontal, 11).frame(height: 28)
                    .background(model.running ? Palette.muted : Palette.accent, in: Capsule())
                    .contentShape(Capsule())
            }.buttonStyle(.plain).keyboardShortcut("r", modifiers: [.command, .shift])
            Divider().frame(height: 16)
            Menu {
                Picker(l("Language", "语言"), selection: $model.language) {
                    ForEach(Language.allCases, id: \.self) { choice in Text(choice.title).tag(choice) }
                }.pickerStyle(.inline)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "globe").font(.system(size: 14))
                    Text(l("EN", "中")).font(.system(size: 11, weight: .semibold))
                }.foregroundStyle(.secondary).frame(height: 30).contentShape(Rectangle())
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(l("Language", "语言")).help(l("Language · 简体中文", "语言 · English"))
            Menu {
                Picker(l("Next session", "下次观察时长"), selection: $model.durationMinutes) {
                    ForEach([10, 30, 60, 0], id: \.self) { m in Text(l.duration(m)).tag(m) }
                }
                Button(l("Open log…", "打开日志…")) { openLog() }.disabled(history.busy)
                Button(l("Run self-check", "运行自检")) { model.runCheck() }
                    .disabled(!model.running || model.checkStatus == .testing)
                Button(l("Test tools", "测试工具")) { toggleTools() }
                Divider()
                if archive {
                    Button(l("Clear history view", "清空历史视图")) {
                        history.clear()
                        model.historyFilter = ActivityFilter()
                        model.selected = nil
                    }.disabled(history.busy || (history.items.isEmpty && !history.fromFile))
                } else {
                    Button(l("Clear session…", "清空本轮…")) { askClear = true }
                        .disabled(model.reads.isEmpty && model.scratch.isEmpty && model.markers.isEmpty)
                }
            } label: {
                Glyph(icon: "ellipsis.circle", title: l("More options", "更多选项"))
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }.padding(.horizontal, 22).padding(.top, 6).padding(.bottom, 14)
    }
    private func openLog() {
        if history.selectFile(model.source, language: l) { model.page = .history }
    }
    private func toggleTools() {
        if archive {
            model.page = .activity
            model.toolsOpen = true
        } else {
            model.toolsOpen.toggle()
        }
        if model.toolsOpen { model.selected = nil }
    }
    private var toolbar: some View {
        HStack(spacing: 0) {
            ForEach(Page.allCases, id: \.self) { page in
                let chosen = page == model.page
                Button {
                    model.page = page
                } label: {
                    Text(page.title(l)).font(.system(size: 13, weight: chosen ? .semibold : .medium))
                        .foregroundStyle(chosen ? ink : Color.secondary)
                        .frame(height: 42).padding(.horizontal, 3)
                        .contentShape(Rectangle())
                        .overlay(alignment: .bottom) {
                            if chosen { Capsule().fill(ink).frame(height: 2) }
                        }
                }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : []).padding(
                    .trailing, 18)
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(l("App, PID or #version", "应用、PID 或 #版本号"), text: filter.query).textFieldStyle(
                    .plain
                )
                .accessibilityLabel(l("Search app, PID, path or #version", "搜索应用、PID、路径或 #版本号"))
                .focused($searching)
                if !filter.wrappedValue.query.isEmpty {
                    Button {
                        filter.wrappedValue.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain).accessibilityLabel(l("Clear search", "清空搜索"))
                }
            }.font(.system(size: 12)).padding(.horizontal, 9).frame(
                minWidth: 136, idealWidth: 176, maxWidth: 210, minHeight: 28
            )
            .background(Palette.muted, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(searching ? ink : Color.clear, lineWidth: 1))
            .background(
                Button("") { searching = true }.keyboardShortcut("f").opacity(0).accessibilityHidden(true)
            )
            .padding(.trailing, 7)
            Button {
                filtersOpen.toggle()
            } label: {
                Glyph(
                    icon: filter.wrappedValue.hasRules
                        ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease",
                    title: l("Filter by format or version", "按格式或版本筛选"),
                    active: filtersOpen || filter.wrappedValue.hasRules)
            }
            .buttonStyle(.plain).popover(isPresented: $filtersOpen, arrowEdge: .bottom) { filterOptions }
            Button {
                toggleTools()
            } label: {
                Glyph(
                    icon: "testtube.2", title: l("Test tools", "测试工具"), active: model.toolsOpen && !archive)
            }
            .buttonStyle(.plain).help(l("Try a sample or voice test", "复制样本或语音盲测"))
        }.padding(.horizontal, 22)
    }
    private var filterOptions: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(l("Filter reads", "筛选读取记录")).font(.headline)
            Picker(l("Format", "格式"), selection: filter.kind) {
                Text(l("All formats", "所有格式")).tag(nil as ContentKind?)
                ForEach(ContentKind.allCases, id: \.self) { k in Text(k.title(l)).tag(Optional(k)) }
            }
            HStack {
                Text(l("Version", "版本"))
                TextField(l("Any", "不限"), text: filter.version).textFieldStyle(.roundedBorder).onSubmit {
                    filtersOpen = false
                }
            }
            Text(
                l(
                    "Search #184 to find reads of version 184. One version can hold several items and formats.",
                    "搜索 #184 可查看读取过第 184 版剪贴板的进程。同一版可以包含多个项目和格式。")
            ).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(l("Reset", "重置")) { filter.wrappedValue = ActivityFilter() }
                Spacer()
                Button(l("Done", "完成")) { filtersOpen = false }.buttonStyle(.borderedProminent)
            }
        }.padding(17).frame(width: 268)
    }
    private var activeFilters: some View {
        HStack(spacing: 14) {
            Image(systemName: "line.3.horizontal.decrease.circle.fill")
            if let p = filter.wrappedValue.pinned { Text(p.display(l) + " · PID " + String(p.pid)) }
            if let kind = filter.wrappedValue.kind { Text(kind.title(l)) }
            if !filter.wrappedValue.version.isEmpty {
                Text(l("Version ", "版本 ") + filter.wrappedValue.version)
            }
            Spacer()
            Button(l("Reset", "重置")) { filter.wrappedValue = ActivityFilter() }.buttonStyle(.plain)
        }.foregroundStyle(ink).lineLimit(1).font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 24).padding(.vertical, 8).background(ink.opacity(0.07))
    }
    private var historyTools: some View {
        HStack(spacing: 12) {
            if history.busy {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: history.fromFile ? "doc" : "clock.arrow.circlepath")
            }
            Text(history.message[l]).lineLimit(1).truncationMode(.middle).help(history.message[l])
            Spacer()
            Toggle(l("Group by process", "按进程"), isOn: $historyGroups).toggleStyle(.checkbox)
            Button(l("Open log…", "打开日志…")) { openLog() }.disabled(history.busy)
            if history.busy {
                Button(l("Cancel", "取消")) { history.cancel() }
            } else {
                Button(l("Refresh", "刷新")) { history.query(model.source) }
            }
        }.padding(.horizontal, 22).padding(.vertical, 10).font(.system(size: 12))
    }
    private var empty: some View {
        let filtering = filter.wrappedValue.active
        let title =
            filtering
            ? l("No matching reads", "没有匹配的读取记录")
            : archive
                ? (history.busy ? l("Checking system logs", "正在查询系统日志") : l("No reads found", "未找到读取记录"))
                : (model.running
                    ? l("Watching for clipboard reads", "正在观察剪贴板读取") : l("Monitoring paused", "已暂停观察"))
        let instructions =
            model.checkStatus == .idle && !model.toolsOpen
            ? l(
                "Run a self-check without changing your clipboard,\nor paste text into TextEdit to see its read here.",
                "自检会使用独立测试板，保留当前剪贴板。\n也可以粘贴文字到「文本编辑」查看读取记录。")
            : l(
                "Copy a short phrase, then paste it into TextEdit.\nApps that read it will appear here.",
                "复制一句话，再粘贴到「文本编辑」。\n读取过它的应用会出现在这里。")
        let detail =
            filtering
            ? l("Try a different name or clear your filters.", "换个名称搜索，或清除筛选条件。")
            : archive
                ? l(
                    "macOS only keeps some events. A missing entry doesn’t rule out a read.",
                    "macOS 只保留部分事件，缺少记录不代表没有读取。")
                : (model.running
                    ? instructions
                    : l("Start a session to see which processes read your clipboard.", "开始观察，查看哪些进程读取了剪贴板。"))
        let guidance = VStack(spacing: 12) {
            Text(title).font(.system(size: 19, weight: .semibold))
            Text(detail).multilineTextAlignment(.center).lineSpacing(3).foregroundStyle(.secondary)
            if filtering {
                Button(l("Reset filters", "重置筛选")) { filter.wrappedValue = ActivityFilter() }
            } else if model.running && !archive && !model.toolsOpen {
                Button(l("Run self-check", "运行自检")) { model.runCheck() }.buttonStyle(.borderedProminent)
                    .controlSize(.large).padding(.top, 6).disabled(model.checkStatus == .testing)
                    .help(
                        l(
                            "Uses a separate test board without changing your clipboard.",
                            "使用独立测试板，不改动当前剪贴板。"))
            }
        }.fixedSize(horizontal: false, vertical: true)
        return ViewThatFits(in: .vertical) {
            VStack(spacing: 12) {
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        Circle().stroke(ink.opacity(0.20 - Double(i) * 0.064), lineWidth: 1)
                            .frame(width: 68 + CGFloat(i) * 28, height: 68 + CGFloat(i) * 28)
                    }
                    Circle().fill(ink.opacity(0.09)).frame(width: 68, height: 68)
                    Image(
                        systemName: filtering
                            ? "magnifyingglass"
                            : archive
                                ? "clock.arrow.circlepath" : model.running ? "doc.on.clipboard" : "pause"
                    )
                    .font(.system(size: 27, weight: .regular)).foregroundStyle(ink)
                    if model.running && !archive && !filtering {
                        Circle().fill(ink).frame(width: 7, height: 7).offset(x: 39, y: -28)
                        Circle().fill(ink.opacity(0.50)).frame(width: 5, height: 5).offset(x: -50, y: 36)
                    }
                }.padding(.bottom, 5)
                guidance
            }.padding(.vertical, 15).fixedSize(horizontal: false, vertical: true)
            guidance
            Text(title).font(.headline).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .controlBackgroundColor))
    }
    private func footer(visible: [Reading], limited: Bool) -> some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 6) {
                Text(l.reads(visible.count))
                Text("·")
                Text(l.processes(Set(visible.map { $0.process }).count))
                if limited { Text(l("· Latest 1,000", "· 最近 1,000 条")) }
                Spacer()
                Button {
                    showInfo = true
                } label: {
                    Label(l("Local only", "仅限本机"), systemImage: "lock").font(
                        .system(size: 11.5, weight: .medium))
                }.buttonStyle(.plain)
                    .popover(isPresented: $showInfo, arrowEdge: .top) {
                        VStack(alignment: .leading, spacing: 10) {
                            Label(l("About this data", "关于这些数据"), systemImage: "lock.shield").font(
                                .headline)
                            Text(
                                l(
                                    "Monitoring uses local macOS log metadata. The self-check uses a separate test board. Copying samples or meetings replaces your clipboard. Anything you paste into the scratch field is visible there.",
                                    "监听只分析本机系统日志元数据，不联网。自检使用独立测试板。复制样本或会议时间会覆盖剪贴板，手动粘贴到试写框的文字会显示在框内。"))
                            Text(
                                l(
                                    "Only successful, nonempty reads of the general clipboard are counted. Logs may be missing. A read doesn’t prove storage or upload.",
                                    "只统计成功取到非空数据的通用剪贴板读取。系统日志可能不完整，读取不代表保存或上传。"))
                            Text(
                                l(
                                    "Live and historical views each keep up to 1,000 events in memory.",
                                    "实时与历史视图各在内存中保留最近 1,000 条记录。")
                            ).foregroundStyle(.secondary)
                        }.fixedSize(horizontal: false, vertical: true).padding(18).frame(width: 322)
                    }
            }.padding(.horizontal, 23).frame(height: 36).foregroundStyle(.secondary).font(.system(size: 12))
                .monospacedDigit()
        }
    }
}
