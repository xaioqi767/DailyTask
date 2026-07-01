import SwiftUI
import Speech

// ============ 优先级枚举 ============
enum TodoPriority: String, Codable, CaseIterable {
    case urgent = "急"
    case medium = "较急"
    case normal = "不急"

    var color: Color {
        switch self {
        case .urgent: return .red
        case .medium: return .orange
        case .normal: return .blue
        }
    }

    var sortOrder: Int {
        switch self {
        case .urgent: return 0
        case .medium: return 1
        case .normal: return 2
        }
    }
}

// ============ 待办数据模型 ============
struct TodoItem: Identifiable, Codable {
    let id: UUID
    var title: String
    var priority: TodoPriority
    var reward: Int
    var isDone: Bool
    let createdAt: Date
    var doneAt: Date?

    init(id: UUID = UUID(), title: String, priority: TodoPriority = .normal, reward: Int = 0, isDone: Bool = false, createdAt: Date = Date()) {
        self.id = id
        self.title = title
        self.priority = priority
        self.reward = reward
        self.isDone = isDone
        self.createdAt = createdAt
        self.doneAt = nil
    }
}

// ============ 待办数据管理 ============
@MainActor
class TodoStore: ObservableObject {
    static let shared = TodoStore()

    @Published var items: [TodoItem] = [] {
        didSet { save() }
    }

    private let saveKey = "TodoItems"

    init() {
        load()
    }

    func add(_ title: String, priority: TodoPriority = .normal, reward: Int = 0) {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        withAnimation {
            items.insert(TodoItem(title: trimmed, priority: priority, reward: reward), at: 0)
        }
    }

    func toggle(_ item: TodoItem) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            withAnimation {
                items[index].isDone.toggle()
                items[index].doneAt = items[index].isDone ? Date() : nil
            }
        }
    }

    func update(_ item: TodoItem, newTitle: String, newPriority: TodoPriority, newReward: Int) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        let trimmed = newTitle.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        items[index].title = trimmed
        items[index].priority = newPriority
        items[index].reward = newReward
    }

    func delete(_ item: TodoItem) {
        withAnimation {
            items.removeAll { $0.id == item.id }
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: saveKey)
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: saveKey),
           let decoded = try? JSONDecoder().decode([TodoItem].self, from: data) {
            items = decoded
        }
    }
}

// ============ 语音识别管理器（复用） ============
class SpeechRecognizer: ObservableObject {
    @Published var isRecording = false
    @Published var transcribedText = ""

    private let audioEngine = AVAudioEngine()
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-Hans"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    func requestPermission() {
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                switch status {
                case .authorized: print("语音识别已授权")
                case .denied: print("语音识别被拒绝")
                case .restricted: print("语音识别受限")
                case .notDetermined: print("语音识别未决定")
                @unknown default: break
                }
            }
        }
    }

    func startRecording() {
        transcribedText = ""

        AVAudioApplication.requestRecordPermission { granted in
            guard granted else {
                DispatchQueue.main.async {
                    self.transcribedText = "需要麦克风权限"
                }
                return
            }
        }

        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            transcribedText = "音频设置失败"
            return
        }

        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else { return }
        recognitionRequest.shouldReportPartialResults = true

        let inputNode = audioEngine.inputNode

        recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { result, error in
            if let result = result {
                DispatchQueue.main.async {
                    self.transcribedText = result.bestTranscription.formattedString
                }
            }
            if error != nil || (result?.isFinal ?? false) {
                self.stopRecording()
            }
        }

        let recordingFormat = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
            recognitionRequest.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
            DispatchQueue.main.async {
                self.isRecording = true
            }
        } catch {
            transcribedText = "录音启动失败"
        }
    }

    func stopRecording() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil

        DispatchQueue.main.async {
            self.isRecording = false
        }
    }
}

// ============ 完成弹窗 ============
struct CompleteOptionSheet: View {
    @AppStorage("totalSuns") private var totalSuns = 0
    @AppStorage("todaySuns") private var todaySuns = 0

    let item: TodoItem
    let store: TodoStore
    let timerRecordStore: TimerRecordStore
    @Binding var showTimer: Bool
    @Binding var selectedItemId: UUID?
    @Binding var selectedItemTitle: String
    @Binding var selectedItemType: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 24) {
            Text("「\(item.title)」")
                .font(.headline)
                .lineLimit(2)

            Text(item.isDone ? "要取消完成？" : "要如何完成？")
                .font(.subheadline)
                .foregroundColor(.secondary)

            VStack(spacing: 12) {
                // 直接完成
                Button(action: {
                    let earned = max(item.reward, 1)
                    if !item.isDone {
                        totalSuns += earned
                        todaySuns += earned
                    } else {
                        totalSuns = max(0, totalSuns - earned)
                        todaySuns = max(0, todaySuns - earned)
                    }
                    store.toggle(item)
                    dismiss()
                }) {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title2)
                        VStack(alignment: .leading) {
                            Text("快速完成")
                                .font(.body.bold())
                            if item.isDone {
                                Text("取消完成，扣除小太阳")
                                    .font(.caption).foregroundColor(.secondary)
                            } else if item.reward > 0 {
                                let s = item.reward > 0 ? item.reward : 1
                                Text("获得 \(s) 个小太阳 ☀️")
                                    .font(.caption).foregroundColor(.orange)
                            } else {
                                Text("直接标记为已完成")
                                    .font(.caption).foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                    }
                    .padding()
                    .background(Color.green.opacity(0.1))
                    .cornerRadius(12)
                }
                .foregroundColor(.primary)

                // 专注计时
                Button(action: {
                    selectedItemId = item.id
                    selectedItemTitle = item.title
                    selectedItemType = "todo"
                    showTimer = true
                    dismiss()
                }) {
                    HStack {
                        Image(systemName: "timer")
                            .font(.title2)
                        VStack(alignment: .leading) {
                            Text("专注计时")
                                .font(.body.bold())
                            Text("计时完成后自动标记完成")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .padding()
                    .background(Color.orange.opacity(0.1))
                    .cornerRadius(12)
                }
                .foregroundColor(.primary)
            }

            Button("取消", role: .cancel) {
                dismiss()
            }
            .foregroundColor(.secondary)
        }
        .padding()
        .presentationDetents([.height(320)])
    }
}

// ============ 统一 Sheet 枚举 ============
enum TodoSheet: Identifiable {
    case complete(TodoItem)
    case edit(TodoItem)

    var id: UUID {
        switch self {
        case .complete(let item): return item.id
        case .edit(let item): return item.id
        }
    }
}

// ============ 待办主界面 ============
struct TodoView: View {
    @StateObject private var store = TodoStore.shared
    @StateObject private var speechRecognizer = SpeechRecognizer()
    @StateObject private var timerRecordStore = TimerRecordStore.shared

    @AppStorage("appBgColor") private var bgColor = "default"

    private var bgColorValue: Color {
        bgThemes.first(where: { $0.1 == bgColor })?.2 ?? Color(.systemGroupedBackground)
    }

    @State private var newTodoText = ""
    @State private var showInput = true
    @State private var newTodoPriority: TodoPriority = .normal
    @State private var newTodoReward: Int = 0

    @State private var activeSheet: TodoSheet? = nil

    // 编辑辅助
    @State private var editText = ""
    @State private var editPriority: TodoPriority = .normal
    @State private var editReward: Int = 0

    // 计时
    @State private var showTimer = false
    @State private var timerItemId: UUID? = nil
    @State private var timerItemTitle = ""
    @State private var timerItemType = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 统计栏
                HStack {
                    let total = store.items.count
                    let done = store.items.filter(\.isDone).count
                    let undone = total - done

                    StatBadge(title: "全部", count: total, color: .blue)
                    StatBadge(title: "已完成", count: done, color: .green)
                    StatBadge(title: "待完成", count: undone, color: .orange)
                }
                .padding(.vertical, 10)

                // 待办列表
                List {
                    if store.items.isEmpty {
                        VStack(spacing: 16) {
                            Image(systemName: "checklist")
                                .font(.system(size: 60))
                                .foregroundColor(.secondary.opacity(0.5))
                            Text("还没有待办\n在下方输入")
                                .multilineTextAlignment(.center)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 80)
                        .listRowBackground(Color.clear)
                    }

                    // 未完成
                    let undoneSorted = store.items.filter { !$0.isDone }.sorted { $0.priority.sortOrder < $1.priority.sortOrder }
                    ForEach(undoneSorted) { item in
                        TodoRowView(
                            item: item,
                            store: store,
                            onComplete: { activeSheet = .complete(item) },
                            onEdit: {
                                editText = item.title
                                editPriority = item.priority
                                editReward = item.reward
                                activeSheet = .edit(item)
                            }
                        )
                    }
                    .onDelete { indexSet in
                        let undoneItems = store.items.filter { !$0.isDone }
                        for i in indexSet {
                            if i < undoneItems.count {
                                store.delete(undoneItems[i])
                            }
                        }
                    }

                    // 已完成（折叠）
                    let doneItems = store.items.filter(\.isDone)
                    if !doneItems.isEmpty {
                        Section("已完成 (\(doneItems.count))") {
                            ForEach(doneItems) { item in
                                TodoRowView(
                                    item: item,
                                    store: store,
                                    onComplete: { activeSheet = .complete(item) },
                                    onEdit: nil
                                )
                            }
                            .onDelete { indexSet in
                                for i in indexSet {
                                    if i < doneItems.count {
                                        store.delete(doneItems[i])
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)

                // ⭐ 微信风格输入栏 + 优先级
                VStack(spacing: 4) {
                    // 优先级 + 奖励
                    HStack(spacing: 8) {
                        Text("优先级：")
                            .font(.caption2).foregroundColor(.secondary)
                        ForEach(TodoPriority.allCases, id: \.self) { p in
                            Button(action: { newTodoPriority = p }) {
                                Text(p.rawValue)
                                    .font(.caption2)
                                    .padding(.horizontal, 10).padding(.vertical, 4)
                                    .background(newTodoPriority == p ? p.color : Color(.systemGray5))
                                    .foregroundColor(newTodoPriority == p ? .white : p.color)
                                    .cornerRadius(10)
                            }
                        }
                        Spacer()
                        // 小太阳奖励
                        HStack(spacing: 4) {
                            Image(systemName: "sun.max.fill").foregroundColor(.orange).font(.caption)
                            TextField("数量", value: $newTodoReward, format: .number)
                                .textFieldStyle(.roundedBorder).frame(width: 50).keyboardType(.numberPad)
                        }
                    }
                    .padding(.horizontal, 12)

                    WeChatInputBar(
                        text: $newTodoText,
                        placeholder: "输入待办事项...",
                        speechRecognizer: speechRecognizer,
                        onSubmit: { addTodoWithPriority() }
                    )
                }
                .padding(.bottom, 4)
            }
            .background(bgColorValue)
            .navigationTitle("待办")
            // 统一弹窗：编辑或完成
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .edit(let item):
                    NavigationStack {
                        Form {
                            Section("标题") {
                                TextField("待办内容", text: $editText)
                            }
                            Section("优先级") {
                                Picker("优先级", selection: $editPriority) {
                                    ForEach(TodoPriority.allCases, id: \.self) { p in
                                        Label(p.rawValue, systemImage: "circle.fill")
                                            .foregroundColor(p.color)
                                            .tag(p)
                                    }
                                }
                                .pickerStyle(.menu)
                            }
                            Section("奖励") {
                                HStack {
                                    Text("小太阳")
                                    Spacer()
                                    HStack(spacing: 4) {
                                        Image(systemName: "sun.max.fill").foregroundColor(.orange)
                                        TextField("数量", value: $editReward, format: .number)
                                            .textFieldStyle(.roundedBorder).frame(width: 60).keyboardType(.numberPad)
                                        Text("个").foregroundColor(.secondary).font(.caption)
                                    }
                                }
                            }
                        }
                        .navigationTitle("编辑待办")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("取消") { activeSheet = nil }
                            }
                            ToolbarItem(placement: .confirmationAction) {
                                Button("保存") {
                                    store.update(item, newTitle: editText, newPriority: editPriority, newReward: editReward)
                                    activeSheet = nil
                                }
                                .disabled(editText.trimmingCharacters(in: .whitespaces).isEmpty)
                            }
                        }
                    }

                case .complete(let item):
                    CompleteOptionSheet(
                        item: item,
                        store: store,
                        timerRecordStore: timerRecordStore,
                        showTimer: $showTimer,
                        selectedItemId: $timerItemId,
                        selectedItemTitle: $timerItemTitle,
                        selectedItemType: $timerItemType
                    )
                }
            }
            // 计时器弹窗
            .sheet(isPresented: $showTimer) {
                TimerSheetView(
                    itemTitle: timerItemTitle,
                    itemType: timerItemType,
                    itemId: timerItemId,
                    store: timerRecordStore,
                    onComplete: {
                        if timerItemType == "todo", let id = timerItemId {
                            if let item = store.items.first(where: { $0.id == id }) {
                                store.toggle(item)
                            }
                        }
                    }
                )
            }
        }
    }

    private func addTodoWithPriority() {
        let text = newTodoText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        store.add(text, priority: newTodoPriority, reward: newTodoReward)
        newTodoText = ""
        newTodoPriority = .normal
        newTodoReward = 0
    }
}

// ============ ⭐ 微信风格输入栏 ============
struct WeChatInputBar: View {
    @Binding var text: String
    let placeholder: String
    @ObservedObject var speechRecognizer: SpeechRecognizer
    let onSubmit: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            // 语音按钮
            Button(action: {
                speechRecognizer.requestPermission()
                if speechRecognizer.isRecording {
                    speechRecognizer.stopRecording()
                    text += speechRecognizer.transcribedText
                } else {
                    speechRecognizer.startRecording()
                }
            }) {
                Image(systemName: speechRecognizer.isRecording
                    ? "waveform.circle.fill"
                    : "mic.fill")
                    .font(.system(size: 22))
                    .foregroundColor(speechRecognizer.isRecording ? .red : .gray)
                    .frame(width: 40, height: 40)
            }

            // 输入框
            TextField(placeholder, text: $text)
                .font(.body)
                .submitLabel(.send)
                .onSubmit(onSubmit)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(.systemGray6))
                .clipShape(Capsule())
                .padding(.horizontal, 8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
        .overlay(Divider(), alignment: .top)
    }
}

// ============ 统计标签 ============
struct StatBadge: View {
    let title: String
    let count: Int
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.caption)
            Text("\(count)")
                .font(.caption.bold())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(color.opacity(0.15))
        .foregroundColor(color)
        .cornerRadius(12)
    }
}

// ============ ⭐ 待办行（带编辑按钮） ============
struct TodoRowView: View {
    let item: TodoItem
    let store: TodoStore
    let onComplete: () -> Void
    let onEdit: (() -> Void)?

    var body: some View {
        HStack {
            // 完成按钮 - 弹出完成选项
            Button(action: onComplete) {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(item.isDone ? .green : .gray.opacity(0.6))
                    .font(.title3)
            }
            .frame(minWidth: 44, minHeight: 44)

            // 标题 + 优先级颜色
            Text(item.title)
                .strikethrough(item.isDone)
                .foregroundColor(item.isDone ? .secondary : item.priority.color)
                .lineLimit(1)

            // 优先级标签（未完成时显示）
            if !item.isDone {
                Text(item.priority.rawValue)
                    .font(.caption2)
                    .foregroundColor(item.priority.color)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(item.priority.color.opacity(0.12))
                    .cornerRadius(6)
            }

            // 今日专注时长
            let todaySec = todayFocusTime(for: item.id)
            if todaySec > 0 {
                Text(fmtDuration(todaySec))
                    .font(.caption2)
                    .foregroundColor(.orange)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.orange.opacity(0.1))
                    .cornerRadius(6)
            }

            Spacer()
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .trailing) {
            if onEdit != nil {
                Button("编辑") { onEdit?() }.tint(.blue)
            }
            Button("删除", role: .destructive) { store.delete(item) }
        }
    }

    private func todayFocusTime(for itemId: UUID) -> Int {
        let today = Calendar.current.startOfDay(for: Date())
        return TimerRecordStore.shared.records
            .filter { $0.relatedItemId == itemId && $0.startTime >= today }
            .reduce(0) { $0 + $1.durationSeconds }
    }

    private func fmtDuration(_ s: Int) -> String {
        if s >= 3600 { return "\(s/3600)时\((s%3600)/60)分" }
        if s >= 60 { return "\(s/60)分" }
        return "\(s)秒"
    }
}

// ============ 计时器弹窗 ============
struct TimerSheetView: View {
    let itemTitle: String
    let itemType: String
    let itemId: UUID?
    let store: TimerRecordStore
    let onComplete: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var selectedMode: TimerMode = .countUp
    @State private var timerState: TimerState = .idle
    @State private var setMinutes = 25
    @State private var elapsedSeconds = 0
    @State private var remainingSeconds = 0
    @State private var timer: Timer? = nil
    @State private var startTime: Date? = nil
    @State private var keepScreenOn = true

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                // 标题
                Text("专注：\(itemTitle)")
                    .font(.headline)
                    .lineLimit(1)

                // 模式切换
                Picker("模式", selection: $selectedMode) {
                    Text("正计时").tag(TimerMode.countUp)
                    Text("倒计时").tag(TimerMode.countDown)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .onChange(of: selectedMode) { _, _ in resetTimer() }

                Spacer()

                // 时间设置（倒计时才显示）
                if selectedMode == .countDown && timerState == .idle {
                    HStack {
                        Picker("分", selection: $setMinutes) {
                            ForEach(1...120, id: \.self) { m in
                                Text("\(m) 分钟").tag(m)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(width: 150)
                        .clipped()
                    }
                }

                // 时间显示
                Text(timeDisplay)
                    .font(.system(size: 64, weight: .bold, design: .monospaced))
                    .foregroundColor(timerColor)

                Spacer()

                // 控制按钮
                HStack(spacing: 30) {
                    if timerState != .idle {
                        Button(action: resetTimer) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.title2)
                                .frame(width: 50, height: 50)
                                .background(Color(.systemGray5))
                                .clipShape(Circle())
                        }
                    }

                    Button(action: toggleTimer) {
                        Image(systemName: timerState == .running ? "pause.fill" : "play.fill")
                            .font(.title)
                            .foregroundColor(.white)
                            .frame(width: 64, height: 64)
                            .background(timerColor)
                            .clipShape(Circle())
                            .shadow(radius: 4)
                    }

                    if timerState == .running || timerState == .paused {
                        Button(action: finishNow) {
                            Image(systemName: "stop.fill")
                                .font(.title2)
                                .frame(width: 50, height: 50)
                                .background(Color(.systemGray5))
                                .clipShape(Circle())
                        }
                    }
                }

                // 常亮开关
                Toggle(isOn: $keepScreenOn) {
                    Label("保持屏幕常亮", systemImage: "sun.max.fill")
                        .font(.caption)
                }
                .tint(.orange)
                .padding(.horizontal)
            }
            .padding()
            .navigationTitle("专注计时")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private var timeDisplay: String {
        let total = selectedMode == .countUp ? elapsedSeconds : remainingSeconds
        let m = total / 60
        let s = total % 60
        return String(format: "%02d:%02d", m, s)
    }

    private var timerColor: Color {
        switch timerState {
        case .running: return .orange
        case .paused: return .secondary
        case .finished: return .green
        case .idle: return .primary
        }
    }

    private func toggleTimer() {
        switch timerState {
        case .idle: startTimer()
        case .running: pauseTimer()
        case .paused: resumeTimer()
        case .finished: resetTimer()
        }
    }

    private func startTimer() {
        if selectedMode == .countDown {
            remainingSeconds = setMinutes * 60
        } else {
            elapsedSeconds = 0
        }
        startTime = Date()
        timerState = .running
        UIApplication.shared.isIdleTimerDisabled = keepScreenOn

        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            if selectedMode == .countUp {
                elapsedSeconds += 1
            } else {
                if remainingSeconds > 0 {
                    remainingSeconds -= 1
                    if remainingSeconds == 0 { finishTimer() }
                }
            }
        }
    }

    private func pauseTimer() {
        timer?.invalidate(); timer = nil; timerState = .paused
    }

    private func resumeTimer() {
        timerState = .running
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            if selectedMode == .countUp { elapsedSeconds += 1 }
            else { if remainingSeconds > 0 { remainingSeconds -= 1; if remainingSeconds == 0 { finishTimer() } } }
        }
    }

    private func finishNow() {
        finishTimer()
    }

    private func finishTimer() {
        timer?.invalidate(); timer = nil
        timerState = .finished
        UIApplication.shared.isIdleTimerDisabled = false
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)

        // 保存计时记录
        let endTime = Date()
        let duration = selectedMode == .countUp ? elapsedSeconds : (setMinutes * 60 - remainingSeconds)
        if duration > 0, let start = startTime, let id = itemId {
            store.add(
                relatedItemId: id,
                relatedType: itemType,
                relatedTitle: itemTitle,
                startTime: start,
                endTime: endTime,
                durationSeconds: duration,
                mode: selectedMode.rawValue
            )
        }

        // 延迟后关闭（仅记录时长，不自动打卡）
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            dismiss()
        }
    }

    private func resetTimer() {
        timer?.invalidate(); timer = nil
        timerState = .idle; elapsedSeconds = 0; remainingSeconds = 0; startTime = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }
}

#Preview {
    TodoView()
}
