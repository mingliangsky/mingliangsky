pragma ComponentBehavior: Bound
import QtQuick

// 1.2.2 风格 token：插件自绘模块共用的强调色、文字层级、玻璃表面、圆角与字体。
// 只服务插件自己画的内容；宿主标题栏、右侧工具列、设置弹窗壳层与宿主控件保持原样。
Item {
    visible: false
    width: 0
    height: 0

    // 华为红强调色
    readonly property color accent: "#f04438"
    readonly property color accentHover: "#f65b50"
    readonly property color accentWash: "#26f04438"
    readonly property color accentHoverWash: "#38f04438"
    readonly property color accentPressedWash: "#4df04438"
    readonly property color accentSelection: "#33f04438"
    readonly property color accentBorder: "#66f04438"
    readonly property color accentBorderSoft: "#30f04438"
    readonly property color accentFocusBorder: "#55f04438"
    // 华为红在深色底上的两级"文字化"用法：当前播放行的副标题、危险确认文案。
    readonly property color accentSoftText: "#e2b6b2"
    readonly property color accentDangerText: "#ffb0a8"

    // 深色播放页与插件浮层的文字层级
    readonly property color textPrimary: "#f5f3f4"
    readonly property color textStrong: "#f8f5f6"
    readonly property color textSecondary: "#ded7da"
    readonly property color textMuted: "#a29ca1"
    readonly property color textFaint: "#8f888d"
    // 进度条两侧时间标签：比正文暗一档、比 textFaint 亮一档，深色底上不糊也不抢戏。
    readonly property color timeLabel: "#cdc2c6"

    // 浮层与玻璃表面
    readonly property color panelFill: Qt.rgba(0.055, 0.047, 0.064, 0.93)
    readonly property color panelBorder: "#1affffff"
    readonly property color panelBorderStrong: "#2bffffff"
    readonly property color menuFill: Qt.rgba(0.075, 0.065, 0.085, 0.99)
    readonly property color dialogFill: Qt.rgba(0.075, 0.065, 0.085, 0.995)
    readonly property color tooltipFill: "#2b282c"
    readonly property color hairline: "#12ffffff"
    // 输入框、搜索框这类"可编辑表面"的静息底：比悬停墨色实、比浮层底淡，各面板共用一档。
    readonly property color surfaceField: "#1cffffff"
    // 可选中的小胶囊（性能档位、分享模板）的静息底：要有"实体"感，又不能抢过选中态。
    readonly property color surfaceChip: "#17ffffff"
    readonly property color shadow: "#26000000"
    readonly property color shadowStrong: "#99000000"
    readonly property color bubbleBorder: "#33ffffff"
    readonly property color bubbleFrom: "#f52b2629"
    readonly property color bubbleMid: "#e81b1719"
    readonly property color bubbleTo: "#e6141113"
    readonly property real glassStrength: 0.13

    // 1.2.3 · 鸿蒙 7 风通栏滑块（HmSlider）配色：底轨 / 华为红填充渐变 / 白钮描边 / 拖动光晕
    readonly property color sliderTrackDark: "#24ffffff"
    readonly property color sliderTrackLight: "#1c000000"
    readonly property color sliderFillStartDark: "#c9302a"
    readonly property color sliderFillEndDark: "#ff6559"
    readonly property color sliderFillStartLight: "#d9342b"
    readonly property color sliderFillEndLight: "#ff5a4d"
    readonly property color sliderKnob: "#ffffff"
    readonly property color sliderKnobRing: "#f04438"
    readonly property color sliderKnobRingHot: "#ff8478"
    readonly property color sliderHalo: "#f04438"
    // 设置项左侧图标的华为红（与 SVG 图标描边 #f04438 同源）
    readonly property color iconAccent: "#f04438"

    // 圆角层级：大浮层 / 弹窗 / 内部卡片 / 横条 / 按钮 / 提示 / 胶囊
    readonly property int radiusSheet: 20
    readonly property int radiusDialog: 18
    readonly property int radiusCard: 14
    readonly property int radiusBar: 11
    readonly property int radiusControl: 10
    readonly property int radiusTooltip: 9
    readonly property int radiusTag: 6
    readonly property int radiusBubble: 12
    readonly property int radiusCover: 12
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
    readonly property color scrim: "#99000000"
    readonly property color modalFillDark: "#1d181b"
    readonly property color modalFillLight: "#ffffff"
    readonly property color modalBorderDark: "#2bffffff"
    readonly property color modalBorderLight: "#16000000"
    readonly property int modalGlowHeight: 140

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