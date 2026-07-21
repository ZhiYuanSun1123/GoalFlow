import Foundation
import OSLog
import SwiftData
import WidgetKit

enum WidgetRefresh {
    private static let logger = Logger(subsystem: "com.codex.GoalFlow", category: "WidgetCatalog")

    struct GoalRecord: Codable {
        let id: String
        let title: String
        let symbol: String
        let colorHex: String
        let todayProgress: Double
        let weekProgress: Double
        let overallProgress: Double
        let todayCompleted: Int
        let todayTotal: Int
    }

    private static let catalogKey = "GoalFlow.widgetGoalCatalog.v3"
    private static let legacyCatalogKey = "GoalFlow.widgetGoalCatalog.v2"
    private static let catalogFileName = "GoalFlowWidgetGoalCatalog.json"

    static func reload(context: ModelContext? = nil) {
        synchronizeGoalCatalog(context: context)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func goalCatalog() -> [GoalRecord] {
        guard let data = catalogFileData() else { return [] }
        do {
            let records = try JSONDecoder().decode([GoalRecord].self, from: data)
            logger.info("Loaded \(records.count, privacy: .public) goal records")
            return records
        } catch {
            logger.error("Could not decode goal catalog: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    private static func synchronizeGoalCatalog(context suppliedContext: ModelContext?) {
        let ownedContainer: ModelContainer?
        let context: ModelContext
        if let suppliedContext {
            ownedContainer = nil
            context = suppliedContext
        } else {
            let container = SharedModelContainer.make()
            ownedContainer = container
            context = ModelContext(container)
        }
        _ = ownedContainer
        let descriptor = FetchDescriptor<Goal>(sortBy: [SortDescriptor(\Goal.dueDate)])
        let records = ((try? context.fetch(descriptor)) ?? [])
            .filter { !$0.isArchived }
            .map { goal in
                let todayTasks = goal.tasks.filter { ProgressEngine.isScheduledForToday($0) }
                return GoalRecord(
                    id: goal.id.uuidString,
                    title: goal.title,
                    symbol: goal.symbol,
                    colorHex: goal.colorHex,
                    todayProgress: ProgressEngine.progress(for: todayTasks),
                    weekProgress: ProgressEngine.progress(for: goal.tasks, in: ProgressEngine.weekInterval()),
                    overallProgress: goal.progress,
                    todayCompleted: todayTasks.filter(\.isCompleted).count,
                    todayTotal: todayTasks.count
                )
            }
        guard let data = try? JSONEncoder().encode(records) else { return }
        if let defaults = UserDefaults(suiteName: SharedModelContainer.appGroupID) {
            defaults.set(data, forKey: catalogKey)
            defaults.set(Date().timeIntervalSince1970, forKey: "GoalFlow.widgetGoalCatalog.updatedAt")
            defaults.synchronize()
        }
        if let url = catalogFileURL() {
            try? data.write(to: url, options: .atomic)
        }
    }

    private static func catalogFileData() -> Data? {
        guard let url = catalogFileURL() else {
            logger.error("Could not resolve goal catalog URL")
            return nil
        }
        do {
            return try Data(contentsOf: url)
        } catch {
            logger.error("Could not read goal catalog at \(url.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private static func catalogFileURL() -> URL? {
        return FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: SharedModelContainer.appGroupID)?
            .appendingPathComponent(catalogFileName, isDirectory: false)
    }
}

enum GoalPriority: String, Codable, CaseIterable, Identifiable {
    case low, normal, high
    var id: String { rawValue }
    var title: String { switch self { case .low: "低"; case .normal: "普通"; case .high: "高" } }
}

enum GoalRangeMode: String, Codable, CaseIterable, Identifiable {
    case weeks, dueDate
    var id: String { rawValue }
    var title: String { self == .weeks ? "按总周数" : "按截止日期" }
}

enum RepeatRule: String, Codable, CaseIterable, Identifiable {
    case none, daily, weekdays, weekly
    var id: String { rawValue }
    var title: String { switch self { case .none: "不重复"; case .daily: "每天"; case .weekdays: "工作日"; case .weekly: "每周" } }
}

enum TaskScheduleKind: String, Codable, CaseIterable, Identifiable {
    case today, week, weekDay, weekDayTime, date, dateTime
    var id: String { rawValue }
    var title: String {
        switch self {
        case .today: "今天"
        case .week: "某一周"
        case .weekDay: "第几周＋星期几"
        case .weekDayTime: "第几周＋星期几＋时间"
        case .date: "指定日期"
        case .dateTime: "指定日期与时间"
        }
    }
}

@Model
final class Goal {
    var id: UUID
    var title: String
    var details: String
    var symbol: String
    var colorHex: String
    var startDate: Date
    var dueDate: Date
    var priorityRaw: String
    var isArchived: Bool
    var weeklyTaskNamesData: Data = Data()
    var rangeModeRaw: String = GoalRangeMode.dueDate.rawValue
    var requestedWeekCount: Int = 0

    @Relationship(deleteRule: .cascade, inverse: \GoalPhase.goal)
    var phases: [GoalPhase]

    init(title: String, details: String = "", symbol: String = "target", colorHex: String = "007AFF", startDate: Date = .now, dueDate: Date = Calendar.current.date(byAdding: .month, value: 1, to: .now) ?? .now, priority: GoalPriority = .normal, rangeMode: GoalRangeMode = .dueDate, requestedWeekCount: Int = 0, phases: [GoalPhase] = []) {
        self.id = UUID()
        self.title = title
        self.details = details
        self.symbol = symbol
        self.colorHex = colorHex
        self.startDate = startDate
        self.dueDate = dueDate
        self.priorityRaw = priority.rawValue
        self.isArchived = false
        self.rangeModeRaw = rangeMode.rawValue
        self.requestedWeekCount = requestedWeekCount
        self.phases = phases
    }

    var priority: GoalPriority {
        get { GoalPriority(rawValue: priorityRaw) ?? .normal }
        set { priorityRaw = newValue.rawValue }
    }

    var rangeMode: GoalRangeMode {
        get { GoalRangeMode(rawValue: rangeModeRaw) ?? .dueDate }
        set { rangeModeRaw = newValue.rawValue }
    }

    var tasks: [GoalTask] { phases.flatMap(\.tasks) }
    var totalWeight: Double { tasks.reduce(0) { $0 + max($1.weight, 0) } }
    var completedWeight: Double { tasks.filter(\.isCompleted).reduce(0) { $0 + max($1.weight, 0) } }
    var progress: Double { totalWeight == 0 ? 0 : completedWeight / totalWeight }

    var weeklyTaskNames: [Int: String] {
        guard let names = try? JSONDecoder().decode([String: String].self, from: weeklyTaskNamesData) else { return [:] }
        return Dictionary(uniqueKeysWithValues: names.compactMap { key, value in
            Int(key).map { ($0, value) }
        })
    }

    func weeklyTaskName(for weekNumber: Int) -> String? {
        weeklyTaskNames[weekNumber]
    }

    func setWeeklyTaskName(_ title: String?, for weekNumber: Int) {
        var names = decodedWeeklyTaskNames()
        let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty { names.removeValue(forKey: String(weekNumber)) }
        else { names[String(weekNumber)] = trimmed }
        encodeWeeklyTaskNames(names)
    }

    func insertWeek(named title: String, at weekNumber: Int) {
        var names = decodedWeeklyTaskNames()
        for number in names.keys.compactMap(Int.init).sorted(by: >) where number >= weekNumber {
            names[String(number + 1)] = names.removeValue(forKey: String(number))
        }
        names[String(weekNumber)] = title.trimmingCharacters(in: .whitespacesAndNewlines)
        encodeWeeklyTaskNames(names)
    }

    func removeWeek(at weekNumber: Int) {
        var names = decodedWeeklyTaskNames()
        names.removeValue(forKey: String(weekNumber))
        for number in names.keys.compactMap(Int.init).sorted() where number > weekNumber {
            names[String(number - 1)] = names.removeValue(forKey: String(number))
        }
        encodeWeeklyTaskNames(names)
    }

    private func decodedWeeklyTaskNames() -> [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: weeklyTaskNamesData)) ?? [:]
    }

    private func encodeWeeklyTaskNames(_ names: [String: String]) {
        weeklyTaskNamesData = (try? JSONEncoder().encode(names)) ?? Data()
    }
}

@Model
final class GoalPhase {
    var id: UUID
    var title: String
    var dueDate: Date?
    var weight: Double
    var orderIndex: Int
    var goal: Goal?

    @Relationship(deleteRule: .cascade, inverse: \GoalTask.phase)
    var tasks: [GoalTask]

    init(title: String, dueDate: Date? = nil, weight: Double = 1, orderIndex: Int = 0, tasks: [GoalTask] = []) {
        self.id = UUID()
        self.title = title
        self.dueDate = dueDate
        self.weight = weight
        self.orderIndex = orderIndex
        self.tasks = tasks
    }

    var progress: Double {
        let total = tasks.reduce(0) { $0 + max($1.weight, 0) }
        let done = tasks.filter(\.isCompleted).reduce(0) { $0 + max($1.weight, 0) }
        return total == 0 ? 0 : done / total
    }
}

@Model
final class GoalTask {
    var id: UUID
    var title: String
    var details: String
    var scheduledDate: Date
    var dueDate: Date?
    var weight: Double
    var estimateMinutes: Int
    var priorityRaw: String
    var repeatRuleRaw: String
    var scheduleKindRaw: String = TaskScheduleKind.date.rawValue
    var isCompleted: Bool
    var completedAt: Date?
    var orderIndex: Int
    var phase: GoalPhase?

    init(title: String, details: String = "", scheduledDate: Date = .now, scheduleKind: TaskScheduleKind = .date, dueDate: Date? = nil, weight: Double = 1, estimateMinutes: Int = 0, priority: GoalPriority = .normal, repeatRule: RepeatRule = .none, orderIndex: Int = 0) {
        self.id = UUID()
        self.title = title
        self.details = details
        self.scheduledDate = scheduledDate
        self.dueDate = dueDate
        self.weight = weight
        self.estimateMinutes = estimateMinutes
        self.priorityRaw = priority.rawValue
        self.repeatRuleRaw = repeatRule.rawValue
        self.scheduleKindRaw = scheduleKind.rawValue
        self.isCompleted = false
        self.completedAt = nil
        self.orderIndex = orderIndex
    }

    var priority: GoalPriority {
        get { GoalPriority(rawValue: priorityRaw) ?? .normal }
        set { priorityRaw = newValue.rawValue }
    }

    var repeatRule: RepeatRule {
        get { RepeatRule(rawValue: repeatRuleRaw) ?? .none }
        set { repeatRuleRaw = newValue.rawValue }
    }


    var scheduleKind: TaskScheduleKind {
        get { TaskScheduleKind(rawValue: scheduleKindRaw) ?? .date }
        set { scheduleKindRaw = newValue.rawValue }
    }
}

extension GoalTask {
    func toggleCompleted(context: ModelContext, now: Date = .now) {
        isCompleted.toggle()
        completedAt = isCompleted ? now : nil
        if isCompleted, repeatRule != .none, let phase {
            let calendar = Calendar.current
            let nextDate: Date?
            switch repeatRule {
            case .none: nextDate = nil
            case .daily: nextDate = calendar.date(byAdding: .day, value: 1, to: scheduledDate)
            case .weekly: nextDate = calendar.date(byAdding: .weekOfYear, value: 1, to: scheduledDate)
            case .weekdays:
                var candidate = calendar.date(byAdding: .day, value: 1, to: scheduledDate)
                while let date = candidate, calendar.isDateInWeekend(date) {
                    candidate = calendar.date(byAdding: .day, value: 1, to: date)
                }
                nextDate = candidate
            }
            if let nextDate {
                let next = GoalTask(title: title, details: details, scheduledDate: nextDate, scheduleKind: scheduleKind, dueDate: dueDate, weight: weight, estimateMinutes: estimateMinutes, priority: priority, repeatRule: repeatRule, orderIndex: orderIndex + 1)
                next.phase = phase
                phase.tasks.append(next)
                context.insert(next)
            }
        }
        try? context.save()
        RewardEngine.synchronize(context: context, now: now)
        WidgetRefresh.reload(context: context)
    }
}
