import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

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

// MARK: - User-selected iCloud Drive folder sync

private struct GoalFlowSyncSnapshot: Codable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var writtenAt: Date
    var writerID: String
    var goals: [GoalSyncRecord]
    var rewardPacks: [RewardPackSyncRecord]
    var collectedCards: [CollectedCardSyncRecord]

    struct GoalSyncRecord: Codable {
        var id: UUID
        var title: String
        var details: String
        var symbol: String
        var colorHex: String
        var startDate: Date
        var dueDate: Date
        var priorityRaw: String
        var isArchived: Bool
        var weeklyTaskNamesData: Data
        var rangeModeRaw: String
        var requestedWeekCount: Int
        var phases: [PhaseSyncRecord]
    }

    struct PhaseSyncRecord: Codable {
        var id: UUID
        var title: String
        var dueDate: Date?
        var weight: Double
        var orderIndex: Int
        var tasks: [TaskSyncRecord]
    }

    struct TaskSyncRecord: Codable {
        var id: UUID
        var title: String
        var details: String
        var scheduledDate: Date
        var dueDate: Date?
        var weight: Double
        var estimateMinutes: Int
        var priorityRaw: String
        var repeatRuleRaw: String
        var scheduleKindRaw: String
        var isCompleted: Bool
        var completedAt: Date?
        var orderIndex: Int
    }

    struct RewardPackSyncRecord: Codable {
        var id: UUID
        var sourceKey: String
        var kindRaw: String
        var sourceTitle: String
        var goalTitle: String
        var awardedAt: Date
        var openedAt: Date?
        var resultIDsData: Data
        var goalIDString: String
        var packRarityRaw: String
    }

    struct CollectedCardSyncRecord: Codable {
        var id: UUID
        var collectibleID: String
        var acquiredAt: Date
        var packSourceKey: String
        var sourceTitle: String
        var goalTitle: String
    }
}

@MainActor
final class GoalFlowFolderSync: ObservableObject {
    static let shared = GoalFlowFolderSync()

    @Published private(set) var folderURL: URL?
    @Published private(set) var statusText = "尚未选择同步文件夹"
    @Published private(set) var lastSyncDate: Date?
    @Published private(set) var isSyncing = false

    private let bookmarkKey = "GoalFlow.folderSync.bookmark.v1"
    private let writerIDKey = "GoalFlow.folderSync.writerID.v1"
    private let lastSyncKey = "GoalFlow.folderSync.lastSync.v1"
    private let lastFingerprintKey = "GoalFlow.folderSync.lastFingerprint.v1"
    private let syncFileName = "GoalFlow-Sync.json"
    private var context: ModelContext?
    private var hasSecurityScope = false
    private var isApplyingRemote = false

    private var writerID: String {
        if let existing = UserDefaults.standard.string(forKey: writerIDKey) {
            return existing
        }
        let created = UUID().uuidString
        UserDefaults.standard.set(created, forKey: writerIDKey)
        return created
    }

    private init() {}

    func attach(context: ModelContext) {
        self.context = context
        if folderURL == nil {
            restoreFolderAccess()
        }
        if folderURL != nil {
            synchronizeNow()
        }
    }

    func selectFolder(_ url: URL, context: ModelContext) throws {
        self.context = context
        releaseCurrentFolder()

        hasSecurityScope = url.startAccessingSecurityScopedResource()
        folderURL = url
        try saveBookmark(for: url)

        #if os(macOS)
        // The user explicitly chose the Mac as the initial source of truth.
        try publishLocalSnapshot()
        statusText = "已用这台 Mac 的当前数据建立同步"
        #else
        guard FileManager.default.fileExists(atPath: syncFileURL(in: url).path) else {
            statusText = "已连接，等待 Mac 在此文件夹建立同步文件"
            return
        }
        try importRemoteSnapshot(force: true)
        statusText = "已导入 Mac 发布的数据"
        #endif
    }

    func synchronizeNow() {
        guard !isSyncing, folderURL != nil, context != nil else { return }
        isSyncing = true
        defer { isSyncing = false }

        do {
            let fingerprint = try localFingerprint()
            let previous = UserDefaults.standard.string(forKey: lastFingerprintKey)

            // Never replace an unsynchronized local edit with an older remote
            // snapshot. Publish the local change first; the newest writer wins.
            if let previous, previous != fingerprint {
                try publishLocalSnapshot()
                statusText = "本机更改已同步"
                return
            }

            if let remote = try readRemoteSnapshot() {
                let lastSync = UserDefaults.standard.object(forKey: lastSyncKey) as? Date ?? .distantPast
                if remote.writerID != writerID, remote.writtenAt > lastSync {
                    try apply(remote)
                    statusText = "已接收其他设备的更新"
                    return
                }
            }

            if previous == nil {
                UserDefaults.standard.set(fingerprint, forKey: lastFingerprintKey)
            } else {
                statusText = "同步已是最新"
            }
        } catch {
            statusText = "同步失败：\(error.localizedDescription)"
        }
    }

    func localDataDidChange(context: ModelContext) {
        guard folderURL != nil, !isApplyingRemote else { return }
        self.context = context
        do {
            try publishLocalSnapshot()
            statusText = "本机更改已同步"
        } catch {
            statusText = "同步失败：\(error.localizedDescription)"
        }
    }

    private func restoreFolderAccess() {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return }
        var stale = false
        do {
            #if os(macOS)
            let url = try URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
            #else
            let url = try URL(
                resolvingBookmarkData: data,
                options: [.withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
            #endif
            hasSecurityScope = url.startAccessingSecurityScopedResource()
            folderURL = url
            statusText = "已连接 \(url.lastPathComponent)"
            if stale {
                try saveBookmark(for: url)
            }
        } catch {
            statusText = "需要重新选择同步文件夹"
            UserDefaults.standard.removeObject(forKey: bookmarkKey)
        }
    }

    private func saveBookmark(for url: URL) throws {
        #if os(macOS)
        let data = try url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        #else
        let data = try url.bookmarkData(
            options: [.minimalBookmark],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        #endif
        UserDefaults.standard.set(data, forKey: bookmarkKey)
    }

    private func releaseCurrentFolder() {
        if hasSecurityScope {
            folderURL?.stopAccessingSecurityScopedResource()
        }
        hasSecurityScope = false
        folderURL = nil
    }

    private func syncFileURL(in folder: URL) -> URL {
        folder.appendingPathComponent(syncFileName, isDirectory: false)
    }

    private func readRemoteSnapshot() throws -> GoalFlowSyncSnapshot? {
        guard let folderURL else { return nil }
        let fileURL = syncFileURL(in: folderURL)
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        try? FileManager.default.startDownloadingUbiquitousItem(at: fileURL)

        var coordinationError: NSError?
        var result: Result<Data, Error>?
        NSFileCoordinator().coordinate(
            readingItemAt: fileURL,
            options: [],
            error: &coordinationError
        ) { coordinatedURL in
            result = Result { try Data(contentsOf: coordinatedURL) }
        }
        if let coordinationError { throw coordinationError }
        guard let data = try result?.get() else { return nil }
        let snapshot = try decoder.decode(GoalFlowSyncSnapshot.self, from: data)
        guard snapshot.schemaVersion == GoalFlowSyncSnapshot.currentSchemaVersion else {
            throw FolderSyncError.unsupportedSchema
        }
        return snapshot
    }

    private func publishLocalSnapshot() throws {
        guard let folderURL else { throw FolderSyncError.folderUnavailable }
        let snapshot = try makeSnapshot(writtenAt: .now, writerID: writerID)
        let data = try encoder.encode(snapshot)
        let fileURL = syncFileURL(in: folderURL)
        try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)

        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(
            writingItemAt: fileURL,
            options: .forReplacing,
            error: &coordinationError
        ) { coordinatedURL in
            do {
                try data.write(to: coordinatedURL, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let writeError { throw writeError }

        let fingerprint = try localFingerprint()
        recordSuccessfulSync(date: snapshot.writtenAt, fingerprint: fingerprint)
    }

    private func importRemoteSnapshot(force: Bool) throws {
        guard let snapshot = try readRemoteSnapshot() else {
            throw FolderSyncError.syncFileMissing
        }
        if force || snapshot.writerID != writerID {
            try apply(snapshot)
        }
    }

    private func apply(_ snapshot: GoalFlowSyncSnapshot) throws {
        guard let context else { throw FolderSyncError.contextUnavailable }
        isApplyingRemote = true
        defer { isApplyingRemote = false }

        for goal in try context.fetch(FetchDescriptor<Goal>()) {
            context.delete(goal)
        }
        for pack in try context.fetch(FetchDescriptor<RewardPack>()) {
            context.delete(pack)
        }
        for card in try context.fetch(FetchDescriptor<CollectedCard>()) {
            context.delete(card)
        }
        try context.save()

        for record in snapshot.goals {
            let goal = Goal(
                title: record.title,
                details: record.details,
                symbol: record.symbol,
                colorHex: record.colorHex,
                startDate: record.startDate,
                dueDate: record.dueDate,
                priority: GoalPriority(rawValue: record.priorityRaw) ?? .normal,
                rangeMode: GoalRangeMode(rawValue: record.rangeModeRaw) ?? .dueDate,
                requestedWeekCount: record.requestedWeekCount
            )
            goal.id = record.id
            goal.priorityRaw = record.priorityRaw
            goal.isArchived = record.isArchived
            goal.weeklyTaskNamesData = record.weeklyTaskNamesData
            goal.rangeModeRaw = record.rangeModeRaw
            context.insert(goal)

            for phaseRecord in record.phases {
                let phase = GoalPhase(
                    title: phaseRecord.title,
                    dueDate: phaseRecord.dueDate,
                    weight: phaseRecord.weight,
                    orderIndex: phaseRecord.orderIndex
                )
                phase.id = phaseRecord.id
                phase.goal = goal
                goal.phases.append(phase)
                context.insert(phase)

                for taskRecord in phaseRecord.tasks {
                    let task = GoalTask(
                        title: taskRecord.title,
                        details: taskRecord.details,
                        scheduledDate: taskRecord.scheduledDate,
                        scheduleKind: TaskScheduleKind(rawValue: taskRecord.scheduleKindRaw) ?? .date,
                        dueDate: taskRecord.dueDate,
                        weight: taskRecord.weight,
                        estimateMinutes: taskRecord.estimateMinutes,
                        priority: GoalPriority(rawValue: taskRecord.priorityRaw) ?? .normal,
                        repeatRule: RepeatRule(rawValue: taskRecord.repeatRuleRaw) ?? .none,
                        orderIndex: taskRecord.orderIndex
                    )
                    task.id = taskRecord.id
                    task.priorityRaw = taskRecord.priorityRaw
                    task.repeatRuleRaw = taskRecord.repeatRuleRaw
                    task.scheduleKindRaw = taskRecord.scheduleKindRaw
                    task.isCompleted = taskRecord.isCompleted
                    task.completedAt = taskRecord.completedAt
                    task.phase = phase
                    phase.tasks.append(task)
                    context.insert(task)
                }
            }
        }

        for record in snapshot.rewardPacks {
            let pack = RewardPack(
                sourceKey: record.sourceKey,
                kind: RewardPackKind(rawValue: record.kindRaw) ?? .weekly,
                sourceTitle: record.sourceTitle,
                goalTitle: record.goalTitle,
                goalID: UUID(uuidString: record.goalIDString),
                rarity: CollectibleRarity(rawValue: record.packRarityRaw) ?? .white,
                awardedAt: record.awardedAt
            )
            pack.id = record.id
            pack.kindRaw = record.kindRaw
            pack.openedAt = record.openedAt
            pack.resultIDsData = record.resultIDsData
            pack.goalIDString = record.goalIDString
            pack.packRarityRaw = record.packRarityRaw
            context.insert(pack)
        }

        for record in snapshot.collectedCards {
            let card = CollectedCard(
                collectibleID: record.collectibleID,
                acquiredAt: record.acquiredAt,
                packSourceKey: record.packSourceKey,
                sourceTitle: record.sourceTitle,
                goalTitle: record.goalTitle
            )
            card.id = record.id
            context.insert(card)
        }

        try context.save()
        RewardEngine.synchronize(context: context)
        WidgetRefresh.reload(context: context)
        let fingerprint = try localFingerprint()
        recordSuccessfulSync(date: snapshot.writtenAt, fingerprint: fingerprint)
    }

    private func makeSnapshot(writtenAt: Date, writerID: String) throws -> GoalFlowSyncSnapshot {
        guard let context else { throw FolderSyncError.contextUnavailable }
        let goals = try context.fetch(FetchDescriptor<Goal>())
            .sorted { $0.id.uuidString < $1.id.uuidString }
            .map { goal in
                GoalFlowSyncSnapshot.GoalSyncRecord(
                    id: goal.id,
                    title: goal.title,
                    details: goal.details,
                    symbol: goal.symbol,
                    colorHex: goal.colorHex,
                    startDate: goal.startDate,
                    dueDate: goal.dueDate,
                    priorityRaw: goal.priorityRaw,
                    isArchived: goal.isArchived,
                    weeklyTaskNamesData: goal.weeklyTaskNamesData,
                    rangeModeRaw: goal.rangeModeRaw,
                    requestedWeekCount: goal.requestedWeekCount,
                    phases: goal.phases
                        .sorted { ($0.orderIndex, $0.id.uuidString) < ($1.orderIndex, $1.id.uuidString) }
                        .map { phase in
                            GoalFlowSyncSnapshot.PhaseSyncRecord(
                                id: phase.id,
                                title: phase.title,
                                dueDate: phase.dueDate,
                                weight: phase.weight,
                                orderIndex: phase.orderIndex,
                                tasks: phase.tasks
                                    .sorted { ($0.orderIndex, $0.id.uuidString) < ($1.orderIndex, $1.id.uuidString) }
                                    .map { task in
                                        GoalFlowSyncSnapshot.TaskSyncRecord(
                                            id: task.id,
                                            title: task.title,
                                            details: task.details,
                                            scheduledDate: task.scheduledDate,
                                            dueDate: task.dueDate,
                                            weight: task.weight,
                                            estimateMinutes: task.estimateMinutes,
                                            priorityRaw: task.priorityRaw,
                                            repeatRuleRaw: task.repeatRuleRaw,
                                            scheduleKindRaw: task.scheduleKindRaw,
                                            isCompleted: task.isCompleted,
                                            completedAt: task.completedAt,
                                            orderIndex: task.orderIndex
                                        )
                                    }
                            )
                        }
                )
            }

        let packs = try context.fetch(FetchDescriptor<RewardPack>())
            .sorted { $0.id.uuidString < $1.id.uuidString }
            .map {
                GoalFlowSyncSnapshot.RewardPackSyncRecord(
                    id: $0.id,
                    sourceKey: $0.sourceKey,
                    kindRaw: $0.kindRaw,
                    sourceTitle: $0.sourceTitle,
                    goalTitle: $0.goalTitle,
                    awardedAt: $0.awardedAt,
                    openedAt: $0.openedAt,
                    resultIDsData: $0.resultIDsData,
                    goalIDString: $0.goalIDString,
                    packRarityRaw: $0.packRarityRaw
                )
            }

        let cards = try context.fetch(FetchDescriptor<CollectedCard>())
            .sorted { $0.id.uuidString < $1.id.uuidString }
            .map {
                GoalFlowSyncSnapshot.CollectedCardSyncRecord(
                    id: $0.id,
                    collectibleID: $0.collectibleID,
                    acquiredAt: $0.acquiredAt,
                    packSourceKey: $0.packSourceKey,
                    sourceTitle: $0.sourceTitle,
                    goalTitle: $0.goalTitle
                )
            }

        return GoalFlowSyncSnapshot(
            schemaVersion: GoalFlowSyncSnapshot.currentSchemaVersion,
            writtenAt: writtenAt,
            writerID: writerID,
            goals: goals,
            rewardPacks: packs,
            collectedCards: cards
        )
    }

    private func localFingerprint() throws -> String {
        let normalized = try makeSnapshot(
            writtenAt: Date(timeIntervalSince1970: 0),
            writerID: ""
        )
        return fnv1a64(try encoder.encode(normalized))
    }

    private func fnv1a64(_ data: Data) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in data {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return String(hash, radix: 16)
    }

    private func recordSuccessfulSync(date: Date, fingerprint: String) {
        lastSyncDate = date
        UserDefaults.standard.set(date, forKey: lastSyncKey)
        UserDefaults.standard.set(fingerprint, forKey: lastFingerprintKey)
    }

    private var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.timeIntervalSince1970)
        }
        return encoder
    }

    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            if let seconds = try? container.decode(Double.self) {
                return Date(timeIntervalSince1970: seconds)
            }
            let value = try container.decode(String.self)
            let fractional = ISO8601DateFormatter()
            fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = fractional.date(from: value) {
                return date
            }
            let legacy = ISO8601DateFormatter()
            legacy.formatOptions = [.withInternetDateTime]
            guard let date = legacy.date(from: value) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "无法解析同步文件中的日期"
                )
            }
            return date
        }
        return decoder
    }

    private enum FolderSyncError: LocalizedError {
        case folderUnavailable
        case syncFileMissing
        case contextUnavailable
        case unsupportedSchema

        var errorDescription: String? {
            switch self {
            case .folderUnavailable: "同步文件夹当前不可用"
            case .syncFileMissing: "文件夹中还没有 Mac 发布的 GoalFlow-Sync.json"
            case .contextUnavailable: "本地数据库尚未准备好"
            case .unsupportedSchema: "同步文件版本与当前应用不兼容"
            }
        }
    }
}

struct FolderSyncToolbarButton: View {
    @Environment(\.modelContext) private var context
    @ObservedObject private var sync = GoalFlowFolderSync.shared
    @State private var showingFolderPicker = false
    @State private var notice: String?
    private let syncTimer = Timer.publish(every: 8, on: .main, in: .common).autoconnect()

    var body: some View {
        Button {
            showingFolderPicker = true
        } label: {
            Label(
                sync.folderURL == nil ? "选择同步文件夹" : "更换同步文件夹",
                systemImage: sync.folderURL == nil ? "folder.badge.plus" : "icloud.fill"
            )
        }
        .help(sync.statusText)
        .accessibilityLabel("选择 iCloud 同步文件夹")
        .fileImporter(
            isPresented: $showingFolderPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let folder = urls.first else { return }
                do {
                    try sync.selectFolder(folder, context: context)
                    notice = sync.statusText
                } catch {
                    notice = "连接失败：\(error.localizedDescription)"
                }
            case .failure(let error):
                if (error as NSError).code != NSUserCancelledError {
                    notice = "无法选择文件夹：\(error.localizedDescription)"
                }
            }
        }
        .alert(
            "iCloud 文件夹同步",
            isPresented: Binding(
                get: { notice != nil },
                set: { if !$0 { notice = nil } }
            )
        ) {
            Button("好", role: .cancel) { notice = nil }
        } message: {
            Text(notice ?? "")
        }
        .task {
            sync.attach(context: context)
        }
        .onReceive(syncTimer) { _ in
            sync.synchronizeNow()
        }
    }
}

private struct FolderSyncToolbarModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .automatic) {
                FolderSyncToolbarButton()
            }
        }
    }
}

extension View {
    func folderSyncToolbar() -> some View {
        modifier(FolderSyncToolbarModifier())
    }
}
