import AppKit
import Foundation
import SwiftUI

@main
enum Acceptance {
    static func require(_ passed: @autoclosure () -> Bool, _ why: String) {
        if !passed() {
            fputs("FAILED  \(why)\n", stderr)
            exit(1)
        }
    }

    static func row(
        _ m: String, _ cat: String = "entry", pid: Int = 831, tid: Int = 7, offset: Int = 0,
        path: String = "/Applications/Reader.app/Contents/MacOS/Reader"
    ) -> Data {
        try! JSONSerialization.data(withJSONObject: [
            "timestamp": "2026-01-01 20:42:" + String(format: "%02d.123456-0800", 32 + offset),
            "subsystem": "com.apple.CFPasteboard", "processID": pid, "threadID": tid,
            "category": cat, "processImagePath": path, "eventMessage": m,
        ])
    }

    static func contracts() {
        let ok = "(not-in-cache) - result: 0 generation: 195 data (12 bytes) flags: 0"
        let open =
            "CopyData('Apple CFPasteboard general' (<CFUUID 0x12> XYZ) generation: 195 item: 1 flavor: public.utf8-plain-text)"
        var p = ReadPairer(
            source: AuditSource(
                imagePath: "/Applications/Reader.app/Contents/MacOS/Reader", board: AuditSource.all.board))
        let invalid =
            ["GetDataFlags", "SetData", "_SetData", "CopyItemsAndFlavors"].map {
                open.replacingOccurrences(of: "CopyData", with: $0)
            } + [
                open.replacingOccurrences(
                    of: "Apple CFPasteboard general", with: "AppleKeyboardLayoutOverridePasteboard"),
                open.replacingOccurrences(of: "public.utf8-plain-text", with: "public.png"),
            ]
        for m in invalid {
            require(p.ingest(row(m)) == nil && p.ingest(row(ok, "exit")) == nil, "非正文读取")
        }
        require(p.ingest(row(open, path: "/tmp/Reader")) == nil && p.ingest(row(ok, "exit")) == nil, "进程路径")
        _ = p.ingest(row(open))
        require(
            p.ingest(row(ok, "exit", pid: 832)) == nil && p.ingest(row(ok, "exit", tid: 8)) == nil, "进程与线程")
        let a = p.ingest(row(ok, "exit"))
        require(
            a?.bytes == 12 && a?.version == 195 && a?.pid == 831 && a?.time == "20:42:32.123", "成功的纯文本读取")
        require(p.ingest(row(ok, "exit")) == nil, "同一出口去重")
        for invalidExit in [
            ok.replacingOccurrences(of: "result: 0", with: "result: -8"),
            ok.replacingOccurrences(of: "12 bytes", with: "0 bytes"), "null data",
            "result: 0 generation: 195 data",
        ] {
            _ = p.ingest(row(open))
            require(p.ingest(row(invalidExit, "exit")) == nil, "拒绝失败、截断或空值")
        }
        _ = p.ingest(row(open))
        _ = p.ingest(row(invalid[0]))
        require(p.ingest(row(ok, "exit")) == nil, "插入其他操作")
        for offset in [-2, 8] {
            _ = p.ingest(row(open))
            require(p.ingest(row(ok, "exit", offset: offset)) == nil, "过期或乱序")
        }
        require(p.ingest(Data("{".utf8)) == nil, "忽略损坏日志")
        require(
            Sample.short.text(.en).utf8.count == 12 && Sample.long.text(.en).utf8.count == 36, "可辨别的中性文本")
        require(Marker(label: "短句", version: 195, bytes: 12).matches(a!), "相同证据")
        require(
            !Marker(label: "短句", version: 194, bytes: 12).matches(a!)
                && !Marker(label: "短句", version: 195, bytes: 36).matches(a!), "版号与长度必须都匹配")
        require(
            Challenge(minute: 8 * 60 + 52).answer == "09:09"
                && Challenge(minute: 17 * 60 + 59).answer == "18:16", "盲测进位")
        print("PASS  事件归因、过滤、时序、双条件样本匹配和盲测计算")
    }

    @MainActor static func main() {
        let args = CommandLine.arguments
        if args.count == 3 && args[1] == "read" {
            let pb = NSPasteboard(name: .init(args[2]))
            let s = pb.string(forType: .string)
            require(s?.utf8.count == 12 || s?.utf8.count == 36, "测试子进程仅访问命名测试板")
            return
        }
        if !args.contains("--e2e-only") { contracts() }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let directory = URL(fileURLWithPath: args[1], isDirectory: true)
        guard let canonical = realpath(args[0], nil) else { fatalError("找不到测试二进制") }
        defer { free(canonical) }
        let source = AuditSource(
            imagePath: String(cString: canonical), board: "cf-lab-" + UUID().uuidString)
        let board = NSPasteboard(name: NSPasteboard.Name(source.board))
        defer { board.releaseGlobally() }
        let vm = AuditModel(source: source, board: board)
        let view = NSHostingView(rootView: AuditView(model: vm))
        view.sizingOptions = []
        view.frame = NSRect(x: 0, y: 0, width: 800, height: 660)
        let w = NSWindow(
            contentRect: view.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.contentView = view
        w.setContentSize(NSSize(width: 800, height: 660))
        func spin(_ interval: Double) { RunLoop.current.run(until: Date().addingTimeInterval(interval)) }
        func snap(_ name: String) {
            spin(0.35)
            view.layoutSubtreeIfNeeded()
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
                fatalError("无法生成界面图片")
            }
            view.cacheDisplay(in: view.bounds, to: rep)
            try! rep.representation(using: .png, properties: [:])!.write(
                to: directory.appendingPathComponent(name + ".png"))
        }
        vm.start()
        spin(1.2)
        defer { vm.stop() }
        require(vm.running, "系统日志流启动失败")
        snap("monitor")
        for i in 0..<2 {
            vm.copy(i == 0 ? .short : .long)
            spin(0.16)
            let helper = Process()
            helper.executableURL = URL(fileURLWithPath: source.imagePath)
            helper.arguments = ["read", source.board]
            try! helper.run()
            let until = Date().addingTimeInterval(4)
            while helper.isRunning && Date() < until { spin(0.05) }
            if helper.isRunning {
                helper.terminate()
                fatalError("读取子进程超时")
            }
            require(helper.terminationStatus == 0, "测试样本读取")
            let limit = Date().addingTimeInterval(3)
            while vm.reads.count < i + 1 && Date() < limit { spin(0.08) }
            if vm.reads.count != i + 1 {
                vm.stop()
                spin(0.15)
            }
            require(vm.reads.count == i + 1, "真实日志中应出现第 \(i+1) 次成功读取")
            let r = vm.reads.first!
            require(
                r.bytes == (i == 0 ? 12 : 36) && r.pid == Int(helper.processIdentifier), "真机版号、字节数和 PID")
            require(vm.label(for: r) != nil, "当前系统的粘贴板 changeCount 与 generation 相符")
            print("PASS  专用测试板 \(r.time) PID \(r.pid) 版本 \(r.version) 读取 \(r.bytes) 字节")
        }
        snap("isolated")
        vm.toolsOpen = true
        vm.blind = true
        vm.newChallenge()
        require(
            !vm.revealed && vm.challenge != nil && !vm.scratch.contains(vm.challenge!.answer), "未泄露盲测答案")
        snap("blind")
        vm.revealed = true
        snap("reveal")
        vm.newChallenge()
        require(!vm.revealed, "新题重新隐藏")
        vm.stop()
        spin(0.4)
        require(!vm.running, "停止")
        vm.start()
        spin(0.45)
        require(vm.running, "可重启")
        vm.stop()
        spin(0.4)
        vm.reset()
        require(vm.reads.isEmpty && vm.challenge == nil && vm.scratch.isEmpty, "清除当前会话")
        print("PASS  GUI、盲测、清空与进程回收")
    }
}
