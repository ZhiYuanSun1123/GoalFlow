import Foundation
import SwiftData

enum SeedData {
    static func insertIfNeeded(context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<Goal>())) ?? 0
        guard count == 0 else { return }

        let calendar = Calendar.current
        let goal = Goal(title: "发布我的第一款 macOS 应用", details: "完成设计、开发、测试并发布。", symbol: "macwindow", colorHex: "007AFF", dueDate: calendar.date(byAdding: .day, value: 45, to: .now) ?? .now, priority: .high)
        goal.setWeeklyTaskName("确定产品方向与核心需求", for: 1)
        goal.setWeeklyTaskName("完成主要界面设计", for: 2)
        let design = GoalPhase(title: "产品设计", dueDate: calendar.date(byAdding: .day, value: 10, to: .now), weight: 30, orderIndex: 0)
        let development = GoalPhase(title: "开发与发布", dueDate: goal.dueDate, weight: 70, orderIndex: 1)
        let tasks = [
            GoalTask(title: "确认核心需求", scheduledDate: .now, weight: 2, estimateMinutes: 45, priority: .high),
            GoalTask(title: "绘制首页界面", scheduledDate: calendar.date(byAdding: .day, value: 1, to: .now) ?? .now, weight: 3, estimateMinutes: 90),
            GoalTask(title: "完成数据模型", scheduledDate: calendar.date(byAdding: .day, value: 2, to: .now) ?? .now, weight: 4, estimateMinutes: 120),
        ]
        design.goal = goal
        development.goal = goal
        tasks[0].phase = design
        tasks[1].phase = design
        tasks[2].phase = development
        design.tasks = [tasks[0], tasks[1]]
        development.tasks = [tasks[2]]
        goal.phases = [design, development]
        context.insert(goal)
        try? context.save()
        WidgetRefresh.reload(context: context)
    }
}
