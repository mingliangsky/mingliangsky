pragma ComponentBehavior: Bound
import QtQuick
import EchoMusic.PluginSdk

// 统一外观中心：插件管理页「设置」弹窗展示完整四页；宿主主题设置只展示「主题氛围」，
// 播放页「皮肤设置」只展示「播放页与歌词」。三处入口共用同一套组件与读写桥（huawei.config-read / huawei.config-patch），
// 但各自只显示自己范围内的页面，不互相串页；接入宿主面板/抽屉时自动适配窄宽度。
Item {
    id: wrap
    required property EchoPluginContext plugin
    property var context: null
    readonly property real baseHeight: 600
    implicitHeight: Math.max(center.implicitHeight, baseHeight)
    // 插件管理页设置弹窗的内容区底色：宿主弹窗本身带半透明，不垫实底会把底层插件卡片透出来干扰阅读。
    Rectangle {
        anchors.fill: parent
        radius: 14
        color: wrap.plugin && wrap.plugin.dark === true ? "#1e1d1f" : "#f5f3f4"
    }
    AppearanceCenter {
        id: center
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: wrap.implicitHeight
        embedded: true
        plugin: wrap.plugin
        context: wrap.context
    }
}