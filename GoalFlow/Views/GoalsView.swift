import SwiftUI
import SwiftData

enum GoalCollection: Hashable {
    case active, archived, completed
}

struct GoalsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \Goal.dueDate) private var goals: [Goal]
    @State private var selectedGoalIDs: [GoalCollection: UUID] = [:]
    @State private var pendingDeleteGoal: Goal?
    let collection: GoalCollection

    init(collection: GoalCollection = .active) {
        self.collection = collection
    }

    private var displayedGoals: [Goal] {
        switch collection {
        case .active: goals.filter { !$0.isArchived }
        case .archived: goals.filter(\.isArchived)
        case .completed: goals.filter { $0.tasks.contains(where: \.isCompleted) }
        }
    }
    private var pageTitle: String {
        switch collection {
        case .active: "全部目标"
        case .archived: "已归档"
        case .completed: "已完成"
        }
    }
    var body: some View {
        let visibleGoals = displayedGoals
        let visibleGoalIDs = visibleGoals.map(\.id)
        let effectiveGoal = selectedGoalIDs[collection].flatMap { id in visibleGoals.first { $0.id == id } } ?? visibleGoals.first

        GeometryReader { proxy in
            let listWidth = min(max(proxy.size.width * 0.30, 250), 330)

            HStack(spacing: 0) {
                ZStack {
                    goalList(visibleGoals)
                        .id(collection)
                        .transition(planTransition)
                }
                .frame(width: listWidth)
                .frame(maxHeight: .infinity)
                .clipped()
                .animation(planAnimation, value: collection)

                Divider()

                ZStack {
                    goalDetail(effectiveGoal)
                        .id(collection)
                        .transition(planTransition)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .animation(planAnimation, value: collection)
            }
        }
        .navigationTitle(pageTitle)
        .onAppear { ensureSelection(in: visibleGoals) }
        .onChange(of: collection) { _, _ in ensureSelection(in: displayedGoals) }
        .onChange(of: visibleGoalIDs) { _, _ in ensureSelection(in: displayedGoals) }
        .confirmationDialog("删除目标？", isPresented: deleteConfirmationPresented, presenting: pendingDeleteGoal) { goal in
            Button("删除“\(goal.title)”", role: .destructive) { delete(goal) }
            Button("取消", role: .cancel) { pendingDeleteGoal = nil }
        } message: { goal in
            Text("目标、阶段、任务，以及由“\(goal.title)”获得的未开启卡包、奖励记录和已收集藏品都将被永久删除。此操作无法撤销。")
        }
    }

    @ViewBuilder
    private func goalList(_ visibleGoals: [Goal]) -> some View {
        if visibleGoals.isEmpty {
            ContentUnavailableView(
                emptyListTitle,
                systemImage: emptyListSymbol,
                description: Text(emptyListDescription)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(visibleGoals, selection: selectedGoalBinding) { goal in
                GoalListRow(goal: goal, collection: collection)
                .contentShape(Rectangle())
                .tag(goal.id)
                .onTapGesture { selectedGoalIDs[collection] = goal.id }
                .contextMenu {
                    if collection != .completed {
                        Button(goal.isArchived ? "取消归档" : "归档") {
                            goal.isArchived.toggle()
                            try? context.save()
                            WidgetRefresh.reload(context: context)
                        }
                        Divider()
                        Button("删除目标…", role: .destructive) { pendingDeleteGoal = goal }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func goalDetail(_ goal: Goal?) -> some View {
        if let goal {
            if collection == .completed {
                CompletedGoalTasksView(goal: goal)
            } else {
                GoalDetailView(goal: goal)
            }
        } else if collection == .archived {
            ContentUnavailableView("没有已归档目标", systemImage: "archivebox", description: Text("在目标菜单中选择“归档”后，它会显示在这里。"))
        } else if collection == .completed {
            ContentUnavailableView("暂无已完成任务", systemImage: "checkmark.circle", description: Text("完成的任务会按所属目标显示在这里。"))
        } else {
            ContentUnavailableView {
                Label("请添加一个目标", systemImage: "target")
            } description: {
                Text("创建第一个目标后，即可安排阶段、任务并查看进度。")
            } actions: {
                Button {
                    NotificationCenter.default.post(name: .showGoalCreation, object: nil)
                } label: {
                    Label("添加目标", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private var emptyListTitle: String {
        switch collection {
        case .active: "还没有目标"
        case .archived: "没有已归档目标"
        case .completed: "暂无已完成任务"
        }
    }

    private var emptyListSymbol: String {
        switch collection {
        case .active: "target"
        case .archived: "archivebox"
        case .completed: "checkmark.circle"
        }
    }

    private var emptyListDescription: String {
        switch collection {
        case .active: "点击工具栏的加号创建目标。"
        case .archived: "归档后的目标会显示在这里。"
        case .completed: "完成任务后，其所属目标会显示在这里。"
        }
    }

    private func ensureSelection(in visibleGoals: [Goal]) {
        guard let firstGoal = visibleGoals.first else {
            selectedGoalIDs[collection] = nil
            return
        }
        if let selectedGoalID = selectedGoalIDs[collection], visibleGoals.contains(where: { $0.id == selectedGoalID }) { return }
        selectedGoalIDs[collection] = firstGoal.id
    }

    private var selectedGoalBinding: Binding<UUID?> {
        Binding(
            get: { selectedGoalIDs[collection] },
            set: { selectedGoalIDs[collection] = $0 }
        )
    }

    private var planAnimation: Animation? {
        reduceMotion ? .easeInOut(duration: 0.12) : .smooth(duration: 0.22)
    }

    private var planTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: 8)),
            removal: .opacity.combined(with: .offset(x: -5))
        )
    }

    private var deleteConfirmationPresented: Binding<Bool> {
        Binding(
            get: { pendingDeleteGoal != nil },
            set: { if !$0 { pendingDeleteGoal = nil } }
        )
    }

    private func delete(_ goal: Goal) {
        if selectedGoalIDs[collection] == goal.id { selectedGoalIDs[collection] = nil }
        RewardEngine.deleteRewards(for: goal, context: context)
        context.delete(goal)
        try? context.save()
        WidgetRefresh.reload(context: context)
        GoalFlowFolderSync.shared.localDataDidChange(context: context)
        pendingDeleteGoal = nil
    }
}

private struct GoalListRow: View {
    let goal: Goal
    let collection: GoalCollection

    var body: some View {
        let progress = goal.progress
        let completedCount = collection == .completed ? goal.tasks.lazy.filter(\.isCompleted).count : 0

        HStack(spacing: 10) {
            Image(systemName: goal.symbol)
                .foregroundStyle(Color(hex: goal.colorHex))
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(goal.title).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(collection == .completed ? "\(completedCount) 项" : progress.formatted(.percent.precision(.fractionLength(0))))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if collection == .completed {
                    Text("已完成任务")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                } else {
                    ProgressView(value: progress)
                        .tint(.progressStage(progress))
                        .transaction { $0.animation = nil }
                }
            }
        }
    }
}

private struct CompletedGoalTasksView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let goal: Goal

    private var completedTasks: [GoalTask] {
        goal.tasks
            .filter(\.isCompleted)
            .sorted { ($0.completedAt ?? $0.scheduledDate) > ($1.completedAt ?? $1.scheduledDate) }
    }

    private var phasesWithCompletedTasks: [(GoalPhase, [GoalTask])] {
        goal.phases
            .sorted { $0.orderIndex < $1.orderIndex }
            .compactMap { phase in
                let tasks = phase.tasks
                    .filter(\.isCompleted)
                    .sorted { ($0.completedAt ?? $0.scheduledDate) > ($1.completedAt ?? $1.scheduledDate) }
                return tasks.isEmpty ? nil : (phase, tasks)
            }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    Image(systemName: goal.symbol)
                        .font(.title)
                        .foregroundStyle(Color(hex: goal.colorHex))
                        .frame(width: 52, height: 52)
                        .background(Color(hex: goal.colorHex).opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(goal.title).font(.title2.bold())
                        Text("已完成 \(completedTasks.count) 项任务")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .glassCard()

                ForEach(phasesWithCompletedTasks, id: \.0.id) { phase, tasks in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(phase.title).font(.headline)
                            Spacer()
                            Text("\(tasks.count) 项")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(tasks) { task in
                            TaskRow(task: task)
                        }
                    }
                    .glassCard()
                }
            }
            .padding(24)
            .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: completedTasks.map(\.id))
        }
        .navigationTitle("已完成")
    }
}

private struct PhaseWeekTaskSection: Identifiable {
    let weekNumber: Int
    let interval: DateInterval
    let tasks: [GoalTask]

    var id: Int { weekNumber }
}

private struct PhaseTasksByWeekView: View {
    @Environment(\.dismiss) private var dismiss
    let goal: Goal
    let phase: GoalPhase

    private var weekSections: [PhaseWeekTaskSection] {
        let intervals = ProgressEngine.projectWeekIntervals(start: goal.startDate, end: goal.dueDate)
        return intervals.enumerated().compactMap { index, interval in
            let tasks = phase.tasks
                .filter { ProgressEngine.contains($0.scheduledDate, in: interval) }
                .sorted {
                    if $0.scheduledDate != $1.scheduledDate { return $0.scheduledDate < $1.scheduledDate }
                    return $0.orderIndex < $1.orderIndex
                }
            guard !tasks.isEmpty else { return nil }
            return PhaseWeekTaskSection(weekNumber: index + 1, interval: interval, tasks: tasks)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 16) {
                        ProgressRing(progress: phase.progress, color: .progressStage(phase.progress), lineWidth: 9)
                            .frame(width: 76, height: 76)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(phase.title)
                                .font(.title2.bold())
                            Text("\(phase.tasks.filter(\.isCompleted).count)/\(phase.tasks.count) 项完成")
                                .foregroundStyle(.secondary)
                            if let due = phase.dueDate {
                                Text("阶段截止：\(due.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                    }
                    .glassCard()

                    if weekSections.isEmpty {
                        ContentUnavailableView(
                            "该阶段暂无任务",
                            systemImage: "checklist",
                            description: Text("为该阶段添加任务后，会按项目周显示在这里。")
                        )
                        .frame(maxWidth: .infinity, minHeight: 260)
                    } else {
                        ForEach(weekSections) { section in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(alignment: .firstTextBaseline) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(weekTitle(section))
                                            .font(.headline)
                                        if let weeklyDescription = goal.weeklyTaskName(for: section.weekNumber) {
                                            Label(weeklyDescription, systemImage: "flag.fill")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Text("\(section.tasks.filter(\.isCompleted).count)/\(section.tasks.count) 项")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                ForEach(section.tasks) { task in
                                    TaskRow(task: task)
                                }
                            }
                            .glassCard()
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("阶段任务")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .frame(minWidth: 720, minHeight: 560)
    }

    private func weekTitle(_ section: PhaseWeekTaskSection) -> String {
        let end = Calendar.current.date(byAdding: .day, value: -1, to: section.interval.end) ?? section.interval.start
        return "项目第 \(section.weekNumber) 周 · \(section.interval.start.formatted(.dateTime.month().day()))–\(end.formatted(.dateTime.month().day()))"
    }
}

struct GoalDetailView: View {
    @Environment(\.modelContext) private var context
    let goal: Goal
    @State private var showingTaskEditor = false
    @State private var showingExport = false
    @State private var showingCodeReview = false
    @State private var selectedWeek = ProgressEngine.weekInterval().start
    @State private var taskEditorInitialWeek: Date?
    @State private var showingAddWeek = false
    @State private var showingRenameWeek = false
    @State private var showingDeleteWeekConfirmation = false
    @State private var showingAllWeekTasks = false
    @State private var phaseForTaskSheet: GoalPhase?
    @State private var loadedGoalID: UUID?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 20) {
                    ProgressRing(progress: goal.progress, color: .progressStage(goal.progress), lineWidth: 12).frame(width: 124, height: 124)
                    VStack(alignment: .leading, spacing: 7) {
                        Label(goal.title, systemImage: goal.symbol).font(.largeTitle.bold())
                        if !goal.details.isEmpty { Text(goal.details).foregroundStyle(.secondary) }
                        Text("截止 \(goal.dueDate.formatted(date: .abbreviated, time: .omitted)) · \(goal.tasks.filter(\.isCompleted).count)/\(goal.tasks.count) 项完成")
                            .foregroundStyle(.secondary)
                        Text("\(goal.startDate.formatted(date: .abbreviated, time: .omitted)) 开始 · \(projectWeekIntervals.count) 个项目周")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                }
                .glassCard()

                if loadedGoalID == goal.id {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 16) {
                            phaseProgressCard(fixedHeight: 250)
                                .frame(minWidth: 360, maxWidth: .infinity)
                            taskStatusCard(fixedHeight: 250)
                                .frame(minWidth: 360, maxWidth: .infinity)
                        }
                        VStack(spacing: 16) {
                            phaseProgressCard(fixedHeight: nil)
                            taskStatusCard(fixedHeight: nil)
                        }
                    }

                    weekOverviewCard
                    weekPlanCard

                    if let phase = currentPhase {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack { Text(phase.title).font(.title3.bold()); Spacer(); if let due = phase.dueDate { Text(due, format: .dateTime.month().day()).foregroundStyle(.secondary) } }
                            ForEach(phase.tasks.sorted(by: { $0.orderIndex < $1.orderIndex })) { task in TaskRow(task: task) }
                        }
                        .glassCard()
                    }
                } else {
                    HStack(spacing: 12) {
                        ProgressView().controlSize(.small)
                        Text("正在整理目标详情…").foregroundStyle(.secondary)
                        Spacer()
                    }
                    .glassCard()
                }
            }
            .padding(24)
        }
        .toolbar {
            Button {
                taskEditorInitialWeek = nil
                showingTaskEditor = true
            } label: {
                Label("添加任务", systemImage: "checklist")
            }
            .help("为当前目标添加任务")
            .accessibilityLabel("添加任务")
            Button { showingCodeReview = true } label: {
                Label("审查目标代码", systemImage: "doc.text.magnifyingglass")
            }
            .help("查看并检查当前目标的 GoalPlan 代码")
            Button { showingExport = true } label: { Label("导出", systemImage: "square.and.arrow.up") }
            Menu {
                Button(goal.isArchived ? "取消归档" : "归档") {
                    goal.isArchived.toggle()
                    try? context.save()
                    WidgetRefresh.reload(context: context)
                }
                Divider()
                Button("删除目标", role: .destructive) {
                    RewardEngine.deleteRewards(for: goal, context: context)
                    context.delete(goal)
                    try? context.save()
                    WidgetRefresh.reload(context: context)
                    GoalFlowFolderSync.shared.localDataDidChange(context: context)
                }
            } label: { Image(systemName: "ellipsis.circle") }
        }
        .sheet(isPresented: $showingTaskEditor) { TaskEditorView(goal: goal, initialWeekStart: taskEditorInitialWeek) }
        .sheet(isPresented: $showingAddWeek) {
            AddProjectWeekView(goal: goal) { weekNumber, title in
                insertWeek(at: weekNumber, named: title)
            }
        }
        .sheet(isPresented: $showingRenameWeek) {
            WeekNameEditorView(weekNumber: selectedWeekNumber, initialName: goal.weeklyTaskName(for: selectedWeekNumber) ?? "") { title in
                goal.setWeeklyTaskName(title, for: selectedWeekNumber)
                try? context.save()
            }
        }
        .sheet(isPresented: $showingCodeReview) { PlanReviewView(goal: goal) }
        .sheet(isPresented: $showingExport) { ExportPlanView(goal: goal) }
        .sheet(item: $phaseForTaskSheet) { phase in
            PhaseTasksByWeekView(goal: goal, phase: phase)
        }
        .alert("删除项目第 \(selectedWeekNumber) 周？", isPresented: $showingDeleteWeekConfirmation) {
            Button("取消", role: .cancel) {}
            Button("删除并调整时间", role: .destructive) { deleteSelectedWeek() }
        } message: {
            Text(deleteWeekMessage)
        }
        .task(id: goal.id) {
            loadedGoalID = nil
            normalizeSelectedWeek()
            await Task.yield()
            guard !Task.isCancelled else { return }
            loadedGoalID = goal.id
        }
    }

    private var weekOverviewCard: some View {
        let weeklyNames = goal.weeklyTaskNames

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("所有周总任务", systemImage: "rectangle.grid.2x2").font(.headline)
                Spacer()
                Button { showingAddWeek = true } label: { Label("添加周", systemImage: "plus") }
            }
            Text("这里只汇总每一周要达成的总任务；具体每日拆分在下方选择周后查看。")
                .font(.caption)
                .foregroundStyle(.secondary)

            if configuredWeekMonthGroups.isEmpty {
                Text("尚未添加有名称的周计划。")
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 70, alignment: .center)
            }
            if !configuredWeekMonthGroups.isEmpty {
                DisclosureGroup(isExpanded: $showingAllWeekTasks) {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(configuredWeekMonthGroups.indices, id: \.self) { groupIndex in
                            let group = configuredWeekMonthGroups[groupIndex]
                            VStack(alignment: .leading, spacing: 9) {
                                Text(group.month, format: .dateTime.year().month(.wide))
                                    .font(.title3.bold())
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 320), spacing: 10)], alignment: .leading, spacing: 10) {
                                    ForEach(group.weekIndices, id: \.self) { index in
                                        let interval = projectWeekIntervals[index]
                                        VStack(alignment: .leading, spacing: 7) {
                                            Text(projectWeekLabel(index: index, interval: interval))
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(.secondary)
                                            Label(weeklyNames[index + 1] ?? "", systemImage: "flag.fill")
                                                .font(.subheadline.weight(.medium))
                                                .lineLimit(2)
                                        }
                                        .frame(maxWidth: .infinity, minHeight: 66, alignment: .topLeading)
                                        .padding(12)
                                        .background(.quaternary.opacity(0.32), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                }
                            }
                        }
                    }
                    .padding(.top, 10)
                } label: {
                    Text(showingAllWeekTasks ? "收起周总任务" : "展开 \(weeklyNames.count) 个周总任务")
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private var weekPlanCard: some View {
        let interval = selectedProjectWeekInterval

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("本周任务拆分", systemImage: "calendar.badge.clock").font(.headline)
                Spacer()
                Button {
                    taskEditorInitialWeek = interval.start
                    showingTaskEditor = true
                } label: { Label("添加每日任务", systemImage: "plus.circle") }
                Picker("选择周", selection: $selectedWeek) {
                    ForEach(Array(projectWeekIntervals.enumerated()), id: \.offset) { index, interval in
                        Text(projectWeekLabel(index: index, interval: interval)).tag(interval.start)
                    }
                }
                .labelsHidden()
                .frame(width: 210)
                Menu {
                    Button(goal.weeklyTaskName(for: selectedWeekNumber) == nil ? "设置周名称" : "修改周名称") {
                        showingRenameWeek = true
                    }
                    Divider()
                    Button("删除本周", role: .destructive) { showingDeleteWeekConfirmation = true }
                        .disabled(projectWeekIntervals.count <= 1)
                } label: { Image(systemName: "ellipsis.circle") }
            }

            if let weeklyName = goal.weeklyTaskName(for: selectedWeekNumber) {
                Label(weeklyName, systemImage: "flag.fill")
                    .font(.title3.weight(.semibold))
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 135, maximum: 190), spacing: 10)], alignment: .leading, spacing: 10) {
                ForEach(projectDays(in: interval), id: \.self) { day in
                    let tasks = goal.tasks.filter { $0.scheduleKind != .week && Calendar.current.isDate($0.scheduledDate, inSameDayAs: day) }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(day, format: .dateTime.weekday(.wide)).font(.subheadline.bold())
                        Text(day, format: .dateTime.month().day()).font(.caption).foregroundStyle(.secondary)
                        Divider()
                        if tasks.isEmpty {
                            Text("无任务").font(.caption).foregroundStyle(.tertiary)
                        } else {
                            ForEach(tasks) { compactTaskRow($0) }
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
                    .padding(11)
                    .background(.quaternary.opacity(0.32), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func compactTaskRow(_ task: GoalTask) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Button { task.toggleCompleted(context: context) } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(task.isCompleted ? .green : .secondary)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title).font(.caption.weight(.medium)).lineLimit(2).strikethrough(task.isCompleted)
                if task.scheduleKind == .dateTime || task.scheduleKind == .weekDayTime {
                    Text(task.scheduledDate, format: .dateTime.hour().minute()).font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            Button(role: .destructive) { deleteTask(task) } label: {
                Image(systemName: "trash").font(.caption)
            }
            .buttonStyle(.plain)
            .help("删除每日任务")
        }
    }

    private var projectWeekIntervals: [DateInterval] {
        ProgressEngine.projectWeekIntervals(start: goal.startDate, end: goal.dueDate)
    }

    private var configuredWeekMonthGroups: [(month: Date, weekIndices: [Int])] {
        let configuredWeeks = Set(goal.weeklyTaskNames.keys)
        return groupedWeeks(projectWeekIntervals.indices.filter { configuredWeeks.contains($0 + 1) })
    }

    private func groupedWeeks(_ indices: [Int]) -> [(month: Date, weekIndices: [Int])] {
        let calendar = Calendar.current
        var order: [Date] = []
        var grouped: [Date: [Int]] = [:]
        for index in indices {
            let interval = projectWeekIntervals[index]
            let midpoint = interval.start.addingTimeInterval(interval.duration / 2)
            let month = calendar.dateInterval(of: .month, for: midpoint)?.start ?? calendar.startOfDay(for: midpoint)
            if grouped[month] == nil { order.append(month) }
            grouped[month, default: []].append(index)
        }
        return order.map { ($0, grouped[$0] ?? []) }
    }

    private var selectedProjectWeekInterval: DateInterval {
        projectWeekIntervals.first(where: { $0.start == selectedWeek })
            ?? projectWeekIntervals.first
            ?? DateInterval(start: Calendar.current.startOfDay(for: goal.startDate), duration: 86_400)
    }

    private var selectedWeekNumber: Int {
        (projectWeekIntervals.firstIndex(where: { $0.start == selectedProjectWeekInterval.start }) ?? 0) + 1
    }

    private var selectedWeekDailyTaskCount: Int {
        goal.tasks.filter { $0.scheduleKind != .week && ProgressEngine.contains($0.scheduledDate, in: selectedProjectWeekInterval) }.count
    }

    private var deleteWeekMessage: String {
        if selectedWeekNumber == 1 {
            return "这一周的 \(selectedWeekDailyTaskCount) 项每日任务会被删除，项目开始日期会移动到下一周。此操作不可撤销。"
        }
        return "这一周的 \(selectedWeekDailyTaskCount) 项每日任务会被删除，后续任务与阶段日期会自动提前 7 天。此操作不可撤销。"
    }

    private func insertWeek(at weekNumber: Int, named title: String) {
        let calendar = Calendar.current
        let oldWeeks = projectWeekIntervals
        guard (1...(oldWeeks.count + 1)).contains(weekNumber) else { return }
        let insertionDate = weekNumber <= oldWeeks.count
            ? oldWeeks[weekNumber - 1].start
            : (calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: goal.dueDate)) ?? goal.dueDate)

        for task in goal.tasks {
            if task.scheduledDate >= insertionDate {
                task.scheduledDate = calendar.date(byAdding: .day, value: 7, to: task.scheduledDate) ?? task.scheduledDate
            }
            if let due = task.dueDate, due >= insertionDate {
                task.dueDate = calendar.date(byAdding: .day, value: 7, to: due)
            }
        }
        for phase in goal.phases {
            if let due = phase.dueDate, due >= insertionDate {
                phase.dueDate = calendar.date(byAdding: .day, value: 7, to: due)
            }
        }
        goal.dueDate = calendar.date(byAdding: .day, value: 7, to: goal.dueDate) ?? goal.dueDate
        goal.insertWeek(named: title, at: weekNumber)
        if goal.rangeMode == .weeks {
            goal.requestedWeekCount = ProgressEngine.projectWeekIntervals(start: goal.startDate, end: goal.dueDate).count
        }
        try? context.save()
        let newWeeks = projectWeekIntervals
        selectedWeek = newWeeks.indices.contains(weekNumber - 1) ? newWeeks[weekNumber - 1].start : (newWeeks.last?.start ?? goal.startDate)
        WidgetRefresh.reload(context: context)
    }

    private func deleteSelectedWeek() {
        let calendar = Calendar.current
        let oldWeeks = projectWeekIntervals
        let index = selectedWeekNumber - 1
        guard oldWeeks.count > 1, oldWeeks.indices.contains(index) else { return }
        let deleted = oldWeeks[index]
        let deletingFirstPartialWeek = index == 0
        let removedDays = 7

        for task in Array(goal.tasks) {
            if ProgressEngine.contains(task.scheduledDate, in: deleted) {
                context.delete(task)
            } else {
                if !deletingFirstPartialWeek, task.scheduledDate >= deleted.end {
                    task.scheduledDate = calendar.date(byAdding: .day, value: -removedDays, to: task.scheduledDate) ?? task.scheduledDate
                }
                if !deletingFirstPartialWeek, let due = task.dueDate, due >= deleted.end {
                    task.dueDate = calendar.date(byAdding: .day, value: -removedDays, to: due)
                }
            }
        }
        for phase in goal.phases {
            guard let due = phase.dueDate else { continue }
            if !deletingFirstPartialWeek, due >= deleted.end {
                phase.dueDate = calendar.date(byAdding: .day, value: -removedDays, to: due)
            } else if ProgressEngine.contains(due, in: deleted) {
                if deletingFirstPartialWeek {
                    phase.dueDate = deleted.end
                } else {
                    let previousDay = calendar.date(byAdding: .day, value: -1, to: deleted.start) ?? goal.startDate
                    phase.dueDate = max(goal.startDate, previousDay)
                }
            }
        }
        if deletingFirstPartialWeek {
            goal.startDate = deleted.end
        } else {
            goal.dueDate = calendar.date(byAdding: .day, value: -removedDays, to: goal.dueDate) ?? goal.dueDate
        }
        goal.removeWeek(at: selectedWeekNumber)
        if goal.rangeMode == .weeks {
            goal.requestedWeekCount = ProgressEngine.projectWeekIntervals(start: goal.startDate, end: goal.dueDate).count
        }
        try? context.save()
        let newWeeks = projectWeekIntervals
        selectedWeek = newWeeks[min(index, newWeeks.count - 1)].start
        WidgetRefresh.reload(context: context)
    }

    private func deleteTask(_ task: GoalTask) {
        context.delete(task)
        try? context.save()
        WidgetRefresh.reload(context: context)
    }

    private func projectDays(in interval: DateInterval) -> [Date] {
        let calendar = Calendar.current
        var result: [Date] = []
        var cursor = interval.start
        while cursor < interval.end, result.count < 7 {
            result.append(cursor)
            cursor = calendar.date(byAdding: .day, value: 1, to: cursor) ?? interval.end
        }
        return result
    }

    private func projectWeekLabel(index: Int, interval: DateInterval) -> String {
        let inclusiveEnd = Calendar.current.date(byAdding: .day, value: -1, to: interval.end) ?? interval.start
        return "项目第 \(index + 1) 周 · \(interval.start.formatted(.dateTime.month().day()))–\(inclusiveEnd.formatted(.dateTime.month().day()))"
    }

    private func normalizeSelectedWeek() {
        if !projectWeekIntervals.contains(where: { $0.start == selectedWeek }) {
            selectedWeek = projectWeekIntervals.first(where: { ProgressEngine.contains(.now, in: $0) })?.start
                ?? projectWeekIntervals.first?.start
                ?? Calendar.current.startOfDay(for: goal.startDate)
        }
    }

    private func phaseProgressCard(fixedHeight: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("阶段进度").font(.headline)
                Spacer()
                Text("点击阶段查看任务")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if fixedHeight != nil {
                ScrollView {
                    phaseRows
                }
                .scrollIndicators(.hidden)
            } else {
                phaseRows
            }
        }
        .frame(maxWidth: .infinity, minHeight: fixedHeight, maxHeight: fixedHeight, alignment: .topLeading)
        .glassCard()
    }

    private var phaseRows: some View {
        VStack(spacing: 10) {
            ForEach(goal.phases.sorted(by: { $0.orderIndex < $1.orderIndex })) { phase in
                Button {
                    phaseForTaskSheet = phase
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(phase.title)
                                .lineLimit(1)
                            Spacer()
                            Text(phase.progress, format: .percent.precision(.fractionLength(0)))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            Image(systemName: "chevron.right")
                                .font(.caption.bold())
                                .foregroundStyle(.tertiary)
                        }
                        ProgressView(value: phase.progress)
                            .tint(.progressStage(phase.progress))
                            .transaction { $0.animation = nil }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("查看“\(phase.title)”的全部任务")
                .accessibilityLabel("查看阶段 \(phase.title) 的全部任务")
            }
        }
    }

    private var currentPhase: GoalPhase? {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let goalStart = calendar.startOfDay(for: goal.startDate)
        let goalEnd = calendar.startOfDay(for: goal.dueDate)
        guard today >= goalStart, today <= goalEnd else { return nil }

        let sorted = goal.phases.sorted { $0.orderIndex < $1.orderIndex }
        if let activeIncomplete = sorted.first(where: { phase in
            let unfinished = phase.tasks.isEmpty || phase.tasks.contains(where: { !$0.isCompleted })
            let notPastDue = phase.dueDate.map { calendar.startOfDay(for: $0) >= today } ?? true
            return unfinished && notPastDue
        }) {
            return activeIncomplete
        }
        return sorted.first(where: { $0.dueDate.map { calendar.startOfDay(for: $0) >= today } ?? true })
            ?? sorted.last
    }

    private func taskStatusCard(fixedHeight: CGFloat?) -> some View {
        let completedCount = goal.tasks.filter(\.isCompleted).count
        let remainingCount = max(goal.tasks.count - completedCount, 0)
        let remainingWeight = max(goal.totalWeight - goal.completedWeight, 0)
        let overdueCount = goal.tasks.filter { !$0.isCompleted && ($0.dueDate ?? $0.scheduledDate) < Calendar.current.startOfDay(for: .now) }.count

        return VStack(alignment: .leading, spacing: 16) {
            Text("任务状态").font(.headline)
            HStack(spacing: 12) {
                statusMetric(symbol: "checkmark.circle.fill", color: .green, title: "已完成", value: "\(completedCount) 项", detail: "权重 \(goal.completedWeight.formatted(.number.precision(.fractionLength(0...1))))")
                statusMetric(symbol: "circle.dashed", color: .gray, title: "待完成", value: "\(remainingCount) 项", detail: "权重 \(remainingWeight.formatted(.number.precision(.fractionLength(0...1))))")
                statusMetric(symbol: "exclamationmark.triangle.fill", color: overdueCount == 0 ? .gray : .orange, title: "已逾期", value: "\(overdueCount) 项", detail: overdueCount == 0 ? "状态正常" : "需要关注")
            }
            .frame(maxWidth: .infinity, maxHeight: fixedHeight == nil ? nil : .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, minHeight: fixedHeight, maxHeight: fixedHeight, alignment: .topLeading)
        .glassCard()
    }

    private func statusMetric(symbol: String, color: Color, title: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: symbol).foregroundStyle(color).font(.title3)
            Text(title).font(.subheadline.weight(.semibold))
            Text(value).font(.title2.bold()).monospacedDigit()
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct AddProjectWeekView: View {
    @Environment(\.dismiss) private var dismiss
    let goal: Goal
    let onAdd: (Int, String) -> Void
    @State private var weekNumber: Int
    @State private var title = ""

    init(goal: Goal, onAdd: @escaping (Int, String) -> Void) {
        self.goal = goal
        self.onAdd = onAdd
        let count = ProgressEngine.projectWeekIntervals(start: goal.startDate, end: goal.dueDate).count
        _weekNumber = State(initialValue: count + 1)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("周信息") {
                    TextField("周名称", text: $title)
                    Stepper("插入为项目第 \(weekNumber) 周", value: $weekNumber, in: 1...(weekCount + 1))
                    Text(weekNumber <= weekCount ? "原第 \(weekNumber) 周及其后的阶段与每日任务将顺延 7 天。" : "将在项目末尾增加一周。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section("时间变化") {
                    LabeledContent("当前截止", value: goal.dueDate.formatted(date: .abbreviated, time: .omitted))
                    LabeledContent("添加后截止", value: delayedDueDate.formatted(date: .abbreviated, time: .omitted))
                    LabeledContent("添加后周数", value: "\(weekCount + 1) 周")
                }
            }
            .formStyle(.grouped)
            .frame(width: 480, height: 340)
            .navigationTitle("添加周")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("添加") {
                        onAdd(weekNumber, title)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var weekCount: Int {
        ProgressEngine.projectWeekIntervals(start: goal.startDate, end: goal.dueDate).count
    }

    private var delayedDueDate: Date {
        Calendar.current.date(byAdding: .day, value: 7, to: goal.dueDate) ?? goal.dueDate
    }
}

private struct WeekNameEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let weekNumber: Int
    let onSave: (String?) -> Void
    @State private var title: String

    init(weekNumber: Int, initialName: String, onSave: @escaping (String?) -> Void) {
        self.weekNumber = weekNumber
        self.onSave = onSave
        _title = State(initialValue: initialName)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("周名称", text: $title)
                Text("留空保存会移除名称，但不会删除这一周或其中的每日任务。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .formStyle(.grouped)
            .frame(width: 440, height: 220)
            .navigationTitle("项目第 \(weekNumber) 周")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(trimmed.isEmpty ? nil : trimmed)
                        dismiss()
                    }
                }
            }
        }
    }
}

struct GoalEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var title = ""
    @State private var details = ""
    @State private var symbol = "target"
    @State private var dueDate = Calendar.current.date(byAdding: .month, value: 1, to: .now) ?? .now
    @State private var priority = GoalPriority.normal
    private let colors = ["007AFF", "34C759", "FF9500", "AF52DE", "FF3B30"]
    @State private var color = "007AFF"

    var body: some View {
        NavigationStack {
            Form {
                TextField("目标名称", text: $title)
                TextField("说明", text: $details, axis: .vertical)
                TextField("SF Symbol", text: $symbol)
                DatePicker("截止日期", selection: $dueDate, displayedComponents: .date)
                Picker("优先级", selection: $priority) { ForEach(GoalPriority.allCases) { Text($0.title).tag($0) } }
                HStack { Text("颜色"); ForEach(colors, id: \.self) { item in Button { color = item } label: { Circle().fill(Color(hex: item)).frame(width: 22, height: 22).overlay { if color == item { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white) } } }.buttonStyle(.plain) } }
            }
            .formStyle(.grouped)
            .frame(width: 480, height: 390)
            .navigationTitle("新建目标")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("创建") { create() }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
            }
        }
    }

    private func create() {
        let goal = Goal(title: title, details: details, symbol: symbol, colorHex: color, dueDate: dueDate, priority: priority)
        let phase = GoalPhase(title: "未分类", dueDate: dueDate)
        phase.goal = goal
        goal.phases = [phase]
        context.insert(goal)
        try? context.save()
        WidgetRefresh.reload(context: context)
        dismiss()
    }
}

private enum TaskScheduleInput: String, CaseIterable, Identifiable {
    case week = "整周任务"
    case weekDay = "按周与星期"
    case date = "直接选日期"
    var id: String { rawValue }
}

enum TaskEditorPreset {
    case none, today, week, upcoming
}

struct TaskEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let goal: Goal
    let initialWeekStart: Date?
    let preset: TaskEditorPreset
    @State private var title = ""
    @State private var date = Date.now
    @State private var scheduleInput = TaskScheduleInput.weekDay
    @State private var weekStart = ProgressEngine.weekInterval().start
    @State private var weekdayOffset = 0
    @State private var hasSpecificTime = false
    @State private var time = Date.now
    @State private var phaseID: UUID?
    @State private var weight = 1.0
    @State private var hasEstimate = false
    @State private var estimate = 30
    @State private var repeatRule = RepeatRule.none

    init(goal: Goal, initialWeekStart: Date? = nil, preset: TaskEditorPreset = .none) {
        self.goal = goal
        self.initialWeekStart = initialWeekStart
        self.preset = preset
    }

    var body: some View {
        NavigationStack {
            Form {
                LabeledContent("所属目标") {
                    Label(goal.title, systemImage: goal.symbol)
                        .foregroundStyle(Color(hex: goal.colorHex))
                }
                TextField("任务名称", text: $title)
                Picker("阶段", selection: $phaseID) { ForEach(goal.phases) { Text($0.title).tag(Optional($0.id)) } }
                Picker("安排方式", selection: $scheduleInput) {
                    ForEach(TaskScheduleInput.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                if scheduleInput == .week {
                    LabeledContent("任务范围", value: "本周 · 不指定具体日期")
                } else if scheduleInput == .weekDay {
                    Picker("所在周", selection: $weekStart) {
                        ForEach(Array(projectWeeks.enumerated()), id: \.offset) { index, interval in
                            Text(weekLabel(index: index, interval: interval)).tag(interval.start)
                        }
                    }
                    Picker("周内日期", selection: $weekdayOffset) {
                        ForEach(0..<daysInSelectedWeek.count, id: \.self) { offset in
                            Text(weekdayName(offset)).tag(offset)
                        }
                    }
                    .onChange(of: weekStart) { _, _ in weekdayOffset = min(weekdayOffset, max(daysInSelectedWeek.count - 1, 0)) }
                } else {
                    DatePicker("指定日期", selection: $date, in: directDateRange, displayedComponents: .date)
                }
                if scheduleInput != .week {
                    Toggle("指定具体时间", isOn: $hasSpecificTime)
                    if hasSpecificTime { DatePicker("时间", selection: $time, displayedComponents: .hourAndMinute) }
                }
                Stepper("权重：\(weight, format: .number)", value: $weight, in: 0.5...20, step: 0.5)
                Toggle("设置预计时长", isOn: $hasEstimate)
                if hasEstimate { Stepper("预计：\(estimate) 分钟", value: $estimate, in: 5...480, step: 5) }
                Picker("重复", selection: $repeatRule) { ForEach(RepeatRule.allCases) { Text($0.title).tag($0) } }
            }
            .formStyle(.grouped).frame(width: 500, height: 460).navigationTitle("添加任务")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("添加") { add() }.disabled(title.isEmpty || goal.phases.isEmpty) }
            }
            .onAppear {
                phaseID = goal.phases.sorted(by: { $0.orderIndex < $1.orderIndex }).first?.id
                weekStart = initialWeekStart.flatMap { requested in projectWeeks.first(where: { $0.start == requested })?.start }
                    ?? projectWeeks.first(where: { ProgressEngine.contains(.now, in: $0) })?.start
                    ?? projectWeeks.first?.start
                    ?? goal.startDate
                weekdayOffset = max(0, min(6, Calendar.current.dateComponents([.day], from: weekStart, to: .now).day ?? 0))
                date = min(max(Date.now, directDateRange.lowerBound), directDateRange.upperBound)
                applyPreset()
            }
        }
    }

    private func add() {
        guard let phase = goal.phases.first(where: { $0.id == phaseID }) else { return }
        let calendar = Calendar.current
        let baseDate: Date
        switch scheduleInput {
        case .week:
            baseDate = max(ProgressEngine.weekInterval().start, calendar.startOfDay(for: goal.startDate))
        case .weekDay:
            baseDate = calendar.date(byAdding: .day, value: weekdayOffset, to: weekStart) ?? weekStart
        case .date:
            baseDate = date
        }
        var scheduledDate = calendar.startOfDay(for: baseDate)
        if hasSpecificTime && scheduleInput != .week {
            let components = calendar.dateComponents([.hour, .minute], from: time)
            scheduledDate = calendar.date(bySettingHour: components.hour ?? 0, minute: components.minute ?? 0, second: 0, of: scheduledDate) ?? scheduledDate
        }
        let scheduleKind: TaskScheduleKind
        switch scheduleInput {
        case .week: scheduleKind = .week
        case .weekDay: scheduleKind = hasSpecificTime ? .weekDayTime : .weekDay
        case .date: scheduleKind = hasSpecificTime ? .dateTime : .date
        }
        let task = GoalTask(title: title, scheduledDate: scheduledDate, scheduleKind: scheduleKind, weight: weight, estimateMinutes: hasEstimate ? estimate : 0, repeatRule: repeatRule, orderIndex: phase.tasks.count)
        task.phase = phase
        phase.tasks.append(task)
        context.insert(task)
        try? context.save()
        WidgetRefresh.reload(context: context)
        dismiss()
    }

    private func applyPreset() {
        let calendar = Calendar.current
        switch preset {
        case .none:
            break
        case .today:
            scheduleInput = .date
            date = min(max(Date.now, directDateRange.lowerBound), directDateRange.upperBound)
        case .week:
            scheduleInput = .week
            hasSpecificTime = false
        case .upcoming:
            scheduleInput = .date
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now)) ?? .now
            date = min(max(tomorrow, directDateRange.lowerBound), directDateRange.upperBound)
        }
    }

    private var projectWeeks: [DateInterval] {
        ProgressEngine.projectWeekIntervals(start: goal.startDate, end: goal.dueDate)
    }

    private var directDateRange: ClosedRange<Date> {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: min(goal.startDate, goal.dueDate))
        let endStart = calendar.startOfDay(for: max(goal.startDate, goal.dueDate))
        let end = calendar.date(byAdding: DateComponents(day: 1, second: -1), to: endStart) ?? endStart
        return start...end
    }

    private var selectedProjectWeek: DateInterval {
        projectWeeks.first(where: { $0.start == weekStart }) ?? projectWeeks.first ?? DateInterval(start: weekStart, duration: 86_400)
    }

    private var daysInSelectedWeek: [Date] {
        let calendar = Calendar.current
        var result: [Date] = []
        var cursor = selectedProjectWeek.start
        while cursor < selectedProjectWeek.end, result.count < 7 {
            result.append(cursor)
            cursor = calendar.date(byAdding: .day, value: 1, to: cursor) ?? selectedProjectWeek.end
        }
        return result
    }

    private func weekLabel(index: Int, interval: DateInterval) -> String {
        let end = Calendar.current.date(byAdding: .day, value: -1, to: interval.end) ?? interval.start
        return "项目第 \(index + 1) 周 · \(interval.start.formatted(.dateTime.month().day()))–\(end.formatted(.dateTime.month().day()))"
    }

    private func weekdayName(_ offset: Int) -> String {
        let day = daysInSelectedWeek.indices.contains(offset) ? daysInSelectedWeek[offset] : weekStart
        return "第 \(offset + 1) 天 · \(day.formatted(.dateTime.weekday(.wide))) · \(day.formatted(.dateTime.month().day()))"
    }
}
