import SwiftUI

/// One stash row's display data (Phase 15), plain text so `TawnyDesign` stays independent of `TawnyGit`.
public struct StashRowModel: Identifiable, Equatable, Sendable {
    public let ref: String
    public let hash: String
    public let message: String
    public let branch: String?
    public let age: String
    public let tooltip: String
    public let accessibilityLabel: String

    public var id: String {
        hash
    }

    public init(
        ref: String,
        hash: String,
        message: String,
        branch: String? = nil,
        age: String,
        tooltip: String = "",
        accessibilityLabel: String = ""
    ) {
        self.ref = ref
        self.hash = hash
        self.message = message
        self.branch = branch
        self.age = age
        let branchPart = branch.map { "On \($0) · " } ?? ""
        self.tooltip = tooltip.isEmpty ? "\(message)\n\(ref) · \(branchPart)\(age)" : tooltip
        let spokenBranch = branch.map { ", on \($0)" } ?? ""
        self.accessibilityLabel = accessibilityLabel.isEmpty ? "\(message)\(spokenBranch), \(age)" : accessibilityLabel
    }
}

/// The Changes tab's `"Stashes (N)"` disclosure bar (Phase 15).
public struct StashDisclosureHeader: View {
    let count: Int
    let isExpanded: Bool
    let onToggle: () -> Void

    @Environment(\.tawnyForcedInteraction) private var forced
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool
    @State private var isHovered = false
    @State private var focusedByPointer = false

    public init(
        count: Int,
        isExpanded: Bool,
        onToggle: @escaping () -> Void = {}
    ) {
        self.count = count
        self.isExpanded = isExpanded
        self.onToggle = onToggle
    }

    public var body: some View {
        HStack(spacing: TawnySpace.s6) {
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(TawnyColor.textSecondary)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .animation(TawnyMotion.animation(TawnyMotion.hover, reduceMotion: reduceMotion), value: isExpanded)
                .frame(width: 10)
                .accessibilityHidden(true)
            HStack(spacing: TawnySpace.s4) {
                Image(systemName: "archivebox")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(TawnyColor.textSecondary)
                    .accessibilityHidden(true)
                Text("Stashes (\(count))")
                    .font(TawnyType.meta.font.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(TawnyColor.textPrimary)
            }
            Spacer(minLength: TawnySpace.s6)
        }
        .padding(.horizontal, TawnySpace.s8)
        .frame(height: 26)
        .background(
            isHovered || forced == .hover ? TawnyColor.fillHover : .clear,
            in: RoundedRectangle(cornerRadius: TawnyRadius.sm)
        )
        .tawnyFocusRing((isFocused && !focusedByPointer) || forced == .focus, cornerRadius: TawnyRadius.sm, inset: 0)
        .contentShape(Rectangle())
        .onTapGesture {
            focusedByPointer = true
            isFocused = true
            onToggle()
        }
        .onChange(of: isFocused) { _, focused in
            if !focused {
                focusedByPointer = false
            }
        }
        .trackingHover($isHovered)
        .help(isExpanded ? "Hide stashes" : "Show stashes")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count == 1 ? "1 stash" : "\(count) stashes")
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isExpanded ? "expanded" : "collapsed")
        .accessibilityAction(.default, onToggle)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.space, .return]) { _ in
            onToggle()
            return .handled
        }
    }
}

/// One stash entry in Changes (Phase 15). Clicking or pressing Space / Return opens its diff in the
/// side panel; hovering or selecting reveals Pop, Apply and Drop….
public struct StashRow: View {
    let model: StashRowModel
    let isSelected: Bool
    let isDisabled: Bool
    let onSelect: () -> Void
    let onPop: () -> Void
    let onApply: () -> Void
    let onDrop: () -> Void

    @Environment(\.tawnyForcedInteraction) private var forced
    @FocusState private var isFocused: Bool
    @State private var isHovered = false
    @State private var focusedByPointer = false

    public init(
        _ model: StashRowModel,
        isSelected: Bool = false,
        isDisabled: Bool = false,
        onSelect: @escaping () -> Void = {},
        onPop: @escaping () -> Void = {},
        onApply: @escaping () -> Void = {},
        onDrop: @escaping () -> Void = {}
    ) {
        self.model = model
        self.isSelected = isSelected
        self.isDisabled = isDisabled
        self.onSelect = onSelect
        self.onPop = onPop
        self.onApply = onApply
        self.onDrop = onDrop
    }

    private var showsActions: Bool {
        isHovered || isSelected || forced == .hover
    }

    public var body: some View {
        HStack(alignment: .center, spacing: TawnySpace.s6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(model.message)
                    .font(TawnyType.body.font)
                    .foregroundStyle(TawnyColor.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                HStack(spacing: TawnySpace.s4) {
                    if let branch = model.branch {
                        Text(branch)
                            .font(TawnyType.mono.font)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text("·").accessibilityHidden(true)
                    }
                    Text(model.age)
                        .monospacedDigit()
                        .layoutPriority(1)
                }
                .font(TawnyType.meta.font)
                .foregroundStyle(TawnyColor.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if showsActions {
                HStack(spacing: TawnySpace.s4) {
                    TawnyButton("Pop", size: .small, action: onPop)
                        .disabled(isDisabled)
                        .help("Apply this stash and remove it from the list")
                        .accessibilityIdentifier("stash-pop-\(model.ref)")
                    TawnyButton("Apply", kind: .plain, size: .small, action: onApply)
                        .disabled(isDisabled)
                        .help("Apply this stash and keep it in the list")
                        .accessibilityIdentifier("stash-apply-\(model.ref)")
                    TawnyButton("Drop…", kind: .danger, size: .small, action: onDrop)
                        .disabled(isDisabled)
                        .help("Permanently remove this stash")
                        .accessibilityIdentifier("stash-drop-\(model.ref)")
                }
                .fixedSize()
            }
        }
        .padding(.horizontal, TawnySpace.s6)
        .padding(.vertical, TawnySpace.s4)
        .background(background, in: RoundedRectangle(cornerRadius: TawnyRadius.xs))
        .overlay(alignment: .leading) {
            if isSelected {
                Capsule().fill(TawnyColor.accent).frame(width: 2.5).padding(.vertical, TawnySpace.s4)
            }
        }
        .tawnyFocusRing((isFocused && !focusedByPointer) || forced == .focus, cornerRadius: TawnyRadius.xs, inset: 0)
        .contentShape(Rectangle())
        .onTapGesture {
            focusedByPointer = true
            isFocused = true
            onSelect()
        }
        .onChange(of: isFocused) { _, focused in
            if !focused {
                focusedByPointer = false
            }
        }
        .trackingHover($isHovered)
        .help(model.tooltip)
        .contextMenu {
            Button(isSelected ? "Hide Diff" : "Show Diff", systemImage: "text.alignleft", action: onSelect)
            Divider()
            Button("Pop", systemImage: "arrow.uturn.up", action: onPop).disabled(isDisabled)
            Button("Apply", systemImage: "doc.on.clipboard", action: onApply).disabled(isDisabled)
            Divider()
            Button("Drop…", systemImage: "trash", role: .destructive, action: onDrop).disabled(isDisabled)
        }
        .accessibilityElement(children: showsActions ? .contain : .ignore)
        .accessibilityLabel(model.accessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, onSelect)
        .accessibilityAction(named: isSelected ? "Hide Diff" : "Show Diff", onSelect)
        .accessibilityAction(named: "Pop", onPop)
        .accessibilityAction(named: "Apply", onApply)
        .accessibilityAction(named: "Drop…", onDrop)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.space, .return]) { _ in
            onSelect()
            return .handled
        }
    }

    private var background: Color {
        if isSelected {
            return TawnyColor.accentFill
        }
        if isHovered || forced == .hover {
            return TawnyColor.fillHover
        }
        return .clear
    }
}
