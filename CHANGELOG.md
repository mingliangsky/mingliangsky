## 1.2.5 · S4 合入正式版：极端封面已唱歌词对比度（2026-12-31）

- 用户实机看实验版后确认效果，正式版同步把 `PlayerSkin.qml` 的封面雾亮度上限 `fogLumCapDark` 从 `0.59` 下调到 `0.46`（饱和度 0.62、混入近黑 12%、中段×0.50、底色×0.55 均不变），压低纯白/荧光绿/荧光青等极端亮色封面的暖雾底亮度，让宿主当前高亮绿字 `#31cfa1` 在雾副底/底色上的 WCAG 对比度从最低 3.44:1 提升到 4.68:1（24 组极端封面全部达到 4.5:1，未唱白字最低 9.29:1）。
- 仅极端亮色封面背景会变暗一档，常见中暗封面不受亮度上限影响；两版 `qml/PlayerSkin.qml` 重新逐字节同源，差异白名单回归 `CHANGELOG.md` 与 `qml/HmStyle.qml`。
- 验证：`fog-extreme-compare.mjs` 两版均 24/24 通过；`check.ps1` 同步更新背景参数断言与六文件同源断言。

## 1.2.5 · 第 2 批可选项补齐：沙盒剩余视觉 / 导入预览与回滚 / 可见性与部件重建协议（2026-12-31）

- **S1 实验版沙盒剩余候选并入正式版**：`PlayerSkin.qml` 合入 E11/E12 封面双缘镜面高光与回光、描边/收藏心/滑块光晕统一走 `detailAccent`（封面副色点缀开启时随封面副色，关闭时即华为红）；`HuaweiControls.qml` 合入 E2 沉红进度条（已播段 `#8A241D → #B5322A → #C44437`，悬停微提，轨道半透明白 `#30FFFFFF / #4DFFFFFF`）、`thumbAccent` 改名 `detailAccent`、滑块光晕默认 20% 华为红；`HmStyle.qml` 合入一套大圆角（弹窗 22 / 浮层 24 / 卡片 16 / 大卡片 30 / 页签 20 / 封面 26 / 条 12 / 控件 11 / 气泡 14）。正式版保留克制玻璃参数（0.13/0.08/0.05、亮边 0.18、高光 0.06），实验版仍为加强版（0.20/0.12/0.07、0.42、0.14）。
- **S5 / A3 预设文本码导入预览 + 回滚快照**：`AppearanceCenter.qml` 解析 HM1 文本码后不再直接写入，先生成 `presetPendingImport` 与预览文案（预设名、槽位 n → n+1 / 6、相对当前设置会改动的字段清单，不自动应用）；新增 `confirmImportPresetCode()` / `cancelImportPreview()` / `clearImportPreview()`，编辑输入框自动清掉旧预览；确认导入前深拷贝当前预设列表到 `presetImportRollback`，成功后显示「回滚本次导入」按钮，一键恢复到导入前列表（再次导入覆盖旧快照，回滚或离开释放）。`AppearanceThemePage.qml` 增加导入预览卡（确认导入 / 取消）与回滚条；不改预设字段清洗与 6 个上限，不新增权限。
- **S2 剩余接口补齐（运行时探测，不改 requires.features，保持 >= 0.1.17 可装）**：`PlayerSkin.qml` 用 `Qt.createQmlObject` 动态创建 `PresentationScope`（0.1.18 `ui.presentationVisibility`）并读取 `presented`，接入 `sceneActive / clockActive`（首次可见前安全回退为可见，旧宿主无此类型时创建失败并回退）；`entry.mjs` 在 mini.panel 氛围底挂好后用 `ui.parts.observe`（0.1.18 `ui.parts.changes`）监听重建事件，`added` 且租约失效时自动重新挂回，主题切走/停用时释放监听。
- **manifest 修复**：两版 `manifest.json` 原先把 changelog 的换行直接写成了未转义控制字符（PowerShell ConvertFrom-Json 容忍但严格 JSON 解析失败），本次重新序列化为合法 JSON，并更新进度条/圆角/协议 changelog 文案。
- **文档**：两版 `README.md` 更新播放页质感与实验版质感说明，预设条目补文本码导入预览与回滚；`manifest.json` changelog 增加导入预览条目。
- **check.ps1**：更新 S1 隔离断言为正式版已合入 E11/E12、E2、detailAccent 与大圆角；新增 A3 导入预览/回滚、S2 可见性/部件重建断言；两版差异白名单收窄为 `CHANGELOG.md` 与 `qml/HmStyle.qml`。

## 1.2.5 · 第 2 批 S2/S3/S5：宿主事件协议、歌词动画跟随与断点防抖（2026-12-31）

- **S2 宿主 0.1.18 事件协议（运行时探测，不改 requires.features，保持 >= 0.1.17 可装）**：`PlayerSkin.qml` 以 `Connections { ignoreUnknownSignals: true }` 接入 `page.aboutToClose`（`ui.presentationClosing`）：播放页被收起/替换前同步调用 `settleBeforeClose()`，立即收口音质气泡 / 音量 / 队列 / 封面聚焦（不播 120ms 退场），调用 `QueuePanel.commitPending()` 提交拖动排序草稿并停掉 `queueCommandTimer`；`VolumePanel.commitPending()` 在节流窗口内补发最后一档音量。另接 `player.currentTrackChanged`（`playback.currentTrack`）：每次换曲递增 `hostTrackSerial`，并入 `favoriteKey` 以重置收藏乐观态，不读取文档未展开的字段；旧宿主无信号时序号恒为 0、行为不变。
- **S3 歌词跟随宿主开关**：`PlayerSkin.qml` 的 `lyricCacheFields` 新增缓存 `enableScale` / `enableSpring`，并派生 `lyricScaleOn` / `lyricSpringOn`（宿主默认均 true，缓存缺键同按 true 兜底）。`enableScale=false` 时当前行不放大：主歌词列 `currentScale` 由写死 1.15 改为 `hostRoot.lyricScaleOn ? 1.15 : 1.0`，极窄紧凑歌词带同步 `1.12 : 1.0`（仍保留字重与亮度强调，固定行槽按新字号等比收敛）；`enableSpring=true` 时 `HuaweiLyrics` 换行滚动走弹簧手感的长尾缓收束（`NumberAnimation` 620ms / `OutCubic`，无过冲），关闭时走 240ms `OutQuart` 快出缓收；窄带同样透传 `springFollow`。修复记录：首版误给 `SpringAnimation` 写不存在的 `enabled` 属性导致播放器加载失败；改用 `SpringAnimation` 后因 Behavior 直接驱动 Flickable.contentY 在 Qt 6 下数值发散、歌词列整列空白，最终改为时间曲线 `NumberAnimation` 并加入断言禁止再写 `SpringAnimation`。
- **S5 断点防抖**：`layoutTier` 改为 `tierFor(viewW, viewH)` + `tierDebounce`（48ms）；拖动窗口穿过 1200 / 1000 临界值时不再来回切换三档布局，停稳后一次落位；初始值仍同步求值，首帧不闪窄版。
- **文档**：两版 `manifest.json` changelog 补一条；两版 `README.md` 歌词段补「歌词动画跟随」条目（两版字节同源）。
- **check.ps1**：D/F 阈值断言改用 `tierFor` 的 `w >= 1200 && h >= 600`；方案 B 断言更新为绑定表达式并校验 `springFollow`；新增 S2/S3/S5 断言（两版同源文件逐个 token 校验）。
- **未做/待定**：`ui.parts.changes` 与 `ui.presentationVisibility` 暂无插件侧明确消费场景，未接入；未新增权限、未改 `requires.features` / 版本号 / 插件简介；未发布市场、未推 GitHub。

## 1.2.5 · S1 择优合入：页面顶缘 2px 高光带 + 播放页图标按压微缩（2026-12-31）

- **背景**：第 2 批 S1 实验版沙盒并排对比图圈选结果（用户选 ① + ③）：① E10 页面顶缘 2px 高光带、③ 播放页图标按压微缩进正式版；② 封面双缘镜面、④ E2 沉红进度条、⑤ 滑块光晕、⑥ 大圆角一套、⑦ 浮层磨砂加强暂留实验版沙盒。
- **改动（`formal/qml/PlayerSkin.qml`）**：
  - ① `pageRimLight`：2px 顶缘横向渐变条，深色 0 → 白 15% → 白 28% → 白 15% → 0，整层 `opacity: 0.85`；纯渐变矩形，不发光、不拦输入、不随播放呼吸。
  - ③ 按压微缩：音量 `0.90`、换肤 `0.90`（悬停 1.04）、收藏 `0.92`（悬停 1.04）、倍速 `0.95`（悬停 1.03）；音量 / 换肤 / 倍速用 `motion.fast` OutCubic 并受 `root.motionOn` 门控，收藏沿用原有 `Behavior on scale`（`motion.base`）；播放键卵石 0.93 + OutBack 回弹两版同源未动。
- **文档**：两版 `manifest.json` changelog 的【播放页】补一条「播放页新增顶缘 2px 高光带与音量/换肤/收藏/倍速按压微缩反馈」；README 实验版质感段补两版共有说明（两版字节同源）。
- **check.ps1**：D/F 隔离断言更新（正式版允许 `pageRimLight` 与按压微缩，仍禁止 `detailAccent` 与实验版收藏色写法）；新增 S1 断言（两版都含顶缘高光与四处按压微缩、至少 3 处 `motion.fast` OutCubic 受控回弹）。
- **验证**：`check.ps1` 77 项全过；`mock-entry-test.mjs` 全过；忽略注释后的两版 PlayerSkin 代码差异只剩 E11/E12 封面高光与描边、E2 沉红进度条、E9·M3 `detailAccent` 三组实验版沙盒项。
## 1.2.5 · 发市场前发布门禁收口 + 极端封面取色离线回归（2026-12-31）

- **背景**：发市场前大升级与修复优化规划第 1 批 G1–G3 + S4：把仍停留在开发期的发布口径全部收口到 1.2.5 最终状态，并补一份极端封面取色离线回归。
- **G1 manifest.changelog**：重写为 5 分组 17 条（23 行），删除「宿主浮层材质联动继续暂停等待官方修复」「本版未发布市场，等待用户实机确认」旧文；补入 O1 失焦约 30Hz 降频、歌词逐行均分行槽（末句不下沉 / 曲头完整）、0.1.18 浮层联动恢复可用且默认关闭、4 条权限同轮一张清单、卸载保留私有数据。
- **G2 README 宿主基线**：宿主环境行 `>= 0.1.18` 统一为 `>= 0.1.17`，保留括号注明浮层材质联动需 0.1.18 修复的 `appearance.setOverride`，与 manifest `requires.hostVersion` 一致。
- **G3 README 版本口径**：当前版本行去掉「（待发布）」；导语改为「`1.2.4` 为上一市场版；`1.2.5` 为主壳一体与权限精简版本（鸿蒙 7 底色对齐、播放页歌词行槽、实验版沉浸光感）」。两版 manifest / README 字节同源。
- **S4 极端封面取色离线回归**：新增 `fog-extreme-regression.mjs`（直接读取 `PlayerSkin.qml` 的 0.62 / 0.59 / 0.12 / 0.50 / 0.55 常量复算 24 组极端封面）。结果：深色未唱白字对雾副底/底最低 6.83:1（≥4.5 通过）；已唱高亮字 `#31cfa1` 最低 3.44:1（荧光绿 / 荧光青 / 蒂芙尼蓝等 8 组低于 4.5，但全部高于 3:1 大字号 AA 门槛，歌词主行 28px+）；暖深灰常量是已调好的原生基线并被 check.ps1 锁定，本轮不改背景参数，作为发市场前待决策项记录。
- **check.ps1**：0.1.18 浮层断言改为同时校验 `>= 0.1.17` 与 `0.1.18`；新增「发布门禁」断言（两版 changelog 无旧口径、宿主基线一致、README 无待发布 / `>= 0.1.18` 旧文）。
- **验证**：`check.ps1` 76 项全过；`mock-entry-test.mjs` 全过；`fog-extreme-regression.mjs` 24 组极端封面跑完并输出对比度报告；`pack.ps1` 打包两版覆盖桌面。
## 1.2.5 · O1 非激活态性能精简：失焦降频、走时不停止（2026-12-31）

- **背景**：整轮规划可选项 O1「非激活态性能精简审计（不改视觉）」——核对暂停播放、窗口失焦、设置弹窗打开三种状态下，封面物理、封面光雾、动态封面、按钮回弹与时钟采样等动画是否还有非必要运行；验收标准为视觉零变化 + 失焦/暂停时 CPU 占用下降。
- **审计结论（多数门控此前已收口）**：`sceneActive = renderActive && windowActive` 已门控封面物理与指针视差（`lightSceneOn` / `coverPhysicsOn` 依赖 `sceneActive`）、`EchoPluginDynamicCover.visible`、`PlayerCoverFocus` 动态封面 Loader、雾采样（`requestFogSample` 只在 `sceneActive` 时 requestPaint）以及 520ms 雾色交叉淡化（`sceneActive` 转 false 即停并立即落位）；`advancing` 门控 PlayerSkin 共享时钟、`HuaweiLyrics` 与 `HuaweiControls` 的 FrameAnimation（暂停即停）；`MiniAmbient` 的离屏模糊层由 `ambientActive` 门控（窗口失焦即关）；宿主设置/外观中心页面打开时 `page.active=false` 或主窗口失焦，`sceneActive=false` 自动停；按钮回弹、悬停与滑块 Behavior 只在指针交互时触发，无空闲动画。
- **本轮唯一改动**：`qml/PlayerSkin.qml` 共享时钟 `FrameAnimation.onTriggered` 的采样间隔由 `root.saverMode ? 33 : 16` 改为 `(root.saverMode || !root.windowActive) ? 33 : 16` —— 窗口失焦（点桌面/切到别的窗口）时歌词、进度条与时钟**照常走时**，只把共享采样从约 60Hz 降到约 30Hz（后台重绘频率减半），焦点回到窗口立即恢复 60Hz。`clockActive` 与 `HuaweiLyrics.live` 均未改，不把歌词时钟/逐字高亮绑回窗口焦点。两版 `PlayerSkin.qml` 同改；`PlayerBackdrop.qml`、`MiniAmbient.qml`、`HuaweiLyrics.qml`、`HuaweiControls.qml` 本轮未改。
- **验证**：`check.ps1` 新增 O1 断言（失焦降频表达式、`running: root.clockActive && root.advancing`、`clockActive` 不含 `Qt.application.active`、`windowActive` 定义不变）共 75 项全过；`mock-entry-test.mjs` 全过；双版同源与差异白名单（4 文件）保持。`manifest.json` 未改（版本 1.2.5、简介、权限、`requires.features` 均不变）；未发布市场、未推 GitHub。

## 1.2.5 · 宿主 0.1.18 适配：恢复「宿主浮层材质联动」（2026-12-31）

- **背景**：宿主 0.1.18（commit `bd26c52`）发布说明「修复卸载插件时可能闪退的问题」。核对上游 `v0.1.17...v0.1.18` 源码变更：`modules/EchoMusic/PluginSdk/EchoPluginAppearanceOverrides.cpp` 的 `permissions.revoked` 回调已由捕获裸 `this` 改为按值捕获 `installation = m_scope.installationId()`（Issue #98 根因消除）；`EchoPluginCover / Navigation / Settings / Sharing / Player::readMedia` 同类裸 `this` 回调与操作结束后的信号断连一并修复。0.1.18 另新增 `storage.removeOnUninstall`（声明才在卸载确认框默认勾选「同时删除插件私有数据」，省略默认保留）与 `audio.dsp.install / audio.dsp.removeOnUninstall / dspInstall`（随包原生音效引擎），本插件均不声明 / 不接；4 条权限 capability 与 manifest 校验规则无变化。
- **改动**：`entry.mjs` 把 `HOST_GLASS_LINK_SAFE` 置回 `true`，安全闸恢复为「宿主开放 `appearance.setOverride` 接口即可用」（保留常量门位以便再遇宿主缺陷时一键关闸）；移除 `hostGlassTrial`（浮层材质试用确认）偏好键、`HOST_GLASS_TRIAL_HINT` 与相关提示分支，`linkStatus()` 不再下发试用字段；出厂默认仍为关闭、需先开启「弹出层毛玻璃」，授权仍在启动同一轮 4 条权限清单内（无新增权限 / 弹窗）。`qml/AppearanceHostPage.qml` 移除「浮层材质试用确认」开关行；`qml/AppearanceCenter.qml` 移除 `hostGlassTrialOn()` 及「需先打开试用确认」类状态分支；`qml/HmAppearanceCatalog.qml` 设置搜索索引删除该项（35 → 34 项），并把「恢复默认联动」副标题里过时的「应用图标」改为「封面兜底与浮层材质联动」。`README.md` 宿主环境基线改为 `>= 0.1.18`，联动段与卸载数据说明同步更新。`manifest.json` 未改（版本 1.2.5、简介、`capabilities`、`requires.features` 均不变）。
- **旧数据兼容**：旧版保存的 `link.prefs.hostGlassTrial` 被 `normalizeLinkPrefs` 按白名单自动忽略，不回写；`hostGlassLink` 原值保留。
- **验证**：`check.ps1` 全量通过（新增「浮层材质联动恢复 + 试用闸清理」断言）；`mock-entry-test.mjs` 新增 `appearance.setOverride` 桩：默认关闭不申请租约 → 打开联动调用一次且租约生效 → 切到其它主题自动释放 → 回华为主题恢复 → `deactivate` 释放租约、监听归零；双版 `entry.mjs` 等 5 个同源文件字节一致，差异白名单仍 4 文件（CHANGELOG.md / HmStyle.qml / HuaweiControls.qml / PlayerSkin.qml）。

## 1.2.5 · 修复歌曲末尾当前歌词一路掉到最底部（2026-12-31）

- **根因**：`HuaweiLyrics.qml` 的 `ListView` 没有底部占位，而 `scrollToCurrent()` 与 `currentAnchorDistance()` 都把目标滚动位置钳制在 `maxY = contentHeight - lines.height`。唱到最后两三句时，当前行下方剩余歌词高度小于「视口高 − 锚点高」，滚动位置提前顶到 `maxY`，当前高亮行只能顺着视口往底部沉（实机截图《说了再见》04:19 高亮行落到窗口底部）。
- **修复**：给歌词 `ListView` 增加尾部空白 `footer`（高 `max(0, round(lines.height × (1 - clampedAlignPosition)))`），与宿主原生 `PlaybackLyricViewport.qml` 的 `bottomMargin: height - focusCenter` 同原理。加完后 `maxY` 自动放宽，现有 `target = item.y - anchor` 在末句依然不被钳制，当前行稳定停在 `alignPosition` 锚点；`currentAnchorDistance()` 的末段判断同步恢复正常。前半段 `contentY = 0` 首句贴顶不变，窄带与主歌词列均受益；两版 `HuaweiLyrics.qml` 字节同源。

## 1.2.5 · 播放页协调走查微调（1B + 3B，2026-12-31）

- **1B 左栏文字基线对齐封面**：`titleLabel` 与 `artistLabel` 增加 `anchors.leftMargin: coverStage.x`（`artistLabel` 可用宽度同步扣除该偏移），歌名与歌手左边缘与封面左边缘齐平；封面本身坐标、五键播控与进度条外探不变。
- **3B 歌词右预留收窄、起点不动**：`PlayerLyricsColumn.qml` 宽松档（`layoutTier === 0`）右预留系数由 `width * 0.12` 调为 `width * 0.08`（1665 窗口下可用宽度约 +67px），`normalX` 与中缝公式、`layoutTier` 三档断点、当前行锚点（`alignPosition`）与歌词框底余量（56px）全部保持原值；均衡档 `0.07` 不变。

## 1.2.5 · 整轮 P0 边界修复与本地文档口径收口（2026-12-31）

- **修复 A1 壳层衬底 / 底栏过渡层跨主题串色**：`syncShellSurfaceStyles`（A1 侧栏/底栏暖色衬底）与 `syncNativeSurface`（`lyrics.aboveControls` 底栏上方渐隐，实际挂于宿主 `PlayerBar` 的 `playerbarAboveControls`）原误用含 `extensionSkin` 的 `hostGlassThemeActive`——在「主题是 Echo / 其它第三方主题、只把播放页皮肤选成华为播放页」时也会下发，把暖色染到别的主题。现统一改用只认主题字段（`selectedTheme`/`extensionTheme`）的 `hostThemeActive`，与圆角规则、迷你氛围底门控完全对齐；`hostGlassThemeActive` 仅留给材质联动自身语义。`NativeLyricsFade` 注释同步更正为真实底栏槽位。
- **皮肤自愈尊重用户手动选择**：新增基于现成 `ctx.io.readValue`/`writeValue`（键 `skin.last-selection`，复用 `storage` 特性、零新权限）的上次皮肤记录与 `appearance.changed` 实时同步。仅当「记录中上次为华为皮肤（或全新安装首次无记录）且本次启动掉回 `cover`/`default`/空、华主题仍生效」时判定为宿主覆盖安装回退并接回一次；用户手动选过宿主封面皮肤（记录已是默认皮肤）则下次重载不再强改。主题判断同时改用含 `extensionTheme` 的口径，兼容主题以覆盖方式生效的场景。监听器与延迟补检定时器均随 `deactivate` 释放。
- **本地 README 口径修正**：修复权限表第一行 `navigation` 被转义换行损坏的表格；删掉已移除的「应用图标联动默认关闭 / 三项联动状态」旧表述（现为封面兜底与浮层材质两项，浮层材质暂停置灰）；删掉背景段已过时的「实验版另加品牌柔光、漂移色带与镜面高光」（两版 `PlayerBackdrop` 已同源）；更正歌词「字号与宿主 fontScale 同源」的旧描述，写入方案 B 行层级、失焦照常滚动、主题门控与自愈边界说明。`manifest.json` 未改，两版字节同源。
- 本轮同时把定稿方案 B（上一轮已写入源码但用户机器上还是试装 B 包）一并包含在包内；版本号仍为 `1.2.5`，未发布市场、未推 GitHub。

## 1.2.5 · 歌词行排版定稿：双版统一方案 B（2026-12-31）

- 用户依次实机试装方案 A（正式版试装包）与方案 B（实验版试装包）后选定「还是方案 B 要好一点」，本轮将方案 B 正式收敛为正式版与实验版共同的歌词行排版。
- 定稿参数（写回双版同源的 `PlayerLyricsColumn.qml`，移除两版 `PlayerSkin.qml` 里的临时分流属性）：当前行 `currentScale=1.15`、字重 700；未唱行字重按 `lyricWeight - 100`（钳制 400~700，当前 `lyricWeight=700` 时为 600 半粗）+ 统一不透明度 `0.65`；行距曲线系数 `lineGapTighten=0.85`（不改已存 `lyricGap` 数值）；固定行槽 `uniformRowSlot: true` 与主列渐隐 `28/36px` 保持不变。
- 字色继续默认跟随宿主 `lyrics` 域（保留用户 `#31cfa1` 高亮与 `#ffffff` 未唱色），不加字色下拉；窄带 `narrowLyricsStrip` 继续走 `HuaweiLyrics` 原默认值；失焦歌词修复完整保留。
- 清理后两版 `PlayerSkin.qml` 中本轮歌词排版临时属性已全部移除，`PlayerSkin` 两版差异恢复为原有的实验版视觉沙盒项（差异白名单仍 4 个文件）；版本号仍为 `1.2.5`，未发布市场、未推 GitHub。

## 1.2.5 · 播放页歌词行排版与高亮层级：方案 A（正式版本轮试装）（2026-12-31）

- 本轮只改歌词文字的行排版与明暗层级，不加歌词字色下拉，高亮色默认继续跟随宿主 `lyrics` 域显式字色（当前为 `#31cfa1`），未唱色/位置锚点 `alignPosition`/隐藏已播放/翻译音译仍照常读宿主设置。
- 本包参数：当前行放大倍率 `1.18`（默认字号下约 28→33px）、字重 `700`；未唱行字重按 `lyricWeight - 200`（下限 400、上限 700，默认 700→500 Medium）+ 统一不透明度 `0.62`；行距映射 `lineGapTighten=0.78`（不动用户已存的 `lyricGap=130` 数值，滑块照常可调）。
- 共同改动（两版 `HuaweiLyrics.qml` 与 `PlayerLyricsColumn.qml` 字节同源）：非当前行去掉按距离逐行衰减的阶梯透明度（由 `unplayedOpacity` 统一接管），主歌词列上下边缘渐隐从 64/88px 收窄到 28/36px 消除首尾暗残影；行槽高度统一按当前行字号与折行数（`N × currentPx × 1.2`）经隐藏 `Text` 测量预留，切行与副行位置均不再随当前状态变高变矮。
- 极窄窗 `narrowLyricsStrip` 全部走组件内原默认值（1.12×、原距离衰减、1.0 行距系数、非统一行槽），窄带视觉与之前完全一致。参数从两版各自的 `PlayerSkin.qml` 注入，差异白名单仍保持 4 个文件；`entry.mjs` 未动且字节同源。
- 版本号仍为 `1.2.5`；未发布市场、未推 GitHub。

## 1.2.5 · 实机复查补修：失焦后歌词停走与当前行不高亮（2026-12-31）

- 实机截屏复现：上一轮只解绑了 `model`，但 `HuaweiLyrics.live` 仍含 `hostWindow.active !== false`，且 `PlayerSkin` 共享时钟 `FrameAnimation` 绑在含 `windowActive` 的 `sceneActive` 上——点桌面窗口一失焦，`onClockChanged` / `onSharedPositionChanged` / 自采样 `FrameAnimation` 同时被拦，导致 `renderTime` 冻在失焦时刻（实测《七里香》失焦 9.25 秒停在 01:16）、`LyricLine` 逐字高亮停走、新歌词不自动滚动。
- 按宿主官方口径修正：`HuaweiLyrics.live` 去掉 `hostWindow.active !== false`（与官方插件参考 `EchoPluginLyricsView` 完全一致，只排除窗口隐藏/最小化/离页）；`PlayerSkin` 新增 `clockActive`（页面激活且窗口可见未最小化），共享采样 `FrameAnimation` 改由 `clockActive && advancing` 驱动并在恢复时立即 `readClock()`。封面物理、雾色重算等重动效仍由 `sceneActive` 控制，失焦继续省电暂停。两版 `HuaweiLyrics.qml` 字节同源。
## 1.2.5 · 撤回 A4 律动光感、样式规则主题门控与失焦歌词修复（2026-12-31）

- 用户实机看过加强版 A4 后反馈「律动没什么必要，显示得不好看」，本轮**彻底撤回 A4**：实验版 `PlayerBackdrop.qml` 与 `manifest.json` 恢复和正式版字节一致（清掉全部频谱订阅、`shapeBand`、光晕/光带/两侧光柱代码及 `audioSpectrum` / `audio.spectrum` 声明）；两版差异进一步收窄为 4 个文件（`CHANGELOG.md`、`qml/HmStyle.qml`、`qml/HuaweiControls.qml`、`qml/PlayerSkin.qml`）。授权弹窗仍为 4 条。
- **圆角与迷你氛围底主题门控（两版 `entry.mjs` 同源）**：全局 `UI_STYLE_RULES` 与 `mini.panel` 透明底 + `applyMiniAmbient` 不再随插件启用常驻，改由 `hostThemeActive`（检查 `appearance.snapshot` 的 `selectedTheme`/`extensionTheme` 是否含 `huawei-music`，不以皮肤选中为条件）判断，经 `syncThemeScopedRules` / `clearThemeScopedRules` 在 `activate`、`appearance.changed` 和 `deactivate` 下发或整体释放；切到其它主题立即清干净，切回华为主题自动恢复，支持批处理 `styleBatch` 与逐条 `styleHandles` 两种落地路径。
- **失焦误显示「暂无歌词」修复（两版 `HuaweiLyrics.qml` 同源）**：根因是 `ListView` 的 `model` 原来写为 `root.live && root.playerReady ? root.player.lyrics : null`，而 `root.live` 包含 `hostWindow.active !== false`（窗口必须前台有焦点）——鼠标一点桌面或切到别的窗口，`live` 变 false 就把模型置空，列表行全部销毁、`count` 归零弹出「暂无歌词」，切回来时 `contentY` 也丢失。现改为 `model: root.playerReady ? root.player.lyrics : null`；采样与滚动动画仍由 `root.live` 暂停，并在 `onLyricsLiveChanged` 恢复激活时立即 `scrollToCurrent` 对齐当前行（行号直接读宿主实时 `lyricsInfo.currentIndex`）。
- 版本号仍为 `1.2.5`；未发布市场、未推 GitHub。A4 正式版/实验版默认开关问题随 A4 撤回一并取消。
# 版本记录

> 版本规则与发布许可见 [VERSIONING.md](VERSIONING.md)。当前市场版本为 **1.2.4**，**1.2.5** 为待发布版本。

## 版本索引

| 版本 | 状态 | 概述 |
| --- | --- | --- |
| `1.2.5` | 待发布 | 鸿蒙 7 底色与中性色板对齐；深色播放页改为封面沉浸暖深灰（顶部光晕）；实验版沉浸光感轻玻璃；深浅色模式默认跟随软件设置；终极大版本批次 0–5：版本号 / 配置白名单 / 封面兜底 / 视觉 token / 懒加载队列 / 目录抽取 / 实机回归修复 |
| `1.2.4` | 已发布市场 | 整插件超大版本：设计系统 3.0、华为外观中心 3.0（自定义预设 / 设置搜索）、播放页与歌词收口、音质浮层深浅色适配；已移除听歌足迹模块；已适配宿主 0.1.17 主题标准设置项 |
| `1.2.3` | 已发布市场 | 整体收口与回归：对齐宿主原生音量面板、恢复歌词显示设置、移除专辑墙 / 悬浮歌词 / 分享卡等 |
| `1.2.2` | 历史版本 | 特别版：空间光感、封面手感、封面聚焦、液态玻璃背景、迷你播放器氛围底 |
| `1.2.1` | 历史版本 | 综合体验收尾 |
| `1.2.0` | 历史版本 | 主题页升级 |

## 1.2.5 · A1 主壳一体与权限精简（2026-12-30）

- 用户拍板大改版三小项：A1 按对比示意图做、A4 律动光感先出实验版预览（正式版暂未加入）、删除替换宿主窗口/托盘图标模块；版本号仍 `1.2.5`，不发布市场。
- **减权限 `appIcons`**：`entry.mjs` 移除 `syncAppIcons` / `appIconLease` / 权限注册项 / `link.prefs.appIcon` 默认值与状态上报，`manifest.json` 移除 `appIcons` capability 与 `app.icons` feature；删除 `AppearanceHostPage` 开关、`AppearanceCenter` 状态文案与 `HmAppearanceCatalog` 搜索索引；移除不再使用的 `assets/tray-icon.png`（`app-icon.png` 仍作插件图标保留）。启动弹窗权限由 5 条减为 4 条，仍同轮并发一张清单。
- **A1 主壳一体（两版同步，`entry.mjs`）**：新增 `syncShellSurfaceStyles` + `shellSurfaceRules(dark)`，仅在华为音乐主题生效时通过 `ui.styles.registerRule`（priority 60）下发暖色规则：深色 `shell.sidebar #211d1b` / `shell.playerbar #26211f` / 歌曲行 `state:{hovered:true}` `#302623`，浅色对应 `#f6f1ef` / `#fbf6f4` / `#f3e8e5`。不覆盖标题栏避免接缝，不改非悬停与当前播放行背景（原生 `Theme.selected` 完整保留）。监听 `appearance.changed` 跟随主题与深浅色切换，主题不生效或 `deactivate` 时全部 `dispose` 还原。
- **规则文档更新**：按用户「权限可增可减、符合主题定位即可」的新规更新 `VERSIONING.md` / `README.md` / `manifest.changelog`（删掉旧的「权限不增不减」表述，简介不变）；两版 `entry.mjs` 同源锁定。

## 1.2.5 · 极窄歌词带渐隐修正（2026-12-30）

- 极窄档（F 第 2 档）真机验收发现窄歌词带（高 86px）文字被 `HuaweiLyrics` 默认上下渐隐（64/88px）压暗。给 `HuaweiLyrics.qml` 新增 `edgeFadeTop: 64` / `edgeFadeBottom: 88` 属性（默认与原硬编码一致，主歌词列表现完全不变），`narrowLyricsStrip` 覆盖为 `14` / `20` 并把当前行锚点从 `0.36` 调为 `0.32`，使当前行满亮度停靠在窄带明亮区。两版同步修改、文件字节同源；版本号仍 `1.2.5`，不发布市场。

## 1.2.5 · F 宽松档断点回调（方案 A）（2026-12-30）

- 用户实机反馈原非最大化窗宽（物理 1665px，逻辑 viewW≈1332）下封面/播控与歌词整体左移。原因是该窗宽落入原均衡档 `1000–1400`（左内距 10.5%→7%、歌词间距 8.5%→5%、封面收窄）。经确认采用方案 A：宽松档门槛由 `viewW >= 1400 && viewH >= 640` 下调为 `viewW >= 1200 && viewH >= 600`。
- 调整后日常非最大化窗宽与最大化均命中 0 档原经典几何（与合并前像素级一致）；均衡档只接管 `viewW 1000–1200`（或高度 560–600）中窄窗；极窄单栏与紧凑歌词带不变。双版同步修改，`check.ps1` 阈值断言同步更新。版本号仍 `1.2.5`，不发布市场。

## 1.2.5 · 合入实验版验证通过的 D（预设文本码）与 F（三档自适应）（2026-12-30）

- 用户在实验版试用后拍板「D/F 可以合入正式版」，同时明确暂不发布市场。版本号仍 `1.2.5`，简介、`manifest.changelog` 与权限清单未动。
- **D 预设文本码合入正式版**：`AppearanceCenter.qml`、`AppearanceThemePage.qml`、`HmAppearanceCatalog.qml` 与实验版字节同源——外观中心新增默认折叠的「预设文本码」卡片（导出当前组合 / 全选复制 / 粘贴导入自动避重名与字段清洗 / 坏码明确提示），预设行「⋯」菜单新增第 5 项「导出文本码」，搜索支持 `预设文本码` 与别名 `wbm`。纯 QML 实现，不新增权限。
- **F 三档自适应合入正式版**：`PlayerLyricsColumn.qml` 与实验版字节同源；`PlayerSkin.qml` 精准合入 `viewW`/`viewH`/`layoutTier` 三档（宽松 `≥1400 且 ≥640`、均衡 `1000–1400 且 ≥560`、极窄 `<1000 或 <560`）、各档封面边长与左内距（10.5% / 7% / 居中）、歌名字号与底部紧凑歌词带 `narrowLyricsStrip`（底部余量 ≥104px 才显示，不压五键播控）。
- **视觉沙盒保持隔离**：实验版专属光效与动效（页面顶部 rim light、封面 E10–E12 双缘镜面高光、音量/换肤/收藏/倍速按压微缩、`detailAccent` 点缀以及 `HmStyle`/`HuaweiControls`/`PlayerBackdrop` 的视觉层差异）**不进入正式版**，正式版保持原华为红视觉。两版差异文件从 10 个收窄至 6 个（`CHANGELOG.md`、`manifest.json` 与 4 个视觉层 QML）。

## 1.2.5 · 批次 3：接入宿主主题设置继承 `appearance.settingsInheritance`（2026-12-30）

- 契约依据：核对宿主 v0.1.17 官方 `docs/plugin-sdk.md` 与源码（`PluginPackage.cpp`、`EchoPluginAppearance.cpp`、`ThemeSettings.cpp`、`ThemeProfiles.cpp`），确认 `appearance.settingsInheritance` 属于 `manifest.requires.features` 兼容特性（不是权限、不进授权弹窗），对应 `extends` 与 `settingsSections` 继承机制；0.1.17 `ctx.supports("appearance.settingsInheritance")` 返回 `true`。
- 落地内容（两版 `entry.mjs` 同步同源、两版 `manifest.json` 各加 1 条 feature）：
  - `THEME_DEFINITION` 声明 `extends: "echo"`，`type` 保持 `"default"` 静态分组；显式保留 5 个 `settingsSections`（`colorMode / backgroundShade / transparency / windowFrost / floatingFrost`），不引入 Echo 的 `accent / atmosphere / panelOpacity` 以免覆盖华为红、背景与面板不透明度。
  - 传给宿主注册的 `defaults` 改由 `themeHostDefaults()` 生成：背景遮罩、透明度、窗口/弹出层毛玻璃 4 项从宿主 Echo `schema.defaults` 继承（合并结果与原 `0 / 0 / false / false` 完全一致）；`colorMode` 显式保留 `"inherit"`，防止 `defaultMode: "dark"` 把 schema 默认推成 `"default"`（接管宿主深浅色）。
  - `registerThemeSafely` 支持运行期 `ctx.supports("appearance.settingsInheritance")` 探测，并提供三级回退：`extends + settingsSections` → 仅 `settingsSections`（去 `extends`）→ 旧协议（去标准块与 `extends`），任何情况下都不丢主题卡片。
- 离线校验：模拟宿主合并 `schema.defaults + plugin.defaults` 后与旧默认值逐项一致，`colorMode` 为 `inherit`；正常、无 supports、注册拒 extends、拒全部三种路径回退结果符合预期。版本号仍为 `1.2.5`，简介、`manifest.changelog`、权限清单均未改，未发布市场 / 未推 GitHub。
- 说明：批次 2 的 D（预设文本码）与 F（三档自适应）目前仍只在实验版，正式版布局与外观中心 QML 保持原样；本批 B 属共享 `entry.mjs` 注册声明，按同源锁定规则两版同步。

## 1.2.5 · 鸿蒙 7 底色对齐与实验版沉浸光感

### 卸载闪退修复（2026-12-29）

针对用户反馈「卸载插件时宿主卡死、闪退并重启」，两版同步处理（版本号仍为 1.2.5、简介与权限未动、未发布市场）：

- **根因（宿主 0.1.17 缺陷）**：宿主 `EchoPluginAppearance::setOverride` 在权限回收信号 `permissions.revoked` 的回调中捕获了裸 `this` 并读取 `m_scope.installationId()`。卸载时 `PluginRuntimeMutation::removeEntry` 在销毁插件上下文后调用 `permissions.forgetInstallation()`，逐条 `revoke` 触发该回调，访问已释放的 `EchoPluginContext`，与崩溃转储 `b87ae656-…dmp`（`0xC0000005`、`QString` 拷贝、`"appearance"` 字符串比较、`PluginPermissionStore` 栈帧）一致；已核对宿主 main（`0a88c3df`）仍未修复。
- **复现与定位**：仅在「浮层材质联动」开启并真正拿到 `appearanceOverride` 租约时稳定复现——旧安装的 `link.prefs.hostGlassLink` 为 `false` 时卸载均成功；在插件设置 → 宿主联动开启开关、状态摘要显示「浮层材质：已生效」后卸载，宿主日志停在 `Deactivated/Disabled`、无 `management finished`，进程立即退出。关闭开关不产生租约时卸载正常。
- **修复**：`entry.mjs` 新增 `HOST_GLASS_LINK_SAFE = false` 安全门，暂停 `ctx.appearance.setOverride("huawei.link-glass", …)` 调用（不再创建 `appearanceOverride` 租约），并把 `linkSupport.appearance` 置为 `false` 让「宿主浮层材质联动」开关置灰；若旧数据里 `hostGlassLink` 仍为 `true`，宿主联动页状态摘要显示「浮层材质：不支持」，状态卡下方红字提示「当前宿主版本的浮层材质接口存在卸载闪退缺陷，已暂停浮层材质联动（等待宿主修复）」。两版 `entry.mjs` 保持同源一致。
- **验证**：`check.ps1` 全量通过；实验版实机安装并授权，主题选中、状态确认「浮层材质：不支持」与提示文案，卸载后宿主日志出现 `management finished success=1`、插件目录移除且宿主进程保持存活；等待宿主修复后可把 `HOST_GLASS_LINK_SAFE` 改回 `true` 并在实机复测「开启联动 → 卸载」无崩溃后再恢复开关。

### 终极大版本批次 0–5（2026-12-29）

按《华为音乐主题插件·终极大版本升级规划》批次推进，版本号保持 `1.2.5`，不新增权限、不恢复已删模块、未发布市场：

- **批次 0 冻结基线**：改动前整工程完整备份并记录双包 MD5 与 37 项校验结果。
- **批次 1 P0 修复**：`entry.mjs` 遗留 `PLUGIN_VERSION` 由 `1.2.4` 修正为 `1.2.5`；抽出 `COLOR_MODES` / `PERFORMANCE_MODES` 常量；`skinDefaults`、`validateSkin`、`normalizePreset` 补 `coverAccentOn`，播放页「恢复默认」会关闭封面副色；`cleanPatchPart(part, scope)` 按主题 / 皮肤默认键白名单过滤写入，旧配置里的 `matteTint` / `glass` 等已移除字段不再回写。两版 `entry.mjs` 继续同源。
- **批次 1 播放页兜底**：新增 `resetFogColors(animate)`；无封面、取色全透明或 Canvas 抛错时回到固定暖深灰 `#453d38 / #322e2c / #2a2829`；清理 `HmModal.qml`、`HmStyle.qml`、`QueuePanel.qml` 中过期注释。
- **批次 2 视觉 token 与对比度**：`HmStyle.qml` 增加页面底色、天光、页面遮罩、迷你播放器底色与遮罩、播放页雾色 / 场景兜底 / 顶部压暗、进度轨道与已播段、浅底文字等 token；`ThemeBackdrop.qml`、`MiniAmbient.qml`、`AppearanceCenter.qml`、`HmCloseButton.qml`、正式版 `HuaweiControls.qml` 改用 token。`MiniAmbient.qml` 修复未绑定 `amb.dark` 的问题；实验版恢复原有半透明进度轨道 `#4dffffff / #30ffffff`。`check.ps1` 扩展正文 / 副文字 / 强调文字在浅深与页面 / 卡片 / 迷你底上的对比度检查，最低 4.83:1。
- **批次 3 拆分与减重**：新增 `HmAppearanceCatalog.qml`（整套预设、歌词预设、35 项设置搜索索引）与 `HmPlayerCatalog.qml`（音质简称与音质选项配色表），由 `AppearanceCenter.qml` 与两版 `PlayerSkin.qml` 引用；`QueuePanel` 改为 `Loader { source: "QueuePanel.qml" }` 懒加载，`PlayerSkin.qml` 的 `queueLoader.onLoaded` 绑定 `player / playlist / plugin` 并关闭 `glass`；`QueuePanel.qml` 的 `player` 改为可空属性以配合懒加载。随后外观中心四页（主题氛围 / 播放页与歌词 / 性能 / 宿主联动）拆为 `AppearanceThemePage.qml`、`AppearancePlayerPage.qml`、`AppearancePerformancePage.qml`、`AppearanceHostPage.qml`，播放页进一步拆出背景取色层 `PlayerBackdrop.qml`、右列歌词 `PlayerLyricsColumn.qml`、封面聚焦层 `PlayerCoverFocus.qml` 与音质浮层 `PlayerQualityPopup.qml`；文件数由 81 增至 91，QML 由 29 增至 39。
- **批次 4 实机回归与修复**：中间包实机加载暴露新目录组件 `AppearanceCatalog` 与宿主内置 `EchoMusic.Theme.AppearanceCatalog` 重名，导致插件设置弹窗空白（日志 `Owned by ThemeStore`）；将本地组件改名为 `HmAppearanceCatalog.qml` / `HmPlayerCatalog.qml` 并更新引用后，实验版与正式版分别在宿主 0.1.17 覆盖安装，授权弹窗仍只有一张；四个设置页签、设置搜索、播放页、播放队列均实机通过；补齐四页与播放页四组件拆分后，两版再次覆盖加载，四页签渲染、设置搜索、播放页背景与歌词、音质浮层、懒加载队列均正常，日志无新增 QML 报错。
- **批次 5 文档与校验**：同步 README 文件结构、VERSIONING 范围、CHANGELOG、两版 manifest 更新日志；`check.ps1` 增补文件数 / QML 数、目录组件引用、队列懒加载、去重命名与配置默认值断言；重新打包并回读逐文件比对。未执行市场或 GitHub 发布。

### 前期：底色对齐与实验版沉浸光感

按用户批准的《HarmonyOS 7 系统底色与沉浸光感调研（供 1.2.5 参考）》落点推进（版本号 1.2.5、简介与权限未动、未发布市场）：

- **主题与界面色板（两版）**：`entry.mjs` 浅色页底 `#F1F3F5` + 卡片 `#FFFFFF`，深色页底 `#000000` + 卡片 `#191A1C`，浮层 `#191A1C → #202224 → #2E3033`；`HmStyle.qml` 强调红统一为系统警示红 `#E84026`，文字层级改为中性灰阶（`#E6E6E6 / #B8B8B8 / #999999`），旧暖紫灰全部替换；21 个设置图标 SVG 描边同步 `#E84026`。
- **主题页与迷你播放器**：`ThemeBackdrop.qml` 深色页底近纯黑、浅色 `#F1F3F5`，页顶天光与红色余光收弱；`MiniAmbient.qml` 深色三段 `#1F2124 → #191A1C → #121315`、浅色 `#FFFFFF → #F7F8FA → #EEF0F2`；`AppearanceCenterSettings` 弹窗内容底改 `#191A1C / #FFFFFF`，浅色中性文字 `#1A1A1C / #66696C`。
- **播放页（两版 `PlayerSkin.qml`）**：深色背景改为**封面沉浸暖深灰**，对齐华为音乐原生播放页而非系统设置页纯黑：深色 `fogTone` 参数改为饱和度 0.62 / 亮度上限 0.59 / 混入近黑 12%，取消整页黑蒙层（`fogVeilDark` 0）；顶部取上半区均值作封面光晕（0→8%），中段取全图均值 ×0.50 落暖深灰（42%），底色取下半区均值 ×0.55 收暗（100%）；顶部只剩约 9% 轻压接窗口栏；8×8 上下半区取色保留。正式版保持中性灰进度、不加漂移/品牌柔光呼吸，实验版继续保留顶部品牌柔光、漂移色带与封面镜面高光；无封面/关闭变色时的兜底底色与默认雾色同步改为暖深灰 `#2D2B2A`，不再落回近黑。
- **正式版播放进度与背景取舍**：已播段改中性灰渐变 `#B9BEBD → #D6D9D8 → #F4F6F5`，轨道 `#3C3B39`，悬停整体提亮；背景按用户反馈同步实验版 8×8 双区取色与新版暖深灰参数，但不加入实验版的漂移色带、品牌柔光呼吸与封面副色点缀；实验版红进度与既有动效不变。

- **正式版克制处理**：同一套轻玻璃参数在正式版只保留 0.18 顶缘亮边与 0.06 轻高光，浮层磨砂强度维持 0.13 / 0.08 / 0.05，不引入新的漂移或呼吸动效；底栏继续交还宿主原生，不叠画玻璃底托。
- **更新日志排版**：两版 `manifest.json` 的 `changelog` 从长串分号句改为「标题 + 分组短句 + 项目符号（•）」分节排版，并写入 1.2.5 本轮内容。
- **强调红文字可读性**：`HmStyle` 新增 `accentText`（深色 `#FF7A66` / 浅色 `#C2341E`），仅用于外观中心提示与当前标记、下拉选中项、直播标签、侧栏词标等小号强调文字；填充、图标、进度、焦点环继续使用 `#E84026`，深底/浅底对比度均不低于 4.5:1。
- **封面沉浸背景固定开启**：按用户要求移除外观中心「播放页与歌词」里的「专辑哑光变色」开关、设置项搜索条目与整套预设中的 `matteTint`；`PlayerSkin.qml` 的 `matteTintOn` 固定为 `true`，旧配置里保存的 `matteTint:false` 不再生效，无封面时回退暖深灰 `#2D2B2A`。
- **预览图与发布前校验**：`assets/preview.jpg` 改为 1.2.5 封面沉浸暖深灰（顶部光晕）配色；`check.ps1` 增补轻玻璃参数、强调红与对比度、更新日志分组排版、两版差异白名单语义断言，`pack.ps1` 打包后回读 zip 逐文件比对源文件；未执行市场发布。
- **深浅色模式默认跟随软件设置**：`entry.mjs` 的 `themeDefaults.colorMode` 与预设兜底默认值由 `default` 改为 `inherit`，宿主「设置 → 界面与外观 → 深浅色模式」默认不再被主题接管，可直接调节宿主与主题主界面；`AppearanceCenter.qml` 恢复主题氛围默认与下拉兜底同步改为 `inherit`。主题设置与宿主标准控件仍保留主题默认 / 跟随系统 / 浅色 / 深色选项；播放页按约定继续固定深色，不随深浅色切换；`check.ps1` 增加两版默认值与预设兜底断言。

## 1.2.4 · 下拉选择按钮点击收起修复

针对用户录屏指出「我们自己的选择按钮点上去收不回去，宿主原生的一点就能收起」问题（两版同步；版本号仍 1.2.4、简介/权限未动、未发布市场）：

- 原因：`CenterChoiceRow` 下拉和预设「⋯」菜单的 `Popup` 用了 `CloseOnPressOutside`，按下触发按钮时弹层先被判定为“点了外面”而关闭，松手后按钮的 `onClicked` 又把它重新打开，表现为再点按钮收不回去。
- 修复：两处 `closePolicy` 改为宿主 `EchoSelect` 同款的 `Popup.CloseOnPressOutsideParent`，按下触发区域不再先关闭，松手时 `onClicked` 正常切换展开/收起；点击弹层外部仍会关闭，Esc、键盘与选项选择逻辑不变。
- 验收：`check.ps1` 17 项通过；正式版实机在「主题中心 → 华为音乐 → 主题设置」合并弹窗中验证「一键套用预设」点开后再点按钮可正常收起，预设「⋯」菜单同样可收起；不改用户设置。

## 1.2.4 · 设置按钮统一为宿主原生组件

针对用户通过录屏指出的「我们的按钮和宿主原生按钮不统一」问题（两版同步；版本号仍 1.2.4、简介/权限未动、未发布市场）：

- 三处设置页（主题设置弹窗、播放页皮肤设置、华为外观中心）的按钮全部换成宿主原生组件：「保存当前 / 保存改名 / 保存中…」改用原生强调色淡底按钮（不再实心红底白字）；「已保存 N 个预设」「撤销」「应用」「⋯」「恢复默认联动」「恢复本页默认」「打开设置」改用原生中性 / 淡强调软按钮，统一高度、圆角 6、字号与禁用态，悬停 / 按压与无障碍交给宿主组件。
- 预设名称输入框改为宿主原生文本输入风格（高 36、圆角 6、5% 墨色底，聚焦 7% 墨色 + 红描边，字号 13）。
- 下拉框 `CenterChoiceRow` 对齐宿主原生填充下拉：高 36、圆角 6、五态底色（打开 12% 强调、按压 14%、悬停 10%、静息 5% 墨色），打开时文字与外框转强调色、箭头旋转 180°；浮层改为 10px 圆角实色底 + 1px 描边，选项高 36、圆角 6、字体 13 semibold，选中项淡强调底 + 强调色文字 + ✓，不再透出下层按钮残影；键盘 ↑↓ / Enter / Esc 与读屏保持不变。
- 验收：`check.ps1` 17 项通过；正式版实机安装 Active，主题设置页实机确认新按钮、输入框、下拉框与浮层外观正常，下拉展开无叠影，日志无新增 QML 报错。

## 1.2.4 · 设置下拉框空白与误勾选修复

针对三处设置入口（主题设置、播放页皮肤设置、华为外观中心）里下拉选项在手动微调后显示异常的问题（两版同步；不改版本号、简介与权限）：

- `CenterChoiceRow` 现在区分「命中选项」与「自定义组合」：当 `一键套用预设`、`排版预设` 等下拉的当前值不匹配任何内置选项（如用户手动调过透明度/毛玻璃）时，下拉框固定显示「自定义」，不再整格空白；浮层里也不会再把第一项误打勾。
- 去掉了点击下拉框后残留的红色聚焦描边，改为与宿主原生填充下拉一致的按压/展开态底色变化；键盘 ↑↓ / Enter / Esc 与读屏描述保持不变，且无选中项时方向键正确从首项 / 末项开始。
- 三处设置入口共用同一套 `AppearanceCenter` 与 `CenterChoiceRow`，修复自动同步到主题设置、播放页皮肤设置与华为外观中心。

## 1.2.4 · 我的预设默认折叠并收成紧凑单行

针对「我的预设」卡片仍占掉两行设置高度、挡视线的问题（两版同步；不改版本号、简介与权限）：

- 已保存预设列表默认折叠，只在「我的预设」标题行右侧显示轻量按钮「已保存 N 个预设 ▾」；默认视图里输入框下方直接进入下一节设置，不再长期占位。
- 点开后在 46px 单行里显示：左侧只留名称（当前预设带「当前」小标与左侧红条），右侧只留「应用」和「⋯」两个按钮；移除色条与摘要行，行间改为细分割线；保存新预设后自动展开一次便于确认。
- 改名、复制一份、覆盖当前设置、删除预设四个操作收进「⋯」临时菜单；覆盖与删除保留二次确认，支持 ↑↓ / Enter / Esc 与读屏操作，菜单关闭后自动清掉确认状态。
- 嵌入宿主时 `CenterCard` 底部额外留白归零，预设行与下一节「主题页 · 光感与品牌」间距回到与其它分组一致。
- 插件管理页设置弹窗的包装层补 `#1e1d1f` / `#f5f3f4` 实底圆角背景，弹窗内容不再透出底层插件卡片；宿主主题设置与皮肤抽屉由宿主提供底板，不改动。
- `check.ps1` 17 项全部通过；正式版实机确认预设行、更多菜单、改名入口、主题设置内嵌段与插件管理弹窗底景正常。

## 1.2.4 · 设置界面统一为宿主原生风格

针对「华为音乐外观中心」「宿主主题设置里的华为设置页」「播放页换肤的皮肤设置」三处观感不一致的问题，把三处共用的设置组件与外观中心整体统一到宿主「主题设置」的标准元素组风格（两版同步；不改版本号、不改简介、不新增权限、不发布市场）：

- 页签与搜索：顶部页签从红底分段胶囊改为纯文字 + 选中项底部红线；搜索框改为中性填充圆角 10，聚焦才显示红描边。三处设置入口现在使用同一套标题、行高、字重与强调色。
- 行内控件：`CenterSwitch` 去掉行首图标，统一为左侧标题/说明 + 右侧 46×26 胶囊开关；`CenterChoiceRow` 改为宿主同款右侧填充式下拉框（高 38、圆角 10、右侧箭头），点击展开与下拉框等宽的选项浮层，支持 ↑↓ / Enter / Esc 与读屏；`HmSlider` 改为宿主同款细轨道 + 白色圆钮 + 右侧数值，窄面板自动改为上行标题数值、下行通栏轨道；`CenterColorRow` 改为中性填充的「更改」按钮 + 幽灵「恢复默认」。窄抽屉（播放页皮肤设置）自动上下排。
- 分组与按钮：`CenterCard` 在嵌入宿主时完全透明、不再有圆角卡片底、描边和逐行分隔线，用留白与统一行距分组；宿主联动页由两列卡片改为单列三组「播放与歌词 / 窗口与悬浮 / 华为外观联动」；「更多宿主设置」、联动「恢复默认联动」、「恢复本页默认」以及我的预设行内「改名 / 复制 / 覆盖 / 应用 / 删除」全部换成宿主同款中性填充圆角按钮，预设行保留不透明底色、淡红当前标记与左侧红条。
- 清理：删除改装后不再引用的 `icon-grid.svg`；`check.ps1` 17 项全部通过（含两版 entry 同源、29 个 QML 语法校验、38 个图标引用完整）。

## 1.2.4 · 主题归类调整

- 主题定义 `type` 由 `dynamic` 改为 `default`（宿主把 `default` 归入「静态」分组，对应 Echo Fantasy / 液态玻璃等静态插件主题；两版 `entry.mjs` 同源同步），宿主主题中心里「华为音乐」从「动态」分组移到「静态」分组；视觉、组件、设置项和播放页皮肤均不变。

## 1.2.4 · 外观中心「我的预设」挡视线修正

针对宿主开启「窗口毛玻璃」时，设置弹窗里的「我的预设」输入框与已保存预设行透出底层页面彩色卡片、整行红底过亮的问题，只调外观中心的预设区域（两版同步，不改版本号、不新增权限）：

- 预设名称输入框改用固定不透明底色（深色 `#1c1719` / 浅色 `#f2eef0`），毛玻璃下不再透出底层封面与彩色卡片。
- 已保存预设行改用不透明中性卡片底（深色 `#211d1f` / 浅色 `#f7f4f5`）；当前预设仅保留很淡的红色底（深色 `#2c2022` / 浅色 `#fdf1f0`）、柔化红描边和左侧一条 3px 红条识别，去掉整行红色水洗高亮。
- 把当前预设的「当前」状态从操作按钮挪到预设名称右侧的小标签，当前行不再重复占一个「当前」按钮位置，行内操作更少、预设摘要可读宽度更宽。

## 1.2.4 · 模块升级第四批（QML 组件拆分 / 宿主 0.1.17 新接口评估 / 实验版 E12 双缘镜面）

本轮收尾路线图剩余项，不改版本号、不新增权限、不发布市场。

- 外观中心拆分（`qml/AppearanceCenter.qml`，两版）：把 `CenterCard / CenterSwitch / CenterChoiceRow / CenterColorRow` 四个内联组件抽成同目录独立 QML 文件，统一通过 `required property var host` 读取外观中心的 `uiStyle / uiMotion / accentRed / fg / sub / dark / hmFont / flatSurface / highlightKey / motionAllowed` 等状态；`AppearanceCenter.qml` 由约 3439 行降到约 2970 行，43 处实例统一传入 `host: root`。同步删除从未被实例化的死代码 `CenterChips`（89 行），并把组件说明注释随文件迁移。
- 队列面板拆分（`qml/QueuePanel.qml`，两版）：把内联悬浮提示 `HoverTip` 抽为 `qml/QueueHoverTip.qml`，两处使用点改为 `QueueHoverTip { host: root }`；`QueuePanel.qml` 由 2121 行降到约 2092 行，仍是宿主 `queue` 命令不可用时的回退面板，未删除。
- 宿主 0.1.17 新接口评估（只读结论，不启用未知能力）：`ui.styles.registerRule` 在当前 SDK 契约中只有通用规则注册接口，未提供新角色枚举或按行状态选择器，继续沿用现有 6 个稳定角色（`control.badge`、`control.tag`、`song.row`、`panel.floating`、`control.iconButton`、`mini.panel`），不猜测注册新角色；`appearance.settingsInheritance` 只出现在 feature 清单中，没有对应方法/属性契约，本机宿主安装目录也无 SDK 文档，本轮保持不开启，避免运行时报错。
- 实验版 E12 · 双缘镜面（仅 `exp/qml/PlayerSkin.qml`）：在封面底部 28% 区域补一道与顶缘 E11 呼应的回光细边，默认很淡、悬停/按压提亮；开启「封面副色点缀」后随 `detailAccent` 着色，与顶部镜面高光成套。正式版不动。
- 静态校验：`check.ps1` 17 项全部通过（两版 `entry.mjs` 同源哈希 `2F4966F19FC4F3B51E4D1F27914D9D2D`，QML 语法校验覆盖 29 个文件）。

## 1.2.4 · 模块升级第二、三批（性能收口 / 无障碍键盘 / 实验版封面副色质感）

本轮按模块路线图第 2～3 批落地，不改版本号、不新增权限、不发布市场；正式版保持克制，新质感仅进实验版。

- 播放页性能收口（`qml/PlayerSkin.qml`，两版）：省电 / 减少动效时播放页背景色雾不做 520ms 交叉淡化，取色结果直接落位；离开播放页时停止未完成的切色过渡并立即提交结果；8×8 / 4×4 封面取色 Canvas 仅在有封面、已开专辑哑光变色且页面活跃时重采，关闭变色或页面失活时不再空转，回到前台补采一次。
- 动效开关统一收口（`qml/PlayerSkin.qml`、`qml/HuaweiControls.qml`、`qml/AppearanceCenter.qml`、`qml/HmSlider.qml`，两版）：所有悬停颜色、透明度、宽度、缩放过渡补齐 `enabled` 门控；省电档或宿主关闭全局动效时直接落位，不再跑无意义补间。
- 播放页键盘与读屏（`qml/PlayerSkin.qml`、`qml/HuaweiControls.qml`，两版）：音质徽章、音量 / 换肤 / 收藏 / 倍速、歌名 / 歌手、音质浮层各档位、播放模式 / 上一首 / 播放暂停 / 下一首 / 队列按钮、进度条全部支持 Tab 聚焦 + 空格 / 回车激活，进度条支持 ← / → 每次步进 5 秒，音质浮层 Esc 关闭；焦点态有可见提亮或描边，读屏可朗读完整名称。
- 外观中心键盘与读屏（`qml/AppearanceCenter.qml`，两版）：搜索框补 `EditableText` 角色与操作说明；清空搜索按钮、搜索结果行、全局撤销按钮、保存 / 改名 / 复制 / 覆盖 / 应用 / 删除预设按钮全部可 Tab 到达、空格 / 回车触发并显示红色焦点环；结果行支持 ↑↓ 切换选中、Esc 清空并把焦点送回搜索框。
- 滑块读屏动作（`qml/HmSlider.qml`，两版）：补 `Accessible.onIncreaseAction / onDecreaseAction`，读屏可直接增减数值。
- 实验版 E11 · 封面副色质感（仅 `exp/qml/PlayerSkin.qml`）：开启「封面副色点缀」后，封面顶部镜面高光和描边一起跟随封面副色着色；关闭时保持原白色高光，正式版不动。
- 静态校验：`check.ps1` 17 项全部通过（两版 `entry.mjs` 同源哈希 `2F4966F19FC4F3B51E4D1F27914D9D2D`、manifest、图标引用、node 与 qmllint）。

## 1.2.4 · 模块升级第一批（搜索 2.0 / 预设撤销 / 联动状态中心 / 工程校验）

本轮按模块路线图第 0～1 批落地，不改版本号、不新增权限、不发布市场。

- 设置搜索 2.0（`qml/AppearanceCenter.qml`）：搜索框支持 ↑/↓ 移动选中项、回车跳转当前选中项、Esc 清空，结果行显示选中描边与无障碍选中状态；新增 Ctrl+F 聚焦并全选搜索框；结果计数文案同步提示键盘操作。
- 预设/恢复默认可撤销（`qml/AppearanceCenter.qml`）：应用整套预设、歌词排版预设、我的预设，或在主题氛围 / 播放页与歌词 / 性能页点「恢复本页默认」时，先在内存中记录应用前快照；顶部出现「撤销」条，10 秒内可一键还原主题与皮肤配置，不写额外存储、不新增权限；撤销失败自动回读实际配置。
- 宿主联动状态中心（`entry.mjs` + `qml/AppearanceCenter.qml`）：`huawei.link-read` 新增 `themeActive`，联动页顶部集中显示封面兜底 / 应用图标 / 浮层材质当前状态（已生效、未开启、未授权、不支持、待启用主题）；新增 `huawei.link-reset` 与「恢复默认联动」按钮，一键复位为封面兜底开、应用图标关、浮层材质关；状态卡同时显示联动错误提示（红字）。
- 工程校验（`check.ps1`）：新增静态校验脚本，一次检查两版 `entry.mjs` 同源、manifest 版本 1.2.4 与固定简介、QML 引用齐全、SVG 图标无缺失/无未引用、`node --check` 与 `pyside6-qmllint` 语法校验。
- 素材清理：删除无引用的 `assets/icon-prism.svg`（正式版 / 实验版同步）。
- 宿主主题生效判定与联动租约修复（`entry.mjs` + `qml/AppearanceCenter.qml`）：`hostGlassThemeActive` 同时检查 `selectedTheme` 与宿主 0.1.17 的 `extensionTheme / extensionSkin`；`syncHostGlass` 改用 `operationOutcome` 捕获并展示失败原因，租约 `active=false` 时释放后重建；修正设置页 `linkActive("hostGlassLink")` 映射到后端 `active.hostGlass` 的键名错位，修复浮层材质已实际生效却一直显示「待生效」的问题（实机确认显示「已生效」）。
- 正式版与实验版同步：仅 `AppearanceCenter.qml` 共同片段更新，保留实验版页签高光差异；`entry.mjs` 两版同源。

## 1.2.4 · 适配宿主 0.1.17（主题标准设置项）

宿主 0.1.17 开放了主题标准设置项（`settingsSections`）、按主题独立保存外观，并支持 `backgroundShade`、`colorMode` 等标准键；本插件按新契约接入，同时保留旧协议回退。

- `manifest.json`：`requires.hostVersion` 由 `>=0.1.15` 提到 `>=0.1.17`，`features` 增加 `appearance.themeControls`，新增一行 `changelog`。
- `entry.mjs`：`themeDefaults` 增加 `colorMode`（默认 `default`）、`backgroundShade`（默认 0）、`transparency`（默认 0）、`windowFrosted`、`floatingFrosted`；`validateTheme` 对这几个键做取值校验（枚举 / 0–85 整数 / 0–100 整数 / 布尔），未知键仍放行。
- `entry.mjs`：`THEME_DEFINITION` 增加 `settingsSections: ["colorMode","backgroundShade","transparency","windowFrost","floatingFrost"]`，并显式声明 `settingsOrder: "hostFirst"`（省略该字段会被宿主判 `Invalid settingsOrder` 拒绝整份主题定义），宿主「外观设置」里标准控件排在插件自定义外观中心之前。注册改为 `registerThemeSafely()`：宿主不接受新字段时自动剥掉 `settingsSections` 与标准键按旧协议重注册，主题不会因新字段整块消失。
- `entry.mjs`：`syncHostGlass()` 不再硬写 `material.floatingFrosted: true`，只调模糊半径、填充透明度与浮层底色参数——用户关掉「弹出层毛玻璃」后不会被联动强行打开。
- `entry.mjs`：我的预设（`normalizePreset`）纳入标准键，套用预设时深浅色、遮罩、毛玻璃一起还原。
- `qml/AppearanceCenter.qml`：插件管理页的完整设置入口里，主题氛围页新增「外观模式与遮罩」卡（深浅色分段选择 + 背景遮罩滑杆 0–85），「恢复本页默认」一并归位到 `default / 0`；宿主「主题设置」入口（`hostPanel` 且仅开放「主题氛围」页）由宿主标准控件接管深浅色 / 遮罩，插件用 `hostStandardTheme` 隐藏同名卡片与「恢复本页默认」里的标准键，避免同一弹窗出现两套重复控件；宿主联动页两个毛玻璃开关从「直写宿主全局 `appearance`」改为随主题保存，文案与「宿主浮层材质联动」的依赖关系同步说明；设置搜索新增「深浅色模式」「背景遮罩」两项并更新毛玻璃两项标题。
- `qml/ThemeBackdrop.qml`：主题皮肤激活后主界面背景由本插件绘制（宿主 `ThemeBackground` 里的 `themeBackgroundShade` 不再参与渲染），新增 `themeBackgroundShade` 层按宿主同一算法补齐背景遮罩（深色压黑 / 浅色压白，透明度 = backgroundShade/100），并随宿主标准项实时联动。
- `qml/PlayerSkin.qml`：新增 `playerBackgroundShade` 层，按同一算法给播放页自绘背景补压暗（播放页固定深色底，恒为黑色叠加）。
- `qml/ThemeSettings.qml`：监听宿主 `configuration.changed`，重新读取 `huawei.config-read` 快照，宿主标准项改动后外观中心的预设判定与回显保持同步。
- 实机验证（EchoMusicNext 0.1.17）：主题设置弹窗顶部正常渲染「深浅色模式 / 背景遮罩 / 窗口透明度 / 窗口毛玻璃 / 弹出层毛玻璃」；拖动背景遮罩写入 `huawei-music.json` 并联动主界面与播放页；切换深浅色模式即时生效。
- 正式版与实验版同步：`entry.mjs`、`manifest.json`、`README`、`VERSIONING`、`CHANGELOG` 与 `ThemeBackdrop.qml`、`ThemeSettings.qml` 两版一致，差异仍只在 4 个 QML 视觉层（`AppearanceCenter`、`PlayerSkin`、`HmStyle`、`HuaweiControls`）。
## 1.2.4 · 视觉修订（浅色专用色板 / 遮罩压底不压光 / 预设升级 / 实验版质感层）

- 正式版 · 浅色专用色板：`entry.mjs` 浅色 `colors()`、`mini()`、`floating`、背景三段渐变与顶部强调渐变单独调色（壳层 `#efebed`、侧栏 `#f3eff1`、主区 `#faf8f9`、卡片 `#ffffff`、描边 `#e2dbe0`、强调色 `#d92b20`），`qml/HmStyle.qml` 浅色 `pal*` 语义色同步加深（页面底 `#f5f1f3`、正文 `#1c181b`、描边与悬停底色整体加深一档）；`qml/ThemeBackdrop.qml` 浅色底色改为 `#f9f6f8 → #f4f0f2 → #ebe6ea`，顶部天光由 `#b8ffffff / #48ffffff` 减至 `#8cffffff / #33ffffff`，红余光系数由 0.032 / 0.014 提到 0.05 / 0.022——浅色不再一片发白，层次与对比度更接近华为音乐原生浅色。
- 正式版 · 背景遮罩“压底不压光”：`qml/ThemeBackdrop.qml` 把 `themeBackgroundShade` 从最顶层移到天光之后、华为红余光之前，拉高遮罩只压底色，不再把余光与水印层一起压灰。
- 正式版 · 整套预设与宿主标准项成对（`qml/AppearanceCenter.qml`）：华为默认 = 红余光 45 / 品牌开 / 遮罩 0 / 透明度 0 / 关毛玻璃；通透极简 = 红余光 20 / 品牌关 / 遮罩 0 / 窗口透明度 20 / 窗口毛玻璃开 / 弹出层毛玻璃开；省电低调 = 红余光 12 / 品牌关 / 遮罩 30 / 关毛玻璃。预设判定与摘要同步纳入透明度、毛玻璃；深浅色模式不归预设管，保留用户当前选择。
- 正式版 · 我的预设升级：预设行新增三枚缩略色点（红余光强度 / 背景遮罩深度 / 是否毛玻璃），新增「覆盖」按钮用当前设置原地覆盖同名预设（保留 id 与名称）；预设快照纳入窗口透明度；设置搜索关键词同步补充。
- 实验版 · HarmonyOS NEXT 质感层：`qml/PlayerSkin.qml` 页面顶部新增 2px 边缘高光（rim light）、封面新增顶部镜面渐变高光（悬停 / 按压提亮）；`qml/HmStyle.qml` 圆角档位整体放大（弹层 24 / 弹窗 22 / 卡片 16 / 大卡片 30 / 页签 20 / 封面 26 等）。
- 后端 `entry.mjs` · `normalizePreset` 纳入 `transparency`：此前保存自定义预设时窗口透明度会被规范化过滤掉，现在随预设一并存取。
- 已知限制：宿主 0.1.17 的 `song.row` 样式接口只暴露静态属性，没有“按行状态（播放中 / 选中）”选择器，列表“正在播放行左侧红色胶囊条”需等宿主开放后再补，本轮不写死到所有行。
- 正式版与实验版同步：`entry.mjs`、`manifest.json`、`ThemeBackdrop.qml`、`ThemeSettings.qml`、`CHANGELOG` 仍一致，差异只在 4 个 QML 视觉层（`AppearanceCenter`、`PlayerSkin`、`HmStyle`、`HuaweiControls`）。
## 1.2.4 · 终极大版本收口（预设管理 2.0 / 配置容错 / 实验版质感补充）

本轮按「终极大版本」规划做收口：不改版本号、不发布市场、不碰已否决与宿主已接管项，重点补完预设管理闭环并加固预设存储读取。

- 预设管理 2.0（`qml/AppearanceCenter.qml`）：「我的预设」新增「改名」与「复制」两个动作。改名复用上方名称输入框（进入改名态时按钮文案变为「保存改名」，支持 Esc 取消、空名称与同名拦截，保留原 id 只改名称）；复制会在原预设下方生成带唯一名称的副本（超过 6 个上限时提示先删除）；「覆盖」改为二次确认（第一次点击变为「确认覆盖」并提示，3.2 秒无操作自动复位），与删除确认互斥；设置搜索关键词补充「改名 / 重命名 / 复制 / 副本」；新增控件补全 `Accessible.name` 与 `Accessible.role`。
- 预设存储容错（`entry.mjs`）：`normalizePreset` 对 `uiFontFamily`、`lyricSecondaryColor` 做去首尾空白后再截断；`normalizePresetStore` 额外兼容旧数据结构 `{ presets: [...] }`，与数组、`{ items: [...] }` 一并统一清洗。
- 审计结论：QML 中 20 处 `console.warn` 均为宿主接口失败路径的兜底提示，非刷屏日志，本轮保留；`QueuePanel.qml` 仍作为宿主不支持 `queue` 命令时的回退，`VolumePanel.qml` 为播放页音量浮层（对齐宿主 `PlaybackVolumePanel`），两者都在用，不按死代码删除；设置搜索原本已具备「过滤 + 跳转高亮」，本轮只更新关键词。
- 实验版 · 质感 2.0 补充（仅 `exp/qml/PlayerSkin.qml`）：收藏、倍速胶囊、音量图标、换肤图标补上按压缩放回弹（0.92–0.95，悬停 1.03–1.04），统一受动效开关控制；正式版保持保守不动。
- 正式版与实验版同步：`entry.mjs` 两版一致；`AppearanceCenter.qml` 仅保留实验版原有的页签高光差异；新增交互两版一致。

## 1.2.4 · 查缺补漏（浅色图标可见性 / 文案截断 / 播放模式图标 / 弹层透字）

本轮只修显示与可读性问题，不改版本号、不发布市场、不动已否决与宿主已接管项。

- 浅色模式图标不可见（`qml/AppearanceCenter.qml` + `assets/icon-locate-red.svg`、`icon-volume-red.svg`、`icon-search-red.svg`）：「设置搜索」放大镜、「歌词位置」、「音量渐变」、「桌面歌词置顶」原本复用白色 `icon-locate / icon-volume / icon-search`（`#f4efef`），在浅色弹窗白底上完全看不见，深色下也与其他红色线性图标不一致；新增对应的华为红 `*-red.svg` 版本在这些位置使用，原白色资源继续留给深色队列/播放页。
- 设置项副标题被选项胶囊挤成省略号（`qml/AppearanceCenter.qml` `CenterChoiceRow`）：如「一键套用预设」「深浅色模式」在插件设置弹窗宽度下副标题只显示前半句。现在用隐藏 `Text` 量取未换行宽度，选项行放不下时自动改为「标题 / 副标题在上、选项在下」，副标题最多两行完整显示；窄面板（<500）保持原上下排逻辑。
- 宿主联动页两列开关说明截断（`qml/AppearanceCenter.qml` `CenterSwitch`）：副标题最多行数由 2 提到 3，「窗口毛玻璃」「弹出层毛玻璃」等长说明在窄列中不再出现省略号。
- 副标题孤字换行（`qml/AppearanceCenter.qml`）：「滚轮手势」去掉「进度条上快退」中的「上」字，避免「秒」单字落到第二行；「桌面歌词置顶」副标题精简为「桌面歌词窗口保持在最前」，避免「前」字单独换行；「宿主浮层材质联动」副标题精简为「微调浮层玻璃参数，需先开启「弹出层毛玻璃」」，避免「璃）」孤悬第三行。
- 播放模式图标与文字对调（`qml/HuaweiControls.qml`）：此前 mode 0「列表循环」显示 `repeat-off`（带斜杠的不循环图标）、mode 3「顺序播放」显示 `repeat`（循环双箭头），与文字含义相反；改回「列表循环 = repeat、顺序播放 = repeat-off」，单曲循环 `repeat-once`、随机播放 `arrows-shuffle` 不变。
- 正式版与实验版同步：`entry.mjs` 两版一致；`AppearanceCenter.qml` 仅保留实验版原有页签高光差异，本轮改动两版一致；`HuaweiControls.qml` 仅改播放模式映射，保留实验版原有进度条配色与回弹差异；三个 `*-red.svg` 两版同源。

- 弹窗透字复核（不改主题 surface）：宿主 `PluginSettingsDialog` / `EchoAppearanceSettingsDialog` 的底色在宿主 QML 中固定为 `Theme.withAlpha(Theme.floating.elevated, dark ? 0.98 : 0.96)`，关闭「弹出层毛玻璃」时仍会有约 2%–4% 的极淡背景字影，属于宿主自身实现；插件无法通过主题 `surface` 令牌覆盖，故本轮撤回 surface 数值改动、不改宿主硬编码，也不作为插件修复项。

## 1.2.4 · 移除听歌足迹模块

宿主 0.1.16 起已自带播放历史、听歌排行与详情页音乐指数，宿主后续还会继续扩展，插件不再重复实现听歌足迹。

- 删除 `qml/FootprintsPage.qml`、`qml/FootprintSheet.qml`、`qml/FootprintReport.qml`、`qml/FootprintWeekCard.qml` 与外观中心「听歌足迹」开关、设置搜索项、侧栏入口、快捷卡片和公共命令。
- 删除 `entry.mjs` 的足迹数据模型、采样/切歌监听、KV + SQLite 分片存储、报告/目标/里程碑计算、导出导入桥与全部生命周期清理；`linkSupport` 不再声明足迹能力。
- 移除 `storage.sqlite` 与 `sqlite`，并同步精简仅服务于足迹导出 / 导入 / 公共命令的 `localFiles`、`files.dialogs`、`files.references`、`files.io`、`tasks`、`tasks.full`、`plugins.catalog`、`plugins.commands`、`clipboard.write`；保留外设预设与联动偏好所需的 `storage`。
- `manifest.json` 简介改为「华为红主题与平板双栏播放页：歌词、音量。」；README、VERSIONING 与文件树同步收口。
- 已安装旧版留下的足迹私有 KV / SQLite 数据不再读取，也不会影响插件启动；如需彻底清理可在卸载旧版后重装或由宿主清理插件数据。

## 1.2.4 · 正式版 F2（择优并入实验版验证项）

- 新增「封面副色点缀」开关（外观中心 → 播放页与歌词，默认关闭）：取封面主色以外的副色，只点缀进度条滑块光晕与收藏心；关掉即与 F1 完全一致。
- 播放钮按压回弹：按下 0.93、松手 OutBack 弹回，hover 收到 1.03（原先只有 0.95 / 1.04 的线性缩放）。
- 滑块静息光晕保持白色：开关关着时仍是原来的白色 18% 光晕，不会自己变红。
- 呼吸微光、双色雾与漂移仍只在实验版，未进入正式版。

## 1.2.4 · 正式版（播放页背景定稿：底部不再压黑）

- 回移实验版验证通过的结论：底色 `fogBase` 原本取封面主色 30%（深色下接近纯黑），改为与主色同值，走同一条哑光曲线。
- 渐层停靠点：主色 0→30%，次色亮带 62%，下沿回落主色（原来 0→55% 主色、88% 次色、100% 收黑）。
- 收边层底部压深 70%→0，只保留顶部收黑接状态栏；深色雾一路铺到窗口下沿。
- 正式版其余定稿（蒙层 40%、饱和度 .80、亮度上限 .48、白卵石播放钮、胶囊填充形态、圆角 token）一律不动。

## 1.2.4 · 歌词字色回滚（跟随宿主）

- 按用户复看后的决定，把歌词当前行从「固定主题红」改回**跟随宿主**：宿主里显式改过的已播 / 未播字色优先用；开了「跟随封面取色」则跟随封面；宿主仍是默认值时已播用白（深色 `#ffffff` / 浅色 `#211d1e`），未唱行保持 68%（`#adffffff` / `#8c211d20`）。
- 外观中心两个色块同步回到同一套判定，不再显示主题红；上一节修好的「设置不再空转」保留。
- 方案 A 的红色用量范围不变：红留在图标激活、页签选中、设置状态与播放页强调处，歌词不参与。

## 1.2.4 · 整插件超大版本

> 状态：已发布市场（发布到市场前已获用户明确许可）。版本号按用户规定固定为 **1.2.4**；`manifest.json` 简介按用户许可精简为「华为红主题与平板双栏播放页：歌词、音量。」；权限保持启动同一轮并发汇总的一张「插件授权」清单，不新增权限或权限说明界面，并随听歌足迹移除精简未用声明。

### 设计系统 3.0

- `HmStyle.qml` 新增语义状态色（`success / warning / danger / info`）、`disabledOpacity`、`focusRing`，以及统一浮层磨砂膜分层（`glassStrengthPanel=0.13 / glassStrengthCard=0.08 / glassStrengthChip=0.05`）。
- 队列、皮肤设置、外观中心继续使用这套玻璃膜分层；播放页音量面板改用宿主原生 `EchoFloatingSurface`（与主题页底栏音量弹层同一套膜）。
- **插件图标**：插件清单图标、应用图标与托盘图标统一切换为原创蓝粉渐变单音符 + 音频电平条图标（`icon.png`、`assets/app-icon.png`、`assets/tray-icon.png`），与华为音乐官方 App 图标明显区分；透明圆角底适配深色与浅色环境，左侧品牌栏图标同步改用新图标。

### 华为外观中心 3.0

- **整套主题预设**：主题页新增 `华为默认`（红余光 45 / 品牌水印开 / 专辑哑光变色开 / 封面倾斜开 / 自动性能）、`通透极简`（红余光 20 / 品牌水印关 / 专辑哑光变色开 / 封面倾斜关 / 自动）、`省电低调`（红余光 12 / 品牌水印关 / 专辑哑光变色开 / 封面倾斜关 / 省电）。预设先写 `theme`、确认落盘后再写 `skin`，避免宿主单写队列并发冲突；改过任意单项后预设自动显示为未匹配。
- **歌词排版预设**：新增 `标准`（字号 120 / 行距 130 / 字重 500 / 字距 0）、`柔和`（114 / 145 / 400 / 0.5）、`紧凑`（108 / 110 / 500 / -0.3），套用后仍可逐项微调。
- **恢复本页默认**：主题页、播放页与歌词页、性能页底部新增「恢复本页默认」，只重置当前页对应的插件配置，不影响其他标签与宿主设置；宿主注入的主题设置 / 播放页皮肤设置面板底部已自带恢复默认，这两处自动隐藏插件分区重置，独立设置弹窗仍保留。
- **配置桥修复**：`patch()` 支持落盘确认回调并改为串行链，预设 / 连续补丁不再丢回调；增加 4 秒预设防卡死保护；切换标签后滚动位置自动回到顶部。

### 听歌足迹 3.0

- **年度日档案 `archive`**：每日只存 `plays / seconds`，保留 800 天；切歌与 5 秒聆听采样同步累计；旧数据自动从 `days / secondsByDay` 回填；备份导出、导入合并 / 覆盖与 SQLite + KV 双写全部兼容。
- **报告字段**：`huawei.footprint-read` 新增 `timeline`（按活跃日倒序，最多 60 天，带当日最高频歌曲）、`onThisDay`（匹配今天月日的历史年份「那年今日」）、`yearSummary`（今年活跃天数 / 播放次数 / 聆听时长）。
- **第五个标签「时间轴」**：顶部为今年听歌节奏摘要，其次为「那年今日」纪念卡，下方为活跃日时间轴列表（日期、当日代表歌曲与歌手、播放次数与时长）；点击任意一天打开当日详情弹层。
- **我的听歌报告 9 页**：在 8 页基础上新增 `07 / 时间轴`（今年摘要、那年今日、最近 5 个活跃日），结语顺延为 `08 / 写在最后`；文字摘要同步追加「今年节奏」与「那年今日」。

### 播放页与歌词

- **播放页状态与过渡**：共享时钟不再跟随「减少动效」关停；窗口不在前台 / 最小化时暂停共享采样；同一封面换歌或只更新歌名 / 歌手也会触发标题入场动画；封面底色渐变、歌词换底色过渡改用 `HmMotion` token 并在省电档直接落位；清理已停用的封面玻璃高光 / 指针扫光残留并补上 `root.dark` 定义；音质、音量、队列与封面聚焦改为互斥浮层，关闭后恢复键盘焦点。
- **歌词滚动与焦点**：`live` 状态先缓存宿主窗口再逐项判空，并纳入窗口失焦暂停；用户轻微滚动回当前行附近（≤ 基础字号距离）时自动恢复跟随，真正滚远阅读前后文时仍保持手动，由「返回当前行」接管；「返回当前行」与歌词列表补充无障碍名称；清理无用 `lyricRevision` 属性。

### 音量、队列与音质

- **音量与队列 token 收口**：`HmStyle` 增加 `surfaceCard`，旧 `glassStrength` 统一指向 `glassStrengthPanel`；`QueuePanel` 玻璃强度改用面板档位，气泡圆角与字体统一走 `style.radiusTooltip` / `style.hmFont`；两个面板的关闭 / 进场逻辑统一读取 `motionAllowed`。
- **播放页音量面板**：外膜改用宿主浮层统一的 `EchoFloatingSurface`，与主题页底栏原生音量弹层同一套 20px 圆角、`Theme.floating` 配色与外侧投影，随宿主深浅色切换为浅色白膜 `#fbfafb` / 深色深膜 `#1e1d1f`；内层实色填充加 1px `surfaceOutline` 描边，避免深色播放页上透色发灰以及说明展开时明暗跳变；外层关闭重复背景采样；面板内控件、排版、交互仍与宿主原生 `PlaybackVolumePanel` 对齐。
- **音质选择浮层跟随宿主浅色 / 深色**：与音量面板同源——外框复用宿主 `EchoFloatingSurface`（`Theme.popoverRadius` 圆角与外侧投影）+ `Theme.floating.elevated` 实色膜与 `Theme.floating.surfaceOutline` 描边；标题、副标题、行文字、选中 / 悬停 / 按压底色与勾选图标全部取 `Theme.floating` 色板，随宿主浅色 / 深色即时切换；浅色下音质品牌胶囊自动与宿主正文色混合压深，保证 CLD/SD/HQ/SQ/HR/VPT/VPC/VPA 小字号可读，深色保持原品牌色。

### 迷你播放器

- **氛围底修复**：关闭「减少动效」时封面模糊层不再被禁用（模糊是静态质感，仅关闭过渡动画）；窗口不在前台或卡片无高度时暂停离屏模糊层；展开 / 收起时色调遮罩透明度与动效偏好联动平滑过渡。

### 性能、后台与无障碍

- **隐藏 / 后台停转**：听歌足迹 5 秒轮询与主题底栏 2.5 秒路由轮询仅在页面 / 应用前台运行；播放页隐藏后关闭封面与聚焦遮罩离屏层，动态封面在最小化 / 失焦时暂停订阅，回到前台自动恢复。
- **无障碍与键盘闭环**：`HmModal` 改为 `FocusScope` 并统一接管 Esc，听歌足迹弹层与听歌报告打开时收住焦点、Esc 关闭；为播放页倍速 / 歌名 / 歌手、队列头部工具 / 切队列 / 清空搜索 / 返回当前播放 / 行播放 / 添加菜单 / 清空确认、听歌足迹顶部动作与导出导入、报告复制与翻页、目标取消 / 保存补齐可读名称、按钮角色与读屏激活动作；遮罩与点击拦截层标记为读屏忽略。
- **无障碍补口**：`HmCloseButton` 增加 `Accessible.onPressAction`；听歌足迹「编辑目标」补按钮角色、名称与读屏激活；播放页音量圆钮的读屏激活改为与鼠标一致的展开 / 收起切换。

### 1.2.4 全模块收口新增（自定义预设 / 设置搜索 / 本周回顾）

- **外观中心「我的预设」**：主题氛围页新增自定义预设区，可把当前「主题氛围 + 播放页与歌词 + 性能」组合命名保存（最多 6 个；同名保存为覆盖更新）；每条预设显示红余光、品牌水印、哑光、封面倾斜、字号与性能档摘要，支持二次确认删除与应用；当前配置与某条预设完全一致时标记「当前」，任意单项变化后自动切回可「应用」状态。预设保存在插件私有 KV `appearance.presets`（命令 `huawei.preset-read` / `huawei.preset-write`），不改宿主配置结构、不新增权限；应用时仍按 `theme → skin` 串行补丁写盘，失败回读实际配置并提示。
- **外观中心设置项搜索**：完整四页弹窗顶部新增搜索框（单页嵌入的宿主主题设置 / 播放页皮肤设置自动隐藏）；覆盖 32 个设置项的标题、说明与别名关键词，多关键词空格分词匹配；结果列表显示所属页签，点击或回车直接切换页签、滚动到对应设置行并短暂描边高亮；`Esc` 清空搜索，无结果时给出示例提示。
- **听歌足迹「本周回顾」**：总览页在听歌目标与近 7 天图表之间新增自然周卡片，基于 `last30` 本地推导本周（周一至周日）与上周的聆听时长、播放次数、活跃天数及较上周变化，并以 7 天小柱图显示每日播放次数（今天华为红高亮、未来日期显示「–」）；无记录时显示空状态；卡片不受顶部时间范围筛选影响。
- **低功耗与清理**：听歌足迹页面可见时改为播放中 5 秒、暂停或空闲 15 秒轮询；删除 7 个确认无引用的 SVG（`icon-align / icon-info / icon-lock / icon-pip / icon-volume-dark / icon-volume-high-dark / icon-volume-mute-dark`）；`deactivate` 对 `themeLease / skinLease / miniAmbientLease` 的 `dispose()` 增加异常隔离，避免单句柄异常中断后续桥接清理。

### 1.2.4 稳定性加固（第二轮全模块审计）

- **激活 / 停用收口**：`activate` 检测到上一轮句柄时先执行 `deactivate`，避免宿主热重载或异常重入时主题、皮肤、命令桥叠加；`deactivate` 统一通过 `disposeHandle` 释放并异常隔离，单个句柄失败不再跳过后续清理；`ThemePlayerBar` 路由监听同样增加销毁保护。
- **预设存储版本化**：KV `appearance.presets` 写入改为 `{ version, items }`，读取兼容 1.2.4 初版直接存数组的格式并自动清洗；读写结果同时返回 `version`，原有数量上限与同名覆盖行为不变。
- **播放页离屏节能**：`PlayerSkin` 新增 `pageActive / renderActive / sceneActive`，离开播放页、最小化或被其他应用遮挡时停止共享时钟采样、封面离屏层、动态封面与聚焦封面加载；`HuaweiControls` 兜底采样同样感知页面激活状态，避免宿主保留页面实例时后台空转。
- **听歌足迹性能**：后端按「查询范围 + 日期 + 数据修订号」缓存报告，数据未变化时不再重复扫描按天明细；前端轮询结果与上次完全一致时跳过 `report` 赋值，避免整页绑定与列表每 5/15 秒重建。
- **导出备份修正**：听歌足迹 JSON 备份的 `pluginVersion` 改为读取统一的 `PLUGIN_VERSION`，不再停留在旧版本号。
- **新增静态自检**：`check_plugin.py` 一次检查 manifest、`entry.mjs` 语法与版本一致性、全部 QML 解析、资源引用、重复 `objectName`，以及外观中心设置搜索 32 行与 32 个界面锚点的一一对应。

### 1.2.4 模块化拆分（下一轮）

- **外观中心小组件拆出**：`AppearanceCenter.qml` 中的 `CenterIcon` 与 `CenterResetButton` 分别拆为独立 `CenterIcon.qml`、`CenterResetButton.qml`，外观、按钮角色与重置参数由使用处显式传入，视觉与交互保持不变；`CenterResetButton` 补齐 `fontFn / hostPanel / dark / subColor / accentColor / motionFast` 可配置边界，宿主嵌入时仍自动隐藏。
- **听歌足迹本周回顾卡片拆出**：`FootprintsPage.qml` 的「本周回顾」整块拆为 `FootprintWeekCard.qml`（自然周对比上周、三项指标、7 天小柱图与空状态），页面仅传 `review` 与主题色 / 字体 / 动效参数；组件内部对 `review.days / metrics / previous` 缺失做了空值兜底，避免报告未就绪时产生绑定异常，数据口径与视觉不变。

### 发版前审计与兼容性

- **快捷键改用宿主**：删除插件独立的「快捷键」设置页、`skin.keyboard` 开关、`F1/?` 速查浮层与 `PlayerSkin` 对 `Space / ←→ / ↑↓` 的按键拦截，播放控制统一交给宿主「设置 → 快捷键」，跟随用户改键与「屏蔽默认按键行为」；只保留 `Esc` 关闭插件浮层 / 退出封面聚焦；「滚轮手势」开关移到「播放页与歌词」页，外观中心收为四页（主题氛围 / 播放页与歌词 / 性能 / 宿主联动）。
- **性能档「流畅」修复**：`smoothMode` 改为真正关闭封面 3D 倾斜 / 按压与指针视差，保留动态封面与基本过渡；性能页说明同步为「关闭封面 3D 倾斜与指针视差，保留动态封面与基本过渡」。
- **manifest 清理**：移除已无消费点的 `audio.spectrum`、`audio.spectrum.frames` feature 与 `audioSpectrum` capability；卡片标签过期「透明玻璃」改为「歌词」；不新增权限与能力。
- **质量校验**：不改变权限弹窗形态与入口；`qmlformat` 全量解析通过、重复属性检查 0 问题；README / CHANGELOG / VERSIONING 与安装包同步到 1.2.4。

### 1.2.4 发布前修订（存储、包体、操作结算与懒加载）

> 版本号仍为 1.2.4（发布前修订，未发布）。权限、能力、界面与功能范围均不变，只换存储布局与内部实现。

- **听歌足迹分片存储**：原来「整库一个 JSON」改为三档落盘——`footprint.core`（聚合 / 榜单 / 最近 / 目标 / 里程碑 / 按天计数）、`footprint.daily:YYYY-MM`（当月按天明细）、`footprint.archive`（800 天年度档案）；KV 与 SQLite 同名键同构双写，只写真正变动的那一片。容量上限的最坏情况下，单次落盘从约 570 KB × 2 降到约 150 KB（实测：core 21 KB + 当月分片 105 KB + archive 31 KB）。
- **旧数据自动迁入**：首次加载若只有旧版整库 `footprint.stats`（KV）或 SQLite `stats` 行，整份规范后一次性拆成三档；KV 里确实没有数据时才用数据库副本恢复，并回写分片。
- **落盘节奏**：定时器由 15 秒改为 60 秒；切歌、清空、导入、目标保存、停用仍立即落盘，崩溃最多丢一首歌以内的聆听时长。
- **报告版本号短路**：`huawei.footprint-read` 返回值新增整数 `rev`；页面先比 `rev` 再决定是否赋值，不再对整份报告（几十 KB）做 `JSON.stringify` 求签名。轮询间隔随之为播放中 15 秒 / 暂停与空闲 60 秒。
- **操作结算统一**：新增 `qml/HmOp.js`（`HmOp.settle`），收拢原先分散在 `ThemePlayerBar` / `PlayerSkin` / `AppearanceCenter`（两套）/ `FootprintsPage` / `FootprintSheet` 的 6 份操作结算实现；`Failed=3` 与 `Canceled=4` 的成败判定统一（`done` / `succeeded` 两种显式语义），结算后统一断开信号。
- **包体去重**：根目录 `icon.png` 与 `assets/app-icon.png` 逐字节相同，删除根目录那份，`manifest.icon` 改为 `assets/app-icon.png`，三处引用（清单 / 品牌栏 / 应用图标）共用同一文件；安装包由 1.04 MB 降到约 0.76 MB。
- **听歌足迹标签页懒加载**：五个标签页（总览 / 榜单 / 趋势 / 成就 / 时间轴）改为 `Loader` 按需创建——只实例化当前页，访问过的页保留实例（滚动位置、展开状态不丢），未访问的页不创建任何节点。内层保持原缩进、不整块重排，便于对照 review。
- **死代码清理**：删除 `qsTrSafe` 空壳（原本只被调用一次，改为直接拼串）与只写不读的 `ui.state` 键 `huawei.link.hostChanged`（宿主主题切换的状态刷新已由 `settings.observe` 驱动）。
- **语义色板收敛**：`HmStyle` 新增 `dark` 入参与 18 个 `pal*` 深浅成对 token（页面底、卡片面/描边、输入面、各级悬停、红色淡染、图表底轨等）；7 个文件里 85 处 `root.dark ? "A" : "B"` 收敛为 `style.palX`。取值逐处一致——脚本校验每个 token 展开后都能在迁移前的序列里原样找到，所以外观不会有任何变化；剩余 61 处为一次性取值或位于本次未纳入的文件（`MiniAmbient` / `ThemeBackdrop` / `NativeLyricsFade` 等）。
- **分片轮换清理**：按天明细保留 120 天、月份分片随之滚动。新增 `pruneFootprintShards`——月份出窗时把该月分片在 KV 里写成 `{}`、在 SQLite 里 `DELETE` 对应行，避免旧分片（单月最大约 130 KB）一直躺在存储里；只记录「确实写过或读到过」的月份，不会为从未使用的月份凭空建空键。回归里新增「时间前移 200 天」用例，确认旧月份被清空、新月份正常写入、库行被删除。
- **图标无损重压缩**：`assets/app-icon.png` 用自写的 PNG 重编码（解滤镜 → 逐行重选滤镜 → 多种 deflate 参数取最小）从 288 KB 压到 253 KB（−12%），逐像素完全一致（脚本解码回比对通过，512×512 RGBA 不变）。距离 oxipng / zopfli 还有差距，但胜在零依赖、零画质损失。
- **重复播放计数修正**：原有「同一首歌 8 秒内不重复计数」会连带吞掉「用户从头重播」的情况。现在如果宿主提供了播放进度（`positionMs`）且进度回到开头（<1.5 秒），就照常计一次；宿主没给该字段时行为与以前完全一致。回归里加了对应用例。
- **读屏信息补齐**：给 8 个「只有 MouseArea 承接点击」的行/格补上 `Accessible.role`、动态名称（含日期 / 歌曲名 / 歌手名）与 `onPressAction`——自定义时间范围「应用」、打开宿主设置、热力格、榜单曲目行、歌手行、专辑行、成就分组胶囊、时间轴行。名称由对应数据生成，播出时能听到具体是哪一天、哪首歌。
- **仓库自检（仓库侧，不随安装包）**：新增 `scripts/qml-check.mjs`（括号平衡、重复 id、无障碍命名盘点，能跳过注释 / 字符串 / 正则字面量）、`scripts/check-manifest.mjs`（清单字段、文件存在性、CHANGELOG 与 manifest 版本一致）、`tests/footprint-harness.mjs`（十条存储回归的假宿主版本）、`tests/footprint-budget.mjs`（最坏容量下的落盘字节预算）与 `.github/workflows/check.yml`。
- **回归**：假宿主脚本覆盖「全新安装 → 切歌 → 分片落盘」「重启从分片恢复」「旧版整库迁移」「KV 丢失后由 SQLite 副本恢复」「清空」「聆听时长采样」「月份出窗清理」「重播计数」「导出 → 清空 → 覆盖恢复」「长期不用后旧分片清理」十条路径，`totalPlays / totalSeconds / 当日明细 / archive` 均与修订前一致；导出用例同时校验 JSON 备份结构、CSV 的 BOM 与逗号 / 引号转义、导入预览与覆盖应用、以及导入前的 `footprint.before-import` 快照；`scripts/qml-check.mjs` 对 28 个 QML 文件零错误、零重复 id。
- **存储预算守卫**：新增 `tests/footprint-budget.mjs`，用按容量上限构造的最坏数据（120 天 × 30 首 + 800 天档案 + 60 曲 + 80 歌手，整库 JSON 543 KB）跑真实落盘路径，断言迁移总量 ≤ 700 KB、单次切歌 ≤ 200 KB、单次切歌比旧版整库双写小 70% 以上。实测：迁移 543 KB、单次切歌 153.4 KB（旧版双写约 1086 KB）、全量报告构建 5 ms；阈值写成可解释的预算而不是精确值，防的是以后有人把整库又塞回一个键里。
- **分片清单自描述**：`footprint.core` 新增 `shards` 月份清单。启动时除了「最近 120 天」所在月份，也按这份清单去读；落盘后把新月份登记进清单，出窗的旧分片清掉后把清单写回 core。修的是「连续几个月没听歌 → 旧月份分片既读不到、也不会被清理，一直躺在 KV 与 SQLite 里」的静默残留（实测：旧版会留下 2 个孤儿分片，新版清空 KV 值并删除库行，清单只剩当前月份）。
- **短时长口径统一**：总览 / 时间轴 / 本周回顾的短格式（`12 分`、`1.5 小时`）原来对分钟四舍五入，当日详情与听歌报告用的是向下取整——同一个 90 秒会在一处显示 2 分、另一处显示 1 分钟。现在短格式也向下取整，四处口径一致，且都不会把实际时长说多。
- **列表滚动**：听歌足迹总览的四个列表（最近播放 / 歌曲榜 / 歌手榜 / 专辑榜）加 `cacheBuffer: 480`，快速滚动时少掉空帧；delegate 复用行为不变。
- **本轮未做（需要实机验证）**：外观中心四页仍保持全部实例化——它的外壳按 `col0/col1/col3/col5.implicitHeight` 量高，改成懒加载会破坏滚动高度，需要先换成 `StackLayout` 之类的分组容器；`MiniAmbient` / `ThemeBackdrop` / `NativeLyricsFade` 三个背景层剩下的 12 处深浅三元是各自独有的渐变停靠点（无重复取值），没有收成 token 的必要。

### 1.2.4 复核修订（第二轮外审：档案键名 / 空转落盘 / 启动即清理 / 测试补强）

> 版本号仍为 1.2.4（发布前修订，未发布）。只修数据层与测试，不动界面、权限与功能范围；上一轮的「分片清单 `shards`」整体保留。

- **修复：档案分片的库行键读写错位（静默丢历史）**。`flushFootprint` 往 SQLite 写 archive 用字面量 `"archive"`，而 `footprintDbReadAll` 读的是 `FOOTPRINT_KEY_ARCHIVE`（`"footprint.archive"`）——写得进去、读不回来。后果不是全丢：近 120 天会被 `footprintNormalizeArchive` 用 core 的 `days / secondsByDay` 回填，看着正常；**只有 120 天以前的档案在 KV 丢失、靠库副本恢复时才真正消失**，所以肉眼和现有回归都发现不了。现在库行键统一为常量 `FOOTPRINT_DB_CORE / FOOTPRINT_DB_ARCHIVE / FOOTPRINT_DB_LEGACY`，读写共用一处定义。
- **修复：`adoptFootprint` 里的裸 `footprintDirty = true`**。adopt 只把数据读进内存，落盘应由真正改数据的调用方标记（迁移 / 库恢复走 `markFootprintAll`，排队记录走 `recordFootprint`，启动清理走 `markFootprintCore`）。原来无条件置脏，导致每次启动后第一次 flush 什么都不写却照样清 flag 并 `footprintRevision += 1`，白重建一次报告。
- **修复：出窗月份分片要到下次落盘才清，且清单外孤儿分片永远清不掉**。上一轮的 `shards` 清单解决了「登记过的月份读不到」，但清理仍只挂在 `flushFootprint` 里，而 flush 之所以每次启动都会跑，恰好是被上面那条 `adopt` 裸脏标记带出来的——脏标记一修，清理就断。现在新增 `pruneFootprintShardsAtLoad`，在加载完分片后立刻处理两类：① 清单里登记过、已出窗的月份（清单已知，零额外读，直接 KV 写 `{}` + 库行 `DELETE`）；② 早于清单机制写下、没进清单的孤儿分片（向后探 12 个月，读到了才清）。清完把新清单写回 `footprint.core.shards`。
- **测试补强：`tests/footprint-recovery.mjs`（新增，4 节 19 项）**。原 harness 第 [4] 节只断言 `totalPlays` 与 core 回写，对 archive 零断言，所以键名错位连过两轮都抓不到。新用例：① KV 丢失后 300 / 500 天前的档案必须从库副本恢复；② 出窗月份分两类（清单登记 / 孤儿）都必须在启动时被收掉、窗口内月份不受影响、清单写回后不再含出窗月份；③ 重启不改数据时 `rev` 必须不变；④ 源码静态检查库行 archive 键读写同源。**这 19 项在当前这一轮（含上一轮 shards 清单）上仍有 10 项失败**，修订后全过。
- **预算口径修正：`tests/footprint-budget.mjs`**。原来只累加 `io.writeValue`，`db.run` 写的字节没算进去——「单次切歌 153.4 KB」只是一边，而对比的旧版基线 1086 KB 是 KV + 库双边，口径不一致，把真实占用低估了一半。现在两边都计入并分开打印：单次切歌 **306.7 KB = KV 153.4 + 库 153.4**，占旧版双边 1086 KB 的 **28.2%**（原 30% 阈值余量只剩 1.8 个百分点）。阈值改为双边预算：迁移 ≤ 1150 KB、单次切歌 ≤ 330 KB，另加「单边 ≤ 165 KB」防止把一边做大绕过合计；「报告构建 3~5 ms」从只打印改成断言 ≤ 50 ms。
- **仓库侧**：`.github/workflows/check.yml` 增加 `tests/footprint-recovery.mjs` 一步；`RELEASE-CHECKLIST.md` 的 A 段命令同步为五条，B1 增加「清 KV 后 120 天以前的档案仍在」「隔几个月不启动后旧月份分片被清掉」两条人工核对。

### 1.2.4 复核修订（第三轮：外审补充，写入可靠性与单边恢复）

> 版本号仍为 1.2.4（发布前修订，未发布）。承接上一小节，继续只动数据层；界面、权限、功能范围不变。

- **修复：写入失败会静默丢片**。原来 `writeFootprintShard` 丢弃 `writeValue` / 库 `run` 的返回值，`flushFootprint` 又在派发后无条件 `clearFootprintDirty()`——宿主返回 Failed 时这一片就算「已落盘」，要等下次自然变更才重写，期间崩溃直接丢。现在写作返回真实结果（`ok / kv / db / dbUsed`），flush 改成「先清脏、再按结果回填」：成功保持干净，失败的那一片用 `remarkFootprintDirty` 重新标脏，下一次 flush 只补它，不会整库重写。
- **修复：库失效后仍被当可用**。库 `run` 连续失败 3 次即判定本次会话不可用（`footprintDbUnavailable`）：置 `footprintDb = null`、不再重开，退回只写 KV，并打印一条 warn。失败计数成功一次即清零，偶发抖动不会误降级。
- **修复：KV 缺档案分片时被当成「没有历史」**。原来 `loadFootprintShards` 里 `merged.archive = parts[0] ? parts[0] : {}`，一次 KV 抖动就会把 800 天档案当空档读进来，随后 flush 把库里的副本覆盖成 `{}`。现在 KV 缺 archive 时先查库副本：取到就回填 KV 并标脏回写，取不到才认定为空。
- **修复：只有库行的出窗月份永远清不掉**。启动清理原来只按「KV 读到了内容」的月份判断，KV 已清空、库里还留着行的分片会被永久漏掉。现在按 `core.shards` 清单 + 已读到月份取并集，出窗的一律 KV 写 `{}` + 库行 `DELETE`，并把清单写回 core。
- **修复：停用/卸载途中的异步清理**。孤儿分片探测与原清理回调都补了 `footprintGeneration` 守卫，停用后不再往已销毁的上下文写；`dropFootprintMonth` 只用已打开的库句柄，不再在停用途中重新 `open` 一次库。
- **测试补强：`tests/footprint-recovery.mjs` 扩到 8 节 32 项**。新增：写失败后下一轮必须补写同一片、补写成功后不得重复写；库连续失败后不再碰库且 KV 照常；KV 缺档案时从库副本回退并回写；只剩库行的出窗月份被删且清单同步。这 32 项在上一版上有 6 项失败、在最初那版上有 16 项失败，本版全过。

### 1.2.4 版式节奏与圆角层级（第 3 层）

> 版本号仍为 1.2.4（未发布）。纯数值调整，不动结构、不新增资产、不改 `entry.mjs`。

- **左列竖轴间距改按比例**：封面→歌名 8.7%、歌名→歌手 0.7%、歌手→播控 6.7%，都按封面边长算并带上下限夹取（20~40 / 2~6 / 14~30）；`contentHeight` 同步用这几个变量求和。原来 24 / 2 / 18 是按 1.15 倍缩放推死的，缩放一变节奏就散。
- **听歌足迹间距归到 12 栅格**：卡片间距 14 → 12，页首留白 28 → 24，行内 10 → 12。
- **圆角层级按尺寸降序**：封面 `radiusCover` 12 → 18、外观中心页签 19 → 16（改用新 token `radiusTab`）、足迹页卡片 18 → 20（新 token `radiusCardBig`）。播放队列行维持 `radiusCard` 14 —— 行高只有 58，给 20 会成药丸。
- **第 2 层（背景质感）结论：不改**。颗粒、蒙层、收边、主色占比四档参数在暗色雾上渲染对比几乎无差（±7/255 颗粒在暗部肉眼不可见），加质感会与已删除的氛围灯 / 流光重叠。

### 1.2.4 歌词字色取用修复（设置不再空转）

> 版本号仍为 1.2.4（未发布）。只动 `qml/PlayerSkin.qml` 与 `qml/AppearanceCenter.qml` 的取色判定。

- **问题**：方案 A 把歌词当前行写成固定主题红之后，外观中心「已播字色 / 未播字色」两个设置仍然往宿主 `lyrics` 域写值，但播放页不再读 —— 改了没反应，色块还显示宿主旧值。
- **修法**：判定改成三级 —— 宿主里**显式改过**的字色（不是默认白 `#ffffff` / 默认 20% 白 `#33ffffff`）优先用；其次是「跟随封面取色」开关；两者都没有时才是主题红（未播行则回落到 68% 白 / 68% 黑）。
- **色块同步**：外观中心那两个色块改成显示「真正生效」的颜色，和播放页同一套判定，不再出现「色块白色、实际红色」。

### 1.2.4 组件形态（第 4 层：胶囊改填充）

> 版本号仍为 1.2.4（未发布）。只动 `qml/AppearanceCenter.qml` 的两种选项胶囊。

- **选项胶囊由「描边」改「填充」**：未选中＝细底色块（`palFieldFill`）无描边，选中＝实心华为红底 + 白字 + semibold。原来选中是「红边 + 淡红底 + 红字」，未选中是「透明 + 1px 灰边」。
- **焦点环保留**：`activeFocus` 时仍画 2px 红环，键盘浏览看得见位置；Tab 可达性不变。
- **层级靠容器与位置区分**：外观中心页签仍是「整块分段容器托底 + 选中实心红」，胶囊是「无容器、独立散落、高 28~30」。两者不再靠描边/填充区分，改由“有没有被容器包住”区分。

### 1.2.4 视觉层修订（哑光色雾背景 / 红色用量 / 播放钮与歌词）

> 版本号仍为 1.2.4（发布前修订，未发布）。只动 QML 与两个播放钮 SVG，不动 `entry.mjs`、权限与功能范围。
> 本段为定稿口径：在「视觉稿第一版」基础上回调了背景参数、播放钮与歌词三处。

- **播放页背景：哑光色雾**。删掉 16px 缩略图放大那一版，换成 `Canvas` 4×4 网格取色（16 格）→ 平均色作主色、离平均最远的一格作次色、主色压暗一档作底色 → 主 60% / 次 30% / 底 10% 三段 `Gradient` → 蒙层（深色 40% 黑 / 浅色 55% 白）→ 上下各 22% 收黑（浅色收白）。全程无 `ShaderEffect`、无 `layer` 实时模糊。切歌用 A/B 双层 520ms 交叉淡入（`fogSwap`）。
- **背景参数以「保色相」为准**：深色饱和度 0.80、亮度上限 0.48、混入深底 22%、蒙层 40%；浅色饱和度 0.40、向白混合 72%、蒙层 55%。上一版（0.55 / 0.22 / 50% / 52%）会把封面颜色压成近黑灰底（实测鲜紫封面落到 `#121214`），和华为原生「有色相、无细节、不发光」的雾不是一个观感。
- **取色未回来前用中性底**（深色 `#17151a` / 浅色 `#efece9`），不再用品牌红兜底，避免网络封面加载慢时先闪一片亮红。
- **背景质感维持现状（第 2 层结论）**：颗粒、蒙层、收边比例、主色占比四档参数在暗色雾上渲染对比几乎无差（±7/255 的颗粒在暗部肉眼不可见），故不加颗粒、不改收边，避免与已删除的氛围灯 / 流光重叠。
- **深/浅色切换后重采一次**（`onDarkChanged` → `requestPaint`），否则采样写回的 A 层已断开 `dark` 绑定，会留着上一套雾色。
- **红色用量**：播放页只留「选中态（歌词当前行之外的红）」这一处，进度条已播段保持白色（华为原生），中央播放钮保持华为原生的白卵石 + 深墨图标，不再改成红底。
- **播放钮**：`stone-play.svg` / `stone-pause.svg` 保持白卵石 `#f3efed` + 深墨 `#2b2429` 图标（与华为原生一致）。
- **歌词（红色用量规范 · 方案 A）**：当前行除非用户在宿主里显式开「跟随封面取色」，否则一律用主题红 `style.accent`；不再读宿主 `lyrics.textColor`（那是青绿色的来源）。未唱行固定降到 68% 透明度（深色 `#adffffff` / 浅色 `#8c211d20`）。字号 / 行距 / 位置 / 隐藏已播放仍走宿主与皮肤设置。
- **危险操作降权**：「清空足迹」从描边胶囊改为无底无描边的文字按钮，只有进入确认态才给红描边。
- **弹层遮罩**：`HmStyle.scrim` 从 60% 加深到 80%（`#cc000000`），背景红元素不再穿透。
- **页签与预设胶囊层级**：外观中心四页页签改为「整体分段容器 + 选中段红底」，与描边式的预设胶囊（华为默认 / 通透极简 / 省电低调）形态区分。
- **底部留白**：听歌足迹滚动容器 `contentHeight` 从 `+24` 加到 `+104`，底部播放条（约 88px）不再压住卡片。
- **文案**：「点上方保存」改为「点右侧「保存当前」」。

## 1.2.3 · 整体收口与回归轮（已发布）

> 状态：已发布市场（Release `huawei-music-theme-v1.2.3`）。1.2.3 经过多轮内部迭代收口；下面先列最终发布内容，再按时间倒序保留迭代过程记录。迭代记录中可能包含当时实验、后来移除或替换的方案，实际功能以「最终发布内容」与 1.2.4 为准。

### 最终发布内容

- **播放页音量面板改用宿主原生内容 + 插件磨砂半透明外膜**：按用户要求不再维护自定义音量面板视觉，内容与交互直接对齐宿主 `PlaybackVolumePanel`——复用宿主 `EchoTextLine` / `EchoIconButton` / `PlaybackLevelValue` / `PlaybackLevelSlider` / `EchoActionButton` / `EchoDivider` / `EchoDashedFrame` 控件：13 号标题「音量」+ 静音键 + 右侧 26 号百分比；4px 细滑轨（主题强调色填充，超过 100% 的软件增益段按宿主公式混合暖色并带 100 参考竖线）；0 / 100（可点回 100%）/ 150 刻度；分隔线后标准状态行（标准音量 / 增益可能影响音质）+「调回 100%」+ ⓘ 说明展开。外层底壳换为插件当前 `HmStyle` + `GlassPanel` 的深色半透明轻磨砂膜（`panelFill` 深色 93% + 1px 柔边 + 13% 白色高光，20px 圆角），面板文字与控件改用固定插件深色 `ThemeColors`，宿主切到浅色外观时也不会变暗不可读；去掉插件自定义粗/细胶囊轨。插件侧仍保留静音记忆恢复、滚轮 ±5、50ms 节流与乐观值同步，说明展开/收起时面板底边贴住音量圆钮自动伸缩。
- **发版前全量审计与清理**：① `AppearanceCenter.runCommand()` 加固：当宿主 `plugin.executeCommand` 缺失、返回空操作或抛异常时始终回调结束并清掉 `busy`，对 `op.completed` 断开监听并做单次结算保护，避免配置确认流程在宿主接口异常时永久卡住；失败判断改用 `Number(op.state) === EchoPluginOperation.Failed`。② 清理已失效的液态玻璃残留：`PlayerSkin.qml` 移除液态玻璃属性/函数、`LiquidGlass` Loader、2.5s 探测 Timer 与 `glassRefractionLevel` 等死代码；`entry.mjs` 的 `skinDefaults` / `validateSkin` 删除 `liquidGlass`、`glassRefraction`（旧配置残留键由校验忽略，不影响已保存设置）。③ 同步收紧权限与能力声明：`registerHostPermissions` 移除已无用的 `backdropRead`（仍保留 `navigation / hostSettings / cover / appearance / appIcons` 并在启动同一轮并发汇总为一张「插件授权」）；`manifest.json` 的 `requires.features` 移除 `graphics.liquidGlass`、`graphics.backdropTexture`，`capabilities` 移除 `graphics`、`backdropRead`；fixed 简介文本未改。④ README 清理液态玻璃/背景纹理/玻璃折射/悬浮歌词等过期说明，权限说明与当前实现对齐。
- **歌词显示设置回归（对照宿主「播放页 → 歌词显示」）**：华为外观中心「播放页与歌词」页重新加入完整的「歌词显示」分组，与宿主同一套 `lyrics` 设置同源：① **歌词位置**滑块（0–100%，步进 5%，50% 显示「垂直居中」），写入宿主 `alignPosition`；② **隐藏已播放**开关（只显示当前与后续歌词），写入宿主 `hidePassedLines`；③ **副行颜色**（译文、音译等副行；默认沿用宿主全局），使用插件私有 `lyricSecondaryColor` / `lyricSecondaryUseCover`，支持恢复默认与「跟随封面取色」；④ **已播字色**与**未播字色**，实时回显宿主 `textColor` / `useCoverColor` 与 `unplayedTextColor` / `unplayedUseCoverColor` 的解析色块，可恢复默认（白色 / 20% 白色）、选预设色、自定义色或跟随封面主题色；三个颜色选择器复用宿主 `EchoColorPickerDialog`，风格与宿主设置一致。外观中心「播放页与歌词」页可见时即订阅宿主 `lyrics` 域，切换标签与页面显示时自动释放/重建订阅；「宿主联动」页移除重复的「隐藏已播放歌词」开关，统一在歌词显示里操作；原「翻译 / 音译跟随封面主色」开关并入副行颜色选择器。

- **整体移除光感专辑墙系列**：按用户反馈专辑墙「感觉没多大用」，删除整个专辑墙功能线：① `PlayerSkin` 移除 12 格专辑墙图层、漂移动画与指针视差、队列封面抓取/缓存、画布单击聚焦/双击播放/右键漫游、画质/速度/卡片大小/悬停抬升参数，以及专辑墙专用的两侧/上下压暗渐变与蓝色基线色；播放页底色统一由「专辑哑光变色」（或关闭后的纯深色底）承担。② 华为外观中心「播放页与歌词」页移除「光感专辑墙背景」开关及整组专辑墙画布设置，只保留「专辑哑光变色」「封面倾斜与按压反馈」与歌词排版；性能页说明同步改为动态封面、歌词动效与时钟采样策略。③ `entry.mjs` 的 `skinDefaults` 与校验移除 `albumWall`、`albumWallLayered`、`wallQuality`、`wallSpeed`、`wallCardScale`、`wallLift`；旧配置里残留的这些键不再被读取，由校验忽略。README 同步清理当前功能说明。
- **播放页设置与华为外观中心整合收口（各入口只显示自己范围）**：三处入口统一复用同一套华为外观中心组件、控件样式与读写桥，但范围保持清晰——插件管理页「设置」弹窗显示完整四页（主题氛围 / 播放页与歌词 / 性能 / 宿主联动）；播放页「皮肤设置」只显示「播放页与歌词」；宿主主题设置只显示「主题氛围」，不把外观中心其它页面塞进播放页抽屉。同步修复整合后的旧索引与窄屏问题：① 删除已废弃的「歌词」空标签，页签重新连续编号为 0–3，宿主联动的观察/读取条件与最大高度表同步改为新索引；② 标签栏改为 Flow，多页标签在 360px 抽屉内自动换行不横向溢出，单页入口自动隐藏标签栏；③ 宿主联动的双列卡片改为响应式 Grid，宽弹窗两列、窄面板单列；④ 内容高度在宿主抽屉/设置页里跟随当前标签页自然高度，插件设置弹窗继续保留 600 固定基线防切页跳动；⑤ 修正性能档位副标题中遗留的「实时频谱/着色器帧率」旧措辞为专辑墙漂移、动态封面与时钟刷新策略。三处读写同一份配置，样式、滑块与无障碍焦点行为完全一致。
- **全设置项清理（第二轮）**：逐项核对华为外观中心各页开关与代码消费点后，删除已失效或几乎无感的项：① 主题页「背景呼吸动效」——只让本来约 3% 不透明度的红光晕做 0.82→1.0 的透明度呼吸，变化不到 1%，肉眼不可见；现改为静态光晕。② 主题页「沉浸光感」与「沉浸光感强度」——旧空间光感层删除后仅剩“关掉会连带停掉专辑墙/歌词指针视差、强度只改进度条悬停微光”，音量和主题页不受影响；现删除开关、滑块与 `huawei.theme-light` 内部桥，指针视差改为随系统动效与性能档位自动生效。③ 删除播放页里早已关闭的旧脉冲路径：`SpectrumProbe.qml`、死掉的封面红色呼吸光环 `pulseHalo`、`pulse` 配置键与对应的 `audio.spectrum` 订阅（省掉一路常驻音频频谱采集）。④ 修正 `wheel` 文案：实际是封面区上下切歌、进度条上快退/快进 5 秒，统一为「滚轮手势」，并随快捷键页删除移入「播放页与歌词」页。⑤ 性能档位说明去掉已删除的流光/歌词扫光措辞，改为当前真实的专辑墙漂移、封面浮起、动态封面与时钟采样策略。主题页设置现只保留「华为红余光」「品牌水印」两项；同时清理 `entry.mjs` 默认键与校验项、README 对应说明。
- **精简主题页低效特效开关**：按用户反馈分析后移除「封面氛围染色」「氛围光强度」「流光光带（GPU）」三项。原因：① 封面氛围染色只在页面顶部 34% 高度内叠一层 64px 缩略图，深色最高约 9.6%、浅色约 4.4% 不透明度，再被页面底渐变、顶部柔光与红色光晕覆盖，实际肉眼几乎不可见；氛围光强度只在 3%–15% 间变化，更无感知，播放页此前已不读取。② 主题页流光光带只在页面背景层绘制、位于宿主内容卡片之下，仅能透出缝隙且耗一路 SpectrumProbe 采样与 GPU 着色器；播放页 `flowLightOn` 早已写死 false，`PlayerSkin` 中的死流光实例也一并移除。③ 同步删除已无引用的 `qml/FlowLight.qml` 与 `qml/shaders/flow.frag(.qsb)`，清理 `entry.mjs` 的对应默认键与校验项、`ThemeBackdrop` 的封面罩染与流光/SpectrumProbe 节点；主题页只保留可见的华为红余光、光晕呼吸、进度条悬停/音量面板柔光与品牌水印。节省常驻频谱采样与 GPU 合成，主题页更干净。
- **主题页底栏恢复简洁原生样式**：按用户确认，`ThemePlayerBar` 不再在宿主底栏上叠画圆角玻璃底托、描边高光、侧边内描边、底部压边、红色沉浸光晕、指针暖光、流光梁与底沿进度光，主题页底部播放控件直接使用宿主原生底栏与页面底色（透明让出），去掉「玻璃罩」；只保留从歌曲详情返回时重新打开播放页的导航桥。播放页内自绘控件、窗口底部原生控件排布与交互均不受影响。
- **主题设置 / 播放页换肤设置审计**：① 修复「插件异常 · TypeError: Cannot call method 'applyHostValues' of null」：外观中心的宿主设置读取、实时观察、配置写入/回读与打开设置回调均为异步，页面销毁或切换后回调仍可能到达，现统一在回调入口做 `root` 空值保护，不再弹出插件异常提示。② 播放页的「专辑哑光变色」与「光感专辑墙背景」由“两个开关都能同时亮、实际由专辑墙暗中优先”改为真正互斥：打开专辑墙会自动关闭哑光变色，打开哑光变色会自动关闭专辑墙，关闭专辑墙会交给哑光变色；`PlayerSkin` 的 `matteTintOn` 加 `!albumWallOn`、`albumWallOn` 改为仅显式 `true` 才开启；默认值改为 `matteTint:true` / `albumWallLayered:false`（默认使用专辑哑光变色，光感专辑墙默认关闭，已保存的旧配置不受影响），并修正「光感专辑墙背景」原先写反的说明文案。③ 给「品牌水印」补上说明「显示侧栏品牌图标与字标」。④ 宿主「外观调整」右侧抽屉较窄，原来多条开关说明被单行省略号截断；`CenterSwitch` 的副标题改为最多两行自动换行并按内容增高，同时把说明压缩到一行可读的长度（如「光晕呼吸；发热或低电量可关」「斜向流光；省电或减少动效时暂停」）。⑤ 逐项核对两页所有开关/滑块/选项的配置键均在 `ThemeBackdrop` / `ThemePlayerBar` / `PlayerSkin` / `Brand` 中真实生效，无失效或重复按钮；「歌词排版」分组下的字族、字重、字距、行距、字号与翻译/音译跟随封面主色均仍由华为播放页皮肤读取。
- **主题底栏配色跟随宿主调色板**：`ThemePlayerBar` 不再写死黑白玻璃底色与顶部红晕，底色、描边、顶沿高光改用宿主主题 `Theme.player / Theme.border / Theme.text`，深浅模式与其它宿主主题切换时与主区、卡片保持同一套中性色温；同时移除顶部固定的红色反光层，并把底栏沉浸光感的红色泛光、指针暖光、底沿强调线在浅色/深色下的强度压到原来的约一半以下，避免底栏被染成粉红或暖褐色、与宿主原生播放条割裂。另读取 `plugin.appearance.snapshot.selectedSkin`：只有华为播放页皮肤激活时才绘制底托；切到宿主自带皮肤（封面歌词 / 写真 / 简洁歌词 / 全屏封面 / 照片墙 / KTV 等）时让出底托，不再用白/黑底压住宿主皮肤自己的前景控件，保持宿主皮肤原有风格统一。
- **0.1.16 宿主兼容（第九版）**：宿主 0.1.16 移除 `player.changed` / `part.changed` / `page.changed` / `ui.parts.observe` 等旧监听接口。① `HuaweiControls` 进度刷新改为订阅 `positionChanged / clockChanged / snapshotChanged`；② `ThemePlayerBar` 播放条状态改为订阅 `positionChanged / clockChanged / playingChanged / hasTrackChanged / durationMsChanged / snapshotChanged / titleChanged`；③ 右侧「复制歌词」并入宿主 0.1.16 原生复制歌词弹窗（`LyricCopyDialog`，支持逐行勾选、全选、复制全部/已选、译文/音译切换），移除插件原先自绘的「复制歌词」提示气泡、`ui.parts` 悬停监听与 400ms 轮询，右侧工具列交互全部交还宿主。未新增 `requires.features`，继续兼容本机 0.1.15，同时避免升级 0.1.16 后监听失效。
- **专辑墙镜面化 · 对齐宿主照片墙（第八版）**：参照宿主 `PhotoWallPlayback` 去掉所有磨砂/白雾/低清柔焦——专辑墙改为 4×3 共 12 格全清晰封面（640px 解码、100% 不透明、3px 细缝、`#101114` 深色底），不再做景深叠层；保留整墙缓慢漂移（18s 往复，暂停时也运行）、指针视差（±7px）与切歌轻微推进回弹，并在专辑墙激活时单独启用 `driftLoop` 与指针采样（不受已关闭的 `pulse` / `lightScene` / 播放状态影响），只在右侧歌词区与底部播控区加透明渐变压暗，封面本体保持镜面般的通透与清晰。
- **专辑墙增亮增透 · 亮玻璃墙（第七版）**：按反馈把专辑墙改成明亮的薄玻璃层——撤掉深色压暗纱，`bgScrim` 改为顶部 14% / 中部 6% 的极淡白色玻璃高光、底部 40% 轻微压暗托歌词；播放页底色提亮为 `#3a303b → #2b2733 → #1d1b25`；专辑墙透明度提高到 38%（聚焦 24%），贴图层透明度 0.70/0.86/0.98，并大幅收窄四周渐晕（顶部 30%、底部 60%、左右 20%/30%），保留封面拼贴的亮度与色彩，看起来像一整面覆了薄玻璃的专辑墙，不再是黑纱压暗的效果。
- **专辑墙恢复旧版通透（第六版）**：① 专辑墙激活时（`albumWallActive`）哑光变色整层让位，不再叠加封面主色渐变与模糊副色层，底色退回旧版深色玻璃底（`#1c1b1e → #151418 → #0f0e11`），避免暖色封面把专辑墙染黄、发闷；专辑墙透明度恢复旧版 24%（聚焦 17%，96/128/176px 解码）。② 专辑墙上方恢复旧版冷调玻璃纱压暗层（`bgScrim`：顶部 30% / 中部 40% / 底部 54% 的 `#15161d` 冷灰渐变），把暖黄与高对比压下去，呈现旧版隔着深色玻璃看专辑墙的通透感。③ 关闭专辑墙后，「专辑哑光变色」仍按封面主色显示哑光底色；两个开关互不抢风格。
- **哑光变色跟随专辑主色 + 专辑墙恢复清晰度（第五版）**：① 哑光变色的主调改为直接取宿主 `PlaybackSnapshot.coverColor`（专辑封面占比最大的主色）生成深色三段渐变，16px 封面缩略图只保留 24%/34% 的轻量副色层，用来带入专辑里其他颜色的少量变化，不再让低分模糊层主导整页颜色；专辑墙开启时副色层进一步减弱。② 专辑墙贴图解码恢复为 96/128/176px（旧版清晰度），透明度回调到 20%，不再模糊成色块，和哑光主色底分层共存。③ 中性灰哑光化层与暗场压暗减弱到 20%/10%，保留完整主色倾向同时维持低对比哑光质感。
- **播放页哑光变色 + 独立开关（第四版）**：① 封面模糊底色改为哑光处理：降低铺色强度（有专辑墙时 40%，单独开启时 50%），叠加中性灰柔化层与上下暗场，把原封面模糊色磨成低饱和、低对比的哑光色片，不再抢专辑墙的景深风格。② 新增皮肤键 `matteTint`（默认开启），外观中心「播放页与歌词」页新增「专辑哑光变色」开关，可单独关闭；关闭后播放页回退纯哑光深灰底并保留专辑墙。③ 专辑墙（`albumWallLayered`，默认开启）继续作为低透明度景深层叠在哑光底色上，两者叠加不冲突。
- **专辑墙回归 + 播放页与歌词合并（第三版）**：① 恢复光感专辑墙，作为更低透明度的柔焦景深层叠在专辑模糊底色上（有封面时专辑墙 13%、贴图解码 48/64/80px 让封面化为柔和色块，无封面时 22%），两者叠加不互相遮盖；切歌景深推进、指针视差与 8 秒队列刷新保留；改用新键 `albumWallLayered` 默认开启（旧配置里保存的 `albumWall:false` 不再压住回归的专辑墙），外观中心恢复「光感专辑墙背景」开关，可单独关闭。② 外观中心原「歌词」页并入「播放页」页，标签改为「播放页与歌词」，播放页交互与歌词排版在同一页按分组连续排列；换肤设置（`SkinSettings.qml`）的 `allowedTabs` 同步改为单页 `[1]`，不再出现两个入口页；其余标签索引保持不变，宿主联动页与保存逻辑不受影响。
- **纯净播放页 · 专辑模糊底色（第二版）**：保留第一版的干净结构，重新加入「跟随当前封面的重度模糊色背景」：直接取 16px 封面缩略图双线性放大成整片柔和色块（不跑实时高斯模糊，避免离屏模糊层产生绘制杂点），上下叠暗场压暗保证封面与歌词可读；不恢复液态玻璃、专辑墙、流光、氛围灯和玻璃高光，切歌时底色渐显过渡，无封面时回退哑光深灰底。
- **纯净播放页（第一版，按用户反馈做减法）**：播放页移除封面模糊/封面主色满铺背景、液态玻璃背景、光感专辑墙、流光光带、封面脉冲呼吸与红色氛围光层，底色改为低对比哑光深灰三段渐变，让封面、歌词与华为红播控成为唯一焦点；封面聚焦态同步去除红色余晖、玻璃高光/扫光与描边；外观中心「播放页」页撤掉液态玻璃、折射强度、流光、专辑墙与脉冲呼吸开关，只保留「封面倾斜与按压反馈」。普通页面、侧栏与播控继续使用华为红，版本号仍为 **1.2.3**。
- **播放页做减法（封面主色渐变底 / 移除三处装饰）**：① 按用户反馈，华为音乐风格更看重干净的封面与歌词，播放页移除「封面模糊图层 + 主色薄染」、「背景氛围光」装饰层，音量/队列面板不再叠玻璃卡片底色（`glass:false`）；外观中心「播放页」同步撤掉「封面模糊背景」「玻璃卡片底色」「背景氛围光」三个开关，`skinDefaults` 移除对应默认键。② 播放页只保留跟随当前封面主色的深色底渐变与顶部柔光，切歌约 650ms 平滑过渡，封面缺失、近黑/近白时回退华为红；光感专辑墙恢复显示（不再被封面模糊层遮挡）。③ 普通界面、侧栏、进度条与播控保持华为红，不改为系统蓝。
- **整体体检与流畅度优化（1.2.3 审计轮）**：① 修复 `HuaweiLyrics` 当前歌词行字重引用了不存在的 `root.baseWeight`，导致当前行加粗失效/字重异常，改为按基础字重再加重一档（最高 700）。② 修复文件/目录选择类操作的结果判断：SDK 状态枚举为 0 Pending / 1 Running / 2 Succeeded / 3 Failed / 4 Canceled，原判断把 Running(1) 当取消、真正的 Canceled(4) 却报告为普通失败；现仅在 Canceled(4) 或失败且错误为取消时标记 `canceled`。③ 听歌足迹备份导出、导入读取与恢复应用增加代次与开关校验：对话框/读写异步返回时若已关闭「听歌足迹」或插件停用，立即中止并结束任务，不再回写待恢复数据或弹出成功提示。④ 修复 `FlowLight` 的 `smooth` 属性覆盖 `QQuickItem` 内置属性（改名 `smoothMode`，流畅档仍约限 30fps）；`AppearanceCenter` 的 4 秒配置轮询仅在弹窗可见且尚未加载时运行。⑤ 隐藏即停：音质弹层软阴影、封面聚焦裁剪/蒙版模糊层、`MiniAmbient` 色调模糊层均改为仅在对应弹层/聚焦/动效可见时启用；主题背景顶部红光晕的透明呼吸动画在背景不可见时停止，减少后台空转与无谓 GPU 合成。
- **收口修订（听歌足迹开关 / 清理重复右键项）**：① 按用户要求不再拆独立插件，改在华为外观中心「宿主联动」页新增「听歌足迹」开关（默认开启，写入 `link.prefs.footprints`）。开启时动态注册侧栏「听歌足迹」、`qml/FootprintsPage.qml`、快捷卡片与 `open-footprints` / `get-footprint-summary` 公共命令并恢复切歌监听与时长采样；关闭时先落盘再释放全部句柄、停止监听/采样并重置内存态，关闭期间不记录播放数据。重新开启会重新加载既有足迹数据，异步读盘带代次校验，避免关闭后旧回调回写。② 删除与宿主原生重复的歌曲右键插件项「下一首播放 / 添加到候播队列」及 `queueTrackOf` / `activeQueueKey` / `appendSongTracks` / `registerSongMenuItems` 代码，manifest 移除 `ui.songMenu` 声明；歌曲右键恢复宿主原生菜单。
- **彻底移除桌面悬浮歌词条**：按用户决定删除 `qml/FloatingLyrics.qml`、manifest 的 `windows` 声明 / `windows.custom` feature / `windows` 能力与 `ui.actions` 未用声明；清理 `entry.mjs` 全部悬浮歌词状态、窗口开关与 80ms 采样、皮肤变化监听、`Ctrl+Alt+L` 全局快捷键、播放栏动作、快捷卡片「桌面悬浮歌词」与公共命令 `toggle-floating-lyrics`；外观中心「歌词」页改名「歌词排版」并移除悬浮歌词设置卡，宿主联动页移除「播放栏悬浮歌词开关」；插件授权清单不再包含「独立窗口」，其余六项仍在启动同一轮并发请求为一张清单。
- **收口与回归修复**：① 歌曲右键菜单经实机确认宿主当前版本不渲染模型投影子菜单，已回退为稳定可见的 `ui.registerSongMenuItem` 两项（下一首播放 / 添加到候播队列），不再保留无声失败的 `contributeModel`；② `applyUiStyleRules` 增加 `applyBatch` 失效/拒绝回退：批次初次即 failed 或 `rejected` 信号且未激活时，释放批次并逐条 `registerRule`，旧宿主与拒绝场景仍能生效；③ 外观中心字族选项保证「鸿蒙 / 雅黑 / 思源（或 Segoe）/ 系统」最多四项且不被 `slice` 挤掉系统项，窄面板四枚胶囊不溢出；④ 实测播放页、原生队列抽屉、外观中心歌词页与宿主联动页正常；⑤ 修复歌曲右键「下一首播放 / 添加到候播队列」在宿主 `ctx.playlist.snapshot` 以类数组序列暴露时取不到队列键、提示「当前没有可用的播放队列」的问题——`activeQueueKey` 兼容 `QVariantList` 类数组与 active 布尔/数字形态，实测菜单项点击后成功写入候播队列并弹出「已添加到候播队列」。

### 迭代记录（按时间倒序）

#### 综合大版本（歌词排版增强 / 自定义区间 / 队列缓存 / 配置桥修复）

> 版本号仍固定为 **1.2.3**，不改 manifest 简介、不新增权限、不发布市场（等用户明确许可）。

- **宿主原生界面融合（1.2.3 适配）**：① 样式规则改用 `ui.transactions` 的 `ui.parts.applyBatch` 成组成批发布（徽章、标签、歌曲行、浮层、图标按钮与迷你播放器六条规则一次原子落地，旧宿主退回逐条 `ui.styles.registerRule`）。② 歌曲右键菜单曾改用 `ui.models` + `ui.models.context` 的菜单投影收进「华为音乐」子菜单，但实机右键（歌曲推荐、我喜欢歌单）未显示该子菜单——宿主当前版本 `SongContextMenu` 只接入了旧插件项路径；为保证功能可见可用，已回退为 `ui.registerSongMenuItem` 的原生插件项「下一首播放 / 添加到候播队列」，并移除未生效的模型贡献与诊断代码。③ 声明 `ui.surfaces` 并仅在华为主题生效时挂载 `lyrics.aboveControls` 原生表面：宿主原生歌词页底部控制区上方加一层 28px 同色系渐隐，不加红晕/玻璃框、不接管点击（我们的自绘播放页、主题底栏 `ThemePlayerBar` 与迷你窗 `MiniAmbient` 已覆盖对应区域，不再重复叠层）。④ 声明 `appearance.fonts`：外观中心「歌词」页新增「播放页 / 歌词字族」选项，从宿主字体目录中提供鸿蒙 / 雅黑 / 思源 / 系统等最多四档，写入皮肤设置并同步到播放页标题、歌词与桌面悬浮歌词条；默认仍为 HarmonyOS Sans SC。⑤ 宿主页面过渡统一为 180ms `[0.22, 1, 0.36, 1]` 缓出、上下 4px 淡入淡出，仍在减少动效设置下自动停用；不新增首轮权限项、不改版本号、不发布市场。
- **播放页流畅度与动效打磨**：歌词视口上下渐隐改为 smoothstep 曲线、换行滚动改为 240ms OutQuart，边缘过渡更绵、落位更稳；去掉与华为主题不搭的当前行玻璃高光块/扫光带，当前行继续由宿主字号字重与歌词配色自然区分。封面指针倾斜/悬停/按压的响应从 120ms 放缓到 180ms 缓出，掠动更顺；封面聚焦进出改为 320ms OutQuint。播放/暂停图标改为交叉淡化与轻微缩放，不再硬切 source；不额外加外圈光环，保持实心卵石的干净形态。进度条采样从 30fps 提到 50fps，走秒更细。
- **播放队列改接宿主原生抽屉**：播放页队列按钮在宿主 0.1.15 上优先通过 `page.command("queue")` 打开宿主主窗口的 `PlaybackQueueDrawer`（延后 140ms 派发，避免同一次点击把刚弹出的抽屉收掉），直接获得多队列切换、定位当前、添加到歌单、清空、拖动排序与完整队列标题/总首数等宿主能力；仅当旧宿主不支持 `queue` 命令或返回 Failed/Canceled 时，才回退插件自绘 `QueuePanel`。原生抽屉样式由宿主统一渲染，插件不再维护缩水版队列。
- **歌词排版增强**：外观中心「歌词」页新增「歌词字重」（常规 / 中等 / 半粗 / 粗体，400–700）与「歌词字距」（紧凑 / 标准 / 宽松 / 更宽，-0.5–2px），写入换肤配置并实时传给 `HuaweiLyrics`；当前行在当前字重基础上自动再加重一档，主行与当前行共用同一字距。
- **听歌足迹自定义日期区间**：时间范围新增「自定义」胶囊，展开日期面板（YYYY-MM-DD）校验并应用区间；后端 `footprintRangeInfo` 支持 `custom:start:end`，`footprintRangeAggregate` 按起止日期双边界聚合，非法、倒序或超出今天自动纠正/回退，统计卡与榜单仅显示所选区间数据；报告补充上周/上月聆听秒数字段。
- **队列性能**：`QueuePanel` 的 `ListView` 增加 `cacheBuffer: 480`，长队列只为视口上下多保留一屏 delegate。
- **音量面板复刻宿主原生样式并对齐插件表面**：按宿主 `PlaybackVolumePanel` 当前界面重做——顶部「音量」+ 静音键 + 26 号大号百分比；4px 滑轨 0–100% 跟随主题强调色、100–150% 为暖黄软件增益段并带 100 细竖参考线，下方 0 / 100（可点调回）/ 150 刻度；分割线后状态行（标准音量 / 增益可能影响音质 / 已静音）+ 白色「调回 100%」+ ⓘ 说明展开（宿主同款文案与额外增益 dB）。表面与控件统一到插件 `HmStyle`：深色玻璃底 + 1px 柔边 + 20px 圆角 + HarmonyOS Sans 字体 + 同一套墨色悬停反馈，与队列/皮肤设置面板一致。
- **修复窄面板文字被挡**：播放页右侧皮肤设置等窄容器中，`CenterChoiceRow` 自动切换为「标题在上、选项胶囊在下」的两行布局，歌词字重/字距标题不再被选项挤成「歌…」。
- **外观中心内容风格统一**：六个标签页补齐同一层级的分组引导小标题；性能档位改用与歌词字重/字距一致的单行选项行，并补充「档位说明」；快捷键页的按键速查与性能说明统一为平面列表分组（顶部内边距、底部分隔线、字号层级一致）；「滚轮调节音量」补齐副标题；「更多宿主设置」入口在平面模式下补上悬停反馈与底部分隔线。
- **外观中心融入宿主弹窗**：插件设置弹窗内的外观中心不再绘制内层灰底圆角画布和顶部红色光晕，背景完全透明，直接透出宿主白色弹窗表面；设置分组的圆角玻璃卡片也改为透明平面 + 细分隔线，不再层层套框。
- **外观中心排版统一**：六个标签页全部改为顶部对齐（去掉短页垂直居中），切换标签时分组标题与首张卡片不再一上一下；歌词字重/字距改为单行选项，降低歌词页高度；宿主联动页改为两行等高双栏卡片并补齐副标题，左右卡片上下边缘严格对齐；标签栏与弹窗整体高度保持稳定。
- **配置桥修复**：`cleanPatchPart` 不再把所有数值四舍五入并截断到 0..200（此前会把 `lyricWeight: 700` 清成 200 导致整笔配置被宿主校验拒绝），改为保留两位小数、范围 -1000..1000，具体合法性交给 theme/skin validate。

#### 终极整合版（稳定性 / 性能 / 体验统一 / 听歌足迹 3.0 / 无障碍）

> 版本号仍固定为 **1.2.3**，不改 manifest 简介、不新增权限、不发布市场（等用户明确许可）；实施前备份见 `huawei-music-theme-1.2.3-before-ultimate.echomod`。

- **体验修复**：歌词滚动锚点在窗口拖动/缩放期间改用 150ms 防抖（宽高连续变化时只标记 `resizing`，稳定后一次性 `scrollToCurrent`），避免拖窗或全屏切换时逐帧重算当前行位置；「跟随宿主背景」开关待宿主 0.1.16 正式发布后随 `ui.lyricsPage.hostBackground` 一起接入。移除播放页跟随鼠标移动的 460px 红色「指针光斑」（`pointerSpot`）并停止把指针位置传给播放页流光，解决鼠标移动时在暗色玻璃背景上出现明显红圆圈底光的问题；封面倾斜、专辑墙视差与进度点光晕等指针反馈保持不变。
- **性能与资源**：主题页 `ThemeBackdrop` 的 GPU 流光不再写死 `performanceMode: "auto"`，改为读取实际性能档位（`auto / smooth / saver`）并随设置即时切换；「省电」档彻底停掉 `FlowLight` 与 `SpectrumProbe`，`flowPlaying` 同时要求页面可见。桌面悬浮歌词窗的两个常驻 Timer 改为按窗口激活、最小化与播放状态启停：暂停/无曲目/后台时停止 80ms 采样，配置同步从 600ms 放宽到 1500ms，恢复播放或窗口激活时立即补一帧。
- **无障碍与键盘**：`HmSlider` 支持 Tab 聚焦与 ←/→/↑/↓ 步进、PageUp/PageDown 十倍步进、Home/End 到两端，落盘用 220ms 防抖避免长按频繁写入，并绘制不干扰拖动的焦点环；外观中心的标签页、开关（`CenterSwitch`）、选项胶囊（`CenterChips`）与听歌足迹的页签/时间范围补齐 `Accessible` 角色、名称、选中/勾选状态与空格/回车/方向键操作；外观中心标签栏支持 ←/→ 循环切换。
- **听歌足迹 3.0**：时间范围新增「近 7 天」，前后端同步支持 `range=7`；范围胶囊与页签增加键盘焦点态，便于快速在「全部 / 近 7 天 / 近 30 天 / 近 90 天 / 今年」间切换。
- **稳定性与一致性**：队列面板进场动效补上 `Theme.store` 空值保护；README 清理已移除的歌词专注描述、修正外观中心页数与时间范围说明，补充终极版行为说明。

#### 生态融合大版本（宿主联动 / 听歌足迹 2.1 / 导航与时钟收口）

> 版本号仍固定为 **1.2.3**，不改 manifest 简介、不发布市场（等用户明确许可）；实施前备份见 `huawei-music-theme-1.2.3-before-ecosystem.echomod`。

- **新增「宿主联动」页（外观中心第六页）**：主题氛围 / 播放页 / 歌词 / 性能 / 快捷键之后新增第六个标签；实时读取并订阅宿主设置域 `playback / shell / appearance / lyrics / mini / desktop`，页面打开时建立 `settings.observe`，离开或隐藏立即释放。直接可调：音量渐变与渐变时长、全局动效、歌词动态封面 / 隐藏已播放 / 缩放动效、宿主窗口与浮层毛玻璃、迷你歌词与桌面歌词置顶；其余宿主设置提供「打开宿主完整设置」按钮走官方 `ui.navigation.navigate({ name: 'settings' })`。宿主设置页修改后通过订阅实时回显。页面视觉对齐其余标签页：分组标题改用同款小标题文字，状态提示单独一行不再与标题挤在一起；两列间距统一为 12，底部入口改为与卡片同圆角/同描边的「更多宿主设置」说明行（含标题、副标题与「打开设置」胶囊），不再使用单独的占位条。
- **插件联动开关**（写入 `link.prefs`，默认策略保守）：① 缺封面兜底（默认开启）——经 `ctx.cover.setFallback` + `createThemedIconCoverUrl` 仅在 empty/error 场景显示华为红音乐图标；② 华为红应用图标（默认关闭）——经 `ctx.appIcons.set` 替换宿主窗口与托盘图标，关闭即 dispose 恢复默认，新增 `assets/app-icon.png`（512）与 `assets/tray-icon.png`（128）；③ 宿主浮层材质联动（默认关闭）——仅华为主题生效期间经 `ctx.appearance.setOverride` 微调 `surface.floating/dialog` 与 `material.blurSigma/backdropFillOpacity`，切换 / 关闭主题或停用立即 dispose，不改用户主题选择；④ 播放栏悬浮歌词开关（默认关闭）——经 `ui.registerPlayerbarActionDefinition` 注册「悬浮歌词」动作，点击切换并刷新高亮态。
- **快捷入口与跨插件协作**：`ui.registerShortcutCard` 注册「听歌足迹」「桌面悬浮歌词」两张可固定卡片；`ctx.plugins.registerCommand` 公开 `open-footprints`、`toggle-floating-lyrics`、`get-footprint-summary` 三个命令（`1.0.0`），停用自动 dispose。未擅自调用第三方分享插件私有命令，分享入口继续由宿主落到第三方插件。
- **听歌足迹 2.1（备份与恢复）**：使用 `ctx.files`（`localFiles` + `files.dialogs/files.references/files.io`）在用户点击时打开原生选择框：导出 `huawei-footprint-日期.json`（完整可恢复）与 `huawei-footprint-日期.csv`（概览、歌曲榜、歌手榜、每日趋势，带 UTF-8 BOM 便于表格软件）；导入先读取并预览（累计播放、聆听时长、活跃天数、听过歌曲、记录区间、文件名），再选「合并导入」（相同日期/歌曲取较大值，保留当前目标）、「覆盖恢复」（恢复前在插件私有存储 `footprint.before-import` 留快照）或重新选择；两种导入都写入任务中心，失败/取消不写半截文件。页头新增「备份与恢复」按钮与 `HmModal` 备份弹层。
- **返回导航收口**：移除 `huawei.return-arm` / `huawei.return-consume` 内部命令与 `returnRoute` 全局变量；播放页仅在 `ui.navigation.navigate` 确认成功后通过官方 `ui.setState` 记录来源路由与时间戳，常驻播放条用 `ui.navigation.observe` 监听回到来源路由后清除标记并重新打开播放页（10 分钟过期保护），保留 `read()` 轮询兜底。
- **播放时钟收口**：manifest 正式声明 `playback.clock`；播放页、控件、歌词与悬浮歌词条统一读取宿主共享 `player.clock` / `samplePosition()`，主窗共享采样透传 `sharedPosition`，不再各自重复采样。
- **权限与声明**：features 增补 `ui.actions`、`ui.shortcuts`、`ui.navigation`、`cover.themed`、`ui.cover`、`appearance.overrides`、`app.icons`、`files.dialogs`、`files.references`、`files.io`、`tasks`、`tasks.full`、`plugins.catalog`、`plugins.commands`、`playback.clock`；capabilities 增补 `cover`、`appearance`、`appIcons`、`localFiles`。其中 `cover / appearance / appIcons` 授权全部合并进启动时同一轮并发 `permissions.request` 清单（连同 navigation / hostSettings / backdropRead / windows），仍只弹一次「插件授权」，不为新开关另起弹窗；被拒绝时开关显示未授权说明并安全降级。`localFiles` 仅作为 manifest 能力声明，不属于 `ResourceCapability`，不放进 `permissions.request`；导出/导入在点击时通过原生文件选择框按需授权。
- **未接入（明确排除）**：音源 resolver / 自定义曲目 / 多队列 / 收藏 provider、lyrics resolver/write、kugou 99 命令、net.request/downloads/mediaRead、backups provider、process、server.intercept 及过度 raw ui.composition，定位不符或权限面过大。

#### 精简清理（移除分享卡与歌词专注模块）

> 版本号仍固定为 **1.2.3**，不改 manifest 简介、不发布市场（等用户明确许可）；删除前完整备份见 `huawei-music-theme-1.2.3-before-lyric-sqlite.echomod`。

- **移除分享卡 3.0**：第三方插件市场已有成熟的音乐分享插件（如 `music-share-plus`），本插件不再自建分享 UI，也不再用 `ctx.sharing.registerHandler` 抢占宿主右侧工具列的分享入口；删除 `qml/ShareSheet.qml`、`huawei.share-current` / `huawei.share-queue` / `huawei.export-task` / `huawei.audio-images` / `huawei.open-clipboard-share` 内部命令、`huawei.share-card` 歌曲右键菜单项、快捷键 `Ctrl+Alt+S` 与 `Ctrl+Alt+O`、快捷卡片「分享当前歌曲」、导出任务、剪贴板分享监听与酷狗歌手写真兜底；带 `huawei-music://song/<hash>` 标记的剪贴板提示同步移除。**未改动** manifest 的 `description`（按用户锁定规则保持原文）。
- **移除歌词专注模式**：入口、顶栏条、歌词列专注几何/动画、Esc 退出分支与 `assets/icon-lyrics-focus.svg` 全部删除；保留封面聚焦（单击封面）承担沉浸看封面的场景，播放页状态更简单。
- **权限与声明同步**：manifest 移除 features `clipboard.writeImageCapture`、`clipboard.read`、`clipboard.changed`、`sharing.handlers`、`sharing.operations`、`sharing.resolvers`、`kugou.api`、`ui.shortcuts`、`tasks`、`tasks.full` 与 capabilities `sharing`、`clipboardRead`、`kugouApi`；`registerHostPermissions` 移除分享与剪贴板授权分支，启动仍在同一轮并发请求并汇总为一张「插件授权」清单（navigation / hostSettings / backdropRead / windows）。`clipboard.write` 保留给听歌足迹报告复制文字；`lyricEffects`、`sqlite` 与 `Ctrl+Alt+L` 悬浮歌词快捷键保留。

#### 宿主开放能力接入 · 第三轮（歌词动效 / SQLite 听歌足迹存储 · 可回退）

> 版本号仍固定为 **1.2.3**，不改 manifest 简介、不发布市场（等用户明确许可）；回退备份为 `huawei-music-theme-1.2.3-before-lyric-sqlite.echomod`。

- **歌词动效**：manifest 新增能力 `lyricEffects` 与 feature `lyrics.effects`；经 `lyricEffects.registerEffect('huawei.lyric-polish')` 为页面与桌面歌词加极轻的字距微调（letterSpacing 0.2），不改颜色、不接管滚动、不改宿主原绑定；接口不可用时自动跳过。
- **SQLite 听歌足迹存储**：manifest 新增能力 `sqlite` 与 feature `storage.sqlite`；新增命名数据库 `footprint`（迁移 v1：`footprint_stats(key TEXT PRIMARY KEY, json TEXT NOT NULL)`）。听歌足迹在原有 KV 之外双写 SQLite，加载时若数据库副本的总播放次数更新则采用数据库副本；旧版 KV 数据首次自动迁入数据库；KV 继续保留作为兼容/回退副本。清空足迹会同步写入 SQLite。

#### 宿主开放能力接入 · 第二轮（剪贴板识别 / 酷狗歌手写真）

> 版本号仍固定为 **1.2.3**，不改 manifest 简介、不发布市场（等用户明确许可）。

- **剪贴板读取与监听**：manifest 新增能力 `clipboardRead` 与 features `clipboard.read`、`clipboard.changed`；启动授权时在同一轮并发 `permissions.request` 里合并请求「clipboardRead」，不产生额外弹窗。授权后监听剪贴板变化，发现 `huawei-music://song/<hash>` 分享标记时用宿主通知提示（不自动打开）；新增快捷键 `Ctrl+Alt+O`，读取剪贴板并通过 `sharing.open` 在宿主确认下打开对应歌曲，新增内部命令 `huawei.open-clipboard-share`。
- **酷狗歌手写真**：manifest 新增能力 `kugouApi` 与 feature `kugou.api`；新增内部命令 `huawei.audio-images`，经 `ctx.kugou.request('audioImages', …)` 读取公开歌手图片；分享卡 3.0 在宿主没有提供封面时自动用歌手头像/写真兜底，避免封面空白。

#### 宿主开放能力接入（快捷键 / 快捷卡片 / 任务中心 / 分享解析）

> 版本号仍固定为 **1.2.3**，不新增授权能力、不改 manifest 简介、不发布市场（等用户明确许可）。

- **宿主快捷键**：经 `ctx.shortcuts.registerShortcut` 注册 `Ctrl+Alt+L`（开关桌面悬浮歌词条，同步写回皮肤配置）与 `Ctrl+Alt+S`（把正在播放的歌曲直接打开为华为风分享卡）；由宿主统一做冲突检测，停用自动撤销。
- **宿主快捷卡片**：经 `ui.registerShortcutCard` 注册「分享当前歌曲」卡片，点击即分享正在播放的歌曲。
- **任务中心**：分享卡 3.0 复制图片时经 `ctx.tasks.registerTask('huawei.share-export')` 在宿主任务中心显示进度，成功自动收起、失败保留错误信息、超时/关闭/取消失败正确收尾；新增内部命令 `huawei.export-task`（无新增权限）。
- **分享解析**：分享文案附带 `huawei-music://song/<32位hash>` 标记，插件经 `sharing.registerResolver` 注册解析器，剪贴板或外部分享文本中的该标记会被宿主识别为歌曲目标并在确认后打开（只解析，不产生副作用）；新增内部命令 `huawei.share-current`。
- **声明同步**：manifest `requires.features` 增补 `ui.shortcuts`、`input.shortcuts`、`tasks`、`tasks.full`、`sharing.resolvers`；`capabilities` 与启动权限清单保持不变。

#### 全插件整体化（「一个华为音乐」）

> 版本号仍固定为 **1.2.3**，不新增权限、不改 manifest 简介、不发布市场（等用户明确许可）。

##### 一、设计系统与共享组件
- `HmStyle.qml` 新增间距阶梯（`space2` … `space28`）、标题字体助手 `hmTitle()` 与弹层 token（遮罩 `#99000000`、深/浅弹层底色 `#1d181b` / `#ffffff`、描边 `#2bffffff` / `#16000000`、顶部红光晕高度 140）；`HmSlider.qml` 的华为红渐变、光晕与圆钮配色全部改接 `HmStyle`，裸动画时长改用 `HmMotion`。
- 新增通用关闭键 `qml/HmCloseButton.qml`（30px 圆形热区、悬停反馈、`Accessible.name`「关闭」）与统一弹层骨架 `qml/HmModal.qml`（遮罩、24 圆角、顶部红光晕、标题/副标题、统一关闭键、自适应宽高 780/620 或 540、点遮罩关闭），后续弹层只需提供内容。
- `FootprintSheet.qml`（热力图当日详情 / 榜单档案）删去自绘遮罩与标题栏约 100 行，改用 `HmModal`；`FootprintReport.qml`、`QueuePanel.qml` 的关闭键改用 `HmCloseButton`；`MiniAmbient.qml` 的封面氛围交叉淡入改走 `motion.slow` 并接入统一边框色。

##### 二、设置入口收口
- `AppearanceCenter.qml` 新增 `allowedTabs` / `initialTab` / `embeddedMinHeight` / `tabModel`：按允许标签渲染、单页时隐藏标签行与分割线、高度只按允许的页计算，配置在完成时先定位默认页再加载。
- 宿主注入的换肤设置 `SkinSettings.qml` 与主题设置 `ThemeSettings.qml` 不再维护第二套界面，重写为 `AppearanceCenter` 的薄壳：换肤设置只展示「播放页 / 歌词」（默认播放页），主题设置只展示「主题氛围」；与插件管理页「华为音乐 设置」读写同一份状态，滑块、光晕与读数完全一致。
- 宿主面板无缝融合：`AppearanceCenter` 新增 `hostPanel` 模式（`SkinSettings.qml` / `ThemeSettings.qml` 启用），不再在宿主自带的面板里再画一层深红画布、红光晕和额外边距，卡片与列表直接落在宿主面板底色上；同时修复配置读取回调在面板关闭后才返回导致的 `Cannot read property 'pending' of null` 告警。
- 滑块步进细化为 1%：AppearanceCenter.qml 里「玻璃折射强度」「歌词字号」「歌词行距」「悬浮歌词条不透明度」四处滑块由 2 / 4 / 5 的粗步进统一改为 step: 1，拖动时按 1%、2%、3%… 连续变化，不再按 2、4、6、8 跳变；主题氛围的三根滑块原本即为 1% 步进。

##### 三、听歌足迹按需加载
- `FootprintsPage.qml` 的当日详情 / 报告由常驻实例改为按需 `Loader`，未打开时不再构造弹层与 8 页报告；报告内动画时长统一改接 `HmMotion`。修复 `FootprintSheet` 迁移到 `HmModal` 后残留的 `card.width` 引用（改为 `modal.dialog.width`），当日详情统计格与「那天听过的歌」占位格恢复正常。

##### 四、实机验收
- 重启后启动 0 条插件 QML 警告；听歌足迹总览 → 热力当日详情（含三项统计与时段分布）→ 关闭 → 8 页听歌报告 → 关闭 → 听歌目标三滑块弹层 → 取消，全链路正常。
- 插件管理页齿轮打开「华为音乐 设置」五页标签、固定高度切页不跳动；播放页、音量面板、播放队列（新圆形关闭键可关）与分享卡 3.0（五种模板 / 倍率 / 三按钮）回归正常。
- 插件简介保持锁定原文；权限清单不变。

#### 超大版本（GPU 光场 + 沉浸歌词专注 + 桌面悬浮歌词 + 分享卡 3.0 + 华为外观中心 + 听歌足迹）

> 版本号按用户要求固定为 **1.2.3**，不再进位。本版本把此前积累的四个方向一次性做成一套完整体验，未发布到市场前均为本地验收版。

##### 一、GPU 光场引擎（着色器 + 动效收敛）
- 新增 `qml/shaders/flow.frag`（GLSL 440，编译为 `flow.frag.qsb`，Quick 目标）：三层 fbm 噪声丝带 + haze + 指针柔光；uniform 输入由主色 / 次主色 / 高光 / 指针位置 / 能量 / 进度 / 强度 / 明暗驱动，输出预乘并乘 `qt_Opacity`，alpha 上限 0.62，不压前景文字可读性。
- 新增 `qml/FlowLight.qml`：主题页与播放页共用的 GPU 流光光带组件。`FrameAnimation` 只在「可见 + 播放中 + 有速度 / 有余能」时才走帧；`smooth` 档 31ms 节流约 30fps；暂停 / 无曲时速度与能量收敛到 0 后自动停帧；`saver` 档隐藏不绘制；着色器加载失败自动回退静态对角渐变。
- 播放页：`PlayerSkin` 取宿主 `PlaybackSnapshot.coverColor` 混华为红得到流光双主色；光带叠在暗场之上、前景之下，指针位置驱动柔光跟随；新增「指针光斑」；空间光感 2.0 —— 切歌时专辑墙做一次 0.35→1 的景深推进（略远略淡推回常态），液态玻璃 `refraction` 接「玻璃折射强度」设置（默认 72）并联动 `dispersion`；`HuaweiLyrics` 当前行加入「歌词琉璃流光」：低频能量驱动的暖白扫光带，暂停 / 无频谱自动归零。
- 主题页：`ThemeBackdrop` 同样接入 `FlowLight`（封面主色 + 华为红），强度跟主题「氛围光强度」与明暗联动。
- 设置项：主题页与播放页设置各新增「流光光带（GPU）」开关；播放页设置新增「玻璃折射强度」滑块（0–100，步进 4）；`entry.mjs` 的 `themeDefaults` / `skinDefaults` 新增 `flowLight`、`glassRefraction` 并纳入校验。

##### 二、新功能
- **沉浸歌词专注模式回归**：播放页顶栏歌名行新增「歌词专注」圆钮（`assets/icon-lyrics-focus.svg`）；进入后左侧封面列淡出让位，歌词列展宽并放大字号（约 28px，随歌词字号设置缩放）、关闭「隐藏已播放歌词」、滚动定位到当前句、顶部出现小封面胶囊 + 歌名 / 歌手 +「退出专注」；与封面聚焦互斥，Esc 退出顺序为 速查 → 封面聚焦 → 歌词专注 → 面板 → 播放页。
- **桌面悬浮歌词窗（`ctx.windows`）**：`manifest.json` 新增 `windows` 能力、`windows.custom` 功能与 `windows` 声明（`lyrics-bar`：760×112、透明、置顶、跳过任务栏、可拖动、记住位置、允许移出工作区）；新增 `qml/FloatingLyrics.qml`：玻璃胶囊外形 + 左侧华为红氛围余光 + 64px 圆角封面（MultiEffect 遮罩）+ 当前句 / 翻译 + 句内细进度条 + 右侧状态圆标（锁 / 播放 / 暂停）；双击播放 / 暂停、左键拖动、右键锁定（点击穿透，锁定后右键解锁）；悬停提示「拖动移动 · 双击播放/暂停 · 右键锁定」。
- 悬浮歌词设置（播放页设置末尾与外观中心「歌词」页均可调）：开关、不透明度 30–100、置顶、锁定（点击穿透）。`entry.mjs` 新增 `huawei.float-config` / `huawei.float-patch` 内部桥；首次开启时在插件授权清单里请求「独立窗口」（与启动授权同一轮合并为同一次确认，不新增额外弹窗）。
- **歌曲右键菜单三项**（`ctx.ui.registerSongMenuItem`）：下一首播放（`playlist.append(..., "next")`）、添加到候播队列（`"last"`）、按华为风分享（拼网易云歌曲链接并打开分享面板）；支持多选（最多 500 首）与选中数量提示。
- **分享卡 3.0**（`qml/ShareSheet.qml`）：模板从 2 种扩到 5 种 —— 标准卡 / 歌词卡 / 焦点歌词卡（暗场 + 顶部红带 + 大号当前句）/ 队列卡（当前队列前 6 首，当前行红膜）/ 长图歌词（432×900，顶部封面 + 歌名 + 围绕当前句的 7 句歌词 + 品牌条）；导出倍率 2× / 3× 超清；歌词长图导出时隐藏常规卡面元素并按长图高度裁剪。
- **华为外观中心**（`ctx.ui.registerPage` + `registerSidebarItem`，`qml/AppearanceCenter.qml`，侧栏「华为外观中心」）：五个标签页 —— 主题氛围（红光晕 / 封面环境色 / 氛围光强度 / 背景呼吸 / 流光光带 / 沉浸光感开关与强度 / 品牌水印）、播放页（液态玻璃 / 玻璃折射强度 / 流光 / 封面倾斜 / 专辑墙 / 玻璃底色 / 氛围光 / 封面脉冲）、歌词（字号 / 行距 / 副行跟封面主色 / 悬浮歌词全套）、性能（三档说明 + 切换）、快捷键（键盘与滚轮开关 + 按键表）。通过 `entry.mjs` 的 `huawei.config-read` / `huawei.config-patch` 读写主题与皮肤设置，改动实时同步到宿主主题页 / 播放页设置。
- **听歌足迹**（`qml/FootprintsPage.qml`，侧栏「听歌足迹」）：`entry.mjs` 监听宿主 `trackchange` 记录播放（同曲 8 秒去抖），在插件私有键值存储 `footprint.stats` 里累计总次数、按天次数（保留 120 天）与单曲 Top 60（按次数、再按最近时间排序），15 秒定时落盘、停用时立即落盘；页面显示今日 / 累计 / 上榜歌曲 / 起始日期、近 7 天柱状图与最常听的歌，支持二次确认清空（`huawei.footprint-read` / `huawei.footprint-clear`）。
- **快捷键速查浮层**（`PlayerSkin.qml`）：按 `?`（Shift+/）或 `F1` 呼出 / 关闭，列出播放页真实生效的按键（Space、←/→、↑/↓、Esc、?、双击封面、右键歌词），点击遮罩或 Esc 关闭；封装为模态玻璃面板，不遮挡播放快捷键层以外的交互。

##### 三、性能与无障碍
- 流光在 `saver` 档不绘制、`smooth` 档 30fps、窗口失焦 / 最小化 / 减少动效自动收敛停帧；歌词扫光只在播放中且有低频能量时走帧。
- 新增的歌词专注圆钮、快捷键速查、外观中心与听歌足迹控件均设置 `Accessible.name` / 可键盘可达的点击区域；既有播放页无障碍标注保持不变。
- `manifest.json` features 补 `ui.pages`、`ui.sidebar`、`ui.songMenu`、`storage`；`capabilities` 新增 `windows`（与 `sharing` / `navigation` / `hostSettings` / `backdropRead` 一起由启动同一轮合并授权清单统一请求）。

##### 四、文档与校验
- README、CHANGELOG、VERSIONING 与本版本实现同步；插件简介保持用户锁定的一句不改；`echo-plugin validate` 校验通过后交付本地安装包，**未发布到市场**（等用户明确许可）。

##### 五、分享卡 3.0 与华为外观中心 · 实机验收修复
- **分享卡 3.0 弹不出来（根因修复）**：`ShareSheet.qml` 的 `albumLabel` 重复写了两次 `visible`，QML 组件构造失败（宿主报 `Property value set multiple times` → `Dialog component must be an Item with plugin/dialog properties`），整个分享弹窗无法打开；删掉重复属性后五种模板、倍率与三按钮全部正常。
- **插件页注入告警**：`AppearanceCenter.qml`、`FootprintsPage.qml` 根节点补 `property var context: null`，与 `required property EchoPluginContext plugin` 一起满足宿主页面注入契约，日志不再出现 `Cannot assign to non-existent property "context"`。
- **外观中心按钮/滑块「点了不动或回弹」（根因修复）**：宿主 `configuration.patch()` 是**异步落盘**，返回时 `values` 还是旧值，此前 `huawei.config-patch` 立即回读快照会把界面 1:1 覆回旧值。现在命令桥返回 `{ ok, snapshot, error }`（只表达是否受理），页面 `patch()` 做乐观合并后由确认定时器轮询 `huawei.config-read`，比对到落盘值才定稿，宿主忙时 160ms 退避重试最多 3 次，校验失败立即按真实快照回退；滑块点击定位（外扩 9px 命中区 + `valueAt` 映射）一并生效。实机验证性能档位「自动 ↔ 省电」点击即选中、落盘并跨重启保留，五个标签页的开关同样即时写入。
- **分享卡 3.0 细节**：焦点歌词/长图歌词统一走 `usableLyric` 过滤，制作名单、`合声编写：…`、`录音室：…`、`OP: …` 等署名行不再被当成歌词；长图歌词模板在封面区新增竖版缩略预览（176×296）+ 暗场盖层，导出长图取围绕当前句的最多 11 句（预览只显示前 5 句），2× 导出实测 768×1800、画面填满、无多余署名。
- **队列卡素材桥**：`entry.mjs` 新增 `huawei.share-queue`（`queuePeek` 读当前队列前 6 首），弹窗子上下文读不到 `playlist.snapshot` 时也能显示「发如雪 / 晴天 / 青花瓷 / 稻香 / 告白气球 / 搁浅」等真实队列。

#### （插件简介精简）

- 精简 `manifest.json` 的插件简介：原来一整段功能全表在插件管理卡片和悬浮提示里铺满整屏，现收成一句话亮点（华为红玻璃质感主题与平板双栏播放页、空间光感专辑墙、封面 3D 倾斜与聚焦、液态玻璃背景、对齐宿主的音量与队列面板、自绘歌词与分享卡、频谱音浪与键盘快捷键）。功能、代码与包内容与 1.2.2 完全一致，只有简介文本与版本号变化（1.2.2 已发布，按「同一版本号包内容不可变」规则进位到 1.2.3）。

#### 鸿蒙 7 风设置控件与图标（华为红）
- 新增 `qml/HmSlider.qml`：按鸿蒙 7「声音和振动」风格自绘的通栏滑块 —— 上行是华为红线性图标 + 标题 + 右侧数值，下行是通栏粗胶囊轨道（22px 圆角）、华为红渐变已填段（`#c9302a → #ff6559`）、28px 白色圆钮带细红边；按住拖动时圆钮外浮出双层红色柔光晕、圆钮微放大至 106%。`value` 保持外部绑定不变，拖动只改 `live`，松手 `commit(live)` 并在落盘确认前保持显示不回弹，避免宿主异步写配置时滑钮回跳；支持点击轨道任意位置跳值、键盘无障碍 `Accessible.Slider` 标注、禁用态 42% 透明度。
- `qml/HmStyle.qml` 增加滑块与图标 token（底轨深浅色、填充渐变起止、圆钮描边 / 拖动色、光晕色、`iconAccent #f04438`）。
- 新增 24 枚鸿蒙 7 风线性 SVG 图标（`assets/icon-*.svg`，24 viewBox、1.8 描边、圆头圆角、华为红 `#f04438`）：glow / sun / pulse / wave / eye / sparkle / badge / cover / droplet / prism / tilt / grid / card / text-size / line-gap / translate / pip / opacity / pin / lock / gauge / keyboard / mouse / align。
- 华为外观中心五页全部改用新滑块与图标：每个条目左侧 20px 华为红线性图标；`CenterSlider` 内联组件移除，统一复用 `HmSlider`；各页内容包进 20px 圆角分组卡片（`CenterCard`，深色 `#12ffffff` / 浅色纯白 + 1px 描边），歌词页拆成「歌词排版」「桌面悬浮歌词」两张卡，性能页胶囊与说明卡同步换新圆角与图标。
- 宿主注入的主题设置（`ThemeSettings.qml`：华为红光晕 / 环境色强度 / 光感强度）与换肤设置（`SkinSettings.qml`：歌词字号 / 歌词行距 / 歌词位置 / 玻璃折射强度 / 悬浮歌词条不透明度）一并换成 `HmSlider`，保留原有拖动实时写入、松手落盘、宿主歌词字体同步与 `Binding` 回显逻辑；滑块在宿主设置面板内改为整行通栏布局，标题 / 数值颜色跟随 `Theme.floatingText` / `Theme.floatingSecondaryText` 并按 `Theme.dark` 切换底轨深浅色。
- 实机验收：外观中心「主题氛围 / 播放页 / 歌词 / 性能 / 快捷键」五页图标与卡片显示正常；拖动「华为红余光」（40%→50%）与「氛围光强度」（55%→54%）过程中可见红色光晕、松手后数值保持不回弹且跨重启保留；宿主日志无 QML 警告。
- 外观中心内容列由 860 收窄到 640 并水平居中（卡片内滑轨约 600 宽，五页统一），滑块比例更贴近鸿蒙 7 设置页，避免通栏过长、数值落点难控；`HmSlider` 轨道高度与圆钮尺寸不变，宿主注入的面板不受影响。

#### 全模块查缺补漏（修复与优化）

- 外观中心滑块范围与宿主校验、宿主设置面板统一：歌词字号 80–150（原 80–180 会被宿主校验拒收并回退）、歌词行距 40–200（原 100–200，低档位调不下去）、玻璃折射强度 step 4（与换肤面板一致）。
- 外观中心页面被宿主复用：重新回到页面时自动 `huawei.config-read` 刷新快照，避免在换肤设置或主题设置里改过的值仍显示旧数；轮询只在可见时进行。
- 外观中心「锁定悬浮歌词条」副标题与真实行为对齐（锁定即鼠标穿透，需在本页或换肤设置关闭解锁）。
- 外观中心依赖项禁用态补齐：关闭「封面氛围染色 / 沉浸光感 / 液态玻璃背景 / 桌面悬浮歌词条」时，对应的氛围光强度、沉浸光感强度、玻璃折射强度、歌词条不透明度滑块以及置顶 / 锁定开关同步置灰（42% 透明度且不可点击），与换肤面板与主题设置面板一致。
- 听歌足迹空态修复：没有记录时列表高度归零、空态提示居中显示在卡片内，不再被撑到卡片外；轮询仅在页面可见时运行，进入页面立即刷新。
- 听歌足迹统计健壮性：插件读盘完成前到达的 `trackchange` 先排队、读完回放，不再被覆盖丢失；停用时清空队列。
- 悬浮歌词条：`悬浮歌词条置顶` 开关现在会实时调用 `setAlwaysOnTop` 生效（此前只在首次打开窗口时设置一次）；锁定后鼠标穿透失败时仍可右键解锁兜底；移除未使用的 `flowOn` 绑定；宿主报窗口打开失败改为 `state >= 3` 统一判断，窗口被系统方式关闭后再次同步会重新显示。
- 悬浮滑块交互手感：按住圆钮边缘拖动时保留抓取偏移，圆钮不再被瞬间吸到指针正下方；点击轨道空白处仍可跳值。
- 宿主静态自检：全部 QML 通过重复属性 / id / Controls 导入 / 资源引用检查，日志无新增 QML 警告。
- **插件管理页「设置」齿轮可用**：`entry.mjs` 的 `registerPages` 新增 `ctx.ui.registerSettings("qml/AppearanceCenterSettings.qml")`，此前只注册了主题级与皮肤级 `settingsComponent`，插件级 `ui.settingsComponent` 为空，宿主卡片把齿轮置灰并显示「该插件没有提供设置项」。新增 `qml/AppearanceCenterSettings.qml` 作为弹窗壳，复用 `AppearanceCenter` 的嵌入模式（`embedded: true`）：隐藏大标题与内层 Flickable，高度按内容 `implicitHeight` 撑开，由宿主 640 宽设置弹窗统一滚动；弹窗内画一块同款底色（深色 `#141012` / 浅色 `#f6f2f3`）、20px 圆角、1px 描边与顶部红色光晕的内嵌画布，卡片叠上去后的底色与光晕与外观中心风格一致；内边距 20 / 18，标签间距统一为 16；嵌入高度取最长标签页与 600 逻辑像素固定基线的较大值，切到「性能 / 快捷键」等短页时宿主弹窗不再随内容收缩而上下跳动；标签栏以下留出固定内容区，短页卡片在该区域垂直居中，标签栏位置保持不动、底部不再大片留空。
- **入口收口（二选一取插件设置弹窗）**：外观设置只保留「设置 → 插件 → 华为音乐卡片齿轮 → 华为音乐 设置」一个入口（弹窗内嵌华为外观中心五页）；删去 `registerPage("appearance-center")` 与侧栏「华为外观中心」项，不再占用侧栏一级导航，侧栏只保留内容型页面「听歌足迹」。`AppearanceCenter.qml` 留作弹窗内容组件，`AppearanceCenterSettings.qml` 作为唯一外壳；README 同步说明。
- **听歌足迹内容扩充**：① 新增「聆听时长」统计——`entry.mjs` 每 5 秒采样一次当前是否真的在播放（`player.playing && player.hasTrack`），按墙钟累计到今日 / 累计 / 单曲 / 歌手（单次最多 10 秒防休眠跳变），随足迹一起落盘；② 新增活跃天数、当前连续听歌天数与历史最长连续纪录、近 7 天总次数与总时长、前 7 天对比、单日最高；③ 歌曲榜补充专辑与累计时长，新增「常听歌手」Top 10 横向占比条与「最近播放」12 条时间线（今天 / 昨天 + 时刻）；④ 统计卡改为「今日播放（含今日聆听时长）/ 累计播放（含活跃天数）/ 累计聆听（含日均）/ 连续听歌（含最长）」，足迹起始日并入副标题；旧版 `footprint.stats` 读入时自动补齐新字段、保留已有次数（并用已有歌曲记录回填歌手榜），清空会一并重置；`trackchange` 监听改为 `immediate=false`，修复每次启动/启用插件时把当前已加载歌曲误计一次播放的问题。
- **听歌足迹 · 大版本更新（四页报告）**：页内改为「总览 / 榜单 / 趋势 / 成就」四个胶囊标签页。① 总览：四张统计卡 + 近 7 天柱状图 + 近 10 周听歌热力图（10×7 格子按当日次数分四档华为红，悬停显示日期 / 次数 / 时长，右侧摘要最活跃星期、最常听时段、本月聆听与环比）+ 听歌画像四格（最爱歌手、单曲循环王、最常听时段、最活跃星期）+ 最近播放；② 榜单：最常听的歌、常听歌手（占比条）、最爱专辑（Top 12 新聚合）三列；③ 趋势：本月播放 / 本月聆听 / 近 30 天 / 日均播放摘要、近 30 天柱状趋势、24 小时时段分布、星期分布；④ 成就：15 枚勋章（初次播放、百首、千曲、1/10/24 小时、连续 3/7/30 天、单曲循环、探索 20 首 / 10 位歌手、夜猫子、清晨耳朵、活跃 30 天），已点亮 / 未点亮态 + 进度条与百分比。`entry.mjs` 足迹数据新增 `hours[24]`、`weekdays[7]`、`totalTracksSeen` / `totalArtistsSeen`、`firstAt`，报告新增 `last30`、`heatWeeks`、`hours`、`weekdays`、`monthPlays / monthSeconds / prevMonthPlays`、`albums`、`achievements`；旧数据读入时用最近播放时间戳回填时段/星期、用歌曲榜回填歌手榜与探索数。实机验证四个标签页渲染、热力图悬停、数据跨重启保留，宿主日志 0 条 QML 警告。
- **听歌足迹 2.0 · 超级大版本升级**：
  - **数据底座**：`footprint.stats` 新增按天明细 `daily`（近 120 天 × 每天汇总 + 时段次数 + 最多 30 首歌的当日次数/时长）、目标 `goals`（每日聆听分钟数 / 每日播放次数 / 每周播放次数）与 `milestones`（10 个里程碑的解锁时间）；旧数据自动迁移（按天次数/时长回填空明细，按现有记录估算回填里程碑），清空时保留目标设置。
  - **时间范围筛选**：总览与趋势页右上增加「全部 / 近 30 天 / 近 90 天 / 今年」胶囊；统计卡、榜单三列、听歌画像、时段/星期分布与最近播放按区间联动（全时间聚合保留为「全部」，区间明细从升级后开始积累）。
  - **热力日历 + 当天详情**：总览热力图 10×7 格子可点击，弹层显示当天播放次数、聆听时长、时段分布与歌单（历史旧日期只保留汇总时给出说明）。
  - **歌手 / 歌曲 / 专辑档案**：榜单每行可点击打开档案弹层，显示播放次数、累计聆听、首次/最近记录、近 30 天趋势小柱状图与代表歌曲/每日记录。
  - **我的听歌报告**：全屏 8 页分页海报（封面、陪伴时长、本命歌手、单曲循环、听歌时刻、热力足迹、成就墙、结语），底部圆点与左右按钮翻页，末页可复制文字摘要到剪贴板。
  - **听歌目标与打卡**：总览新增目标进度卡（今日聆听/播放进度条、连续达成天数、本周播放进度），「听歌目标 / 编辑目标」弹层使用 HmSlider 三根鸿蒙 7 风滑块（0 为不设目标），保存后即时刷新并落盘；「听歌目标」按钮同时放在页头。
  - **里程碑时间线 + 成就扩容**：成就页新增「听歌生涯里程碑」卡片（已解锁项链 + 下一站提示）；成就从 15 枚扩到 24 枚，分「坚持 / 探索 / 时长 / 回响 / 时刻」五类，新增半百时光、深度单曲、听歌半百、群星环绕、专辑巡礼、单日爆发、周末玩家、午后旋律、华灯初上，支持分类胶囊筛选。
  - 新增内部命令 `huawei.footprint-day` / `huawei.footprint-detail` / `huawei.footprint-goal`，`huawei.footprint-read` 支持 `{ range }`，不新增宿主权限；新增 `qml/FootprintSheet.qml` 与 `qml/FootprintReport.qml`，宿主日志 0 条 QML 警告。

## 1.2.2 · 特别版（空间光感 + 封面手感 + 封面聚焦 + 液态玻璃背景）

### 质量修复与细节收口

- 发布前全模块体检的小修小补：① 队列内搜索框失去焦点（点了列表行、空白处，或面板正在退场）时把键盘焦点还给播放页快捷键层，空格 / ←/→ 不再出现「焦点悬空、按键没反应」；② 播放页皮肤自愈的一次性补检定时器收进句柄表，插件在 1.2 秒内被停用或卸载时随 `deactivate` 一起撤掉，不会在停用后再调用宿主 `useSkin`；③ 清掉几处早已不用的死代码（`HuaweiControls.lyricLineStarts()`、`HuaweiLyrics.rowText()` / `slotFont`、`PlayerSkin.shownCover()` / `toggleCoverFocus()`）；④ README / VERSIONING / manifest 描述同步到当前实际行为（队列面板对齐宿主、键盘快捷键、音量面板 28 号百分比、频谱 16 段 30fps）。
### 播放队列与音量面板

- 播放队列面板**内容向宿主队列抽屉（`PlaybackQueueDrawer` / `PlaybackQueueRow`）再对齐一轮**（`qml/QueuePanel.qml`，样式仍为华为风）：① 预览其他队列时，原来的中性「返回正在播放 · 歌名 ›」细条换成宿主同构的「▶ 继续播放 + 歌名」主操作——华为红向右渐隐胶囊、悬停/按下逐档提亮，点击回到正在播放的队列；② 当前播放行正在切歌/缓冲（宿主 `player.loading`）时，左侧播放键换成旋转弧线（减少动效时停成静止弧），对应宿主队列行的 loading 态；③ 队列面板打开时键盘 ←/→ 切换上一/下一预览队列（宿主抽屉同款）；④ 顺带修掉 `PlayerSkin` 键盘快捷键读取不存在属性 `root.keyShortcuts` 的问题（改为读换肤设置里的 `values.keyboard`），之前「键盘快捷键（空格/方向键/Esc）」一项无论如何都按不出来，现在空格播放/暂停与方向键已恢复。面板原有与宿主同构的部分保持不变：标题「当前/预览 + 队列名 + 正在播放第 N 首」、曲目数与上/下队列箭头、回到顶部 / 定位当前 / 添加到候播 / 清空、多队列分段进度条与红色滑块、行首序号↔悬停圆形播放键、封面 + 歌名 + 歌手、悬停移出、双击整行切歌；我们自己的增强（队列内搜索高亮、按住拖动排序、清空二次确认、空态占位）与华为风视觉（当前行红膜+红细条、墨色悬停、玻璃面板）保留。

- 音量面板**内容向宿主原生对齐**（`qml/VolumePanel.qml` 重写，风格仍为华为风）：按宿主 `PlaybackVolumePanel` 的信息结构重排 —— 顶部「音量」+ 静音键 + 右侧大号「xx%」；滑轨 0–150%，100% 为原始增益参考点（轨道上一小截竖线 + 下方可点的「100」），100→150 为软件增益区（底纹极淡华为红薄膜，已调段进入增益区后变华为红渐变）；刻度行 0 / 100 / 150；分割线后状态行（圆点 +「标准音量」/「增益可能影响音质」+「调回 100%」+ 新增 `assets/icon-info.svg` 的 ⓘ 开关）；ⓘ 展开显示「100% 为原始增益…」说明与「当前额外增益 +x dB / 原始增益参考 100%」，面板高度随内容伸缩、Loader 高度绑到 `implicitHeight` 并向音量圆钮上方生长。保留华为风视觉：已调段柔光渐变、白点悬停/拖拽光晕（跟随沉浸光感）、磨砂百分比气泡、墨色悬停与 `HmStyle`/`HmMotion` 玻璃面板；去掉了原来独有的三档预设（40/70/100）与左上角喇叭/关闭键，改由宿主同款静音键与点击遮罩关闭承担。插件接口没有独立静音开关：静音为记住当前音量后设为 0，再点还原。同步把播放页滚轮/键盘微调、`HuaweiControls` 音量上限从 100 放到 150（与宿主 150% 软件增益上限一致；已实机验证 `player.setVolume(120)` 生效并回读 120）。内容细节精修：静音时状态行显示「已静音」；增益段底纹改为向右渐隐的华为红薄膜、100% 参考刻度与「100」刻度字提亮；进入增益后白点光晕与气泡文字转华为红晕/暖色呼应；整个面板任意位置支持滚轮 ±5% 微调（静音状态下滚轮会自动取消静音）；静音键与标题间距收到 6px（与宿主一致）、图标常态亮度略提。修复 ⓘ 展开时玻璃底停留在收起高度、说明文字溢出面板外的问题：去掉 `VolumePanel` 根节点 `implicitHeight` 上叠的第二层 `Behavior` 和 `PlayerSkin` Loader 里对面板 `height` 的显式绑定，改由 `explain` 的 height 动画单路驱动、面板高度跟随自己的 `implicitHeight`，Loader 高度再读 `implicitHeight`；展开/收起全程玻璃底始终包住文字。
### 迷你播放器与宿主浮层

- 迷你氛围底**罩染质感**：封面罩染层加 `MultiEffect` 轻模糊（`blurMax: 32`、`blur: 0.85`；宿主这版 Qt 6.5 的 MultiEffect 用 0..1 的相对 `blur`，没有 `blurRadius` 属性；模糊层外扩 28px 让软边落在卡片裁剪区外，不在圆角内侧发暗），并把罩染层改为按卡片高度分档：折叠 0.36（深色）/ 0.12（浅色）→ 展开 0.18 / 0.07。展开歌词 / 队列面板时不再出现整面光盘光斑与硬边色块；宿主「减少动效」时不做模糊，直出低清罩染（与之前一致）。
- 迷你氛围底**切歌交叉淡入**：罩染改用双槽 Image（`front` / `srcA` / `srcB`），切歌时先让另一槽异步加载新封面，就绪后两图各用 280ms 淡入 / 淡出（`Theme.store.motionEnabled` 控动效），不再瞬间跳变。
- 迷你播放器**深浅色双套氛围底**：`qml/MiniAmbient.qml` 改为按 `Theme.dark` 切换两套画法——深色不变（`#262427 → #1c1b1d → #141314` 渐变、封面罩染 36%、压暗遮罩、红余光 20%、`#26ffffff` 发丝描边）；浅色新增白 → `#f8f6f8` → `#efebee` 渐变、封面罩染 12%、白色雾化遮罩（`#66ffffff → #99faf8fa → #ccf1edf0`）、红余光 8% 与 `#14000000` 发丝描边，避免浅色外观下宿主 `mini` 调色板的深色文字（`#1e1b1e`）压在深色渐变上看不清。不新增权限。
- 主题补 **`floating` 浮层调色板**（`ThemeVariant.floating`）：深色 `background #1e1d1f` / `card #232226` / `text #f5f3f4` / `secondaryText #a29ca1` / `border #3a373b` / `accent #f04438` / `accentText #ffffff`；浅色 `background #fbfafb` / `card #ffffff` / `text #1e1b1e` / `border #e4dfe3` / `accent #e63329`。宿主原生迷你窗展开歌词时，歌词区 `MiniLyricBackdrop` 用 `Theme.floating.elevated` 做 84–95% 底色，此前是宿主默认偏亮灰，在 y=64 处与迷你氛围顶栏出现明显明暗断层；补上后歌词区与顶栏过渡到同色系（封面 22% 模糊保留）。宿主设置弹窗、下拉菜单等全局浮层随之统一到华为深/浅配色，已实机回归：设置弹窗、下拉菜单、迷你歌词 ⋯ 菜单观感正常。
- 迷你播放器**改用宿主原生迷你浮窗**（反向收口）：不再注册 `miniComponent` / `miniBackgroundComponent`，自绘迷你肤（`qml/MiniPlayer.qml`、`qml/MiniBackdrop.qml` 与 8 个配套 SVG 图标）移出包体归档到项目 `archive/huawei-music-1.2.2-mini-skin/`；折叠条、悬停播控行、置顶、收藏、队列、桌面歌词、音量弹窗、歌词面板（译 / 音 / ⋯ 菜单 / 设置）与队列面板全部回到宿主原生实现，图标与能力随宿主版本同步。主题只通过 `mini` 调色板套一层华为配色：深色 `#1b1a1c` 底、`#f5f3f4` 主文字、`#a29ca1` 次文字、`#27262a` 卡片、`#343236` 描边、`#f04438` 强调色；浅色白底、`#1e1b1e` 主文字、`#e63329` 强调色。同步撤掉插件已不再使用的 `windows` 能力与 `windows.floating` 功能声明，权限清单只剩 `sharing` / `navigation` / `hostSettings` / `backdropRead`。
- 迷你播放器补上**氛围底**（原生组件不动）：新增 `qml/MiniAmbient.qml`，通过 `ui.parts.contribute` 以 `background` 装饰层挂到 `mini.panel` 卡片上，并用样式规则 `huawei.miniPanel`（`{ role: "mini.panel", surface: "mini" }` → `background: transparent`、`borderWidth: 0`）让出宿主卡片的纯色底与描边。底层绘制：深色三段渐变（`#262427 → #1c1b1d → #141314`）、封面氛围罩染（`player.coverUrl` 低分辨率铺满、36% 不透明、封面就绪淡入）、压暗渐变罩层、左上华为红余光（`glow-red.png` 20%）与 1px 发丝白描边；宿主卡片自带 `clip` 与 16 圆角，圆角沿用宿主。manifest 补声明 `ui.parts` 功能。宿主原生歌词面板展开时，歌词区域仍由宿主自己的模糊封面底（`MiniLyricBackdrop`）覆盖，仅顶部 64px 控制条与队列面板整面透出氛围底。

### 自绘模块风格统一

- 插件自绘模块风格统一：新增全局 `HmStyle.qml`（华为红强调色/洗底/描边、文字层级、浮层与弹窗底色、气泡渐变、圆角层级、HarmonyOS Sans 字体与等宽数字），`GlassPanel.qml` 升级为 `panel` / `card` / `pill` 三种默认圆角与顶部高光内缩；音量、队列、分享面板与播放页音质弹层共用同一套玻璃底、描边、圆角、菜单/确认气泡与动效节奏，关闭键、气泡、菜单与确认弹窗同步 token 化；播放页封面/聚焦态/音质徽章与歌词、播放控件接入同一文字层级与字体，`ThemeBackdrop`、`ThemePlayerBar` 过渡时长改用 `HmMotion`。宿主标题栏、右侧工具列、设置弹窗壳层、宿主设置控件与播放模式图标保持原生外观，不做硬融合。分享面板继续按亮/暗主题自适应，播放页浮层保持深色玻璃。
- 歌词默认值调整：字号默认 120%、行距默认 130%（原 100% / 100%），首次安装与「恢复默认」都落到这一组值，读起来更接近华为音乐本体的呼吸感；`entry.mjs` 的 `skinDefaults` 与 `PlayerSkin`、`SkinSettings` 的兜底值同步修改。
- 宿主侧歌词字号一并对齐：宿主的播放页歌词字号取自歌词设置 `fontScale`（0.7–1.4），但宿主设置界面没有这个入口，与本皮肤私有的 120% 不同源。现在进入播放页时会把宿主 `fontScale` 校到本皮肤字号，皮肤设置里拖动「歌词字号」松手时也同步写入，切回宿主原生播放页不会出现字号跳变；行距宿主没有对应字段，只保留在本皮肤内。
- 散色收口：`QueuePanel` 的行序号、当前行副标题、拖动卡、空态、添加到候播菜单、清空确认弹窗与内联提示气泡全部并入 token；`HuaweiControls` 的进度条时间标签、直播标记、预览气泡文字统一层级；`SkinSettings` 的歌词预览卡与性能档位胶囊改用统一圆角与悬停墨色。仍刻意保留的硬编码只余灰阶分级底色、图片上的纯白文字、渐变遮罩与遮罩黑。
- 侧栏品牌标识对齐导航列：整组左边距从 20px 改为 25px，图标中心落到导航项图标中线、词标左缘与导航文字左缘重合（此前整组比导航列左移约 6px，看起来像偏位）。
- 清理与收口：删除早已不再引用的四个播放模式图标（顺序/随机/单曲/列表，改用宿主图标后遗留）；歌手名悬停色从一次性值 `#f4edf0` 归入 `style.textPrimary`。
- 悬停墨色一档到底：队列预览条、设置页性能胶囊、分享面板模板胶囊与两个文字按钮全部改走 `HmInk`（悬停 soft / wellHot、按下 firm），不再各自写 `#12/#18/#1b/#16/#22/#24`；可选中胶囊的静息底统一为 `HmStyle.surfaceChip`，搜索框底色统一为 `HmStyle.surfaceField`，队列底部的发丝分隔线改用 `style.hairline`。
- 播放页轮询降频：右侧「复制歌词」提示词原本靠 120ms 常驻定时器（8 次/秒）读宿主按钮悬停态，改为 `ui.parts.observe` 事件驱动 + 400ms 兜底轮询，窗口失焦即停；液态玻璃可用性探测从 0.8 秒放宽到 2.5 秒，同样在失焦时暂停。
- 无障碍标注补齐：播放页五键播控、进度条、收藏、音量、换肤、封面、音质徽章与音质菜单每一行、队列每一行都补上 `Accessible.role` 与 `Accessible.name`（队列行读成「第 N 首 · 歌名 · 歌手」，当前曲目额外读「正在播放」），并用 `Accessible.onPressAction` 让屏幕阅读器能直接激活，而不是只能念出名字；进度条额外给出 `increaseAction` / `decreaseAction`（每次 ±5 秒），与方向键保持一致。
- 用户动作不再静默失败：播放页所有页面命令统一走 `runCommand`，命令通道缺失、被宿主拒收（返回 false）或抛异常时都弹一条 warning 提示，不再只写 console；收藏命令失败时回滚本地心形状态，避免图标亮着但宿主没记住；倍速切换失败同样补提示。播控条（`HuaweiControls`）的切歌/进度/音量/音质命令补齐同一套失败提示（新增 `commandFailed` 信号由播放页接住），队列面板的播放、移出、清空失败也一律弹 toast，不再静默。
### 缩放、性能与包体

- 缩放字号对齐：宿主界面缩放 125%/150% 时版面会等比缩回，但固定字号与 `Math.max(22, …)` 这类下限会被撑大 1.5 倍，导致歌词一行少两个字、标题折行。现在 `PlayerSkin.hmFont` 与 `HuaweiControls.uiScale` 都按 `hostScale` 回除字号，歌词基础字号、歌名与封面聚焦态标题按「视觉等效」计算，三种缩放下字的大小与 100% 一致。
- 专辑墙零缝拼接：拼贴格间距由 3px 改为 0、每格按整页加外扩尺寸均分并多留 2px 重叠，150% 缩放下透出底层的亮线消失，背景不再有网格感。
- 包体瘦身：预览图由 1200×780 的 PNG（570KB）换成同分辨率高质量 JPEG（123KB，暗部无断层），整包从 768KB 降到 311KB。
- 修复宿主「界面缩放」大于 100% 时播放页排版崩掉：宿主会先把整页按缩放比压缩后再放大显示，组件拿到的只有 `800×520`（150% 下），于是被误判成窄窗——歌词整列隐藏、封面缩到左上、播控五键左右各被裁掉一个、进度与时间被拉开。现在用「窗口逻辑尺寸 ÷ 页面尺寸」反推缩放比，把双栏阈值换算回真实视觉尺寸（150% 下 1200×780 仍走双栏），并让封面列在真窄窗里居中、播控按键随列宽回归缩放（列窄时从 1.15 倍自动收到 0.62 倍起）。

### 空间光感与封面体验

- 参考 HarmonyOS 7 的空间层级与全局沉浸光感，播放页落地第一版「空间光感」：全页共用一份指针坐标，串联专辑墙视差、封面扫光/描边、当前歌词玻璃高亮与进度点光晕；强度沿用主题设置「沉浸光感」总开关与滑块（皮肤作用域独立，通过插件内部桥读取主题配置，关闭或拉到 0 时自动收掉全部光效）。
- 光感专辑墙升级为远/中/近三层景深：不同层使用不同解码尺寸、明暗、缩放与视差幅度，四周新增上下左右渐晕收边，减少拼贴网格感；保留低分辨率贴图与省电档隐藏，不增加全屏模糊开销。
- 封面新增预烘焙柔影贴图：悬停时投影扩散并随指针偏移，按住时投影收紧，配合 3D 倾斜与顶部柔光增强悬浮感；减少动效 / 流畅 / 省电档保持静态。
- 当前歌词行新增柔和玻璃高亮：很淡的横向渐变与细描边，光带中心随全局指针轻微偏移，随当前行切换淡入淡出；只垫在文字下方，不改变字号、行高与点击跳转。
- 播放页封面新增物理交互：指针悬停时封面随指针做 3D 倾斜并轻微抬起，按住时角度加大、封面下压并略微收紧；按下状态与动态专辑封面、呼吸、红色光晕、顶部柔光和音质角标共用同一层变换；开启宿主「减少动效」、流畅档或省电档时自动回退为无倾斜静态封面。
- 封面新增指针扫光与描边提亮：柔光带随指针横向移动，按住时更亮；外圈描边随悬停提亮一档。
- 移除播放页背景指针光斑：该层只是跟随指针移动的装饰光晕，不承载操作反馈、平时静态听歌几乎不可见；删掉 `pointerGlow` 图层与 `scenePointerX` / `scenePointerY` / `pointerActive` / `pointerLightAmt` 状态，保留专辑墙视差、封面倾斜扫光、当前歌词玻璃高亮、进度点与音量点光晕等局部光感。
- 播放页音量面板控件精修：滑条与进度条统一为 4/7px 轨道、已播段柔光渐变白、白点 8/11/13 与悬停/拖拽双层光晕（亮度跟随沉浸光感强度），音量百分比改用等宽数字；拖动或悬停滑条时白点上方浮出磨砂百分比气泡，位置随白点钳制在面板内。
- 主题设置「沉浸光感」分组文案对齐 1.2.2：开关行更名为「底栏与播放页光感」，说明补充其同时作用于播放页歌词玻璃高亮、进度点与音量点光晕；`VERSIONING.md` 清掉旧版 1.2.1 路线并改为当前 1.2.2 范围、归档与待宿主事项。
- 播放页新增「光感专辑墙背景」：从当前播放队列提取专辑封面（最多 12 张），以 4×3 低分辨率贴图拼成低亮度氛围墙，随背景慢漂移轻微平移，原有深色渐层与当前封面氛围继续压在上方保证文字可读；少于两张封面时自动不显示。
- 播放页设置新增「封面倾斜与按压」「光感专辑墙背景」两个独立开关，默认开启，可随时关闭对照原版观感。
- 歌词专注模式本轮暂缓并归档：考虑到当前宿主（0.1.15）接口仍较原始、权限与交互开放度有限，自绘的专注排版与状态切换先从 1.2.2 移出（撤下歌名旁歌词专注按钮、专注顶部条、歌词栏专注几何与 Esc 专注分支，并移除专注图标）；完整快照与说明保存在项目 `archive/huawei-music-1.2.2-lyric-focus/`，待宿主接口成熟后再评估恢复。
- 新增**封面聚焦态**：单击播放页封面进入，居中放大高清封面（随指针做轻微位移与高光扫动，非省电档叠宿主动态封面），下方显示歌名、歌手与退出提示；点击任意位置或按 Esc 退出，点击音质角标不误触发。
- 新增**液态玻璃背景**：接入宿主 0.1.15 的 `LiquidGlass`（声明 `graphics.liquidGlass`、`graphics.backdropTexture` 功能与 `graphics`、`backdropRead` 能力），获授权且宿主提供纹理时叠加真实折射、色散与指针高光；未提供纹理时透明回退，由通透压暗层 + 光感专辑墙呈现玻璃层次，关闭开关或省电档回到原深色渐层。播放页设置新增「液态玻璃背景」开关与说明。
- 权限体验：新增的 `backdropRead` 与原有 `sharing` / `navigation` / `hostSettings` 仍在插件启动时同轮并发 `permissions.request`，汇总为一张「插件授权」清单，不产生额外弹窗；`windows` 能力与 `windows.floating` 功能声明已随迷你播放器改回宿主原生而撤下；README / 设置说明同步补充用途。
- 版本独立为 `1.2.2`，与 `1.2.1` 收尾版并行保留，互不覆盖。

## 1.2.1 · 综合体验收尾

- 主题设置新增「沉浸光感」开关与强度滑块：底部播放条加入呼吸柔光、跟随指针的暖光、缓慢扫光与底沿光线勾勒；指针暖光进入淡入、离开淡出，窗口失焦或最小化时暂停动态光效，浅色模式降低泛光强度，遵循减少动效与强度档位。
- 底栏光感与播放状态、进度联动：播放中才运行呼吸柔光与扫光，暂停或空闲时收敛为静态低亮柔光，接口缺失自动退回常驻氛围光；底沿增加随播放进度前进的淡进度光与探针柔光；指针位置同步提亮底沿一小段；玻璃顶沿改为渐变收口、两侧补内描边、底部暗边压淡。
- 主题设置中的华为红光晕、环境色强度滑块改为拖动过程中实时预览，松手再保存终值。
- 播放页、歌词与音量面板补齐减少动效适配：开启宿主「减少动效」后，封面切换、歌词滚动、状态过渡与触控反馈直接落位，不再播补间动画。
- 修复主窗口底部往返桥的操作结算：宿主连续补发 changed/completed 时只结算一次并主动断开信号，避免重复触发返回播放页。
- 队列头部提示气泡与音量滚轮的动效和事件处理同步收敛，保持面板操作一致。
- 播放页封面呼吸柔和化：封面与红色光晕共用同一呼吸相位，周期约 5.2 秒，位移收紧到 2px、缩放 0.7%，并加入很淡的顶部柔光；暂停时平滑收住，切歌封面落位后重新起呼吸，减少动效 / 流畅 / 省电档保持静态。
- 适配宿主 0.1.15：进度条接入宿主「歌词吸附」设置（`settings.lyricControls` 的只读 `snapToLyric` 与 `playback.lyrics.snap` 的 `snapIndexAt` / `singingStartAt`）。开关关闭时完全不吸附；开启时直接使用宿主落点算法，删除插件自己复刻的 2.5 秒前视 / 回退 10 秒参数；悬停预览、拖动与松手都重新查询当前歌词，松手前核对曲目代次只跳转一次，滚轮与键盘定位保持原始位置。
- 播放页封面接入宿主 0.1.15 动态专辑封面（`playback.dynamicCover`）：视频首帧就绪后淡入盖在静态高清封面上方，保留封面呼吸、红色光晕、顶部柔光与音质角标；暂停、无视频、未开启动效或加载失败时回退静态封面，省电档不订阅动态视频。manifest 最低宿主版本同步提高到 0.1.15。
- 播放进度条精修：已播段加入极淡的柔光渐变，靠近白点处提亮、悬停时整体再提一档；白点常态收紧到 8px，悬停 11px 并带一圈淡光晕，按住 13px 时光晕加重；高潮刻度收细到 1.5px，已播过的淡下去、前方待到的更清晰，不再和进度指针混淆；时间标签改用等宽数字（tnum）避免逐位跳动；拖动预览气泡改为顶部略亮的磨砂渐变并加强描边。
- 边界与长内容收尾：主题背景恢复时只还原仍由主题托管的值，避免覆盖用户刚改的设置；播放页双栏阈值下调并在窄窗/高缩放下收紧音量、队列浮层位置；歌词滚轮与触控滚动也会暂停自动跟随；进度拖动被取消时回到按下前位置；队列搜索命中片段高亮且歌名特殊字符安全转义；分享卡长歌名最多两行完整展示；歌词字号/行距/位置滑块在外部恢复默认后能正确回弹；播放页队列键换回按参考图复刻的「三行列表 + 空心八分音符」华为原版样式图标，并按参考图校准尺寸与线宽；播放模式键直接复用宿主原生图标，并把顺序播放与列表循环对调回之前的习惯（列表循环 repeat-off、单曲循环 repeat-once、随机播放 arrows-shuffle、顺序播放 repeat）；按华为原版比例放大上一首 / 下一首并修圆三角形与竖条，调整播放卵石内三角的大小与光学中心，整排播控更均衡统一。

## 1.2.0 · 主题页升级

- 整站背景重做：三段式底色渐变、顶部柔光、封面环境色可调强度与底部渐隐遮罩，以及左上/右下双层华为红光晕；封面环境色强度新增设置项（默认 55%），较旧版 5% 更清晰但仍保持克制。
- 背景呼吸动效遵循宿主「减少动效」偏好：开启减少动效时停顿光晕与背景过渡动画，窗口失焦或关闭呼吸开关时同样暂停；主题设置说明同步更新。
- 主题设置面板扩充为「背景氛围 / 品牌与侧栏」两组：红光晕、封面环境色、环境色强度、背景呼吸动效、侧栏品牌标识，维持宿主底部恢复默认。
- 整站控件圆角延续既有区域规则：徽章 10px、标签 8px、列表行 12px、悬浮面板 20px、圆形图标按钮，层级保持一致。
- 主题配色与玻璃材质微调：暗色压低主区与卡片层级、浅色加强边框与浮层区分；底部播放条玻璃更扎实，增加顶部华为红反光、顶部高光与底部暗边。
- 侧栏品牌图标改为红色渐变鹅卵石底与顶部高光，和播放页控件同一质感。
- 同步 README / VERSIONING 至 1.2.0 主题页版本规划；歌词页与宿主歌词吸附接口维持现状，等 `#81` 开放后再接。
- 修复主题注册：顶部强调渐变色带高度缩回宿主校验允许的 100px，并把主题注册提前到样式规则之前，确保插件更新后主题能正常出现在主题中心并自动恢复选中。
