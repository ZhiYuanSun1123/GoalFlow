import Foundation

struct ProgressSnapshot: Identifiable {
    let id = UUID()
    let title: String
    let progress: Double
    let completed: Int
    let total: Int
}

enum ProgressEngine {
    /// Calendar and project ranges are half-open: the start belongs to the
    /// interval, while the end belongs to the following interval.
    static func contains(_ date: Date, in interval: DateInterval) -> Bool {
        date >= interval.start && date < interval.end
    }

    static func isScheduledForToday(_ task: GoalTask, now: Date = .now, calendar: Calendar = .current) -> Bool {
        task.scheduleKind != .week && calendar.isDate(task.scheduledDate, inSameDayAs: now)
    }

    static func isScheduled(_ task: GoalTask, inWeekContaining date: Date = .now, calendar: Calendar = .current) -> Bool {
        contains(task.scheduledDate, in: weekInterval(containing: date, calendar: calendar))
    }

    static func progress(for tasks: [GoalTask], in interval: DateInterval? = nil) -> Double {
        let scoped = interval.map { range in tasks.filter { contains($0.scheduledDate, in: range) } } ?? tasks
        let total = scoped.reduce(0) { $0 + max($1.weight, 0) }
        guard total > 0 else { return 0 }
        return scoped.filter(\.isCompleted).reduce(0) { $0 + max($1.weight, 0) } / total
    }

    static func weekInterval(containing date: Date = .now, calendar: Calendar = .current) -> DateInterval {
        calendar.dateInterval(of: .weekOfYear, for: date) ?? DateInterval(start: date, duration: 7 * 86_400)
    }

    static func monthInterval(containing date: Date = .now, calendar: Calendar = .current) -> DateInterval {
        calendar.dateInterval(of: .month, for: date) ?? DateInterval(start: date, duration: 30 * 86_400)
    }

    static func projectWeekIntervals(start: Date, end: Date, calendar: Calendar = .current) -> [DateInterval] {
        var planningCalendar = calendar
        planningCalendar.firstWeekday = 2
        planningCalendar.minimumDaysInFirstWeek = 4
        let projectStart = planningCalendar.startOfDay(for: min(start, end))
        let finalDay = planningCalendar.startOfDay(for: max(start, end))
        let projectEnd = planningCalendar.date(byAdding: .day, value: 1, to: finalDay) ?? finalDay.addingTimeInterval(86_400)
        var result: [DateInterval] = []
        var cursor = projectStart

        while cursor < projectEnd, result.count < 520 {
            let naturalWeek = weekInterval(containing: cursor, calendar: planningCalendar)
            let intervalEnd = min(naturalWeek.end, projectEnd)
            guard intervalEnd > cursor else { break }
            result.append(DateInterval(start: cursor, end: intervalEnd))
            cursor = intervalEnd
        }
        return result
    }

    static func projectEndDate(startingAt start: Date, projectWeekCount: Int, calendar: Calendar = .current) -> Date {
        var planningCalendar = calendar
        planningCalendar.firstWeekday = 2
        planningCalendar.minimumDaysInFirstWeek = 4
        let startDay = planningCalendar.startOfDay(for: start)
        let firstWeekEnd = weekInterval(containing: startDay, calendar: planningCalendar).end
        let endExclusive = planningCalendar.date(byAdding: .day, value: max(projectWeekCount - 1, 0) * 7, to: firstWeekEnd) ?? firstWeekEnd
        return planningCalendar.date(byAdding: .day, value: -1, to: endExclusive) ?? startDay
    }

    static func lastSevenDays(tasks: [GoalTask], now: Date = .now, calendar: Calendar = .current) -> [(date: Date, completedWeight: Double)] {
        let today = calendar.startOfDay(for: now)
        return (0..<7).reversed().map { offset in
            let day = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
            let value = tasks.filter { task in
                guard task.isCompleted, let completedAt = task.completedAt else { return false }
                return calendar.isDate(completedAt, inSameDayAs: day)
            }.reduce(0) { $0 + $1.weight }
            return (day, value)
        }
    }
}
