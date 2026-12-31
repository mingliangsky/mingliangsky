pragma ComponentBehavior: Bound
import QtQuick

// 1.2.2 风格 token：插件自绘模块共用的强调色、文字层级、玻璃表面、圆角与字体。
// 只服务插件自己画的内容；宿主标题栏、右侧工具列、设置弹窗壳层与宿主控件保持原样。
Item {
    visible: false
    width: 0
    height: 0

    // 1.2.4 修订 · 浅深成对语义色板（1.2.5 对齐鸿蒙 7）
    property bool dark: true

    // 鸿蒙 7 · 系统警示红 → 华为音乐应用强调红
    readonly property color accent: "#e84026"
    readonly property color accentHover: "#f25a42"
    readonly property color accentPressed: "#d53920"
    readonly property color accentWash: "#26e84026"
    readonly property color accentHoverWash: "#38e84026"
    readonly property color accentPressedWash: "#4de84026"
    readonly property color accentSelection: "#33e84026"
    readonly property color accentBorder: "#66e84026"
    readonly property color accentBorderSoft: "#30e84026"
    readonly property color accentFocusBorder: "#55e84026"
    // 1.2.5 · 小号强调文字专用红：深底提亮、浅底压深，对比度均 ≥ 4.5:1；填充、图标、进度仍用 accent #E84026
    readonly property color accentText: dark ? "#ff7a66" : "#c2341e"
    // 深色底上的强调文字化：中性灰，不再偏粉
    readonly property color accentSoftText: "#b8b8b8"
    readonly property color accentDangerText: "#ffb3a6"

    // 深色播放页与插件浮层的文字层级（鸿蒙 7 中性灰阶）
    readonly property color textPrimary: "#e6e6e6"
    readonly property color textStrong: "#f2f2f2"
    readonly property color textSecondary: "#b8b8b8"
    readonly property color textMuted: "#999999"
    readonly property color textFaint: "#7a7a7a"
    // 进度条两侧时间标签：比正文暗一档、比 textFaint 亮一档，深色底上不糊也不抢戏。
    readonly property color timeLabel: "#b3b3b3"

    // 浮层与玻璃表面：深色从暖紫灰改为鸿蒙 7 中性深灰
    readonly property color panelFill: "#f5191a1c"
    readonly property color panelBorder: "#1affffff"
    readonly property color panelBorderStrong: "#2bffffff"
    readonly property color menuFill: "#fa202224"
    readonly property color dialogFill: "#fc202224"
    readonly property color tooltipFill: "#2e3033"
    readonly property color hairline: "#12ffffff"
    // 输入框、搜索框这类"可编辑表面"的静息底：比悬停墨色实、比浮层底淡，各面板共用一档。
    readonly property color surfaceField: "#1cffffff"
    // 浮层内部抬升卡片的底：音量面板等宿主控件色板统一取这一档，不再在组件里写死透明度。
    readonly property color surfaceCard: "#1cffffff"
    // 可选中的小胶囊（性能档位、分享模板）的静息底：要有"实体"感，又不能抢过选中态。
    readonly property color surfaceChip: "#17ffffff"
    readonly property color shadow: "#26000000"
    readonly property color shadowStrong: "#99000000"
    readonly property color bubbleBorder: "#33ffffff"
    readonly property color bubbleFrom: "#f52e3033"
    readonly property color bubbleMid: "#e8202224"
    readonly property color bubbleTo: "#e8191a1c"
    // 旧别名保留给外部引用，数值统一跟随面板磨砂分层 token。
    readonly property real glassStrength: glassStrengthPanel

    // 1.2.3 · 鸿蒙 7 风通栏滑块（HmSlider）配色：底轨 / 华为红填充渐变 / 白钮描边 / 拖动光晕
    readonly property color sliderTrackDark: "#24ffffff"
    readonly property color sliderTrackLight: "#1c000000"
    readonly property color sliderFillStartDark: "#c23621"
    readonly property color sliderFillEndDark: "#f65a44"
    readonly property color sliderFillStartLight: "#c23621"
    readonly property color sliderFillEndLight: "#f2553f"
    readonly property color sliderKnob: "#ffffff"
    readonly property color sliderKnobRing: "#e84026"
    readonly property color sliderKnobRingHot: "#ff8478"
    readonly property color sliderHalo: "#e84026"
    // 设置项左侧图标的华为红（与 SVG 图标描边 #e84026 同源）
    readonly property color iconAccent: "#e84026"

    // 1.2.4 · 设计系统 3.0：语义状态色、禁用透明度与焦点环统一收口，供设置卡片与面板共用。
    readonly property color success: "#3ddc84"
    readonly property color warning: "#ffb84d"
    readonly property color danger: "#ff5a4f"
    // 鸿蒙 7 系统强调蓝：浅色 #0A59F7 / 深色 #317AF7
    readonly property color info: dark ? "#317af7" : "#0a59f7"
    readonly property real disabledOpacity: 0.42
    readonly property int focusRing: 2
    // 统一浮层磨砂膜分层：面板 / 卡片 / 胶囊。
    readonly property real glassStrengthPanel: 0.13
    readonly property real glassStrengthCard: 0.08
    readonly property real glassStrengthChip: 0.05
    // 1.2.5 · 沉浸光感近似参数：弹窗/浮层顶缘细亮边与轻高光（正式版克制，实验版加强）
    readonly property real glassRimOpacity: 0.18
    readonly property real glassTopSheen: 0.06
    readonly property color glassRimColor: "#ffffff"

    // 1.2.5 对齐鸿蒙 7：浅色 #F1F3F5 + #FFFFFF；深色 #000000 + #191A1C
    readonly property color palPageBg: dark ? "#000000" : "#f1f3f5"
    readonly property color palPageTop: dark ? "#0a0b0c" : "#f8f9fa"
    readonly property color palPageMid: dark ? "#040506" : "#f1f3f5"
    readonly property color palPageBottom: dark ? "#000000" : "#e8ebee"
    readonly property color palTextOnPage: dark ? "#e6e6e6" : "#1a1a1c"
    readonly property color palTextSecondaryOnPage: dark ? "#b8b8b8" : "#66696c"
    readonly property color palCardFill: dark ? "#191a1c" : "#ffffff"
    readonly property color palSkyStart: dark ? "#0affffff" : "#66ffffff"
    readonly property color palSkyMid: dark ? "#03ffffff" : "#1fffffff"
    readonly property color palSkyEnd: "#00ffffff"
    readonly property color palPageShade: dark ? "#000000" : "#ffffff"
    readonly property color miniTop: dark ? "#1f2124" : "#ffffff"
    readonly property color miniMid: dark ? "#191a1c" : "#f7f8fa"
    readonly property color miniBottom: dark ? "#121315" : "#eef0f2"
    readonly property color miniScrimStart: dark ? "#991e2023" : "#66ffffff"
    readonly property color miniScrimMid: dark ? "#bf141517" : "#99fafbfc"
    readonly property color miniScrimEnd: dark ? "#e00b0c0d" : "#ccf1f3f5"
    readonly property color miniBorder: dark ? "#2bffffff" : "#14000000"
    readonly property color palCardBorder: dark ? "#1cffffff" : "#24000000"
    readonly property color palCardBorderSoft: dark ? "#1fffffff" : "#1a000000"
    readonly property color palInnerFill: dark ? "#12ffffff" : "#0a000000"
    readonly property color palFieldFill: dark ? "#1effffff" : "#12000000"
    readonly property color palFieldBorder: dark ? "#26ffffff" : "#24000000"
    readonly property color palControlBorder: dark ? "#22ffffff" : "#26000000"
    readonly property color palOutlineBorder: dark ? "#33ffffff" : "#30000000"
    readonly property color palRowHover: dark ? "#14ffffff" : "#0d000000"
    readonly property color palPillHover: dark ? "#14ffffff" : "#0e000000"
    readonly property color palButtonHover: dark ? "#22ffffff" : "#14000000"
    readonly property color palTabHover: dark ? "#1effffff" : "#10000000"
    readonly property color palAccentWash: dark ? "#22e84026" : "#1ae84026"
    readonly property color palAccentWashStrong: dark ? "#33e84026" : "#1fe84026"
    readonly property color palAccentWashSoft: dark ? "#26e84026" : "#1ce84026"
    readonly property color palChartTrack: dark ? "#14ffffff" : "#0f000000"

    // 圆角层级：大浮层 / 弹窗 / 内部卡片 / 横条 / 按钮 / 提示 / 胶囊
    // 1.2.5 · S1 补齐（实验版圆角尺度并入正式版）：整体放大一档，与 HarmonyOS NEXT 大圆角观感一致。
    readonly property int radiusSheet: 24
    readonly property int radiusDialog: 22
    readonly property int radiusCard: 16
    // 1.2.4 版式：卡片档按尺寸分两级——大卡片 30、列表行用 radiusCard 16；封面 26、页签 20。
    readonly property int radiusCardBig: 30
    readonly property int radiusTab: 20
    readonly property int radiusBar: 12
    readonly property int radiusControl: 11
    readonly property int radiusTooltip: 9
    readonly property int radiusTag: 6
    readonly property int radiusBubble: 14
    readonly property int radiusCover: 26
    readonly property int radiusPill: 999

    // 1.2.3 · 全插件整体化：统一的间距阶梯、弹层表面与进入/退出底色。
    // 新写的弹层、卡片、行内间距优先取这里，不再散落 6/8/12/14/16/20/26 等魔法数字。
    readonly property int space2: 2
    readonly property int space4: 4
    readonly property int space6: 6
    readonly property int space8: 8
    readonly property int space10: 10
    readonly property int space12: 12
    readonly property int space16: 16
    readonly property int space20: 20
    readonly property int space24: 24
    readonly property int space28: 28
    // 弹层：遮罩、居中弹窗底、描边与顶部华为红氛围高度。
    // 1.2.4 视觉修订：遮罩从 60% 加深到 80%，避免背景红元素穿透弹层。
    readonly property color scrim: "#cc000000"
    // 1.2.5 · 弹窗底改为鸿蒙 7 中性深灰（#191A1C → #202224 → #2E3033）
    readonly property color modalFillDark: "#202224"
    readonly property color modalFillLight: "#ffffff"
    readonly property color modalBorderDark: "#2bffffff"
    readonly property color modalBorderLight: "#16000000"
    readonly property int modalGlowHeight: 140

    // 1.2.5 · 固定深色播放页专用 token：背景只留这一套暖深灰兜底与中性进度色，
    // 封面动态取色仍由 PlayerSkin 计算，不再把固定色散落到播放页与进度条里。
    readonly property color playerFogTop: "#453d38"
    readonly property color playerFogMid: "#322e2c"
    readonly property color playerFogBase: "#2a2829"
    readonly property color playerSceneFallback: "#2d2b2a"
    readonly property color playerScrimTop: "#17000000"
    readonly property color playerTrack: "#3c3b39"
    readonly property color playerTrackHot: "#5a5a58"
    readonly property color playerPlayedStart: "#b9bebd"
    readonly property color playerPlayedMid: "#d6d9d8"
    readonly property color playerPlayedEnd: "#f4f6f5"
    readonly property color playerPlayedStartHot: "#d0d4d3"
    readonly property color playerPlayedMidHot: "#edf0ef"
    readonly property color playerOnLightText: dark ? "#ffffff" : "#1f1f21"

    // 1.2.3 · 全插件整体化：字体回退栈。HarmonyOS Sans SC 缺失时自动退到系统中文无衬线，
    // 避免不同 Windows 机器上直接掉进宋体/新宋体，破坏玻璃层级观感。
    readonly property string sansFamily: "HarmonyOS Sans SC"

    function hmFont(pixelSize, weight, tabular) {
        const spec = { family: "HarmonyOS Sans SC", pixelSize: pixelSize, weight: weight }
        if (tabular === true) spec.features = ({ "tnum": 1 })
        return Qt.font(spec)
    }
    // 标题字体与正文字体分开命名，后续调整字重/字距时只改这里。
    function hmTitle(pixelSize) {
        return hmFont(pixelSize, Font.Bold)
    }
}