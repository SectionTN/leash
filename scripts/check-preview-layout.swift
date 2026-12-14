// Run swift scripts/check-preview-layout.swift PID [off] with the preview showing a sample plan.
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

let options = Array(CommandLine.arguments.dropFirst(2))
let off = options == ["off"]
guard CommandLine.arguments.count >= 2, options.isEmpty || off, let pid = pid_t(CommandLine.arguments[1]),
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
else { fail("Open Home router or iPhone hotspot in the preview with the sidebar visible.") }

var items: [Item] = []
collect(window, into: &items)
guard let toolbar = items.first(where: { $0.role == kAXToolbarRole }),
    let split = items.first(where: { $0.role == kAXSplitGroupRole })
else { fail("The toolbar or split view is missing.") }
let content = CGRect(
    x: bounds.minX, y: toolbar.frame.maxY, width: bounds.width, height: bounds.maxY - toolbar.frame.maxY)
var problems: [String] = []
if !bounds.contains(split.frame) { problems.append("Split view \(split.frame) exceeds the window \(bounds).") }

func check(_ prefix: String) {
    guard let item = items.first(where: { $0.label.hasPrefix(prefix) }) else {
        problems.append("Missing \(prefix)")
        return
    }
    if item.frame.isEmpty || !content.contains(item.frame) {
        problems.append("\(prefix) at \(item.frame) falls outside \(content).")
    }
}

if off {
    check("Leash is off")
    check("Leash isn't counting or blocking on any network.")
    check("Turn On Leash")
} else {
    check("iPhone hotspot,")
}
for label in ["Home router,", "Add Data Plan", "This period:", "Renews "] {
    check(label)
}
let current = title.hasPrefix("iPhone hotspot")
check(current ? "Today:" : "Today's use shows")
guard
    let footer = items.first(where: {
        $0.role == kAXStaticTextRole && $0.label.range(of: #"^[0-9]+ apps?\b"#, options: .regularExpression) != nil
    })
else { fail("Missing app count.") }
check(footer.label)
var required: Set<String> = ["App", "State", "Daily limit"]
if current { required.insert("Today") }
let headers = items.filter {
    $0.role == kAXButtonRole && ["App", "State", "Daily limit", "Today", "Status"].contains($0.label)
}
let columns = Set(headers.map(\.label))
if !required.isSubset(of: columns) || (!current && columns != required) {
    problems.append("Unexpected columns for \(title). Found \(columns.sorted()).")
}
for header in headers where header.frame.isEmpty || !content.contains(header.frame) {
    problems.append("\(header.label) column at \(header.frame) falls outside \(content).")
}
guard problems.isEmpty else { fail(problems.joined(separator: "\n")) }
print("Layout passed for \(title) at \(Int(bounds.width)) x \(Int(bounds.height)).")
