import XCTest

@MainActor
extension XCUIApplication {
    /// A button in a confirmation (an alert or a sheet).
    ///
    /// Not `buttons[title]`: a Mac with a Touch Bar repeats the confirmation's buttons there, and those
    /// can't be clicked. GitHub's Macs have a virtual one.
    func confirmationButton(_ title: String) -> XCUIElement {
        let kinds = [XCUIElement.ElementType.dialog, .sheet].map(\.rawValue)
        return descendants(matching: .any)
            .matching(NSPredicate(format: "elementType IN %@", kinds))
            .buttons[title].firstMatch
    }
}

@MainActor
extension XCUIAccessibilityAuditIssue {
    /// Something macOS draws, not Tawny: the Touch Bar and its emoji button, and the
    /// 14-point group inside a window's close, minimise and zoom buttons (macOS 26).
    var isAboutMacOS: Bool {
        guard let element else { return false }
        if element.elementType == .touchBar || element.label == "emoji & symbols" { return true }
        return auditType == .parentChild && element.elementType == .group
            && element.label.isEmpty && element.identifier.isEmpty
            && element.frame.size == CGSize(width: 14, height: 14)
    }
}
