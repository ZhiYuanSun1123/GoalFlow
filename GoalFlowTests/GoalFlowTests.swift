import Testing
import Foundation
import SwiftData
@testable import GoalFlow

@Suite("GoalFlow Core")
struct GoalFlowTests {
    @Test("加权进度正确")
    func weightedProgress() {
        let first = GoalTask(title: "A", weight: 1)
        let second = GoalTask(title: "B", weight: 3)
        first.isCompleted = true
        #expect(ProgressEngine.progress(for: [first, second]) == 0.25)
    }

    @Test("GPL 可以解析示例")
    func parseGPL() throws {
        let draft = try GoalPlanLanguage.parse(GoalPlanLanguage.sample)
        #expect(draft.title == "完成我的 macOS 应用")
        #expect(draft.phases.count == 1)
        #expect(draft.phases[0].tasks.count == 1)
        #expect(draft.weekPlans.count == 1)
        #expect(draft.weekPlans[0].title == "完成产品设计")
    }

    @Test("GPL 会拒绝缺失引号")
    func rejectsMissingQuote() {
        let source = GoalPlanLanguage.sample.replacingOccurrences(of: "goal \"完成我的 macOS 应用\" {", with: #"goal "完成我的 macOS 应用 {"#)
        #expect(throws: GoalPlanDiagnostic.self) { try GoalPlanLanguage.parse(source) }
    }

    @Test("GPL 会拒绝未闭合花括号")
    func rejectsMissingBrace() {
        let source = GoalPlanLanguage.sample.split(separator: "\n").dropLast().joined(separator: "\n")
        #expect(throws: GoalPlanDiagnostic.self) { try GoalPlanLanguage.parse(source) }
    }

    @Test("GPL 会拒绝中文智能引号")
    func rejectsSmartQuotes() {
        let source = GoalPlanLanguage.sample.replacingOccurrences(of: "\"完成我的 macOS 应用\"", with: "“完成我的 macOS 应用”")
        #expect(throws: GoalPlanDiagnostic.self) { try GoalPlanLanguage.parse(source) }
    }

    @Test("项目第一周按自然周边界截断")
    func partialFirstProjectWeek() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 7, day: 15)))
        let end = try #require(calendar.date(from: DateComponents(year: 2026, month: 7, day: 28)))
        let weeks = ProgressEngine.projectWeekIntervals(start: start, end: end, calendar: calendar)
        #expect(weeks.count == 3)
        #expect(calendar.dateComponents([.day], from: weeks[0].start, to: weeks[0].end).day == 5)
        #expect(calendar.dateComponents([.day], from: weeks[1].start, to: weeks[1].end).day == 7)
        #expect(calendar.dateComponents([.day], from: weeks[2].start, to: weeks[2].end).day == 2)
    }

    @Test("项目周结束边界只属于下一周")
    func projectWeekEndBelongsToNextWeek() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 7, day: 13)))
        let end = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 16)))
        let weeks = ProgressEngine.projectWeekIntervals(start: start, end: end, calendar: calendar)
        let fifthWeekStart = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 10)))

        #expect(!ProgressEngine.contains(fifthWeekStart, in: weeks[3]))
        #expect(ProgressEngine.contains(fifthWeekStart, in: weeks[4]))
    }

    @Test("GPL 检查项目周号和周内天数")
    func rejectsInvalidProjectWeek() {
        let invalidWeek = GoalPlanLanguage.sample.replacingOccurrences(of: "project-week(1,3)", with: "project-week(999,1)")
        #expect(throws: GoalPlanDiagnostic.self) { try GoalPlanLanguage.parse(invalidWeek) }

        let invalidDay = GoalPlanLanguage.sample.replacingOccurrences(of: "project-week(1,3)", with: "project-week(1,99)")
        #expect(throws: GoalPlanDiagnostic.self) { try GoalPlanLanguage.parse(invalidDay) }
    }

    @Test("GPL 接受可选时刻并拒绝非法时间")
    func validatesOptionalClockTime() throws {
        let valid = GoalPlanLanguage.sample.replacingOccurrences(of: "project-week(1,3)", with: "project-week(1,3,09:30)")
        let draft = try GoalPlanLanguage.parse(valid)
        #expect(draft.phases[0].tasks[0].scheduleKind == .weekDayTime)

        let invalid = GoalPlanLanguage.sample.replacingOccurrences(of: "project-week(1,3)", with: "project-week(1,3,25:90)")
        #expect(throws: GoalPlanDiagnostic.self) { try GoalPlanLanguage.parse(invalid) }
    }

    @Test("GPL 拒绝项目范围外和不存在的日期")
    func validatesDateRange() {
        let outOfRange = GoalPlanLanguage.sample.replacingOccurrences(of: "project-week(1,3)", with: "date(2027-01-01)")
        #expect(throws: GoalPlanDiagnostic.self) { try GoalPlanLanguage.parse(outOfRange) }

        let invalidDate = GoalPlanLanguage.sample.replacingOccurrences(of: "project-week(1,3)", with: "date(2026-02-30)")
        #expect(throws: GoalPlanDiagnostic.self) { try GoalPlanLanguage.parse(invalidDate) }
    }

    @Test("周总任务可选且只保存名称")
    func optionalWeeklyTaskName() throws {
        let withoutWeekPlan = GoalPlanLanguage.sample.replacingOccurrences(of: "  week 1: \"完成产品设计\"\n", with: "")
        let draft = try GoalPlanLanguage.parse(withoutWeekPlan)
        #expect(draft.weekPlans.isEmpty)
    }

    @Test("GPL 检查周总任务周号与重复声明")
    func validatesWeeklyTaskName() {
        let invalidWeek = GoalPlanLanguage.sample.replacingOccurrences(of: "week 1: \"完成产品设计\"", with: "week 999: \"不可能存在的周\"")
        #expect(throws: GoalPlanDiagnostic.self) { try GoalPlanLanguage.parse(invalidWeek) }

        let duplicate = GoalPlanLanguage.sample.replacingOccurrences(of: "week 1: \"完成产品设计\"", with: "week 1: \"完成产品设计\"\n  week 1: \"重复任务\"")
        #expect(throws: GoalPlanDiagnostic.self) { try GoalPlanLanguage.parse(duplicate) }
    }

    @Test("GPL 支持总周数并自动计算截止日期")
    func durationCalculatesDueDate() throws {
        let source = GoalPlanLanguage.sample.replacingOccurrences(of: "due: 2026-10-31", with: "duration: 8w")
        let draft = try GoalPlanLanguage.parse(source)
        #expect(draft.durationWeeks == 8)
        #expect(ProgressEngine.projectWeekIntervals(start: draft.start, end: draft.due).count == 8)
    }

    @Test("GPL 检查必须的项目时间属性")
    func validatesRequiredGoalDates() {
        let missingStart = GoalPlanLanguage.sample.replacingOccurrences(of: "  start: 2026-07-13\n", with: "")
        #expect(throws: GoalPlanDiagnostic.self) { try GoalPlanLanguage.parse(missingStart) }

        let both = GoalPlanLanguage.sample.replacingOccurrences(of: "  due: 2026-10-31", with: "  due: 2026-10-31\n  duration: 8w")
        #expect(throws: GoalPlanDiagnostic.self) { try GoalPlanLanguage.parse(both) }

        let missingEnd = GoalPlanLanguage.sample.replacingOccurrences(of: "  due: 2026-10-31\n", with: "")
        #expect(throws: GoalPlanDiagnostic.self) { try GoalPlanLanguage.parse(missingEnd) }
    }

    @Test("插入和删除周会正确移动周名称")
    func shiftsWeeklyTaskNames() {
        let goal = Goal(title: "测试")
        goal.setWeeklyTaskName("第一周", for: 1)
        goal.setWeeklyTaskName("第二周", for: 2)
        goal.insertWeek(named: "插入周", at: 2)
        #expect(goal.weeklyTaskName(for: 1) == "第一周")
        #expect(goal.weeklyTaskName(for: 2) == "插入周")
        #expect(goal.weeklyTaskName(for: 3) == "第二周")

        goal.removeWeek(at: 2)
        #expect(goal.weeklyTaskName(for: 1) == "第一周")
        #expect(goal.weeklyTaskName(for: 2) == "第二周")
        #expect(goal.weeklyTaskName(for: 3) == nil)
    }
}
