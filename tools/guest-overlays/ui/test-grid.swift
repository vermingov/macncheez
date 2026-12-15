// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import SwiftUI
import UIAdditions

private func layoutType<L: Layout>(_ value: L) { _ = L.layoutProperties }
private func viewType<V: View>(_ value: V) { _ = value.body }

@main struct CheckGrid {
    static func main() {
        let grid = GridLayout(alignment: .bottomTrailing, horizontalSpacing: CGFloat(4),
                              verticalSpacing: CGFloat(2))
        layoutType(grid)
        let row = GridRow { EmptyView() }
        viewType(row)
        viewType(Grid { row })
        func cell(_ row: Int, _ span: Int, _ width: Double, _ height: Double) -> GridCell {
            GridCell(row: row, span: span, size: CGSize(width: width, height: height))
        }
        let items = [cell(0, 1, 10, 4), cell(0, 1, 20, 6), cell(1, 1, 18, 8),
                     cell(1, 1, 8, 2), cell(2, 0, 46, 3), cell(3, 2, 22, 8)]
        let plan = grid.plan(items, proposedWidth: nil, preferredX: 0, preferredY: 0) { i, _ in items[i].size }
        precondition(plan.size.width == 46 && plan.size.height == 31)
        precondition(plan.frames[0].origin.x == 10 && plan.frames[0].origin.y == 2)
        precondition(plan.frames[1].origin.x == 26 && plan.frames[1].origin.y == 0)
        precondition(plan.frames[3].origin.x == 38 && plan.frames[3].origin.y == 14)
        precondition(plan.frames[4].origin.x == 0 && plan.frames[4].origin.y == 18)
        precondition(plan.frames[5].origin.x == 24 && plan.frames[5].origin.y == 23)
        let small = grid.plan(items, proposedWidth: 25, preferredX: 0, preferredY: 0) { i, width in
            CGSize(width: width, height: items[i].size.height)
        }
        precondition(small.frames[0].size.width == 10 && small.frames[1].size.width == 11)
        precondition(small.frames[4].size.width == 25 && small.frames[5].size.width == 25)
        let empty = grid.plan([], proposedWidth: nil, preferredX: 0, preferredY: 0) { _, _ in
            preconditionFailure("empty layout requested a cell")
        }
        precondition(empty.frames.isEmpty && empty.size.width == 0 && empty.size.height == 0)
        print("SwiftUI grid and row construction, sizing, alignment, spacing and spans passed")
    }
}
