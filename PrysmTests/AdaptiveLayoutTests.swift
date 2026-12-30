//
//  AdaptiveLayoutTests.swift
//  PrysmTests
//

import CoreGraphics
import Testing
@testable import Prysm

struct AdaptiveLayoutTests {

    private let layout = TwoColumnLayout(rowSpacing: 10, columnSpacing: 20)

    private func item(_ column: ReflowColumn?, height: CGFloat) -> TwoColumnLayout.Item {
        TwoColumnLayout.Item(column: column) { _ in height }
    }

    // MARK: - Width decisions

    @Test("Two columns need room for both columns and the gap", arguments: [
        (0, false), (402, false), (543, false), (544, true), (1000, true)
    ] as [(CGFloat, Bool)])
    func fitsTwoColumns(width: CGFloat, expected: Bool) {
        #expect(AdaptiveLayout.fitsTwoColumns(in: width) == expected)
    }

    @Test("Narrow forms get no extra margin", arguments: [0, 402, 720] as [CGFloat])
    func narrowFormMargin(width: CGFloat) {
        #expect(AdaptiveLayout.formMargin(in: width) == 0)
    }

    @Test("Wide forms are centered at the maximum width", arguments: [800, 1056, 1376] as [CGFloat])
    func wideFormMargin(width: CGFloat) {
        let margin = AdaptiveLayout.formMargin(in: width)
        #expect(width - 2 * margin == AdaptiveLayout.formWidth)
    }

    // MARK: - Two-column frames

    @Test("The shorter column is centered beside the taller one")
    func columnsShareTheWidth() {
        let frames = layout.frames(for: [item(.leading, height: 40), item(.trailing, height: 100)], in: 220)

        #expect(frames == [
            CGRect(x: 0, y: 30, width: 100, height: 40),
            CGRect(x: 120, y: 0, width: 100, height: 100)
        ])
    }

    @Test("Views in one column stack with the row spacing, in any order")
    func columnsStackIndependently() {
        let frames = layout.frames(
            for: [item(.leading, height: 20), item(.trailing, height: 70), item(.leading, height: 40)],
            in: 220
        )

        #expect(frames.map(\.minY) == [0, 0, 30])
        #expect(frames.map(\.minX) == [0, 120, 0])
    }

    @Test("A view without a column spans the width and separates the columns around it")
    func fullWidthViewSeparatesColumns() {
        let frames = layout.frames(
            for: [
                item(nil, height: 10),
                item(.leading, height: 20), item(.trailing, height: 50),
                item(nil, height: 30),
                item(.leading, height: 5)
            ],
            in: 220
        )

        #expect(frames[0] == CGRect(x: 0, y: 0, width: 220, height: 10))
        #expect(frames[1].minY == 35)
        #expect(frames[2].minY == 20)
        #expect(frames[3] == CGRect(x: 0, y: 80, width: 220, height: 30))
        #expect(frames[4].minY == 120)
    }

    @Test("Heights are measured at the width each view gets")
    func heightsUseTheColumnWidth() {
        let echo = { (column: ReflowColumn?) in TwoColumnLayout.Item(column: column) { $0 } }
        let frames = layout.frames(for: [echo(nil), echo(.leading)], in: 220)

        #expect(frames.map(\.height) == [220, 100])
    }

    @Test("No views, or no width, give no negative sizes")
    func degenerateInput() {
        #expect(layout.frames(for: [], in: 220).isEmpty)
        #expect(layout.frames(for: [item(.leading, height: 10)], in: 0).map(\.width) == [0])
        #expect(!AdaptiveLayout.fitsTwoColumns(in: .nan))
        #expect(!AdaptiveLayout.fitsTwoColumns(in: -.infinity))
        #expect(AdaptiveLayout.formMargin(in: .nan) == 0)
        #expect(AdaptiveLayout.formMargin(in: -100) == 0)
    }
}
