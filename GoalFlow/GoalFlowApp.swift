import SwiftUI
import SwiftData

@main
struct GoalFlowApp: App {
    private let container = SharedModelContainer.make()

    var body: some Scene {
        WindowGroup {
            RootView()
                .frame(minWidth: 940, minHeight: 620)
                .task {
                    SeedData.insertIfNeeded(context: container.mainContext)
                    RewardEngine.synchronize(context: container.mainContext)
                    WidgetRefresh.reload(context: container.mainContext)
                }
        }
        .modelContainer(container)
        .commands {
            CommandGroup(after: .newItem) {
                Button("新建目标或导入…") {
                    NotificationCenter.default.post(name: .showGoalCreation, object: nil)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }
        }
        Settings { SettingsView() }
    }
}

extension Notification.Name {
    static let showGoalCreation = Notification.Name("GoalFlow.showGoalCreation")
}
