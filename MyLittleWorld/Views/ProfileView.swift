import SwiftUI
import UniformTypeIdentifiers

// ============ 「我的」页面 ============
struct ProfileView: View {
    @StateObject private var habitStore = HabitStore.shared

    @State private var userName: String = UserDefaults.standard.string(forKey: "userName") ?? ""
    @State private var isLoggedIn: Bool = UserDefaults.standard.bool(forKey: "isLoggedIn")
    @State private var showLoginSheet = false
    @State private var loginName = ""

    private var archivedHabits: [Habit] { habitStore.habits.filter { $0.isArchived } }

    @AppStorage("tabVisible_dashboard") private var showDashboard = true
    @AppStorage("tabVisible_todo") private var showTodo = true
    @AppStorage("tabVisible_habit") private var showHabit = true
    @AppStorage("tabVisible_stats") private var showStats = true
    @AppStorage("tabVisible_notes") private var showNotes = true

    // 导出
    @State private var showShareSheet = false
    @State private var exportURL: URL? = nil

    // 导入
    @State private var showImporter = false
    @State private var showImportAlert = false
    @State private var importMessage = ""

    var body: some View {
        NavigationStack {
            List {
                // 用户信息
                Section {
                    HStack(spacing: 16) {
                        Image(systemName: isLoggedIn ? "person.circle.fill" : "person.circle")
                            .font(.system(size: 56))
                            .foregroundColor(isLoggedIn ? .blue : .secondary)

                        VStack(alignment: .leading, spacing: 4) {
                            if isLoggedIn {
                                Text(userName).font(.headline)
                                Text("已登录").font(.caption).foregroundColor(.green)
                            } else {
                                Text("未登录").font(.headline)
                                Text("登录后可同步数据").font(.caption).foregroundColor(.secondary)
                            }
                        }

                        Spacer()

                        if isLoggedIn {
                            Button("退出") {
                                UserDefaults.standard.set(false, forKey: "isLoggedIn")
                                isLoggedIn = false
                                userName = ""
                            }
                            .font(.caption).foregroundColor(.red)
                        } else {
                            Button("登录") { showLoginSheet = true }
                                .font(.caption).foregroundColor(.blue)
                        }
                    }
                    .padding(.vertical, 8)
                }

                // 数据迁移
                Section("数据迁移") {
                    Button(action: exportData) {
                        HStack {
                            Image(systemName: "square.and.arrow.up").foregroundColor(.blue)
                            Text("导出数据").foregroundColor(.primary)
                            Spacer()
                            Text("备份到文件").font(.caption).foregroundColor(.secondary)
                        }
                    }

                    Button(action: { showImporter = true }) {
                        HStack {
                            Image(systemName: "square.and.arrow.down").foregroundColor(.green)
                            Text("导入数据").foregroundColor(.primary)
                            Spacer()
                            Text("从文件恢复").font(.caption).foregroundColor(.secondary)
                        }
                    }
                }

                // 界面管理
                Section {
                    Toggle("看板", isOn: $showDashboard)
                    Toggle("待办", isOn: $showTodo)
                    Toggle("习惯", isOn: $showHabit)
                    Toggle("统计", isOn: $showStats)
                    Toggle("名言", isOn: $showNotes)
                } header: {
                    Text("界面管理")
                } footer: {
                    Text("关闭后标签页隐藏，可在「我的」中重新开启")
                }

                // 归档习惯
                Section("归档习惯 (\(archivedHabits.count))") {
                    if archivedHabits.isEmpty {
                        Text("没有已归档的习惯").font(.caption).foregroundColor(.secondary)
                    }
                    ForEach(archivedHabits) { habit in
                        HStack {
                            Image(systemName: habit.icon).foregroundColor(colorFromName(habit.color))
                            Text(habit.name).font(.subheadline)
                            Spacer()
                            Button("恢复") {
                                if let i = HabitStore.shared.habits.firstIndex(where: { $0.id == habit.id }) {
                                    HabitStore.shared.habits[i].isArchived = false
                                }
                            }
                            .font(.caption).foregroundColor(.blue)
                        }
                    }
                }

                // 关于
                Section("关于") {
                    HStack {
                        Text("版本")
                        Spacer()
                        Text("v1.0").foregroundColor(.secondary)
                    }
                    HStack {
                        Text("数据存储")
                        Spacer()
                        Text("本地").foregroundColor(.secondary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("我的")
            // 登录弹窗
            .alert("登录", isPresented: $showLoginSheet) {
                TextField("输入你的名字", text: $loginName)
                Button("取消", role: .cancel) {}
                Button("确定") {
                    if !loginName.trimmingCharacters(in: .whitespaces).isEmpty {
                        userName = loginName
                        UserDefaults.standard.set(userName, forKey: "userName")
                        UserDefaults.standard.set(true, forKey: "isLoggedIn")
                        isLoggedIn = true
                    }
                }
            } message: {
                Text("输入名字即可登录")
            }
            // 文件导入
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    importData(from: url)
                case .failure(let error):
                    importMessage = "导入失败：\(error.localizedDescription)"
                    showImportAlert = true
                }
            }
            // 分享弹窗
            .sheet(isPresented: $showShareSheet) {
                if let url = exportURL {
                    ShareSheet(items: [url])
                }
            }
            .alert(importMessage.contains("失败") ? "导入失败" : "导入成功", isPresented: $showImportAlert) {
                Button("确定", role: .cancel) {}
            } message: {
                Text(importMessage)
            }
        }
    }

    // MARK: - 导出数据
    private func exportData() {
        let defaults = UserDefaults.standard
        var exportDict: [String: Any] = [:]

        // 收集所有数据
        for key in ["TodoItems", "Habits", "Notes", "TimerRecords", "totalSuns", "todoShowCount", "habitShowCount"] {
            if let data = defaults.data(forKey: key) {
                exportDict[key] = data.base64EncodedString()
            }
        }

        do {
            let jsonData = try JSONSerialization.data(withJSONObject: exportDict, options: .prettyPrinted)
            let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("我的小世界_备份_\(formattedDate()).json")
            try jsonData.write(to: tempURL)
            exportURL = tempURL
            showShareSheet = true
        } catch {
            importMessage = "导出失败：\(error.localizedDescription)"
            showImportAlert = true
        }
    }

    // MARK: - 导入数据
    private func importData(from url: URL) {
        do {
            let data = try Data(contentsOf: url)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: String] else {
                importMessage = "文件格式不正确"
                showImportAlert = true; return
            }

            let defaults = UserDefaults.standard
            for (key, base64Str) in json {
                if let decodedData = Data(base64Encoded: base64Str) {
                    defaults.set(decodedData, forKey: key)
                }
            }

            importMessage = "数据已恢复！请重启应用以查看效果。"
            showImportAlert = true
        } catch {
            importMessage = "导入失败：\(error.localizedDescription)"
            showImportAlert = true
        }
    }

    private func colorFromName(_ n: String) -> Color {
        switch n { case "orange":return .orange case "red":return .red case "blue":return .blue case "green":return .green case "purple":return .purple case "pink":return .pink case "yellow":return .yellow case "mint":return .mint default:return .orange }
    }

    private func formattedDate() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd_HHmmss"
        return f.string(from: Date())
    }
}

// ============ 分享组件 ============
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

#Preview { ProfileView() }
