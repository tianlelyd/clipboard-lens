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
        let v = version.trimmingCharacters(in: .whitespaces)
        return items.filter { r in
            (pinned == nil || r.process == pinned) && (kind == nil || r.kind == kind)
                && (v.isEmpty || String(r.version) == v) && (query.isEmpty || r.process.matches(query))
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
