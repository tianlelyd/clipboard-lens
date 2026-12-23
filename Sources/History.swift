import AppKit
import Foundation
import SwiftUI

// Past records have a distinct provenance and never change the live session.
@MainActor final class HistoryModel: ObservableObject {
    @Published private(set) var items = [Reading]()
    @Published private(set) var fromFile = false
    @Published private(set) var busy = false
    @Published private(set) var message = Phrase(
        "Look back 30 minutes or open a saved log.", "点击“查询最近 30 分钟”，或打开已保存的系统日志。")
    private var task: Process?
    private var token = UUID()
    private var didQuery = false
    func loadIfNeeded(_ source: AuditSource) {
        if !didQuery { query(source) }
    }
    func cancel() {
        token = UUID()
        if let p = task, p.isRunning { p.terminate() }
        task = nil
        if busy { message = Phrase("Query cancelled.", "已取消查询。") }
        busy = false
    }
    func clear() {
        cancel()
        didQuery = true
        items = []
        fromFile = false
        message = Phrase("View cleared. Refresh to query again.", "已清空视图，点击刷新可重新查询。")
    }
    private func start(_ file: Bool) {
        cancel()
        didQuery = true
        items = []
        fromFile = file
        busy = true
        message = file ? Phrase("Opening file…", "正在读取文件…") : Phrase("Checking system logs…", "正在查询系统日志…")
    }
    func loadFile(_ url: URL, source: AuditSource) {
        start(true)
        defer { busy = false }
        do {
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard url.isFileURL, values.isRegularFile == true, let size = values.fileSize,
                size <= 4_194_304,
                ["ndjson", "jsonl"].contains(url.pathExtension.lowercased())
            else {
                message = Phrase(
                    "Choose an .ndjson or .jsonl file up to 4 MB.", "请选择不超过 4 MB 的 .ndjson 或 .jsonl 日志文件。")
                return
            }
            let data = try Data(contentsOf: url)
            var parser = ReadPairer(source: source)
            items = Array(data.split(separator: 10).compactMap { parser.ingest(Data($0)) }.suffix(1000))
            message =
                items.isEmpty
                ? Phrase("No matching reads in this file.", "文件中没有可配对的读取事件。")
                : Phrase("File · " + url.lastPathComponent, "文件回看 · " + url.lastPathComponent)
        } catch { message = Phrase("Unable to open the log file.", "无法打开日志文件。") }
    }
    func query(_ source: AuditSource) {
        start(false)
        let id = token
        let job = Process()
        let out = Pipe()
        job.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        job.arguments = [
            "show", "--last", "30m", "--info", "--style", "ndjson", "--predicate", source.predicate,
        ]
        job.standardOutput = out
        job.standardError = FileHandle.nullDevice
        do { try job.run() } catch {
            busy = false
            message = Phrase("Could not start the macOS log query.", "macOS 日志查询无法启动。")
            return
        }
        task = job
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self = self, self.token == id, self.busy else { return }
            self.cancel()
            self.message = Phrase("The log query timed out. Try again.", "系统日志查询超时，请稍后重试。")
        }
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let decoder = StreamDecoder(source)
            var result = [Reading]()
            let stream = out.fileHandleForReading
            while true {
                let chunk = stream.availableData
                if chunk.isEmpty { break }
                result.append(contentsOf: decoder.append(chunk))
                if result.count > 1000 { result.removeFirst(result.count - 1000) }
            }
            job.waitUntilExit()
            let records = result
            let code = job.terminationStatus
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.token == id else { return }
                self.task = nil
                self.busy = false
                guard code == 0 else {
                    self.message = Phrase("The system log query failed (\(code)).", "系统未能返回日志（\(code)）。")
                    return
                }
                self.items = records
                let time = Self.clock()
                self.message =
                    records.isEmpty
                    ? Phrase("No matches. Older events may have expired.", "没有匹配记录，部分日志可能已过期。")
                    : Phrase("Last 30 minutes · " + time, "过去 30 分钟 · " + time)
            }
        }
    }
    private static func clock() -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: Date())
    }
    func selectFile(_ source: AuditSource, language l: Language) -> Bool {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = l("Open", "打开")
        panel.message = l(
            "Open a trusted macOS log (.ndjson or .jsonl, up to 4 MB).",
            "选择可信的 macOS 日志文件（.ndjson 或 .jsonl，最多 4 MB）。")
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        loadFile(url, source: source)
        return true
    }
}
