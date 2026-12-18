// Watches a process and reports every on-screen window it owns (polls every 50 ms until it exits).
// Usage: swift Tools/window-watch.swift <pid>   (exit code 1 if any window reached the screen)
import CoreGraphics
import Foundation

let pid = Int32(CommandLine.arguments[1])!
var seen = Set<String>()
var polls = 0
while kill(pid, 0) == 0 {
    polls += 1
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    for w in list where (w[kCGWindowOwnerPID as String] as? Int32) == pid {
        let key = "\(w[kCGWindowBounds as String] ?? "") layer \(w[kCGWindowLayer as String] ?? "")"
        if seen.insert(key).inserted { print("ON SCREEN:", key.replacingOccurrences(of: "\n", with: " ")) }
    }
    usleep(50_000)
}
print("polls: \(polls), on-screen windows: \(seen.count)")
exit(seen.isEmpty ? 0 : 1)
