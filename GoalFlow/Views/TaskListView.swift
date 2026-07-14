import SwiftUI
import SwiftData

enum TaskListMode: String, Identifiable {
    case today, upcoming, week, overdue, completed
    var id: String { rawValue }
    var title: String { switch self { case .today: "今天"; case .upcoming: "即将到来"; case .week: "本周"; case .overdue: "已逾期"; case .completed: "已完成" } }
    var addButtonTitle: String {
        switch self {
        case .today: "添加今日任务"
        case .upcoming: "添加未来任务"
        case .week: "添加本周任务"
        case .overdue: "添加任务"
        case .completed: "添加任务"
        }
    }
}

struct ScopedTaskCreationView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Goal.dueDate) private var allGoals: [Goal]
    let mode: TaskListMode
    @State private var selectedGoalID: UUID?
    @State private var isEditingTask = false

    private var eligibleGoals: [Goal] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let currentWeek = ProgressEngine.weekInterval()
        return allGoals.filter { goal in
            guard !goal.isArchived else { return false }
            let start = calendar.startOfDay(for: goal.startDate)
            let due = calendar.startOfDay(for: goal.dueDate)
            switch mode {
            case .today:
                return start <= today && due >= today
            case .week:
                return start < currentWeek.end && due >= currentWeek.start
            case .upcoming:
                return due >= tomorrow
            case .overdue, .completed:
                return false
            }
        }
    }

    private var selectedGoal: Goal? {
        eligibleGoals.first(where: { $0.id == selectedGoalID })
    }

    var body: some View {
        Group {
            if isEditingTask, let selectedGoal {
                TaskEditorView(goal: selectedGoal, preset: preset)
            } else {
                NavigationStack {
                    Group {
                        if eligibleGoals.isEmpty {
                            ContentUnavailableView(
                                "没有可加入的目标",
                                systemImage: "target",
                                description: Text(emptyDescription)
                            )
                            .frame(width: 480, height: 300)
                        } else {
                            Form {
                                Section("任务归属") {
                                    Picker("加入目标", selection: $selectedGoalID) {
                                        ForEach(eligibleGoals) { goal in
                                            Label(goal.title, systemImage: goal.symbol)
                                                .tag(Optional(goal.id))
                                        }
                                    }
                                    LabeledContent("安排范围", value: mode.title)
                                }
                                Section {
                                    Text(scheduleDescription)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .formStyle(.grouped)
                            .frame(width: 500, height: 330)
                        }
                    }
                    .navigationTitle(mode.addButtonTitle)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消") { dismiss() }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("下一步") { isEditingTask = true }
                                .disabled(selectedGoal == nil)
                        }
                    }
                    .onAppear {
                        if selectedGoal == nil { selectedGoalID = eligibleGoals.first?.id }
                    }
                }
            }
        }
    }

    private var preset: TaskEditorPreset {
        switch mode {
        case .today: .today
        case .week: .week
        case .upcoming: .upcoming
        case .overdue, .completed: .none
        }
    }

    private var scheduleDescription: String {
        switch mode {
        case .today: "任务将默认安排到今天，具体时间可选。"
        case .week: "任务将默认作为本周任务，不要求指定某一天。"
        case .upcoming: "任务将默认从明天开始安排，你可以继续修改日期。"
        case .overdue, .completed: ""
        }
    }

    private var emptyDescription: String {
        switch mode {
        case .today: "没有时间范围包含今天的活动目标。"
        case .week: "没有时间范围与本周重叠的活动目标。"
        case .upcoming: "没有仍可安排未来任务的活动目标。"
        case .overdue, .completed: ""
        }
    }
}

struct TaskListView: View {
    let mode: TaskListMode
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\GoalTask.scheduledDate), SortDescriptor(\GoalTask.orderIndex)]) private var tasks: [GoalTask]
    @State private var search = ""

    private var filtered: [GoalTask] {
        let calendar = Calendar.current
        let now = Date.now
        let result = tasks.filter { task in
            switch mode {
            case .today: return !task.isCompleted && ProgressEngine.isScheduledForToday(task)
            case .upcoming:
                let tomorrow = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now) ?? now)
                let end = calendar.date(byAdding: .day, value: 5, to: tomorrow) ?? tomorrow
                return !task.isCompleted && task.scheduledDate >= tomorrow && task.scheduledDate < end
            case .week:
                return !task.isCompleted && ProgressEngine.contains(task.scheduledDate, in: ProgressEngine.weekInterval())
            case .overdue: return isOverdue(task, calendar: calendar, today: calendar.startOfDay(for: now))
            case .completed: return task.isCompleted
            }
        }
        return search.isEmpty ? result : result.filter { $0.title.localizedStandardContains(search) }
    }

    var body: some View {
        Group {
            if filtered.isEmpty {
                ContentUnavailableView(mode == .completed ? "暂无已完成任务" : "一切就绪", systemImage: mode == .completed ? "checkmark.circle" : "sparkles", description: Text(search.isEmpty ? emptyDescription : "没有匹配的任务。"))
            } else {
                List {
                    ForEach(groupedSections, id: \.0) { title, items in
                        Section(title) {
                            ForEach(items) { task in TaskRow(task: task) }
                        }
                    }
                }
            }
        }
        .navigationTitle(mode.title)
        .navigationSubtitle(mode == .upcoming ? "未来 5 天" : "")
        .searchable(text: $search, prompt: "搜索任务")
    }

    private var emptyDescription: String {
        mode == .upcoming ? "未来 5 天暂时没有任务。" : "这里暂时没有任务。"
    }

    private var groupedSections: [(String, [GoalTask])] {
        if mode == .overdue {
            let groups = Dictionary(grouping: filtered) { $0.phase?.goal?.title ?? "未归属目标" }
            return groups.keys.sorted().map { ("目标：\($0)", groups[$0] ?? []) }
        }
        let calendar = Calendar.current
        let weekly = mode == .week ? filtered.filter { $0.scheduleKind == .week } : []
        let dated = filtered.filter { mode != .week || $0.scheduleKind != .week }
        let groups = Dictionary(grouping: dated) { calendar.startOfDay(for: $0.scheduledDate) }
        var result = groups.keys.sorted().map { ($0.formatted(date: .complete, time: .omitted), groups[$0] ?? []) }
        if !weekly.isEmpty { result.insert(("本周任务（未指定具体日期）", weekly), at: 0) }
        return result
    }

    private func isOverdue(_ task: GoalTask, calendar: Calendar, today: Date) -> Bool {
        guard !task.isCompleted else { return false }
        if task.scheduleKind == .week {
            let week = ProgressEngine.weekInterval(containing: task.scheduledDate)
            return week.end <= today
        }
        return task.scheduledDate < today
    }
}

struct TaskRow: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let task: GoalTask
    @State private var showingEditor = false

    var body: some View {
        HStack(spacing: 12) {
            Button {
                if reduceMotion { task.toggleCompleted(context: context) }
                else { withAnimation(.snappy) { task.toggleCompleted(context: context) } }
            } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(task.isCompleted ? Color.green : Color.secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.isCompleted ? "标记为未完成" : "完成任务")

            VStack(alignment: .leading, spacing: 3) {
                Text(task.title).strikethrough(task.isCompleted).foregroundStyle(task.isCompleted ? .secondary : .primary)
                HStack(spacing: 8) {
                    if let goal = task.phase?.goal {
                        Label("目标：\(goal.title)", systemImage: goal.symbol).lineLimit(1)
                    }
                    Label(scheduleLabel, systemImage: task.scheduleKind == .dateTime ? "clock" : "calendar")
                    Text("权重 \(task.weight, format: .number)")
                    if task.estimateMinutes > 0 { Text("\(task.estimateMinutes) 分钟") }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if task.priority == .high { Image(systemName: "exclamationmark.2").foregroundStyle(.orange).accessibilityLabel("高优先级") }
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button(task.isCompleted ? "标记为未完成" : "完成") { task.toggleCompleted(context: context) }
            Button("编辑任务…", systemImage: "pencil") { showingEditor = true }
            Divider()
            Button("删除每日任务", role: .destructive) {
                context.delete(task)
                try? context.save()
                WidgetRefresh.reload(context: context)
            }
        }
        .sheet(isPresented: $showingEditor) {
            TaskEditView(task: task)
        }
    }

    private var scheduleLabel: String {
        switch task.scheduleKind {
        case .today: return "今天"
        case .week: return "整周任务"
        case .weekDay, .date: return task.scheduledDate.formatted(date: .abbreviated, time: .omitted)
        case .weekDayTime, .dateTime: return task.scheduledDate.formatted(date: .abbreviated, time: .shortened)
        }
    }
}

private struct TaskEditView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let task: GoalTask

    @State private var title: String
    @State private var date: Date
    @State private var hasSpecificTime: Bool
    @State private var time: Date
    @State private var weight: Double
    @State private var hasEstimate: Bool
    @State private var estimate: Int
    @State private var priority: GoalPriority
    @State private var repeatRule: RepeatRule

    init(task: GoalTask) {
        self.task = task
        _title = State(initialValue: task.title)
        _date = State(initialValue: task.scheduledDate)
        _hasSpecificTime = State(initialValue: task.scheduleKind == .dateTime || task.scheduleKind == .weekDayTime)
        _time = State(initialValue: task.scheduledDate)
        _weight = State(initialValue: task.weight)
        _hasEstimate = State(initialValue: task.estimateMinutes > 0)
        _estimate = State(initialValue: max(task.estimateMinutes, 30))
        _priority = State(initialValue: task.priority)
        _repeatRule = State(initialValue: task.repeatRule)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let goal = task.phase?.goal {
                    LabeledContent("所属目标") {
                        Label(goal.title, systemImage: goal.symbol)
                            .foregroundStyle(Color(hex: goal.colorHex))
                    }
                }

                TextField("任务名称", text: $title)

                Section("安排") {
                    DatePicker("指定日期", selection: $date, in: allowedDateRange, displayedComponents: .date)
                    Toggle("指定具体时间", isOn: $hasSpecificTime)
                    if hasSpecificTime {
                        DatePicker("时间", selection: $time, displayedComponents: .hourAndMinute)
                    }
                    if let goal = task.phase?.goal {
                        Text("可安排范围：\(goal.startDate.formatted(date: .abbreviated, time: .omitted))–\(goal.dueDate.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("任务属性") {
                    Stepper("权重：\(weight, format: .number)", value: $weight, in: 0.5...20, step: 0.5)
                    Toggle("设置预计时长", isOn: $hasEstimate)
                    if hasEstimate {
                        Stepper("预计：\(estimate) 分钟", value: $estimate, in: 5...480, step: 5)
                    }
                    Picker("优先级", selection: $priority) {
                        ForEach(GoalPriority.allCases) { value in
                            Text(value.title).tag(value)
                        }
                    }
                    Picker("重复", selection: $repeatRule) {
                        ForEach(RepeatRule.allCases) { value in
                            Text(value.title).tag(value)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .frame(width: 500, height: 520)
            .navigationTitle("编辑任务")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var allowedDateRange: ClosedRange<Date> {
        let calendar = Calendar.current
        guard let goal = task.phase?.goal else {
            let start = calendar.date(byAdding: .year, value: -10, to: .now) ?? .distantPast
            let end = calendar.date(byAdding: .year, value: 10, to: .now) ?? .distantFuture
            return start...end
        }
        let start = calendar.startOfDay(for: min(goal.startDate, goal.dueDate))
        let finalDay = calendar.startOfDay(for: max(goal.startDate, goal.dueDate))
        let end = calendar.date(byAdding: DateComponents(day: 1, second: -1), to: finalDay) ?? finalDay
        return start...end
    }

    private func save() {
        let calendar = Calendar.current
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var scheduledDate = calendar.startOfDay(for: date)
        if hasSpecificTime {
            let components = calendar.dateComponents([.hour, .minute], from: time)
            scheduledDate = calendar.date(
                bySettingHour: components.hour ?? 0,
                minute: components.minute ?? 0,
                second: 0,
                of: scheduledDate
            ) ?? scheduledDate
        }

        task.title = cleanTitle
        task.scheduledDate = scheduledDate
        task.scheduleKind = hasSpecificTime ? .dateTime : .date
        task.weight = weight
        task.estimateMinutes = hasEstimate ? estimate : 0
        task.priority = priority
        task.repeatRule = repeatRule
        try? context.save()
        WidgetRefresh.reload(context: context)
        dismiss()
    }
}
