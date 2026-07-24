import Testing
import Foundation
import SwiftData
import AppKit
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

    @Test("里程碑奖励同步不会重复发放")
    func milestoneRewardsAreIdempotent() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 1)))
        let due = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 10)))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 2, day: 1)))
        let task = GoalTask(title: "完成阶段", scheduledDate: start)
        task.isCompleted = true
        let phase = GoalPhase(title: "阶段", dueDate: due, tasks: [task])
        let goal = Goal(title: "奖励测试", startDate: start, dueDate: due, phases: [phase])
        let container = SharedModelContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.insert(goal)

        RewardEngine.synchronize(context: context, now: now, calendar: calendar)
        let firstCount = try context.fetch(FetchDescriptor<RewardPack>()).count
        RewardEngine.synchronize(context: context, now: now, calendar: calendar)
        let secondCount = try context.fetch(FetchDescriptor<RewardPack>()).count

        #expect(firstCount > 0)
        #expect(secondCount == firstCount)
    }

    @Test("周、月和阶段未完成全部任务时不发放卡包")
    func incompleteMilestonesDoNotIssuePacks() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 1)))
        let due = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 10)))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 2, day: 1)))
        let completed = GoalTask(title: "已完成", scheduledDate: start)
        completed.isCompleted = true
        completed.completedAt = start
        let incomplete = GoalTask(title: "仍未完成", scheduledDate: start)
        let phase = GoalPhase(title: "阶段", dueDate: due, tasks: [completed, incomplete])
        let goal = Goal(title: "严格里程碑", startDate: start, dueDate: due, phases: [phase])
        let container = SharedModelContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.insert(goal)

        RewardEngine.synchronize(context: context, now: now, calendar: calendar)
        let milestonePacks = try context.fetch(FetchDescriptor<RewardPack>()).filter { $0.kind != .daily }

        #expect(milestonePacks.isEmpty)
    }

    @Test("项目周任务全部完成后立即发放周卡包")
    func completedProjectWeekIssuesPackBeforeWeekEnds() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 7, day: 20)))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 7, day: 24, hour: 12)))
        let due = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 31)))
        let first = GoalTask(title: "周一任务", scheduledDate: start)
        let friday = try #require(calendar.date(byAdding: .day, value: 4, to: start))
        let second = GoalTask(title: "周五任务", scheduledDate: friday)
        first.isCompleted = true
        second.isCompleted = true
        let phase = GoalPhase(title: "阶段", dueDate: due, tasks: [first, second])
        let goal = Goal(title: "立即周奖励", startDate: start, dueDate: due, phases: [phase])
        let container = SharedModelContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.insert(goal)

        RewardEngine.synchronize(context: context, now: now, calendar: calendar)
        RewardEngine.synchronize(context: context, now: now, calendar: calendar)
        let weeklyPacks = try context.fetch(FetchDescriptor<RewardPack>()).filter { $0.kind == .weekly }

        #expect(now < ProgressEngine.projectWeekIntervals(start: start, end: due, calendar: calendar)[0].end)
        #expect(weeklyPacks.count == 1)
        #expect(weeklyPacks.first?.sourceTitle == "完成项目第 1 周全部任务")
    }

    @Test("开启卡包会保存抽取结果和藏品")
    func openingPackPersistsCollectibles() throws {
        let container = SharedModelContainer.make(inMemory: true)
        let context = ModelContext(container)
        let pack = RewardPack(sourceKey: "test-pack", kind: .phase, sourceTitle: "测试阶段", goalTitle: "测试目标")
        context.insert(pack)

        let results = RewardEngine.open(pack, context: context)
        let cards = try context.fetch(FetchDescriptor<CollectedCard>())

        #expect(pack.openedAt != nil)
        #expect(results.count == 1)
        #expect(pack.resultIDs.count == results.count)
        #expect(cards.count == results.count)
    }

    @Test("撤回阶段完成后再次完成不会重复发奖")
    func recompletingPhaseDoesNotDuplicateRewards() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 7, day: 20)))
        let due = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 20)))
        let task = GoalTask(title: "最后任务", scheduledDate: now)
        let phase = GoalPhase(title: "阶段", dueDate: due, tasks: [task])
        let goal = Goal(title: "防重复测试", startDate: now, dueDate: due, phases: [phase])
        let container = SharedModelContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.insert(goal)

        task.isCompleted = true
        RewardEngine.synchronize(context: context, now: now, calendar: calendar)
        let firstCount = try context.fetch(FetchDescriptor<RewardPack>()).count
        task.isCompleted = false
        RewardEngine.synchronize(context: context, now: now, calendar: calendar)
        task.isCompleted = true
        RewardEngine.synchronize(context: context, now: now, calendar: calendar)
        let secondCount = try context.fetch(FetchDescriptor<RewardPack>()).count

        #expect(firstCount == 4) // 每日任务包 + 周卡包 + 阶段卡包 + 自动收入图鉴的目标遗珍
        #expect(secondCount == firstCount)
    }

    @Test("奖励开启后撤回任务再完成也不会重新发放")
    func recompletingAfterOpeningRewardsDoesNotDuplicateAnything() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 7, day: 1)))
        let due = try #require(calendar.date(from: DateComponents(year: 2026, month: 7, day: 31)))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 2)))
        let task = GoalTask(title: "完成并领取", scheduledDate: start)
        task.isCompleted = true
        task.completedAt = start
        let phase = GoalPhase(title: "唯一阶段", dueDate: due, tasks: [task])
        let goal = Goal(title: "已领取奖励去重测试", startDate: start, dueDate: due, phases: [phase])
        let container = SharedModelContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.insert(goal)

        RewardEngine.synchronize(context: context, now: now, calendar: calendar)
        let firstPacks = try context.fetch(FetchDescriptor<RewardPack>())
        for pack in firstPacks where pack.openedAt == nil {
            _ = RewardEngine.open(pack, context: context, now: now)
        }
        let firstKeys = Set(firstPacks.map(\.sourceKey))
        let firstCardCount = try context.fetch(FetchDescriptor<CollectedCard>()).count

        task.isCompleted = false
        task.completedAt = nil
        RewardEngine.synchronize(context: context, now: now, calendar: calendar)
        task.isCompleted = true
        task.completedAt = now
        RewardEngine.synchronize(context: context, now: now, calendar: calendar)

        let secondPacks = try context.fetch(FetchDescriptor<RewardPack>())
        let secondKeys = Set(secondPacks.map(\.sourceKey))
        let secondCardCount = try context.fetch(FetchDescriptor<CollectedCard>()).count
        #expect(secondPacks.count == firstPacks.count)
        #expect(secondKeys == firstKeys)
        #expect(secondCardCount == firstCardCount)
    }

    @Test("完成整个项目会直接赠送抽卡不可得的目标遗珍")
    func projectCompletionGrantsExclusiveCollectible() throws {
        let now = Date.now
        let task = GoalTask(title: "项目最后一项", scheduledDate: now)
        task.isCompleted = true
        let phase = GoalPhase(title: "最终阶段", tasks: [task])
        let goal = Goal(title: "终章测试", startDate: now, dueDate: Calendar.current.date(byAdding: .day, value: 30, to: now)!, phases: [phase])
        let container = SharedModelContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.insert(goal)

        RewardEngine.synchronize(context: context, now: now)
        let gifts = try context.fetch(FetchDescriptor<RewardPack>()).filter { $0.kind == .finalGift }
        let cards = try context.fetch(FetchDescriptor<CollectedCard>()).filter { $0.packSourceKey.hasPrefix("project-final:") }

        #expect(gifts.count == 1)
        #expect(gifts.first?.openedAt != nil)
        #expect(cards.count == 1)
        #expect(cards.first?.collectibleID == "goal-relic:\(goal.id.uuidString)")
    }

    @Test("删除目标会删除关联奖励和藏品")
    func deletingGoalDeletesRewards() throws {
        let now = Date.now
        let task = GoalTask(title: "完成", scheduledDate: now)
        task.isCompleted = true
        let phase = GoalPhase(title: "阶段", tasks: [task])
        let goal = Goal(title: "删除测试", startDate: now, dueDate: Calendar.current.date(byAdding: .day, value: 7, to: now)!, phases: [phase])
        let container = SharedModelContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.insert(goal)
        RewardEngine.synchronize(context: context, now: now)
        for pack in try context.fetch(FetchDescriptor<RewardPack>()) where pack.openedAt == nil {
            _ = RewardEngine.open(pack, context: context, now: now)
        }

        RewardEngine.deleteRewards(for: goal, context: context)
        context.delete(goal)
        try context.save()

        #expect(try context.fetch(FetchDescriptor<RewardPack>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<CollectedCard>()).isEmpty)
    }

    @Test("旧版本遗留的孤立奖励会清理且同名目标不会继承")
    func orphanedRewardsDoNotReturnForRecreatedGoal() throws {
        let now = Date.now
        let oldGoal = Goal(title: "可重复名称")
        let oldGoalID = oldGoal.id
        let container = SharedModelContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.insert(oldGoal)

        let pack = RewardPack(
            sourceKey: "task:\(oldGoalID.uuidString):\(UUID().uuidString)",
            kind: .daily,
            sourceTitle: "旧任务",
            goalTitle: oldGoal.title,
            goalID: oldGoalID,
            rarity: .white,
            awardedAt: now
        )
        context.insert(pack)
        _ = RewardEngine.open(pack, context: context, now: now)
        context.delete(oldGoal) // 模拟旧版本只删除目标、没有删除奖励的情况
        try context.save()

        let recreatedGoal = Goal(title: "可重复名称")
        context.insert(recreatedGoal)
        RewardEngine.synchronize(context: context, now: now)

        #expect(recreatedGoal.id != oldGoalID)
        #expect(try context.fetch(FetchDescriptor<RewardPack>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<CollectedCard>()).isEmpty)
    }

    @Test("中期提高紫黄卡包概率且后期提高高品质概率")
    func packRarityProbabilitiesProgressWithProject() {
        let early = RewardEngine.packRarityWeights(progress: 0.1)
        let middle = RewardEngine.packRarityWeights(progress: 0.5)
        let late = RewardEngine.packRarityWeights(progress: 0.9)
        let earlyLegendaryAndMythic = (early[.yellow] ?? 0) + (early[.red] ?? 0)
        let lateLegendaryAndMythic = (late[.yellow] ?? 0) + (late[.red] ?? 0)

        #expect((middle[.purple] ?? 0) > (early[.purple] ?? 0))
        #expect((middle[.yellow] ?? 0) > (early[.yellow] ?? 0))
        #expect(lateLegendaryAndMythic > earlyLegendaryAndMythic)
        #expect((early[.red] ?? 0) > 0) // 早期仍然可能获得红色卡包
    }

    @Test("六种颜色卡包均保底同品质藏品")
    func everyPackColorGuaranteesMatchingCollectible() throws {
        let container = SharedModelContainer.make(inMemory: true)
        let context = ModelContext(container)

        for rarity in CollectibleRarity.allCases {
            let pack = RewardPack(
                sourceKey: "guarantee-\(rarity.rawValue)",
                kind: .phase,
                sourceTitle: "保底测试",
                goalTitle: "测试目标",
                rarity: rarity
            )
            context.insert(pack)
            let results = RewardEngine.open(pack, context: context)
            #expect(results.count == 1)
            #expect(results.allSatisfy { $0.rarity >= rarity && !$0.isProjectExclusive })
        }
    }

    @Test("图鉴数量随品质逐级减少，目标遗珍按目标动态生成")
    func collectibleCatalogHasEnoughItems() {
        let regular = CollectibleDefinition.catalog.filter { !$0.isProjectExclusive }
        let exclusive = CollectibleDefinition.catalog.filter(\.isProjectExclusive)
        let expectedCounts: [CollectibleRarity: Int] = [
            .white: 22, .green: 18, .blue: 15, .purple: 13, .yellow: 11, .red: 10
        ]

        #expect(regular.count == 89)
        #expect(exclusive.isEmpty)
        for rarity in CollectibleRarity.allCases {
            #expect(regular.filter { $0.rarity == rarity }.count == expectedCounts[rarity])
        }
        let tierCounts = CollectibleRarity.allCases.map { expectedCounts[$0] ?? 0 }
        #expect(tierCounts.indices.dropLast().allSatisfy { tierCounts[$0] > tierCounts[$0 + 1] })

        let firstID = UUID()
        let secondID = UUID()
        #expect(CollectibleDefinition.projectRelic(goalID: firstID, goalTitle: "目标一").id == "goal-relic:\(firstID.uuidString)")
        #expect(CollectibleDefinition.projectRelic(goalID: secondID, goalTitle: "目标二").id == "goal-relic:\(secondID.uuidString)")
        #expect(firstID != secondID)
    }

    @Test("每日任务包只发一次且后期高品质概率保持克制")
    func dailyTaskPackIsIdempotentAndCapped() throws {
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: -9, to: .now)!
        let due = calendar.date(byAdding: .day, value: 1, to: .now)!
        let task = GoalTask(title: "今日任务", scheduledDate: .now)
        task.isCompleted = true
        task.completedAt = .now
        let phase = GoalPhase(title: "进行中", dueDate: due, tasks: [task])
        let goal = Goal(title: "每日奖励测试", startDate: start, dueDate: due, phases: [phase])
        let container = SharedModelContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.insert(goal)

        RewardEngine.synchronize(context: context)
        RewardEngine.synchronize(context: context)
        let dailyPacks = try context.fetch(FetchDescriptor<RewardPack>()).filter { $0.kind == .daily }
        let late = RewardEngine.dailyPackRarityWeights(progress: 1)
        let lateHigh = (late[.purple] ?? 0) + (late[.yellow] ?? 0) + (late[.red] ?? 0)

        #expect(dailyPacks.count == 1)
        #expect(lateHigh <= 15)
    }

    @Test("开包揭晓时间和闪烁次数随奖品品质递增")
    func revealTimingIncreasesWithRewardRarity() {
        let rarities = CollectibleRarity.allCases
        for index in rarities.indices.dropLast() {
            #expect(rarities[index].revealDurationMilliseconds < rarities[index + 1].revealDurationMilliseconds)
            #expect(rarities[index].revealFlashCount < rarities[index + 1].revealFlashCount)
        }
    }

    @Test("升品揭晓会按品质顺序渐变并停在实际奖品品质")
    func revealRarityFollowsQualityOrder() {
        let whiteToRed = (0..<16).map { step in
            CollectibleRarity.revealRarity(
                from: .white,
                to: .red,
                progress: Double(step) / 16
            )
        }

        #expect(whiteToRed.first == .white)
        #expect(whiteToRed.last == .red)
        #expect(Set(whiteToRed) == Set(CollectibleRarity.allCases))
        #expect(zip(whiteToRed, whiteToRed.dropFirst()).allSatisfy { $0.rank <= $1.rank })
        #expect(CollectibleRarity.revealRarity(from: .yellow, to: .red, progress: 0) == .yellow)
        #expect(CollectibleRarity.revealRarity(from: .yellow, to: .red, progress: 1) == .red)
        #expect(CollectibleRarity.revealRarity(from: .yellow, to: .yellow, progress: 0.75) == .yellow)
    }

    @Test("所有卡包类型都使用系统中存在的图标")
    @MainActor
    func allPackKindsHaveAvailableSymbols() {
        for kind in RewardPackKind.allCases {
            #expect(NSImage(systemSymbolName: kind.symbol, accessibilityDescription: nil) != nil)
        }
    }
}
