/// Where a window stands once it has changed its size, in points from the bottom and the left of its screen.
public enum WindowPlace {
    /// Moves a window that reaches behind the Dock up to it, but never its top behind the menu bar.
    public static func bottom(_ bottom: Double, height: Double, on screen: ClosedRange<Double>) -> Double {
        bottom >= screen.lowerBound ? bottom : min(screen.lowerBound, screen.upperBound - height)
    }

    /// Keeps the centre of a window that changed its width from its left edge, between the sides of the screen.
    public static func left(_ left: Double, width: Double, was old: Double, on screen: ClosedRange<Double>) -> Double {
        guard width != old else { return left }
        return max(screen.lowerBound, min(left + (old - width) / 2, screen.upperBound - width))
    }
}
