import WidgetKit
import SwiftUI
import SwiftData
import AppIntents

struct WidgetTaskValue: Identifiable, Hashable {
    let id: UUID
    let title: String
    let isCompleted: Bool
    let goalTitle: String
}

struct GoalFlowEntry: TimelineEntry {
    let date: Date
    let tasks: [WidgetTaskValue]
    let progress: Double
}

struct GoalFlowProvider: TimelineProvider {
    func placeholder(in context: Context) -> GoalFlowEntry {
        GoalFlowEntry(date: .now, tasks: [.init(id: UUID(), title: "完成今天的重要任务", isCompleted: false, goalTitle: "重点目标")], progress: 0.5)
    }

    func getSnapshot(in context: Context, completion: @escaping (GoalFlowEntry) -> Void) { completion(load()) }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GoalFlowEntry>) -> Void) {
        let entry = load()
        completion(Timeline(entries: [entry], policy: .after(Calendar.current.date(byAdding: .minute, value: 20, to: .now) ?? .now)))
    }

    private func load() -> GoalFlowEntry {
        let container = SharedModelContainer.make()
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<GoalTask>(sortBy: [SortDescriptor(\GoalTask.orderIndex)])
        descriptor.fetchLimit = 20
        let all = (try? context.fetch(descriptor)) ?? []
        let today = all.filter { ProgressEngine.isScheduledForToday($0) }
        let values = today.prefix(5).map { WidgetTaskValue(id: $0.id, title: $0.title, isCompleted: $0.isCompleted, goalTitle: $0.phase?.goal?.title ?? "未分类") }
        return GoalFlowEntry(date: .now, tasks: values, progress: ProgressEngine.progress(for: today))
    }
}

struct CompleteTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "完成任务"
    static let description = IntentDescription("切换 GoalFlow 任务的完成状态。")

    @Parameter(title: "任务 ID") var taskID: String

    init() {}
    init(taskID: UUID) { self.taskID = taskID.uuidString }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: taskID) else { return .result() }
        let container = SharedModelContainer.make()
        let context = ModelContext(container)
        let descriptor = FetchDescriptor<GoalTask>(predicate: #Predicate { $0.id == id })
        if let task = try context.fetch(descriptor).first { task.toggleCompleted(context: context) }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct TodayTasksWidgetView: View {
    let entry: GoalFlowEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("GoalFlow · 今天", systemImage: "checklist")
                    .font(.headline)
                    .unredacted()
                Spacer()
                Text(entry.progress, format: .percent.precision(.fractionLength(0)))
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                    .unredacted()
            }
            ProgressView(value: entry.progress).tint(.progressStage(entry.progress))
                .transaction { $0.animation = nil }
            if redactionReasons.contains(.placeholder) {
                Spacer()
                Label("正在载入任务…", systemImage: "arrow.trianglehead.2.clockwise.rotate.90")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .unredacted()
                Spacer()
            } else if entry.tasks.isEmpty {
                Spacer()
                Label("今日任务已清空", systemImage: "sparkles").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
            } else {
                ForEach(entry.tasks.prefix(family == .systemSmall ? 2 : 5)) { task in
                    HStack(spacing: 7) {
                        Button(intent: CompleteTaskIntent(taskID: task.id)) {
                            Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                        }
                        .buttonStyle(.plain)
                        Text(task.title).lineLimit(1).font(.subheadline)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct TodayTasksWidget: Widget {
    let kind = "TodayTasksWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: GoalFlowProvider()) { entry in TodayTasksWidgetView(entry: entry) }
            .configurationDisplayName("今日任务")
            .description("查看并完成 GoalFlow 的今日任务。")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct GoalSelectionEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "GoalFlow 目标"
    static let defaultQuery = GoalSelectionQuery()

    let id: String
    let title: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: LocalizedStringResource(stringLiteral: title),
            subtitle: "GoalFlow"
        )
    }
}

struct GoalSelectionQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [GoalSelectionEntity] {
        let recordsByID = Dictionary(uniqueKeysWithValues: WidgetRefresh.goalCatalog().map { ($0.id, $0) })
        return identifiers.compactMap { id in
            recordsByID[id].map { GoalSelectionEntity(id: $0.id, title: $0.title) }
        }
    }

    func suggestedEntities() async throws -> [GoalSelectionEntity] {
        allEntities
    }

    func entities(matching string: String) async throws -> [GoalSelectionEntity] {
        guard !string.isEmpty else { return allEntities }
        return allEntities.filter { $0.title.localizedStandardContains(string) }
    }

    func defaultResult() async -> GoalSelectionEntity? {
        allEntities.first
    }

    private var allEntities: [GoalSelectionEntity] {
        WidgetRefresh.goalCatalog().map { GoalSelectionEntity(id: $0.id, title: $0.title) }
    }
}

struct GoalProgressConfigurationIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "选择目标"
    static let description = IntentDescription("选择要在小组件中展示的 GoalFlow 目标。")

    @Parameter(title: "显示目标")
    var goal: GoalSelectionEntity?
}

struct GoalProgressEntry: TimelineEntry {
    let date: Date
    let goalName: String
    let symbol: String
    let colorHex: String
    let todayProgress: Double
    let weekProgress: Double
    let overallProgress: Double
    let todayCompleted: Int
    let todayTotal: Int
}

struct GoalProgressProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> GoalProgressEntry {
        GoalProgressEntry(date: .now, goalName: "发布我的 macOS 应用", symbol: "macwindow", colorHex: "007AFF", todayProgress: 0.5, weekProgress: 0.68, overallProgress: 0.33, todayCompleted: 2, todayTotal: 4)
    }

    func snapshot(for configuration: GoalProgressConfigurationIntent, in context: Context) async -> GoalProgressEntry {
        load(configuration: configuration)
    }

    func timeline(for configuration: GoalProgressConfigurationIntent, in context: Context) async -> Timeline<GoalProgressEntry> {
        let entry = load(configuration: configuration)
        let refresh = Calendar.current.date(byAdding: .minute, value: 20, to: .now) ?? .now
        return Timeline(entries: [entry], policy: .after(refresh))
    }

    private func load(configuration: GoalProgressConfigurationIntent) -> GoalProgressEntry {
        let catalog = WidgetRefresh.goalCatalog()
        let cached = catalog.first(where: { $0.id == configuration.goal?.id }) ?? catalog.first
        if let cached {
            return GoalProgressEntry(
                date: .now,
                goalName: cached.title,
                symbol: cached.symbol,
                colorHex: cached.colorHex,
                todayProgress: cached.todayProgress,
                weekProgress: cached.weekProgress,
                overallProgress: cached.overallProgress,
                todayCompleted: cached.todayCompleted,
                todayTotal: cached.todayTotal
            )
        }

        return GoalProgressEntry(date: .now, goalName: "无法读取目标 · 检查 App Group", symbol: "exclamationmark.shield", colorHex: "FF9500", todayProgress: 0, weekProgress: 0, overallProgress: 0, todayCompleted: 0, todayTotal: 0)
    }
}

struct GoalProgressMediumView: View {
    let entry: GoalProgressEntry
    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: entry.symbol)
                    .foregroundStyle(Color(hex: entry.colorHex))
                Text(entry.goalName)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Text(entry.overallProgress, format: .percent.precision(.fractionLength(0)))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .unredacted()

            HStack(spacing: 18) {
                VStack(spacing: 4) {
                    ProgressRing(progress: entry.overallProgress, color: .progressStage(entry.overallProgress), lineWidth: 9)
                        .frame(width: 78, height: 78)
                    Text("整体").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }

                VStack(spacing: 13) {
                    progressMetric(title: "今日", progress: entry.todayProgress, detail: entry.todayTotal == 0 ? "无计划任务" : "\(entry.todayCompleted)/\(entry.todayTotal) 项")
                    progressMetric(title: "本周", progress: entry.weekProgress, detail: "按任务权重")
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 2)
        .containerBackground(.fill.tertiary, for: .widget)
        .overlay {
            if redactionReasons.contains(.placeholder) {
                VStack {
                    Spacer()
                    Text("正在载入目标进度…").font(.caption).foregroundStyle(.secondary).unredacted()
                }
            }
        }
    }

    private func progressMetric(title: String, progress: Double, detail: String) -> some View {
        VStack(spacing: 5) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(progress, format: .percent.precision(.fractionLength(0)))
                    .font(.caption.bold().monospacedDigit())
            }
            ProgressView(value: progress)
                .tint(.progressStage(progress))
                .transaction { $0.animation = nil }
        }
    }
}

struct GoalProgressWidget: Widget {
    let kind = "GoalProgressOverviewWidgetV4"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: GoalProgressConfigurationIntent.self, provider: GoalProgressProvider()) { entry in
            GoalProgressMediumView(entry: entry)
        }
        .configurationDisplayName("目标进度总览")
        .description("选择一个目标，同时查看今日、本周和整体进度。")
        .supportedFamilies([.systemMedium])
    }
}

@main
struct GoalFlowWidgetBundle: WidgetBundle {
    var body: some Widget { TodayTasksWidget(); GoalProgressWidget() }
}
