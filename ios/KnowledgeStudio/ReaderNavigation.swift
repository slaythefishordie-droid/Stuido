import KnowledgeCore
import SwiftUI

struct ReaderContentsEntry: Identifiable, Sendable {
    let id: Int
    let title: String
    let depth: Int
    var detail: String = ""
    var isNavigable = true
}

struct ReaderNavigationPanel: View {
    @Environment(\.dismiss) private var dismiss
    let current: Int
    let total: Int
    let unit: String
    let entries: [ReaderContentsEntry]
    var loading = false
    var warning: String?
    let jump: (Int) -> Void
    let select: (Int) -> Void
    @State private var number = ""
    private var target: Int? { ReaderPageNumber.parse(number, total: total) }
    var body: some View {
        NavigationStack {
            Form {
                Section("跳转") {
                    if total > 0 { Text("当前位置：\(current) / \(total) \(unit)") }
                    else { Text("阅读位置尚未就绪") }
                    HStack {
                        TextField(unit, text: $number).keyboardType(.numberPad)
                            .accessibilityIdentifier("reader.page.input")
                        Button("跳转") {
                            guard let target else { return }
                            jump(target); dismiss()
                        }.disabled(target == nil).accessibilityIdentifier("reader.page.go")
                    }
                    if unit == "阅读位置" {
                        Text("EPUB 随字号和排版变化，阅读位置编号不是固定纸书页码。")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("按文件页序，从 1 开始；可能与印刷页码不同。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if loading { ProgressView("正在读取目录与位置…") }
                    if let warning { Text(warning).foregroundStyle(.secondary) }
                }
                Section("目录") {
                    if entries.isEmpty && !loading { Text("此文件没有提供目录，可使用上方跳转。") }
                    ForEach(entries) { item in
                        Button {
                            select(item.id); dismiss()
                        } label: {
                            HStack {
                                Text(item.title).lineLimit(3)
                                Spacer()
                                if !item.detail.isEmpty { Text(item.detail).font(.caption).foregroundStyle(.secondary) }
                            }.padding(.leading, CGFloat(min(item.depth, 8)) * 12)
                        }.disabled(!item.isNavigable).accessibilityIdentifier("reader.contents.\(item.id)")
                    }
                }
            }.navigationTitle("目录与跳转")
                .toolbar { Button("关闭") { dismiss() } }
        }.onAppear { number = current > 0 ? String(current) : "" }
    }
}

struct ReaderUndoMarkButton: View {
    @Environment(StudioModel.self) private var model
    let sourceID: UUID
    var body: some View {
        Button {
            model.scheduleReaderSave { await model.undoReaderMark(sourceID: sourceID) }
        } label: { Image(systemName: "arrow.uturn.backward").frame(minWidth: 40, minHeight: 44) }
            .disabled(!model.canUndoReaderMark(sourceID: sourceID))
            .accessibilityLabel("撤回上个标记")
            .accessibilityIdentifier("reader.undo.mark")
    }
}
