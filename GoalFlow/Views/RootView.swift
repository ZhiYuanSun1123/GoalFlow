import SwiftUI
import SwiftData

enum SidebarSelection: Hashable {
    case dashboard, today, upcoming, week, overdue, goals, archived, completed
}

struct RootView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: SidebarSelection? = .dashboard
    @State private var showingGoalCreation = false
    @State private var taskCreationMode: TaskListMode?

    var body: some View {
        Group {
            switch selection ?? .dashboard {
            case .goals, .archived, .completed:
                GoalsView(
                    collection: planCollection,
                    sidebarSelection: $selection
                )
            default:
                NavigationSplitView {
                    AppSidebar(selection: $selection)
                } detail: {
                    ZStack {
                        standardDetail
                            .id(selection ?? .dashboard)
                            .transition(detailTransition)
                    }
                    .clipped()
                    .animation(pageAnimation, value: selection)
                }
            }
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
        .sheet(isPresented: $showingGoalCreation) { GoalCreationHubView() }
        .sheet(item: $taskCreationMode) { mode in ScopedTaskCreationView(mode: mode) }
        .onReceive(NotificationCenter.default.publisher(for: .showGoalCreation)) { _ in showingGoalCreation = true }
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

    @ViewBuilder
    private var standardDetail: some View {
        switch selection ?? .dashboard {
        case .dashboard: DashboardView()
        case .today: TaskListView(mode: .today)
        case .upcoming: TaskListView(mode: .upcoming)
        case .week: TaskListView(mode: .week)
        case .overdue: TaskListView(mode: .overdue)
        case .goals, .archived, .completed: EmptyView()
        }
    }
}

struct AppSidebar: View {
    @Binding var selection: SidebarSelection?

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
        }
        .navigationTitle("GoalFlow")
        .navigationSplitViewColumnWidth(min: 190, ideal: 220)
    }
}
