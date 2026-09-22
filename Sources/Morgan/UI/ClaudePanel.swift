import AppKit
import SwiftUI
import Combine

/// Live Claude Code sessions beside the pet: which are working, which are waiting on you, jump to any.
@MainActor
final class ClaudePanelModel: ObservableObject {
    @Published var sessions: [ClaudeSession] = []      // already sorted (waiting first)
    @Published var opacity: Double = 0.78
    var onGo: ((ClaudeSession) -> Void)?
    var onDismiss: ((ClaudeSession) -> Void)?
    var onClose: (() -> Void)?

    var waiting: Int { sessions.filter { $0.state == .waiting }.count }
}

struct ClaudePanelView: View {
    @ObservedObject var model: ClaudePanelModel
    let accent: Color

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "terminal.fill").foregroundStyle(accent)
                Text("Claude sessions").font(.system(size: 15, weight: .bold, design: .rounded))
                if model.waiting > 0 { Text("\(model.waiting) waiting").font(.caption).foregroundStyle(.orange) }
                else { Text("\(model.sessions.count)").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button(action: { model.onClose?() }) { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 8)
            Divider()
            if model.sessions.isEmpty {
                VStack(spacing: 6) {
                    Text("No Claude sessions tracked yet.").foregroundStyle(.secondary)
                    Text("Run scripts/install-claude-hooks.sh once, then start a session.").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, minHeight: 120).padding(.horizontal, 14)
            } else {
                ScrollView { ClaudeList(model: model, accent: accent) }.frame(maxHeight: 440)
            }
            Divider()
            HStack {
                Text("Click a row to jump to its terminal.").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }.padding(.horizontal, 14).padding(.vertical, 9)
        }
        .frame(width: 420)
        .background(GlassBackground(radius: 16, accent: accent, opacity: model.opacity))
        .padding(12)
    }
}

struct ClaudeList: View {
    @ObservedObject var model: ClaudePanelModel
    let accent: Color

    var body: some View {
        VStack(spacing: 0) {
            ForEach(model.sessions) { s in
                ClaudeRow(session: s, accent: accent,
                          onGo: { model.onGo?(s) }, onDismiss: { model.onDismiss?(s) })
                Divider().padding(.leading, 14)
            }
        }
    }
}

private struct ClaudeRow: View {
    let session: ClaudeSession
    let accent: Color
    let onGo: () -> Void
    let onDismiss: () -> Void
    @State private var hover = false

    private var chipColor: Color {
        switch session.state { case .waiting: return .orange; case .working: return accent; case .idle: return .secondary }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(session.stateIcon).font(.system(size: 15)).frame(width: 18).padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(session.project).font(.system(size: 13, weight: .semibold, design: .rounded)).lineLimit(1)
                    Text(session.stateLabel).font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(chipColor.opacity(0.18))).foregroundStyle(chipColor)
                }
                if !session.detail.isEmpty {
                    Text(session.detail).font(.system(size: 12, design: .rounded))
                        .foregroundStyle(.primary.opacity(0.8)).lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }
            }
            if hover {
                VStack(spacing: 4) {
                    Button(action: onGo) { Image(systemName: "arrow.up.forward.app") }.buttonStyle(.plain).foregroundStyle(accent)
                    Button(action: onDismiss) { Image(systemName: "xmark") }.buttonStyle(.plain).foregroundStyle(.secondary).font(.system(size: 10))
                }.padding(.top, 1)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(hover ? accent.opacity(0.06) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture(perform: onGo)
        .onHover { hover = $0 }
    }
}
