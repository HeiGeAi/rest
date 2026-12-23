import AppKit
import Foundation

struct Manifest: Decodable {
    struct Size: Decodable {
        let width: Int
        let height: Int
    }
    struct Strip: Decodable {
        let row: Int
        let frames: Int
        let frameDurationsMs: [Int]
    }
    let id: String
    let displayName: String
    let description: String
    let spritesheetPath: String
    let frame: Size
    let defaultAnimation: String
    let fps: Double
    let animations: [String: Strip]
}
func require(_ ok: Bool, _ message: String) {
    if !ok {
        print("Pet check failed:", message)
        exit(1)
    }
}
let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let fm = FileManager.default
let atlas = dir.appendingPathComponent("spritesheet.webp")
let manifest = dir.appendingPathComponent("pet.json")
require(fm.fileExists(atPath: manifest.path) && fm.fileExists(atPath: atlas.path), "Mimi bundle incomplete")
for f in [dir, manifest, atlas] {
    let values = try f.resourceValues(forKeys: [.isSymbolicLinkKey])
    require(values.isSymbolicLink == false, "unexpected symlink")
}
let data = try Data(contentsOf: manifest)
let model = try JSONDecoder().decode(Manifest.self, from: data)
let sheet = try Data(contentsOf: atlas)
require(data.count < 65536 && sheet.count < 64 * 1024 * 1024 && model.displayName == "咪咪", "manifest size or title")
require(model.spritesheetPath == atlas.lastPathComponent && model.defaultAnimation == "idle", "frame settings")
require(model.frame.width == 192 && model.frame.height == 208 && model.fps > 0 && model.fps <= 60, "frame size")
let spec = [
    ("idle", 6), ("running-right", 8), ("running-left", 8), ("waving", 4), ("jumping", 5),
    ("failed", 8), ("waiting", 6), ("running", 6), ("review", 6),
]
let w = 192
let h = 208
let image = NSBitmapImageRep(data: sheet)?.cgImage
require(image?.width == 8 * w && image?.height == spec.count * h, "WebP dimensions")
let pixels = UnsafeMutablePointer<UInt8>.allocate(capacity: 8 * w * spec.count * h * 4)
defer { pixels.deallocate() }
let cg = CGContext(
    data: pixels, width: 8 * w, height: spec.count * h, bitsPerComponent: 8, bytesPerRow: w * 8 * 4,
    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
cg.clear(CGRect(x: 0, y: 0, width: w * 8, height: h * spec.count))
cg.draw(image!, in: CGRect(x: 0, y: 0, width: w * 8, height: h * spec.count))
var total = 0
for (row, (name, n)) in spec.enumerated() {
    let record = model.animations[name]!
    let times = record.frameDurationsMs
    require(
        record.row == row && record.frames == n && times.count == n && times.allSatisfy { (1...60000).contains($0) },
        name)
    var masks = Set<[Int]>()
    for i in 0..<8 {
        var area = 0
        var edge = max(w, h)
        var details = [0, 0, 0, 0, 0]
        for y in 0..<h {
            for x in 0..<w {
                let at = ((row * h + y) * w * 8 + i * w + x) * 4
                if pixels[at + 3] > 1 {
                    area += 1
                    edge = min(edge, x, y, w - x - 1, h - y - 1)
                    details[0] += x
                    details[1] += y
                    details[2] += Int(pixels[at])
                    details[3] += Int(pixels[at + 1])
                    details[4] += Int(pixels[at + 2])
                }
            }
        }
        if i >= n {
            require(area == 0, "Unused cell \(row),\(i) must be blank")
            continue
        }
        require(area > 6200 && area < 31000, "\(row),\(i) coverage \(area)")
        require(edge >= 3, "\(row),\(i) edge clearance \(edge)")
        total += 1
        masks.insert(details)
    }
    require(masks.count >= max(3, n - 1), "too many duplicate frames in \(name)")
}
require(total == 57 && model.animations.count == 9, "unexpected layout")
print(
    "Orca Mimi bundle: 9 animations, 57 occupied frames, 15 clear cells, WebP 1536x1872, margins, timing and poses passed"
)
