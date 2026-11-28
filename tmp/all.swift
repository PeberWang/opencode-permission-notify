import CoreGraphics
let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
print("count", list.count)
for w in list.prefix(400) { let o = w[kCGWindowOwnerName as String] as? String ?? "?"; let l = w[kCGWindowLayer as String] as? Int ?? -1; if l >= 20 && l <= 30 || o.contains("permission") { print(o, w[kCGWindowOwnerPID as String]!, l, w[kCGWindowBounds as String]!) } }
