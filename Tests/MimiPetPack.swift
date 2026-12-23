import AppKit
import SwiftUI

/// Orca 1.4.318 and Codex share the nine strips. Keep the frame counts
/// compatible even on clients which ignore explicit timing information.
@MainActor @main struct MimiPetPack {
    static let clips: [(String, [Int])] = [
        ("idle", [930, 560, 115, 140, 690, 1040]),
        ("running-right", Array(repeating: 99, count: 8)),
        ("running-left", Array(repeating: 99, count: 8)),
        ("waving", [150, 115, 145, 190]),
        ("jumping", [160, 90, 145, 105, 175]),
        ("failed", [160, 170, 135, 130, 160, 220, 175, 210]),
        ("waiting", [290, 135, 140, 190, 235, 320]),
        ("running", Array(repeating: 87, count: 6)),
        ("review", [210, 190, 165, 200, 215, 290]),
    ]

    static func paint(_ b: MSketch, row: Int, index i: Int) {
        let fraction = Double(i) / Double(clips[row].1.count)
        let cycle = 2 * Double.pi * fraction
        let turn = sin(cycle)
        var time = 1.1 + 1.05 * fraction
        var pose = MimiPose.curious
        var age = time
        var gaze = CGPoint(x: 0.28 * turn, y: -0.14)
        var play = MimiPlayFrame()
        var gait = MimiGait()
        var blink = 0.0
        var floor = 190.0
        var scale = 0.99
        var center = 84.0
        switch row {
        case 0:
            time = 0.56 + 3.17 * fraction
            gaze = CGPoint(x: 0.36 * turn, y: -0.1 + 0.13 * cos(cycle))
            blink = [0, 0.06, 1, 0.3, 0, 0][i]
        case 1, 2:
            gait = MimiGait(
                amount: 1, direction: row == 1 ? 1 : -1, travel: fraction * MimiGait.stride * MimiGait.scale, motion: 1)
            center = row == 1 ? 95 : 97
            scale = 0.76
            gaze = CGPoint(x: 0.74 * gait.direction, y: 0)
        case 3:
            pose = .bat
            age = [0.035, 0.20, 0.37, 0.57][i]
            gaze = CGPoint(x: 0.18 * turn, y: -0.24)
        case 4:
            let up = [0.0, 0.55, 1.0, 0.50, 0.0][i]
            floor -= 29 * up
            scale = 0.925
            play.lift = 0.88 * up
            play.compression = [0.95, 0, 0, 0, 1.25][i]
            play.swing = 0.25 * turn
            gaze = CGPoint(x: 0.18 * turn, y: -0.75 + 1.42 * fraction)
        case 5:
            pose = .watching
            play.compression = 0.68 - 0.45 * cos(cycle)
            gaze = CGPoint(x: -0.3 * turn, y: 0.44)
            blink = [0, 0.27, 1, 0.96, 0.46, 0.12, 0.0, 0][i]
        case 6:
            pose = .waiting
            gaze = CGPoint(x: 0.36 + 0.18 * turn, y: -0.39)
            age = fraction * 1.15
        case 7:
            pose = .typing
            time = 0.52 + 2 * Double.pi * fraction / 12.7
            gaze = CGPoint(x: 0.17 * turn, y: 0.42)
        default:
            center = 88
            pose = .curious
            gaze = CGPoint(x: -0.66 + 0.20 * cos(cycle), y: 0.22 + 0.12 * turn)
        }
        let cat = MimiDrawing(
            pose: pose, time: time, elapsed: age, gaze: gaze, headDirection: gaze,
            play: play, slowBlink: blink, gait: gait)
        cat.draw(b.joint(center, floor, 0, scale))
        if row == 5 || row == 6 {
            let mark = b.joint(156, 40 + 3 * turn, 7 * turn)
            mark.dot(0, 0, 18, 18, Color(ink: row == 5 ? 0xD55A49 : 0x1D796B), .white, 2.5)
            if row == 5 {
                mark.line(0, -9, [[0, 1]], .white, 4)
            } else {
                mark.line(-5, -5, [[-5, -13, 6, -12, 5, -5], [4, -1, 0, -2, 0, 2]], .white, 3.3)
            }
            mark.dot(0, 8, 2.25, 2.25, .white)
        }
        if row == 8 {
            let lens = b.joint(42 + 7 * turn, 109 + 4 * cos(cycle), -6 + 5 * turn)
            lens.line(-11, 13, [[-23, 29]], Color(ink: 0x643F2F), 10)
            lens.line(-11, 13, [[-23, 29]], Color(ink: 0xF3BD82), 5.5)
            lens.dot(0, 0, 18, 18, Color(ink: 0xCFF7FB, 0.42), Color(ink: 0x175E5C), 5)
            lens.dot(0, 0, 15, 15, nil, .white.opacity(0.90), 1.4)
            lens.line(-11, 0, [[-10, -9, -5, -10]], .white, 3.2)
        }
    }

    static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let sheet = Canvas { context, _ in
            let root = MSketch(g: context)
            for (row, clip) in clips.enumerated() {
                for i in clip.1.indices {
                    paint(root.joint(Double(i * 192), Double(row * 208)), row: row, index: i)
                }
            }
        }.frame(width: 1536, height: 1872)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 1
        guard let image = renderer.cgImage,
            let bytes = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { fatalError("atlas") }
        try bytes.write(to: out.appendingPathComponent("sheet.png"), options: .atomic)
        var animations = [String: Any]()
        for (row, clip) in clips.enumerated() {
            animations[clip.0] = ["row": row, "frames": clip.1.count, "frameDurationsMs": clip.1] as [String: Any]
        }
        let fields: [String: Any] = [
            "id": "xiaoxie-mimi", "displayName": "咪咪", "description": "来自“\(AppIdentity.name)”的橘猫咪咪。陪你敲键盘，等你时会抬头张望。",
            "spritesheetPath": "spritesheet.webp", "frame": ["width": 192, "height": 208],
            "fps": 8, "defaultAnimation": "idle", "animations": animations,
        ]
        try JSONSerialization.data(withJSONObject: fields, options: [.prettyPrinted, .sortedKeys])
            .write(to: out.appendingPathComponent("pet.json"), options: .atomic)
    }
}
