import SwiftUI

// ============ 时间统计视图 ============
enum StatsTimeScope: String, CaseIterable {
    case day = "当天"
    case week = "本周"
    case month = "本月"
}

struct StatsView: View {
    @StateObject private var habitStore = HabitStore.shared
    @StateObject private var timerRecordStore = TimerRecordStore.shared

    @State private var scope: StatsTimeScope = .day
    @State private var showDetail = false
    @State private var detailDate: Date = Date()
    @State private var detailName = ""
    @State private var detailItemId: UUID? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("时间范围", selection: $scope) {
                    ForEach(StatsTimeScope.allCases, id: \.self) { s in
                        Text(s.rawValue).tag(s)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                List {
                    if habitStore.habits.isEmpty {
                        VStack(spacing: 16) {
                            Image(systemName: "chart.bar.xaxis")
                                .font(.system(size: 60)).foregroundColor(.secondary.opacity(0.5))
                            Text("还没有习惯数据\n添加习惯后，这里会显示统计").multilineTextAlignment(.center).foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 80).listRowBackground(Color.clear)
                    }

                    Section("✅ 习惯") {
                        ForEach(habitStore.habits) { habit in
                            StatsItemCard(
                                title: habit.name,
                                icon: habit.icon,
                                color: colorFromName(habit.color),
                                itemId: habit.id,
                                scope: scope,
                                timerRecords: timerRecordStore.records,
                                onTapDay: { date in
                                    detailDate = date
                                    detailName = habit.name
                                    detailItemId = habit.id
                                    showDetail = true
                                }
                            )
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .navigationTitle("统计")
            .sheet(isPresented: $showDetail) {
                DayDetailView(
                    date: detailDate,
                    itemName: detailName,
                    itemId: detailItemId,
                    records: timerRecordStore.records
                )
            }
        }
    }
}

// ============ 单个习惯统计卡片 ============
struct StatsItemCard: View {
    let title: String
    let icon: String
    let color: Color
    let itemId: UUID
    let scope: StatsTimeScope
    let timerRecords: [TimerRecord]
    let onTapDay: (Date) -> Void
    /// 直接观察数据源，确保统计计算始终使用最新记录
    @ObservedObject private var recordStore = TimerRecordStore.shared

    private var records: [TimerRecord] { recordStore.records }
    private let cal = Calendar.current

    /// 直接从共享 store 读取最新的习惯数据
    private var habit: Habit? {
        HabitStore.shared.habits.first { $0.id == itemId }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon).foregroundColor(color).font(.title3)
                Text(title).font(.headline).lineLimit(1)
                Spacer()
            }

            switch scope {
            case .day: todayStats
            case .week: weekStats
            case .month: monthStats
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: - 当天统计
    private var todayStats: some View {
        VStack(alignment: .leading, spacing: 4) {
            let todaySeconds = focusTimeInDay(Date())
            HStack {
                Label(fmtDuration(todaySeconds), systemImage: "timer")
                    .font(.subheadline).foregroundColor(.orange)
                if let h = habit {
                    Text(h.isCheckedInToday ? "✅ 已打卡" : "⭕ 未打卡")
                        .font(.caption).foregroundColor(h.isCheckedInToday ? .green : .secondary)
                }
            }
        }
    }

    // MARK: - 本周统计（自动适配地区每周第一天）
    private var weekStats: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                VStack {
                    Text("\(focusDaysInWeek())天").font(.title3.bold()).foregroundColor(.orange)
                    Text("专注天数").font(.caption2).foregroundColor(.secondary)
                }
                VStack {
                    Text("\(focusTimeInWeek()/60)分").font(.title3.bold()).foregroundColor(.blue)
                    Text("总时长").font(.caption2).foregroundColor(.secondary)
                }
                if let h = habit {
                    VStack {
                        Text("\(h.weeklyCheckInCount)天").font(.title3.bold()).foregroundColor(.green)
                        Text("打卡").font(.caption2).foregroundColor(.secondary)
                    }
                }
            }

            // 本周每日（预生成数据，用 .borderless 避免按钮冲突）
            WeekRowView(dates: weekdayDates, cal: cal, itemId: itemId, records: records, checkedDates: checkedDateSet, onTapDay: onTapDay)
                .buttonStyle(.borderless)
        }
    }

    /// 所有已打卡日期的标准化集合（用于快速查询）
    private var checkedDateSet: Set<Date> {
        guard let h = habit else { return Set() }
        return Set(h.checkInDates.map { cal.startOfDay(for: $0) })
    }

    // MARK: - 本月统计（自动适配地区每周第一天）
    private var monthStats: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                VStack {
                    Text("\(focusDaysInMonth())天").font(.title3.bold()).foregroundColor(.orange)
                    Text("专注天数").font(.caption2).foregroundColor(.secondary)
                }
                VStack {
                    Text("\(focusTimeInMonth()/60)分").font(.title3.bold()).foregroundColor(.blue)
                    Text("总时长").font(.caption2).foregroundColor(.secondary)
                }
                if let h = habit {
                    VStack {
                        Text("\(h.monthlyCount)天").font(.title3.bold()).foregroundColor(.green)
                        Text("打卡").font(.caption2).foregroundColor(.secondary)
                    }
                }
            }

            MonthGridView(
                cal: cal,
                firstWeekday: cal.firstWeekday,
                itemId: itemId,
                records: records,
                checkedDays: checkedDaySet,
                onTapDay: onTapDay
            )
        }
    }

    // MARK: - 日期范围（用 weekday 偏移计算，避免 iOS 18 Foundation yearForWeekOfYear bug）

    private var currentWeekRange: (start: Date, end: Date) {
        let today = Date()
        // 从今天倒退到地区每周第一天（中国=周一，美国=周日）
        let weekday = cal.component(.weekday, from: today)  // 1=Sun … 7=Sat
        let daysFromFirst = (weekday - cal.firstWeekday + 7) % 7
        let start = cal.date(byAdding: .day, value: -daysFromFirst, to: today)!
        let end = cal.date(byAdding: .day, value: 7, to: start)!
        return (start, end)
    }

    private var currentMonthRange: (start: Date, end: Date) {
        let start = cal.date(from: cal.dateComponents([.year, .month], from: Date()))!
        let end = cal.date(byAdding: .month, value: 1, to: start)!
        return (start, end)
    }

    private func dayRange(_ date: Date) -> (start: Date, end: Date) {
        let start = cal.startOfDay(for: date)
        let end = cal.date(byAdding: .day, value: 1, to: start)!
        return (start, end)
    }

    /// 星期标签表（按地区每周第一天排序，如中国=["一","二",...,"日"]）
    private let weekdaySymbols = ["日","一","二","三","四","五","六"]

    private var orderedWeekdayLabels: [String] {
        let fw = cal.firstWeekday - 1  // 0-based
        return Array(weekdaySymbols[fw...]) + weekdaySymbols[..<fw]
    }

    private func weekdayLabel(_ weekday: Int) -> String {
        weekdaySymbols[(weekday - 1 + 7) % 7]
    }

    /// 本周的 7 天日期数组（按地区每周第一天排序）
    private var weekdayDates: [Date] {
        let range = currentWeekRange
        return (0..<7).map { cal.date(byAdding: .day, value: $0, to: range.start) ?? range.start }
    }

    /// 当月已打卡日期的集合（用于 MonthGridView 快速查找）
    private var checkedDaySet: Set<Int> {
        guard let h = habit else { return Set() }
        let m = cal.component(.month, from: Date())
        let y = cal.component(.year, from: Date())
        return Set(h.checkInDates.filter { d in
            cal.component(.month, from: d) == m && cal.component(.year, from: d) == y
        }.map { cal.component(.day, from: $0) })
    }

    /// 直接从共享 store 查打卡状态（确保数据最新）
    private func wasCheckedOnDay(_ date: Date) -> Bool {
        guard let h = habit else { return false }
        return h.checkInDates.contains { cal.isDate($0, inSameDayAs: date) }
    }

    private func hasRecordOnDay(_ date: Date) -> Bool {
        let range = dayRange(date)
        return records.contains { $0.relatedItemId == itemId && $0.startTime >= range.start && $0.startTime < range.end }
    }

    private func focusTimeInDay(_ date: Date) -> Int {
        let range = dayRange(date)
        return records.filter { $0.relatedItemId == itemId && $0.startTime >= range.start && $0.startTime < range.end }
            .reduce(0) { $0 + $1.durationSeconds }
    }

    private func focusDaysInWeek() -> Int {
        let range = currentWeekRange
        return Set(records.filter { $0.relatedItemId == itemId && $0.startTime >= range.start && $0.startTime < range.end }
            .map { cal.startOfDay(for: $0.startTime) }).count
    }

    private func focusTimeInWeek() -> Int {
        let range = currentWeekRange
        return records.filter { $0.relatedItemId == itemId && $0.startTime >= range.start && $0.startTime < range.end }
            .reduce(0) { $0 + $1.durationSeconds }
    }

    private func focusDaysInMonth() -> Int {
        let range = currentMonthRange
        return Set(records.filter { $0.relatedItemId == itemId && $0.startTime >= range.start && $0.startTime < range.end }
            .map { cal.startOfDay(for: $0.startTime) }).count
    }

    private func focusTimeInMonth() -> Int {
        let range = currentMonthRange
        return records.filter { $0.relatedItemId == itemId && $0.startTime >= range.start && $0.startTime < range.end }
            .reduce(0) { $0 + $1.durationSeconds }
    }

    private func fmtDuration(_ s: Int) -> String {
        if s >= 3600 { return "\(s/3600)时\((s%3600)/60)分" }
        if s >= 60 { return "\(s/60)分\(s%60)秒" }
        return "\(s)秒"
    }
}

// ============ 习惯周打卡辅助 ============
extension Habit {
    var weeklyCheckInCount: Int {
        let cal = Calendar.current
        let today = Date()
        let weekday = cal.component(.weekday, from: today)
        let daysFromFirst = (weekday - cal.firstWeekday + 7) % 7
        let weekStart = cal.date(byAdding: .day, value: -daysFromFirst, to: today)!
        let weekEnd = cal.date(byAdding: .day, value: 7, to: weekStart)!
        return checkInDates.filter { $0 >= weekStart && $0 < weekEnd }.count
    }
}

// ============ 日详情弹窗 ============
struct DayDetailView: View {
    let date: Date
    let itemName: String
    let itemId: UUID?
    let records: [TimerRecord]
    @Environment(\.dismiss) private var dismiss

    private let cal = Calendar.current

    var dayRecords: [TimerRecord] {
        records.filter { rec in
            guard cal.isDate(rec.startTime, inSameDayAs: date) else { return false }
            if let id = itemId { return rec.relatedItemId == id }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 8) {
                        Text(dateString).font(.title3.bold())
                        Text(itemName).font(.headline).foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                }

                if dayRecords.isEmpty {
                    Text("当天没有专注记录").foregroundColor(.secondary).padding(.vertical, 20)
                        .frame(maxWidth: .infinity).listRowBackground(Color.clear)
                }

                Section("专注记录") {
                    ForEach(dayRecords.sorted(by: { $0.startTime < $1.startTime })) { record in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(record.mode == "countUp" ? "正计时" : "倒计时").font(.subheadline)
                                Text(record.startTime, style: .time).font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            Text(fmtDuration(record.durationSeconds))
                                .font(.body.bold()).foregroundColor(.orange)
                        }
                    }
                }

                let total = dayRecords.reduce(0) { $0 + $1.durationSeconds }
                Section {
                    HStack {
                        Text("当日总计").font(.headline)
                        Spacer()
                        Text(fmtDuration(total)).font(.title3.bold()).foregroundColor(.orange)
                    }
                }
            }
            .navigationTitle("专注详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private var dateString: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh-Hans")
        f.dateFormat = "M月d日 EEEE"
        return f.string(from: date)
    }

    private func fmtDuration(_ s: Int) -> String {
        if s >= 3600 { return "\(s/3600)时\((s%3600)/60)分" }
        if s >= 60 { return "\(s/60)分\(s%60)秒" }
        return "\(s)秒"
    }
}

// ============ 周视图行（预生成每日数据，避免闭包捕获问题） ============
private struct WeekRowView: View {
    let dates: [Date]
    let cal: Calendar
    let itemId: UUID
    let records: [TimerRecord]
    let checkedDates: Set<Date>
    let onTapDay: (Date) -> Void

    private struct DayInfo: Identifiable {
        let id = UUID()
        let date: Date
        let label: String
        let dayNum: Int
        let isChecked: Bool
        let hasFocus: Bool
        let focusSec: Int
    }

    private var dayInfos: [DayInfo] {
        dates.map { date in
            let dayNum = cal.component(.weekday, from: date)
            let labels = ["日","一","二","三","四","五","六"]
            let start = cal.startOfDay(for: date)
            let end = cal.date(byAdding: .day, value: 1, to: start)!
            return DayInfo(
                date: date,
                label: labels[dayNum - 1],
                dayNum: cal.component(.day, from: date),
                isChecked: checkedDates.contains(start),
                hasFocus: records.contains(where: { $0.relatedItemId == itemId && $0.startTime >= start && $0.startTime < end }),
                focusSec: records.filter { $0.relatedItemId == itemId && $0.startTime >= start && $0.startTime < end }
                    .reduce(0) { $0 + $1.durationSeconds }
            )
        }
    }

    var body: some View {
        let items = dayInfos
        HStack(spacing: 4) {
            ForEach(items) { info in
                Button(action: { onTapDay(info.date) }) {
                    VStack(spacing: 2) {
                        Text(info.label).font(.system(size: 9))
                        Text("\(info.dayNum)").font(.system(size: 10))
                        RoundedRectangle(cornerRadius: 3)
                            .fill(info.isChecked ? Color.green : (info.hasFocus ? Color.orange : Color(.systemGray5)))
                            .frame(height: 3)
                        if info.focusSec > 0 {
                            Text("\(info.focusSec/60)").font(.system(size: 8)).foregroundColor(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(4)
                    .background(
                        info.isChecked ? Color.green.opacity(0.15) :
                        cal.isDateInToday(info.date) ? Color.orange.opacity(0.1) :
                        Color.clear
                    )
                    .cornerRadius(6)
                }
            }
        }
    }
}

// ============ 月视图网格（独立 View，预生成日期数组避免捕获问题） ============
private struct MonthGridView: View {
    let cal: Calendar
    let firstWeekday: Int
    let itemId: UUID
    let records: [TimerRecord]
    let checkedDays: Set<Int>
    let onTapDay: (Date) -> Void

    /// 预生成当月每一天的数据，id 用 UUID 确保每次重建避免闭包缓存
    private struct DayInfo: Identifiable {
        let id = UUID()
        let day: Int
        let date: Date
        let isChecked: Bool
        let hasFocus: Bool
        let isToday: Bool
    }

    private var days: [DayInfo] {
        let firstDay = cal.date(from: cal.dateComponents([.year, .month], from: Date()))!
        let daysInMonth = cal.range(of: .day, in: .month, for: Date())!
        let today = Date()
        return daysInMonth.map { d in
            let date = cal.date(byAdding: .day, value: d-1, to: firstDay)!
            return DayInfo(
                day: d,
                date: date,
                isChecked: checkedDays.contains(d),
                hasFocus: records.contains(where: { $0.relatedItemId == itemId && cal.isDate($0.startTime, inSameDayAs: date) }),
                isToday: cal.isDateInToday(date)
            )
        }
    }

    var body: some View {
        let firstDay = cal.date(from: cal.dateComponents([.year, .month], from: Date()))!
        let weekdayOfFirst = cal.component(.weekday, from: firstDay)
        let offset = (weekdayOfFirst - firstWeekday + 7) % 7
        let dayInfos = days

        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
            // 星期标头
            let symbols = ["日","一","二","三","四","五","六"]
            let fw = firstWeekday - 1
            ForEach(Array(symbols[fw...]) + symbols[..<fw], id: \.self) { lbl in
                Text(lbl).font(.system(size: 9)).foregroundColor(.secondary).frame(height: 14)
            }

            // 月首偏移
            ForEach(0..<offset, id: \.self) { _ in
                Color.clear.frame(height: 20)
            }

            // 每一天（数据来自预生成的 DayInfo 数组，UUID 强制重建）
            ForEach(dayInfos) { info in
                Color.clear
                    .frame(height: 22)
                    .overlay(
                        Text("\(info.day)").font(.system(size: 8))
                            .foregroundColor(info.isChecked ? .white : (info.isToday ? .orange : .secondary))
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 3)
                            .fill(info.isChecked ? Color.green.opacity(0.7) : (info.hasFocus ? Color.orange.opacity(0.7) : (info.isToday ? Color.orange.opacity(0.15) : Color(.systemGray5))))
                    )
                    .contentShape(Rectangle())
                    .onTapGesture { onTapDay(info.date) }
            }
        }
    }
}

#Preview { StatsView() }
