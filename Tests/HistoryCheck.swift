import AppKit
import Foundation
import SwiftUI

@main
struct HistoryCheck {
    static func check(_ condition: Bool, _ message: String) {
        if !condition {
            fputs("FAIL  \(message)\n", stderr)
            exit(1)
        }
        print("PASS  \(message)")
    }
    @MainActor static func main() throws {
        let args = CommandLine.arguments
        if args.count == 3 && args[1] == "reader" {
            let board = NSPasteboard(name: .init(args[2]))
            guard board.string(forType: .string) != nil else { exit(2) }
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        func spin(_ s: Double) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
        let dirs = URL(fileURLWithPath: args[1], isDirectory: true)
        let p = realpath(args[0], nil)!
        defer { free(p) }
        let source = AuditSource(imagePath: String(cString: p), board: "cf-review-" + UUID().uuidString)
        let board = NSPasteboard(name: .init(source.board))
        defer { board.releaseGlobally() }
        let model = AuditModel(source: source, board: board)
        let history = HistoryModel()
        model.start()
        spin(0.6)
        for sample in [Sample.short, Sample.long] {
            model.copy(sample)
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: source.imagePath)
            proc.arguments = ["reader", source.board]
            try proc.run()
            let deadline = Date().addingTimeInterval(4)
            while proc.isRunning && deadline > Date() { spin(0.05) }
            if proc.isRunning {
                proc.terminate()
                model.stop()
                throw CocoaError(.userCancelled)
            }
            spin(0.3)
        }
        let wait = Date().addingTimeInterval(3)
        while model.reads.count < 2 && wait > Date() { spin(0.1) }
        model.stop()
        check(model.reads.map { $0.bytes } == [36, 12], "实时观察仍可读取专用板")
        model.page = .history
        history.query(source)
        let deadline = Date().addingTimeInterval(28)
        while history.busy && deadline > Date() { spin(0.05) }
        print(history.message[.en])
        check(history.items.map { $0.bytes } == [12, 36] && !history.busy, "停流后由 macOS 历史独立读取两条记录")
        check(model.reads.count == 2 && !model.running, "本轮数据不混入历史，也不自动开启采样")
        history.loadFile(dirs.appendingPathComponent("does-not-exist.ndjson"), source: source)
        check(history.items.isEmpty && !history.message[.en].isEmpty, "坏文件不会冒充新结果")
        let events = dirs.appendingPathComponent("synthetic.ndjson")
        defer { try? FileManager.default.removeItem(at: events) }
        let data = try ["entry", "exit"].map { category -> Data in
            var line = try JSONSerialization.data(withJSONObject: [
                "timestamp": "2026-01-01 10:24:20.555555+0000", "processID": 12, "threadID": 8,
                "processImagePath": "/usr/bin/pbpaste", "subsystem": "com.apple.CFPasteboard",
                "category": category,
                "eventMessage": category == "entry"
                    ? "CopyData('Apple CFPasteboard general' (…) gen: 15 item: 3 flavor: 'public.utf8-plain-text')"
                    : "(cache) - result: 0 generation: 15 data (12 bytes) flags: 0",
            ])
            line.append(10)
            return line
        }.reduce(Data(), +)
        try data.write(to: events)
        history.loadFile(events, source: .all)
        check(
            history.items.first?.cache == .cached && history.items.first?.version == 15
                && history.items.first?.day == "2026-01-01", "Imported cache, generation and date")
        check(
            history.fromFile && model.reads.count == 2 && !model.running,
            "History remains separate from streaming")
        history.clear()
        history.loadIfNeeded(.all)
        let original = try Data(contentsOf: events)
        check(
            !history.fromFile && !history.busy && history.items.isEmpty && model.reads.count == 2
                && original == data,
            "Closing history releases the snapshot and keeps its source and live data")
    }
}
