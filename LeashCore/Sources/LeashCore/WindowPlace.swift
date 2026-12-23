/// Where a window stands once it has grown downward, in points from the bottom of its screen.
public enum WindowPlace {
    /// Moves a window that reaches behind the Dock up to it, but never its top behind the menu bar.
    public static func bottom(_ bottom: Double, height: Double, on screen: ClosedRange<Double>) -> Double {
        bottom >= screen.lowerBound ? bottom : min(screen.lowerBound, screen.upperBound - height)
    }
}
