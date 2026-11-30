import Testing
@testable import SlimCityCore

@Suite("Grid")
struct GridTests {
    private let rules = GridRules(start: 8, growthPerLevel: 1)

    @Test("side is start + 2 x growth x (L - 1)")
    func sides() {
        #expect(Grid.side(rules, hallLevel: 1) == 8)
        #expect(Grid.side(rules, hallLevel: 2) == 10)
        #expect(Grid.side(rules, hallLevel: 5) == 16)
        #expect(Grid.side(rules, hallLevel: 0) == 8)
    }

    @Test("bounds are centered: -side/2 to side/2 - 1")
    func centered() {
        let b = Grid.bounds(rules, hallLevel: 1)
        #expect(b == GridBounds(minColumn: -4, maxColumn: 3, minRow: -4, maxRow: 3))
        #expect(b.contains(GridPosition(column: -4, row: -4)))
        #expect(!b.contains(GridPosition(column: 4, row: 0)))
        #expect(b.side == 8)
    }

    @Test("growth keeps every old cell")
    func growthKeepsCells() {
        for level in 1..<5 {
            let small = Grid.bounds(rules, hallLevel: level)
            let large = Grid.bounds(rules, hallLevel: level + 1)
            for c in [small.minColumn, small.maxColumn] {
                for r in [small.minRow, small.maxRow] {
                    #expect(large.contains(GridPosition(column: c, row: r)))
                }
            }
            #expect(large.side == small.side + 2)
        }
    }

    @Test("a 3x3 covers nine cells from its corner")
    func threeByThree() {
        let cells = Grid.cells(Footprint(w: 3, h: 3), anchor: GridPosition(column: 0, row: 0), rotation: 0)
        #expect(cells.count == 9)
        #expect(Set(cells) == Set((0..<3).flatMap { r in (0..<3).map { GridPosition(column: $0, row: r) } }))
    }

    @Test("a 2x3 turned once covers 3x2 from the same corner")
    func rotated() {
        let anchor = GridPosition(column: 1, row: 1)
        let flat = Grid.cells(Footprint(w: 2, h: 3), anchor: anchor, rotation: 0)
        let turned = Grid.cells(Footprint(w: 2, h: 3), anchor: anchor, rotation: 1)
        #expect(Grid.size(Footprint(w: 2, h: 3), rotation: 1) == (3, 2))
        #expect(flat.map(\.column).max() == 2 && flat.map(\.row).max() == 3)
        #expect(turned.map(\.column).max() == 3 && turned.map(\.row).max() == 2)
        #expect(turned.contains(anchor))
        #expect(Grid.size(Footprint(w: 2, h: 3), rotation: 2) == (2, 3))
        #expect(Grid.size(Footprint(w: 2, h: 3), rotation: 3) == (3, 2))
    }

    @Test("negative cells work")
    func negative() {
        let cells = Grid.cells(Footprint(w: 2, h: 2), anchor: GridPosition(column: -4, row: -3), rotation: 0)
        #expect(Set(cells) == [GridPosition(column: -4, row: -3), GridPosition(column: -3, row: -3),
                               GridPosition(column: -4, row: -2), GridPosition(column: -3, row: -2)])
        #expect(Grid.isInside(cells, Grid.bounds(rules, hallLevel: 1)))
    }

    @Test("a footprint over the edge is outside")
    func edge() {
        let b = Grid.bounds(rules, hallLevel: 1)
        let over = Grid.cells(Footprint(w: 2, h: 2), anchor: GridPosition(column: 3, row: 0), rotation: 0)
        #expect(!Grid.isInside(over, b))
        #expect(Grid.isInside(over, Grid.bounds(rules, hallLevel: 2)))
    }

    @Test("overlap needs a shared cell; touching edges do not overlap")
    func overlap() {
        let a = Grid.cells(Footprint(w: 2, h: 2), anchor: GridPosition(column: 0, row: 0), rotation: 0)
        let touching = Grid.cells(Footprint(w: 2, h: 2), anchor: GridPosition(column: 2, row: 0), rotation: 0)
        let sharing = Grid.cells(Footprint(w: 2, h: 2), anchor: GridPosition(column: 1, row: 1), rotation: 0)
        #expect(!Grid.overlap(a, touching))
        #expect(Grid.overlap(a, sharing))
    }
}
