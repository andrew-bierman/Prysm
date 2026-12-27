//
//  AdaptiveLayout.swift
//  Prysm
//
//  Layouts that follow the offered width, from a phone to a foldable's inner display or a desktop window.
//

import SwiftUI

/// Decisions made from the width a view is offered, never from the device or its orientation.
nonisolated enum AdaptiveLayout {
    /// Widest chat column. Longer lines are hard to read.
    static let readableWidth: CGFloat = 800
    /// Widest `Form` or `List`, system margins included, so a label stays near its value.
    static let formWidth: CGFloat = 720
    /// Widest full-width button or prompt.
    static let controlWidth: CGFloat = 480
    /// Narrowest column that still fits a starter prompt without heavy wrapping.
    static let minimumColumnWidth: CGFloat = 260
    static let columnSpacing: CGFloat = 24

    static func fitsTwoColumns(in width: CGFloat) -> Bool {
        width >= 2 * minimumColumnWidth + columnSpacing
    }

    /// Side margin that centers a form of at most `formWidth`.
    static func formMargin(in width: CGFloat) -> CGFloat {
        max(0, (width - formWidth) / 2)
    }
}

// MARK: - Two-column reflow

nonisolated enum ReflowColumn: Sendable {
    case leading
    case trailing
}

private nonisolated struct ReflowColumnKey: LayoutValueKey {
    static let defaultValue: ReflowColumn? = nil
}

extension View {
    /// The column this view takes in a `TwoColumnReflow`. Views without one span the full width.
    func reflowColumn(_ column: ReflowColumn) -> some View {
        layoutValue(key: ReflowColumnKey.self, value: column)
    }
}

/// Stacks its content, or splits it into two columns when the width allows.
///
/// Both arrangements go through `AnyLayout`, so the content keeps its state while a device
/// unfolds or a window resizes. Accessibility text sizes always stay in one column.
struct TwoColumnReflow<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var fitsTwoColumns = false

    var body: some View {
        let layout = fitsTwoColumns && !dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(TwoColumnLayout(rowSpacing: spacing))
            : AnyLayout(VStackLayout(spacing: spacing))

        layout { content }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: Bool.self) { proxy in
                AdaptiveLayout.fitsTwoColumns(in: proxy.size.width)
            } action: { fits in
                fitsTwoColumns = fits
            }
    }
}

/// Places each view in the column it asks for and centers the shorter column beside the taller one.
nonisolated struct TwoColumnLayout: Layout {
    var rowSpacing: CGFloat
    var columnSpacing: CGFloat = AdaptiveLayout.columnSpacing

    struct Item {
        let column: ReflowColumn?
        let height: (_ width: CGFloat) -> CGFloat
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = resolvedWidth(for: proposal, subviews: subviews)
        let height = frames(for: items(from: subviews), in: width).map(\.maxY).max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(for: items(from: subviews), in: bounds.width)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.midX, y: bounds.minY + frame.minY),
                anchor: .top,
                proposal: ProposedViewSize(width: frame.width, height: nil)
            )
        }
    }

    /// Frames in the order of `items`, relative to the layout's origin.
    func frames(for items: [Item], in width: CGFloat) -> [CGRect] {
        let columnWidth = max(0, (width - columnSpacing) / 2)
        var frames: [CGRect] = []
        var top: CGFloat = 0
        var leading = Column()
        var trailing = Column()

        // Ends the current pair of columns; the next view starts below the taller one.
        func closeColumns() {
            let height = max(leading.height, trailing.height)
            for column in [leading, trailing] {
                for index in column.indices {
                    frames[index].origin.y += (height - column.height) / 2
                }
            }
            if height > 0 { top += height + rowSpacing }
            leading = Column()
            trailing = Column()
        }

        for (index, item) in items.enumerated() {
            switch item.column {
            case .leading:
                let height = item.height(columnWidth)
                let y = top + leading.add(index, height: height, spacing: rowSpacing)
                frames.append(CGRect(x: 0, y: y, width: columnWidth, height: height))
            case .trailing:
                let height = item.height(columnWidth)
                let y = top + trailing.add(index, height: height, spacing: rowSpacing)
                frames.append(CGRect(x: columnWidth + columnSpacing, y: y, width: columnWidth, height: height))
            case nil:
                closeColumns()
                let height = item.height(width)
                frames.append(CGRect(x: 0, y: top, width: width, height: height))
                top += height + rowSpacing
            }
        }
        closeColumns()
        return frames
    }

    private struct Column {
        var indices: [Int] = []
        var height: CGFloat = 0

        /// Appends a view and returns its offset from the top of the column.
        mutating func add(_ index: Int, height newHeight: CGFloat, spacing: CGFloat) -> CGFloat {
            let offset = indices.isEmpty ? 0 : height + spacing
            indices.append(index)
            height = offset + newHeight
            return offset
        }
    }

    private func items(from subviews: Subviews) -> [Item] {
        subviews.map { subview in
            Item(column: subview[ReflowColumnKey.self]) { width in
                subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            }
        }
    }

    private func resolvedWidth(for proposal: ProposedViewSize, subviews: Subviews) -> CGFloat {
        if let width = proposal.width, width.isFinite { return width }
        let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        return 2 * widest + columnSpacing
    }
}

// MARK: - Readable widths

private struct ReadableFormWidth: ViewModifier {
    @State private var margin: CGFloat = 0

    func body(content: Content) -> some View {
        content
            // Not `contentMargins`: a `List` measures those from under the sidebar.
            .safeAreaPadding(.horizontal, margin)
            .onGeometryChange(for: CGFloat.self) { proxy in
                AdaptiveLayout.formMargin(in: proxy.size.width)
            } action: { newMargin in
                margin = newMargin
            }
    }
}

extension View {
    /// Centers content in a column no wider than `maxWidth`.
    func centeredColumn(maxWidth: CGFloat = AdaptiveLayout.readableWidth) -> some View {
        frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
    }

    /// Caps the row width of a `Form` or `List`. The whole width still scrolls.
    @ViewBuilder
    func readableFormWidth() -> some View {
#if os(macOS)
        self
#else
        modifier(ReadableFormWidth())
#endif
    }

    /// Keeps toolbar actions visible longer than tab destinations in a vertical bar.
    @ViewBuilder
    func prefersToolbarItemsInVerticalBar() -> some View {
#if os(iOS) && compiler(>=6.4.4)
        if #available(iOS 27.1, *) {
            self.toolbarVerticalCompressionBehavior(.prefersToolbarItems)
        } else {
            self
        }
#else
        self
#endif
    }

    /// Keeps standard horizontal bars where a vertical bar would cost more space than it saves.
    @ViewBuilder
    func disablesVerticalToolbar() -> some View {
#if os(iOS) && compiler(>=6.4.4)
        if #available(iOS 27.1, *) {
            self.toolbarVerticalBehavior(.disabled)
        } else {
            self
        }
#else
        self
#endif
    }
}

// MARK: - Vertical toolbar content

extension ToolbarContent {
    /// Keeps wide or multi-state toolbar items on a horizontal bar.
    @ToolbarContentBuilder
    func horizontalBarOnly() -> some ToolbarContent {
#if os(iOS) && compiler(>=6.4.4)
        if #available(iOS 27.1, *) {
            self.axisBehavior(.horizontalOnly)
        } else {
            self
        }
#else
        self
#endif
    }

    /// Keeps important actions visible longer before overflowing.
    @ToolbarContentBuilder
    func highToolbarVisibilityPriority() -> some ToolbarContent {
#if os(iOS) && compiler(>=6.4)
        if #available(iOS 27.0, *) {
            self.visibilityPriority(.high)
        } else {
            self
        }
#else
        self
#endif
    }
}

#Preview("Two columns", traits: .fixedLayout(width: 900, height: 400)) {
    TwoColumnReflow(spacing: Spacing.large) {
        Image(systemName: "sparkles").font(.largeTitle).reflowColumn(.leading)
        Text("Beside the image when wide, below it when narrow.").reflowColumn(.trailing)
    }
}
