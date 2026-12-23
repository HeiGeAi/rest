import SwiftUI

/// A single compact signal fits inside the existing panel. The bubble never
/// participates in mouse hit testing, so the document underneath is usable.
struct MimiSignalBubble: View {
    let badge: MimiBadge
    private var tint: Color {
        switch badge.highlight {
        case .waiting: return Color(ink: 0xFFCF77)
        case .failure: return Color(ink: 0xFFAC9E)
        case .ended, .success: return Color(ink: 0xA4EAC1)
        default: return Color(ink: 0x9EE7D8)
        }
    }
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: badge.icon).font(.system(size: 9, weight: .bold)).foregroundStyle(tint)
            Text(badge.message).font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 7).frame(height: 17)
        .background(Capsule().fill(Color(ink: 0x163D38, 0.96)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.32), lineWidth: 0.7))
        .shadow(color: .black.opacity(0.14), radius: 1.5, y: 1)
        .frame(maxWidth: 132)
        .allowsHitTesting(false)
    }
}

/// Private summary: only tool identifiers from a fixed allow-list and counts.
struct MimiAgentOverview: View {
    let board: MimiBoard
    let lastUpdate: Date?
    let allowed: Bool
    let enabled: Bool

    private var online: Bool { allowed && enabled && (board.orca.online || board.dsh.online) }
    private var caption: String {
        if !enabled { return "打开一个连接，咪咪就能帮你看进度" }
        if !allowed { return "安静时段内暂停读取任务" }
        if lastUpdate == nil { return "正在连接本机工具…" }
        if !online { return "等待本机工具启动" }
        if board.orca.partial { return "Orca 仅返回了部分任务" }
        var lines = board.orca.groups.prefix(3).map { "\($0.title)  \($0.busy+$0.waiting)" }
        if board.dsh.online && (board.dsh.phase.isBusy || board.dsh.phase == .waiting) {
            lines.append("DSH-pet  1")
        }
        if board.orca.groups.count > 3 { lines.append("…") }
        return lines.isEmpty ? "现在很安静，咪咪在陪你" : lines.joined(separator: "     ")
    }
    private var stamp: String {
        guard enabled, allowed, let lastUpdate else { return "本机任务" }
        let c = Calendar.current
        return String(
            format: "%02d:%02d:%02d  更新", c.component(.hour, from: lastUpdate), c.component(.minute, from: lastUpdate),
            c.component(.second, from: lastUpdate))
    }
    private func figure(_ count: Int, _ name: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(online ? (board.orca.partial ? "≥" : "") + "\(count)" : "–")
                .font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundStyle(tint)
            Text(name).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.9))
        }
    }
    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [Color(ink: 0x143F3E), Color(ink: 0x216759)], startPoint: .topLeading, endPoint: .bottomTrailing
            )
            Canvas { ctx, size in
                let b = MSketch(g: ctx)
                let x = size.width - 63
                b.dot(x, 75, 73, 73, Color.white.opacity(0.035))
                b.dot(x, 75, 55, 55, Color.white.opacity(0.055))
                for (dx, y, r) in [(-75.0, 46.0, 2.2), (32, 25, 2.9), (-47, 18, 3.3), (46, 63, 1.6), (-58, 76, 1.8)] {
                    let a = b.joint(x + dx, y, 10)
                    a.dot(0, 0, 0.8, r, .white.opacity(0.75))
                    a.dot(0, 0, r, 0.8, .white.opacity(0.75))
                }
                b.dot(x, 99, 45, 4, Color(ink: 0x0D342F, 0.55))
                let pose: MimiPose = !online ? .pillow : board.waiting > 0 ? .bat : board.busy > 0 ? .typing : .purr
                MimiDrawing(pose: pose, time: 1.52, elapsed: 1.3, gaze: CGPoint(x: -0.3, y: 0.08), reduced: true)
                    .draw(b.joint(x, 99, 0, 0.55))
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Circle().fill(online ? Color(ink: 0x9AE8C3) : .white.opacity(0.5)).frame(width: 6, height: 6)
                    Text(stamp).font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(
                        .white.opacity(0.8))
                }
                HStack(spacing: 30) {
                    figure(board.busy, "进行中", .white)
                    figure(board.waiting, "等你处理", online && board.waiting > 0 ? Color(ink: 0xFFD589) : .white)
                }.padding(.top, 7)
                Spacer(minLength: 0)
                Text(caption).lineLimit(1).minimumScaleFactor(0.81).font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.96)).padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                    .background(Color(ink: 0x103733, 0.62)).padding(.horizontal, -16)
            }.padding(.top, 12).padding(.horizontal, 16)
        }
        .frame(height: 136).clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
    }
}

struct MimiPortField: View {
    @ObservedObject var store: DeskStore
    @State private var draft = ""
    private var port: Int? {
        guard draft.count <= 5, draft.allSatisfy({ $0.isASCII && $0.isNumber }), let n = Int(draft),
            (1...65535).contains(n)
        else { return nil }
        return n
    }
    private func apply() {
        guard let port else { return }
        draft = String(port)
        if port != store.config.dshPort { store.updateConfig { $0.dshPort = port } }
    }
    var body: some View {
        HStack(spacing: 4) {
            Text("127.0.0.1").foregroundStyle(.secondary)
            TextField("端口", text: $draft)
                .textFieldStyle(.roundedBorder).frame(width: 58)
                .foregroundStyle(port == nil ? Color.red : .primary)
                .onSubmit(apply).help("请输入 1 至 65535 的端口号，回车保存")
            Button("应用", action: apply).disabled(port == nil || port == store.config.dshPort)
        }.controlSize(.small).font(.system(size: 11.5)).monospacedDigit()
            .onAppear { draft = String(store.config.dshPort) }
    }
}

enum MimiPackLocation {
    static let folder: URL? = {
        #if INTEGRATION
            return URL(fileURLWithPath: "Assets/咪咪.codex-pet", isDirectory: true)
        #else
            return Bundle.main.url(forResource: "咪咪", withExtension: "codex-pet")
        #endif
    }()
}
