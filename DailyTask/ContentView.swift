import SwiftUI

// ============ 主界面：六个标签页 ============
struct ContentView: View {
    @AppStorage("tabVisible_dashboard") private var showDashboard = true
    @AppStorage("tabVisible_todo") private var showTodo = true
    @AppStorage("tabVisible_habit") private var showHabit = true
    @AppStorage("tabVisible_stats") private var showStats = true
    @AppStorage("tabVisible_notes") private var showNotes = true

    var body: some View {
        TabView {
            if showDashboard {
                DashboardView()
                    .tabItem {
                        Image(systemName: "square.grid.2x2")
                        Text("看板")
                    }
            }

            if showTodo {
                TodoView()
                    .tabItem {
                        Image(systemName: "checklist")
                        Text("待办")
                    }
            }

            if showHabit {
                HabitView()
                    .tabItem {
                        Image(systemName: "star.fill")
                        Text("习惯")
                    }
            }

            if showStats {
                StatsView()
                    .tabItem {
                        Image(systemName: "chart.bar.xaxis")
                        Text("统计")
                    }
            }

            if showNotes {
                NoteView()
                    .tabItem {
                        Image(systemName: "note.text")
                        Text("名言")
                    }
            }

            // 我的 始终可见，用于恢复隐藏的标签
            ProfileView()
                .tabItem {
                    Image(systemName: "person.circle")
                    Text("我的")
                }
        }
    }
}

#Preview {
    ContentView()
}
