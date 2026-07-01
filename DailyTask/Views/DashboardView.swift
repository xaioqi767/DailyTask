import SwiftUI
import PhotosUI

// ============ 看板主页 ============
struct DashboardView: View {
    @StateObject private var todoStore = TodoStore.shared
    @StateObject private var habitStore = HabitStore.shared
    @StateObject private var timerRecordStore = TimerRecordStore.shared
    @StateObject private var speechRecognizer = SpeechRecognizer()

    // 语音识别
    @State private var showVoiceInput = false
    @State private var voiceText = ""
    @State private var detectedType: String? = nil  // "todo" or "habit"
    @State private var isProcessing = false

    // 待办完成弹窗
    @State private var completingTodo: TodoItem? = nil

    // 习惯完成弹窗
    @State private var completingHabit: Habit? = nil

    // 计时
    @State private var showTimer = false
    @State private var timerItemId: UUID? = nil
    @State private var timerItemTitle = ""
    @State private var timerItemType = ""

    @AppStorage("appBgColor") private var bgColor = "default"
    @AppStorage("appBgType") private var bgType = "color" // "color" or "photo"
    @AppStorage("customBgFile") private var customBgFile = ""
    @State private var showPhotoPicker = false
    @State private var selectedPhoto: PhotosPickerItem? = nil
    @State private var bgImage: Image? = nil
    @AppStorage("totalSuns") private var totalSuns = 0
    @AppStorage("showDailyNote") private var showDailyNote = true

    private var bgColorValue: Color {
        bgThemes.first(where: { $0.1 == bgColor })?.2 ?? Color(.systemGroupedBackground)
    }

    private func loadBg() {
        if bgType == "photo" && !customBgFile.isEmpty {
            let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(customBgFile)
            if let data = try? Data(contentsOf: url), let uiImage = UIImage(data: data) {
                bgImage = Image(uiImage: uiImage)
                return
            }
        }
        bgImage = nil
    }

    private var dailyQuote: String {
        let notes = NoteStore.shared.notes
        if notes.isEmpty { return "我的小世界" }
        let cal = Calendar.current
        let dayOfYear = cal.ordinality(of: .day, in: .year, for: Date()) ?? 1
        let index = dayOfYear % notes.count
        let quote = notes[index].content
        return quote.count > 25 ? String(quote.prefix(25)) + "…" : quote
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                        // 每日名言
                        Text(dailyQuote)
                            .font(.custom("LXGWWenKai-Regular", size: 44))
                            .frame(maxWidth: .infinity)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)

                        GreetingView()
                        .overlay(alignment: .topTrailing) {
                            // 调色板按钮
                            Menu {
                                Section("纯色背景") {
                                    ForEach(bgThemes, id: \.1) { theme in
                                        Button(action: {
                                            bgType = "color"
                                            bgColor = theme.1
                                            bgImage = nil
                                        }) {
                                            HStack {
                                                Circle().fill(theme.2).frame(width: 16, height: 16)
                                                Text(theme.0)
                                                if bgType == "color" && bgColor == theme.1 { Image(systemName: "checkmark") }
                                            }
                                        }
                                    }
                                }
                                Section("自定义") {
                                    Button(action: { showPhotoPicker = true }) {
                                        HStack {
                                            Image(systemName: "photo.on.rectangle")
                                            Text("选择照片作为背景")
                                        }
                                    }
                                    if bgType == "photo" {
                                        Button(role: .destructive, action: {
                                            bgType = "color"
                                            bgColor = "default"
                                            bgImage = nil
                                            customBgFile = ""
                                        }) {
                                            HStack {
                                                Image(systemName: "xmark.circle")
                                                Text("移除自定义背景")
                                            }
                                        }
                                    }
                                }
                            } label: {
                                Image(systemName: "paintpalette.fill")
                                    .font(.system(size: 32))
                                    .foregroundColor(.secondary)
                                    .background(Circle().fill(Color(.systemBackground).opacity(0.8)).frame(width: 44, height: 44))
                                    .padding(8)
                            }
                        }
                        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhoto, matching: .images)
                        .onChange(of: selectedPhoto) { _, newItem in
                            Task {
                                if let data = try? await newItem?.loadTransferable(type: Data.self) {
                                    if let filename = saveBgImage(data) {
                                        customBgFile = filename
                                        bgType = "photo"
                                        loadBg()
                                    }
                                }
                            }
                        }
                        .onAppear { loadBg() }

                    // 今日待办
                    TodayTodosView(
                        store: todoStore,
                        onComplete: { item in
                            completingTodo = item
                        }
                    )

                    // 今日习惯（只显示今天需要打卡的）
                    TodayHabitsView(
                        store: habitStore,
                        onCheckIn: { habit in
                            completingHabit = habit
                        }
                    )

                    }
                    .padding()
                }
            .background {
                if bgType == "photo", let img = bgImage {
                    img.resizable().scaledToFill().ignoresSafeArea().overlay(Color.white.opacity(0.4))
                } else {
                    bgColorValue.ignoresSafeArea()
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: speechRecognizer.isRecording ? "waveform.circle.fill" : "mic.circle.fill")
                    .font(.system(size: 52))
                    .foregroundColor(speechRecognizer.isRecording ? .red : .blue)
                    .background(Circle().fill(Color(.systemBackground).opacity(0.85)).frame(width: 68, height: 68))
                    .shadow(radius: 3)
                    .padding(20)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { _ in
                                if !speechRecognizer.isRecording {
                                    speechRecognizer.requestPermission()
                                    voiceText = ""
                                    detectedType = nil
                                    speechRecognizer.startRecording()
                                }
                            }
                            .onEnded { _ in
                                if speechRecognizer.isRecording {
                                    speechRecognizer.stopRecording()
                                    if !speechRecognizer.transcribedText.isEmpty {
                                        showVoiceInput = true
                                    }
                                }
                            }
                    )
            }
            .navigationTitle("我的小世界")
            // 待办完成弹窗
            .sheet(item: $completingTodo) { item in
                DashboardTodoSheet(
                    item: item,
                    store: todoStore,
                    showTimer: $showTimer,
                    timerItemId: $timerItemId,
                    timerItemTitle: $timerItemTitle,
                    timerItemType: $timerItemType
                )
            }
            // 习惯完成弹窗
            .sheet(item: $completingHabit) { habit in
                DashboardHabitSheet(
                    habit: habit,
                    store: habitStore,
                    showTimer: $showTimer,
                    timerItemId: $timerItemId,
                    timerItemTitle: $timerItemTitle,
                    timerItemType: $timerItemType
                )
            }
            // 计时器弹窗
            // 语音输入弹窗
            .sheet(isPresented: $showVoiceInput) {
                VoiceInputSheet(
                    speechRecognizer: speechRecognizer,
                    voiceText: $voiceText,
                    detectedType: $detectedType,
                    isProcessing: $isProcessing,
                    onAdd: { text, type in
                        if type == "habit" {
                            // 提取习惯名称（去掉"每天""坚持"等词）
                            var name = text
                                .replacingOccurrences(of: "每天", with: "")
                                .replacingOccurrences(of: "每周", with: "")
                                .replacingOccurrences(of: "坚持", with: "")
                                .replacingOccurrences(of: "习惯", with: "")
                                .trimmingCharacters(in: .whitespaces)
                            if name.isEmpty { name = text }
                            habitStore.add(name: name)
                            showVoiceInput = false
                        } else {
                            todoStore.add(text)
                            showVoiceInput = false
                        }
                    }
                )
            }
            .sheet(isPresented: $showTimer) {
                TimerSheetView(
                    itemTitle: timerItemTitle,
                    itemType: timerItemType,
                    itemId: timerItemId,
                    store: timerRecordStore,
                    onComplete: {
                        if timerItemType == "todo", let id = timerItemId {
                            if let item = todoStore.items.first(where: { $0.id == id }) {
                                todoStore.toggle(item)
                            }
                        } else if timerItemType == "habit", let id = timerItemId {
                            if let h = habitStore.habits.first(where: { $0.id == id }) {
                                habitStore.toggleCheckIn(h)
                            }
                        }
                    }
                )
            }
        }
    }
}


// ============ 日期问候 ============
let bgThemes: [(String, String, Color)] = [
    ("默认", "default", Color(.systemGroupedBackground)),
    ("暖阳", "warm", Color.orange.opacity(0.06)),
    ("清新", "green", Color.green.opacity(0.06)),
    ("星空", "blue", Color.blue.opacity(0.06)),
]

// 保存/读取自定义背景图片
func saveBgImage(_ data: Data) -> String? {
    let filename = "custom_bg.jpg"
    let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(filename)
    do {
        try data.write(to: url)
        return filename
    } catch { return nil }
}

func loadBgImage() -> Image? {
    let filename = UserDefaults.standard.string(forKey: "customBgFile") ?? ""
    guard !filename.isEmpty else { return nil }
    let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(filename)
    guard let data = try? Data(contentsOf: url), let uiImage = UIImage(data: data) else { return nil }
    return Image(uiImage: uiImage)
}

struct GreetingView: View {
    @AppStorage("totalSuns") private var totalSuns = 0
    @AppStorage("todaySuns") private var todaySuns = 0
    @AppStorage("todaySunsDate") private var todaySunsDate = ""

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h { case 5..<12: return "早上好 🌤"; case 12..<18: return "下午好 ☀️"; default: return "晚上好 🌙" }
    }
    private var dateString: String {
        let f = DateFormatter(); f.locale = Locale(identifier: "zh-Hans"); f.dateFormat = "M月d日 EEEE"
        return f.string(from: Date())
    }

    private func checkDay() {
        let today = dateString
        if todaySunsDate.isEmpty {
            todaySunsDate = today
        } else if todaySunsDate != today {
            todaySuns = 0
            todaySunsDate = today
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(greeting).font(.title.bold())
                    Text(dateString).font(.subheadline).foregroundColor(.secondary)
                }
                Spacer()
            }

            HStack(spacing: 16) {
                HStack(spacing: 3) {
                    Image(systemName: "sun.max.fill").foregroundColor(.orange).font(.caption)
                    Text("今日 \(todaySuns)").font(.subheadline).foregroundColor(.orange)
                }
                HStack(spacing: 3) {
                    Image(systemName: "sun.max.fill").foregroundColor(.orange).font(.caption)
                    Text("累计 \(totalSuns)").font(.subheadline).foregroundColor(.orange)
                }
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding().background(.regularMaterial).cornerRadius(16)
        .onAppear(perform: checkDay)
    }
}

// ============ 每日笔记 ============
struct DailyNoteView: View {
    @AppStorage("showDailyNote") private var showDailyNote = true

    private var dailyNote: String {
        let notes = NoteStore.shared.notes
        if notes.isEmpty { return "" }
        // 用日期做种子，每天固定显示一条
        let cal = Calendar.current
        let dayOfYear = cal.ordinality(of: .day, in: .year, for: Date()) ?? 1
        let index = dayOfYear % notes.count
        return notes[index].content
    }

    var body: some View {
        if showDailyNote && !dailyNote.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "quote.opening").foregroundColor(.secondary).font(.caption)
                Text(dailyNote).font(.subheadline).foregroundColor(.secondary).lineLimit(2)
                Spacer()
                Button(action: { showDailyNote = false }) {
                    Image(systemName: "xmark").font(.caption2).foregroundStyle(.tertiary)
                }
            }
            .padding().background(.regularMaterial).cornerRadius(16)
        }
    }
}

// 专注时长辅助
@MainActor
func todayFocusTime(for itemId: UUID) -> Int {
    let today = Calendar.current.startOfDay(for: Date())
    return TimerRecordStore.shared.records
        .filter { $0.relatedItemId == itemId && $0.startTime >= today }
        .reduce(0) { $0 + $1.durationSeconds }
}

func fmtDuration(_ s: Int) -> String {
    if s >= 3600 { return "\(s/3600)时\((s%3600)/60)分" }
    if s >= 60 { return "\(s/60)分" }
    return "\(s)秒"
}

// ============ 今日待办（可点击） ============
struct TodayTodosView: View {
    @ObservedObject var store: TodoStore
    let onComplete: (TodoItem) -> Void
    @AppStorage("todoShowCount") private var showCount = 5

    var undoneItems: [TodoItem] { store.items.filter { !$0.isDone } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("今日待办", systemImage: "checklist").font(.headline)
                Spacer()
                Menu("显示\(showCount)项") {
                    ForEach([3,5,10,20], id: \.self) { n in
                        Button("\(n)项") { [n] in showCount = n }
                    }
                }
                .font(.caption).foregroundColor(.secondary)
                Text("\(undoneItems.count) 项未完成").font(.caption).foregroundColor(.orange)
            }

            if undoneItems.isEmpty {
                Text("全部完成！🎉").font(.subheadline).foregroundColor(.green).padding(.vertical, 8)
            } else {
                let sorted = undoneItems.sorted { $0.priority.sortOrder < $1.priority.sortOrder }.prefix(showCount)
                ForEach(sorted) { item in
                    Button(action: { onComplete(item) }) {
                        HStack {
                            Image(systemName: "circle").foregroundColor(item.priority.color)
                            Text(item.title)
                                .font(.subheadline)
                                .foregroundColor(item.priority.color)
                                .lineLimit(1)
                            Spacer()
                            Text(item.priority.rawValue)
                                .font(.caption2)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(item.priority.color.opacity(0.12))
                                .cornerRadius(6)
                            let sec = todayFocusTime(for: item.id)
                            if sec > 0 {
                                Text(fmtDuration(sec))
                                    .font(.caption2).foregroundColor(.orange)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.orange.opacity(0.1)).cornerRadius(6)
                            }
                        }
                    }
                }
            }

            if undoneItems.count > showCount {
                Text("还有 \(undoneItems.count - showCount) 项...").font(.caption).foregroundColor(.secondary)
            }

            NavigationLink(destination: TodoView()) {
                Text("查看全部 →").font(.caption).foregroundColor(.blue)
            }
        }
        .padding().background(.regularMaterial).cornerRadius(16)
    }
}

// ============ 今日习惯（仅今天需打卡的，可点击） ============
struct TodayHabitsView: View {
    @ObservedObject var store: HabitStore
    let onCheckIn: (Habit) -> Void
    @AppStorage("habitShowCount") private var showCount = 5

    /// 今天需要打卡的习惯
    var todayHabits: [Habit] { store.habits.filter { $0.needsCheckInToday } }
    var checkedCount: Int { todayHabits.filter(\.isCheckedInToday).count }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("今日习惯", systemImage: "star.fill").font(.headline)
                Spacer()
                Menu("显示\(showCount)项") {
                    ForEach([3,5,10,20], id: \.self) { n in
                        Button("\(n)项") { [n] in showCount = n }
                    }
                }
                .font(.caption).foregroundColor(.secondary)
                if !todayHabits.isEmpty {
                    Text("\(checkedCount)/\(todayHabits.count)").font(.caption).foregroundColor(.orange)
                }
            }

            if todayHabits.isEmpty {
                Text(store.habits.isEmpty ? "还没有习惯" : "今天没有需要打卡的习惯").font(.subheadline).foregroundColor(.secondary).padding(.vertical, 8)
            } else {
                ForEach(todayHabits.prefix(showCount)) { habit in
                    Button(action: { onCheckIn(habit) }) {
                        HStack {
                            Image(systemName: habit.icon).foregroundColor(colorFromName(habit.color))
                            Text(habit.name).font(.subheadline)
                            let sec = todayFocusTime(for: habit.id)
                            if sec > 0 {
                                Text(fmtDuration(sec))
                                    .font(.caption2).foregroundColor(.orange)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.orange.opacity(0.1)).cornerRadius(6)
                            }
                            Spacer()
                            Text(habit.isCheckedInToday ? "已打卡 ✔" : "未打卡")
                                .font(.caption).foregroundColor(habit.isCheckedInToday ? .green : .secondary)
                        }
                    }
                }
            }

            NavigationLink(destination: HabitView()) {
                Text("查看全部 →").font(.caption).foregroundColor(.blue)
            }
        }
        .padding().background(.regularMaterial).cornerRadius(16)
    }

}

// ============ 看板待办完成弹窗 ============
struct DashboardTodoSheet: View {
    @AppStorage("totalSuns") private var totalSuns = 0
    @AppStorage("todaySuns") private var todaySuns = 0

    let item: TodoItem
    let store: TodoStore
    @Binding var showTimer: Bool
    @Binding var timerItemId: UUID?
    @Binding var timerItemTitle: String
    @Binding var timerItemType: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 24) {
            Text("「\(item.title)」").font(.headline).lineLimit(2)
            Text(item.isDone ? "要取消完成？" : "要如何完成？").font(.subheadline).foregroundColor(.secondary)
            VStack(spacing: 12) {
                Button(action: {
                    let earned = max(item.reward, 1)
                    if !item.isDone {
                        totalSuns += earned
                        todaySuns += earned
                    } else {
                        totalSuns = max(0, totalSuns - earned)
                        todaySuns = max(0, todaySuns - earned)
                    }
                    store.toggle(item); dismiss()
                }) {
                    HStack {
                        Image(systemName: "checkmark.circle.fill").font(.title2)
                        VStack(alignment: .leading) {
                            Text("快速完成").font(.body.bold())
                            if item.isDone {
                                Text("取消完成，扣除小太阳").font(.caption).foregroundColor(.secondary)
                            } else {
                                let s = item.reward > 0 ? item.reward : 1
                                Text("获得 \(s) 个小太阳 ☀️").font(.caption).foregroundColor(.orange)
                            }
                        }; Spacer()
                    }.padding().background(Color.green.opacity(0.1)).cornerRadius(12)
                }.foregroundColor(.primary)

                Button(action: { timerItemId = item.id; timerItemTitle = item.title; timerItemType = "todo"; showTimer = true; dismiss() }) {
                    HStack {
                        Image(systemName: "timer").font(.title2)
                        VStack(alignment: .leading) {
                            Text("专注计时").font(.body.bold())
                            Text("计时完成后自动标记完成").font(.caption).foregroundColor(.secondary)
                        }; Spacer()
                    }.padding().background(Color.orange.opacity(0.1)).cornerRadius(12)
                }.foregroundColor(.primary)
            }
            Button("取消", role: .cancel) { dismiss() }.foregroundColor(.secondary)
        }.padding().presentationDetents([.height(320)])
    }
}

// ============ 看板习惯完成弹窗 ============
struct DashboardHabitSheet: View {
    @AppStorage("totalSuns") private var totalSuns = 0
    @AppStorage("todaySuns") private var todaySuns = 0

    let habit: Habit
    let store: HabitStore
    @Binding var showTimer: Bool
    @Binding var timerItemId: UUID?
    @Binding var timerItemTitle: String
    @Binding var timerItemType: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 24) {
            Text("「\(habit.name)」").font(.headline)
            Text(habit.isCheckedInToday ? "今天已打卡" : "如何记录今天？").font(.subheadline).foregroundColor(.secondary)
            VStack(spacing: 12) {
                Button(action: {
                    let earned = max(habit.reward, 1)
                    if !habit.isCheckedInToday {
                        totalSuns += earned
                        todaySuns += earned
                    } else {
                        totalSuns = max(0, totalSuns - earned)
                        todaySuns = max(0, todaySuns - earned)
                    }
                    store.toggleCheckIn(habit); dismiss()
                }) {
                    HStack {
                        Image(systemName: "checkmark.circle.fill").font(.title2)
                        VStack(alignment: .leading) {
                            Text("快速打卡").font(.body.bold())
                            if !habit.isCheckedInToday {
                                let s = habit.reward > 0 ? habit.reward : 1
                                Text("获得 \(s) 个小太阳 ☀️").font(.caption).foregroundColor(.orange)
                            } else {
                                Text("取消打卡").font(.caption).foregroundColor(.secondary)
                            }
                        }; Spacer()
                    }.padding().background(Color.green.opacity(0.1)).cornerRadius(12)
                }.foregroundColor(.primary)

                Button(action: { timerItemId = habit.id; timerItemTitle = habit.name; timerItemType = "habit"; showTimer = true; dismiss() }) {
                    HStack {
                        Image(systemName: "timer").font(.title2)
                        VStack(alignment: .leading) {
                            Text("专注计时").font(.body.bold())
                            Text("计时完成后自动打卡").font(.caption).foregroundColor(.secondary)
                        }; Spacer()
                    }.padding().background(Color.orange.opacity(0.1)).cornerRadius(12)
                }.foregroundColor(.primary)
            }
            Button("取消", role: .cancel) { dismiss() }.foregroundColor(.secondary)
        }.padding().presentationDetents([.height(320)])
    }
}

// ============ 语音输入弹窗 ============
struct VoiceInputSheet: View {
    @ObservedObject var speechRecognizer: SpeechRecognizer
    @Binding var voiceText: String
    @Binding var detectedType: String?
    @Binding var isProcessing: Bool
    let onAdd: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss

    private func analyzeText(_ text: String) -> String {
        let habitKeywords = ["每天","每周","每月","坚持","习惯","养成","打卡","每天都要"]
        for kw in habitKeywords {
            if text.contains(kw) { return "habit" }
        }
        return "todo"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                // 录音动画
                ZStack {
                    Circle()
                        .fill(speechRecognizer.isRecording ? Color.red.opacity(0.15) : Color.blue.opacity(0.1))
                        .frame(width: 100, height: 100)

                    Image(systemName: speechRecognizer.isRecording
                        ? "waveform.circle.fill" : "mic.circle.fill")
                        .font(.system(size: 50))
                        .foregroundColor(speechRecognizer.isRecording ? .red : .blue)
                }

                if speechRecognizer.isRecording {
                    Text("正在聆听...")
                        .font(.headline).foregroundColor(.red)
                    Text("说完后点击停止")
                        .font(.caption).foregroundColor(.secondary)
                }

                // 识别结果
                if !speechRecognizer.transcribedText.isEmpty && !speechRecognizer.isRecording {
                    VStack(spacing: 12) {
                        Text("识别结果").font(.headline)

                        Text(speechRecognizer.transcribedText)
                            .font(.body).padding().background(Color(.systemGray6)).cornerRadius(12)

                        // 智能识别类型
                        let type = analyzeText(speechRecognizer.transcribedText)
                        HStack {
                            Image(systemName: type == "habit" ? "star.fill" : "checklist")
                                .foregroundColor(type == "habit" ? .orange : .blue)
                            Text(type == "habit" ? "识别为：习惯" : "识别为：待办")
                                .font(.subheadline).foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(Color(.systemGray6)).cornerRadius(20)
                    }
                }

                Spacer()

                // 控制按钮
                HStack(spacing: 30) {
                    if !speechRecognizer.transcribedText.isEmpty && !speechRecognizer.isRecording {
                        Button(action: {
                            let type = analyzeText(speechRecognizer.transcribedText)
                            onAdd(speechRecognizer.transcribedText, type)
                        }) {
                            Label("添加", systemImage: "plus.circle.fill")
                                .font(.headline).foregroundColor(.white)
                                .padding(.horizontal, 30).padding(.vertical, 12)
                                .background(Color.blue).cornerRadius(24)
                        }
                    }

                    Button(action: {
                        if speechRecognizer.isRecording {
                            speechRecognizer.stopRecording()
                        } else {
                            speechRecognizer.startRecording()
                        }
                    }) {
                        Text(speechRecognizer.isRecording ? "停止" : "重新录音")
                            .font(.headline)
                            .padding(.horizontal, 24).padding(.vertical, 12)
                            .background(speechRecognizer.isRecording ? Color.red.opacity(0.1) : Color(.systemGray6))
                            .foregroundColor(speechRecognizer.isRecording ? .red : .primary)
                            .cornerRadius(24)
                    }
                }
            }
            .padding()
            .navigationTitle("语音输入")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") {
                        if speechRecognizer.isRecording { speechRecognizer.stopRecording() }
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview { DashboardView() }
