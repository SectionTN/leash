# Read by dmgbuild. The icons stand where background.svg expects them.
files = [defines["app"]]
symlinks = {"Applications": "/Applications"}
background = "scripts/dmg/background.png"
icon = "scripts/dmg/volume.icns"
# Finder counts its title bar of 32 points, so the window shows 520.
window_rect = ((240, 220), (800, 552))
icon_size = 120
text_size = 13
icon_locations = {
    "Leash.app": (124, 363),
    "Applications": (672, 363),
    # Finder can be set to show hidden files. These stand out of sight, below the window.
    ".background.tiff": (124, 1200),
    ".VolumeIcon.icns": (672, 1200),
}
