import Foundation

struct ActivityFilter: Equatable {
    var query = ""
    var version = ""
    var kind: ContentKind?
    var pinned: ReaderProcess?
    var hasRules: Bool { kind != nil || pinned != nil || !version.isEmpty }
    var active: Bool { hasRules || !query.isEmpty }
    func apply(_ items: [Reading]) -> [Reading] {
        if !active { return items }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let v = version.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.filter { r in
            guard (pinned == nil || r.process == pinned) && (kind == nil || r.kind == kind) else {
                return false
            }
            if !v.isEmpty && v != String(r.version) && v != "#\(r.version)" { return false }
            if q.hasPrefix("#") { return q == "#\(r.version)" }
            return q.isEmpty || r.process.matches(q)
        }
    }
}
struct ActivityRow: Identifiable {
    let reading: Reading
    var count: Int
    var id: UUID { reading.id }
    static func rows(_ items: [Reading], grouped: Bool) -> [Self] {
        guard grouped else { return items.map { Self(reading: $0, count: 1) } }
        var result = [Self]()
        var indices = [ReaderProcess: Int]()
        for r in items {
            if let index = indices[r.process] {
                result[index].count += 1
            } else {
                indices[r.process] = result.count
                result.append(Self(reading: r, count: 1))
            }
        }
        return result
    }
}
