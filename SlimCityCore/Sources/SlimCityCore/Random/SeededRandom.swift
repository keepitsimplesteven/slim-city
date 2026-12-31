import Foundation

/// FNV-1a over UTF-8, then SplitMix64. The same output on every device and run,
/// which `Hasher` and `SystemRandomNumberGenerator` do not give (design 2.1).
/// Seeds are plain strings such as `"missions|2026-12-30"`.
public struct SeededRandom: Sendable {
    private var state: UInt64

    public init(seed: String) {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in seed.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        state = hash
    }

    public mutating func nextUInt64() -> UInt64 {
        state = state &+ 0x9e37_79b9_7f4a_7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        return z ^ (z >> 31)
    }

    /// 0 up to but not including 1, from the top 53 bits.
    public mutating func unit() -> Decimal {
        let bits = nextUInt64() >> 11
        return Decimal(bits) / Decimal(UInt64(1) << 53)
    }

    /// A whole number in the range. Modulo bias is below 2^-50 for any range here.
    public mutating func int(in range: ClosedRange<Int>) -> Int {
        let span = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(nextUInt64() % span)
    }

    /// Fisher-Yates.
    public mutating func shuffle<T>(_ items: [T]) -> [T] {
        var result = items
        guard result.count > 1 else { return result }
        for i in stride(from: result.count - 1, to: 0, by: -1) {
            result.swapAt(i, int(in: 0...i))
        }
        return result
    }
}
