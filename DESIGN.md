# quick 的 macOS 界面设计

quick 的日常入口是桌面上的切换浮层。设置窗口用于核对 App 与按键、调整切换规则和管理配置。分栏和表格采用 Finder 的组织方式，通用设置沿用系统设置的分组节奏，桌面浮层参考 Spotlight 的短时出现与键盘操作。

## 窗口与导航

- 单一设置窗口使用 `NSWindow`、`NSSplitViewController` 和统一的 `NSToolbar`。系统管理红黄绿按钮、分栏拖动、折叠、全屏和窗口位置。
- 侧边栏按任务组织配置、外观、静默模式、通用、高级、用量与关于。工具栏显示当前页面，并提供预览与搜索。
- 配置页以 App 和快捷键表格为主。模式、切换器开关在表格上方，列表操作在下方。自定义模式可直接编辑按键、拖动排序、通过右键菜单拷贝快捷键或移除 App。字符和键盘区域放在锚定按钮的 Popover 中。保存的配置在 Sheet 中管理。
- 通用、外观与高级使用原生分组表单。静默模式和用量各自使用可搜索的列表与表格。清空用量及导入配置使用确认对话框，选取 App 和配置文件使用系统文件面板。
- `⌘,` 打开设置，`⌘F` 查找当前列表中的 App，其他页面从配置列表开始查找。窗口和文本操作通过系统菜单分派。Escape 清除当前搜索或关闭桌面预览。

## 组件与材质

- 标准组件使用系统语义字体、系统强调色、SF Symbols 和 App 自带图标。按键与数字使用等宽字体或等宽数字，清单采用系统选中状态、焦点环和上下文菜单。搜索无结果与空清单使用同一套空状态组件。
- 正文保持稳定的系统背景。工具栏、侧边栏和系统弹出控件由 AppKit 决定材质。桌面浮层将图标和文字直接放入单个 `NSGlassEffectView`。采用常规玻璃来保持文字可读性，三档透明度通过系统背景色的着色强度区分。
- Liquid Glass 会实时响应背后的内容，系统负责采样与光学合成。macOS 15 使用 `NSVisualEffectView`，macOS 26 起使用 Liquid Glass。开启减少透明度或增强对比度时，浮层以语义化不透明背景呈现。
- 采用系统分栏、工具栏、Popover 和 Sheet 的过渡。搜索空状态只短暂淡入淡出，减少动态效果开启时即时更新。切换选择在原有键盘会话中立即处理。

## 重构清单

- [x] 定义系统字体、图标、间距和列表状态规范
- [x] 重建原生设置窗口、分栏、工具栏和应用菜单
- [x] 重构三种切换模式、静默名单、通用、外观、高级、用量与关于
- [x] 重建搜索、快捷键编辑、右键菜单、文件面板和配置管理
- [x] 使用系统桌面玻璃材质并实现旧系统和辅助显示降级
- [x] 保留配置、切换规则、统计与更新服务的现有数据和入口

## 验收

- 在 macOS 27.2.1 和 Xcode 27.2 上编译并运行。检查七个页面、深浅色、中英文、850 × 590 与 650 × 455 点窗口、空列表及 500 条记录。
- 使用桌面事件检查搜索、选中、按键编辑、拖动排序、文件选择器、侧边栏折叠和全屏。系统快捷键与全局拦截模式分别通过跨应用切换回归。
- 使用真实的系统辅助功能设置检查减少透明度和减少动态效果。以浅色和深色背景采样复核玻璃浮层。旧系统通过部署目标编译检查，实机验收范围为 macOS 27.2.1。

运行截图见[配置窗口](shots/configuration.png)和[桌面切换浮层](shots/switcher.png)。

参考 [Apple Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/)、[Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass)、[Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/liquid-glass) 和 [Build an AppKit app with the new design](https://developer.apple.com/videos/play/wwdc2025/310/)。
