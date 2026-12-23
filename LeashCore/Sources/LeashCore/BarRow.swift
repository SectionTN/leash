/// Where the bars of a chart stand: a slot for each one, with the bar in its middle.
public struct BarRow: Equatable, Sendable {
    public let count: Int
    public let width: Double
    private let gap: Double
    private let widest: Double

    public init(count: Int, width: Double, gap: Double, widest: Double) {
        self.count = max(1, count)
        self.width = width
        self.gap = gap
        self.widest = widest
    }

    /// From one bar to the next.
    public var slot: Double { width / Double(count) }
    /// The gaps shrink with the slots, so a year still shows its bars.
    public var bar: Double { min(widest, slot - min(gap, slot * 0.3)) }

    public func middle(of index: Int) -> Double { (Double(index) + 0.5) * slot }

    /// The two edges of a bar. A bar that marks a day takes `atLeast` when the others are too thin to see.
    public func span(of index: Int, atLeast: Double = 0) -> ClosedRange<Double> {
        let bar = min(width, max(bar, atLeast))
        let start = min(width - bar, max(0, middle(of: index) - bar / 2))
        return start...start + bar
    }

    /// The bar whose slot holds `x`, or the nearest one past an end.
    public func index(at x: Double) -> Int { min(count - 1, max(0, Int((x / slot).rounded(.down)))) }
}
