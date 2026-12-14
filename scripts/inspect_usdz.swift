// Lists the node names in a USDZ, with the triangle count under each.
// Build tooling only. Task 6.2 uses it to check that the OBJ -> USDZ route keeps
// the `stage1` .. `stage4` node names the stage renderer looks for.
//   swiftc scripts/inspect_usdz.swift -o inspect_usdz && ./inspect_usdz model.usdz
import Foundation
import SceneKit

guard CommandLine.arguments.count == 2 else {
    print("usage: inspect_usdz model.usdz")
    exit(2)
}
let scene = try SCNScene(url: URL(fileURLWithPath: CommandLine.arguments[1]), options: nil)

func triangles(_ node: SCNNode) -> Int {
    var total = 0
    if let g = node.geometry {
        for e in g.elements { total += e.primitiveCount }
    }
    for c in node.childNodes { total += triangles(c) }
    return total
}

func dump(_ node: SCNNode, _ depth: Int) {
    let name = node.name ?? "(unnamed)"
    print(String(repeating: "  ", count: depth) + name + "  triangles=\(triangles(node))" + (node.geometry != nil ? "  [mesh]" : ""))
    for c in node.childNodes { dump(c, depth + 1) }
}
dump(scene.rootNode, 0)
