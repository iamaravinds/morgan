import AppKit
import SwiftUI
import Combine

/// Searchable chat history beside the pet: continue a thread, copy one reply, one exchange, or everything.
@MainActor
final class HistoryPanelModel: ObservableObject {
    @Published var query: String = ""
    @Published var entries: [ChatEntry] = []          // newest first, already filtered
    @Published var total: Int = 0
    @Published var opacity: Double = 0.78
    @Published var status: String = ""
    var onSearch: ((String) -> Void)?
    var onContinue: ((ChatEntry) -> Void)?
    var onCopyReply: ((ChatEntry) -> Void)?
    var onCopyBoth: ((ChatEntry) -> Void)?
    var onCopyAll: (() -> Void)?
    var onClear: (() -> Void)?
    var onClose: (() -> Void)?
}

struct HistoryPanelView: View {
    @ObservedObject var model: HistoryPanelModel
    let accent: Color
    let petName: String
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "clock.arrow.circlepath").foregroundStyle(accent)
                Text("Chat history").font(.system(size: 15, weight: .bold, design: .rounded))
                Text("\(model.entries.count) of \(model.total)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(action: { model.onClose?() }) { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 6)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search what you or \(petName) said…", text: $model.query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                    .onChange(of: model.query) { _, q in model.onSearch?(q) }
                if !model.query.isEmpty {
                    Button(action: { model.query = "" }) { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.07)).overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.18), lineWidth: 0.5)))
            .padding(.horizontal, 14).padding(.bottom, 8)
            Divider()
            if model.entries.isEmpty {
                Text(model.total == 0 ? "No conversations yet. Click the pet and ask something." : "Nothing matches “\(model.query)”.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 100)
            } else {
                ScrollView {
                    HistoryList(model: model, accent: accent, petName: petName)
                }
                .frame(maxHeight: 440)
            }
            Divider()
            HStack(spacing: 10) {
                Button(action: { model.onCopyAll?() }) { HStack(spacing: 4) { Image(systemName: "doc.on.doc"); Text("Copy all") } }.disabled(model.total == 0)
                Button("Clear history", role: .destructive) { model.onClear?() }.disabled(model.total == 0)
                Spacer()
                if !model.status.isEmpty { Text(model.status).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            .font(.system(size: 12))
            .padding(.horizontal, 14).padding(.vertical, 9)
        }
        .frame(width: 430)
        .background(GlassBackground(radius: 16, accent: accent, opacity: model.opacity))
        .padding(12)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { searchFocused = true } }
    }
}

/// The rows themselves (a plain VStack: rows must size to their wrapped text; lazy stacks cache stale heights).
struct HistoryList: View {
    @ObservedObject var model: HistoryPanelModel
    let accent: Color
    let petName: String

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(model.entries.prefix(200))) { e in
                HistoryRow(entry: e, accent: accent, petName: petName, query: model.query,
                           onContinue: { model.onContinue?(e) }, onCopyReply: { model.onCopyReply?(e) }, onCopyBoth: { model.onCopyBoth?(e) })
                Divider().padding(.leading, 14)
            }
            if model.entries.count > 200 {
                Text("Showing the latest 200. Search to narrow it down.").font(.caption).foregroundStyle(.secondary).padding(10)
            }
        }
    }
}

private struct HistoryRow: View {
    let entry: ChatEntry
    let accent: Color
    let petName: String
    let query: String
    let onContinue: () -> Void
    let onCopyReply: () -> Void
    let onCopyBoth: () -> Void
    @State private var hover = false
    @State private var expanded = false

    private var isLong: Bool { entry.assistant.count > 180 || entry.user.count > 120 || entry.assistant.contains("\n") }

    private func label(_ t: String, _ color: Color) -> some View {
        Text(t).font(.system(size: 10, weight: .bold)).foregroundStyle(color)
            .frame(width: 48, alignment: .trailing).padding(.top, 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                label("You", .secondary)
                Text(entry.user)
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .lineLimit(expanded ? nil : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .top, spacing: 8) {
                label(petName, accent)
                Text(entry.assistant)
                    .font(.system(size: 12.5, design: .rounded))
                    .foregroundStyle(.primary.opacity(0.88))
                    .lineSpacing(1.5)
                    .lineLimit(expanded ? nil : 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Text(entry.date.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(.secondary)
                    .padding(.leading, 56)
                Spacer()
                if isLong {
                    Button(expanded ? "Less" : "More") { expanded.toggle() }.font(.caption).buttonStyle(.plain).foregroundStyle(accent)
                }
                if hover || expanded {
                    Button("Continue") { onContinue() }.font(.caption)
                    Button("Copy reply") { onCopyReply() }.font(.caption)
                    Button("Copy both") { onCopyBoth() }.font(.caption)
                }
            }
            .frame(height: 20)
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(hover ? accent.opacity(0.06) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { if isLong { expanded.toggle() } }
        .onHover { hover = $0 }
    }
}
