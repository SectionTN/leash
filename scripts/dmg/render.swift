// Draws the DMG's pictures from their SVG files. Run from the repository root: swift scripts/dmg/render.swift
import AppKit

let folder = URL(fileURLWithPath: "scripts/dmg", isDirectory: true)

func png(_ name: String, width: Int, height: Int) throws -> Data {
    guard let image = NSImage(contentsOf: folder.appending(path: "\(name).svg")),
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)?
            .retagging(with: .sRGB)
    else { throw CocoaError(.fileReadCorruptFile) }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
    NSGraphicsContext.current?.flushGraphics()
    guard let data = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    return data
}

try png("background", width: 800, height: 560).write(to: folder.appending(path: "background.png"))
try png("background", width: 1600, height: 1120).write(to: folder.appending(path: "background@2x.png"))

let icons = FileManager.default.temporaryDirectory.appending(path: "Leash-\(UUID()).iconset")
try FileManager.default.createDirectory(at: icons, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: icons) }
for size in [16, 32, 128, 256, 512] {
    try png("volume", width: size, height: size).write(to: icons.appending(path: "icon_\(size)x\(size).png"))
    try png("volume", width: size * 2, height: size * 2).write(to: icons.appending(path: "icon_\(size)x\(size)@2x.png"))
}
let tool = try Process.run(
    URL(fileURLWithPath: "/usr/bin/iconutil"),
    arguments: ["-c", "icns", icons.path, "-o", folder.appending(path: "volume.icns").path])
tool.waitUntilExit()
guard tool.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
