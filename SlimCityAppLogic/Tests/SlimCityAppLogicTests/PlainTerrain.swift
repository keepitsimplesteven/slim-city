import Foundation
import SlimCityCore

private struct PlainTerrainError: Error {}

extension GameData {
    /// The all-plains rows, plains everywhere except a small pool on the east edge (rows 8 to 10, the
    /// last three columns). It keeps one legal Dock spot at Hall level 3, so the file still validates (R5.5, R12).
    static func plainRows(side: Int) -> [String] {
        (0..<side).map { row in String(repeating: "P", count: side - 3) + ((8...10).contains(row) ? "~~~" : "PPP") }
    }

    /// The same rows as JSON text, for tests that edit the file as text.
    static func plainRowsText(side: Int) -> String {
        plainRows(side: side).map { "\"\($0)\"" }.joined(separator: ",")
    }

    /// The bundled data with an all-plains map (bar one east-edge pool for the Dock). Tests of other rules can then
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
        let plain = plainRowsText(side: side)
        guard let terrain = text.range(of: "\"terrain\""),
              let open = text.range(of: "\"rows\": [", range: terrain.upperBound..<text.endIndex),
              let close = text.range(of: "]", range: open.upperBound..<text.endIndex) else { throw PlainTerrainError() }
        text.replaceSubrange(open.upperBound..<close.lowerBound, with: plain)
        return try GameData.decode(Data(text.utf8))
    }
}
