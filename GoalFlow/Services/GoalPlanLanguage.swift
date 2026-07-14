import Foundation
import SwiftData

struct GoalPlanDiagnostic: Identifiable, Error {
    let id = UUID()
    let line: Int
    let message: String
}

struct GoalPlanDraft {
    var title = ""
    var id = ""
    var start = Date.now
    var due = Calendar.current.date(byAdding: .month, value: 1, to: .now) ?? .now
    var hasStart = false
    var hasDue = false
    var durationWeeks: Int?
    var color = "007AFF"
    var symbol = "target"
    var priority = GoalPriority.normal
    var weekPlans: [WeekPlanDraft] = []
    var phases: [PhaseDraft] = []

    struct WeekPlanDraft {
        var weekNumber: Int
        var title: String
        var declarationLine: Int
    }

    struct PhaseDraft {
        var title: String
        var due: Date?
        var weight: Double = 1
        var tasks: [TaskDraft] = []
        var declarationLine: Int
    }

    struct TaskDraft {
        var title: String
        var on: Date
        var scheduleKind: TaskScheduleKind = .date
        var hasSchedule = false
        var declarationLine: Int
        var weight: Double = 1
        var estimateMinutes: Int = 0
        var repeatRule = RepeatRule.none
    }
}

enum GoalPlanLanguage {
    private static let formatter: DateFormatter = {
        let value = DateFormatter()
        value.locale = Locale(identifier: "en_US_POSIX")
        value.dateFormat = "yyyy-MM-dd"
        value.isLenient = false
        return value
    }()
    private static let dateTimeFormatter: DateFormatter = {
        let value = DateFormatter()
        value.locale = Locale(identifier: "en_US_POSIX")
        value.dateFormat = "yyyy-MM-dd'T'HH:mm"
        value.isLenient = false
        return value
    }()

    static func parse(_ source: String) throws -> GoalPlanDraft {
        var draft = GoalPlanDraft()
        var currentPhase: Int?
        var currentTask: Int?
        var stack: [String] = []
        var declaredGoal = false
        let lines = source.split(separator: "\n", omittingEmptySubsequences: false)

        for (index, raw) in lines.enumerated() {
            let lineNumber = index + 1
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line == "}" {
                guard let closing = stack.popLast() else {
                    throw GoalPlanDiagnostic(line: lineNumber, message: "多余的右花括号 }")
                }
                if closing == "task" { currentTask = nil }
                if closing == "phase" { currentPhase = nil }
                continue
            }
            if line.hasPrefix("goal ") {
                guard stack.isEmpty, !declaredGoal else {
                    throw GoalPlanDiagnostic(line: lineNumber, message: "goal 只能声明一次，并且必须位于最外层")
                }
                draft.title = try declarationName("goal", in: line, line: lineNumber)
                declaredGoal = true
                stack.append("goal")
            } else if line.hasPrefix("phase ") {
                guard stack.last == "goal" else {
                    throw GoalPlanDiagnostic(line: lineNumber, message: "phase 必须直接位于 goal 内")
                }
                let name = try declarationName("phase", in: line, line: lineNumber)
                draft.phases.append(.init(title: name, due: nil, declarationLine: lineNumber))
                currentPhase = draft.phases.indices.last
                currentTask = nil
                stack.append("phase")
            } else if line.hasPrefix("task ") {
                guard stack.last == "phase", let phaseIndex = currentPhase else {
                    throw GoalPlanDiagnostic(line: lineNumber, message: "task 必须直接位于 phase 内")
                }
                let name = try declarationName("task", in: line, line: lineNumber)
                draft.phases[phaseIndex].tasks.append(.init(title: name, on: draft.start, declarationLine: lineNumber))
                currentTask = draft.phases[phaseIndex].tasks.indices.last
                stack.append("task")
            } else if let colon = line.firstIndex(of: ":") {
                guard !stack.isEmpty else {
                    throw GoalPlanDiagnostic(line: lineNumber, message: "属性必须位于 goal、phase 或 task 内")
                }
                let key = line[..<colon].trimmingCharacters(in: .whitespaces)
                let rawValue = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                guard !key.isEmpty, !rawValue.isEmpty else {
                    throw GoalPlanDiagnostic(line: lineNumber, message: "属性名称和值都不能为空")
                }
                try apply(String(key), value: String(rawValue), to: &draft, phase: currentPhase, task: currentTask, line: lineNumber)
            } else {
                throw GoalPlanDiagnostic(line: lineNumber, message: "无法识别的语句")
            }
        }
        guard declaredGoal else { throw GoalPlanDiagnostic(line: 1, message: "缺少 goal 声明") }
        if let unclosed = stack.last {
            throw GoalPlanDiagnostic(line: max(lines.count, 1), message: "\(unclosed) 缺少右花括号 }")
        }
        guard !draft.phases.isEmpty else {
            throw GoalPlanDiagnostic(line: 1, message: "目标至少需要一个 phase")
        }
        guard draft.hasStart else {
            throw GoalPlanDiagnostic(line: 1, message: "goal 必须填写 start")
        }
        guard draft.hasDue != (draft.durationWeeks != nil) else {
            throw GoalPlanDiagnostic(line: 1, message: "goal 必须在 due 和 duration 中选择一个，不能同时填写")
        }
        if let durationWeeks = draft.durationWeeks {
            draft.due = ProgressEngine.projectEndDate(startingAt: draft.start, projectWeekCount: durationWeeks)
        }
        guard draft.due >= draft.start else {
            throw GoalPlanDiagnostic(line: 1, message: "目标截止日期不能早于开始日期")
        }
        let projectWeekCount = ProgressEngine.projectWeekIntervals(start: draft.start, end: draft.due).count
        if let weekPlan = draft.weekPlans.first(where: { $0.weekNumber > projectWeekCount }) {
            throw GoalPlanDiagnostic(line: weekPlan.declarationLine, message: "项目只有 \(projectWeekCount) 周，不能设置第 \(weekPlan.weekNumber) 周总任务")
        }
        let allowedEnd = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: draft.due)) ?? draft.due
        for phase in draft.phases {
            if let due = phase.due, (due < draft.start || due >= allowedEnd) {
                throw GoalPlanDiagnostic(line: phase.declarationLine, message: "phase 截止日期必须位于项目时间范围内")
            }
            if let task = phase.tasks.first(where: { !$0.hasSchedule }) {
                throw GoalPlanDiagnostic(line: task.declarationLine, message: "task 必须填写 schedule")
            }
            if let task = phase.tasks.first(where: { $0.on < draft.start || $0.on >= allowedEnd }) {
                throw GoalPlanDiagnostic(line: task.declarationLine, message: "任务计划时间必须位于项目开始与截止日期之间")
            }
        }
        return draft
    }

    private static func declarationName(_ keyword: String, in line: String, line lineNumber: Int) throws -> String {
        let prefix = "\(keyword) \""
        guard line.hasPrefix(prefix) else {
            throw GoalPlanDiagnostic(line: lineNumber, message: "名称必须使用英文半角双引号 \"")
        }
        let nameStart = line.index(line.startIndex, offsetBy: prefix.count)
        guard let nameEnd = line[nameStart...].firstIndex(of: "\"") else {
            throw GoalPlanDiagnostic(line: lineNumber, message: "名称缺少结束双引号 \"")
        }
        let name = String(line[nameStart..<nameEnd])
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw GoalPlanDiagnostic(line: lineNumber, message: "名称不能为空")
        }
        let remainder = line[line.index(after: nameEnd)...].trimmingCharacters(in: .whitespaces)
        guard remainder == "{" else {
            throw GoalPlanDiagnostic(line: lineNumber, message: "声明必须以 { 结束，双引号后不能有其他字符")
        }
        return name
    }

    private static func apply(_ key: String, value: String, to draft: inout GoalPlanDraft, phase: Int?, task: Int?, line: Int) throws {
        if let phase, let task {
            switch key {
            case "schedule":
                if value.hasPrefix("project-week("), (!draft.hasStart || (!draft.hasDue && draft.durationWeeks == nil)) {
                    throw GoalPlanDiagnostic(line: line, message: "使用 project-week 前必须先声明 goal 的 start，以及 due 或 duration")
                }
                let schedule = try schedule(value, line: line, projectStart: draft.start, projectEnd: draft.due)
                draft.phases[phase].tasks[task].on = schedule.date
                draft.phases[phase].tasks[task].scheduleKind = schedule.kind
                draft.phases[phase].tasks[task].hasSchedule = true
            case "on":
                draft.phases[phase].tasks[task].on = try date(value, line: line)
                draft.phases[phase].tasks[task].scheduleKind = .date
                draft.phases[phase].tasks[task].hasSchedule = true
            case "at":
                guard let date = exactDate(value, formatter: dateTimeFormatter) else { throw GoalPlanDiagnostic(line: line, message: "at 格式应为 yyyy-MM-ddTHH:mm，并且日期时间必须有效") }
                draft.phases[phase].tasks[task].on = date
                draft.phases[phase].tasks[task].scheduleKind = .dateTime
                draft.phases[phase].tasks[task].hasSchedule = true
            case "weight": draft.phases[phase].tasks[task].weight = try positiveNumber(value, name: "weight", line: line)
            case "estimate": draft.phases[phase].tasks[task].estimateMinutes = try durationMinutes(value, line: line)
            case "repeat":
                guard let rule = RepeatRule(rawValue: value) else { throw GoalPlanDiagnostic(line: line, message: "不支持的 repeat 值 \(value)") }
                draft.phases[phase].tasks[task].repeatRule = rule
            case "id", "depends_on": break
            default: throw GoalPlanDiagnostic(line: line, message: "task 不支持属性 \(key)")
            }
        } else if let phase {
            switch key {
            case "due": draft.phases[phase].due = try date(value, line: line)
            case "weight": draft.phases[phase].weight = try positiveNumber(value.replacingOccurrences(of: "%", with: ""), name: "weight", line: line)
            case "id": break
            default: throw GoalPlanDiagnostic(line: line, message: "phase 不支持属性 \(key)")
            }
        } else {
            if key.hasPrefix("week ") {
                let rawNumber = key.dropFirst(5).trimmingCharacters(in: .whitespaces)
                guard let weekNumber = Int(rawNumber), weekNumber > 0, key == "week \(weekNumber)" else {
                    throw GoalPlanDiagnostic(line: line, message: "周总任务格式应为 week 周序号: \"任务名称\"")
                }
                guard !draft.weekPlans.contains(where: { $0.weekNumber == weekNumber }) else {
                    throw GoalPlanDiagnostic(line: line, message: "项目第 \(weekNumber) 周的总任务重复声明")
                }
                let title = try quotedValue(value, name: "周总任务名称", line: line)
                guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw GoalPlanDiagnostic(line: line, message: "周总任务名称不能为空；不需要时请删除这一行")
                }
                draft.weekPlans.append(.init(weekNumber: weekNumber, title: title, declarationLine: line))
                return
            }
            switch key {
            case "id": draft.id = value
            case "start":
                guard !draft.hasStart else { throw GoalPlanDiagnostic(line: line, message: "start 不能重复声明") }
                draft.start = try date(value, line: line)
                draft.hasStart = true
                if let durationWeeks = draft.durationWeeks {
                    draft.due = ProgressEngine.projectEndDate(startingAt: draft.start, projectWeekCount: durationWeeks)
                }
            case "due":
                guard !draft.hasDue else { throw GoalPlanDiagnostic(line: line, message: "due 不能重复声明") }
                draft.due = try date(value, line: line)
                draft.hasDue = true
            case "duration":
                guard draft.durationWeeks == nil else { throw GoalPlanDiagnostic(line: line, message: "duration 不能重复声明") }
                guard value.hasSuffix("w"), let weeks = Int(value.dropLast()), (1...260).contains(weeks) else {
                    throw GoalPlanDiagnostic(line: line, message: "duration 应使用 1w–260w，例如 8w")
                }
                draft.durationWeeks = weeks
                if draft.hasStart {
                    draft.due = ProgressEngine.projectEndDate(startingAt: draft.start, projectWeekCount: weeks)
                }
            case "color": draft.color = colorHex(value)
            case "icon": draft.symbol = try quotedValue(value, name: "icon", line: line)
            case "priority":
                guard let priority = GoalPriority(rawValue: value) else { throw GoalPlanDiagnostic(line: line, message: "priority 只能是 low、normal 或 high") }
                draft.priority = priority
            default: throw GoalPlanDiagnostic(line: line, message: "goal 不支持属性 \(key)")
            }
        }
    }

    private static func date(_ value: String, line: Int) throws -> Date {
        guard let date = exactDate(value, formatter: formatter) else { throw GoalPlanDiagnostic(line: line, message: "日期格式应为 yyyy-MM-dd，并且必须是有效日期") }
        return date
    }

    private static func exactDate(_ value: String, formatter: DateFormatter) -> Date? {
        guard let parsed = formatter.date(from: value), formatter.string(from: parsed) == value else { return nil }
        return parsed
    }

    private static func schedule(_ value: String, line: Int, projectStart: Date, projectEnd: Date) throws -> (date: Date, kind: TaskScheduleKind) {
        let calendar = Calendar.current
        if value == "today" { return (calendar.startOfDay(for: .now), .today) }
        if value == "this-week" || value == "this_week" { return (ProgressEngine.weekInterval().start, .week) }
        if value.hasPrefix("today("), value.hasSuffix(")") {
            let raw = String(value.dropFirst(6).dropLast())
            return (try date(raw, line: line), .today)
        }
        if value.hasPrefix("date("), value.hasSuffix(")") {
            let raw = String(value.dropFirst(5).dropLast())
            return (try date(raw, line: line), .date)
        }
        if value.hasPrefix("datetime("), value.hasSuffix(")") {
            let raw = String(value.dropFirst(9).dropLast())
            guard let date = exactDate(raw, formatter: dateTimeFormatter) else { throw GoalPlanDiagnostic(line: line, message: "datetime 格式应为 yyyy-MM-ddTHH:mm，并且日期时间必须有效") }
            return (date, .dateTime)
        }
        if value.hasPrefix("week-day("), value.hasSuffix(")") {
            let raw = String(value.dropFirst(9).dropLast())
            let parts = raw.split(separator: ",", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 || parts.count == 3,
                  let weekStart = isoWeekStart(parts[0]),
                  let weekday = Int(parts[1]), (1...7).contains(weekday) else {
                throw GoalPlanDiagnostic(line: line, message: "week-day 格式应为 week-day(yyyy-Www,1...7)；1 表示一周第一天")
            }
            var result = calendar.date(byAdding: .day, value: weekday - 1, to: weekStart) ?? weekStart
            if parts.count == 3 {
                let timeParts = parts[2].split(separator: ":")
                guard timeParts.count == 2, let hour = Int(timeParts[0]), let minute = Int(timeParts[1]), (0...23).contains(hour), (0...59).contains(minute) else {
                    throw GoalPlanDiagnostic(line: line, message: "具体时间格式应为 HH:mm")
                }
                result = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: result) ?? result
                return (result, .weekDayTime)
            }
            return (result, .weekDay)
        }
        if value.hasPrefix("project-week("), value.hasSuffix(")") {
            let raw = String(value.dropFirst(13).dropLast())
            let parts = raw.split(separator: ",", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 || parts.count == 3,
                  let weekNumber = Int(parts[0]), let dayNumber = Int(parts[1]), weekNumber > 0, dayNumber > 0 else {
                throw GoalPlanDiagnostic(line: line, message: "project-week 格式应为 project-week(周序号,日序号) 或 project-week(周序号,日序号,HH:mm)")
            }
            let weeks = ProgressEngine.projectWeekIntervals(start: projectStart, end: projectEnd)
            guard weeks.indices.contains(weekNumber - 1) else {
                throw GoalPlanDiagnostic(line: line, message: "项目只有 \(weeks.count) 周，不存在第 \(weekNumber) 周")
            }
            let interval = weeks[weekNumber - 1]
            let dayCount = max(1, Calendar.current.dateComponents([.day], from: interval.start, to: interval.end).day ?? 1)
            guard dayNumber <= dayCount else {
                throw GoalPlanDiagnostic(line: line, message: "项目第 \(weekNumber) 周只有 \(dayCount) 天，不存在第 \(dayNumber) 天")
            }
            var result = calendar.date(byAdding: .day, value: dayNumber - 1, to: interval.start) ?? interval.start
            if parts.count == 3 {
                let timeParts = parts[2].split(separator: ":")
                guard timeParts.count == 2, let hour = Int(timeParts[0]), let minute = Int(timeParts[1]), (0...23).contains(hour), (0...59).contains(minute) else {
                    throw GoalPlanDiagnostic(line: line, message: "具体时间格式应为 HH:mm，小时 0–23，分钟 0–59")
                }
                result = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: result) ?? result
                return (result, .weekDayTime)
            }
            return (result, .weekDay)
        }
        if value.hasPrefix("week("), value.hasSuffix(")") {
            let raw = String(value.dropFirst(5).dropLast())
            guard let date = isoWeekStart(raw) else {
                throw GoalPlanDiagnostic(line: line, message: "week 格式应为 yyyy-Www")
            }
            return (ProgressEngine.weekInterval(containing: date).start, .week)
        }
        throw GoalPlanDiagnostic(line: line, message: "schedule 应使用 project-week(...)、date(...) 或 datetime(...)；具体时刻可省略")
    }

    private static func isoWeekStart(_ value: String) -> Date? {
        let parts = value.replacingOccurrences(of: "W", with: "").split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let week = Int(parts[1]), (1...53).contains(week) else { return nil }
        var components = DateComponents()
        components.calendar = Calendar(identifier: .iso8601)
        components.yearForWeekOfYear = year
        components.weekOfYear = week
        components.weekday = 2
        return components.date.map { ProgressEngine.weekInterval(containing: $0).start }
    }

    private static func positiveNumber(_ value: String, name: String, line: Int) throws -> Double {
        guard let number = Double(value), number > 0 else {
            throw GoalPlanDiagnostic(line: line, message: "\(name) 必须是大于 0 的数字")
        }
        return number
    }

    private static func durationMinutes(_ value: String, line: Int) throws -> Int {
        let minutes: Int?
        if value.hasSuffix("h"), let hours = Double(value.dropLast()), hours > 0 { minutes = Int(hours * 60) }
        else if value.hasSuffix("m"), let value = Int(value.dropLast()), value > 0 { minutes = value }
        else if let value = Int(value), value > 0 { minutes = value }
        else { minutes = nil }
        guard let minutes else { throw GoalPlanDiagnostic(line: line, message: "estimate 应使用 30m、2h 或正整数") }
        return minutes
    }

    private static func quotedValue(_ value: String, name: String, line: Int) throws -> String {
        guard value.count >= 2, value.first == "\"", value.last == "\"" else {
            throw GoalPlanDiagnostic(line: line, message: "\(name) 必须使用英文半角双引号")
        }
        return String(value.dropFirst().dropLast())
    }

    private static func colorHex(_ value: String) -> String {
        ["blue": "007AFF", "green": "34C759", "orange": "FF9500", "purple": "AF52DE", "red": "FF3B30"][value] ?? value.replacingOccurrences(of: "#", with: "")
    }

    static func importDraft(_ draft: GoalPlanDraft, into context: ModelContext) -> Goal {
        let rangeMode: GoalRangeMode = draft.durationWeeks == nil ? .dueDate : .weeks
        let goal = Goal(title: draft.title, symbol: draft.symbol, colorHex: draft.color, startDate: draft.start, dueDate: draft.due, priority: draft.priority, rangeMode: rangeMode, requestedWeekCount: draft.durationWeeks ?? 0)
        for weekPlan in draft.weekPlans {
            goal.setWeeklyTaskName(weekPlan.title, for: weekPlan.weekNumber)
        }
        for (phaseIndex, phaseDraft) in draft.phases.enumerated() {
            let phase = GoalPhase(title: phaseDraft.title, dueDate: phaseDraft.due, weight: phaseDraft.weight, orderIndex: phaseIndex)
            phase.goal = goal
            for (taskIndex, taskDraft) in phaseDraft.tasks.enumerated() {
                let task = GoalTask(title: taskDraft.title, scheduledDate: taskDraft.on, scheduleKind: taskDraft.scheduleKind, weight: taskDraft.weight, estimateMinutes: taskDraft.estimateMinutes, repeatRule: taskDraft.repeatRule, orderIndex: taskIndex)
                task.phase = phase
                phase.tasks.append(task)
            }
            goal.phases.append(phase)
        }
        context.insert(goal)
        try? context.save()
        WidgetRefresh.reload(context: context)
        return goal
    }

    static func export(_ goal: Goal) -> String {
        var lines = ["goal \"\(goal.title)\" {", "  id: \(goal.id.uuidString.lowercased())", "  start: \(formatter.string(from: goal.startDate))"]
        if goal.rangeMode == .weeks, goal.requestedWeekCount > 0 {
            lines.append("  duration: \(goal.requestedWeekCount)w")
        } else {
            lines.append("  due: \(formatter.string(from: goal.dueDate))")
        }
        lines += ["  color: #\(goal.colorHex)", "  icon: \"\(goal.symbol)\"", "  priority: \(goal.priority.rawValue)"]
        let weekCount = ProgressEngine.projectWeekIntervals(start: goal.startDate, end: goal.dueDate).count
        for weekNumber in 1...max(weekCount, 1) {
            if let title = goal.weeklyTaskName(for: weekNumber) {
                lines.append("  week \(weekNumber): \"\(title)\"")
            }
        }
        lines.append("")
        for phase in goal.phases.sorted(by: { $0.orderIndex < $1.orderIndex }) {
            lines.append("  phase \"\(phase.title)\" {")
            if let due = phase.dueDate { lines.append("    due: \(formatter.string(from: due))") }
            lines.append("    weight: \(phase.weight)%")
            for task in phase.tasks.sorted(by: { $0.orderIndex < $1.orderIndex }) {
                lines += ["", "    task \"\(task.title)\" {", "      schedule: \(scheduleText(for: task, goal: goal))", "      weight: \(task.weight)"]
                if task.estimateMinutes > 0 { lines.append("      estimate: \(task.estimateMinutes)m") }
                if task.repeatRule != .none { lines.append("      repeat: \(task.repeatRule.rawValue)") }
                lines.append("    }")
            }
            lines += ["  }", ""]
        }
        lines.append("}")
        return lines.joined(separator: "\n")
    }

    private static func scheduleText(for task: GoalTask, goal: Goal) -> String {
        switch task.scheduleKind {
        case .today: return "today(\(formatter.string(from: task.scheduledDate)))"
        case .date: return "date(\(formatter.string(from: task.scheduledDate)))"
        case .dateTime: return "datetime(\(dateTimeFormatter.string(from: task.scheduledDate)))"
        case .weekDay, .weekDayTime:
            let weeks = ProgressEngine.projectWeekIntervals(start: goal.startDate, end: goal.dueDate)
            guard let weekIndex = weeks.firstIndex(where: { ProgressEngine.contains(task.scheduledDate, in: $0) }) else {
                return task.scheduleKind == .weekDayTime
                    ? "datetime(\(dateTimeFormatter.string(from: task.scheduledDate)))"
                    : "date(\(formatter.string(from: task.scheduledDate)))"
            }
            let offset = Calendar.current.dateComponents([.day], from: weeks[weekIndex].start, to: Calendar.current.startOfDay(for: task.scheduledDate)).day ?? 0
            let base = "project-week(\(weekIndex + 1),\(offset + 1)"
            if task.scheduleKind == .weekDayTime { return base + "," + String(dateTimeFormatter.string(from: task.scheduledDate).suffix(5)) + ")" }
            return base + ")"
        case .week:
            let components = Calendar(identifier: .iso8601).dateComponents([.yearForWeekOfYear, .weekOfYear], from: task.scheduledDate)
            return String(format: "week(%04d-W%02d)", components.yearForWeekOfYear ?? 0, components.weekOfYear ?? 0)
        }
    }

    static let sample = """
    goal "完成我的 macOS 应用" {
      id: my-macos-app
      start: 2026-07-13
      due: 2026-10-31
      color: blue
      icon: "macwindow"
      priority: high
      week 1: "完成产品设计"

      phase "产品设计" {
        due: 2026-07-31
        weight: 30%

        task "完成需求文档" {
          schedule: project-week(1,3)
          weight: 3
          estimate: 2h
        }
      }
    }
    """
}
