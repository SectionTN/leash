/// What the popover's parts can ask of it. Each one closes the popover first, so the next click on the icon opens it.
struct PopoverActions {
    let openMain: () -> Void
    let openSetup: () -> Void
    let openSettings: () -> Void
    let quit: () -> Void
}
