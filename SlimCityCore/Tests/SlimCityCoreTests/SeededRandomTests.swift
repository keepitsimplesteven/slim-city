import Foundation
import Testing
@testable import SlimCityCore

@Suite("SeededRandom")
struct SeededRandomTests {
    @Test("three seeds give pinned outputs, so a change breaks the build")
    func pinned() {
        var a = SeededRandom(seed: "missions|2026-12-30")
        #expect(a.nextUInt64() == 3_882_022_795_333_063_701)
        #expect(a.nextUInt64() == 17_746_716_506_617_282_471)
        var b = SeededRandom(seed: "wobble|greenmere|food|2026-12-30")
        #expect(b.nextUInt64() == 4_600_946_132_448_887_854)
        #expect(b.nextUInt64() == 8_426_123_272_360_026_480)
        var c = SeededRandom(seed: "offers|2026-12-30")
        #expect(c.nextUInt64() == 11_049_667_690_471_505_437)
        #expect(c.nextUInt64() == 478_791_416_309_745_444)
    }

    @Test("the same seed repeats and another seed differs")
    func repeats() {
        var a = SeededRandom(seed: "x")
        var b = SeededRandom(seed: "x")
        var c = SeededRandom(seed: "y")
        #expect(a.nextUInt64() == b.nextUInt64())
        #expect(a.nextUInt64() != c.nextUInt64())
    }

    @Test("unit stays in 0 up to 1 and int stays in its range")
    func ranges() {
        var r = SeededRandom(seed: "ranges")
        for _ in 0..<500 {
            let u = r.unit()
            #expect(u >= 0 && u < 1)
            #expect((3...5).contains(r.int(in: 3...5)))
        }
        var first = SeededRandom(seed: "missions|2026-12-30")
        #expect(first.unit() == Decimal(1_895_518_943_033_722) / Decimal(UInt64(1) << 53))
    }

    @Test("shuffle is a permutation and is stable for a seed")
    func shuffle() {
        let items = Array(1...10)
        var r = SeededRandom(seed: "shuffle")
        let out = r.shuffle(items)
        #expect(out.sorted() == items)
        var again = SeededRandom(seed: "shuffle")
        #expect(again.shuffle(items) == out)
        var empty = SeededRandom(seed: "e")
        #expect(empty.shuffle([Int]()) == [])
    }
}
