pragma ComponentBehavior: Bound
import QtQuick
import EchoMusic.PluginSdk
import EchoMusic.Controls

// 播放页右列歌词视图，由 PlayerSkin 根对象注入当前页与左列几何。
Item {
    id: lyricsColumnRoot
    property var hostRoot: null
    property var leftColumn: null
    property var page: null
    visible: hostRoot.layoutTier < 2
    enabled: !hostRoot.coverFocus
    opacity: hostRoot.coverFocus ? 0 : 1
    readonly property real normalX: leftColumn.x + leftColumn.width + Math.round(hostRoot.width * (hostRoot.layoutTier === 1 ? 0.05 : 0.085))
    // 3B：宽松档右侧预留只留工具列所需空间（0.12→0.08），normalX 与中缝不动，只放宽长句可用宽度
    readonly property real normalWidth: Math.max(0, hostRoot.width - normalX - Math.round(hostRoot.width * (hostRoot.layoutTier === 1 ? 0.07 : 0.08)))
    x: normalX
    width: normalWidth
    y: leftColumn.y
    height: Math.max(120, hostRoot.height - leftColumn.y - 56)
    // 5.9.3：歌词列顶与封面上沿对齐取 0 —— 之前留了 8px，第一句总是比封面低一口，
    // 而歌词行的字就落在行顶（LyricLine 已经用 -paintPadding 抵掉了光晕留白），
    // 所以 0 才是真正的“首句与封面齐平”。
    HuaweiLyrics {
        id: lyricsView
        anchors.fill: parent
        page: lyricsColumnRoot.page
        alignLeft: true
        baseFont: hostRoot.hmFont(hostRoot.layoutTier === 1
            ? Math.round(Math.max(20, Math.min(32, hostRoot.viewH * 0.028 * hostRoot.lyricScale)))
            : Math.round(Math.max(22, hostRoot.viewH * 0.030 * hostRoot.lyricScale)), hostRoot.lyricWeight, hostRoot.lyricLetterSpacing)
        lineGap: typeof hostRoot.values.lyricGap === "number" ? hostRoot.values.lyricGap : 130
        // 1.2.5 用户实机对比后定稿方案 B（温和档），双版统一；
        // S3：宿主「缩放律动」开启时保持 1.15 放大，关闭时回落 1.0（不放大，仍保留字重与亮度强调）。
        currentScale: hostRoot.lyricScaleOn ? 1.15 : 1.0
        springFollow: hostRoot.lyricSpringOn
        unplayedWeightDelta: -100
        unplayedOpacity: 0.65
        lineGapTighten: 0.85
        uniformRowSlot: true
        edgeFadeTop: 28
        edgeFadeBottom: 36
        playedColor: hostRoot.lyricPlayedColor
        unplayedColor: hostRoot.lyricUnplayedColor
        alignPosition: hostRoot.lyricAlign
        hidePassedLines: hostRoot.lyricHidePassed
        secondaryOverride: hostRoot.lyricSecondaryOverride
        secondaryOverrideFollowCover: hostRoot.lyricSecondaryFollowCover
        sharedPosition: hostRoot.clockSampleValid ? hostRoot.clockSample : -1
    }
}