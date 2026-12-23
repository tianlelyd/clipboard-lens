import AppKit
import SwiftUI

@main enum InterfaceChecks {
    static func check(_ ok: Bool, _ message: String) {
        if !ok {
            fputs("FAIL \(message)\n", stderr)
            exit(1)
        }
        print("PASS \(message)")
    }
    @MainActor static func main() throws {
        let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let suite = "LensTests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let board = NSPasteboard(name: .init(suite))
        defer { board.releaseGlobally() }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let m = AuditModel(board: board, defaults: defaults)
        check(
            m.language == .en && m.durationMinutes == 30, "Fresh launch defaults to English and 30 minutes")
        let before = board.changeCount
        m.language = .zh
        let reopened = AuditModel(board: board, defaults: defaults)
        check(
            reopened.language == .zh && board.changeCount == before,
            "Language persists without touching the clipboard")
        for language in Language.allCases {
            m.language = language
            m.copy(.short)
            check(
                board.string(forType: .string) == Sample.short.text(language) && m.current?.bytes == 12,
                "Short sample in \(language.rawValue)")
            m.copy(.long)
            check(
                board.string(forType: .string) == Sample.long.text(language) && m.current?.bytes == 36,
                "Long sample in \(language.rawValue)")
            m.newChallenge()
            check(
                !m.revealed && !m.scratch.contains(m.challenge!.answer)
                    && board.string(forType: .string) == m.challenge!.text(language),
                "Private challenge in \(language.rawValue)")
        }
        m.reset()
        m.history.loadFile(dir.appendingPathComponent("no-log.ndjson"), source: .all)
        check(
            m.history.message[.en] != m.history.message[.zh] && !m.history.message[.en].isEmpty,
            "History errors localize")
        let fake = Showcase.reads
        var filter = ActivityFilter()
        check(filter.apply(fake).count == fake.count, "No implicit process filter")
        filter.version = "184"
        filter.query = "textedit"
        check(filter.apply(fake).map { $0.pid } == [721], "Version and process filters intersect")
        filter.version = " #184 "
        check(filter.apply(fake).map { $0.pid } == [721], "The version field accepts its displayed number")
        filter = ActivityFilter(query: " #184 ")
        check(filter.apply(fake).map { $0.pid } == [721, 810], "Quick version lookup")
        filter.kind = .image
        check(filter.apply(fake).isEmpty, "Version lookup respects format")
        check(ActivityFilter(query: "#18").apply(fake).isEmpty, "Version lookup is exact")
        check(ActivityFilter(query: "#").apply(fake).isEmpty, "No accidental matches for a bare hash")
        filter = ActivityFilter()
        filter.kind = .image
        check(filter.apply(fake).count == 1, "Filter by type")
        filter = ActivityFilter()
        filter.pinned = fake[0].process
        check(filter.apply(fake).count == 2, "Exact process selection")
        let grouped = ActivityRow.rows(fake, grouped: true)
        check(
            grouped.first?.count == 2 && grouped.first?.reading.id == fake.first?.id && grouped.count == 5,
            "Group by path and PID, keeping latest read")
        check(
            ReaderProcess(pid: 2, path: "/System/Applications/TextEdit.app/Contents/MacOS/TextEdit")
                .display(.zh) == "文本编辑", "Localized app names")
        check(ReaderProcess(pid: 2, path: "").display(.en) == "Unknown process", "Missing path fallback")
        check(fake[0].format(.en) == "Text" && fake[0].format(.zh) == "纯文本", "Visible format labels")
        func snap(_ name: String, _ width: Int, _ height: Int, _ dark: Bool = false) {
            let view = NSHostingView(rootView: AuditView(model: m))
            view.sizingOptions = []
            view.frame = NSRect(x: 0, y: 0, width: width, height: height)
            let w = NSWindow(
                contentRect: view.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            w.contentView = view
            w.setContentSize(view.frame.size)
            RunLoop.current.run(until: Date().addingTimeInterval(0.35))
            view.layoutSubtreeIfNeeded()
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            try! rep.representation(using: .png, properties: [:])!.write(
                to: dir.appendingPathComponent(name + ".png"))
        }
        m.language = .en
        m.showcase([], running: true)
        snap("empty", 700, 500)
        m.language = .zh
        snap("empty-zh", 680, 480, true)
        m.language = .en
        m.showcase(fake, running: true)
        let ids = m.reads.map { $0.id }
        snap("english", 810, 600)
        m.language = .zh
        check(m.reads.map { $0.id } == ids && m.running, "Language switch preserves live events")
        snap("chinese", 810, 600, true)
        m.page = .processes
        snap("grouped", 680, 480, true)
        m.page = .activity
        m.toolsOpen = true
        m.blind = true
        snap("tools", 680, 480)
        m.toolsOpen = false
        m.selected = fake[0].id
        snap("detail", 680, 480, true)
        m.showcase([], running: false)
        m.reset()
        print("PASS Visual specimens under artifacts/")
    }
}

enum Showcase {
    static var reads: [Reading] {
        let items: [(String, Int, Int, String, Int)] = [
            ("TextEdit", 721, 184, "public.utf8-plain-text", 36),
            ("Finder", 810, 184, "public.utf8-plain-text", 36),
            ("Notes", 923, 183, "public.rtf", 1240),
            ("Preview", 581, 182, "public.png", 246300),
            ("Terminal", 742, 181, "public.utf8-plain-text", 12),
            ("TextEdit", 721, 181, "public.utf8-plain-text", 12),
        ]
        let times = [
            "10:42:36.214", "10:42:35.108", "10:41:22.852", "10:40:16.042", "10:38:12.327", "10:37:54.981",
        ]
        return items.enumerated().map { i, v in
            let prefix =
                v.0 == "Finder"
                ? "/System/Library/CoreServices/"
                : (v.0 == "Terminal" ? "/System/Applications/Utilities/" : "/System/Applications/")
            let path = prefix + v.0 + ".app/Contents/MacOS/" + v.0
            return Reading(
                process: ReaderProcess(pid: v.1, path: path), thread: 100 + i, version: v.2, bytes: v.4,
                time: times[i], day: "2026-01-01", cache: .fresh, flavor: v.3)
        }
    }
}
