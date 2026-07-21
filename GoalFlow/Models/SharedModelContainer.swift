import Foundation
import SwiftData
import OSLog

enum SharedModelContainer {
    static let appGroupID = "group.com.codex.GoalFlow"
    static let schema = Schema([Goal.self, GoalPhase.self, GoalTask.self, RewardPack.self, CollectedCard.self])
    private static let logger = Logger(subsystem: "com.codex.GoalFlow", category: "Persistence")

    static func make(inMemory: Bool = false) -> ModelContainer {
        if inMemory {
            do {
                return try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            } catch {
                fatalError("无法创建测试数据容器：\(error.localizedDescription)")
            }
        }

        do {
            let configuration = ModelConfiguration(
                "GoalFlow",
                schema: schema,
                isStoredInMemoryOnly: false,
                allowsSave: true,
                groupContainer: .identifier(appGroupID),
                cloudKitDatabase: .none
            )
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            logger.error("App Group 数据容器不可用，改用本地容器：\(error.localizedDescription, privacy: .public)")
            do {
                let fallback = ModelConfiguration("GoalFlowLocal", schema: schema, isStoredInMemoryOnly: false, allowsSave: true, cloudKitDatabase: .none)
                return try ModelContainer(for: schema, configurations: fallback)
            } catch {
                logger.fault("本地数据容器不可用，改用内存容器：\(error.localizedDescription, privacy: .public)")
                return try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            }
        }
    }
}
