import AppKit
import SwiftUI
@testable import TawnyDesign
import XCTest

/// A diff shorter than its panel starts at the top, whichever SDK it's built with. With the macOS 26
/// SDK (CI and releases) SwiftUI centres it unless told otherwise; with the macOS 27 SDK it doesn't,
/// so there these pass even without the fix.
@MainActor
final class DiffScrollTests: XCTestCase {
    private func rows(_ count: Int, longest: Int) -> [DiffRow] {
        let detail = String(repeating: "x", count: longest)
        return [DiffRow(id: 0, kind: .hunk, newNumber: 1, text: "@@ -1,7 +1,7 @@", detail: detail, newCount: count)]
            + (1 ... count).map { DiffRow(id: $0, kind: .context, oldNumber: $0, newNumber: $0, text: "line") }
    }

    /// How far the view is scrolled from the top of its content: negative when the content is centred.
    private func offset(_ view: some View) throws -> CGFloat {
        let size = NSSize(width: 700, height: 600)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        window.contentView = host
        window.orderFrontRegardless()
        let end = Date(timeIntervalSinceNow: 0.5)
        while Date() < end {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        let scroll = try XCTUnwrap(scrollView(in: host))
        let document = try XCTUnwrap(scroll.documentView)
        XCTAssertGreaterThan(document.frame.height, 0)
        return scroll.contentView.bounds.minY - document.frame.minY
    }

    private func scrollView(in view: NSView) -> NSScrollView? {
        (view as? NSScrollView) ?? view.subviews.lazy.compactMap { self.scrollView(in: $0) }.first
    }

    func testAShortDiffStartsAtTheTop() throws {
        XCTAssertEqual(try offset(DiffView(rows(7, longest: 5))), 0, accuracy: 1)
        XCTAssertEqual(try offset(DiffView(rows(7, longest: 120))), 0, accuracy: 1)
    }

    func testALongDiffStartsAtTheTop() throws {
        XCTAssertEqual(try offset(DiffView(rows(200, longest: 120))), 0, accuracy: 1)
    }

    func testAShortDiffSideBySideStartsAtTheTop() throws {
        XCTAssertEqual(try offset(DiffView(rows(7, longest: 5), layout: .sideBySide)), 0, accuracy: 1)
    }

    func testAShortStashDiffStartsAtTheTop() throws {
        let model = StashDiffModel(message: "WIP", date: "Today", files: [])
        XCTAssertEqual(try offset(StashDiffView(model)), 0, accuracy: 1)
    }
}
