import AppKit
import SwiftUI
import Combine

/// Checkable to-do list beside the pet. Add a line, tick things off, clear the done ones.
@MainActor
final class TodoPanelModel: ObservableObject {
    @Published var todos: [Todo] = []          // as stored (open first, then done)
    @Published var draft: String = ""
    @Published var opacity: Double = 0.78
    var onAdd: ((String) -> Void)?
    var onToggle: ((Todo) -> Void)?
    var onDelete: ((Todo) -> Void)?
    var onClearDone: (() -> Void)?
    var onClose: (() -> Void)?

    var openCount: Int { todos.filter { !$0.done }.count }
    var doneCount: Int { todos.filter { $0.done }.count }
    /// Open items first (newest last), then done items.
    var ordered: [Todo] { todos.filter { !$0.done } + todos.filter { $0.done } }
}

struct TodoPanelView: View {
    @ObservedObject var model: TodoPanelModel
    let accent: Color
    @FocusState private var addFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "checklist").foregroundStyle(accent)
                Text("To-dos").font(.system(size: 15, weight: .bold, design: .rounded))
                Text("\(model.openCount) open").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(action: { model.onClose?() }) { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 8)
            HStack(spacing: 6) {
                Image(systemName: "plus.circle.fill").foregroundStyle(accent)
                TextField("Add a to-do…", text: $model.draft)
                    .textFieldStyle(.plain)
                    .focused($addFocused)
                    .onSubmit(add)
                if !model.draft.isEmpty {
                    Button(action: add) { Image(systemName: "arrow.turn.down.left").foregroundStyle(accent) }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.07)).overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.18), lineWidth: 0.5)))
            .padding(.horizontal, 14).padding(.bottom, 8)
            Divider()
            if model.todos.isEmpty {
                VStack(spacing: 6) {
                    Text("Nothing here yet.").foregroundStyle(.secondary)
                    Text("Say “todo: ship the release” or type above.").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, minHeight: 110)
            } else {
                ScrollView { TodoList(model: model, accent: accent) }.frame(maxHeight: 420)
            }
            Divider()
            HStack(spacing: 10) {
                Button(action: { model.onClearDone?() }) { HStack(spacing: 4) { Image(systemName: "trash"); Text("Clear done") } }
                    .disabled(model.doneCount == 0)
                Spacer()
                if model.doneCount > 0 { Text("\(model.doneCount) done").font(.caption).foregroundStyle(.secondary) }
            }
            .font(.system(size: 12)).padding(.horizontal, 14).padding(.vertical, 9)
        }
        .frame(width: 400)
        .background(GlassBackground(radius: 16, accent: accent, opacity: model.opacity))
        .padding(12)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { addFocused = true } }
    }

    private func add() {
        let t = model.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        model.draft = ""
        model.onAdd?(t)
    }
}

/// The rows (plain VStack so each sizes to its wrapped text).
struct TodoList: View {
    @ObservedObject var model: TodoPanelModel
    let accent: Color

    var body: some View {
        VStack(spacing: 0) {
            ForEach(model.ordered) { t in
                TodoRow(todo: t, accent: accent,
                        onToggle: { model.onToggle?(t) }, onDelete: { model.onDelete?(t) })
                Divider().padding(.leading, 40)
            }
        }
    }
}

private struct TodoRow: View {
    let todo: Todo
    let accent: Color
    let onToggle: () -> Void
    let onDelete: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: todo.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16)).foregroundStyle(todo.done ? accent : .secondary)
            }.buttonStyle(.plain).padding(.top, 1)
            Text(todo.text)
                .font(.system(size: 13, design: .rounded))
                .strikethrough(todo.done, color: .secondary)
                .foregroundStyle(todo.done ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            if hover {
                Button(action: onDelete) { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)) }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(hover ? accent.opacity(0.06) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
        .onHover { hover = $0 }
    }
}
