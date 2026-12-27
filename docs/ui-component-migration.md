# Anx UI 正式组件迁移

正式组件沿用应用主题色，默认启用高级材质，开启玻璃效果；关闭则使用渲染负担较低的材质。外观设置可统一调节圆角和关闭组件动效。墨水屏优先于材质与动效，退出后恢复偏好；系统减少动态效果仅覆盖动效。圆角默认 32，圆角滑块在松手后统一提交到主题，也可以重置为默认值。开发者选项可继续对照三种材质。

| 已接入 | 正式入口 |
| --- | --- |
| 导航、线框图标、排序浮层 | 手机主导航、桌面侧栏、书架排序 |
| 搜索输入框 | 书架进入书籍和笔记搜索 |
| 开关、单选分段、离散滑块 | 共用设置行、外观、阅读样式、阅读信息、背景图、朗读设置 |
| 按钮及表面样式 | 共用按钮、列表容器、对话框和常规底部面板 |
| 可拖动底部面板 | 书籍操作、同步状态、翻译服务和语言搜索、摘录分享、笔记导出、朗读、AI 对话、统计卡片选择 |
| 弹窗与表单 | 通用确认、应用语言、WebDAV、AI 模型和提示词、同步冲突、更新和导入确认 |
| 连续滑块、页签 | 阅读进度、阅读样式、目录和存储设置。进度拖动时预览，松手后跳转 |
| 半星评分、进度环 | 书籍详情。评分写回原书籍记录 |
| 日历和轮播 | 阅读统计的日期选择和仪表盘卡片预览 |
| 侧滑和右键菜单 | 笔记、阅读记录和阅读背景。笔记长按仍可选择 |
| 骨架屏、空状态、可展开详情 | 统计卡片、空书架、笔记、AI 推理内容 |
| 消息堆叠 | 应用通过共用提示入口发出的消息，保留传入的图标和停留时长 |
| 滚动数字和柱形图 | 阅读统计。滑动可读数，点按或按回车查看对应日期或月份的书籍 |

## 开发者选项 → Anx UI 组件预览 → 扩展

组件从 `examples/reader_ui/lib/anx_ui.dart` 导出。预览使用本地样例，重置可清空当前编辑。以下能力可供业务页面接入。

| 场景 | 已提供的组件与交互 |
| --- | --- |
| 阅读进度 | `AnxContinuousSlider` 支持连续值和离散档位。用 `onChanged` 预览，用 `onChangeEnd` 提交。取消拖动会撤销预览。 |
| 章节与弹层 | `showAnxSheet` 固定搜索栏，正文使用懒加载 Sliver，软键盘出现时展开。`AnxPanel` 和 `showAnxDialog` 可在「弹层」中查看。 |
| 书籍编辑 | `AnxTextFormField`、`AnxTagEditor`、`AnxDropdown`、`AnxMultiSegments`、`AnxRating` 支持校验、标签增删和去重、单选、多选及半星评分。 |
| 阅读统计 | `AnxCalendar` 和 `AnxHeatmap` 共享选中日期，联动 `AnxRing` 和 `AnxProportions`。点「编辑卡片」后可用 `AnxReorderList` 调整顺序。 |
| 颜色 | `AnxColorPicker` 支持预设和六位十六进制颜色，修改只影响本次预览。墨水屏下隐藏颜色编辑。 |
| 文件与加载 | `AnxFileField` 接受宿主的文件选择与桌面拖入回调。用 `AnxCarousel` 和 `AnxPagination` 翻看文件名并按扩展名提示支持情况。独立预览使用示例文件。`AnxProgress` 支持确定进度和加载中状态。 |
| 长列表 | `AnxSortableList` 按需构建行，拖动手柄排序，长按行内容拖到另一行分组。关闭动效后改用上下移动按钮。 |

## 开发者选项 → Anx UI · 进阶组件

该入口和独立预览的 `?page=advanced` 共用样例。主题色、圆角、深色和动效初始值来自宿主。预览中的编辑与模式切换仅在当前路由有效，右上角重置按钮恢复样例数据。关闭动效或切到墨水屏后仍可直接拖动。

| 标签 | 可试用的交互 |
| --- | --- |
| 反馈 | `AnxBanner` 模拟同步、关闭及恢复通知。`AnxCountBadge` 计数，点消息图标清零。`AnxDisclosure` 展开详情。`AnxSkeleton` 和 `AnxStatusView` 演示加载、空状态和出错重试。 |
| 操作 | 悬停或长按工具图标查看 `AnxTooltip`。长按或右键点书籍打开 `AnxContextMenu`，进入「移至」选择下一级。用 `AnxSwipeActions` 左滑收藏或移除，可撤销。阅读工具和 AI 助手复用底部面板及输入框，AI 回复为本地固定示例。 |
| 选择 | `AnxMultiSelect` 搜索、勾选和清空标签。`AnxTimePicker` 调整时、分。`AnxDateRangePicker` 点两次选区间，可跨月、逆序或选同一天。 |
| 布局 | `AnxTabs` 切换示例。`AnxSplitView` 支持拖动、方向键和双击平分。统计卡片可添加、移除、切换宽度和长按排序。 |
| 书架 | `AnxReorderGrid` 允许长按封面排序，拖到 `AnxDropZone` 文件夹可移动并撤销。也可点封面选择前移、后移或目标文件夹。 |

## 业务接入约定

- 正式页面通过 `lib/widgets/common/reader_dialog.dart` 弹出对话框。使用 `showReaderDialog<T>` 返回选择结果，使用 `withReaderLoading` 包裹异步任务。任务结束时仅移除自己的路由，异常会继续交给调用者。
- `showReaderSheet` 与开发者预览共用 `showAnxSheetRoute`。短内容传 `builder`，长列表传 `sliverBuilder`，固定搜索栏传 `headerBuilder`，底部主要操作传 `footerBuilder`。AI 历史及阅读目录使用 `ReaderDrawer`，与底部面板共用限定范围的材质；保留原有 Scaffold 手势与关闭行为。带独立滚动区域的对话或预览使用 `fill: true`。宿主处理键盘遮挡，子页面无需重复添加底部键盘间距。
- `ReaderComponentTheme` 在应用导航之上提供主题色、圆角和动效配置。组件库保留在 `examples/reader_ui`，业务数据、权限和持久化由宿主处理。
- `test/widgets/reader_controls_migration_test.dart` 覆盖叠加弹窗、异常恢复、输入与键盘、语言选择、面板拖动、侧滑与右键操作、墨水屏页签和小屏阅读样式。

## 保留的专用能力与实机验证

- `flutter_file_dialog` 负责系统保存位置，`flutter_colorpicker` 提供连续色盘和透明度。书架拖动时使用的常驻操作区需要让指针继续命中书架。跨文件夹拖拽、不同尺寸的统计卡片排序和阅读热力图仍沿用原实现。
- 普通加载、弹窗、提示、评分、侧滑、骨架屏及页签已移除对 `flutter_smart_dialog`、`fluttertoast`、`flutter_rating_bar`、`flutter_slidable`、`skeletonizer`、`contentsize_tabbarview` 的依赖。
- 仍需在真机上核对 WebView 阅读跳转、系统输入法、文件和相册权限、分享面板、真实同步与 AI 网络请求。开发者预览中其余实验控件仍保留独立入口。
