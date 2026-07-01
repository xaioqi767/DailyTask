import SwiftUI
import AudioToolbox

// ============ 计时器模型 ============
enum TimerMode: String, CaseIterable {
    case countUp = "正计时"    // 从0开始往上
    case countDown = "倒计时"  // 从设定时间往下

    var icon: String {
        switch self {
        case .countUp: return "arrow.up.circle"
        case .countDown: return "arrow.down.circle"
        }
    }
}

enum TimerState {
    case idle       // 未开始
    case running    // 运行中
    case paused     // 暂停
    case finished   // 完成
}

// ============ 计时器主界面 ============
struct TimerView: View {
    @State private var selectedMode: TimerMode = .countUp
    @State private var timerState: TimerState = .idle

    // 倒计时设定（小时、分钟、秒）
    @State private var setHours = 0
    @State private var setMinutes = 0
    @State private var setSeconds = 0

    // 计时数据
    @State private var elapsedSeconds: Int = 0      // 正计时用
    @State private var remainingSeconds: Int = 0     // 倒计时用
    @State private var totalTargetSeconds: Int = 0   // 倒计时总时长

    // 常亮选项
    @State private var keepScreenOn = true

    // 计时器
    @State private var timer: Timer? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                // 模式选择
                Picker("计时模式", selection: $selectedMode) {
                    ForEach(TimerMode.allCases, id: \.self) { mode in
                        Label(mode.rawValue, systemImage: mode.icon).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .onChange(of: selectedMode) { _, _ in
                    resetTimer()
                }

                Spacer()

                // 计时显示
                VStack(spacing: 8) {
                    // 倒计时时间设置（只在 idle 状态且是倒计时模式）
                    if selectedMode == .countDown && timerState == .idle {
                        HStack {
                            TimePickerUnit(value: $setHours, range: 0...23, label: "时")
                            Text(":").font(.largeTitle)
                            TimePickerUnit(value: $setMinutes, range: 0...59, label: "分")
                            Text(":").font(.largeTitle)
                            TimePickerUnit(value: $setSeconds, range: 0...59, label: "秒")
                        }
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(16)
                    }

                    // 大时间显示
                    Text(timeDisplay)
                        .font(.system(size: 72, weight: .bold, design: .monospaced))
                        .foregroundColor(timerColor)
                        .padding()
                        .contentTransition(.numericText())

                    // 状态文字
                    Text(statusText)
                        .font(.headline)
                        .foregroundColor(.secondary)
                }

                Spacer()

                // 控制按钮
                HStack(spacing: 30) {
                    // 重置按钮
                    if timerState != .idle {
                        Button(action: resetTimer) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.title2)
                                .frame(width: 56, height: 56)
                                .background(Color(.systemGray5))
                                .clipShape(Circle())
                        }
                        .transition(.scale.combined(with: .opacity))
                    }

                    // 开始/暂停按钮
                    Button(action: toggleTimer) {
                        Image(systemName: timerState == .running ? "pause.fill" : "play.fill")
                            .font(.title)
                            .foregroundColor(.white)
                            .frame(width: 72, height: 72)
                            .background(timerColor)
                            .clipShape(Circle())
                            .shadow(radius: 4)
                    }

                    // 完成按钮（正计时时停止）
                    if timerState == .running || timerState == .paused {
                        Button(action: stopTimer) {
                            Image(systemName: "stop.fill")
                                .font(.title2)
                                .frame(width: 56, height: 56)
                                .background(Color(.systemGray5))
                                .clipShape(Circle())
                        }
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: timerState)

                // 常亮开关
                Toggle(isOn: $keepScreenOn) {
                    Label("保持屏幕常亮", systemImage: keepScreenOn ? "sun.max.fill" : "sun.max")
                }
                .tint(.orange)
                .padding(.horizontal, 40)
                .padding(.vertical, 10)
                .onChange(of: keepScreenOn) { _, newValue in
                    UIApplication.shared.isIdleTimerDisabled = newValue
                }
            }
            .padding()
            .navigationTitle("计时器")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - 计算属性

    /// 显示的时间文字
    private var timeDisplay: String {
        let total = selectedMode == .countUp ? elapsedSeconds : remainingSeconds
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60

        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, secs)
        } else {
            return String(format: "%02d:%02d", minutes, secs)
        }
    }

    /// 计时器颜色
    private var timerColor: Color {
        switch timerState {
        case .running:
            return .orange
        case .paused:
            return .secondary
        case .finished:
            return .green
        case .idle:
            return .primary
        }
    }

    /// 状态文字
    private var statusText: String {
        switch timerState {
        case .idle:
            return selectedMode == .countUp ? "点击开始计时" : "设定时间后点击开始"
        case .running:
            return selectedMode == .countUp ? "计时中..." : "倒计时中..."
        case .paused:
            return "已暂停"
        case .finished:
            return "完成！🎉"
        }
    }

    // MARK: - 操作函数

    private func toggleTimer() {
        switch timerState {
        case .idle:
            startTimer()
        case .running:
            pauseTimer()
        case .paused:
            resumeTimer()
        case .finished:
            resetTimer()
        }
    }

    private func startTimer() {
        if selectedMode == .countDown {
            totalTargetSeconds = setHours * 3600 + setMinutes * 60 + setSeconds
            guard totalTargetSeconds > 0 else { return }
            remainingSeconds = totalTargetSeconds
        } else {
            elapsedSeconds = 0
        }

        timerState = .running
        UIApplication.shared.isIdleTimerDisabled = keepScreenOn

        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            if selectedMode == .countUp {
                elapsedSeconds += 1
            } else {
                if remainingSeconds > 0 {
                    remainingSeconds -= 1
                    if remainingSeconds == 0 {
                        finishTimer()
                    }
                }
            }
        }
    }

    private func pauseTimer() {
        timer?.invalidate()
        timer = nil
        timerState = .paused
    }

    private func resumeTimer() {
        timerState = .running
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            if selectedMode == .countUp {
                elapsedSeconds += 1
            } else {
                if remainingSeconds > 0 {
                    remainingSeconds -= 1
                    if remainingSeconds == 0 {
                        finishTimer()
                    }
                }
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        timerState = .idle
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func finishTimer() {
        timer?.invalidate()
        timer = nil
        timerState = .finished
        UIApplication.shared.isIdleTimerDisabled = false
        // 震动反馈
        AudioServicesPlaySystemSound(SystemSoundID(kSystemSoundID_Vibrate))
    }

    private func resetTimer() {
        timer?.invalidate()
        timer = nil
        timerState = .idle
        elapsedSeconds = 0
        remainingSeconds = 0
        totalTargetSeconds = 0
        UIApplication.shared.isIdleTimerDisabled = false
    }
}

// ============ 时间选择组件 ============
struct TimePickerUnit: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let label: String

    var body: some View {
        VStack {
            Picker("", selection: $value) {
                ForEach(range, id: \.self) { i in
                    Text("\(i)").tag(i)
                }
            }
            .pickerStyle(.wheel)
            .frame(width: 60, height: 80)
            .clipped()

            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

#Preview {
    TimerView()
}
