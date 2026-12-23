// Gives GitHub's Macs a laptop-sized screen for the UI tests. Theirs starts at about 1024 × 768, too narrow
// for a side-by-side diff next to the popover. Lasts until the Mac is thrown away; only ever changes one in CI.
//   swift scripts/ci-display.swift
import CoreGraphics
import Foundation

let display = CGMainDisplayID()
let modes = (CGDisplayCopyAllDisplayModes(display, nil) as? [CGDisplayMode] ?? []).filter { $0.isUsableForDesktopGUI() }
print("Now \(CGDisplayPixelsWide(display)) × \(CGDisplayPixelsHigh(display))")
print("Offered: " + Set(modes.map { "\($0.width)x\($0.height)" }).sorted().joined(separator: " "))

/// The smallest that's at least a 14-inch MacBook Pro's default size.
let wanted = modes.filter { $0.width >= 1512 && $0.height >= 945 }.min { $0.width * $0.height < $1.width * $1.height }
guard let wanted else {
    print("::warning::No screen size of 1512 × 945 or more, so tests that need the room will fail")
    exit(0)
}

guard ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true" else {
    print("Would choose \(wanted.width) × \(wanted.height); not in CI, so nothing changed")
    exit(0)
}

var configuration: CGDisplayConfigRef?
CGBeginDisplayConfiguration(&configuration)
CGConfigureDisplayWithDisplayMode(configuration, display, wanted, nil)
let result = CGCompleteDisplayConfiguration(configuration, .forSession)
Thread.sleep(forTimeInterval: 2)
print("Chose \(wanted.width) × \(wanted.height) (\(result == .success ? "done" : "error \(result.rawValue)"))")
print("Now \(CGDisplayPixelsWide(display)) × \(CGDisplayPixelsHigh(display))")
