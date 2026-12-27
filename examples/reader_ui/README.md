# Anx UI

从 Anx Reader 的「设置 → Developer Options」进入各预览。未开启开发者选项时，在「关于」里连续点七次版本号。「页面设计预览」使用模拟数据，初始颜色和显示模式取自宿主应用。书架、统计和设置共用一次预览会话，返回开发者选项即丢弃更改。不会访问真实书库、同步服务或偏好存储。

本目录也可以独立执行 `flutter pub get` 和 `flutter run -d chrome`。使用 Flutter 3.47 或更高版本，仓库 CI 使用 3.47.9。默认中文，使用 `lang=en` 切换英文。

| 开发者入口 | 独立预览网址参数 | 可试用的功能 |
| --- | --- | --- |
| Anx UI 组件预览 | 无参数 | 控件、容器与弹层、列表与输入、交互。宽屏同时显示三档，窄屏切换材质，状态联动。 |
| 页面设计预览 · 书架 | `?page=shelf` 或 `?page=layout` | 在窄屏上滚动书架，按住悬浮底栏横拖，观察书封透过玻璃时的变化。按状态或标签筛选，点书封调整模拟进度或收藏。 |
| 页面设计预览 · 统计 | `?page=stats` | 查看累计时长与仪表盘。下滑到周、月、年或总览热力图，点按或拖过柱形，侧滑书籍记录后可撤销。 |
| 页面设计预览 · 设置 | `?page=settings` | 保留 Anx 标识、主题分段、WebDAV、更多设置、关于的顺序。更多设置里可关闭动效，切换书架展示或调整字号与目标。 |
| 线框图标库 | `?page=icons` | 浏览 164 个图形并调节线宽和大小。在「原图对照」中按名称或文件搜索 251 个旧图标，点按展开引用位置。「标识」保留 13 个原始标识。见 [LINE_ICONS](LINE_ICONS.md)。 |

## 预览中的交互

- 组件预览 → 交互。在同一页横滑书封、打开排序菜单、拖动听书队列右侧的手柄、划过柱状图。宽屏的三个示例共用选择和排序结果。键盘聚焦书封或图表后用左右键切换，聚焦队列项后用上下键换位。
- 书架的加号打开样书轮播，点「导入书架」只会把当前书籍加入本次预览。排序菜单在触发按钮附近展开，点外部、按 Esc 或返回可关闭。统计页与组件库共用图表，滑动时读数跟随选中柱。

- 组件预览 → 容器与弹层 → 叠放消息。连续点按几次，向上拖动展开、向下拖动收起，也可点最前面的消息正文切换，点「撤销」还原计数，左右滑动只关闭提醒。展开或按住时暂停计时。
- 书架按 Ctrl+K 或 ⌘K 搜索书名、作者和示例笔记。上下键选择，回车打开，Esc 退出。加号仅导入预设样书。同步按钮不访问网络。
- 三页使用 [home_layouts.dart](lib/home_layouts.dart) 中从正式页面抽出的布局，包括书架筛选栏与封面网格、统计双栏断点和设置首页。正式页面继续传入原控件，开发者预览传入 Anx 控件和独立的示例状态。

## 组件与显示

- 应用内的「页面设计预览」会读取当前高级材质、墨水屏、动效和圆角设置，预览内的调整只在本次会话生效。独立预览的书架、统计和设置页面默认使用高级材质，可追加 `&mode=soft` 或 `&mode=ink` 比较效果。
- `?mode=liquid` 与正式页面共用高级材质控件。按住底栏或分段控件横拖，松手才选中，取消会回到原选项。开关和滑块按下时透镜展开，松手后还原。关闭动效或开启系统「减少动态效果」会停止弹簧动画，保留拖动操作。
- 手机底栏在三种材质下共用同一组按钮、焦点和拖动手势。高级材质需要支持着色器滤镜的 Impeller。不支持滤镜、透镜着色器尚未就绪或加载失败，以及开启高对比度时，底栏使用 Soft Glass 的实色表面。可在本目录执行 `flutter test --enable-impeller test/liquid_controls_test.dart` 验证。
- `?mode=soft` 使用不透明填充和轻阴影。此入口和墨水屏入口不加载玻璃着色器。
- `?mode=ink` 使用黑白描边和反色，禁用过渡与阴影。滑块在松手时提交数值。手动拖动面板时仍跟随触点，松手后直接定位。书架和图标页也支持追加 `&mode=ink`。
- 「容器与弹层」提供三种边框和三种容器样式。底部面板初始高度为可用空间的 46%，小屏会适当加高，最大为 96%。上拉展开后继续滚动目录，下拉回到默认高度，再下拉关闭。点击拉手也可切换。只有点击「完成」才提交示例进度。
- 「列表与输入」包含可清空的搜索框、单选、多选、状态标签和可折叠分组。
- 三页右上角的调色板共用六组预设色，也支持六位十六进制颜色。统一圆角范围为 0–32 逻辑像素，小控件与书封按比例缩小。三档页边距和间隔分别为 14/10、20/15 和 26/20。浅色和深色会为文字对比度调整强调色的明暗，墨水屏使用黑白。

书封轮播使用 `AnxCarousel`，浮层菜单使用 `AnxPopover`，短列表拖动排序使用 `AnxReorderList`，柱状图使用 `AnxBarChart`。数字滚动使用 `AnxNumber`。将 `AnxToaster` 放在独立路由内，在子组件调用 `AnxToaster.of(context).show(message, undo: callback)` 即可显示通知。

组件从 [lib/anx_ui.dart](lib/anx_ui.dart) 导出。用 `AnxTheme` 包住组件，传入 `display` 和 `motion`。

[AnxNavigation](lib/widgets/navigation.dart) 保留选页和辅助功能。底栏与分段控件共用 [LiquidSelector](lib/widgets/liquid.dart) 和 [LiquidMotion](lib/widgets/liquid_motion.dart)。加速时胶囊拉长，减速或折返时收拢。松手位置决定选项。开关和滑块直接跟随数值，只有形状带惯性。弹簧静止后停止逐帧更新。

底栏与分段控件的形变使用 [liquid_glass_widgets 1.33.0](https://pub.dev/packages/liquid_glass_widgets/versions/1.33.0) 的 `IndicatorJellyBuilder`。高级材质的底栏还移植了该版本的透镜，分别折射选中图文和背景。选中图文层仅用于绘制。源文件、适配记录与授权见 [移植说明](lib/src/third_party/liquid_glass_widgets/README.md) 和 [MIT 许可证](assets/licenses/liquid_glass_widgets.txt)。

底栏底板、分段控件、开关与滑块仍由 `liquid_glass_shader` 采样背景。底栏常驻一层背景滤镜，额外的折射仅在透镜抬起时启用。独立的 [GlassSample](lib/backdrop.dart) 用 `AnxBackdrop` 给示例表面提供背景纹理。以上控件都不截取阅读器 WebView。`AnxSnapSheet` 的 `initialHeight` 和 `expandedHeight` 可按内容调整。

预览用的 Noto Sans SC 字体仅包含示例字符，授权见 [OFL](assets/licenses/Sans-OFL.txt)。修改本包的 ARB 后，在此目录执行 `flutter gen-l10n`，将 `lib/l10n/generated/` 一起提交。宿主应用只会为自己的 ARB 生成代码。执行 `flutter analyze` 和 `flutter test` 检查样例。

### 正式材质渲染策略

`AnxMaterial` 统一判断高级材质、系统高对比度、平台 Shader 能力与
Flutter 背景是否可采样；`AnxMaterialBackdrop` 是浮层共用的有界背景滤镜。
引擎不支持 Shader 或加载失败时使用局部磨砂；普通材质、墨水屏、高对比度
和原生平台视图上方采用实色。模式切换时保留原本的输入焦点、滚动位置和手势。
标准模式仅保留轻量动效，墨水屏与关闭动效的模式不启动透镜弹簧；
系统减少动态效果也生效。普通卡片和列表行不会逐项建立背景滤镜。

弹窗、浮动搜索、排序及其他菜单、底部面板均使用同一入口。异形贴边面板
使用磨砂而非对称圆角折射；面板内嵌搜索不重复采样。阅读器的原生 WebView
由 `AnxBackdropScope(canSample: false)` 标记，工具栏、抽屉及从该页面
打开的弹窗和面板遵守该范围，不截取正文或伪造实时折射。

`liquid_glass_shader` 0.4.1 使用 [MIT 许可证](assets/licenses/liquid_glass_shader.txt)；
导航透镜复用的 `liquid_glass_widgets` 源代码与授权说明见
[third_party](lib/src/third_party/liquid_glass_widgets/README.md)。
