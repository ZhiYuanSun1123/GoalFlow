import SwiftUI
import SwiftData

enum SidebarSelection: Hashable {
    case dashboard, today, upcoming, week, overdue, goals, archived, completed, collection
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: SidebarSelection? = .dashboard
    @State private var showingGoalCreation = false
    @State private var taskCreationMode: TaskListMode?
    @State private var packToOpen: RewardPack?

    var body: some View {
        NavigationSplitView {
            AppSidebar(selection: $selection)
        } detail: {
            ZStack {
                rootDetail
                    .id(detailIdentity)
                    .transition(detailTransition)
            }
            .clipped()
            .animation(pageAnimation, value: detailIdentity)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if selection == .goals {
                    Button { showingGoalCreation = true } label: {
                        Label("添加目标", systemImage: "plus")
                    }
                    .help("添加目标或通过代码导入")
                } else if let mode = taskMode(for: selection) {
                    Button { taskCreationMode = mode } label: {
                        Label(mode.addButtonTitle, systemImage: "plus")
                    }
                    .help(mode.addButtonTitle)
                }
            }
        }
        .folderSyncToolbar()
        .sheet(isPresented: $showingGoalCreation) { GoalCreationHubView() }
        .sheet(item: $taskCreationMode) { mode in ScopedTaskCreationView(mode: mode) }
        .sheet(item: $packToOpen) { pack in PackOpeningView(pack: pack) }
        .onReceive(NotificationCenter.default.publisher(for: .showGoalCreation)) { _ in showingGoalCreation = true }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                RewardEngine.synchronize(context: context)
                GoalFlowFolderSync.shared.synchronizeNow()
            }
        }
    }

    private func taskMode(for selection: SidebarSelection?) -> TaskListMode? {
        switch selection {
        case .today: .today
        case .upcoming: .upcoming
        case .week: .week
        default: nil
        }
    }

    private var planCollection: GoalCollection {
        switch selection {
        case .archived: .archived
        case .completed: .completed
        default: .active
        }
    }

    private var pageAnimation: Animation? {
        reduceMotion ? .easeInOut(duration: 0.16) : .smooth(duration: 0.28)
    }

    private var detailTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: 14, y: 0)),
            removal: .opacity.combined(with: .offset(x: -8, y: 0))
        )
    }

    private var detailIdentity: String {
        switch selection ?? .dashboard {
        case .goals, .archived, .completed: "plan"
        default: String(describing: selection ?? .dashboard)
        }
    }

    @ViewBuilder
    private var rootDetail: some View {
        switch selection ?? .dashboard {
        case .dashboard: DashboardView()
        case .today: TaskListView(mode: .today)
        case .upcoming: TaskListView(mode: .upcoming)
        case .week: TaskListView(mode: .week)
        case .overdue: TaskListView(mode: .overdue)
        case .collection: CollectionView(packToOpen: $packToOpen)
        case .goals, .archived, .completed: GoalsView(collection: planCollection)
        }
    }
}

struct AppSidebar: View {
    @Binding var selection: SidebarSelection?
    @Query private var rewardPacks: [RewardPack]

    private var unopenedPackCount: Int { rewardPacks.filter { $0.openedAt == nil }.count }

    var body: some View {
        List(selection: $selection) {
            Section("概览") {
                Label("仪表盘", systemImage: "chart.pie.fill").tag(SidebarSelection.dashboard)
                Label("今天", systemImage: "sun.max.fill").tag(SidebarSelection.today)
                Label("即将到来", systemImage: "calendar").tag(SidebarSelection.upcoming)
                Label("本周", systemImage: "calendar.badge.clock").tag(SidebarSelection.week)
                Label("已逾期", systemImage: "exclamationmark.triangle.fill").tag(SidebarSelection.overdue)
            }
            Section("计划") {
                Label("全部目标", systemImage: "target").tag(SidebarSelection.goals)
                Label("已归档", systemImage: "archivebox.fill").tag(SidebarSelection.archived)
                Label("已完成", systemImage: "checkmark.circle.fill").tag(SidebarSelection.completed)
            }
            Section("收藏") {
                HStack {
                    Label("收藏图鉴", systemImage: "sparkles.rectangle.stack.fill")
                    Spacer()
                    if unopenedPackCount > 0 {
                        Text("\(unopenedPackCount)")
                            .font(.caption.bold().monospacedDigit())
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(.purple.opacity(0.18), in: Capsule())
                            .foregroundStyle(.purple)
                    }
                }
                .tag(SidebarSelection.collection)
            }
        }
        .navigationTitle("GoalFlow")
        .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 260)
    }
}
