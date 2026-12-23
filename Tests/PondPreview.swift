import AppKit
import SwiftUI

/// Scripted local casts in a sandboxed book. The player receives the same
/// score, tide, physics and sound events as a cursor in the menu bar panel.
extension MimiPreview {
    private struct Cast {
        let origin: CGPoint
        let center: CGPoint
        let radius: Double
        func point(_ u: Double) -> CGPoint {
            let a = u * 1.96 * Double.pi
            return CGPoint(x: center.x + radius * cos(a), y: center.y + radius * sin(a))
        }
        static func choose(_ pond: MoonPond, number: Int, from p: CGPoint) -> Cast {
            if number == 0 { return Cast(origin: p, center: CGPoint(x: 111, y: 135), radius: 62) }
            if number == 1, let fish = pond.fish.first(where: { $0.kind == .thorn }) {
                return Cast(origin: p, center: fish.point, radius: 31)
            }
            let fish = pond.fish.filter { $0.visible && $0.kind != .thorn }
            if let moon = fish.first(where: { $0.kind == .moon }) {
                return Cast(origin: p, center: moon.point, radius: 0)
            }
            var best = 0
            var target = Cast(origin: p, center: fish.first?.point ?? CGPoint(x: 180, y: 156), radius: 0)
            for f in fish {
                for r in [50.0, 74.0, 84.0] {
                    let c = CGPoint(x: max(r + 2, min(358 - r, f.point.x)), y: max(r + 2, min(314 - r, f.point.y)))
                    var estimate = 0
                    for v in pond.fish where v.visible {
                        let d = hypot(c.x - v.point.x, c.y - v.point.y)
                        if v.kind == .thorn && d < r + 13 { estimate -= 900 }
                        if d < r - 5 { estimate += 10 + v.kind.points }
                    }
                    if estimate > best {
                        best = estimate
                        target = Cast(origin: p, center: c, radius: r)
                    }
                }
            }
            return target
        }
    }

    @MainActor static func renderPond() {
        let folder = URL(fileURLWithPath: CommandLine.arguments.last!, isDirectory: true)
        let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 13))!
        let store = DeskStore(folder: folder.appendingPathComponent("fixture"), now: now)
        store.panelVisible = true
        store.tab = .rewards
        precondition(!store.state.pond.welcomeUsed)
        let best = store.state.pond.best
        var game = MoonPond(seed: 29)
        var pointer = CGPoint(x: 309, y: 254)
        var cast = Cast(origin: pointer, center: .zero, radius: 0)
        let frameCount = 876
        var samples = Array(repeating: 0, count: frameCount * 1470)
        var blocked = false
        var paid = 0
        var calls = 0
        func mixSound(_ clip: Data, frame: Int) {
            let bytes = [UInt8](clip.dropFirst(44))
            let start = frame * 1470
            for i in 0..<min(bytes.count / 2, samples.count - start) {
                let value = UInt16(bytes[i * 2]) + (UInt16(bytes[i * 2 + 1]) << 8)
                samples[start + i] += Int(Int16(bitPattern: value))
            }
            calls += 1
        }
        for frame in 0..<frameCount {
            autoreleasepool {
                let running = game.stage == .playing
                game.advance(1.0 / 30)
                if running && game.stage == .finished {
                    mixSound(ArcadeAudio.synthesizedWAVData(for: .victoryFanfare), frame: frame)
                    store.endPondRound()
                }
                let local = frame - 38
                let slot = local % 44
                let number = local / 44
                if local >= 0, game.stage != .finished {
                    if slot == 0 { cast = Cast.choose(game, number: number, from: pointer) }
                    if slot < 14 {
                        let q = cast.point(0)
                        let t = Double(slot + 1) / 14
                        let u = t * t * (3 - 2 * t)
                        pointer = CGPoint(x: cast.origin.x * (1 - u) + q.x * u, y: cast.origin.y * (1 - u) + q.y * u)
                    } else if slot <= 38 {
                        let phase = Double(slot - 14) / 24
                        if cast.radius == 0 {
                            if let moon = game.fish.first(where: { $0.visible && $0.kind == .moon }) {
                                pointer = moon.point
                            }
                        } else {
                            pointer = cast.point(phase)
                        }
                        if slot == 14 { game.press(pointer) } else { game.drag(pointer) }
                        if slot == 38 {
                            let splash = game.release(at: pointer) {
                                paid += 1
                                return store.beginPondRound()
                            }
                            if let splash {
                                blocked = blocked || splash.blocked
                                let cue = splash.cue(chain: game.chain)
                                mixSound(ArcadeAudio.synthesizedWAVData(for: cue), frame: frame)
                                store.updatePond(
                                    score: game.score, caught: game.caught, net: game.largest,
                                    chain: game.longestChain, moons: game.moons)
                            }
                        }
                    }
                }
                if CommandLine.arguments.contains("dry") { return }
                let holding = game.net != nil
                let cursor = pointer
                let show = game.stage != .finished
                let view = VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Image(systemName: "moon.stars.fill").foregroundStyle(Color(ink: 0x446498))
                        Text("咪咪捞月").font(.system(size: 16, weight: .bold))
                        Spacer()
                        Text(AppIdentity.versionLabel).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.secondary)
                    }.frame(width: 360, height: 46)
                    PondStageView(store: store, preview: game, aim: cursor, bestBefore: best)
                        .overlay(alignment: .topLeading) {
                            if show {
                                Canvas { c, _ in
                                    let m = MSketch(g: c).joint(cursor.x, cursor.y + PondScene.rim)
                                    let ink = Color(ink: 0x122842)
                                    if holding { m.dot(0, 0, 11, 11, .white.opacity(0.33), .white, 1.3) }
                                    m.shape(
                                        0, 0, [[1, 16], [5, 12], [9, 20], [12, 18], [9, 11], [15, 11]], ink, .white, 1.3
                                    )
                                }.allowsHitTesting(false)
                            }
                        }
                }
                .frame(width: 392, height: 502, alignment: .top)
                .background(Color(ink: 0xFBF8F0))
                .environment(\.colorScheme, .light)
                let render = ImageRenderer(content: view)
                render.scale = 2
                guard let img = render.cgImage,
                    let png = NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])
                else { fatalError("Pond frame missing") }
                FileHandle.standardOutput.write(png)
            }
        }
        let peak = samples.map(abs).max()!
        let report =
            "frames \(frameCount), sounds \(calls), peak \(peak), paid \(paid), puffer \(blocked), score \(game.score), moons \(game.moons), stage \(game.stage)\n"
        FileHandle.standardError.write(Data(report.utf8))
        precondition(paid == 1 && blocked && game.moons > 0 && game.stage == .finished && (600...32000).contains(peak))
        precondition(store.state.pond.rounds == 1 && store.state.pond.best == game.score)
        let pcm = samples.map { Int16($0).littleEndian }
        let data = pcm.withUnsafeBytes { Data($0) }
        try! data.write(to: folder.appendingPathComponent("game.pcm"))
    }
}
