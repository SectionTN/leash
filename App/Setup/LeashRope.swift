import SwiftUI

/// The leash of the welcome as one rope: out of the meter, through the word "leash" and on to the dog's collar.
struct LeashRope {
    /// A part of the rope that passes over the parts before it.
    struct Piece {
        let line: Path
        /// The middle of the part, where the ones under it are cut so the letters read.
        let gap: Path
        let length: Double
        /// From the start of the part to its gap.
        let lead: Double
        let gapLength: Double
    }

    let pieces: [Piece]
    let width: Double
    private let length: Double

    /// `room` holds the word from left to right. Without a collar to tie it to, the rope ends with the word.
    init(from knot: CGPoint, to collar: CGPoint?, room: ClosedRange<Double>, ground: Double) {
        let scale = (room.upperBound - room.lowerBound) / 718
        let baseline = ground - 10 * scale
        let word = Self.word.map {
            CGPoint(x: room.lowerBound + ($0.x - Self.word[0].x) * scale, y: baseline + $0.y * scale)
        }
        func moved(_ point: CGPoint, _ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: point.x + x * scale, y: point.y + y * scale)
        }
        let first = word[0]
        let last = word[word.count - 1]
        let start = Self.curve(
            knot, moved(CGPoint(x: knot.x, y: baseline), 14, 8), moved(CGPoint(x: first.x, y: baseline), -60, 2),
            first, steps: 24
        ).dropLast()
        // The rope lies on the ground on its way to the dog.
        let end =
            collar.map {
                Self.curve(
                    last, moved(last, 50, -14), moved(CGPoint(x: $0.x, y: baseline), -74, 60), $0, steps: 30
                ).dropFirst().map { CGPoint(x: $0.x, y: min($0.y, baseline)) }
            } ?? []
        let rope = start + word + end
        let cuts = [0] + Self.crossings.map { $0 + start.count } + [rope.count - 1]
        pieces = zip(cuts, cuts.dropFirst()).map { from, to in
            let line = Array(rope[max(0, from - 1)...to])
            let gap = Array(rope[(from + 7)...(to - 3)])
            return Piece(
                line: Self.path(line), gap: Self.path(gap), length: Self.length(line),
                lead: Self.length(Array(line.prefix(9))), gapLength: Self.length(gap))
        }
        width = 20 * scale
        length = pieces.reduce(0) { $0 + $1.length }
    }

    /// Each piece as far as it is out, when `drawn` of the whole rope is, from 0 to 1.
    func parts(drawn: Double) -> [(line: Path, gap: Path)] {
        var out = length * drawn
        return pieces.prefix { _ in out > 0 }.map { piece in
            defer { out -= piece.length }
            func share(_ length: Double, of whole: Double) -> Double { min(1, max(0, length / whole)) }
            return (
                piece.line.trimmedPath(from: 0, to: share(out, of: piece.length)),
                piece.gap.trimmedPath(from: 0, to: share(out - piece.lead, of: piece.gapLength))
            )
        }
    }

    private static func length(_ points: [CGPoint]) -> Double {
        zip(points, points.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    }

    /// A smooth line past the points.
    private static func path(_ points: [CGPoint]) -> Path {
        Path { path in
            path.move(to: points[0])
            for (point, next) in zip(points.dropFirst(), points.dropFirst(2)) {
                path.addQuadCurve(to: CGPoint(x: (point.x + next.x) / 2, y: (point.y + next.y) / 2), control: point)
            }
            path.addLine(to: points[points.count - 1])
        }
    }

    /// Points along one cubic curve, both ends included.
    private static func curve(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, steps: Int) -> [CGPoint] {
        (0...steps).map { step in
            let t = Double(step) / Double(steps)
            let u = 1 - t
            let (wa, wb, wc, wd) = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
            return CGPoint(x: a.x * wa + b.x * wb + c.x * wc + d.x * wd, y: a.y * wa + b.y * wb + c.y * wc + d.y * wd)
        }
    }

    /// Where the rope passes over itself, as indexes into `word`.
    private static let crossings = [30, 66, 96, 129, 147, 198]

    /// The middle of the rope through the word, 718 wide, with its baseline at 0.
    private static let word: [CGPoint] = points.map { CGPoint(x: $0.0, y: $0.1) }
    private static let points: [(Double, Double)] = [
        (-20.49, -2.91), (-10.28, -6.58), (-0.55, -11.36), (8.68, -17.06), (17.39, -23.52), (25.56, -30.66),
        (33.19, -38.37), (40.33, -46.54), (47.06, -55.05), (53.49, -63.79), (59.7, -72.69), (65.75, -81.7),
        (71.68, -90.78), (77.48, -99.96), (83.13, -109.22), (88.61, -118.58), (93.91, -128.05),
        (99.01, -137.63), (103.92, -147.3), (108.64, -157.07), (113.17, -166.93), (117.43, -176.91),
        (121.16, -187.1), (123.92, -197.59), (125.05, -208.36), (123.64, -219.08), (118.46, -228.48),
        (108.63, -232.03), (98.81, -227.76), (90.99, -220.28), (84.63, -211.5), (79.38, -202.01),
        (75.04, -192.07), (71.39, -181.85), (68.21, -171.48), (65.31, -161.02), (62.57, -150.53),
        (59.92, -140), (57.38, -129.45), (54.99, -118.87), (52.8, -108.24), (50.89, -97.56),
        (49.32, -86.83), (48.11, -76.04), (47.31, -65.22), (46.94, -54.38), (47.19, -43.53), (48.5, -32.77),
        (51.55, -22.38), (57.13, -13.12), (65.38, -6.16), (75.55, -2.58), (86.33, -2.89), (96.55, -6.46),
        (105.93, -11.89), (114.75, -18.2), (123.3, -24.88), (131.7, -31.75), (139.96, -38.79),
        (148.04, -46.03), (155.9, -53.51), (163.43, -61.32), (170.37, -69.66), (175.99, -78.91),
        (178.67, -89.34), (175.53, -99.48), (165.97, -103.85), (155.54, -101.33), (146.56, -95.31),
        (139.14, -87.41), (133.14, -78.38), (128.5, -68.59), (125.18, -58.27), (123.27, -47.59),
        (122.95, -36.76), (124.62, -26.06), (128.84, -16.11), (135.84, -7.87), (145.07, -2.26),
        (155.6, 0.13), (166.37, -0.81), (176.6, -4.35), (186.03, -9.69), (194.71, -16.19), (202.67, -23.56),
        (209.94, -31.62), (216.65, -40.14), (223.04, -48.9), (229.37, -57.72), (235.82, -66.45),
        (242.55, -74.95), (249.8, -83.03), (257.79, -90.36), (266.67, -96.58), (276.42, -101.31),
        (286.87, -104.15), (297.68, -104.78), (308.46, -103.58), (302.8, -106.05), (291.99, -106.7),
        (281.31, -104.95), (271.18, -101.11), (261.8, -95.68), (253.26, -89), (245.62, -81.3),
        (238.94, -72.76), (233.33, -63.48), (228.98, -53.55), (226.1, -43.1), (225.04, -32.32),
        (226.58, -21.62), (231.38, -11.96), (239.51, -4.9), (249.84, -1.93), (260.52, -3.44),
        (270.23, -8.22), (278.86, -14.77), (286.63, -22.34), (293.68, -30.58), (300.08, -39.34),
        (305.89, -48.5), (311.3, -57.91), (316.67, -67.34), (323.32, -75.69), (324.36, -65.66),
        (323.07, -54.89), (322.15, -44.08), (322.15, -33.23), (323.76, -22.52), (328.2, -12.7),
        (336.53, -5.96), (347.12, -4.12), (357.67, -6.42), (367.27, -11.43), (375.85, -18.05),
        (383.68, -25.56), (391.03, -33.55), (398.05, -41.82), (404.81, -50.31), (411.32, -58.99),
        (417.59, -67.84), (423.65, -76.84), (429.56, -85.94), (435.38, -95.1), (441.41, -104.12),
        (448.83, -111.93), (457.13, -107.48), (461.52, -97.56), (465.88, -87.62), (470.44, -77.78),
        (474.42, -67.69), (476.86, -57.13), (477.24, -46.31), (475.53, -35.61), (471.75, -25.46),
        (465.89, -16.36), (458.21, -8.72), (449.17, -2.75), (439.21, 1.5), (428.66, 3.98), (417.84, 4.53),
        (407.13, 2.91), (397.1, -1.12), (389.03, -8.27), (385.59, -18.39), (388.41, -28.68),
        (396.7, -35.38), (407.38, -36.75), (418.06, -34.96), (428.5, -31.98), (438.8, -28.59),
        (449.1, -25.16), (459.53, -22.18), (470.22, -20.39), (481.04, -20.61), (491.57, -23.17),
        (501.41, -27.7), (510.5, -33.62), (518.92, -40.45), (526.83, -47.88), (534.29, -55.76),
        (541.33, -64.01), (547.93, -72.62), (554.11, -81.54), (559.9, -90.71), (565.4, -100.07),
        (570.67, -109.55), (575.8, -119.11), (580.87, -128.71), (585.89, -138.33), (590.85, -147.98),
        (595.68, -157.69), (600.25, -167.54), (604.35, -177.58), (607.7, -187.9), (609.9, -198.51),
        (610.44, -209.33), (608.76, -220.02), (603.26, -229.19), (593.06, -230.7), (584.06, -224.8),
        (576.89, -216.67), (570.93, -207.61), (565.91, -197.99), (561.65, -188.02), (557.94, -177.83),
        (554.59, -167.5), (551.44, -157.12), (548.38, -146.71), (545.36, -136.29), (542.4, -125.85),
        (539.53, -115.39), (536.75, -104.9), (534.05, -94.39), (531.42, -83.86), (528.84, -73.32),
        (526.28, -62.77), (523.74, -52.22), (521.23, -41.67), (518.77, -31.1), (516.41, -20.51),
        (515.44, -12.02), (519.05, -22.25), (522.72, -32.46), (526.8, -42.52), (531.43, -52.33),
        (536.65, -61.84), (542.51, -70.96), (549.11, -79.57), (556.57, -87.44), (564.97, -94.3),
        (574.33, -99.75), (584.66, -102.96), (595.41, -102.48), (604.66, -97.07), (610.51, -88.03),
        (612.86, -77.48), (612.69, -66.64), (611.37, -55.87), (610.06, -45.1), (609.72, -34.26),
        (611.04, -23.51), (614.97, -13.44), (622.41, -5.7), (632.57, -2.15), (643.39, -2.18),
        (653.99, -4.43), (664.22, -8.04), (674.15, -12.4), (684.01, -16.94), (694.02, -21.13),
    ]
}
