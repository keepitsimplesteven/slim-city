import Foundation
import Testing
@testable import SlimCityCore

@Suite("Allocator (R4)")
struct AllocatorTests {
    private func items(_ specs: [(Decimal, Decimal)]) -> [Allocator.Item] {
        specs.map { Allocator.Item(id: UUID(), weight: $0.0, cap: $0.1) }
    }
    private let big: Decimal = 1_000_000

    @Test("an even split")
    func even() {
        let r = Allocator.split(90, among: items([(1, big), (1, big), (1, big)]), precision: 3)
        #expect(r.shares == [30, 30, 30])
        #expect(r.leftover == 0)
    }

    @Test("a weighted split 2:1:0 gives the zero-weight item nothing")
    func weighted() {
        let r = Allocator.split(60, among: items([(2, big), (1, big), (0, big)]), precision: 3)
        #expect(r.shares == [40, 20, 0])
        #expect(r.leftover == 0)
    }

    @Test("a cap forces a redistribution (example C)")
    func capRedistributes() {
        let r = Allocator.split(60, among: items([(2, 30), (1, 100), (0, 100)]), precision: 3)
        #expect(r.shares == [30, 30, 0])
        #expect(r.leftover == 0)
    }

    @Test("every item capped gives the leftover")
    func allCapped() {
        let r = Allocator.split(60, among: items([(2, 30), (1, 10)]), precision: 3)
        #expect(r.shares == [30, 10])
        #expect(r.leftover == 20)
    }

    @Test("zero weights give everything to the leftover; zero cap gets nothing")
    func zeros() {
        let a = Allocator.split(50, among: items([(0, big), (0, big)]), precision: 3)
        #expect(a.shares == [0, 0])
        #expect(a.leftover == 50)
        let b = Allocator.split(50, among: items([(1, 0), (1, big)]), precision: 3)
        #expect(b.shares == [0, 50])
        let c = Allocator.split(50, among: [], precision: 3)
        #expect(c.leftover == 50)
    }

    @Test("rounding remainders go by largest remainder, ties by placement order")
    func remainders() {
        let r = Allocator.split(1, among: items([(1, big), (1, big), (1, big)]), precision: 3)
        #expect(r.shares == [Decimal(string: "0.334")!, Decimal(string: "0.333")!, Decimal(string: "0.333")!])
        #expect(r.leftover == 0)
        let w = Allocator.split(1, among: items([(1, big), (2, big)]), precision: 3)
        #expect(w.shares == [Decimal(string: "0.333")!, Decimal(string: "0.667")!])
    }

    @Test("a remainder unit never passes a cap")
    func remainderCap() {
        let cap = Decimal(string: "0.333")!
        let r = Allocator.split(1, among: items([(1, cap), (1, cap), (1, cap)]), precision: 3)
        #expect(r.shares == [cap, cap, cap])
        #expect(r.leftover == Decimal(string: "0.001")!)
    }

    @Test("the same input gives the same output twice")
    func deterministic() {
        let list = items([(3, 7), (1, big), (2, 4), (5, big)])
        #expect(Allocator.split(Decimal(string: "37.1234")!, among: list, precision: 3)
                == Allocator.split(Decimal(string: "37.1234")!, among: list, precision: 3))
    }

    @Test("many seeded random cases: sum is exact, caps hold, zero weights get nothing")
    func property() {
        var seed: UInt64 = 0x5EED
        func next(_ n: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 33) % UInt64(n))
        }
        for _ in 0..<500 {
            let count = 1 + next(5)
            let list = (0..<count).map { _ in
                Allocator.Item(id: UUID(), weight: Decimal(next(5)), cap: Decimal(next(4000)) / 100)
            }
            let amount = Decimal(next(100_000)) / 1000
            let precision = next(4)
            let r = Allocator.split(amount, among: list, precision: precision)
            #expect(r.shares.reduce(0, +) + r.leftover == amount)
            #expect(r.leftover >= 0)
            for (share, item) in zip(r.shares, list) {
                #expect(share >= 0 && share <= item.cap)
                if item.weight == 0 { #expect(share == 0) }
            }
        }
    }
}
