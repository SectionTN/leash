import LeashCore

/// What the popover's parts can ask of it. Each one closes the popover first, so the next click on the icon opens it.
struct PopoverActions {
    let openMain: () -> Void
    /// Opens the main window on the plan the Mac is on, with its apps filtered.
    let openApps: (AppFilter) -> Void
    let openSetup: () -> Void
    let openSettings: () -> Void
    let quit: () -> Void
}
