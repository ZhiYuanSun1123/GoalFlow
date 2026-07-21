import SwiftUI
import SwiftData

struct CollectionView: View {
    @Environment(\.modelContext) private var context
    @Query private var packs: [RewardPack]
    @Query private var collectedCards: [CollectedCard]
    @Query private var goals: [Goal]
    @Binding var packToOpen: RewardPack?
    @State private var selectedRarity: CollectibleRarity?
    @State private var selectedCollectible: CollectibleDefinition?
    @State private var showingRewardHistory = false

    private var unopenedPacks: [RewardPack] {
        packs.filter { $0.openedAt == nil }.sorted { $0.awardedAt > $1.awardedAt }
    }

    private var ownedCounts: [String: Int] {
        Dictionary(grouping: collectedCards, by: \.collectibleID).mapValues(\.count)
    }

    private var rewardHistory: [RewardPack] {
        packs.sorted { $0.awardedAt > $1.awardedAt }
    }

    private var visibleCatalog: [CollectibleDefinition] {
        CollectibleDefinition.catalog
            .filter { selectedRarity == nil || $0.rarity == selectedRarity }
            .sorted { lhs, rhs in
                if lhs.isProjectExclusive != rhs.isProjectExclusive { return lhs.isProjectExclusive }
                if lhs.rarity != rhs.rarity { return lhs.rarity > rhs.rarity }
                return lhs.name < rhs.name
            }
    }

    private var projectRelics: [CollectibleDefinition] {
        goals
            .sorted { $0.startDate < $1.startDate }
            .map { .projectRelic(goalID: $0.id, goalTitle: $0.title) }
    }

    private var collectedDefinitionCount: Int {
        Set(collectedCards.map(\.collectibleID)).filter { id in
            CollectibleDefinition.catalog.contains { $0.id == id }
        }.count
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                header
                unopenedSection
                rewardHistorySection
                projectRelicSection
                catalogHeader
                rarityLegend
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 175, maximum: 230), spacing: 16)], spacing: 16) {
                    ForEach(visibleCatalog) { definition in
                        Button { selectedCollectible = definition } label: {
                            CollectibleCatalogCard(
                                definition: definition,
                                count: ownedCounts[definition.id, default: 0]
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(28)
        }
        .navigationTitle("收藏图鉴")
        .task { RewardEngine.synchronize(context: context) }
        .sheet(isPresented: $showingRewardHistory) {
            RewardHistoryView(packs: rewardHistory)
        }
        .sheet(item: $selectedCollectible) { definition in
            CollectibleDetailView(
                definition: definition,
                acquisitions: collectedCards
                    .filter { $0.collectibleID == definition.id }
                    .sorted { $0.acquiredAt > $1.acquiredAt }
            )
        }
    }

    private var header: some View {
        HStack(spacing: 18) {
            Image(systemName: "sparkles.rectangle.stack.fill")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(.purple)
                .frame(width: 72, height: 72)
                .background(.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            VStack(alignment: .leading, spacing: 5) {
                Text("里程碑收藏")
                    .font(.largeTitle.bold())
                Text("完成每日任务和项目里程碑会获得单件卡包；完成整个目标会解锁它唯一对应的目标遗珍。")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text("\(collectedDefinitionCount) / \(CollectibleDefinition.catalog.count)")
                    .font(.title2.bold().monospacedDigit())
                Text("图鉴已解锁")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .glassCard()
    }

    private var unopenedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("待开启", systemImage: "shippingbox.fill")
                    .font(.title2.bold())
                Text("\(unopenedPacks.count)")
                    .font(.caption.bold().monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.secondary.opacity(0.15), in: Capsule())
            }

            if unopenedPacks.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                    Text("暂时没有未开启卡包。完成新的里程碑后再来看看。")
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(18)
                .glassCard()
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 14) {
                        ForEach(unopenedPacks) { pack in
                            Button { packToOpen = pack } label: {
                                RewardPackCard(pack: pack)
                            }
                            .buttonStyle(.plain)
                            .help("打开 \(pack.displayTitle)")
                        }
                    }
                    .padding(.vertical, 8)
                }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, 2, for: .scrollContent)
            }
        }
    }

    private var rewardHistorySection: some View {
        Button { showingRewardHistory = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.title2)
                    .foregroundStyle(.blue)
                    .frame(width: 42, height: 42)
                    .background(.blue.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text("奖励记录").font(.headline)
                    Text("查看每个卡包与目标遗珍的获得原因、时间和结果")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(rewardHistory.count) 条")
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(16)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 18).stroke(Color(nsColor: .separatorColor).opacity(0.55)) }
        }
        .buttonStyle(.plain)
    }

    private var projectRelicSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("目标遗珍").font(.title2.bold())
                    Text("每个目标对应一件独立遗珍；完成整个目标后解锁，无法从卡包获得。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(projectRelics.filter { ownedCounts[$0.id, default: 0] > 0 }.count) / \(projectRelics.count)")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(Color(hex: "FF2D8D"))
            }
            if projectRelics.isEmpty {
                ContentUnavailableView("暂无目标遗珍", systemImage: "seal", description: Text("添加目标后，这里会立即增加一件待解锁遗珍。"))
                    .frame(maxWidth: .infinity, minHeight: 170)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 20))
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210, maximum: 270), spacing: 16)], spacing: 16) {
                    ForEach(projectRelics) { definition in
                        Button { selectedCollectible = definition } label: {
                            CollectibleCatalogCard(
                                definition: definition,
                                count: ownedCounts[definition.id, default: 0]
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(18)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(hex: "FF2D8D").opacity(0.035))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(hex: "FF2D8D").opacity(0.24))
        }
    }

    private var catalogHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("收藏图鉴")
                    .font(.title2.bold())
                Text("未解锁藏品以剪影显示；重复藏品会累计数量。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Picker("稀有度", selection: $selectedRarity) {
                Text("全部稀有度").tag(Optional<CollectibleRarity>.none)
                ForEach(CollectibleRarity.allCases) { rarity in
                    Text("\(rarity.title) · \(rarityName(rarity))").tag(Optional(rarity))
                }
            }
            .frame(width: 170)
        }
    }

    private var rarityLegend: some View {
        HStack(spacing: 10) {
            ForEach(CollectibleRarity.allCases) { rarity in
                Button {
                    selectedRarity = selectedRarity == rarity ? nil : rarity
                } label: {
                    HStack(spacing: 6) {
                        Circle().fill(Color(hex: rarity.colorHex)).frame(width: 9, height: 9)
                        Text("\(rarityName(rarity)) · \(rarity.title)")
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Color(hex: rarity.colorHex).opacity(selectedRarity == rarity ? 0.2 : 0.08),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    private func rarityName(_ rarity: CollectibleRarity) -> String {
        switch rarity {
        case .white: "白"
        case .green: "绿"
        case .blue: "蓝"
        case .purple: "紫"
        case .yellow: "黄"
        case .red: "红"
        }
    }
}

private struct RewardPackCard: View {
    let pack: RewardPack

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color(hex: pack.rarity.colorHex).opacity(0.16))
                Image(systemName: pack.kind.symbol)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(Color(hex: pack.rarity.colorHex))
            }
            .frame(width: 64, height: 72)

            VStack(alignment: .leading, spacing: 5) {
                Text(pack.displayTitle).font(.headline)
                Text(pack.sourceTitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Text(pack.goalTitle).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                Text("获得于 \(pack.awardedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Label(rarityRangeLabel, systemImage: "sparkles")
                    .font(.caption2.bold())
                    .foregroundStyle(Color(hex: pack.rarity.colorHex))
            }
            Spacer(minLength: 6)
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .padding(15)
        .frame(width: 340, height: 132)
        .foregroundStyle(.primary)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(hex: pack.rarity.colorHex).opacity(0.055))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color(hex: pack.rarity.colorHex).opacity(0.55), lineWidth: 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var rarityRangeLabel: String {
        "仅含 1 件 · 至少为\(pack.rarity.title)品质"
    }
}

private struct CollectibleCatalogCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let definition: CollectibleDefinition
    let count: Int
    @State private var isHovering = false
    private var isOwned: Bool { count > 0 }
    private var rarityColor: Color { Color(hex: definition.displayColorHex) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(definition.tierTitle)
                    .font(.caption.bold())
                    .foregroundStyle(rarityColor)
                Spacer()
                if isOwned {
                    Text("×\(count)")
                        .font(.caption.bold().monospacedDigit())
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(rarityColor.opacity(0.14), in: Capsule())
                } else {
                    Image(systemName: "lock.fill").foregroundStyle(.tertiary)
                }
            }
            Image(systemName: isOwned ? definition.symbol : "questionmark")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(isOwned ? rarityColor : Color.secondary.opacity(0.35))
                .frame(maxWidth: .infinity, minHeight: 58)
            VStack(alignment: .leading, spacing: 3) {
                Text(isOwned ? definition.name : "尚未收集")
                    .font(.headline)
                Text(isOwned ? definition.subtitle : (definition.isProjectExclusive ? "完成对应目标后解锁" : "开启卡包发现这件藏品"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 190, alignment: .topLeading)
        .background(rarityColor.opacity(isOwned ? 0.07 : 0.025), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(rarityColor.opacity(isOwned ? 0.55 : 0.18), lineWidth: isOwned ? 1.5 : 1)
        }
        .shadow(color: rarityColor.opacity(isHovering ? 0.22 : 0), radius: 14, y: 7)
        .scaleEffect(isHovering ? 1.025 : 1)
        .offset(y: isHovering ? -4 : 0)
        .animation(reduceMotion ? .easeInOut(duration: 0.12) : .spring(duration: 0.28, bounce: 0.18), value: isHovering)
        .onHover { isHovering = $0 }
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct RewardHistoryView: View {
    @Environment(\.dismiss) private var dismiss
    let packs: [RewardPack]

    var body: some View {
        NavigationStack {
            Group {
                if packs.isEmpty {
                    ContentUnavailableView("暂无奖励记录", systemImage: "clock.arrow.circlepath")
                } else {
                    List(packs) { pack in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: pack.kind.symbol)
                                .font(.title2)
                                .foregroundStyle(Color(hex: pack.rarity.colorHex))
                                .frame(width: 40, height: 40)
                                .background(Color(hex: pack.rarity.colorHex).opacity(0.11), in: RoundedRectangle(cornerRadius: 11))
                            VStack(alignment: .leading, spacing: 5) {
                                Text(pack.displayTitle).font(.headline)
                                Text(pack.sourceTitle).font(.subheadline)
                                Label(pack.goalTitle, systemImage: "target")
                                Label("获得于 \(pack.awardedAt.formatted(date: .abbreviated, time: .shortened))", systemImage: "calendar")
                                if let openedAt = pack.openedAt {
                                    Label("开启于 \(openedAt.formatted(date: .abbreviated, time: .shortened))", systemImage: "sparkles")
                                    if !resultNames(for: pack).isEmpty {
                                        Text("获得：\(resultNames(for: pack).joined(separator: "、"))")
                                            .fontWeight(.semibold)
                                            .foregroundStyle(Color(hex: pack.rarity.colorHex))
                                    }
                                } else {
                                    Label("尚未开启", systemImage: "shippingbox")
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            Spacer()
                        }
                        .padding(.vertical, 7)
                    }
                }
            }
            .navigationTitle("奖励记录")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .frame(minWidth: 680, minHeight: 560)
    }

    private func resultNames(for pack: RewardPack) -> [String] {
        if pack.kind == .finalGift, let id = UUID(uuidString: pack.goalIDString) {
            return [CollectibleDefinition.projectRelic(goalID: id, goalTitle: pack.goalTitle).name]
        }
        return pack.resultIDs.compactMap { CollectibleDefinition.definition(id: $0)?.name }
    }
}

private struct CollectibleDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let definition: CollectibleDefinition
    let acquisitions: [CollectedCard]
    private var color: Color { Color(hex: definition.displayColorHex) }
    private var isOwned: Bool { !acquisitions.isEmpty }
    private let spotlightCenter = UnitPoint(x: 0.5, y: 0.275)

    var body: some View {
        ZStack {
            Color(red: 0.015, green: 0.018, blue: 0.025)
                .ignoresSafeArea()

            RadialGradient(
                colors: [
                    color.opacity(isOwned ? 0.62 : 0.2),
                    color.opacity(isOwned ? 0.2 : 0.07),
                    .clear
                ],
                center: spotlightCenter,
                startRadius: 12,
                endRadius: 330
            )
            .ignoresSafeArea()

            Ellipse()
                .fill(color.opacity(isOwned ? 0.22 : 0.07))
                .frame(width: 440, height: 150)
                .blur(radius: 42)
                .offset(y: -162)

            RadialGradient(
                colors: [.clear, .black.opacity(0.88)],
                center: spotlightCenter,
                startRadius: 230,
                endRadius: 520
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                HStack {
                    Label(definition.tierTitle, systemImage: definition.isProjectExclusive ? "seal.fill" : "sparkles")
                        .font(.caption.bold())
                        .foregroundStyle(color)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(color.opacity(0.14), in: Capsule())
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .font(.title2)
                        .foregroundStyle(.white.opacity(0.65))
                }

                ZStack {
                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .stroke(color.opacity(isOwned ? 0.42 - Double(index) * 0.1 : 0.12), lineWidth: 2)
                            .frame(width: CGFloat(150 + index * 44), height: CGFloat(150 + index * 44))
                    }
                    Circle()
                        .fill(color.opacity(isOwned ? 0.18 : 0.06))
                        .frame(width: 146, height: 146)
                        .blur(radius: 5)
                    Image(systemName: isOwned ? definition.symbol : "lock.fill")
                        .font(.system(size: 74, weight: .semibold))
                        .foregroundStyle(isOwned ? color : Color.white.opacity(0.3))
                        .shadow(color: isOwned ? color.opacity(0.9) : .clear, radius: 28)
                }
                .frame(height: 244)

                VStack(spacing: 7) {
                    Text(isOwned ? definition.name : "尚未解锁")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(isOwned ? definition.subtitle : (definition.isProjectExclusive ? "完成对应目标后，这件专属遗珍会自动点亮。" : "从卡包中获得后，即可点亮这件收藏品。"))
                        .foregroundStyle(.white.opacity(0.62))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 480)
                }

                acquisitionPanel

                Button("完成") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .tint(color)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(28)
        }
        .frame(width: 680, height: 720)
    }

    @ViewBuilder
    private var acquisitionPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("获得记录", systemImage: "clock.arrow.circlepath")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                if isOwned {
                    Text("共 \(acquisitions.count) 次")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            if acquisitions.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "lock").foregroundStyle(color)
                    Text("暂无获得记录").foregroundStyle(.white.opacity(0.5))
                    Spacer()
                }
                .frame(height: 54)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(acquisitions) { acquisition in
                            HStack(spacing: 12) {
                                Image(systemName: "sparkles")
                                    .foregroundStyle(color)
                                    .frame(width: 30)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(acquisition.sourceTitle.isEmpty ? "收入收藏图鉴" : acquisition.sourceTitle)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.white)
                                    Text("\(acquisition.goalTitle) · \(acquisition.acquiredAt.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.5))
                                }
                                Spacer()
                            }
                            .padding(10)
                            .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                .frame(maxHeight: 132)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(color.opacity(0.28))
        }
    }
}

struct PackOpeningView: View {
    private enum Stage { case sealed, opening, revealed }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let pack: RewardPack
    @State private var stage = Stage.sealed
    @State private var results: [CollectibleDefinition] = []
    @State private var visibleCount = 0
    @State private var flashOn = false
    @State private var revealProgress = 0.0
    @State private var openingRewardRarity: CollectibleRarity?

    private var activeRarity: CollectibleRarity {
        switch stage {
        case .sealed:
            pack.rarity
        case .opening:
            CollectibleRarity.revealRarity(
                from: pack.rarity,
                to: openingRewardRarity ?? pack.rarity,
                progress: revealProgress
            )
        case .revealed:
            results.first?.rarity ?? pack.rarity
        }
    }
    private var activeColor: Color {
        guard stage == .opening, let rewardRarity = openingRewardRarity else {
            return Color(hex: activeRarity.colorHex)
        }
        return revealColor(from: pack.rarity, to: rewardRarity, progress: revealProgress)
    }
    private var breathAmplitude: Double {
        guard stage == .opening else { return 0 }
        return 0.045 + revealProgress * 0.095
    }
    private var flashOverlayOpacity: Double {
        guard stage == .opening else { return 0.04 }
        return flashOn ? 0.03 + breathAmplitude : max(0.02, 0.03 - breathAmplitude * 0.08)
    }
    private var ringOpacity: Double {
        flashOn ? 0.63 + breathAmplitude : 0.63 - breathAmplitude * 0.55
    }
    private var symbolOpacity: Double {
        flashOn ? 0.92 + breathAmplitude * 0.12 : 0.92 - breathAmplitude * 0.08
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.black.opacity(0.92), activeColor.opacity(0.34), Color.black.opacity(0.96)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            activeColor
                .opacity(flashOverlayOpacity)
                .ignoresSafeArea()

            VStack(spacing: 24) {
                switch stage {
                case .sealed: sealedContent
                case .opening: openingContent
                case .revealed: revealedContent
                }
            }
            .padding(36)
        }
        .frame(minWidth: 760, minHeight: 610)
        .interactiveDismissDisabled(stage == .opening)
    }

    private var sealedContent: some View {
        VStack(spacing: 22) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Color(hex: pack.rarity.colorHex).opacity(0.18))
                    .frame(width: 250, height: 250)
                    .blur(radius: 2)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.black.opacity(0.28), .black.opacity(0.12), .black.opacity(0.02), .clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: 105
                        )
                    )
                    .frame(width: 210, height: 210)
                Image(systemName: pack.kind.symbol)
                    .font(.system(size: 108, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92), Color(hex: pack.rarity.colorHex).opacity(0.78))
                    .shadow(color: Color(hex: pack.rarity.colorHex).opacity(0.52), radius: 18)
                    .shadow(color: .black.opacity(0.42), radius: 3, y: 2)
            }
            Text(pack.displayTitle).font(.largeTitle.bold()).foregroundStyle(.white)
            VStack(spacing: 5) {
                Text(pack.sourceTitle).font(.headline).foregroundStyle(.white.opacity(0.9))
                Text(pack.goalTitle).foregroundStyle(.white.opacity(0.58))
                Text("获得于 \(pack.awardedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.58))
                Text("\(pack.rarity.title)卡包 · 藏品品质不会低于\(pack.rarity.title)")
                    .font(.caption.bold())
                    .foregroundStyle(Color(hex: pack.rarity.colorHex))
                Text("本卡包只包含 1 件藏品").font(.caption).foregroundStyle(.white.opacity(0.58))
            }
            HStack(spacing: 12) {
                Button("稍后开启") { dismiss() }
                    .buttonStyle(.bordered)
                Button("开启卡包") { openPack() }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(hex: pack.rarity.colorHex))
                    .keyboardShortcut(.defaultAction)
            }
            Spacer()
        }
    }

    private var openingContent: some View {
        VStack(spacing: 28) {
            Spacer()
            ZStack {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .stroke(activeColor.opacity(0.75 - Double(index) * 0.2), lineWidth: 3)
                        .frame(width: CGFloat(180 + index * 70), height: CGFloat(180 + index * 70))
                        .opacity(max(0.25, ringOpacity - Double(index) * 0.08))
                }
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.black.opacity(0.26), .black.opacity(0.11), .black.opacity(0.02), .clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: 102
                        )
                    )
                    .frame(width: 204, height: 204)
                Image(systemName: pack.kind.symbol)
                    .font(.system(size: 94, weight: .bold))
                    .foregroundStyle(.white.opacity(0.94))
                    .opacity(symbolOpacity)
                    .shadow(
                        color: activeColor.opacity(0.55),
                        radius: flashOn ? 15 + breathAmplitude * 45 : 14
                    )
                    .shadow(color: .black.opacity(0.48), radius: 3, y: 2)
            }
            Text("正在开启…").font(.title2.bold()).foregroundStyle(.white)
            Spacer()
        }
    }

    private var revealedContent: some View {
        VStack(spacing: 20) {
            VStack(spacing: 5) {
                Text("获得新藏品").font(.largeTitle.bold()).foregroundStyle(.white)
                Text("\(activeRarity.title)品质 · \(pack.displayTitle)")
                    .foregroundStyle(activeColor)
            }
            ZStack {
                ForEach(Array(results.enumerated()), id: \.offset) { index, definition in
                    RevealedCollectibleCard(definition: definition)
                        .frame(width: 270)
                        .opacity(index < visibleCount ? 1 : 0)
                        .rotation3DEffect(.degrees(index < visibleCount ? 0 : 90), axis: (x: 0, y: 1, z: 0))
                        .scaleEffect(index < visibleCount ? 1 : 0.82)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            Button("收入图鉴") { dismiss() }
                .buttonStyle(.borderedProminent)
                .tint(activeColor)
                .keyboardShortcut(.defaultAction)
        }
    }

    private func openPack() {
        results = RewardEngine.open(pack, context: context)
        let rewardRarity = results.first?.rarity ?? pack.rarity
        openingRewardRarity = rewardRarity
        revealProgress = 0
        withAnimation(.easeInOut(duration: reduceMotion ? 0.15 : 0.3)) {
            stage = .opening
        }
        Task { @MainActor in
            if reduceMotion {
                try? await Task.sleep(for: .milliseconds(160))
            } else {
                let totalDuration = rewardRarity.revealDurationMilliseconds
                let flashStepCount = rewardRarity.revealFlashCount * 2
                let flashStepDuration = Double(totalDuration) / Double(flashStepCount)
                let frameDuration = 16
                var elapsed = 0
                var previousFlashStep = -1

                while elapsed < totalDuration {
                    revealProgress = Double(elapsed) / Double(totalDuration)
                    let flashStep = min(Int(Double(elapsed) / flashStepDuration), flashStepCount - 1)
                    if flashStep != previousFlashStep {
                        previousFlashStep = flashStep
                        withAnimation(.easeInOut(duration: flashStepDuration / 1_000)) {
                            flashOn = flashStep.isMultiple(of: 2)
                        }
                    }
                    try? await Task.sleep(for: .milliseconds(frameDuration))
                    elapsed += frameDuration
                }
                revealProgress = 1
                flashOn = false
            }
            withAnimation(.easeOut(duration: 0.25)) { stage = .revealed }
            for index in results.indices {
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(220)) }
                withAnimation(reduceMotion ? nil : .spring(duration: 0.48, bounce: 0.25)) {
                    visibleCount = index + 1
                }
            }
        }
    }

    private func revealColor(
        from packRarity: CollectibleRarity,
        to rewardRarity: CollectibleRarity,
        progress: Double
    ) -> Color {
        let startRank = packRarity.rank
        let endRank = max(startRank, rewardRarity.rank)
        let rankSpan = endRank - startRank
        guard rankSpan > 0 else { return Color(hex: packRarity.colorHex) }

        let clampedProgress = min(max(progress, 0), 1)
        let scaledRank = Double(startRank) + clampedProgress * Double(rankSpan)
        let lowerRank = min(Int(scaledRank.rounded(.down)), endRank)
        let upperRank = min(lowerRank + 1, endRank)
        let localProgress = scaledRank - Double(lowerRank)
        let lowerColor = CollectibleRarity.allCases[lowerRank].rgb
        let upperColor = CollectibleRarity.allCases[upperRank].rgb

        return Color(
            red: lowerColor.red + (upperColor.red - lowerColor.red) * localProgress,
            green: lowerColor.green + (upperColor.green - lowerColor.green) * localProgress,
            blue: lowerColor.blue + (upperColor.blue - lowerColor.blue) * localProgress
        )
    }
}

private struct RevealedCollectibleCard: View {
    let definition: CollectibleDefinition
    private var color: Color { Color(hex: definition.displayColorHex) }

    var body: some View {
        VStack(spacing: 12) {
            Text(definition.tierTitle)
                .font(.caption.bold())
                .foregroundStyle(color)
            Image(systemName: definition.symbol)
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(color)
                .shadow(color: color.opacity(0.75), radius: 15)
                .frame(height: 62)
            Text(definition.name).font(.headline).foregroundStyle(.white)
            Text(definition.subtitle)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 210)
        .background(.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(color.opacity(0.85), lineWidth: 2)
        }
    }
}
