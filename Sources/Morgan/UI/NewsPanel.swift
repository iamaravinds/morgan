import AppKit
import SwiftUI
import Combine

/// List of headlines shown beside the pet. Click a row to open it; unread rows are bold with a dot.
@MainActor
final class NewsPanelModel: ObservableObject {
    @Published var items: [NewsItem] = []
    @Published var unread: Set<String> = []
    @Published var headline: String = ""        // hero's one-liner
    @Published var status: String = ""
    @Published var refreshing = false
    @Published var opacity: Double = 0.78
    var onOpen: ((NewsItem) -> Void)?
    var onRefresh: (() -> Void)?
    var onMarkAllRead: (() -> Void)?
    var onClose: (() -> Void)?
    var onSettings: (() -> Void)?
}

struct NewsPanelView: View {
    @ObservedObject var model: NewsPanelModel
    let accent: Color
    let petName: String

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "newspaper.fill").foregroundStyle(accent)
                Text("Tech news").font(.system(size: 15, weight: .bold, design: .rounded))
                Text("\(model.unread.count) new").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(action: { model.onClose?() }) { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 6)
            if !model.headline.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Text("💬").font(.system(size: 13))
                    Text(model.headline).font(.system(size: 12.5, design: .rounded)).italic().foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 14).padding(.bottom, 8)
            }
            Divider()
            if model.items.isEmpty {
                VStack(spacing: 8) {
                    Text(model.refreshing ? "Fetching…" : "Nothing fetched yet.").foregroundStyle(.secondary)
                    if !model.refreshing { Button("Fetch now") { model.onRefresh?() } }
                }.frame(maxWidth: .infinity, minHeight: 120)
            } else {
                ScrollView {
                    NewsList(model: model, accent: accent)
                }
                .frame(maxHeight: 420)
            }
            Divider()
            HStack(spacing: 10) {
                Button(action: { model.onRefresh?() }) {
                    HStack(spacing: 4) { Image(systemName: "arrow.clockwise"); Text(model.refreshing ? "Refreshing…" : "Refresh") }
                }.disabled(model.refreshing)
                Button("Mark all read") { model.onMarkAllRead?() }.disabled(model.unread.isEmpty)
                Spacer()
                if !model.status.isEmpty { Text(model.status).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                Button(action: { model.onSettings?() }) { Image(systemName: "gearshape") }.buttonStyle(.plain).foregroundStyle(.secondary)
            }
            .font(.system(size: 12))
            .padding(.horizontal, 14).padding(.vertical, 9)
        }
        .frame(width: 400)
        .background(GlassBackground(radius: 16, accent: accent, opacity: model.opacity))
        .padding(12)
    }
}

/// The headline rows (plain VStack so every row sizes to its wrapped title).
struct NewsList: View {
    @ObservedObject var model: NewsPanelModel
    let accent: Color

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(model.items.prefix(120))) { item in
                NewsRow(item: item, unread: model.unread.contains(item.id), accent: accent) { model.onOpen?(item) }
                Divider().padding(.leading, 14)
            }
        }
    }
}

private struct NewsRow: View {
    let item: NewsItem
    let unread: Bool
    let accent: Color
    let open: () -> Void
    @State private var hover = false

    private var sourceColor: Color {
        switch item.source {
        case let s where s.hasPrefix("r/"): return .orange
        case "Hacker News": return Color(red: 1.0, green: 0.4, blue: 0.0)
        case "The Verge": return .purple
        default: return .teal
        }
    }

    var body: some View {
        Button(action: open) {
            HStack(alignment: .top, spacing: 10) {
                Circle().fill(unread ? accent : Color.clear).frame(width: 7, height: 7).padding(.top, 6)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.system(size: 13, weight: unread ? .semibold : .regular, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineSpacing(1.5)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Text(item.source)
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(sourceColor.opacity(0.18)))
                            .foregroundStyle(sourceColor)
                        Text(item.age).font(.caption2).foregroundStyle(.secondary)
                        if item.score > 0 { Text("▲ \(item.score)").font(.caption2).foregroundStyle(.secondary) }
                        Spacer()
                        Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold)).foregroundStyle(hover ? accent : .clear)
                    }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(hover ? accent.opacity(0.08) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// Floating, key-able panel hosting the news list; a child of the pet window so it follows drags.
final class NewsPanel: FloatingPanel {
    override var canBecomeKey: Bool { true }
    init() {
        super.init(size: CGSize(width: 384, height: 200))
        becomesKeyOnlyIfNeeded = false
    }
}
