import Foundation

enum Language: String, CaseIterable {
    case en
    case zh = "zh-Hans"
    func callAsFunction(_ english: String, _ chinese: String) -> String { self == .en ? english : chinese }
    var locale: Locale { Locale(identifier: rawValue) }
    var title: String { self("English", "简体中文") }
    func reads(_ count: Int) -> String {
        self("\(count) " + (count == 1 ? "read" : "reads"), "\(count) 次读取")
    }
    func processes(_ count: Int) -> String {
        self("\(count) " + (count == 1 ? "process" : "processes"), "\(count) 个进程")
    }
    func duration(_ minutes: Int) -> String {
        if minutes == 0 { return self("Until stopped", "直到手动停止") }
        if minutes == 60 { return self("1 hour", "1 小时") }
        return self("\(minutes) minutes", "\(minutes) 分钟")
    }
    func size(_ bytes: Int) -> String {
        guard bytes >= 1000 else { return "\(bytes) B" }
        let power = min(4, Int(log10(Double(bytes)) / 3))
        let v = Double(bytes) / pow(1000, Double(power))
        return String(
            format: v < 10 ? "%.1f %@" : "%.0f %@", locale: Locale(identifier: "en_US_POSIX"), v,
            ["B", "KB", "MB", "GB", "TB"][power])
    }
}
struct Phrase {
    private let en: String
    private let zh: String
    init(_ en: String = "", _ zh: String = "") {
        self.en = en
        self.zh = zh
    }
    subscript(_ language: Language) -> String { language(en, zh) }
    var isEmpty: Bool { en.isEmpty }
}

enum Page: CaseIterable {
    case activity, processes, history
    func title(_ l: Language) -> String {
        switch self {
        case .activity: return l("Activity", "实时记录")
        case .processes: return l("Processes", "按进程")
        case .history: return l("History", "历史回看")
        }
    }
}
enum CacheState {
    case fresh, cached, unknown
    func title(_ l: Language) -> String {
        switch self {
        case .fresh: return l("Not cached", "未命中缓存")
        case .cached: return l("Cached", "命中缓存")
        case .unknown: return l("Unknown", "未知")
        }
    }
}
extension ContentKind {
    func title(_ l: Language) -> String {
        switch self {
        case .text: return l("Text", "纯文本")
        case .rich: return l("Rich text", "富文本")
        case .image: return l("Image", "图片")
        case .file: return l("File", "文件")
        case .url: return l("URL", "网址")
        case .other: return l("Other", "其他")
        }
    }
    var symbol: String {
        switch self {
        case .text: return "text.alignleft"
        case .rich: return "doc.richtext"
        case .image: return "photo"
        case .file: return "doc"
        case .url: return "link"
        case .other: return "square.dashed"
        }
    }
}
