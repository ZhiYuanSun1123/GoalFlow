import Foundation
import SwiftData

enum CollectibleRarity: String, Codable, CaseIterable, Identifiable, Comparable {
    case white, green, blue, purple, yellow, red

    var id: String { rawValue }
    var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    var title: String {
        switch self {
        case .white: "普通"
        case .green: "优秀"
        case .blue: "稀有"
        case .purple: "史诗"
        case .yellow: "传说"
        case .red: "神话"
        }
    }
    var colorName: String {
        switch self {
        case .white: "白"
        case .green: "绿"
        case .blue: "蓝"
        case .purple: "紫"
        case .yellow: "黄"
        case .red: "红"
        }
    }
    var colorHex: String {
        switch self {
        case .white: "B8BEC8"
        case .green: "34C759"
        case .blue: "0A84FF"
        case .purple: "BF5AF2"
        case .yellow: "FFCC00"
        case .red: "FF453A"
        }
    }
    var rgb: (red: Double, green: Double, blue: Double) {
        switch self {
        case .white: (0.722, 0.745, 0.784)
        case .green: (0.204, 0.780, 0.349)
        case .blue: (0.039, 0.518, 1.000)
        case .purple: (0.749, 0.353, 0.949)
        case .yellow: (1.000, 0.800, 0.000)
        case .red: (1.000, 0.271, 0.227)
        }
    }
    var revealDurationMilliseconds: Int {
        switch self {
        case .white: 1_400
        case .green: 2_100
        case .blue: 2_800
        case .purple: 3_500
        case .yellow: 4_200
        case .red: 5_600
        }
    }
    var revealFlashCount: Int {
        switch self {
        case .white: 2
        case .green: 3
        case .blue: 4
        case .purple: 5
        case .yellow: 6
        case .red: 8
        }
    }

    static func revealRarity(from packRarity: Self, to rewardRarity: Self, progress: Double) -> Self {
        let startRank = packRarity.rank
        let endRank = max(startRank, rewardRarity.rank)
        let rankSpan = endRank - startRank
        guard rankSpan > 0 else { return packRarity }

        let clampedProgress = min(max(progress, 0), 1)
        let rankOffset = min(
            Int((clampedProgress * Double(rankSpan + 1)).rounded(.down)),
            rankSpan
        )
        return allCases[startRank + rankOffset]
    }

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rank < rhs.rank }
}

struct CollectibleDefinition: Identifiable, Hashable {
    let id: String
    let name: String
    let subtitle: String
    let symbol: String
    let rarity: CollectibleRarity
    let isProjectExclusive: Bool

    init(id: String, name: String, subtitle: String, symbol: String, rarity: CollectibleRarity, isProjectExclusive: Bool = false) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.symbol = symbol
        self.rarity = rarity
        self.isProjectExclusive = isProjectExclusive
    }

    var tierTitle: String { isProjectExclusive ? "目标遗珍" : rarity.title }
    var displayColorHex: String { isProjectExclusive ? "FF2D8D" : rarity.colorHex }

    static func projectRelic(goalID: UUID, goalTitle: String) -> Self {
        let motifs: [(String, String, String)] = [
            ("愿景基石", "由整个目标的每一步共同压铸", "hexagon.fill"),
            ("虹彩棱镜", "折射这段旅程独一无二的轨迹", "triangle.fill"),
            ("恒星仪", "以目标的起点与终点完成校准", "circles.hexagonpath.fill"),
            ("纪念匣", "封存完成最后一项任务时的瞬间", "archivebox.fill"),
            ("全程星砂漏", "盛着从第一天到最后一天的时间", "hourglass"),
            ("完成星图", "每颗星都对应一项真正完成的任务", "map.fill"),
            ("记忆匣", "打开时会重现目标最后一次勾选", "suitcase.fill"),
            ("虹彩航标", "完成整个目标后才会亮起", "light.beacon.max.fill")
        ]
        let index = goalID.uuidString.utf8.reduce(0) { ($0 + Int($1)) % motifs.count }
        let motif = motifs[index]
        return .init(
            id: "goal-relic:\(goalID.uuidString)",
            name: motif.0,
            subtitle: "\(goalTitle) · \(motif.1)",
            symbol: motif.2,
            rarity: .red,
            isProjectExclusive: true
        )
    }

    static let catalog: [Self] = [
        .init(id: "first-step", name: "雾白书签", subtitle: "夹在计划第一页的轻薄书签", symbol: "bookmark.fill", rarity: .white),
        .init(id: "clear-list", name: "便笺纸鹤", subtitle: "由一张完成的清单折成", symbol: "bird.fill", rarity: .white),
        .init(id: "steady-clock", name: "石英计时片", subtitle: "记录一段可靠而朴素的时间", symbol: "clock.fill", rarity: .white),
        .init(id: "paper-star", name: "铅笔星章", subtitle: "目标草稿旁留下的小小标记", symbol: "star.fill", rarity: .white),
        .init(id: "cotton-envelope", name: "棉纸信封", subtitle: "装着尚未展开的下一步计划", symbol: "envelope.fill", rarity: .white),
        .init(id: "silver-pin", name: "银色图钉", subtitle: "把今天最重要的事情钉在眼前", symbol: "pin.fill", rarity: .white),
        .init(id: "grid-note", name: "方格便笺", subtitle: "细小方格适合拆解复杂任务", symbol: "note.text", rarity: .white),
        .init(id: "porcelain-button", name: "白瓷纽扣", subtitle: "来自一件认真做完的小事", symbol: "circle.circle.fill", rarity: .white),
        .init(id: "wood-ruler", name: "木质短尺", subtitle: "用来丈量每天真实前进的距离", symbol: "ruler.fill", rarity: .white),
        .init(id: "linen-pouch", name: "亚麻收纳袋", subtitle: "把零散想法安静地收在一起", symbol: "bag.fill", rarity: .white),

        .init(id: "sprout", name: "新芽标本", subtitle: "封存着稳定积累的第一抹绿色", symbol: "leaf.fill", rarity: .green),
        .init(id: "focus-lens", name: "翡翠透镜", subtitle: "让最重要的事项变得清晰", symbol: "scope", rarity: .green),
        .init(id: "week-ranger", name: "苔绿沙漏", subtitle: "盛着一个完整项目周的细沙", symbol: "hourglass", rarity: .green),
        .init(id: "quiet-current", name: "青叶风铃", subtitle: "持续行动时会发出轻响", symbol: "bell.fill", rarity: .green),
        .init(id: "moss-bottle", name: "青苔玻璃瓶", subtitle: "瓶中保存着缓慢却清晰的生长", symbol: "waterbottle.fill", rarity: .green),
        .init(id: "jade-ruler", name: "松针标尺", subtitle: "每一道刻度都对应一次稳定推进", symbol: "ruler.fill", rarity: .green),
        .init(id: "forest-compass", name: "森林指针", subtitle: "在任务繁茂时仍指向主路径", symbol: "location.north.circle.fill", rarity: .green),
        .init(id: "green-teacup", name: "绿釉茶杯", subtitle: "为一次恰到好处的休息留出的杯子", symbol: "cup.and.saucer.fill", rarity: .green),
        .init(id: "vine-spool", name: "藤编线轴", subtitle: "把分散的每日任务串成一条线", symbol: "circle.dotted", rarity: .green),
        .init(id: "clover-clip", name: "四叶纸夹", subtitle: "夹住本周最幸运的一页", symbol: "paperclip", rarity: .green),

        .init(id: "blueprint", name: "钴蓝罗盘", subtitle: "指向复杂计划中的下一步", symbol: "safari.fill", rarity: .blue),
        .init(id: "deep-focus", name: "深海墨瓶", subtitle: "沉静颜色适合书写长计划", symbol: "drop.fill", rarity: .blue),
        .init(id: "moon-route", name: "月相仪", subtitle: "用月光刻度记录长期变化", symbol: "moon.stars.fill", rarity: .blue),
        .init(id: "momentum", name: "蓝焰齿轮", subtitle: "转动时会把进步传向下一环", symbol: "gearshape.2.fill", rarity: .blue),
        .init(id: "blue-binoculars", name: "蓝玻璃望远镜", subtitle: "提前看见几周之后的目标轮廓", symbol: "binoculars.fill", rarity: .blue),
        .init(id: "tide-dial", name: "潮汐刻度盘", subtitle: "记录专注与休息交替的节律", symbol: "water.waves", rarity: .blue),
        .init(id: "indigo-feather", name: "靛青羽毛笔", subtitle: "适合写下需要长期兑现的约定", symbol: "pencil.tip", rarity: .blue),
        .init(id: "azure-fork", name: "海蓝音叉", subtitle: "校准计划与行动之间的频率", symbol: "tuningfork", rarity: .blue),
        .init(id: "crystal-die", name: "蓝晶骰子", subtitle: "提醒计划也要为变化留出余地", symbol: "die.face.5.fill", rarity: .blue),
        .init(id: "glacier-vial", name: "冰川样本管", subtitle: "封存一次长时间不间断的专注", symbol: "testtube.2", rarity: .blue),

        .init(id: "phase-crystal", name: "紫晶棱镜", subtitle: "把一个阶段折射成不同光面", symbol: "diamond.fill", rarity: .purple),
        .init(id: "night-architect", name: "星云卷轴", subtitle: "展开后能看见目标的结构", symbol: "scroll.fill", rarity: .purple),
        .init(id: "time-weaver", name: "时序怀表", subtitle: "表盖内刻着周与月的轨迹", symbol: "stopwatch.fill", rarity: .purple),
        .init(id: "violet-ink", name: "紫罗兰墨水", subtitle: "颜色会随阶段推进逐渐变深", symbol: "drop.triangle.fill", rarity: .purple),
        .init(id: "stardust-hourglass", name: "星尘沙漏", subtitle: "细沙落下时像一条微小星河", symbol: "hourglass", rarity: .purple),
        .init(id: "dusk-kaleidoscope", name: "晚霞万花筒", subtitle: "从不同角度重组同一个难题", symbol: "camera.filters", rarity: .purple),
        .init(id: "amethyst-scale", name: "紫铜天平", subtitle: "平衡紧迫任务与真正重要的事情", symbol: "scalemass.fill", rarity: .purple),
        .init(id: "night-lantern", name: "夜航灯", subtitle: "在漫长阶段里留下稳定的光点", symbol: "light.beacon.max.fill", rarity: .purple),
        .init(id: "orbit-record", name: "星轨唱片", subtitle: "唱针走过一圈便完成一个周期", symbol: "record.circle", rarity: .purple),
        .init(id: "cluster-key", name: "晶簇钥匙", subtitle: "由许多细小完成记录结晶而成", symbol: "key.fill", rarity: .purple),

        .init(id: "golden-compass", name: "鎏金航标", subtitle: "在漫长计划中保持方向", symbol: "location.north.fill", rarity: .yellow),
        .init(id: "sun-crown", name: "日轮徽章", subtitle: "以温暖金属保存持续投入", symbol: "sun.max.fill", rarity: .yellow),
        .init(id: "grand-finale", name: "琥珀终章钥匙", subtitle: "可以开启下一段旅程的钥匙", symbol: "key.fill", rarity: .yellow),
        .init(id: "brass-sundial", name: "黄铜日晷", subtitle: "影子准确落在计划完成的刻度上", symbol: "sun.max.circle.fill", rarity: .yellow),
        .init(id: "amber-ink", name: "琥珀墨滴", subtitle: "凝固后仍能看见时间流动的纹路", symbol: "drop.fill", rarity: .yellow),
        .init(id: "golden-tape", name: "金丝卷尺", subtitle: "记录一次远超预期的成长距离", symbol: "ruler", rarity: .yellow),
        .init(id: "honey-vessel", name: "蜂蜜储光罐", subtitle: "收集每个高质量工作日留下的光", symbol: "takeoutbag.and.cup.and.straw.fill", rarity: .yellow),
        .init(id: "gold-leaf-book", name: "金叶册页", subtitle: "只用来记录真正关键的里程碑", symbol: "book.closed.fill", rarity: .yellow),
        .init(id: "dawn-bell", name: "晨光铃铛", subtitle: "在漫长计划接近完成时响起", symbol: "bell.fill", rarity: .yellow),
        .init(id: "mechanical-bird", name: "金色机械鸟", subtitle: "翅膀由一连串完成记录驱动", symbol: "bird.fill", rarity: .yellow),

        .init(id: "scarlet-resolve", name: "赤曜星核", subtitle: "只在重大旅程终点凝结的晶核", symbol: "atom", rarity: .red),
        .init(id: "north-star", name: "绯红航海仪", subtitle: "保存目标与行动完全重合的一刻", symbol: "sparkle", rarity: .red),
        .init(id: "vermilion-seal", name: "朱砂完成印", subtitle: "为一个真正完成的项目落下印记", symbol: "seal.fill", rarity: .red),
        .init(id: "crimson-key", name: "红晶纪念钥匙", subtitle: "由一次罕见的好运塑成", symbol: "key.horizontal.fill", rarity: .red),
        .init(id: "ruby-engraving", name: "红宝石刻印", subtitle: "内部刻着一次极低概率的相遇", symbol: "seal.fill", rarity: .red),
        .init(id: "scarlet-hourglass", name: "赤铜沙漏", subtitle: "每一粒沙都闪着极微弱的红光", symbol: "hourglass", rarity: .red),
        .init(id: "vermilion-lens", name: "朱红透镜", subtitle: "能从纷乱中看见唯一关键路径", symbol: "scope", rarity: .red),
        .init(id: "volcanic-vial", name: "火山玻璃瓶", subtitle: "瓶壁保存着高强度投入的温度", symbol: "flame.fill", rarity: .red),
        .init(id: "red-orrery", name: "红曜星轨仪", subtitle: "模拟目标、阶段与时间的精密运行", symbol: "circles.hexagonpath.fill", rarity: .red),
        .init(id: "ember-watch", name: "焰心怀表", subtitle: "只有极少数时刻会点亮表盘", symbol: "stopwatch.fill", rarity: .red)
    ] + supplementalCatalog

    private static let supplementalCatalog: [Self] = [
        .init(id: "chalk-token", name: "粉笔记号片", subtitle: "保留一次朴素完成留下的白色痕迹", symbol: "circle.fill", rarity: .white),
        .init(id: "paper-calendar", name: "纸页日历", subtitle: "翻过一页就离目标近了一天", symbol: "calendar", rarity: .white),
        .init(id: "plain-pencil", name: "原木铅笔", subtitle: "适合把模糊计划写成第一行", symbol: "pencil", rarity: .white),
        .init(id: "canvas-tag", name: "帆布标签", subtitle: "系在一个已经整理好的任务旁", symbol: "tag.fill", rarity: .white),
        .init(id: "ceramic-clip", name: "白陶纸夹", subtitle: "夹住今日最先完成的一页", symbol: "paperclip", rarity: .white),
        .init(id: "glass-bead", name: "透明玻璃珠", subtitle: "映出一段没有中断的专注时间", symbol: "circle.hexagongrid.fill", rarity: .white),
        .init(id: "cotton-thread", name: "棉线轴", subtitle: "把零散的小步骤连成完整路径", symbol: "circle.dashed", rarity: .white),
        .init(id: "tin-box", name: "马口铁小盒", subtitle: "收纳完成任务后剩下的便笺", symbol: "shippingbox.fill", rarity: .white),
        .init(id: "white-eraser", name: "白橡皮", subtitle: "擦去一次计划中不再需要的部分", symbol: "eraser.fill", rarity: .white),
        .init(id: "linen-card", name: "亚麻卡片", subtitle: "写着下一件清晰而具体的小事", symbol: "rectangle.fill", rarity: .white),
        .init(id: "steel-ring", name: "细钢圆环", subtitle: "象征一个顺利闭合的行动循环", symbol: "circle", rarity: .white),
        .init(id: "paper-lamp", name: "白纸小灯", subtitle: "为深夜仍在推进的计划留一束光", symbol: "lightbulb.fill", rarity: .white),

        .init(id: "fern-press", name: "蕨叶压片", subtitle: "保存一段缓慢而稳定的成长", symbol: "leaf.fill", rarity: .green),
        .init(id: "green-flask", name: "青绿量瓶", subtitle: "量取每天恰到好处的投入", symbol: "flask.fill", rarity: .green),
        .init(id: "bamboo-counter", name: "竹制计数牌", subtitle: "每一道刻痕代表一项完成", symbol: "number", rarity: .green),
        .init(id: "moss-compass", name: "苔纹罗盘", subtitle: "在计划分岔时重新指出方向", symbol: "safari.fill", rarity: .green),
        .init(id: "jade-bell", name: "青玉铃", subtitle: "完成连续任务时会轻轻作响", symbol: "bell.fill", rarity: .green),
        .init(id: "spruce-box", name: "云杉木盒", subtitle: "存放一周中积累的细小成果", symbol: "archivebox.fill", rarity: .green),
        .init(id: "mint-stamp", name: "薄荷印章", subtitle: "给按时完成的事项盖上清新印记", symbol: "seal.fill", rarity: .green),
        .init(id: "willow-brush", name: "柳枝笔", subtitle: "笔尖适合描出柔韧的长期路线", symbol: "paintbrush.pointed.fill", rarity: .green),

        .init(id: "cobalt-dial", name: "钴蓝仪表盘", subtitle: "让复杂进度保持清晰可读", symbol: "gauge.with.dots.needle.50percent", rarity: .blue),
        .init(id: "ocean-scope", name: "海蓝观测镜", subtitle: "越过眼前任务观察更远的阶段", symbol: "scope", rarity: .blue),
        .init(id: "indigo-cassette", name: "靛青记录带", subtitle: "记录一段完整而连贯的工作节奏", symbol: "record.circle.fill", rarity: .blue),
        .init(id: "frost-compass", name: "霜蓝指南针", subtitle: "在压力中仍保持冷静的方向感", symbol: "location.north.circle.fill", rarity: .blue),
        .init(id: "azure-capsule", name: "蔚蓝时间舱", subtitle: "封存一次跨越多日的持续推进", symbol: "capsule.fill", rarity: .blue),

        .init(id: "violet-astrolabe", name: "紫曜星盘", subtitle: "推演阶段、周与日期之间的轨迹", symbol: "sparkles", rarity: .purple),
        .init(id: "nebula-lantern", name: "星云提灯", subtitle: "为长阶段中最困难的部分照明", symbol: "lamp.desk.fill", rarity: .purple),
        .init(id: "amethyst-cipher", name: "紫晶密码轮", subtitle: "把复杂目标拆成可以转动的环节", symbol: "gearshape.fill", rarity: .purple),

        .init(id: "solar-chronometer", name: "日辉精密计", subtitle: "以金色刻度保存罕见的高效周期", symbol: "timer", rarity: .yellow)
    ]

    static func definition(id: String) -> Self? { catalog.first { $0.id == id } }
}

enum RewardPackKind: String, Codable, CaseIterable, Identifiable {
    case daily, weekly, monthly, phase, finalGift

    var id: String { rawValue }
    var title: String {
        switch self {
        case .daily: "每日行动包"
        case .weekly: "行旅补给包"
        case .monthly: "月辉典藏包"
        case .phase: "阶段凯旋宝箱"
        case .finalGift: "目标完成遗珍"
        }
    }
    var symbol: String {
        switch self {
        case .daily: "checkmark.circle.fill"
        case .weekly: "shippingbox.fill"
        case .monthly: "moon.stars.fill"
        case .phase: "archivebox.fill"
        case .finalGift: "seal.fill"
        }
    }
    var drawCount: Int { 1 }
}

@Model
final class RewardPack {
    var id: UUID
    @Attribute(.unique) var sourceKey: String
    var kindRaw: String
    var sourceTitle: String
    var goalTitle: String
    var awardedAt: Date
    var openedAt: Date?
    var resultIDsData: Data
    var goalIDString: String = ""
    var packRarityRaw: String = CollectibleRarity.white.rawValue

    init(sourceKey: String, kind: RewardPackKind, sourceTitle: String, goalTitle: String, goalID: UUID? = nil, rarity: CollectibleRarity = .white, awardedAt: Date = .now) {
        self.id = UUID()
        self.sourceKey = sourceKey
        self.kindRaw = kind.rawValue
        self.sourceTitle = sourceTitle
        self.goalTitle = goalTitle
        self.awardedAt = awardedAt
        self.openedAt = nil
        self.resultIDsData = Data()
        self.goalIDString = goalID?.uuidString ?? ""
        self.packRarityRaw = rarity.rawValue
    }

    var kind: RewardPackKind {
        get { RewardPackKind(rawValue: kindRaw) ?? .weekly }
        set { kindRaw = newValue.rawValue }
    }
    var resultIDs: [String] {
        get { (try? JSONDecoder().decode([String].self, from: resultIDsData)) ?? [] }
        set { resultIDsData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }
    var rarity: CollectibleRarity {
        get { CollectibleRarity(rawValue: packRarityRaw) ?? .white }
        set { packRarityRaw = newValue.rawValue }
    }
    var displayTitle: String {
        kind == .finalGift ? kind.title : "\(rarity.colorName)色\(kind.title)"
    }
}

@Model
final class CollectedCard {
    var id: UUID
    var collectibleID: String
    var acquiredAt: Date
    var packSourceKey: String
    var sourceTitle: String = ""
    var goalTitle: String = ""

    init(collectibleID: String, acquiredAt: Date = .now, packSourceKey: String, sourceTitle: String = "", goalTitle: String = "") {
        self.id = UUID()
        self.collectibleID = collectibleID
        self.acquiredAt = acquiredAt
        self.packSourceKey = packSourceKey
        self.sourceTitle = sourceTitle
        self.goalTitle = goalTitle
    }
}

enum RewardEngine {
    static func synchronize(context: ModelContext, now: Date = .now, calendar: Calendar = .current) {
        let goals = (try? context.fetch(FetchDescriptor<Goal>())) ?? []
        let validGoalIDs = Set(goals.map { $0.id.uuidString })
        let allPacks = (try? context.fetch(FetchDescriptor<RewardPack>())) ?? []
        let allCards = (try? context.fetch(FetchDescriptor<CollectedCard>())) ?? []
        let orphanedPacks = allPacks.filter { !$0.goalIDString.isEmpty && !validGoalIDs.contains($0.goalIDString) }
        let orphanedPackKeys = Set(orphanedPacks.map(\.sourceKey))
        for card in allCards where orphanedPackKeys.contains(card.packSourceKey) || isOrphanedSourceKey(card.packSourceKey, validGoalIDs: validGoalIDs) { context.delete(card) }
        for pack in orphanedPacks { context.delete(pack) }
        let packs = allPacks.filter { !orphanedPackKeys.contains($0.sourceKey) }
        var packsByKey = Dictionary(uniqueKeysWithValues: packs.map { ($0.sourceKey, $0) })
        var eligibleRewardKeys = Set<String>()
        let existingCards = allCards.filter { !orphanedPackKeys.contains($0.packSourceKey) && !isOrphanedSourceKey($0.packSourceKey, validGoalIDs: validGoalIDs) }
        for card in existingCards {
            if let pack = packsByKey[card.packSourceKey] {
                if card.sourceTitle.isEmpty {
                    card.sourceTitle = pack.sourceTitle
                    card.goalTitle = pack.goalTitle
                }
                if pack.kind == .finalGift, let goalID = UUID(uuidString: pack.goalIDString) {
                    let relic = CollectibleDefinition.projectRelic(goalID: goalID, goalTitle: pack.goalTitle)
                    card.collectibleID = relic.id
                    pack.resultIDs = [relic.id]
                }
            }
        }

        @discardableResult
        func issue(
            key: String,
            kind: RewardPackKind,
            title: String,
            goal: Goal,
            progress: Double,
            forcedRarity: CollectibleRarity? = nil
        ) -> RewardPack? {
            eligibleRewardKeys.insert(key)
            if let existing = packsByKey[key] {
                existing.goalIDString = goal.id.uuidString
                return nil
            }
            let rarity = forcedRarity ?? drawPackRarity(progress: progress)
            let pack = RewardPack(
                sourceKey: key,
                kind: kind,
                sourceTitle: title,
                goalTitle: goal.title,
                goalID: goal.id,
                rarity: rarity,
                awardedAt: now
            )
            context.insert(pack)
            packsByKey[key] = pack
            return pack
        }

        for goal in goals {
            let duration = max(goal.dueDate.timeIntervalSince(goal.startDate), 1)
            for task in goal.tasks where task.isCompleted {
                let completedAt = task.completedAt ?? now
                let progress = min(max(completedAt.timeIntervalSince(goal.startDate) / duration, 0), 1)
                issue(
                    key: "task:\(goal.id.uuidString):\(task.id.uuidString)",
                    kind: .daily,
                    title: "完成每日任务：\(task.title)",
                    goal: goal,
                    progress: progress,
                    forcedRarity: drawDailyPackRarity(progress: progress)
                )
            }

            let weekIntervals = ProgressEngine.projectWeekIntervals(start: goal.startDate, end: goal.dueDate, calendar: calendar)
            for (index, interval) in weekIntervals.enumerated() {
                let weekTasks = goal.tasks.filter { ProgressEngine.contains($0.scheduledDate, in: interval) }
                guard !weekTasks.isEmpty, weekTasks.allSatisfy(\.isCompleted) else { continue }
                issue(
                    key: "week:\(goal.id.uuidString):\(index + 1)",
                    kind: .weekly,
                    title: "完成项目第 \(index + 1) 周全部任务",
                    goal: goal,
                    progress: milestoneProgress(index: index, count: weekIntervals.count)
                )
            }

            let monthIntervals = projectMonthIntervals(goal: goal, calendar: calendar)
            for (index, interval) in monthIntervals.enumerated() where now >= interval.end {
                let monthTasks = goal.tasks.filter { ProgressEngine.contains($0.scheduledDate, in: interval) }
                guard !monthTasks.isEmpty, monthTasks.allSatisfy(\.isCompleted) else { continue }
                let components = calendar.dateComponents([.year, .month], from: interval.start)
                let year = components.year ?? 0
                let number = components.month ?? 0
                issue(
                    key: "month:\(goal.id.uuidString):\(year)-\(number)",
                    kind: .monthly,
                    title: "\(year) 年 \(number) 月结束",
                    goal: goal,
                    progress: milestoneProgress(index: index, count: monthIntervals.count)
                )
            }

            let phases = goal.phases.sorted { $0.orderIndex < $1.orderIndex }
            for (index, phase) in phases.enumerated() where !phase.tasks.isEmpty && phase.tasks.allSatisfy(\.isCompleted) {
                issue(
                    key: "phase:\(goal.id.uuidString):\(phase.id.uuidString)",
                    kind: .phase,
                    title: "完成第 \(index + 1)/\(phases.count) 阶段：\(phase.title)",
                    goal: goal,
                    progress: milestoneProgress(index: index, count: phases.count)
                )
            }

            if !goal.tasks.isEmpty && goal.tasks.allSatisfy(\.isCompleted),
               let finalGift = issue(
                    key: "project-final:\(goal.id.uuidString)",
                    kind: .finalGift,
                    title: "完成整个项目的最后一项任务",
                    goal: goal,
                    progress: 1,
                    forcedRarity: .red
               ) {
                _ = open(finalGift, context: context, now: now)
            }
        }

        // Rewards follow the current completion state. Withdrawing a completion
        // revokes every pack that no longer qualifies, including any collectible
        // obtained by opening that pack.
        let revokedPacks = packsByKey.values.filter {
            !eligibleRewardKeys.contains($0.sourceKey)
        }
        let revokedKeys = Set(revokedPacks.map(\.sourceKey))
        for card in allCards where revokedKeys.contains(card.packSourceKey) {
            context.delete(card)
        }
        for pack in revokedPacks {
            context.delete(pack)
        }
        try? context.save()
    }

    @discardableResult
    static func open(_ pack: RewardPack, context: ModelContext, now: Date = .now) -> [CollectibleDefinition] {
        if pack.openedAt != nil {
            if pack.kind == .finalGift, let goalID = UUID(uuidString: pack.goalIDString) {
                return [.projectRelic(goalID: goalID, goalTitle: pack.goalTitle)]
            }
            return pack.resultIDs.compactMap(CollectibleDefinition.definition)
        }

        let definitions: [CollectibleDefinition]
        if pack.kind == .finalGift, let goalID = UUID(uuidString: pack.goalIDString) {
            definitions = [.projectRelic(goalID: goalID, goalTitle: pack.goalTitle)]
        } else {
            let rarity = drawCollectibleRarity(for: pack.rarity)
            let candidates = CollectibleDefinition.catalog.filter { $0.rarity == rarity }
            definitions = candidates.randomElement().map { [$0] } ?? []
        }
        pack.resultIDs = definitions.map(\.id)
        pack.openedAt = now
        for definition in definitions {
            context.insert(CollectedCard(
                collectibleID: definition.id,
                acquiredAt: now,
                packSourceKey: pack.sourceKey,
                sourceTitle: pack.sourceTitle,
                goalTitle: pack.goalTitle
            ))
        }
        try? context.save()
        return definitions
    }

    static func deleteRewards(for goal: Goal, context: ModelContext) {
        let goalID = goal.id.uuidString
        let packs = (try? context.fetch(FetchDescriptor<RewardPack>())) ?? []
        let relatedPacks = packs.filter { $0.goalIDString == goalID || $0.sourceKey.contains(goalID) }
        let relatedKeys = Set(relatedPacks.map(\.sourceKey))
        let cards = (try? context.fetch(FetchDescriptor<CollectedCard>())) ?? []
        for card in cards where relatedKeys.contains(card.packSourceKey) || card.packSourceKey.contains(goalID) {
            context.delete(card)
        }
        for pack in relatedPacks { context.delete(pack) }
        try? context.save()
    }

    private static func isOrphanedSourceKey(_ sourceKey: String, validGoalIDs: Set<String>) -> Bool {
        let parts = sourceKey.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count >= 2, UUID(uuidString: String(parts[1])) != nil else { return false }
        return !validGoalIDs.contains(String(parts[1]))
    }

    private static func projectMonthIntervals(goal: Goal, calendar: Calendar) -> [DateInterval] {
        let start = calendar.startOfDay(for: min(goal.startDate, goal.dueDate))
        let finalDay = calendar.startOfDay(for: max(goal.startDate, goal.dueDate))
        let projectEnd = calendar.date(byAdding: .day, value: 1, to: finalDay) ?? finalDay
        var cursor = calendar.dateInterval(of: .month, for: start)?.start ?? start
        var result: [DateInterval] = []

        while cursor < projectEnd, result.count < 240 {
            let next = calendar.date(byAdding: .month, value: 1, to: cursor) ?? projectEnd
            let sliceStart = max(cursor, start)
            let sliceEnd = min(next, projectEnd)
            if sliceEnd > sliceStart { result.append(DateInterval(start: sliceStart, end: sliceEnd)) }
            cursor = next
        }
        return result
    }

    private static func milestoneProgress(index: Int, count: Int) -> Double {
        guard count > 1 else { return 1 }
        return Double(index) / Double(count - 1)
    }

    static func packRarityWeights(progress: Double) -> [CollectibleRarity: Double] {
        switch min(max(progress, 0), 1) {
        case ..<0.34:
            return [.white: 38, .green: 31, .blue: 18, .purple: 8, .yellow: 4, .red: 1]
        case ..<0.67:
            return [.white: 9, .green: 15, .blue: 22, .purple: 27, .yellow: 22, .red: 5]
        default:
            return [.white: 3, .green: 7, .blue: 14, .purple: 24, .yellow: 31, .red: 21]
        }
    }

    static func dailyPackRarityWeights(progress: Double) -> [CollectibleRarity: Double] {
        let p = min(max(progress, 0), 1)
        return [
            .white: 58 - 23 * p,
            .green: 28 + 3 * p,
            .blue: 10 + 9 * p,
            .purple: 3 + 7 * p,
            .yellow: 0.8 + 3.2 * p,
            .red: 0.2 + 0.8 * p
        ]
    }

    private static func drawPackRarity(progress: Double) -> CollectibleRarity {
        weightedRarity(weights: packRarityWeights(progress: progress))
    }

    private static func drawDailyPackRarity(progress: Double) -> CollectibleRarity {
        weightedRarity(weights: dailyPackRarityWeights(progress: progress))
    }

    private static func drawCollectibleRarity(for packRarity: CollectibleRarity) -> CollectibleRarity {
        var weights: [CollectibleRarity: Double] = [:]
        for rarity in CollectibleRarity.allCases where rarity >= packRarity {
            let distance = rarity.rank - packRarity.rank
            weights[rarity] = pow(0.24, Double(distance))
        }
        return weightedRarity(weights: weights)
    }

    private static func weightedRarity(weights: [CollectibleRarity: Double]) -> CollectibleRarity {
        let candidates = CollectibleRarity.allCases
        let total = candidates.reduce(0) { $0 + (weights[$1] ?? 0) }
        var roll = Double.random(in: 0..<max(total, 0.001))
        for rarity in candidates {
            roll -= weights[rarity] ?? 0
            if roll < 0 { return rarity }
        }
        return candidates.last ?? .white
    }
}
