import LeashCore
import SwiftUI

/// A parking meter for the network, with its foot at (0, 0).
enum MeterPainter {
    typealias Face = DayPicture.Face

    static func paint(_ context: GraphicsContext, face: Face) {
        let ink = DayColour.ink
        context.line(CGPoint(x: -15, y: -4), CGPoint(x: 15, y: -4), ink, width: 9)
        context.line(CGPoint(x: 0, y: -6), CGPoint(x: 0, y: -100), ink, width: 11)
        let head = UnevenRoundedRectangle(
            topLeadingRadius: 27, bottomLeadingRadius: 10, bottomTrailingRadius: 10, topTrailingRadius: 27,
            style: .circular
        ).path(in: CGRect(x: -27, y: -169, width: 54, height: 85))
        context.fill(head, with: .color(ink))
        let window = UnevenRoundedRectangle(topLeadingRadius: 18.5, topTrailingRadius: 18.5, style: .circular)
            .path(in: CGRect(x: -18.5, y: -160.5, width: 37, height: 38.5))
        context.fill(window, with: .color(.white))
        context.line(CGPoint(x: -9, y: -102), CGPoint(x: 9, y: -102), .white, width: 5)
        switch face {
        case .wifi: wifi(context, ink)
        case .offline:
            context.line(CGPoint(x: -9, y: -146), CGPoint(x: 9, y: -128), ink, width: 5.5)
            context.line(CGPoint(x: 9, y: -146), CGPoint(x: -9, y: -128), ink, width: 5.5)
        case .unknown: questionMark(context, ink)
        }
    }

    private static func wifi(_ context: GraphicsContext, _ ink: Color) {
        for (radius, middle) in [(16.5, -130.2), (9.0, -128.8)] {
            let arc = Path { p in
                p.addArc(
                    center: CGPoint(x: 0, y: middle), radius: radius, startAngle: .degrees(-134),
                    endAngle: .degrees(-46), clockwise: false)
            }
            context.stroke(arc, with: .color(ink), style: .round(4.2))
        }
        context.dot(CGPoint(x: 0, y: -129), radius: 2.9, ink)
    }

    private static func questionMark(_ context: GraphicsContext, _ ink: Color) {
        let mark = Path { p in
            p.move(to: CGPoint(x: -6, y: -146))
            p.addCurve(
                to: CGPoint(x: 6.5, y: -146), control1: CGPoint(x: -6, y: -155), control2: CGPoint(x: 6.5, y: -155))
            p.addCurve(to: CGPoint(x: 0, y: -135), control1: CGPoint(x: 6.5, y: -140), control2: CGPoint(x: 0, y: -141))
        }
        context.stroke(mark, with: .color(ink), style: .round(4.4))
        context.dot(CGPoint(x: 0, y: -127.6), radius: 2.7, ink)
    }
}
