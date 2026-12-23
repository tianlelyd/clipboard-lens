import AppKit
import Foundation
import SwiftUI

@main struct MultiCheck {
    static func verify(_ ok: Bool, _ title: String) {
        guard ok else {
            fputs("FAIL  " + title + "\n", stderr)
            exit(1)
        }
        print("PASS  " + title)
    }
    static func fixture(
        _ msg: String, _ category: String = "entry",
        _ image: String =
            "/Applications/Raycast.app/Contents/XPCServices/Raycast Pasteboard.xpc/Contents/MacOS/com.raycast.macos.Pasteboard",
        _ pid: Int = 911, _ thread: Int = 11
    ) -> Data {
        try! JSONSerialization.data(withJSONObject: [
            "timestamp": "2026-01-01 23:00:05.777050-0800", "processImagePath": image, "processID": pid,
            "threadID": thread, "subsystem": "com.apple.CFPasteboard", "category": category,
            "eventMessage": msg,
        ])
    }
    static func contracts() {
        let enter = "CopyData('Apple CFPasteboard general' (…) gen: 48 item: 91 flavor: 'public.png')"
        let exit = "(cache) - result: 0 generation: 48 data (12 bytes) flags: 20000000"
        let cli = "/usr/bin/pbpaste"
        let text = enter.replacingOccurrences(of: "public.png", with: "public.utf8-plain-text")
        var p = ReadPairer(source: .all)
        verify(!AuditSource.all.predicate.contains("process =="), "默认不按进程限制")
        _ = p.ingest(fixture(enter))
        _ = p.ingest(fixture(text, "entry", cli, 912))
        let png = p.ingest(fixture(exit, "exit"))
        let txt = p.ingest(fixture(exit, "exit", cli, 912))
        verify(
            png?.process.application == "Raycast"
                && png?.process.executable == "com.raycast.macos.Pasteboard" && png?.flavor == "public.png"
                && png?.kind == .image, "服务归属及原始格式")
        verify(
            txt?.process.executable == "pbpaste" && txt?.process.path == cli && txt?.kind == .text
                && txt?.pid == 912, "交错 PID 和无应用包的命令行进程")
        verify(
            png!.process.matches("rayCAST") && png!.process.matches("911")
                && png!.process.matches("xpcservices") && png!.process.matches("macos.Pasteboard")
                && !png!.process.matches("912"), "名称、路径和 PID 搜索")
        let marker = Marker(label: "A", version: 48, bytes: 12)
        verify(!marker.matches(png!) && marker.matches(txt!), "图片不会误命中纯文本样本")
        for (s, k) in [
            ("public.html", ContentKind.rich), ("public.file-url", .file), ("com.example.Custom", .other),
        ] {
            _ = p.ingest(fixture(enter.replacingOccurrences(of: "public.png", with: s)))
            verify(p.ingest(fixture(exit, "exit"))?.kind == k, "分类 " + s)
        }
        _ = p.ingest(fixture(enter))
        verify(p.ingest(fixture(exit, "exit", cli)) == nil, "同 PID 的路径发生变化")
        _ = p.ingest(fixture(enter))
        verify(p.ingest(fixture(exit.replacingOccurrences(of: "48", with: "49"), "exit")) == nil, "版本发生变化")
        for msg in [
            enter.replacingOccurrences(of: "CopyData", with: "GetDataFlags"),
            enter.replacingOccurrences(of: "general", with: "general.private"),
            enter.replacingOccurrences(of: "CopyData", with: "SetData"),
        ] {
            _ = p.ingest(fixture(msg))
            verify(p.ingest(fixture(exit, "exit")) == nil, "非读取入口或非目标剪贴板")
        }
        _ = p.ingest(fixture(text, "entry", "", 913))
        verify(p.ingest(fixture(exit, "exit", "", 913))?.pid == 913, "路径缺失保留 PID")
    }

    @MainActor static func main() throws {
        let args = CommandLine.arguments
        if args.count == 4 && args[1] == "reader" {
            let pb = NSPasteboard(name: .init(args[2]))
            if args[3] == "query" {
                _ = pb.types
                return
            }
            guard let d = pb.data(forType: .init(args[3])), !d.isEmpty else { exit(2) }
            return
        }
        contracts()
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let dir = URL(fileURLWithPath: args[1], isDirectory: true)
        let boardName = "cf-process-" + UUID().uuidString
        let board = NSPasteboard(name: .init(boardName))
        defer { board.releaseGlobally() }
        let source = AuditSource(imagePath: "", board: boardName)
        let m = AuditModel(source: source, board: board)
        let root = URL(fileURLWithPath: args[0]).deletingLastPathComponent()
        func spin(_ t: Double) { RunLoop.current.run(until: Date().addingTimeInterval(t)) }
        func read(_ name: String, _ type: String) throws -> Int {
            let child = Process()
            child.executableURL = root.appendingPathComponent(name)
            child.arguments = ["reader", boardName, type]
            try child.run()
            let until = Date().addingTimeInterval(5)
            while child.isRunning && Date() < until { spin(0.04) }
            if child.isRunning {
                child.terminate()
                m.stop()
                throw CocoaError(.userCancelled)
            }
            if child.terminationStatus != 0 {
                m.stop()
                throw CocoaError(.fileReadUnknown)
            }
            return Int(child.processIdentifier)
        }
        func snap(_ model: AuditModel, _ name: String, _ width: Int, _ height: Int) {
            let view = NSHostingView(rootView: AuditView(model: model))
            view.sizingOptions = []
            view.frame = NSRect(x: 0, y: 0, width: width, height: height)
            let w = NSWindow(
                contentRect: view.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.contentView = view
            w.setContentSize(view.frame.size)
            spin(0.4)
            view.layoutSubtreeIfNeeded()
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            try! rep.representation(using: .png, properties: [:])!.write(
                to: dir.appendingPathComponent(name + ".png"))
        }
        m.start()
        spin(0.9)
        m.copy(.short)
        let q = try read("ReaderOne", "query")
        let a = try read("ReaderOne", "public.utf8-plain-text")
        let html = Data("<i>example</i>".utf8)
        board.clearContents()
        _ = board.setData(html, forType: .html)
        let b = try read("ReaderTwo", "public.html")
        let png = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            .representation(using: .png, properties: [:])!
        board.clearContents()
        _ = board.setData(png, forType: .png)
        let c = try read("ReaderOne", "public.png")
        board.clearContents()
        _ = board.setData(Data("file:///tmp/neutral-example.txt".utf8), forType: .fileURL)
        let d = try read("ReaderTwo", "public.file-url")
        let end = Date().addingTimeInterval(5)
        while m.reads.count < 4 && Date() < end { spin(0.05) }
        spin(0.25)
        m.stop()
        for r in m.reads { print(r.time, r.process.executable, r.pid, r.flavor, r.bytes) }
        verify(
            m.reads.map { $0.pid } == [d, c, b, a] && !m.reads.contains { $0.pid == q }, "真实读取进程和只查格式的进程")
        verify(
            m.reads.map { $0.process.executable } == ["ReaderTwo", "ReaderOne", "ReaderTwo", "ReaderOne"],
            "两个不同可执行文件的路径")
        verify(
            m.reads.map { $0.kind } == [.file, .image, .rich, .text] && m.reads[1].bytes == png.count
                && m.reads[2].bytes == html.count && m.matches == 1, "真实文件链接、PNG、HTML、文本及匹配")
        snap(m, "processes", 780, 690)
        m.history.query(source)
        let limit = Date().addingTimeInterval(35)
        while m.history.busy && Date() < limit { spin(0.1) }
        print(m.history.message[.en])
        verify(m.history.items.map { $0.pid } == [a, b, c, d] && !m.running, "跨进程历史与实时独立")
        m.reset()
        verify(m.reads.isEmpty && !m.history.items.isEmpty, "清空实时不影响历史")
    }
}
