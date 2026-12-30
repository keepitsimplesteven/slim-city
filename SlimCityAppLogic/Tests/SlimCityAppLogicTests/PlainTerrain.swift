import Foundation
import SlimCityCore

private struct PlainTerrainError: Error {}

extension GameData {
    /// The bundled data with an all-plains map. Tests of other rules can then
    /// place any building anywhere, without caring about the real layout.
    ///
    /// It reads the data file from the Core package next to this one, swaps the
    /// terrain rows in the JSON text, and decodes it. It does not parse and
    /// re-write the numbers, which would turn exact decimals into doubles.
    static func loadAllPlains(file: StaticString = #filePath) throws -> GameData {
        let packageRoot = URL(fileURLWithPath: "\(file)").deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let url = packageRoot.deletingLastPathComponent()
            .appendingPathComponent("SlimCityCore/Sources/SlimCityCore/Resources/game-data.json")
        var text = try String(contentsOf: url, encoding: .utf8)
        let side = try GameData.load().terrain.rows.count
        let plain = (0..<side).map { _ in "\"" + String(repeating: "P", count: side) + "\"" }.joined(separator: ",")
        guard let terrain = text.range(of: "\"terrain\""),
              let open = text.range(of: "\"rows\": [", range: terrain.upperBound..<text.endIndex),
              let close = text.range(of: "]", range: open.upperBound..<text.endIndex) else { throw PlainTerrainError() }
        text.replaceSubrange(open.upperBound..<close.lowerBound, with: plain)
        return try GameData.decode(Data(text.utf8))
    }
}
