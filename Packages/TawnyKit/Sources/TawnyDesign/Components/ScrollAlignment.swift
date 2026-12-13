import SwiftUI

extension View {
    /// Keeps content smaller than a scroll view that scrolls both ways at its top leading corner.
    /// Without it, an app built with the macOS 26 SDK centres the content, and one built with the
    /// macOS 27 SDK doesn't.
    func startsAtTop() -> some View {
        defaultScrollAnchor(.topLeading, for: .alignment)
    }
}
