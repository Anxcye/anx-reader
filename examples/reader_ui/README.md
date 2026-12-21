# Anx UI

独立的 Flutter 组件样例，包含主按钮、次按钮、图标按钮、滑块、开关、分段选择和步进器。状态只保留在当前预览中，不读写 Anx Reader 数据。

在本目录执行 `flutter pub get` 和 `flutter run -d chrome`。宽屏并排展示三档，同一行的操作会联动。窄屏可通过顶部分段选择切换。默认中文，网址加 `?lang=en` 可看英文。

| 单栏入口 | 材质与交互 |
| --- | --- |
| `?mode=liquid` | Liquid Glass 用 Flutter 片段着色器对示例背景纹理做折射和触点高光。加载失败时回退到实体表面。 |
| `?mode=soft` | Soft Glass 用不透明填充和轻阴影，保留短动效。 |
| `?mode=ink` | E-Ink 用黑白描边和反色，禁用动效与阴影，拖动滑块只在松手时提交数值。 |

后两种入口不会创建玻璃背景或加载折射着色器。通过顶部「动效」开关或系统的减少动态效果设置可以关闭过渡。设备档位由预览者选择。

组件统一从 [lib/anx_ui.dart](lib/anx_ui.dart) 导出。用 `AnxTheme` 包住组件，传入 `display` 和 `motion`。折射需要 `AnxBackdrop` 提供与底图相同的纹理，见 [GlassSample](lib/backdrop.dart)。当前示例没有采样阅读器 WebView。

预览用的 Noto Sans SC 字体仅包含示例字符，授权见 [OFL](assets/licenses/Sans-OFL.txt)。用 `flutter analyze` 和 `flutter test` 检查样例。

在 Anx Reader 的「开发者选项 → Anx UI 组件预览」打开同一套样例。切换到「容器与弹层」可选择细线、强调或双线边框，操作阅读卡片、底部面板和重置对话框。示例会读取应用亮度和墨水屏偏好作为初始值。

「设置设计预览」用阅读应用的外观、阅读、书架和同步设置演示窄屏的分组列表与宽屏的双栏布局。试用值不会写回正式设置，WebDAV 等示例不会访问网络。
「线框图标库」使用项目绘制的 24 × 24 矢量路径，比较不同大小和线宽。接入方式、语义和 RTL 指南见 [LINE_ICONS.md](LINE_ICONS.md)。

修改此包的 ARB 后，在此目录执行 `flutter gen-l10n`，将 `lib/l10n/generated/` 一起提交。宿主应用只会为自己的 ARB 生成代码。
