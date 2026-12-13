/// A place in the app that shows live numbers. While one is visible, the app asks the extension every second.
enum Surface: Hashable {
    case popover, main, setup, settings
}
