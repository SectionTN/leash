/// One app's part of today's data. A nil app stands for everything the list doesn't name.
public struct DayPart: Equatable, Sendable {
    public var app: AppKey?
    public var bytes: Bytes
    /// The part of today's allowance, where 1 is the whole path.
    public var share: Double
}

/// A part placed on the path, in points from its left edge.
public struct DaySegment: Equatable, Sendable {
    public var app: AppKey?
    public var bytes: Bytes
    public var x: Double
    public var width: Double
}

public enum DayPath {
    /// The parts side by side. Those narrower than `smallest` join the unnamed part in one last segment.
    public static func segments(_ parts: [DayPart], width: Double, smallest: Double) -> [DaySegment] {
        func hasRoom(_ part: DayPart) -> Bool { part.app != nil && part.share * width >= smallest }
        var shown = parts.filter(hasRoom)
        let rest = parts.filter { !hasRoom($0) }
        if !rest.isEmpty {
            shown.append(
                DayPart(
                    app: nil, bytes: rest.reduce(0) { $0.saturatingAdd($1.bytes) },
                    share: rest.reduce(0) { $0 + $1.share }))
        }
        var x = 0.0
        return shown.map { part in
            let segment = DaySegment(app: part.app, bytes: part.bytes, x: x, width: part.share * width)
            x += segment.width
            return segment
        }
    }
}

extension PlanDigest {
    /// The part of the allowance used, 1 at most. A day with no allowance has nothing left.
    var usedShare: Double { used < limit ? Double(used) / Double(limit) : 1 }

    /// Today's data by app, largest first, then the rest. The shares add up to the part of the allowance used, 1 at most.
    public var path: [DayPart] {
        guard used > 0 else { return [] }
        var parts = apps.filter { $0.today > 0 }.map { DayPart(app: $0.app, bytes: $0.today, share: 0) }
        let listed: Bytes = parts.reduce(0) { $0.saturatingAdd($1.bytes) }
        if used > listed { parts.append(DayPart(app: nil, bytes: used - listed, share: 0)) }

        let whole = usedShare
        let counted = Double(max(used, listed))
        var placed = 0.0
        for index in parts.indices.dropLast() {
            parts[index].share = Double(parts[index].bytes) / counted * whole
            placed += parts[index].share
        }
        // The last part takes what is left, so rounding can't move the end of the path.
        parts[parts.count - 1].share = whole - placed
        return parts
    }
}
