pragma ComponentBehavior: Bound
import QtQuick

// 1.2.5 · 外观中心静态目录：整套预设、歌词预设与设置搜索索引集中在这里，
// 页面只负责读取与渲染，改预设或搜索文案不用再翻 2700 行的 AppearanceCenter.qml。
Item {
    visible: false
    width: 0
    height: 0

    // 整套预设与宿主 0.1.17 标准项成对：背景遮罩 / 窗口透明度 / 窗口毛玻璃 / 弹出层毛玻璃一起写入，
    // 套用后宿主「主题设置」里的值与预设一致；深浅色模式不归预设管，保留用户当前选择。
    readonly property var designPresets: ({
        huawei: {
            theme: { redGlow: 45, brand: true, backgroundShade: 0, transparency: 0, windowFrosted: false, floatingFrosted: false },
            skin: { coverTilt: true, coverAccentOn: false, performanceMode: "auto" }
        },
        minimal: {
            theme: { redGlow: 20, brand: false, backgroundShade: 0, transparency: 20, windowFrosted: true, floatingFrosted: true },
            skin: { coverTilt: false, coverAccentOn: false, performanceMode: "auto" }
        },
        saver: {
            theme: { redGlow: 12, brand: false, backgroundShade: 30, transparency: 0, windowFrosted: false, floatingFrosted: false },
            skin: { coverTilt: false, coverAccentOn: false, performanceMode: "saver" }
        }
    })

    readonly property var lyricPresets: ({
        standard: { lyricScale: 120, lyricGap: 130, lyricWeight: 500, lyricLetterSpacing: 0 },
        soft: { lyricScale: 114, lyricGap: 145, lyricWeight: 400, lyricLetterSpacing: 0.5 },
        compact: { lyricScale: 108, lyricGap: 110, lyricWeight: 500, lyricLetterSpacing: -0.3 }
    })

    // 设置项搜索索引：只在多页（完整四页）入口读取。
    // 1.2.5 · alias 补拼音首字母与常用同义词，让「gq / yl / mbl / 省电」这类输入也能命中；
    // 空格分隔的每一项都可单独作为搜索词。
    readonly property var settingEntries: [
        { key: "designPreset", tab: 0, title: qsTr("一键套用预设"), subtitle: qsTr("华为默认 / 通透极简 / 省电低调"), keywords: qsTr("主题 预设 整套 华为默认 通透 省电"), alias: "yjtyys ys yt 套餐" },
        { key: "customPresets", tab: 0, title: qsTr("我的预设"), subtitle: qsTr("保存并应用主题、播放页与性能组合"), keywords: qsTr("预设 自定义 保存 应用 删除 覆盖 改名 重命名 复制 副本 缩略 色点"), alias: "wdys ys 保存 自定" },
        { key: "presetCode", tab: 0, title: qsTr("预设文本码"), subtitle: qsTr("导出文本码分享预设，粘贴文本码导入"), keywords: qsTr("预设 导出 导入 文本码 分享 备份 换机"), alias: "ys dc dr wbm ysfx bf" },
        { key: "colorMode", tab: 0, title: qsTr("深浅色模式"), subtitle: qsTr("跟随软件设置 / 主题默认 / 跟随系统 / 浅色 / 深色"), keywords: qsTr("深浅色 深色 浅色 暗色 日间 夜间 模式"), alias: "sqsms ss qs sse 夜间 白天 dark light" },
        { key: "backgroundShade", tab: 0, title: qsTr("背景遮罩"), subtitle: qsTr("主界面与播放页背景压暗程度"), keywords: qsTr("遮罩 压暗 背景 变暗 加深"), alias: "bjzz zz 压暗 shade" },
        { key: "redGlow", tab: 0, title: qsTr("华为红余光"), subtitle: qsTr("主题页顶部红色光晕强度"), keywords: qsTr("红光 光晕 余光 主题"), alias: "hwhyg hw hong guang" },
        { key: "brand", tab: 0, title: qsTr("品牌水印"), subtitle: qsTr("显示侧栏品牌图标与字标"), keywords: qsTr("侧栏 品牌 图标 字标"), alias: "ppsy pp pinpai logo" },
        { key: "coverAccentOn", tab: 1, title: qsTr("封面副色点缀"), subtitle: qsTr("用封面副色点缀进度条光晕与收藏心"), keywords: qsTr("封面 副色 取色 点缀 光晕 收藏"), alias: "fmfsdz fm fs 副色" },
        { key: "coverTilt", tab: 1, title: qsTr("封面倾斜与按压反馈"), subtitle: qsTr("封面的轻微倾斜与按压手感"), keywords: qsTr("封面 倾斜 按压 视差"), alias: "fmqx fm qx 视差 tilt" },
        { key: "wheel", tab: 1, title: qsTr("滚轮手势"), subtitle: qsTr("封面上下切歌，进度条快退 / 快进 5 秒"), keywords: qsTr("滚轮 鼠标 手势 切歌"), alias: "glss ss 鼠标 wheel 快进 快退" },
        { key: "lyricPosition", tab: 1, title: qsTr("歌词位置"), subtitle: qsTr("调节歌词在页面中的垂直位置"), keywords: qsTr("歌词 位置 垂直居中 对齐"), alias: "gcwz gq wz 居中 对齐" },
        { key: "hidePassed", tab: 1, title: qsTr("隐藏已播放"), subtitle: qsTr("只显示当前与后续歌词"), keywords: qsTr("歌词 已播放 隐藏"), alias: "ycybf gq yc 已播" },
        { key: "lyricSecondaryColor", tab: 1, title: qsTr("副行颜色"), subtitle: qsTr("译文、音译等副行颜色"), keywords: qsTr("歌词 译文 音译 颜色"), alias: "fxyy fy 译文 音译 translate" },
        { key: "lyricPlayedColor", tab: 1, title: qsTr("已播字色"), subtitle: qsTr("歌曲已播放部分与逐字高亮"), keywords: qsTr("歌词 已播 字色 颜色"), alias: "ybzs yb 字色" },
        { key: "lyricUnplayedColor", tab: 1, title: qsTr("未播字色"), subtitle: qsTr("未播放歌词的颜色"), keywords: qsTr("歌词 未播 字色 颜色"), alias: "wbzs wb 字色" },
        { key: "lyricPreset", tab: 1, title: qsTr("排版预设"), subtitle: qsTr("标准 / 柔和 / 紧凑"), keywords: qsTr("歌词 排版 预设 字号 行距"), alias: "pbys gq 排版 预设" },
        { key: "lyricScale", tab: 1, title: qsTr("歌词字号"), subtitle: qsTr("调节歌词文字大小"), keywords: qsTr("歌词 字号 大小"), alias: "gczh gq zh 字号 大小 font" },
        { key: "lyricGap", tab: 1, title: qsTr("歌词行距"), subtitle: qsTr("调节歌词行与行之间的距离"), keywords: qsTr("歌词 行距 间距"), alias: "gchj gq hj 行距 间距" },
        { key: "lyricWeight", tab: 1, title: qsTr("歌词字重"), subtitle: qsTr("常规 / 中等 / 半粗 / 粗体"), keywords: qsTr("歌词 字重 粗细 字体"), alias: "gczz gq zz 字重 粗细 weight" },
        { key: "lyricLetterSpacing", tab: 1, title: qsTr("歌词字距"), subtitle: qsTr("紧凑 / 标准 / 宽松 / 更宽"), keywords: qsTr("歌词 字距 间距"), alias: "gczj gq zj 字距 spacing" },
        { key: "uiFontFamily", tab: 1, title: qsTr("播放页 / 歌词字族"), subtitle: qsTr("鸿蒙、雅黑、思源或系统字体"), keywords: qsTr("字体 字族 播放页 歌词"), alias: "bfygczz zt 字体 字族 font" },
        { key: "performanceMode", tab: 2, title: qsTr("性能档位"), subtitle: qsTr("自动 / 流畅 / 省电"), keywords: qsTr("性能 流畅 省电 自动 帧率 动态 音质"), alias: "xndw xn sd 省电 流畅 帧率" },
        { key: "volumeFade", tab: 3, title: qsTr("音量渐变"), subtitle: qsTr("宿主音量调整渐变开关"), keywords: qsTr("音量 渐变 宿主"), alias: "yljb yl 音量 volume" },
        { key: "volumeFadeMs", tab: 3, title: qsTr("渐变时长"), subtitle: qsTr("音量渐变持续时间"), keywords: qsTr("音量 渐变 时长 毫秒"), alias: "jbsc yl 时长 ms" },
        { key: "motionEnabled", tab: 3, title: qsTr("全局动效"), subtitle: qsTr("宿主全局动画与过渡效果"), keywords: qsTr("动效 动画 减少动效"), alias: "qjdx dx 动效 动画 motion" },
        { key: "dynamicAlbumCover", tab: 3, title: qsTr("歌词动态封面"), subtitle: qsTr("播放时显示封面动效"), keywords: qsTr("歌词 动态 封面 宿主"), alias: "gcdtfm gq fm 动态封面" },
        { key: "enableScale", tab: 3, title: qsTr("歌词缩放动效"), subtitle: qsTr("当前歌词行轻微放大强调"), keywords: qsTr("歌词 缩放 动效"), alias: "gcsfdx gq sf 缩放" },
        { key: "windowFrosted", tab: 3, title: qsTr("窗口毛玻璃"), subtitle: qsTr("主窗口背景模糊透出桌面（随主题保存）"), keywords: qsTr("毛玻璃 窗口 模糊 模糊透出"), alias: "ckmbl mbl 毛玻璃 模糊 blur" },
        { key: "floatingFrosted", tab: 3, title: qsTr("弹出层毛玻璃"), subtitle: qsTr("弹层与菜单背景模糊（随主题保存）"), keywords: qsTr("毛玻璃 浮层 弹层 菜单 模糊"), alias: "tccmbl mbl 浮层 弹层 菜单" },
        { key: "miniAlwaysOnTop", tab: 3, title: qsTr("迷你歌词置顶"), subtitle: qsTr("迷你歌词窗口保持在最前"), keywords: qsTr("迷你 歌词 置顶 窗口"), alias: "mngczd mngc 迷你 置顶 mini" },
        { key: "desktopAlwaysOnTop", tab: 3, title: qsTr("桌面歌词置顶"), subtitle: qsTr("桌面歌词窗口保持在最前"), keywords: qsTr("桌面 歌词 置顶 窗口"), alias: "zmgczd zmgc 桌面 置顶 desktop" },
        { key: "coverFallback", tab: 3, title: qsTr("缺封面兜底·华为红"), subtitle: qsTr("缺封面时显示华为红图标"), keywords: qsTr("封面 兜底 缺封面 华为红"), alias: "qfmddhwh fm dd 兜底 fallback" },
        { key: "hostGlassLink", tab: 3, title: qsTr("宿主浮层材质联动"), subtitle: qsTr("主题生效时微调浮层材质"), keywords: qsTr("浮层 材质 宿主 联动 毛玻璃"), alias: "szfcczld mbl 浮层 联动 材质" },
        { key: "linkReset", tab: 3, title: qsTr("恢复默认联动"), subtitle: qsTr("重置封面兜底与浮层材质联动"), keywords: qsTr("联动 恢复 默认 重置 复位 状态 封面 材质"), alias: "hfmrdl ld 重置 复位 reset" }
    ]
}