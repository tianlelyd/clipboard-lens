import AppKit
import Foundation

enum CheckStatus: Equatable {
    case idle, testing
    case passed(Int)
    case unconfirmed, failed

    func message(_ l: Language) -> String {
        switch self {
        case .idle: return ""
        case .testing: return l("Checking the live stream on a separate test board…", "正在用独立测试板检查实时监听…")
        case .passed(let pid):
            return l(
                "Test read verified · PID \(pid). Your clipboard was unchanged.",
                "已确认测试读取 · PID \(pid)。自检未改动你的剪贴板。")
        case .unconfirmed:
            return l(
                "Test read completed, but no matching log appeared. macOS may omit events.",
                "测试读取已完成，但未找到匹配日志。macOS 可能省略部分事件。")
        case .failed:
            return l("The test reader could not finish. Try again.", "测试进程未能完成读取，请重试。")
        }
    }
}

struct CheckProof {
    let pid: Int
    let version: Int
    let bytes: Int
    func matches(_ r: Reading) -> Bool {
        r.isCheck && r.pid == pid && r.version == version && r.bytes == bytes
            && r.flavor == "public.utf8-plain-text"
    }
    func result(exitCode: Int32, observed: Bool) -> CheckStatus {
        guard exitCode == 0 else { return .failed }
        return observed ? .passed(pid) : .unconfirmed
    }
}

/// The reader starts before AppKit creates a window. It can address only our private test namespace.
@MainActor final class MonitorCheck {
    private static let flag = "--read-lens-check"
    private static let sample = "Clipboard Lens"
    static func boardName(_ id: UUID) -> String { "lens-check-" + id.uuidString }

    static func runReaderIfRequested() {
        let args = CommandLine.arguments
        guard args.dropFirst().first == flag else { return }
        guard args.count == 3, let id = UUID(uuidString: args[2]) else { exit(2) }
        let board = NSPasteboard(name: .init(boardName(id)))
        exit(board.data(forType: .string) == Data(sample.utf8) ? 0 : 1)
    }

    private let id: UUID
    private var board: NSPasteboard?
    private let child = Process()
    private var proof: CheckProof?
    private var observed = false
    private var cancelled = false

    init(id: UUID) { self.id = id }
    func observe(_ reading: Reading) {
        if proof?.matches(reading) == true { observed = true }
    }
    func cancel() {
        cancelled = true
        if child.isRunning { child.terminate() }
        board?.releaseGlobally()
        board = nil
    }
    func run() async -> CheckStatus {
        defer { cancel() }
        // A check can be requested immediately after starting the system log stream.
        try? await Task.sleep(for: .milliseconds(400))
        guard !cancelled, let executable = Bundle.main.executableURL else { return .failed }
        let target = NSPasteboard(name: .init(Self.boardName(id)))
        board = target
        let version = target.clearContents()
        guard target.setString(Self.sample, forType: .string), target.changeCount == version else {
            return .failed
        }
        child.executableURL = executable
        child.arguments = [Self.flag, id.uuidString]
        child.standardInput = FileHandle.nullDevice
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        do { try child.run() } catch { return .failed }
        let expected = CheckProof(
            pid: Int(child.processIdentifier), version: version, bytes: Self.sample.utf8.count)
        proof = expected
        // The log pair and child exit may arrive in either order.
        let deadline = ContinuousClock.now + .seconds(5)
        while !cancelled && ContinuousClock.now < deadline {
            if !child.isRunning && (child.terminationStatus != 0 || observed) { break }
            try? await Task.sleep(for: .milliseconds(80))
        }
        guard !cancelled, !child.isRunning, child.terminationReason == .exit else { return .failed }
        return expected.result(exitCode: child.terminationStatus, observed: observed)
    }
}
