import LeashCore
import SwiftUI

/// Where a chart stands in the scene of History: its bars on the ground, with the dates under them.
struct ChartStage: Equatable {
    let width: Double
    let ground: Double
    /// The height of the tallest bar.
    let tallest: Double
    let dog: Double

    init(width: Double, measures: WindowMeasures) {
        self.width = width
        ground = measures.hero - measures.style.band
        tallest = measures.tallestBar
        dog = measures.chartDog
    }

    /// The place of the bars, a slot for each day or hour.
    func row(of count: Int) -> BarRow { BarRow(count: count, width: width, gap: 3, widest: 96) }

    /// The height of the part a pointer can use: the bars, the dog on them and the dates.
    var reach: Double { tallest + DogPainter.height * dog }
}

/// The bars of a chart. They rise from the ground when the chart opens.
struct ChartBars: View, Equatable {
    struct Bar: Equatable {
        enum Kind { case past, marked, toCome }
        let height: Double
        let kind: Kind
    }

    let row: BarRow
    let bars: [Bar]
    let ground: Double
    let rises: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    nonisolated static func == (one: ChartBars, other: ChartBars) -> Bool {
        one.row == other.row && one.bars == other.bars && one.ground == other.ground && one.rises == other.rises
    }

    var body: some View {
        RisingCanvas(count: bars.count, rises: rises) { context, share in
            for (index, bar) in bars.enumerated() where bar.kind != .marked { draw(bar, index, context, share(index)) }
            // A marked bar comes last, since it covers the ones beside it in a long period.
            for (index, bar) in bars.enumerated() where bar.kind == .marked { draw(bar, index, context, share(index)) }
        }
    }

    private func draw(_ bar: Bar, _ index: Int, _ context: GraphicsContext, _ share: Double) {
        let span = row.span(of: index, atLeast: bar.kind == .marked ? 3 : 0)
        // A day without data still shows its place.
        let height = max(2, bar.height) * share
        let width = span.upperBound - span.lowerBound
        let radius = min(7, width / 2, height)
        let shape = Path(
            roundedRect: CGRect(x: span.lowerBound, y: ground - height, width: width, height: height),
            cornerRadii: .init(topLeading: radius, topTrailing: radius))
        // Increase Contrast sets the past days apart from today with an outline, where a bar is wide enough for one.
        let isOutlined = contrast == .increased && bar.kind == .past && width > 6
        let colour: Color =
            switch bar.kind {
            case .past: DayColour.ink.opacity(isOutlined ? 0.35 : 0.56)
            case .marked: DayColour.ink
            case .toCome: .white.opacity(contrast == .increased ? 0.5 : 0.26)
            }
        context.fill(shape, with: .color(colour))
        if isOutlined {
            var inside = context
            inside.clip(to: shape)
            // Half of the line falls outside the bar and is clipped.
            inside.stroke(shape, with: .color(DayColour.ink), lineWidth: 3)
        }
    }
}

/// Draws a chart with the share of its height each part has reached, one part after the other from the left.
struct RisingCanvas: View {
    let count: Int
    let rises: Bool
    let draw: (_ context: GraphicsContext, _ share: (Int) -> Double) -> Void
    @State private var progress = 0.0

    /// How long one bar rises, and how long the last one waits.
    private static let rise = 0.76
    private static let wait = 0.48

    var body: some View {
        Frame(progress: progress, step: min(0.016, Self.wait / Double(max(1, count))), rise: Self.rise, draw: draw)
            .onAppear {
                guard rises else {
                    progress = Self.rise + Self.wait
                    return
                }
                withAnimation(.linear(duration: Self.rise + Self.wait)) { progress = Self.rise + Self.wait }
            }
    }

    private struct Frame: View, Animatable {
        /// Seconds since the chart opened.
        var progress: Double
        let step: Double
        let rise: Double
        let draw: (GraphicsContext, (Int) -> Double) -> Void

        private static let curve = UnitCurve.bezier(
            startControlPoint: UnitPoint(x: 0.22, y: 1), endControlPoint: UnitPoint(x: 0.36, y: 1))

        nonisolated var animatableData: Double {
            get { progress }
            set { progress = newValue }
        }

        var body: some View {
            Canvas { context, _ in
                draw(context) { index in
                    Self.curve.value(at: min(1, max(0, (progress - step * Double(index)) / rise)))
                }
            }
        }
    }
}

/// The dates or the times on the ground, under their bars. One that would touch another stays out.
struct ChartDates: View, Equatable {
    let row: BarRow
    let labels: [ChartLabel]
    let ground: Double
    let mood: DayMood
    @Environment(\.colorSchemeContrast) private var contrast

    nonisolated static func == (one: ChartDates, other: ChartDates) -> Bool {
        one.row == other.row && one.labels == other.labels && one.ground == other.ground && one.mood == other.mood
    }

    var body: some View {
        Canvas { context, size in
            let words = contrast == .increased ? DayColour.ink : DayColour.secondary(mood)
            var taken: [ClosedRange<Double>] = []
            for label in labels {
                let text = context.resolve(
                    Text(label.text).font(.system(size: 12, weight: label.isToday ? .bold : .medium)).monospacedDigit()
                        .foregroundStyle(label.isToday ? DayColour.ink : words))
                let half = text.measure(in: size).width / 2
                let middle = min(size.width - 12 - half, max(16 + half, row.middle(of: label.index)))
                let span = middle - half - 5...middle + half + 5
                guard !taken.contains(where: { $0.overlaps(span) }) else { continue }
                taken.append(span)
                context.draw(text, at: CGPoint(x: middle, y: (ground + size.height) / 2))
            }
        }
        .accessibilityHidden(true)
    }
}

/// A chart as VoiceOver opens it in Chart Details and plays it: a name and its data for each bar.
struct ChartDescriptor: AXChartDescriptorRepresentable {
    let title: String
    let summary: String
    let bars: [(name: String, bytes: Bytes)]

    func makeChartDescriptor() -> AXChartDescriptor {
        let most = Double(max(1, bars.map(\.bytes).max() ?? 1))
        return AXChartDescriptor(
            title: title, summary: summary,
            xAxis: AXCategoricalDataAxisDescriptor(title: title, categoryOrder: bars.map(\.name)),
            yAxis: AXNumericDataAxisDescriptor(title: "Data", range: 0...most, gridlinePositions: []) {
                Wording.current.spoken(Bytes($0))
            },
            series: [
                AXDataSeriesDescriptor(
                    name: title, isContinuous: false,
                    dataPoints: bars.map { AXDataPoint(x: $0.name, y: Double($0.bytes)) })
            ])
    }
}
