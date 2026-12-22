import SwiftUI

/// The dog as paths. It stands on the ground at y = 0 and faces right.
enum DogShapes {
    /// The head from the side, facing right. The skull is centred on (0, 0).
    static let skull = Path { p in
        p.move(to: CGPoint(x: -28, y: 3))
        p.addCurve(
            to: CGPoint(x: 7, y: -30), control1: CGPoint(x: -29, y: -19),
            control2: CGPoint(x: -13, y: -31))
        p.addCurve(
            to: CGPoint(x: 35, y: -14.5), control1: CGPoint(x: 21, y: -29),
            control2: CGPoint(x: 28, y: -19))
        p.addCurve(
            to: CGPoint(x: 58, y: -12), control1: CGPoint(x: 41, y: -11.5),
            control2: CGPoint(x: 50, y: -14))
        p.addCurve(
            to: CGPoint(x: 64, y: 15), control1: CGPoint(x: 69, y: -9),
            control2: CGPoint(x: 71, y: 6))
        p.addCurve(
            to: CGPoint(x: 8, y: 29), control1: CGPoint(x: 55, y: 27),
            control2: CGPoint(x: 29, y: 30))
        p.addCurve(
            to: CGPoint(x: -28, y: 3), control1: CGPoint(x: -13, y: 30),
            control2: CGPoint(x: -27, y: 20))
        p.closeSubpath()
    }

    /// Turns around (-8, -26).
    static let ear = Path { p in
        p.move(to: CGPoint(x: -13, y: -25))
        p.addCurve(
            to: CGPoint(x: 7, y: 4), control1: CGPoint(x: 2, y: -29),
            control2: CGPoint(x: 10, y: -16))
        p.addCurve(
            to: CGPoint(x: -20, y: 47), control1: CGPoint(x: 4, y: 25),
            control2: CGPoint(x: -5, y: 46))
        p.addCurve(
            to: CGPoint(x: -34, y: 8), control1: CGPoint(x: -36, y: 48),
            control2: CGPoint(x: -39, y: 28))
        p.addCurve(
            to: CGPoint(x: -13, y: -25), control1: CGPoint(x: -30, y: -9),
            control2: CGPoint(x: -24, y: -22))
        p.closeSubpath()
    }

    /// Stroke 4.2: today's data is used up.
    static let eyeStrain = Path { p in
        p.move(to: CGPoint(x: 15, y: -14))
        p.addLine(to: CGPoint(x: 26, y: -7))
        p.addLine(to: CGPoint(x: 15, y: 0))
    }

    /// Stroke 4: asleep, or a blink.
    static let eyeShut = Path { p in
        p.move(to: CGPoint(x: 14, y: -7))
        p.addCurve(
            to: CGPoint(x: 28, y: -7), control1: CGPoint(x: 17, y: -2),
            control2: CGPoint(x: 25, y: -2))
    }

    /// Standing. The ground under the back legs is (0, 0).
    static let body = Path { p in
        p.move(to: CGPoint(x: 4, y: -76))
        p.addCurve(
            to: CGPoint(x: 100, y: -77), control1: CGPoint(x: 30, y: -77),
            control2: CGPoint(x: 62, y: -72))
        p.addCurve(
            to: CGPoint(x: 100, y: -19), control1: CGPoint(x: 134, y: -80),
            control2: CGPoint(x: 136, y: -20))
        p.addCurve(
            to: CGPoint(x: 40, y: -27), control1: CGPoint(x: 72, y: -19),
            control2: CGPoint(x: 60, y: -27))
        p.addCurve(
            to: CGPoint(x: 6, y: -22), control1: CGPoint(x: 25, y: -27),
            control2: CGPoint(x: 20, y: -22))
        p.addCurve(
            to: CGPoint(x: 4, y: -76), control1: CGPoint(x: -32, y: -21),
            control2: CGPoint(x: -32, y: -75))
        p.closeSubpath()
    }

    /// Stroke 11. Turns around (-16, -56).
    static let tail = Path { p in
        p.move(to: CGPoint(x: -14, y: -54))
        p.addCurve(
            to: CGPoint(x: -46, y: -92), control1: CGPoint(x: -34, y: -56),
            control2: CGPoint(x: -44, y: -72))
    }

    /// Stroke 40, drawn from the front legs (move by 100).
    static let neck = Path { p in
        p.move(to: CGPoint(x: 4, y: -52))
        p.addLine(to: CGPoint(x: 27, y: -96))
    }

    /// Stroke 9, white, drawn from the front legs (move by 100).
    static let collar = Path { p in
        p.move(to: CGPoint(x: -3, y: -86))
        p.addCurve(
            to: CGPoint(x: 43, y: -70), control1: CGPoint(x: 8, y: -75),
            control2: CGPoint(x: 26, y: -68))
    }

    /// Asleep. Breathes by scaling y around the ground.
    static let napBody = Path { p in
        p.move(to: CGPoint(x: 2, y: -58))
        p.addCurve(
            to: CGPoint(x: 100, y: -54), control1: CGPoint(x: 30, y: -60),
            control2: CGPoint(x: 60, y: -50))
        p.addCurve(
            to: CGPoint(x: 100, y: 0), control1: CGPoint(x: 132, y: -56),
            control2: CGPoint(x: 134, y: 0))
        p.addLine(to: CGPoint(x: 2, y: 0))
        p.addCurve(
            to: CGPoint(x: 2, y: -58), control1: CGPoint(x: -36, y: 0),
            control2: CGPoint(x: -36, y: -56))
        p.closeSubpath()
    }

    /// Stroke 11.
    static let napTail = Path { p in
        p.move(to: CGPoint(x: -12, y: -22))
        p.addCurve(
            to: CGPoint(x: -60, y: -7), control1: CGPoint(x: -34, y: -20),
            control2: CGPoint(x: -46, y: -10))
    }

    /// Stroke 9, white, drawn from the front legs (move by 100).
    static let napCollar = Path { p in
        p.move(to: CGPoint(x: -14, y: -49))
        p.addCurve(
            to: CGPoint(x: -9, y: -7), control1: CGPoint(x: -5, y: -36),
            control2: CGPoint(x: -4, y: -20))
    }

    /// Sitting, with the back at (0, 0).
    static let sitBody = Path { p in
        p.move(to: CGPoint(x: 30, y: -112))
        p.addCurve(
            to: CGPoint(x: -26, y: -26), control1: CGPoint(x: 18, y: -84),
            control2: CGPoint(x: -26, y: -64))
        p.addCurve(
            to: CGPoint(x: 10, y: 0), control1: CGPoint(x: -26, y: -6),
            control2: CGPoint(x: -8, y: 0))
        p.addLine(to: CGPoint(x: 64, y: 0))
        p.addCurve(
            to: CGPoint(x: 68, y: -40), control1: CGPoint(x: 70, y: 0),
            control2: CGPoint(x: 66, y: -20))
        p.addCurve(
            to: CGPoint(x: 80, y: -98), control1: CGPoint(x: 70, y: -62),
            control2: CGPoint(x: 80, y: -74))
        p.addCurve(
            to: CGPoint(x: 30, y: -112), control1: CGPoint(x: 80, y: -122),
            control2: CGPoint(x: 40, y: -132))
        p.closeSubpath()
    }

    /// Stroke 11.
    static let sitTail = Path { p in
        p.move(to: CGPoint(x: -12, y: -11))
        p.addCurve(
            to: CGPoint(x: -57, y: -34), control1: CGPoint(x: -34, y: -7),
            control2: CGPoint(x: -50, y: -16))
    }

    /// Stroke 4, colour `far`.
    static let sitLeg = Path { p in
        p.move(to: CGPoint(x: 36, y: -5))
        p.addCurve(
            to: CGPoint(x: 41, y: -42), control1: CGPoint(x: 44, y: -18),
            control2: CGPoint(x: 45, y: -30))
    }

    /// Stroke 9, white.
    static let sitCollar = Path { p in
        p.move(to: CGPoint(x: 28, y: -110))
        p.addCurve(
            to: CGPoint(x: 77, y: -95), control1: CGPoint(x: 39, y: -99),
            control2: CGPoint(x: 58, y: -92))
    }
}
