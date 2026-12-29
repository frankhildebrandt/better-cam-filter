import Testing
@testable import BetterCamCore

struct PixelComponentsTests {
    private let labels: [UInt8] = [
        0, 0, 1, 0, 2, 0, 3,
        3, 3, 0, 1, 2, 0, 0,
        1, 0, 1, 0, 1, 3, 3,
        1, 1, 1, 0, 0, 0, 0
    ]

    @Test func joinsDiagonalsWithinOneLabelWithoutWrappingAtRowEdges() {
        let regions = PixelComponents.regions(labels, width: 7, height: 4)
        #expect(regions == [[2, 10, 16, 18, 21, 22, 23, 14], [4, 11], [6], [7, 8], [19, 20]])
    }

    @Test func shapeChecksCanDiscardRegionsBeforeExpandingTheirRuns() {
        let regions = PixelComponents.compactMap(labels, width: 7, height: 4) { region in
            region.count == 2 ? region : nil
        }
        #expect(regions.map(\.label) == [2, 3, 3])
        #expect(regions.map(\.pixels) == [[4, 11], [7, 8], [19, 20]])
        #expect(regions.map(\.length) == [2, 2, 2])
        #expect(regions.map(\.left) == [4, 0, 5])
        #expect(regions.map(\.right) == [4, 1, 6])
        #expect(regions.map(\.top) == [0, 1, 2])
        #expect(regions.map(\.bottom) == [1, 1, 2])
    }

    @Test func acceptsSingleRowsAndColumnsAndRejectsMismatchedDimensions() {
        let line: [UInt8] = [1, 1, 0, 2, 1]
        #expect(PixelComponents.regions(line, width: 1, height: 5) == [[0, 1], [3], [4]])
        #expect(PixelComponents.regions(line, width: 5, height: 1) == [[0, 1], [3], [4]])
        #expect(PixelComponents.regions(line, width: 0, height: 1).isEmpty)
        #expect(PixelComponents.regions(line, width: 2, height: 2).isEmpty)
    }
}
