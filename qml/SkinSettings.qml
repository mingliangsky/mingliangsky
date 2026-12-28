pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import EchoMusic.PluginSdk
import EchoMusic.Theme

// 1.2.3 · 播放页皮肤设置只属于播放页：复用华为外观中心的「播放页与歌词」页（allowedTabs 仅 [1]），
// 不把主题氛围 / 性能 / 宿主联动等外观中心其它页塞进播放页抽屉；
// 读写走 huawei.config-read / huawei.config-patch，与插件管理页「华为音乐 设置」共用同一份状态和同一套控件样式。
ColumnLayout {
    id: root
    HmStyle { id: style }
    required property AppearanceConfiguration configuration
    property EchoPluginContext plugin: null
    property EchoPluginViewContext page: null
    spacing: 0
    implicitWidth: 600
    implicitHeight: center.implicitHeight

    AppearanceCenter {
        id: center
        Layout.fillWidth: true
        Layout.preferredHeight: implicitHeight
        embedded: true
        hostPanel: true
        embeddedMinHeight: 0
        allowedTabs: [1]
        initialTab: 1
        plugin: root.plugin
        context: root.page
    }
}