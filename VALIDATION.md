# Full route update — 2026-11-04

- Removed the visible app-name header from the widget.
- Added the centered disclosure between work status and hourly pay; it expands the same panel downward into the full route.
- All 12 products are represented. Same-price Anker/Stanley share a station and retain their own stickers; the start adds one station.
- The route is serpentine with rounded turns, earned track highlighting, station names/prices, and a large NOW circle interpolated between adjacent price milestones.
- Route expansion is persisted. Additional custom products can scroll within the route region.
- Replaced hard-coded drag/control zones with actual SwiftUI button bounds supplied to AppKit. Verified actual disclosure expand/collapse and original capsule expand/collapse using desktop UI clicks.
- Xcode Release build passed and app signature verified. Visually reviewed light/dark full-route screenshots, plus start and completed states. Payroll logic is unchanged.
- Screenshots: route-light.png, route-dark.png, route-start.png, route-complete.png. Updated regular widget screenshots and Demo.mov with the removed header.

---

# Sticker update validation — 2026-11-04

- Replaced all 12 products with English names and the exact user-specified prices. No descriptions in the widget.
- Generated 12 original transparent PNG stickers with built-in image_gen, using online product imagery as visual reference. All 12 decode successfully and expose an alpha channel; checked the full contact sheet visually.
- Xcode Release build passed. Verified all 12 PNGs are bundled and the delivered app passes strict code-signature verification.
- Core tests: **10 tests, 0 failures**. Added coverage for stable same-price sorting, simultaneous Anker/Stanley $50 unlocks, next-goal progress after a tie, and the product-aware demo baseline.
- Active Application Support product CSV updated; previous list backed up locally before replacement. Wage and schedule configuration preserved.
- Runtime thumbnails are decoded at a maximum of 256px to avoid retaining full-resolution sticker bitmaps.
- Added compact English labels with full product names in hover help; refined two-line layout after checking widget screenshots.
- Updated screenshots and five-second component demo for the new products. Same-price and unreachable Miami-goal screenshots included.
- Full-resolution assets: Resources/Stickers/. Prompt set and web-reference links: Resources/.
- Initial MVP interaction/hardware limitations below still apply. The resource measurements below describe the pre-sticker build and were not repeated for this visual update.

---

# Initial MVP validation (before the sticker update)

验证日期：2026-11-04。本机：Apple Silicon、macOS 27.0、Xcode 27.2、Swift 6.4.2。
当前只连接一块 ZOWIE XL LCD（1920×1080）。最低部署版本为 macOS 14；未在 macOS 14 真机验证。

## 编译、签名与自动化测试

- Xcode Release 构建成功；交付的 .app 通过 `codesign --verify --deep --strict`。
- 核心 XCTest：8 个测试、0 失败。通过随附 Swift Package 执行；应用 Xcode target 不包含 XCTest target。
- 覆盖默认班前／班中／班后、休息边界、周末、午夜、跳过休息的 ETA、不可完成的目标、时薪重算、美分取整、确定性重算、春秋夏令时实际时长、非法设置、多休息时段、成就边界／进度／全部完成、CSV 引号／中文／Emoji／非法价格／重复 ID（初版还拒绝同价商品，现已支持同价组）、演示暂停／重播。
- 模拟器组件版本与 Xcode 不匹配，构建日志出现 iOSSimulator 环境警告；不影响本项目的 macOS 构建和核心测试。
- 构建产物采用本机 ad-hoc 签名，无 Developer ID、公证或分发安装包。

## 原生运行与视觉检查

已验证：

- 交付路径中的 .app 可实际启动，悬浮面板可见，金额随排班更新。
- 真实 SwiftUI 视图导出并目视检查：深／浅展开、深／浅胶囊、休息、成就庆祝、全部完成，共 7 张图片。
- 通过桌面 UI 工具检查实际运行的展开、胶囊及设置窗口，修正了设置输入框重复标签。
- 点击组件的演示退出按钮后，真实收入立即恢复，DEMO 标识及演示控件消失。
- 点击展开／收起按钮可切换形态。前后台应用信息检查显示面板操作不会将 Paycheck Quest 激活为前台应用。
- 鼠标事件拖动使面板实际位置变化。使用窗口事件坐标而非全局鼠标快照，兼容自动化鼠标事件与真实指针。
- 拖动后保存屏幕与位置；退出再启动，窗口恢复到同一位置（X=1084，屏幕顶边 Y=275）。
- 设置窗口实际显示英文和 12 小时时间格式；输入 0 时薪并点击保存，显示校验提示而未保存。
- 菜单栏菜单已打开，系统窗口列表可见其菜单层；动态菜单在打开前刷新。
- Demo.mov 可解码，H.264、872×532、20fps、100 帧、5.0 秒；检查了中间帧。由实际组件逐帧渲染，包含增长、Coffee 解锁、下一目标。

未完成的人工场景（不计作通过）：

- UI 自动化工具无法定位系统菜单窗口内的条目，因此未逐项点击验收菜单的隐藏／找回、CSV 重载等动作；相关入口及处理逻辑已实现。
- 只有单屏环境，未验证多屏拖动、显示器热拔插。
- 未实际操作 Spaces／其他应用全屏切换、锁屏或电脑睡眠；窗口行为标记与唤醒重算已实现，退出重开及时间计算单独验证。
- 没有修改用户系统时间、时区或辅助功能偏好；夏令时、跨日等由确定性测试覆盖，“减少动态效果／透明度”分支已实现但未切换系统偏好人工验收。
- CSV 格式和错误恢复由解析测试及代码检查覆盖；未破坏真实运行的用户商品文件做端到端故障注入。

## 资源使用

Release、真实计薪、展开面板，12 次采样、间隔 5 秒、共 60 秒：

- `ps %cpu` 采样均值 **0.025%**；采样范围 0.0–0.1%。这是系统工具的近似 CPU 指标，不是 Instruments 精确测量。
- RSS 峰值 **71.39 MB**，达到本机 CPU <1%、RSS <100MB 的目标。
- 原始结果见 performance.json。截图／视频导出及设置窗口的瞬时峰值不包含在此结果中。

## 已知范围

没有账户、工资单导入、税务计算、跨日班次、历史账本、自动更新、声音或系统通知。
默认商品价格为可编辑的里程碑样例，不代表实时市场价格。
当前默认图标已替换为 AI 生成透明贴纸；自定义商品可用 Emoji 回退。
