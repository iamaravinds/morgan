import SwiftUI
import Combine

@MainActor
final class BubbleModel: ObservableObject {
    enum Mode: Equatable { case hidden, message, chat, thinking }
    @Published var mode: Mode = .hidden
    @Published var text: String = ""
    @Published var input: String = ""
    @Published var tailDown = true
    @Published var tailOffset: CGFloat = 0
    @Published var placeholder = "Ask me anything…"
    @Published var linkURL: URL? = nil
    @Published var linkLabel: String = ""
    @Published var actionLabel: String = ""     // generic button (e.g. "Read more")
    @Published var opacity: Double = 0.78
    var onAction: (() -> Void)?
    var onSend: ((String) -> Void)?
    var onClose: (() -> Void)?
    var onOpenLink: (() -> Void)?
}

struct BubbleView: View {
    @ObservedObject var model: BubbleModel
    var accent: Color
    @FocusState private var focused: Bool

    private let width: CGFloat = 300
    private var longText: Bool { model.text.count > 700 || model.text.filter { $0 == "\n" }.count > 10 }

    @ViewBuilder private var messageText: some View {
        Text(model.text)
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .lineSpacing(2)
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }

    var body: some View {
        VStack(spacing: 0) {
            if !model.tailDown { Tail(pointsUp: true, color: accent).offset(x: model.tailOffset) }
            VStack(alignment: .leading, spacing: 8) {
                if !model.text.isEmpty {
                    if longText {
                        // long answers (clipboard brain, lists) scroll inside the bubble instead of towering over the screen
                        ScrollView(.vertical) { messageText.padding(.trailing, 6) }
                            .frame(maxHeight: 320)
                    } else {
                        messageText
                    }
                }
                if !model.actionLabel.isEmpty {
                    Button(action: { model.onAction?() }) {
                        HStack(spacing: 5) {
                            Image(systemName: model.actionLabel.hasPrefix("Copy") ? "doc.on.doc" : model.actionLabel.hasPrefix("Break") || model.actionLabel.hasPrefix("Focus") ? "timer" : "newspaper")
                            Text(model.actionLabel)
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                        }
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(accent.opacity(0.15)))
                        .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain)
                }
                if model.linkURL != nil {
                    Button(action: { model.onOpenLink?() }) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.right.square")
                            Text(model.linkLabel.isEmpty ? "Open in browser" : model.linkLabel)
                        }
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain)
                }
                if model.mode == .thinking {
                    ThinkingDots(color: accent)
                }
                if model.mode == .chat {
                    HStack(spacing: 6) {
                        TextField(model.placeholder, text: $model.input)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13, design: .rounded))
                            .focused($focused)
                            .onSubmit { send() }
                            .onExitCommand { model.onClose?() }
                        Button(action: send) {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(model.input.isEmpty ? Color.secondary : accent)
                        }
                        .buttonStyle(.plain)
                        .disabled(model.input.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
                }
            }
            .padding(12)
            .frame(width: width, alignment: .leading)
            .background(GlassBackground(radius: 14, accent: accent, opacity: model.opacity))
            if model.tailDown { Tail(pointsUp: false, color: accent).offset(x: model.tailOffset) }
        }
        .padding(8)
        .onChange(of: model.mode) { _, mode in
            if mode == .chat {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { focused = true }
            } else {
                focused = false
            }
        }
    }

    private func send() {
        let t = model.input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        model.input = ""
        model.onSend?(t)
    }
}

private struct Tail: View {
    let pointsUp: Bool
    let color: Color
    var body: some View {
        ZStack {
            Triangle(pointsUp: pointsUp).fill(color.opacity(0.6)).frame(width: 18, height: 10)
            Triangle(pointsUp: pointsUp).fill(Color(nsColor: .windowBackgroundColor).opacity(0.45)).frame(width: 12, height: 7).offset(y: pointsUp ? 2 : -2)
        }
        .frame(height: 8)
    }
}

private struct Triangle: Shape {
    let pointsUp: Bool
    func path(in rect: CGRect) -> Path {
        var p = Path()
        if pointsUp {
            p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
        p.closeSubpath()
        return p
    }
}

private struct ThinkingDots: View {
    let color: Color
    @State private var phase = 0
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                Circle().fill(color.opacity(phase == i ? 1 : 0.3)).frame(width: 7, height: 7)
            }
        }
        .onReceive(Timer.publish(every: 0.3, on: .main, in: .common).autoconnect()) { _ in
            phase = (phase + 1) % 3
        }
    }
}
