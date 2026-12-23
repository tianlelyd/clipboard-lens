import AppKit
import Foundation
import SwiftUI

struct AuditSource {
    let imagePath: String
    let board: String
    static let all = AuditSource(imagePath: "", board: "Apple CFPasteboard general")
    var unrestricted: Bool { imagePath.isEmpty }
    var name: String { unrestricted ? "All processes" : (imagePath as NSString).lastPathComponent }
    var predicate: String {
        let category =
            #"subsystem == "com.apple.CFPasteboard" AND (category == "entry" OR category == "exit")"#
        return unrestricted ? category : "process == \"\(name)\" AND " + category
    }
}

enum ContentKind: CaseIterable {
    case text, rich, image, file, url, other
    init(_ flavor: String) {
        let v = flavor.lowercased()
        switch v {
        case "public.file-url", "nsfilenamespboardtype", "com.apple.pasteboard.promised-file-url",
            "com.apple.filepromise":
            self = .file
        case "public.url", "nsurlpboardtype", "public.url-name": self = .url
        case "public.html", "public.rtf", "com.apple.flat-rtfd", "com.apple.rtfd", "nsrtfpboardtype",
            "nshtmlpboardtype", "com.apple.webarchive":
            self = .rich
        case "public.png", "public.jpeg", "public.tiff", "public.heic", "public.heif", "com.compuserve.gif",
            "com.microsoft.bmp", "public.image", "public.jpeg-2000", "org.webmproject.webp", "public.webp",
            "public.svg-image", "nstiffpboardtype":
            self = .image
        case "public.text", "public.plain-text", "public.utf8-plain-text", "public.utf16-plain-text",
            "public.utf16-external-plain-text", "nsstringpboardtype",
            "public.utf8-tab-separated-values-text":
            self = .text
        default: self = .other
        }
    }
}

// Derive ownership from the logged path, never by trusting a recycled PID.
// No file access, launch or URL lookup is needed to parse imported paths.
struct ReaderProcess: Hashable {
    let pid: Int
    let path: String
    var executable: String {
        guard !path.isEmpty else { return "Unknown process" }
        return (path as NSString).lastPathComponent
    }
    var applicationPath: String? {
        guard path.hasPrefix("/"), let range = path.range(of: ".app/") else { return nil }
        return String(path[..<path.index(before: range.upperBound)])
    }
    var application: String { display(.en) }
    func display(_ l: Language) -> String {
        if path.isEmpty { return l("Unknown process", "未知进程") }
        guard let bundle = applicationPath else { return executable }
        switch bundle {
        case "/Library/Input Methods/WeType.app": return l("WeType", "微信输入法")
        case "/Applications/Feishu.app": return l("Feishu", "飞书")
        case "/Applications/Xcode.app" where executable == "DeviceHub": return "Xcode · Device Hub"
        case "/System/Applications/TextEdit.app": return l("TextEdit", "文本编辑")
        case "/System/Library/CoreServices/Finder.app": return l("Finder", "访达")
        case "/System/Applications/Notes.app": return l("Notes", "备忘录")
        case "/System/Applications/Preview.app": return l("Preview", "预览")
        case "/System/Applications/Utilities/Terminal.app": return l("Terminal", "终端")
        default: return ((bundle as NSString).lastPathComponent as NSString).deletingPathExtension
        }
    }
    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return q.isEmpty || String(pid).contains(q) || application.localizedCaseInsensitiveContains(q)
            || display(.zh).localizedCaseInsensitiveContains(q) || path.localizedCaseInsensitiveContains(q)
            || executable.localizedCaseInsensitiveContains(q)
    }
}

struct Reading: Identifiable {
    let id = UUID()
    let process: ReaderProcess
    let thread: Int
    let version: Int
    let bytes: Int
    let time: String
    let day: String
    let cache: CacheState
    let flavor: String
    var isCheck = false
    var pid: Int { process.pid }
    var kind: ContentKind { ContentKind(flavor) }
    func format(_ l: Language) -> String {
        switch flavor.lowercased() {
        case "public.html": return "HTML"
        case "public.rtf": return "RTF"
        case "public.png": return "PNG"
        case "public.jpeg": return "JPEG"
        case "public.tiff": return "TIFF"
        case "public.file-url": return l("File URL", "文件链接")
        case "public.url": return "URL"
        case "com.adobe.pdf": return "PDF"
        default: return kind.title(l)
        }
    }
}
struct Marker {
    let label: String
    let version: Int
    let bytes: Int
    func matches(_ item: Reading) -> Bool {
        item.flavor == "public.utf8-plain-text" && version == item.version && bytes == item.bytes
    }
}

enum Sample {
    case short, long
    func text(_ l: Language) -> String {
        self == .short
            ? l("Blue Bridge!", "蓝桥七号") : l("Blue Bridge, meeting at three today.", "蓝桥七号今天下午三点开会")
    }
    var label: String { self == .short ? "A" : "B" }
}

struct Challenge {
    let minute: Int
    var start: String { Self.clock(minute) }
    var answer: String { Self.clock(minute + 17) }
    private static func clock(_ n: Int) -> String { String(format: "%02d:%02d", n / 60 % 24, n % 60) }
    func text(_ l: Language) -> String {
        l("Today’s meeting starts at \(start).", "会议通知：今天的项目会议定于 \(start) 开始。")
    }
}

private struct LogRow: Decodable {
    let processID, threadID: Int
    let processImagePath: String?
    let category, eventMessage, subsystem, timestamp: String
}
struct ReadPairer {
    private struct Origin: Hashable { let pid, tid: Int }
    private struct Request {
        let date: Date
        let image: String
        let flavor: String
        let version: Int?
        let isCheck: Bool
    }
    private let source: AuditSource
    private let checkPrefix: String?
    private var active = [Origin: Request]()
    private let decoder = JSONDecoder()
    private static let timeParser: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()
    private static let success = try! NSRegularExpression(
        pattern: #"\bresult:\s*0\s+generation:\s*(\d+)\s+data\s*\((\d+) bytes?\)"#)
    private static let generation = try! NSRegularExpression(pattern: #"\bgen(?:eration)?:\s*(\d+)"#)
    init(source: AuditSource, checkBoard: String? = nil) {
        self.source = source
        self.checkPrefix = checkBoard.map { "CopyData('\($0)'" }
    }

    private static func format(_ message: String) -> String {
        guard let sep = message.range(of: "flavor: ", options: .backwards) else { return "" }
        let value = message[sep.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " )'\""))
        guard !value.isEmpty, value.count <= 180, value.rangeOfCharacter(from: .controlCharacters) == nil
        else { return "" }
        return value
    }
    mutating func ingest(_ data: Data) -> Reading? {
        guard let log = try? decoder.decode(LogRow.self, from: data),
            log.subsystem == "com.apple.CFPasteboard", log.processID > 0
        else { return nil }
        let key = Origin(pid: log.processID, tid: log.threadID)
        let prior = active.removeValue(forKey: key)
        let image = log.processImagePath ?? ""
        guard source.unrestricted || image == source.imagePath else { return nil }
        let msg = log.eventMessage
        let entry = log.category == "entry"
        let isCheck = entry && (checkPrefix.map { msg.hasPrefix($0) } ?? false)
        if entry {
            guard isCheck || msg.hasPrefix("CopyData('\(source.board)'") else { return nil }
        } else if log.category != "exit" || prior == nil {
            return nil
        }
        let stamp = String(log.timestamp.prefix(23))
        guard stamp.count == 23, let date = Self.timeParser.date(from: stamp) else { return nil }
        if entry {
            let flavor = Self.format(msg)
            if !source.unrestricted && flavor != "public.utf8-plain-text" { return nil }
            var gen: Int?
            if let hit = Self.generation.firstMatch(in: msg, range: NSRange(msg.startIndex..., in: msg)),
                let range = Range(hit.range(at: 1), in: msg)
            {
                gen = Int(msg[range])
            }
            if active.count >= 2048 {
                active = active.filter { abs(date.timeIntervalSince($0.value.date)) <= 3 }
            }
            if active.count >= 2048, let oldest = active.keys.first { active.removeValue(forKey: oldest) }
            active[key] = Request(date: date, image: image, flavor: flavor, version: gen, isCheck: isCheck)
            return nil
        }
        guard let prior = prior, prior.image == image, (0...3).contains(date.timeIntervalSince(prior.date)),
            let hit = Self.success.firstMatch(in: msg, range: NSRange(msg.startIndex..., in: msg)),
            let g = Range(hit.range(at: 1), in: msg), let b = Range(hit.range(at: 2), in: msg),
            let version = Int(msg[g]), let bytes = Int(msg[b]), bytes > 0,
            prior.version == nil || prior.version == version
        else { return nil }
        let cache: CacheState =
            msg.hasPrefix("(not-in-cache)") ? .fresh : msg.hasPrefix("(cache)") ? .cached : .unknown
        return Reading(
            process: ReaderProcess(pid: log.processID, path: image), thread: log.threadID, version: version,
            bytes: bytes, time: String(stamp.suffix(12)), day: String(stamp.prefix(10)), cache: cache,
            flavor: prior.flavor, isCheck: prior.isCheck)
    }
}
// FileHandle delivers data serially. Decode off the UI thread and publish only matched operations.
final class StreamDecoder {
    private let source: AuditSource
    private let checkBoard: String?
    private var pairer: ReadPairer
    private var buffer = Data()
    init(_ source: AuditSource, checkBoard: String? = nil) {
        self.source = source
        self.checkBoard = checkBoard
        pairer = ReadPairer(source: source, checkBoard: checkBoard)
    }
    func append(_ data: Data) -> [Reading] {
        var result = [Reading]()
        buffer.append(data)
        var pos = buffer.startIndex
        while let n = buffer[pos...].firstIndex(of: 10) {
            if let record = pairer.ingest(buffer[pos..<n]) { result.append(record) }
            pos = buffer.index(after: n)
        }
        if pos != buffer.startIndex { buffer = Data(buffer[pos...]) }
        if buffer.count > 262144 {
            buffer = Data()
            pairer = ReadPairer(source: source, checkBoard: checkBoard)
        }
        return result
    }
}

// Only the system's entry/exit events are permitted. The observer never reads the pasteboard.
@MainActor final class AuditModel: ObservableObject {
    let history = HistoryModel()
    @Published private(set) var running = false
    @Published private(set) var reads = [Reading]()
    @Published private(set) var markers = [Marker]()
    private let defaults: UserDefaults
    @Published var language: Language {
        didSet { defaults.set(language.rawValue, forKey: "interfaceLanguage") }
    }
    @Published var page: Page = .activity { didSet { selected = nil } }
    @Published var selected: UUID?
    @Published var toolsOpen = false
    @Published var blind = false
    @Published var liveFilter = ActivityFilter()
    @Published var historyFilter = ActivityFilter()
    #if LENS_TESTS
        func showcase(_ sample: [Reading], running: Bool) {
            reads = sample
            self.running = running
        }
    #endif
    @Published var scratch = ""
    @Published var challenge: Challenge?
    @Published var revealed = false
    @Published var issue = Phrase()
    @Published var notice = Phrase()
    @Published private(set) var checkStatus: CheckStatus = .idle
    private var check: MonitorCheck?
    @Published var endTime: Date?
    let source: AuditSource
    private let board: NSPasteboard
    private var process: Process?
    private var pipe: Pipe?
    private var session = UUID()
    @Published var durationMinutes = 30
    init(source: AuditSource = .all, board: NSPasteboard = .general, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.language = Language(rawValue: defaults.string(forKey: "interfaceLanguage") ?? "en") ?? .en
        self.source = source
        self.board = board
    }
    var current: Marker? { markers.last }
    var matches: Int { reads.filter { current?.matches($0) == true }.count }
    func label(for r: Reading) -> String? { markers.last(where: { $0.matches(r) })?.label }
    func runCheck() {
        guard running, check == nil else { return }
        let pending = MonitorCheck(id: session)
        check = pending
        checkStatus = .testing
        if page == .history { page = .activity }
        Task { [weak self] in
            let result = await pending.run()
            guard let self, self.check === pending else { return }
            self.check = nil
            self.checkStatus = result
        }
    }
    func dismissCheck() {
        check?.cancel()
        check = nil
        checkStatus = .idle
    }
    private func accept(_ batch: [Reading]) {
        for reading in batch where reading.isCheck { check?.observe(reading) }
        let records = batch.filter { !$0.isCheck }
        guard !records.isEmpty else { return }
        reads = Array((Array(records.reversed()) + reads).prefix(1000))
    }
    func start() {
        guard !running else { return }
        guard source.unrestricted || FileManager.default.isExecutableFile(atPath: source.imagePath) else {
            issue = Phrase("Target application not found.", "未找到目标程序。")
            return
        }
        let job = Process()
        let output = Pipe()
        let token = UUID()
        session = token
        issue = Phrase()
        let decoder = StreamDecoder(source, checkBoard: MonitorCheck.boardName(token))
        job.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        let timeout = durationMinutes > 0 ? ["--timeout", String(durationMinutes * 60)] : []
        job.arguments =
            ["stream"] + timeout + [
                "--level", "info", "--style", "ndjson", "--predicate", source.predicate,
            ]
        job.standardOutput = output
        job.standardError = FileHandle.nullDevice
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let bytes = handle.availableData
            if bytes.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            let batch = decoder.append(bytes)
            if batch.isEmpty { return }
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.session == token else { return }
                self.accept(batch)
            }
        }
        job.terminationHandler = { [weak self] done in
            let code = done.terminationStatus
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.session == token else { return }
                self.stop()
                if code != 0 {
                    self.issue = Phrase(
                        "The system log stream stopped (\(code)). Try starting again.",
                        "系统日志流已退出（\(code)），请重试。")
                } else {
                    self.notice = Phrase(
                        "Session ended. Start again to see new reads.", "本轮已结束，重新开始即可观察新记录。")
                }
            }
        }
        do {
            try job.run()
            process = job
            pipe = output
            running = true
            endTime = durationMinutes > 0 ? Date().addingTimeInterval(Double(durationMinutes * 60)) : nil
            notice = Phrase()
        } catch {
            output.fileHandleForReading.readabilityHandler = nil
            issue = Phrase("Unable to open the macOS log stream.", "无法打开 macOS 日志流。")
        }
    }
    func stop() {
        dismissCheck()
        session = UUID()
        pipe?.fileHandleForReading.readabilityHandler = nil
        if let job = process, job.isRunning { job.terminate() }
        process = nil
        pipe = nil
        running = false
        endTime = nil
    }
    func reset() {
        dismissCheck()
        selected = nil
        liveFilter = ActivityFilter()
        scratch = ""
        markers = []
        reads = []
        challenge = nil
        revealed = false
        notice = Phrase()
    }
    @discardableResult private func place(_ value: String, label: String) -> Bool {
        let version = board.clearContents()
        guard board.setString(value, forType: .string), board.changeCount == version else {
            notice = Phrase("Could not copy the sample. Try again.", "未能写入样本，请重试。")
            return false
        }
        markers.append(Marker(label: label, version: version, bytes: value.utf8.count))
        if markers.count > 100 { markers.removeFirst() }
        notice = Phrase()
        return true
    }
    func copy(_ s: Sample) {
        if place(s.text(language), label: s.label) {
            scratch = ""
            challenge = nil
            revealed = false
        }
    }
    func newChallenge() {
        var n = Int.random(in: 480...1139)
        while n == challenge?.minute { n = Int.random(in: 480...1139) }
        let v = Challenge(minute: n)
        if place(v.text(language), label: "17m") {
            challenge = v
            revealed = false
            scratch = ""
        }
    }
}
