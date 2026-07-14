# GoalFlow

GoalFlow 是一款通过AI生成的使用 SwiftUI、SwiftData、Swift Charts、WidgetKit 和 App Intents 构建的 macOS 目标计划应用。

## 运行

1. 用 Xcode 26 或更高版本打开 `GoalFlow.xcodeproj`。
2. 在 Signing & Capabilities 中为主应用和 Widget 选择同一个、支持 App Groups 的 Apple Developer Program 团队。
3. 确认两个 target 的 App Groups capability 都勾选同一个 `group.com.codex.GoalFlow`；若该标识已被占用，请在两个 target 中同时替换为你账号下注册的同一标识。
4. 在 Xcode 顶部运行目标中选择带应用图标的 `GoalFlow` scheme 并运行。不要选择 `GoalFlowWidget`；后者会打开 WidgetKit 的时间线调试器，而不是主应用。

工程默认包含演示目标。点击工具栏“＋”，可在弹窗顶部切换“新建目标”与“代码导入”；进入目标详情后，使用“文档＋放大镜”按钮审查当前 GoalPlan 代码。

工具栏加号会跟随当前页面变化：只有“全部目标”用于添加目标；“今天”“本周”“即将到来”分别添加对应范围的任务。添加任务时必须先选择“加入目标”，任务编辑页也会再次显示所属目标。任务列表统一显示“目标：名称”；“已逾期”页面集中展示逾期任务并按目标分组，整周任务只有在该周结束后仍未完成才会判定为逾期。

## 任务时间与 GoalPlan 代码

添加任务时默认使用“项目第几周 + 周内第几天”。项目周固定按周一至周日切分，因此项目从周中开始时，第 1 周只包含开始日至当周周日；最后一周同样会在项目截止日结束。也可以直接选择日期，两种方式都可选填具体时刻，预计时长也不是必填项。

每个项目周还可以设置一个可选的“周总任务”。它只记录名称，不参与完成状态、权重或进度计算；当天任务是它的可完成拆分。目标详情中的“所有周总任务”负责集中展示，下面的周选择器负责查看某一周的每日拆分。

“添加周”可以指定插入为项目第几周并填写名称。插入后项目截止日期增加 7 天，插入位置之后的阶段和每日任务自动顺延；删除普通周会删除该周每日任务并让后续安排提前 7 天，删除第一周则会把项目开始日期移动到下一周。周详情可直接添加每日任务，每条每日任务都可单独删除。

手动创建目标时，开始日期为必填项。项目范围可以选择“按总周数”或“按截止日期”：按总周数会自动算出截止日期；按截止日期会自动算出项目周数。目标详情中的周总览按月份分组管理。

```text
start: 2026-07-13
duration: 8w
# 也可以不用 duration，改成：due: 2026-08-31

week 1: "完成产品设计"
week 2: "实现核心功能"

task "完成需求文档" {
  schedule: project-week(1,3)
  weight: 3
}

task "客户演示" {
  schedule: project-week(2,1,09:30)
  weight: 2
}

task "发布版本" {
  schedule: date(2026-08-01)
  weight: 5
}

task "线上会议" {
  schedule: datetime(2026-08-03T14:00)
  weight: 1
}
```

`week 周序号: "任务名称"` 位于 `goal` 内，整行可以省略。`start` 必须填写，`due` 和 `duration` 必须且只能选择一个。代码检查还会验证重复的时间属性、周总任务是否重复、周号是否存在、阶段截止日期、每日任务日期、该周实际天数、日期合法性以及 `HH:mm` 时刻。所有每日任务必须填写 `schedule`，但时刻可以省略。

## 配置目标进度小组件

> 小组件的目标选择依赖 App Groups。Xcode 的免费 Personal Team 描述文件不包含该权限，即使工程里勾选了 capability，小组件仍会显示“无可用选项”。请使用已加入 Apple Developer Program、能够生成 App Groups entitlement 的团队，并让 Xcode 重新生成主应用和 Widget 的描述文件。

1. 先运行一次 GoalFlow，使目标数据写入 App Group。
2. 在桌面添加中等大小的“目标进度总览”小组件。
3. 右键小组件并选择“编辑 GoalFlow”。
4. 在“显示目标”中选择需要展示的目标。

该小组件同时显示所选目标的今日进度、本周进度和整体进度。目标选择使用带名称的 GoalFlow 目标实体，数据来自 App Group 中的共享目标目录。若升级前已经添加过旧的小组件，请先删除旧组件，在 Xcode 执行 Product > Clean Build Folder，重新运行应用后再添加“目标进度总览”。
