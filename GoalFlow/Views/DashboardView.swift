import SwiftUI
import SwiftData
import Charts

struct DashboardView: View {
    @Query(sort: \Goal.dueDate) private var goals: [Goal]
    @Query(sort: \GoalTask.scheduledDate) private var tasks: [GoalTask]
    private var activeGoals: [Goal] { goals.filter { !$0.isArchived } }
    private var todayTasks: [GoalTask] { tasks.filter { ProgressEngine.isScheduledForToday($0) } }
    private var weekProgress: Double { ProgressEngine.progress(for: tasks, in: ProgressEngine.weekInterval()) }
    private var monthProgress: Double { ProgressEngine.progress(for: tasks, in: ProgressEngine.monthInterval()) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("今天，继续前进").font(.largeTitle.bold())
                        Text(Date.now, format: .dateTime.year().month().day().weekday(.wide)).foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        summaryCards
                    }
                    VStack(spacing: 12) {
                        summaryCards
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 16) {
                        activityChart
                            .frame(minWidth: 420, maxWidth: .infinity)
                        importantGoals
                            .frame(minWidth: 360, maxWidth: .infinity)
                    }
                    VStack(spacing: 16) {
                        activityChart
                        importantGoals
                    }
                }

                weeklyPlanOverview
            }
            .frame(maxWidth: 1160, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .navigationTitle("仪表盘")
    }

    @ViewBuilder
    private var summaryCards: some View {
        summaryCard("今日", progress: ProgressEngine.progress(for: todayTasks), subtitle: "\(todayTasks.filter(\.isCompleted).count) / \(todayTasks.count) 项任务")
            .frame(minWidth: 220, maxWidth: .infinity)
        summaryCard("本周", progress: weekProgress, subtitle: "按任务权重计算")
            .frame(minWidth: 220, maxWidth: .infinity)
        summaryCard("本月", progress: monthProgress, subtitle: "按计划日期计算")
            .frame(minWidth: 220, maxWidth: .infinity)
    }

    private var activityChart: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("最近 7 天", systemImage: "chart.bar.xaxis").font(.headline)
            Chart(ProgressEngine.lastSevenDays(tasks: tasks), id: \.date) { item in
                BarMark(x: .value("日期", item.date, unit: .day), y: .value("完成权重", item.completedWeight))
                    .foregroundStyle(.blue.gradient)
                    .cornerRadius(4)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisGridLine().foregroundStyle(.clear)
                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                }
            }
            .frame(height: 190)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private var importantGoals: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("重点目标", systemImage: "target").font(.headline)
            if activeGoals.isEmpty {
                ContentUnavailableView("还没有目标", systemImage: "target", description: Text("创建一个目标开始规划。"))
            } else {
                ForEach(activeGoals.prefix(4)) { goal in
                    GoalProgressRow(goal: goal)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 222, alignment: .topLeading)
        .glassCard()
    }

    private var weeklyPlanOverview: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("今日所在周的任务进度", systemImage: "calendar.badge.checkmark")
                    .font(.headline)
                Spacer()
                Text("\(currentWeekGoals.count) 个进行中目标")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if currentWeekGoals.isEmpty {
                ContentUnavailableView(
                    "今天没有进行中的目标",
                    systemImage: "calendar.badge.checkmark",
                    description: Text("目标开始后，这里会展示今天所在项目周的周总任务和完成进度。")
                )
            } else {
                ForEach(currentWeekGoals) { goal in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: goal.symbol)
                                .foregroundStyle(Color(hex: goal.colorHex))
                            Text(goal.title)
                                .font(.title3.weight(.semibold))
                                .lineLimit(1)
                            Spacer()
                        }

                        ForEach(weekItems(for: goal)) { item in
                            WeeklyPlanProgressRow(item: item, tint: Color(hex: goal.colorHex))
                        }
                    }
                    if goal.id != currentWeekGoals.last?.id { Divider() }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private var currentWeekGoals: [Goal] {
        activeGoals.filter { !weekItems(for: $0).isEmpty }
    }

    private func weekItems(for goal: Goal) -> [WeeklyPlanProgressItem] {
        let today = Date.now
        return ProgressEngine.projectWeekIntervals(start: goal.startDate, end: goal.dueDate)
            .enumerated()
            .compactMap { offset, interval in
                guard ProgressEngine.contains(today, in: interval) else { return nil }
                let dailyTasks = goal.tasks.filter {
                    $0.scheduleKind != .week && ProgressEngine.contains($0.scheduledDate, in: interval)
                }
                return WeeklyPlanProgressItem(
                    goalID: goal.id,
                    weekNumber: offset + 1,
                    interval: interval,
                    description: goal.weeklyTaskName(for: offset + 1),
                    completedCount: dailyTasks.filter(\.isCompleted).count,
                    taskCount: dailyTasks.count,
                    progress: ProgressEngine.progress(for: dailyTasks)
                )
            }
    }

    private func summaryCard(_ title: String, progress: Double, subtitle: String) -> some View {
        HStack(spacing: 16) {
            ProgressRing(progress: progress, color: .progressStage(progress), lineWidth: 9).frame(width: 76, height: 76)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .glassCard()
    }
}

private struct WeeklyPlanProgressItem: Identifiable {
    let goalID: UUID
    let weekNumber: Int
    let interval: DateInterval
    let description: String?
    let completedCount: Int
    let taskCount: Int
    let progress: Double

    var id: String { "\(goalID.uuidString)-\(weekNumber)" }
}

private struct WeeklyPlanProgressRow: View {
    let item: WeeklyPlanProgressItem
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("项目第 \(item.weekNumber) 周 · \(dateRange)")
                        .font(.subheadline.weight(.semibold))
                    Text(item.description ?? "未设置周总任务")
                        .font(.subheadline)
                        .foregroundStyle(item.description == nil ? .tertiary : .secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 12)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(item.progress, format: .percent.precision(.fractionLength(0)))
                        .font(.subheadline.bold().monospacedDigit())
                    Text(item.taskCount == 0 ? "暂无每日拆分" : "\(item.completedCount)/\(item.taskCount) 项完成")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            ProgressView(value: item.progress)
                .tint(item.taskCount == 0 ? Color.secondary : tint)
                .transaction { $0.animation = nil }
        }
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var dateRange: String {
        let calendar = Calendar.current
        let inclusiveEnd = calendar.date(byAdding: .day, value: -1, to: item.interval.end) ?? item.interval.start
        return "\(item.interval.start.formatted(.dateTime.month().day()))–\(inclusiveEnd.formatted(.dateTime.month().day()))"
    }
}

struct GoalProgressRow: View {
    let goal: Goal
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(goal.title, systemImage: goal.symbol).lineLimit(1)
                Spacer()
                Text(goal.progress, format: .percent.precision(.fractionLength(0))).foregroundStyle(.secondary)
            }
            ProgressView(value: goal.progress).tint(.progressStage(goal.progress))
                .transaction { $0.animation = nil }
        }
    }
}
