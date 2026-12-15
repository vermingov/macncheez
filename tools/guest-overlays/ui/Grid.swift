// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import SwiftUI

// A row writes one shared identity across the subviews of its content.
// An untagged child instead occupies a full-width row of its own.
private final class Row {
    let alignment: VerticalAlignment?
    init(_ alignment: VerticalAlignment?) { self.alignment = alignment }
}
private enum RowKey: LayoutValueKey {
    static var defaultValue: Row? { nil }
}
private enum ColumnsKey: LayoutValueKey {
    static var defaultValue: Int { 1 }
}
private enum AlignmentKey: LayoutValueKey {
    static var defaultValue: HorizontalAlignment? { nil }
}

public struct GridRow<Content: View>: View {
    private let content: Content
    private let row: Row
    public init(alignment: VerticalAlignment? = nil, content: () -> Content) {
        self.content = content()
        row = Row(alignment)
    }
    public var body: some View { content.layoutValue(key: RowKey.self, value: row) }
}

private enum UnsizedKey: LayoutValueKey {
    static var defaultValue: Axis.Set { [] }
}
public struct _GridCellSizeModifier: ViewModifier {
    fileprivate var columns: Int?
    fileprivate var unsized: Axis.Set?
    public func body(content: _ViewModifier_Content<Self>) -> some View {
        if let columns {
            return AnyView(content.layoutValue(key: ColumnsKey.self, value: max(1, columns)))
        }
        return AnyView(content.layoutValue(key: UnsizedKey.self, value: unsized ?? []))
    }
}
public struct _GridAlignmentModifier: ViewModifier {
    fileprivate let guide: HorizontalAlignment
    public func body(content: _ViewModifier_Content<Self>) -> some View {
        content.layoutValue(key: AlignmentKey.self, value: guide)
    }
}
extension View {
    public func gridCellColumns(_ count: Int) -> some View {
        modifier(_GridCellSizeModifier(columns: count))
    }
    public func gridCellUnsizedAxes(_ axes: Axis.Set) -> some View {
        modifier(_GridCellSizeModifier(unsized: axes))
    }
    public func gridColumnAlignment(_ guide: HorizontalAlignment) -> some View {
        modifier(_GridAlignmentModifier(guide: guide))
    }
}

public struct Grid<Content: View>: View {
    private let layout: GridLayout
    private let content: Content

    public init(alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil,
                verticalSpacing: CGFloat? = nil, content: () -> Content) {
        layout = GridLayout(alignment: alignment, horizontalSpacing: horizontalSpacing,
                            verticalSpacing: verticalSpacing)
        self.content = content()
    }

    public var body: some View { _VariadicView.Tree(_LayoutRoot(layout)) { content } }
}

package struct GridCell {
    let row: Int
    let span: Int   // Zero denotes an ungrouped full-width child.
    package let size: CGSize
    var horizontal: HorizontalAlignment?
    var vertical: VerticalAlignment?
    package init(row: Int, span: Int, size: CGSize, horizontal: HorizontalAlignment? = nil,
                 vertical: VerticalAlignment? = nil) {
        self.row = row
        self.span = span
        self.size = size
        self.horizontal = horizontal
        self.vertical = vertical
    }
}

package struct GridPlan {
    package let size: CGSize
    package let frames: [CGRect]
}

public struct GridLayout: Layout {
    public typealias AnimatableData = EmptyAnimatableData
    public typealias Cache = Void
    public var alignment: Alignment
    public var horizontalSpacing: CGFloat?
    public var verticalSpacing: CGFloat?

    public init(alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil,
                verticalSpacing: CGFloat? = nil) {
        self.alignment = alignment
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    public func makeCache(subviews: LayoutSubviews) {}

    private func cells(_ views: LayoutSubviews) -> [GridCell] {
        var cells: [GridCell] = []
        var previous: Row?
        var index = -1
        for i in views.startIndex..<views.endIndex {
            let item = views[i]
            let row = item[RowKey.self]
            if row == nil || row !== previous { index += 1 }
            previous = row
            let unsized = item[UnsizedKey.self]
            // Ask for the minimum along excluded axes to keep a flexible
            // child from inflating its column or row.
            let dimension = ProposedViewSize(width: unsized.contains(.horizontal) ? CGFloat(0) : nil,
                                             height: unsized.contains(.vertical) ? CGFloat(0) : nil)
            cells.append(GridCell(row: index, span: row == nil ? 0 : item[ColumnsKey.self],
                                  size: item.sizeThatFits(dimension),
                                  horizontal: item[AlignmentKey.self], vertical: row?.alignment))
        }
        return cells
    }

    private func measure(_ views: LayoutSubviews, width: Double?) -> GridPlan {
        let items = cells(views)
        var x = 0.0, y = 0.0
        if items.count > 1 {
            for i in 1..<items.count {
                let left = views[views.startIndex + i - 1].spacing
                let right = views[views.startIndex + i].spacing
                if items[i-1].row == items[i].row {
                    x = max(x, left.distance(to: right, along: .horizontal).native)
                } else {
                    y = max(y, left.distance(to: right, along: .vertical).native)
                }
            }
        }
        return plan(items, proposedWidth: width, preferredX: x, preferredY: y) { index, available in
            let view = views[views.startIndex + index]
            let height = view[UnsizedKey.self].contains(.vertical) ? CGFloat(0) : nil
            return view.sizeThatFits(ProposedViewSize(width: CGFloat(available), height: height))
        }
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: LayoutSubviews,
                             cache: inout Void) -> CGSize {
        measure(subviews, width: proposal.width?.native).size
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: LayoutSubviews,
                              cache: inout Void) {
        let grid = measure(subviews, width: bounds.size.width)
        for (i, frame) in grid.frames.enumerated() {
            let point = CGPoint(x: bounds.origin.x + frame.origin.x, y: bounds.origin.y + frame.origin.y)
            subviews[subviews.startIndex + i].place(at: point, anchor: .topLeading, proposal:
                ProposedViewSize(width: CGFloat(frame.size.width), height: CGFloat(frame.size.height)))
        }
    }

    package func plan(_ items: [GridCell], proposedWidth: Double?, preferredX: Double, preferredY: Double,
              fit: (Int, Double) -> CGSize) -> GridPlan {
        guard let last = items.last else { return GridPlan(size: CGSize(), frames: []) }
        let dx = horizontalSpacing?.native ?? preferredX
        let dy = verticalSpacing?.native ?? preferredY
        var columns = 1, column = 0, previous = -1
        var starts: [Int] = []
        for item in items {
            if item.row != previous { column = 0; previous = item.row }
            starts.append(column)
            column += item.span
            columns = max(columns, column)
        }
        var widths = Array(repeating: 0.0, count: columns)
        var guides = Array(repeating: alignment.horizontal, count: columns)
        var heights = Array(repeating: 0.0, count: last.row + 1)
        func range(_ i: Int) -> Range<Int> {
            items[i].span == 0 ? 0..<columns : starts[i]..<(starts[i] + items[i].span)
        }
        func available(_ cells: Range<Int>) -> Double {
            widths[cells].reduce(0, +) + Double(cells.count - 1) * dx
        }
        // Establish individual columns before distributing a spanning
        // child's extra width. This keeps small spanning cells from
        // inflating a row that already has enough room.
        for (i, item) in items.enumerated() where item.span == 1 {
            widths[starts[i]] = max(widths[starts[i]], item.size.width)
            if let guide = item.horizontal { guides[starts[i]] = guide }
        }
        for (i, item) in items.enumerated() where item.span != 1 {
            let cells = range(i)
            let deficit = item.size.width - available(cells)
            if deficit > 0 {
                for j in cells { widths[j] += deficit / Double(cells.count) }
            }
        }
        let total = widths.reduce(0, +)
        if let proposedWidth, proposedWidth.isFinite, total > 0 {
            let room = max(0, proposedWidth - Double(columns - 1) * dx)
            if room < total { widths = widths.map { $0 * room / total } }
        }
        var sizes: [CGSize] = []
        for (i, item) in items.enumerated() {
            let size = fit(i, max(0, available(range(i))))
            sizes.append(size)
            heights[item.row] = max(heights[item.row], size.height)
        }
        func positions(_ lengths: [Double], _ gap: Double) -> [Double] {
            var result = [0.0]
            for length in lengths { result.append(result[result.count-1] + length + gap) }
            return result
        }
        let xs = positions(widths, dx), ys = positions(heights, dy)
        var frames: [CGRect] = []
        for (i, item) in items.enumerated() {
            let size = sizes[i]
            let h = item.span == 1 ? guides[starts[i]] : alignment.horizontal
            let v = item.vertical ?? alignment.vertical
            let slackX = available(range(i)) - size.width
            let slackY = heights[item.row] - size.height
            let x = xs[starts[i]] + (h == .leading ? 0 : h == .trailing ? slackX : slackX / 2)
            let y = ys[item.row] + (v == .top ? 0 : v == .bottom ? slackY : slackY / 2)
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
        }
        return GridPlan(size: CGSize(width: xs[columns] - dx, height: ys[heights.count] - dy), frames: frames)
    }
}
