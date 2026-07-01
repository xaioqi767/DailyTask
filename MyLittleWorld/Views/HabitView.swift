import SwiftUI

// ============ 频率枚举 ============
enum HabitFrequency: String, Codable, CaseIterable {
    case daily = "每天"
    case weekly = "每周"
    case monthly = "每月"
}

// ============ 习惯数据模型 ============
struct Habit: Identifiable, Codable {
    let id: UUID
    var name: String
    var icon: String
    var color: String
    var frequency: HabitFrequency
    var weeklyDays: [Int]      // 1=周日 2=周一 ... 7=周六
    var monthlyDays: [Int]     // 1-31
    var reward: Int
    var isArchived: Bool
    var checkInDates: [Date]

    /// 今�?需要打卡吗？
    var needsCheckInToday: Bool {
        let cal = Calendar.current
        let today = Date()
        switch frequency {
        case .daily:
            return true
        case .weekly:
            let todayWeekday = cal.component(.weekday, from: today)
            return weeklyDays.contains(todayWeekday)
        case .monthly:
            let todayDay = cal.component(.day, from: today)
            return monthlyDays.contains(todayDay)
        }
    }

    var streakDays: Int {
        let cal = Calendar.current
        let sortedDates = checkInDates.sorted(by: >)
        guard let first = sortedDates.first else { return 0 }
        var count = 1
        let today = cal.startOfDay(for: Date())
        let firstDay = cal.startOfDay(for: first)
        let diff = cal.dateComponents([.day], from: firstDay, to: today).day ?? 0
        if diff > 1 { return 1 }
        for i in 1..<sortedDates.count {
            let prev = cal.startOfDay(for: sortedDates[i-1])
            let curr = cal.startOfDay(for: sortedDates[i])
            let daysBetween = cal.dateComponents([.day], from: curr, to: prev).day ?? 0
            if daysBetween == 1 { count += 1 } else { break }
        }
        return count
    }

    var isCheckedInToday: Bool {
        let today = Calendar.current.startOfDay(for: Date())
        return checkInDates.contains { Calendar.current.isDate($0, inSameDayAs: today) }
    }

    var monthlyCount: Int {
        let cal = Calendar.current
        let m = cal.component(.month, from: Date())
        let y = cal.component(.year, from: Date())
        return checkInDates.filter { cal.component(.month, from: $0) == m && cal.component(.year, from: $0) == y }.count
    }

    /// 频率文字
    var frequencyText: String {
        switch frequency {
        case .daily: return "每天"
        case .weekly:
            let names = weeklyDays.map { weekdayName($0) }
            return "每周 " + names.joined(separator: "/")
        case .monthly:
            let days = monthlyDays.sorted().map { "\($0)号" }
            return "每月 " + days.joined(separator: "/")
        }
    }

    private func weekdayName(_ w: Int) -> String {
        switch w {
        case 1: return "日"
        case 2: return "一"
        case 3: return "二"
        case 4: return "三"
        case 5: return "四"
        case 6: return "五"
        case 7: return "六"
        default: return ""
        }
    }

    init(id: UUID = UUID(), name: String, icon: String = "star.fill", color: String = "orange",
         frequency: HabitFrequency = .daily, weeklyDays: [Int] = [], monthlyDays: [Int] = [], reward: Int = 0, isArchived: Bool = false) {
        self.id = id
        self.name = name
        self.icon = icon
        self.color = color
        self.frequency = frequency
        self.weeklyDays = weeklyDays
        self.monthlyDays = monthlyDays
        self.reward = reward
        self.isArchived = isArchived
        self.checkInDates = []
    }

    mutating func checkIn() {
        let today = Calendar.current.startOfDay(for: Date())
        if !checkInDates.contains(where: { Calendar.current.isDate($0, inSameDayAs: today) }) {
            checkInDates.append(Date())
        }
    }
}

// ============ 数据管理 ============
@MainActor
class HabitStore: ObservableObject {
    static let shared = HabitStore()

    @Published var habits: [Habit] = [] { didSet { save() } }
    private let saveKey = "Habits"
    init() { load() }

    func add(name: String, icon: String = "star.fill", color: String = "orange",
             frequency: HabitFrequency = .daily, weeklyDays: [Int] = [], monthlyDays: [Int] = [], reward: Int = 0) {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        withAnimation { habits.append(Habit(name: name, icon: icon, color: color, frequency: frequency, weeklyDays: weeklyDays, monthlyDays: monthlyDays, reward: reward)) }
    }

    func update(_ habit: Habit, newName: String, newIcon: String, newColor: String,
                newFrequency: HabitFrequency, newWeeklyDays: [Int], newMonthlyDays: [Int], newReward: Int) {
        guard let i = habits.firstIndex(where: { $0.id == habit.id }) else { return }
        let t = newName.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        habits[i].name = t; habits[i].icon = newIcon; habits[i].color = newColor
        habits[i].frequency = newFrequency; habits[i].weeklyDays = newWeeklyDays; habits[i].monthlyDays = newMonthlyDays; habits[i].reward = newReward
    }

    func toggleCheckIn(_ habit: Habit) {
        guard let i = habits.firstIndex(where: { $0.id == habit.id }) else { return }
        let today = Calendar.current.startOfDay(for: Date())
        if habits[i].isCheckedInToday {
            habits[i].checkInDates.removeAll { Calendar.current.isDate($0, inSameDayAs: today) }
        } else {
            habits[i].checkIn()
        }
    }

    func delete(_ habit: Habit) { withAnimation { habits.removeAll { $0.id == habit.id } } }

    private func save() {
        if let d = try? JSONEncoder().encode(habits) { UserDefaults.standard.set(d, forKey: saveKey) }
    }
    private func load() {
        if let d = UserDefaults.standard.data(forKey: saveKey),
           let decoded = try? JSONDecoder().decode([Habit].self, from: d) { habits = decoded }
    }
}

let habitIcons = ["star.fill","heart.fill","flame.fill","book.fill","figure.run","drop.fill","leaf.fill","moon.fill","brain.head.profile","pencil","cup.and.saucer.fill","pill.fill","bed.double.fill","waterbottle.fill"]

let colorMap: [String: Color] = ["orange": .orange, "red": .red, "blue": .blue, "green": .green, "purple": .purple, "pink": .pink, "yellow": .yellow, "mint": .mint]

func colorFromName(_ name: String) -> Color {
    colorMap[name] ?? .orange
}

struct ColorCircleView: View {
    let colorName: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Circle()
            .fill(colorMap[colorName] ?? .orange)
            .frame(width: 32, height: 32)
            .overlay(
                Circle()
                    .stroke(isSelected ? Color.primary : Color.clear, lineWidth: 3)
            )
            .onTapGesture(perform: action)
    }
}

// ============ 习惯主界面 ============
struct HabitView: View {
    @StateObject private var store = HabitStore.shared
    @StateObject private var timerRecordStore = TimerRecordStore.shared
    @State private var showAddSheet = false
    @State private var editingHabit: Habit? = nil
    @State private var completingHabit: Habit? = nil
    @State private var showTimer = false
    @State private var timerItemId: UUID? = nil
    @State private var timerItemTitle = ""

    var body: some View {
        NavigationStack {
            List {
                if store.habits.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "star.fill").font(.system(size: 60)).foregroundColor(.secondary.opacity(0.5))
                        Text("还没有养成习惯\n点击右上角 + 添加").multilineTextAlignment(.center).foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 80).listRowBackground(Color.clear)
                }

                ForEach(store.habits.filter { !$0.isArchived }) { habit in
                    HabitRowView(habit: habit, store: store,
                        onCheckIn: { completingHabit = habit },
                        onEdit: { editingHabit = habit })
                }
                .onDelete { i in for x in i { if x < store.habits.count { store.delete(store.habits[x]) } } }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("习惯")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(action: { showAddSheet = true }) { Image(systemName: "plus") } }
            }
            .sheet(isPresented: $showAddSheet) { AddHabitView(store: store) }
            .sheet(item: $editingHabit) { habit in EditHabitView(store: store, habit: habit) }
            .sheet(item: $completingHabit) { h in
                HabitCompleteSheet(habit: h, store: store, showTimer: $showTimer, selectedItemId: $timerItemId, selectedItemTitle: $timerItemTitle)
            }
            .sheet(isPresented: $showTimer) {
                TimerSheetView(itemTitle: timerItemTitle, itemType: "habit", itemId: timerItemId, store: timerRecordStore, onComplete: {
                    if let id = timerItemId, let h = store.habits.first(where: { $0.id == id }) { store.toggleCheckIn(h) }
                })
            }
        }
    }
}

// ============ 习惯行（旧版样式 + 编辑） ============
struct HabitRowView: View {
    let habit: Habit
    let store: HabitStore
    let onCheckIn: () -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: habit.icon)
                .font(.title2)
                .foregroundColor(colorFromName(habit.color))
                .frame(width: 36, height: 36)
                .background(colorFromName(habit.color).opacity(0.15))
                .cornerRadius(10)

            VStack(alignment: .leading, spacing: 2) {
                Text(habit.name).font(.headline)
                HStack(spacing: 8) {
                    Label("\(habit.streakDays)天", systemImage: "flame.fill").font(.caption).foregroundColor(.orange)
                    Text(habit.frequencyText).font(.caption2).foregroundColor(.secondary)
                }
            }

            // 今日专注时长
            let sec = todayFocusTime(for: habit.id)
            if sec > 0 {
                Text(fmtDuration(sec))
                    .font(.caption2).foregroundColor(.orange)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.orange.opacity(0.1)).cornerRadius(6)
            }

            Spacer()

            Button(action: onCheckIn) {
                Image(systemName: habit.isCheckedInToday ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 26)).foregroundColor(habit.isCheckedInToday ? .green : .gray.opacity(0.5))
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .trailing) {
            Button("编辑", action: onEdit).tint(.blue)
            Button("删除", role: .destructive) { store.delete(habit) }
        }
        .swipeActions(edge: .leading) {
            Button("归档") {
                if let i = store.habits.firstIndex(where: { $0.id == habit.id }) {
                    store.habits[i].isArchived = true
                }
            }
            .tint(.orange)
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

// ============ 习惯完成弹窗 ============
struct HabitCompleteSheet: View {
    @AppStorage("totalSuns") private var totalSuns = 0
    @AppStorage("todaySuns") private var todaySuns = 0

    let habit: Habit
    let store: HabitStore
    @Binding var showTimer: Bool
    @Binding var selectedItemId: UUID?
    @Binding var selectedItemTitle: String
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
                                Text(habit.isCheckedInToday ? "取消打卡" : "直接标记今日完成").font(.caption).foregroundColor(.secondary)
                            }
                        }; Spacer()
                    }.padding().background(Color.green.opacity(0.1)).cornerRadius(12)
                }.foregroundColor(.primary)

                Button(action: { selectedItemId = habit.id; selectedItemTitle = habit.name; showTimer = true; dismiss() }) {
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

// ============ 添加习惯 ============
struct AddHabitView: View {
    @ObservedObject var store: HabitStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var selectedIcon = "star.fill"
    @State private var selectedColor = "orange"
    @State private var reward: Int = 0
    @State private var frequency: HabitFrequency = .daily
    @State private var weeklyDays: [Int] = []
    @State private var monthlyDays: [Int] = []

    let colors = ["orange","red","blue","green","purple","pink","yellow","mint"]

    let weekdays = [(2,"一"),(3,"二"),(4,"三"),(5,"四"),(6,"五"),(7,"六"),(1,"日")]

    var body: some View {
        NavigationStack {
            Form {
                Section("名称") {
                    TextField("习惯名称", text: $name)
                }

                Section("图标") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 12) {
                        ForEach(habitIcons, id: \.self) { icon in
                            Image(systemName: icon).font(.title3).frame(width: 40, height: 40)
                                .background(selectedIcon == icon ? Color.blue.opacity(0.2) : Color.clear).cornerRadius(8)
                                .onTapGesture { selectedIcon = icon }
                        }
                    }
                }

                Section("主题色") {
                    HStack(spacing: 12) {
                        ForEach(colors, id: \.self) { c in
                            Circle().fill(colorFromName(c)).frame(width: 32, height: 32)
                                .overlay(Circle().stroke(selectedColor == c ? Color.primary : Color.clear, lineWidth: 3))
                                .onTapGesture { selectedColor = c }
                        }
                    }
                }
                Section("奖励") {
                    HStack {
                        Text("小太阳")
                        Spacer()
                        HStack(spacing: 4) {
                            Image(systemName: "sun.max.fill").foregroundColor(.orange)
                            TextField("数量", value: $reward, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 60)
                                .keyboardType(.numberPad)
                            Text("个").foregroundColor(.secondary).font(.caption)
                        }
                    }
                }

                Section("频率") {
                    Picker("频率", selection: $frequency) {
                        ForEach(HabitFrequency.allCases, id: \.self) { f in Text(f.rawValue).tag(f) }
                    }
                    .pickerStyle(.segmented)

                    if frequency == .weekly {
                        HStack(spacing: 6) {
                            ForEach(Array(weekdays.enumerated()), id: \.offset) { _, day in
                                let val = day.0
                                let label = day.1
                                Text(label).font(.caption).frame(width: 36, height: 36)
                                    .background(weeklyDays.contains(val) ? Color.blue : Color(.systemGray5))
                                    .foregroundColor(weeklyDays.contains(val) ? .white : .primary)
                                    .clipShape(Circle())
                                    .onTapGesture {
                                        if weeklyDays.contains(val) {
                                            weeklyDays.removeAll { $0 == val }
                                        } else {
                                            weeklyDays.append(val)
                                        }
                                    }
                            }
                        }
                        .padding(.vertical, 4)

                        if !weeklyDays.isEmpty {
                            let names = weeklyDays.sorted().map { d in weekdays.first(where: { $0.0 == d })?.1 ?? "" }
                            Text("已选：每周\(names.joined(separator: "/"))")
                                .font(.caption).foregroundColor(.secondary)
                        }
                    }

                    if frequency == .monthly {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 6) {
                            ForEach(1..<32, id: \.self) { day in
                                Text("\(day)").font(.caption).frame(width: 32, height: 32)
                                    .background(monthlyDays.contains(day) ? Color.blue : Color(.systemGray5))
                                    .foregroundColor(monthlyDays.contains(day) ? .white : .primary)
                                    .clipShape(Circle())
                                    .onTapGesture {
                                        if monthlyDays.contains(day) {
                                            monthlyDays.removeAll { $0 == day }
                                        } else {
                                            monthlyDays.append(day)
                                        }
                                    }
                            }
                        }
                        .padding(.vertical, 4)

                        if !monthlyDays.isEmpty {
                            Text("已选：每月\(monthlyDays.sorted().map{"\($0)号"}.joined(separator: "/"))")
                                .font(.caption).foregroundColor(.secondary)
                        }
                    }
                }

                // 验证
                if frequency == .weekly && weeklyDays.isEmpty {
                    Text("请选择至少一天").font(.caption).foregroundColor(.red)
                }
                if frequency == .monthly && monthlyDays.isEmpty {
                    Text("请选择至少一天").font(.caption).foregroundColor(.red)
                }
            }
            .navigationTitle("添加习惯")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("添加") {
                        store.add(name: name, icon: selectedIcon, color: selectedColor, frequency: frequency, weeklyDays: weeklyDays, monthlyDays: monthlyDays, reward: reward)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty ||
                        (frequency == .weekly && weeklyDays.isEmpty) ||
                        (frequency == .monthly && monthlyDays.isEmpty))
                }
            }
        }
    }

}

// ============ 编辑习惯 ============
struct EditHabitView: View {
    @ObservedObject var store: HabitStore
    let habit: Habit
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var selectedIcon = "star.fill"
    @State private var selectedColor = "orange"
    @State private var reward: Int = 0
    @State private var frequency: HabitFrequency = .daily
    @State private var weeklyDays: [Int] = []
    @State private var monthlyDays: [Int] = []

    let colors = ["orange","red","blue","green","purple","pink","yellow","mint"]
    let weekdays = [(2,"一"),(3,"二"),(4,"三"),(5,"四"),(6,"五"),(7,"六"),(1,"日")]

    var body: some View {
        NavigationStack {
            Form {
                Section("名称") {
                    TextField("习惯名称", text: $name)
                }
                Section("图标") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 12) {
                        ForEach(habitIcons, id: \.self) { icon in
                            Image(systemName: icon).font(.title3).frame(width: 40, height: 40)
                                .background(selectedIcon == icon ? Color.blue.opacity(0.2) : Color.clear).cornerRadius(8)
                                .onTapGesture { selectedIcon = icon }
                        }
                    }
                }
                Section("主题色") {
                    HStack(spacing: 12) {
                        ForEach(colors, id: \.self) { c in
                            ColorCircleView(
                                colorName: c,
                                isSelected: selectedColor == c,
                                action: { selectedColor = c }
                            )
                        }
                    }
                }
                Section("奖励") {
                    HStack {
                        Text("小太阳")
                        Spacer()
                        HStack(spacing: 4) {
                            Image(systemName: "sun.max.fill").foregroundColor(.orange)
                            TextField("数量", value: $reward, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 60)
                                .keyboardType(.numberPad)
                            Text("个").foregroundColor(.secondary).font(.caption)
                        }
                    }
                }
                Section("频率") {
                    Picker("频率", selection: $frequency) {
                        ForEach(HabitFrequency.allCases, id: \.self) { f in
                            Text(f.rawValue).tag(f)
                        }
                    }
                    .pickerStyle(.segmented)

                    if frequency == .weekly {
                        HStack(spacing: 6) {
                            ForEach(Array(weekdays.enumerated()), id: \.offset) { _, day in
                                let val = day.0
                                let label = day.1
                                Text(label).font(.caption).frame(width: 36, height: 36)
                                    .background(weeklyDays.contains(val) ? Color.blue : Color(.systemGray5))
                                    .foregroundColor(weeklyDays.contains(val) ? .white : .primary)
                                    .clipShape(Circle())
                                    .onTapGesture {
                                        if weeklyDays.contains(val) {
                                            weeklyDays.removeAll { $0 == val }
                                        } else {
                                            weeklyDays.append(val)
                                        }
                                    }
                            }
                        }
                    }
                    if frequency == .monthly {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 6) {
                            ForEach(1..<32, id: \.self) { day in
                                Text("\(day)").font(.caption2).frame(width: 28, height: 28)
                                    .background(monthlyDays.contains(day) ? Color.blue : Color(.systemGray5))
                                    .foregroundColor(monthlyDays.contains(day) ? .white : .primary)
                                    .clipShape(Circle())
                                    .onTapGesture {
                                        if monthlyDays.contains(day) {
                                            monthlyDays.removeAll { $0 == day }
                                        } else {
                                            monthlyDays.append(day)
                                        }
                                    }
                            }
                        }
                    }
                }
            }
            .navigationTitle("编辑习惯")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        store.update(habit, newName: name, newIcon: selectedIcon, newColor: selectedColor, newFrequency: frequency, newWeeklyDays: weeklyDays, newMonthlyDays: monthlyDays, newReward: reward)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty ||
                        (frequency == .weekly && weeklyDays.isEmpty) ||
                        (frequency == .monthly && monthlyDays.isEmpty))
                }
            }
            .onAppear {
                name = habit.name; selectedIcon = habit.icon; selectedColor = habit.color
                reward = habit.reward; frequency = habit.frequency; weeklyDays = habit.weeklyDays; monthlyDays = habit.monthlyDays
            }
        }
    }
}


#Preview {
    HabitView()
}
