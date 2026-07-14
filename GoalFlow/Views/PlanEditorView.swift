import SwiftUI
import SwiftData
import AppKit

private enum GoalCreationMode: String, CaseIterable, Identifiable {
    case manual = "新建目标"
    case code = "代码导入"

    var id: String { rawValue }
}

struct GoalCreationHubView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var mode = GoalCreationMode.manual
    @State private var title = ""
    @State private var details = ""
    @State private var symbol = "target"
    @State private var startDate = Calendar.current.startOfDay(for: .now)
    @State private var dueDate = Calendar.current.date(byAdding: .month, value: 1, to: .now) ?? .now
    @State private var rangeMode = GoalRangeMode.weeks
    @State private var totalWeeks = 8
    @State private var priority = GoalPriority.normal
    @State private var color = "007AFF"
    @State private var source = GoalPlanLanguage.sample
    @State private var draft: GoalPlanDraft?
    @State private var errorMessage: String?
    private let colors = ["007AFF", "34C759", "FF9500", "AF52DE", "FF3B30"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("创建方式", selection: $mode) {
                    ForEach(GoalCreationMode.allCases) { item in Text(item.rawValue).tag(item) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 360)
                .padding(16)

                Divider()

                if mode == .manual { manualForm } else { codeWorkspace }
            }
            .navigationTitle("添加目标")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                if mode == .code {
                    ToolbarItem { Button("检查代码") { validate() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(mode == .manual ? "创建" : "导入") { complete() }
                        .disabled(mode == .manual ? title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty : draft == nil)
                }
            }
            .onAppear { validate() }
        }
    }

    private var manualForm: some View {
        Form {
            Section("基本信息") {
                TextField("目标名称", text: $title)
                TextField("说明", text: $details, axis: .vertical)
                TextField("SF Symbol", text: $symbol)
                DatePicker("开始日期（必填）", selection: $startDate, displayedComponents: .date)
                Picker("项目范围", selection: $rangeMode) {
                    ForEach(GoalRangeMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if rangeMode == .weeks {
                    Stepper("项目总周数：\(totalWeeks) 周", value: $totalWeeks, in: 1...260)
                    LabeledContent("自动截止日期", value: calculatedDueDate.formatted(date: .abbreviated, time: .omitted))
                } else {
                    DatePicker("截止日期", selection: $dueDate, in: startDate..., displayedComponents: .date)
                    LabeledContent("自动计算周数", value: "\(calculatedWeekCount) 周")
                }
                Picker("优先级", selection: $priority) {
                    ForEach(GoalPriority.allCases) { Text($0.title).tag($0) }
                }
            }
            Section("强调色") {
                HStack(spacing: 12) {
                    ForEach(colors, id: \.self) { item in
                        Button { color = item } label: {
                            Circle().fill(Color(hex: item)).frame(width: 26, height: 26)
                                .overlay { if color == item { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white) } }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 920, height: 560)
        .onChange(of: startDate) { _, newValue in
            if dueDate < newValue { dueDate = newValue }
        }
    }

    private var codeWorkspace: some View {
        GoalPlanCodeWorkspace(source: $source, draft: draft, errorMessage: errorMessage, previewTitle: "导入预览")
            .onChange(of: source) { _, _ in validate() }
    }

    private func complete() {
        if mode == .manual { createGoal() } else { importPlan() }
    }

    private func createGoal() {
        let finalDueDate = rangeMode == .weeks ? calculatedDueDate : dueDate
        let goal = Goal(title: title, details: details, symbol: symbol, colorHex: color, startDate: startDate, dueDate: finalDueDate, priority: priority, rangeMode: rangeMode, requestedWeekCount: rangeMode == .weeks ? totalWeeks : 0)
        let phase = GoalPhase(title: "未分类", dueDate: finalDueDate)
        phase.goal = goal
        goal.phases = [phase]
        context.insert(goal)
        try? context.save()
        WidgetRefresh.reload(context: context)
        dismiss()
    }

    private var calculatedDueDate: Date {
        ProgressEngine.projectEndDate(startingAt: startDate, projectWeekCount: totalWeeks)
    }

    private var calculatedWeekCount: Int {
        ProgressEngine.projectWeekIntervals(start: startDate, end: max(startDate, dueDate)).count
    }

    private func validate() {
        do { draft = try GoalPlanLanguage.parse(source); errorMessage = nil }
        catch let diagnostic as GoalPlanDiagnostic { draft = nil; errorMessage = "第 \(diagnostic.line) 行：\(diagnostic.message)" }
        catch { draft = nil; errorMessage = error.localizedDescription }
    }

    private func importPlan() {
        guard let draft else { return }
        _ = GoalPlanLanguage.importDraft(draft, into: context)
        dismiss()
    }
}

struct PlanReviewView: View {
    @Environment(\.dismiss) private var dismiss
    let goal: Goal
    @State private var source = ""
    @State private var draft: GoalPlanDraft?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            GoalPlanCodeWorkspace(source: $source, draft: draft, errorMessage: errorMessage, previewTitle: "审查结果")
                .navigationTitle("审查目标代码")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } }
                    ToolbarItem { Button("检查代码") { validate() } }
                    ToolbarItem { Button("复制代码") { copyText() } }
                }
                .onAppear {
                    source = GoalPlanLanguage.export(goal)
                    validate()
                }
                .onChange(of: source) { _, _ in validate() }
        }
    }

    private func validate() {
        do { draft = try GoalPlanLanguage.parse(source); errorMessage = nil }
        catch let diagnostic as GoalPlanDiagnostic { draft = nil; errorMessage = "第 \(diagnostic.line) 行：\(diagnostic.message)" }
        catch { draft = nil; errorMessage = error.localizedDescription }
    }

    private func copyText() {
        NSPasteboard.general.clearContents()
        _ = NSPasteboard.general.setString(source, forType: .string)
    }
}

private struct GoalPlanCodeWorkspace: View {
    @Binding var source: String
    let draft: GoalPlanDraft?
    let errorMessage: String?
    let previewTitle: String

    var body: some View {
        HStack(spacing: 0) {
            CodeTextEditor(text: $source)
                .frame(width: 560)
            Divider()
            previewPane
        }
        .frame(width: 920, height: 560)
    }

    @ViewBuilder
    private var previewPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(previewTitle).font(.title2.bold())
                if let draft {
                    Label("代码检查通过", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                    Label(draft.title, systemImage: draft.symbol).font(.headline)
                    Text("\(draft.phases.count) 个阶段 · \(taskCount(in: draft)) 项每日任务")
                    Text(draft.start.formatted(date: .abbreviated, time: .omitted) + " – " + draft.due.formatted(date: .abbreviated, time: .omitted))
                        .foregroundStyle(.secondary)
                    if !draft.weekPlans.isEmpty {
                        Divider()
                        Text("周总任务").font(.subheadline.bold())
                        ForEach(draft.weekPlans.sorted(by: { $0.weekNumber < $1.weekNumber }), id: \.weekNumber) { plan in
                            LabeledContent("第 \(plan.weekNumber) 周", value: plan.title)
                                .font(.caption)
                        }
                    }
                    Divider()
                    ForEach(draft.phases.indices, id: \.self) { index in
                        let phase = draft.phases[index]
                        VStack(alignment: .leading) {
                            Text(phase.title).bold()
                            Text("\(phase.tasks.count) 项任务").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } else if let errorMessage {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(errorMessage)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ContentUnavailableView("等待检查", systemImage: "doc.text.magnifyingglass")
                }
                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: 520, alignment: .topLeading)
        }
        .frame(width: 359, alignment: .topLeading)
    }

    private func taskCount(in draft: GoalPlanDraft) -> Int {
        draft.phases.reduce(0) { $0 + $1.tasks.count }
    }
}

private struct CodeTextEditor: NSViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.string = text
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isHorizontallyResizable = true
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = false
        textView.textContainerInset = NSSize(width: 14, height: 14)
        textView.font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        textView.textColor = .labelColor
        textView.drawsBackground = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView, textView.string != text else { return }
        let selection = textView.selectedRange()
        textView.string = text
        textView.setSelectedRange(NSRange(location: min(selection.location, text.utf16.count), length: 0))
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        @Binding private var text: String

        init(text: Binding<String>) { _text = text }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            text = textView.string
        }
    }
}

struct ExportPlanView: View {
    @Environment(\.dismiss) private var dismiss
    let goal: Goal
    @State private var text = ""

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .font(.system(.body, design: .monospaced))
                .padding()
                .frame(width: 720, height: 520)
                .navigationTitle("导出 GoalPlan")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } }
                    ToolbarItem { Button("复制") { copyText() } }
                }
                .onAppear { text = GoalPlanLanguage.export(goal) }
        }
    }

    private func copyText() {
        NSPasteboard.general.clearContents()
        _ = NSPasteboard.general.setString(text, forType: .string)
    }
}

struct SettingsView: View {
    @AppStorage("weekStartsMonday") private var weekStartsMonday = true
    @AppStorage("showCompletionAnimation") private var showCompletionAnimation = true
    var body: some View {
        Form {
            Toggle("星期一作为一周开始", isOn: $weekStartsMonday)
            Toggle("显示完成动画", isOn: $showCompletionAnimation)
            LabeledContent("数据共享", value: "App Group")
            LabeledContent("计划语言", value: "GoalPlan Language 1.1")
        }
        .formStyle(.grouped).padding().frame(width: 480, height: 260)
    }
}
