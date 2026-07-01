import SwiftUI

// ============ 计时记录 ============
struct TimerRecord: Identifiable, Codable {
    let id: UUID
    let relatedItemId: UUID       // 关联的待办/习惯 ID
    let relatedType: String       // "todo" 或 "habit"
    let relatedTitle: String      // 事项名称
    let startTime: Date
    let endTime: Date
    let durationSeconds: Int
    let mode: String              // "countUp" 或 "countDown"
}

// ============ 计时记录管理 ============
@MainActor
class TimerRecordStore: ObservableObject {
    static let shared = TimerRecordStore()

    @Published var records: [TimerRecord] = [] {
        didSet { save() }
    }

    private let saveKey = "TimerRecords"

    init() {
        load()
    }

    func add(relatedItemId: UUID, relatedType: String, relatedTitle: String,
             startTime: Date, endTime: Date, durationSeconds: Int, mode: String) {
        let record = TimerRecord(
            id: UUID(),
            relatedItemId: relatedItemId,
            relatedType: relatedType,
            relatedTitle: relatedTitle,
            startTime: startTime,
            endTime: endTime,
            durationSeconds: durationSeconds,
            mode: mode
        )
        records.insert(record, at: 0)
    }

    /// 今天的专注总时长（秒）
    var todayTotalSeconds: Int {
        let today = Calendar.current.startOfDay(for: Date())
        return records.filter { $0.startTime >= today }.reduce(0) { $0 + $1.durationSeconds }
    }

    /// 今天的专注次数
    var todayCount: Int {
        let today = Calendar.current.startOfDay(for: Date())
        return records.filter { $0.startTime >= today }.count
    }

    private func save() {
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: saveKey)
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: saveKey),
           let decoded = try? JSONDecoder().decode([TimerRecord].self, from: data) {
            records = decoded
        }
    }
}
