pragma ComponentBehavior: Bound
import QtQuick
import EchoMusic.PluginSdk
import EchoMusic.Theme
import EchoMusic.Controls

// 播放页背景与封面取色层：底色渐变、哑光色雾 A/B、Canvas 采样与背景遮罩。
// 颜色状态仍由 PlayerSkin 根对象持有，本组件只负责采样触发与切歌交叉淡入。
Item {
    id: backdropRoot
    anchors.fill: parent
    property var hostRoot: null
    property var uiStyle: null
    property var uiMotion: null
    readonly property bool swapRunning: fogSwap.running
    function requestSample() { if (coverSampler) coverSampler.requestPaint() }
    function stopSwapAndReset() {
        if (fogSwap.running) fogSwap.stop()
        fogLayerB.opacity = 0
    }
    function fadeSwap() {
        fogLayerB.opacity = 0
        fogSwap.restart()
    }

        SequentialAnimation {
            id: fogSwap
            NumberAnimation { target: fogLayerB; property: "opacity"; to: 1; duration: 520; easing.type: Easing.InOutQuad }
            ScriptAction {
                script: {
                    hostRoot.commitFogColors()
                    fogLayerB.opacity = 0
                }
            }
        }
        // 背景：当前封面主色驱动深色渐层 + 低分辨率封面柔焦氛围，切歌时颜色平滑过渡。
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: hostRoot.sceneBaseTop
                    Behavior on color { enabled: hostRoot.motionOn && !hostRoot.saverMode; ColorAnimation { duration: uiMotion.page; easing.type: Easing.OutCubic } }
                }
                GradientStop {
                    position: 0.45
                    color: hostRoot.sceneBaseMid
                    Behavior on color { enabled: hostRoot.motionOn && !hostRoot.saverMode; ColorAnimation { duration: uiMotion.page; easing.type: Easing.OutCubic } }
                }
                GradientStop {
                    position: 1
                    color: hostRoot.sceneBaseBottom
                    Behavior on color { enabled: hostRoot.motionOn && !hostRoot.saverMode; ColorAnimation { duration: uiMotion.page; easing.type: Easing.OutCubic } }
                }
            }
        }
        // 1.2.3 纯净播放页 · 专辑哑光变色：只保留「跟随封面颜色的低饱和哑光底」，
        // 不铺可辨认的全图、不叠流光/氛围灯。极低分辨率封面直接放大成柔和色块，
        // 不跑实时模糊，得到一整片跟随封面的哑光色，和华为音乐播放页的背景逻辑一致；没有封面时回退为暖深灰底。
        Item {
            id: fogBackdrop
            anchors.fill: parent
            clip: true
            visible: hostRoot.cover && hostRoot.matteTintOn
            opacity: hostRoot.cover && hostRoot.matteTintOn ? 1 : 0
            Behavior on opacity { enabled: hostRoot.motionOn && !hostRoot.saverMode; NumberAnimation { duration: uiMotion.slow; easing.type: Easing.OutCubic } }
    
            // 色雾 A：当前底色（主 60 / 次 30 / 底 10）
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: hostRoot.fogMainA }
                    GradientStop { position: 0.08; color: hostRoot.fogMainA }
                    GradientStop { position: 0.42; color: hostRoot.fogSubA }
                    GradientStop { position: 1.0; color: hostRoot.fogBaseA }
                }
            }
            // 色雾 B：切歌时新色从上层 520ms 淡入，落定后写回 A 再复位
            Rectangle {
                id: fogLayerB
                anchors.fill: parent
                opacity: 0
                gradient: Gradient {
                    GradientStop { position: 0.0; color: hostRoot.fogMainB }
                    GradientStop { position: 0.08; color: hostRoot.fogMainB }
                    GradientStop { position: 0.42; color: hostRoot.fogSubB }
                    GradientStop { position: 1.0; color: hostRoot.fogBaseB }
                }
            }
            // 蒙层：深色不再整页压黑（fogVeilDark 0），保留原生顶部光晕到中段暖深灰的层次；浅色仍压白
            Rectangle {
                anchors.fill: parent
                color: hostRoot.dark ? Qt.rgba(0, 0, 0, hostRoot.fogVeilDark) : Qt.rgba(1, 1, 1, hostRoot.fogVeilLight)
            }
            // 1.2.5 修订：顶部只轻压约 9% 接窗口栏并快速过渡到透明，不再把封面色光晕压成黑顶。
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: hostRoot.dark ? uiStyle.playerScrimTop : "#59ffffff" }
                    GradientStop { position: 0.14; color: "#00000000" }
                    GradientStop { position: 1.0; color: "#00000000" }
                }
            }
            // 8×8 网格取色（上下半区各一色）：不占布局，只负责给上面的三层配色
            Canvas {
                id: coverSampler
                width: 8
                height: 8
                visible: false
                onPaint: {
                    if (!hostRoot.cover || !hostRoot.matteTintOn) return
                    var ctx = getContext("2d")
                    var data = null
                    try {
                        ctx.clearRect(0, 0, width, height)
                        ctx.drawImage(hostRoot.cover, 0, 0, width, height)
                        data = ctx.getImageData(0, 0, width, height).data
                    } catch (error) {
                        data = null
                    }
                    if (data) hostRoot.applyFogSample(data)
                    else hostRoot.resetFogColors(true)
                }
                onImageLoaded: hostRoot.requestFogSample()
            }
            Connections {
                target: root
                function onCoverChanged() { hostRoot.requestFogSample() }
                // 深/浅色切换后取色结果要重算：切色前采样写的 A 层已断开 dark 绑定，不重采会留着上一套雾色。
                function onDarkChanged() { hostRoot.requestFogSample() }
                function onMatteTintOnChanged() { hostRoot.requestFogSample() }
                function onSceneActiveChanged() {
                    if (!hostRoot.sceneActive) {
                        if (fogSwap.running) {
                            fogSwap.stop()
                            hostRoot.commitFogColors()
                            fogLayerB.opacity = 0
                        }
                        return
                    }
                    hostRoot.requestFogSample()
                }
            }
        }
        // 0.1.17 · 背景遮罩：宿主只在主界面（ThemeBackground）自己铺 themeBackgroundShade，
        // 播放页由插件自绘背景，不吃那一层，这里按同一套算法补一层。
        // 播放页固定深色底（hostRoot.dark 恒为 true），所以遮罩恒为黑色叠加，
        // 透明度 = 主题标准项 backgroundShade / 100，垫在内容层之下、背景层之上。
        Rectangle {
            objectName: "playerBackgroundShade"
            anchors.fill: parent
            color: "#000000"
            opacity: Math.max(0, Math.min(85, Number(Theme.store && Theme.store.backgroundShade !== undefined ? Theme.store.backgroundShade : 0))) / 100
            Behavior on opacity { enabled: hostRoot.motionOn && !hostRoot.saverMode; NumberAnimation { duration: uiMotion.fast; easing.type: Easing.OutCubic } }
        }
}