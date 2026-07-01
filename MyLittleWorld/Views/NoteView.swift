import SwiftUI
import Speech

// ============ 笔记数据模型 ============
struct NoteItem: Identifiable, Codable {
    let id: UUID
    var title: String
    var content: String
    let createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(), title: String = "", content: String, createdAt: Date = Date()) {
        self.id = id
        self.title = title.isEmpty ? String(content.prefix(30)) : title
        self.content = content
        self.createdAt = createdAt
        self.updatedAt = createdAt
    }
}

// ============ 笔记数据管理 ============
@MainActor
class NoteStore: ObservableObject {
    static let shared = NoteStore()

    @Published var notes: [NoteItem] = [] {
        didSet { save() }
    }

    private let saveKey = "Notes"

    init() { load() }

    func add(content: String) {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        withAnimation { notes.insert(NoteItem(content: trimmed), at: 0) }
    }

    func update(_ note: NoteItem, title: String, content: String) {
        guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return }
        notes[index].title = title
        notes[index].content = content
        notes[index].updatedAt = Date()
    }

    func delete(_ note: NoteItem) {
        withAnimation { notes.removeAll { $0.id == note.id } }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(notes) { UserDefaults.standard.set(data, forKey: saveKey) }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: saveKey),
           let decoded = try? JSONDecoder().decode([NoteItem].self, from: data) { notes = decoded }
    }
}

// ============ 笔记主界面 ============
struct NoteView: View {
    @StateObject private var store = NoteStore()
    @StateObject private var speechRecognizer = SpeechRecognizer()

    @State private var showNewNote = false
    @State private var selectedNote: NoteItem? = nil
    @State private var quickNoteText = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 笔记列表
                List {
                    if store.notes.isEmpty {
                        VStack(spacing: 16) {
                            Image(systemName: "note.text")
                                .font(.system(size: 60))
                                .foregroundColor(.secondary.opacity(0.5))
                            Text("还没有名言\n下方快速记录或点 + 写长笔记")
                                .multilineTextAlignment(.center)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 60)
                        .listRowBackground(Color.clear)
                    }

                    ForEach(store.notes) { note in
                        Button(action: { selectedNote = note }) {
                            NoteRowView(note: note)
                        }
                        .foregroundColor(.primary)
                    }
                    .onDelete { indexSet in
                        for i in indexSet { if i < store.notes.count { store.delete(store.notes[i]) } }
                    }
                }
                .listStyle(.insetGrouped)

                // ⭐ 微信风格快速笔记输入栏
                WeChatInputBar(
                    text: $quickNoteText,
                    placeholder: "记录一句励志名言...",
                    speechRecognizer: speechRecognizer,
                    onSubmit: {
                        store.add(content: quickNoteText)
                        quickNoteText = ""
                    }
                )
            }
            .navigationTitle("励志名言")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { showNewNote = true }) { Image(systemName: "square.and.pencil") }
                }
            }
            .sheet(isPresented: $showNewNote) { NewNoteView(store: store) }
            .sheet(item: $selectedNote) { note in EditNoteView(store: store, note: note) }
        }
    }
}

// ============ 笔记行 ============
struct NoteRowView: View {
    let note: NoteItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(note.content)
                .font(.body)
                .lineLimit(3)

            HStack(spacing: 8) {
                Text(note.updatedAt, style: .date)
                    .font(.caption2)
                if note.updatedAt.timeIntervalSince(note.createdAt) > 60 {
                    Text("（编辑过）")
                        .font(.caption2)
                }
                Spacer()
                Text("\(note.content.count)字")
                    .font(.caption2)
            }
            .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}

// ============ 新建笔记（长笔记编辑器） ============
struct NewNoteView: View {
    @ObservedObject var store: NoteStore
    @Environment(\.dismiss) private var dismiss

    @StateObject private var speechRecognizer = SpeechRecognizer()
    @State private var content = ""
    @State private var isRecording = false
    @FocusState private var isInputFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TextEditor(text: $content)
                    .font(.body)
                    .padding()
                    .focused($isInputFocused)

                // 底部工具条
                HStack {
                    Button(action: {
                        speechRecognizer.requestPermission()
                        if isRecording {
                            speechRecognizer.stopRecording()
                            content += speechRecognizer.transcribedText
                            isRecording = false
                        } else {
                            speechRecognizer.startRecording()
                            isRecording = true
                        }
                    }) {
                        HStack {
                            Image(systemName: isRecording ? "waveform.circle.fill" : "mic.fill")
                                .foregroundColor(isRecording ? .red : .gray)
                            if isRecording { Text("说话中...").font(.caption) }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(isRecording ? Color.red.opacity(0.1) : Color(.systemGray6))
                        .cornerRadius(16)
                    }

                    Spacer()
                    Text("\(content.count)字").font(.caption).foregroundColor(.secondary)
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            .navigationTitle("新名言")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        store.add(content: content)
                        dismiss()
                    }
                    .disabled(content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { isInputFocused = true }
        }
    }
}

// ============ 编辑笔记 ============
struct EditNoteView: View {
    @ObservedObject var store: NoteStore
    let note: NoteItem
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var content = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TextField("标题", text: $title)
                    .font(.headline)
                    .padding(.horizontal)
                    .padding(.top)

                TextEditor(text: $content)
                    .font(.body)
                    .padding()
            }
            .navigationTitle("编辑笔记")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        store.update(note, title: title, content: content)
                        dismiss()
                    }
                }
            }
            .onAppear {
                title = note.title
                content = note.content
            }
        }
    }
}

#Preview {
    NoteView()
}
