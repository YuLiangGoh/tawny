import SwiftUI

/// Button hierarchy from the design: one `primary` per surface; `secondary`, `plain` and `danger`
/// are quieter; `icon` is for header and file-row glyph buttons.
public struct TawnyButtonStyle: ButtonStyle {
    public enum Kind: Sendable {
        case primary, secondary, plain, danger, icon
    }

    public enum Size: Sendable {
        /// 28 px (32 px for primary).
        case regular
        /// 22 px, inside rows and feedback.
        case small
        /// 32 px, a secondary beside a primary.
        case large
    }

    let kind: Kind
    let size: Size
    let isLoading: Bool
    let activity: OwlActivity

    public init(_ kind: Kind, size: Size = .regular, isLoading: Bool = false, activity: OwlActivity = .working) {
        self.kind = kind
        self.size = size
        self.isLoading = isLoading
        self.activity = activity
    }

    public func makeBody(configuration: Configuration) -> some View {
        TawnyButtonBody(configuration: configuration, kind: kind, size: size, isLoading: isLoading, activity: activity)
    }
}

private struct TawnyButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: TawnyButtonStyle.Kind
    let size: TawnyButtonStyle.Size
    let isLoading: Bool
    let activity: OwlActivity

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.tawnyControlFocused) private var isFocused
    @Environment(\.tawnyForcedInteraction) private var forced
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var isHovered = false

    private var hovered: Bool {
        isEnabled && !isLoading && (isHovered || forced == .hover)
    }

    private var pressed: Bool {
        isEnabled && !isLoading && (configuration.isPressed || forced == .pressed)
    }

    private var height: CGFloat {
        switch (kind, size) {
        case (_, .small): 22
        case (.primary, _), (_, .large): TawnySize.primaryHeight
        default: TawnySize.controlHeight
        }
    }

    private var horizontalPadding: CGFloat {
        switch (kind, size) {
        case (.icon, _): 0
        case (_, .small): TawnySpace.s8
        case (.primary, _): TawnySpace.s14
        case (_, .large): TawnySpace.s12
        default: TawnySpace.s10
        }
    }

    private var foreground: Color {
        // A busy icon button (Refresh while refreshing) looks disabled, as in the design.
        guard isEnabled, !(isLoading && kind == .icon) else { return TawnyColor.disabled }
        switch kind {
        case .primary: return TawnyColor.onAccent
        case .secondary, .plain: return TawnyColor.textPrimary
        case .danger: return TawnyColor.danger
        case .icon: return hovered ? TawnyColor.textPrimary : TawnyColor.textSecondary
        }
    }

    private var fill: Color {
        if !isEnabled {
            return kind == .icon ? .clear : TawnyColor.disabledFill
        }
        switch kind {
        case .primary:
            if isLoading || pressed {
                return TawnyColor.accentPressed
            }
            return hovered ? TawnyColor.accentHover : TawnyColor.accent
        case .secondary:
            return TawnyColor.surface
        case .danger:
            return hovered ? TawnyColor.dangerFill : TawnyColor.surface
        case .plain, .icon:
            if pressed {
                return TawnyColor.fillPressed
            }
            return hovered ? TawnyColor.fillHover : .clear
        }
    }

    /// Secondary buttons wash over their surface rather than replacing it.
    private var wash: Color {
        guard kind == .secondary, isEnabled else { return .clear }
        if pressed {
            return TawnyColor.fillPressed
        }
        return hovered ? TawnyColor.fillHover : .clear
    }

    private var hasOutline: Bool {
        isEnabled && (kind == .secondary || kind == .danger)
    }

    /// The primary button is a glass capsule; the others keep the small radius.
    private var cornerRadius: CGFloat {
        kind == .primary ? height / 2 : TawnyRadius.sm
    }

    private var isLitPrimary: Bool {
        kind == .primary && isEnabled && !isLoading && !reduceTransparency
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        HStack(spacing: TawnySpace.s6) {
            if isLoading, kind != .icon {
                TawnySpinner(activity, size: size == .small ? 12 : 14)
            }
            configuration.label
        }
        .font(size == .small ? .system(size: 11, weight: .medium) : TawnyType.button.font)
        .lineLimit(1)
        .foregroundStyle(foreground)
        .padding(.horizontal, horizontalPadding)
        .frame(minWidth: kind == .icon ? height : nil, minHeight: height, maxHeight: height)
        .background(fill, in: shape)
        .overlay(shape.fill(wash))
        .overlay(shape.strokeBorder(hasOutline ? TawnyColor.controlBorder : .clear, lineWidth: 0.5))
        .overlay {
            // Light along the top of the glass, and a glow of its colour beneath.
            if isLitPrimary {
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0)], startPoint: .top, endPoint: .center),
                    lineWidth: 1
                )
            }
        }
        .shadow(color: isLitPrimary ? TawnyColor.accent.opacity(pressed ? 0.2 : 0.35) : .clear, radius: 6, y: 3)
        .modifier(OutlineShadow(isOn: hasOutline))
        .contentShape(shape)
        .tawnyFocusRing(isFocused || forced == .focus, cornerRadius: cornerRadius)
        .trackingHover($isHovered)
        .allowsHitTesting(!isLoading)
        .accessibilityAddTraits(isLoading ? .updatesFrequently : [])
    }

    private struct OutlineShadow: ViewModifier {
        let isOn: Bool
        func body(content: Content) -> some View {
            if isOn {
                content.tawnyShadow(TawnyShadow.control)
            } else {
                content
            }
        }
    }
}

/// A button with the design's label rules: a title (and optional SF Symbol), or a symbol only.
public struct TawnyButton: View {
    private let title: String?
    private let systemImage: String?
    private let accessibilityText: String
    private let kind: TawnyButtonStyle.Kind
    private let size: TawnyButtonStyle.Size
    private let loadingTitle: String?
    private let loadingActivity: OwlActivity
    private let isSpinning: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let action: () -> Void
    @FocusState private var isFocused: Bool

    /// - Parameters:
    ///   - loadingTitle: When set, the button is busy: the owl acting out `loadingActivity` and this
    ///     label ("Pushing…") replace the title, and clicks are ignored.
    public init(
        _ title: String,
        systemImage: String? = nil,
        kind: TawnyButtonStyle.Kind = .secondary,
        size: TawnyButtonStyle.Size = .regular,
        loadingTitle: String? = nil,
        loadingActivity: OwlActivity = .working,
        action: @escaping () -> Void
    ) {
        self.loadingActivity = loadingActivity
        self.title = title
        self.systemImage = systemImage
        accessibilityText = loadingTitle ?? title
        self.kind = kind
        self.size = size
        self.loadingTitle = loadingTitle
        isSpinning = false
        self.action = action
    }

    /// An icon-only button. `label` is the tooltip and the VoiceOver name.
    /// - Parameter isSpinning: The symbol rotates and the button is disabled (Refresh while refreshing, R12).
    public init(systemImage: String, label: String, isSpinning: Bool = false, action: @escaping () -> Void) {
        title = nil
        self.systemImage = systemImage
        accessibilityText = label
        kind = .icon
        size = .regular
        loadingTitle = nil
        loadingActivity = .working
        self.isSpinning = isSpinning
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            if let loadingTitle {
                Text(loadingTitle)
            } else {
                HStack(spacing: TawnySpace.s6) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .font(.system(size: title == nil ? 14 : 11, weight: title == nil ? .regular : .semibold))
                            // Under Reduce Motion it holds still; the footer says what's running.
                            .symbolEffect(.rotate, options: .repeating, isActive: isSpinning && !reduceMotion)
                    }
                    if let title {
                        Text(title)
                    }
                }
            }
        }
        // Busy (a loading title, or a spinning icon) ignores clicks.
        .buttonStyle(TawnyButtonStyle(
            kind, size: size, isLoading: loadingTitle != nil || isSpinning, activity: loadingActivity
        ))
        .focused($isFocused)
        .environment(\.tawnyControlFocused, isFocused)
        .focusEffectDisabled()
        .help(title == nil ? accessibilityText : "")
        .accessibilityLabel(accessibilityText)
    }
}
