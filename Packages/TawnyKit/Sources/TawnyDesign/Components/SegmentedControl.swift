import SwiftUI

/// One choice in a `TawnySegmentedControl`.
public struct TawnySegment<Value: Hashable>: Identifiable {
    public var value: Value
    public var title: String
    public var systemImage: String?
    /// A small count after the title, e.g. the number of changed files.
    public var badge: String?

    public var id: Value {
        value
    }

    public init(_ value: Value, title: String, systemImage: String? = nil, badge: String? = nil) {
        self.value = value
        self.title = title
        self.systemImage = systemImage
        self.badge = badge
    }
}

/// The design's compact segmented control (`.h-seg`): a sunken track with the selected segment
/// raised. Used for the expanded repository's Changes | History tabs.
public struct TawnySegmentedControl<Value: Hashable>: View {
    @Binding var selection: Value
    let segments: [TawnySegment<Value>]
    let label: String

    public init(_ label: String, selection: Binding<Value>, segments: [TawnySegment<Value>]) {
        self.label = label
        _selection = selection
        self.segments = segments
    }

    public var body: some View {
        HStack(spacing: TawnySpace.s2) {
            ForEach(segments) { segment in
                SegmentButton(segment: segment, isSelected: segment.value == selection) {
                    selection = segment.value
                }
            }
        }
        .padding(TawnySpace.s2)
        .background(TawnyColor.surfaceSecondary, in: RoundedRectangle(cornerRadius: TawnyRadius.sm))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private struct SegmentButton: View {
        let segment: TawnySegment<Value>
        let isSelected: Bool
        let action: () -> Void
        @State private var isHovered = false

        var body: some View {
            Button(action: action) {
                HStack(spacing: TawnySpace.s4) {
                    if let systemImage = segment.systemImage {
                        Image(systemName: systemImage)
                            .font(.system(size: 10, weight: .semibold))
                    }
                    Text(segment.title)
                    if let badge = segment.badge {
                        Text(badge)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    }
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isSelected || isHovered ? TawnyColor.textPrimary : TawnyColor.textSecondary)
                .padding(.horizontal, TawnySpace.s12)
                .frame(height: 22)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(TawnyColor.segmentSelected)
                            .tawnyShadow(TawnyShadow.control)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .trackingHover($isHovered)
            .accessibilityLabel(segment.badge.map { "\(segment.title), \($0)" } ?? segment.title)
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        }
    }
}
