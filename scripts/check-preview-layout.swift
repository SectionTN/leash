// Run swift scripts/check-preview-layout.swift PID [off] [nosidebar] [760x520] with the preview showing a sample plan.
import AppKit
import ApplicationServices

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
}

func frame(_ element: AXUIElement) -> CGRect? {
    var origin = CGPoint.zero
    var size = CGSize.zero
    guard let point = attribute(element, kAXPositionAttribute), let dimensions = attribute(element, kAXSizeAttribute),
        CFGetTypeID(point) == AXValueGetTypeID(), CFGetTypeID(dimensions) == AXValueGetTypeID(),
        AXValueGetValue(point as! AXValue, .cgPoint, &origin),
        AXValueGetValue(dimensions as! AXValue, .cgSize, &size)
    else { return nil }
    return CGRect(origin: origin, size: size)
}

struct Item {
    let role: String
    let label: String
    let frame: CGRect
}

func collect(_ element: AXUIElement, into items: inout [Item]) {
    let role = attribute(element, kAXRoleAttribute) as? String ?? ""
    if let bounds = frame(element) {
        let labels = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute]
        let label = labels.compactMap { attribute(element, $0) as? String }.first { !$0.isEmpty }
        items.append(Item(role: role, label: label ?? "", frame: bounds))
    }
    for child in attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
        collect(child, into: &items)
    }
}

var options = Set(CommandLine.arguments.dropFirst(2))
let off = options.remove("off") != nil
let hasSidebar = options.remove("nosidebar") == nil
/// The size the window has to have, such as 760x520.
let size = options.popFirst()
guard CommandLine.arguments.count >= 2, options.isEmpty, let pid = pid_t(CommandLine.arguments[1]),
    let target = NSRunningApplication(processIdentifier: pid), let url = target.bundleURL,
    target.bundleIdentifier == "me.sectiontn.leash.preview",
    !FileManager.default.fileExists(atPath: url.appendingPathComponent("Contents/Library").path),
    Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleName") as? String == "Leash Preview"
else { fail("Provide the process ID of a running Leash Preview.") }
guard AXIsProcessTrusted() else { fail("Reading the preview window requires Accessibility permission.") }
let application = AXUIElementCreateApplication(pid)
guard let windows = attribute(application, kAXWindowsAttribute) as? [AXUIElement],
    let window = windows.first(where: { attribute($0, kAXIdentifierAttribute) as? String == "main" }),
    let title = attribute(window, kAXTitleAttribute) as? String,
    title.hasPrefix("Home router") || title.hasPrefix("iPhone hotspot"), let bounds = frame(window)
else { fail("Open Home router or iPhone hotspot in the preview.") }

var items: [Item] = []
collect(window, into: &items)
guard let toolbar = items.first(where: { $0.role == kAXToolbarRole }),
    let split = items.first(where: { $0.role == kAXSplitGroupRole })
else { fail("The toolbar or split view is missing.") }
let content = CGRect(
    x: bounds.minX, y: toolbar.frame.maxY, width: bounds.width, height: bounds.maxY - toolbar.frame.maxY)
var problems: [String] = []
if !bounds.contains(split.frame) { problems.append("Split view \(split.frame) exceeds the window \(bounds).") }
if let size, size != "\(Int(bounds.width))x\(Int(bounds.height))" {
    problems.append("The window is \(Int(bounds.width))x\(Int(bounds.height)), not \(size).")
}

@discardableResult
func check(_ prefix: String, within area: CGRect = content, role: String? = nil) -> CGRect? {
    guard let item = items.first(where: { $0.label.hasPrefix(prefix) && (role == nil || $0.role == role) }) else {
        problems.append("Missing \(prefix)")
        return nil
    }
    if item.frame.isEmpty || !area.contains(item.frame) {
        problems.append("\(prefix) at \(item.frame) falls outside \(area).")
    }
    return item.frame
}

/// The scene starts at the top of the window, under the toolbar, and takes its share of the height.
let sceneHeight = (bounds.height * 0.44).rounded()
guard
    let scene = items.first(where: {
        $0.role == kAXGroupRole && $0.frame.minY == bounds.minY && abs($0.frame.height - sceneHeight) < 1
    })
else { fail("No scene \(sceneHeight) points high at the top of the window.") }
let words = content.intersection(scene.frame)

let current = title.hasPrefix("iPhone hotspot")
var labels =
    off
    ? ["Leash is off", "Leash isn't counting or blocking on any network.", "Turn On Leash"]
    : ["This period:", current ? "Today:" : "Today's use shows"]
let hasBars = current && !off && bounds.height >= 600
if hasBars { labels.append("Data used per day") }
let placed = labels.compactMap { label in check(label, within: words).map { (label, $0) } }
for (index, first) in placed.enumerated() {
    for second in placed[(index + 1)...] where first.1.intersects(second.1) {
        problems.append("\(first.0) at \(first.1) covers \(second.0) at \(second.1).")
    }
}
if !hasBars, items.contains(where: { $0.label.hasPrefix("Data used per day") }) {
    problems.append("The bars of the period show where they have no room.")
}
if !off, items.first(where: { $0.label.hasPrefix("This period:") })?.label.contains(" Renews ") != true {
    problems.append("The period doesn't say when it renews.")
}

if hasSidebar {
    for label in ["Home router,", "Add Data Plan"] + (off ? [] : ["iPhone hotspot,"]) { check(label) }
} else if items.contains(where: { $0.label.hasPrefix("Home router,") }) {
    problems.append("The sidebar is still there.")
}

/// From the scene down: the filters, the column headers, then the app count at the bottom.
let page = CGRect(x: content.minX, y: words.maxY, width: content.width, height: content.maxY - words.maxY)
let filters = items.filter {
    [kAXRadioButtonRole, kAXPopUpButtonRole].contains($0.role) && $0.label.hasPrefix("All ")
}
if filters.isEmpty || !filters.allSatisfy({ page.contains($0.frame) }) {
    problems.append("The filters are missing or fall outside \(page).")
}
guard
    let footer = items.first(where: {
        $0.role == kAXStaticTextRole && $0.label.range(of: #"^[0-9]+ apps?\b"#, options: .regularExpression) != nil
    })
else { fail("Missing app count.") }
check(footer.label, within: page)
var required: Set<String> = ["App", "State", "Daily limit"]
if current { required.insert("Today") }
let headers = items.filter {
    $0.role == kAXButtonRole && ["App", "State", "Daily limit", "Today", "Status"].contains($0.label)
}
let columns = Set(headers.map(\.label))
if !required.isSubset(of: columns) || (!current && columns != required) {
    problems.append("Unexpected columns for \(title). Found \(columns.sorted()).")
}
// The table drops Status under 720 points and says it under the name.
let tableWidth = items.first { $0.role == kAXOutlineRole && $0.frame.minY > scene.frame.maxY }?.frame.width ?? 0
if current, columns.contains("Status") != (tableWidth >= 720) {
    problems.append("The Status column doesn't fit a table \(Int(tableWidth)) points wide.")
}
let top = filters.map(\.frame.maxY).max() ?? page.minY
let rows = CGRect(x: page.minX, y: top, width: page.width, height: footer.frame.minY - top)
for header in headers where header.frame.isEmpty || !rows.contains(header.frame) {
    problems.append("\(header.label) column at \(header.frame) falls outside \(rows).")
}
guard problems.isEmpty
else { fail(problems.joined(separator: "\n")) }
print(
    "Layout passed for \(title)\(hasSidebar ? "" : " without the sidebar") at \(Int(bounds.width)) x \(Int(bounds.height))."
)
