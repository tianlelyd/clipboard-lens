import AppKit
import SwiftUI

/// Never dereference arbitrary log paths. Use running apps or a small set of built-in apps.
@MainActor private enum ProcessIcons {
    static let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 128
        return c
    }()
    static let systemApps: Set<String> = [
        "/System/Applications/TextEdit.app", "/System/Applications/Notes.app",
        "/System/Library/CoreServices/Finder.app", "/System/Applications/Utilities/Terminal.app",
        "/System/Applications/Preview.app",
    ]
    static func get(_ process: ReaderProcess) -> NSImage? {
        let key = (process.applicationPath ?? process.path) as NSString
        guard key.length > 0 else { return nil }
        if let image = cache.object(forKey: key) { return image }
        var icon: NSImage?
        if let container = process.applicationPath {
            if systemApps.contains(container) {
                icon = NSWorkspace.shared.icon(forFile: container)
            } else {
                icon =
                    NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == container }?.icon
            }
        }
        if icon == nil, let pid = Int32(exactly: process.pid), pid > 0,
            let app = NSRunningApplication(processIdentifier: pid), app.executableURL?.path == process.path
        {
            icon = app.icon
        }
        if let image = icon { cache.setObject(image, forKey: key) }
        return icon
    }
}

struct Records: View {
    let rows: [ActivityRow]
    let grouped: Bool
    let selected: UUID?
    let language: Language
    let markers: [Marker]
    let toggle: (Reading) -> Void
    private var l: Language { language }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(l("Application", "应用与进程")).frame(maxWidth: .infinity, alignment: .leading)
                Text(grouped ? l("Last read", "最近读取") : l("Time", "时间")).frame(
                    width: 102, alignment: .leading)
                Text(l("Format", "格式")).frame(width: 100, alignment: .leading)
                Text(l("Size", "大小")).frame(width: 70, alignment: .trailing)
                Text(grouped ? l("Reads", "读取次数") : l("Version", "版本")).frame(
                    width: 75, alignment: .trailing)
                Color.clear.frame(width: 14, height: 1)
            }.font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                .padding(.horizontal, 24).frame(height: 34)
            Divider()
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { row in
                        let r = row.reading
                        RecordLine(
                            line: row, l: l, grouped: grouped, selected: r.id == selected,
                            marker: markers.last { $0.matches(r) }?.label
                        ) { toggle(r) }
                        Divider().padding(.leading, 68)
                    }
                }
            }
        }.background(Color(nsColor: .controlBackgroundColor))
    }
}
private struct RecordLine: View {
    let line: ActivityRow
    let l: Language
    let grouped: Bool
    let selected: Bool
    let marker: String?
    let action: () -> Void
    @State private var hover = false
    @Environment(\.colorScheme) private var scheme
    private var r: Reading { line.reading }
    private var p: ReaderProcess { r.process }
    private var ink: Color { Palette.ink(scheme) }
    private var secondary: String {
        let id = "PID " + String(p.pid)
        return p.executable == p.display(l) || p.path.isEmpty ? id : p.executable + "  ·  " + id
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                HStack(spacing: 11) {
                    if let image = ProcessIcons.get(p) {
                        Image(nsImage: image).resizable().scaledToFit().frame(width: 33, height: 33)
                    } else {
                        Image(systemName: p.applicationPath == nil ? "terminal" : "app.dashed")
                            .font(.system(size: 17)).foregroundStyle(.secondary).frame(
                                width: 33, height: 33
                            )
                            .background(Palette.muted, in: RoundedRectangle(cornerRadius: 8))
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(p.display(l)).font(.system(size: 13.5, weight: .semibold)).truncationMode(
                            .middle)
                        Text(secondary).font(.system(size: 11)).foregroundStyle(.secondary).truncationMode(
                            .middle)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Text(r.time).monospacedDigit().frame(width: 102, alignment: .leading)
                HStack(spacing: 6) {
                    Image(systemName: r.kind.symbol).foregroundStyle(.secondary).frame(width: 16)
                    Text(r.format(l))
                }.frame(width: 100, alignment: .leading)
                Text(l.size(r.bytes)).monospacedDigit().frame(width: 70, alignment: .trailing)
                HStack(spacing: 5) {
                    if !grouped, let marker = marker {
                        Text(marker).font(.system(size: 10, weight: .bold)).padding(.horizontal, 5).padding(
                            .vertical, 2
                        )
                        .background(ink.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                        .foregroundStyle(ink)
                    }
                    Text(grouped ? String(line.count) : "#" + String(r.version))
                        .font(.system(size: 12.5, weight: grouped ? .semibold : .regular).monospacedDigit())
                        .foregroundStyle(grouped ? ink : Color.secondary)
                }.frame(width: 75, alignment: .trailing)
                Image(systemName: selected ? "chevron.down" : "chevron.right").font(
                    .system(size: 10, weight: .semibold)
                )
                .foregroundStyle(selected ? ink : Color.secondary.opacity(hover ? 1 : 0.54)).frame(
                    width: 14)
            }.padding(.horizontal, 24).frame(height: 59).font(.system(size: 12.5)).lineLimit(1)
                .background(selected ? ink.opacity(0.095) : hover ? Palette.muted : Color.clear)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }
            .accessibilityHint(l("Show process and clipboard details", "查看进程与剪贴板详情"))
            .help(p.path.isEmpty ? p.display(l) : p.path)
    }
}
struct Inspector: View {
    let reading: Reading
    let l: Language
    @Binding var filter: ActivityFilter
    let close: () -> Void
    let drillDown: () -> Void
    private var r: Reading { reading }
    private var p: ReaderProcess { r.process }
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Divider()
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 12) {
                Text(p.path.isEmpty ? p.display(l) : p.executable).font(
                    .system(size: 13, weight: .semibold)
                )
                .truncationMode(.middle).textSelection(.enabled)
                Text("PID " + String(p.pid)).foregroundStyle(.secondary)
                Spacer()
                Button(l("This process", "只看此进程")) {
                    filter = ActivityFilter(pinned: p)
                    drillDown()
                }.buttonStyle(.link)
                Button(l("Same version", "同一版本")) {
                    filter = ActivityFilter(version: String(r.version))
                    drillDown()
                }.buttonStyle(.link)
                Button(action: close) { Glyph(icon: "xmark", title: l("Close details", "关闭详情")) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction)
            }.lineLimit(1)
            Text(p.path.isEmpty ? l("Path unavailable", "未记录路径") : p.path)
                .font(.system(size: 11.5, design: .monospaced)).textSelection(.enabled)
                .lineLimit(2).truncationMode(.middle).help(p.path)
            HStack(spacing: 8) {
                Text(r.day + "  " + r.time)
                Text(l("Thread ", "线程 ") + String(r.thread))
                Text("#" + String(r.version))
                Text(r.cache.title(l))
                Text(String(r.bytes) + " B")
                Text(r.flavor.isEmpty ? l("Unspecified", "未记录格式") : r.flavor).help(r.flavor).truncationMode(
                    .middle)
            }.font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
        }.font(.system(size: 12)).padding(.horizontal, 22).padding(.top, 5).padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.ink(scheme).opacity(0.045))
    }
}
