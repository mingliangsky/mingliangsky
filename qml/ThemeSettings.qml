pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import EchoMusic.PluginSdk
import EchoMusic.Theme

// 1.2.3 · 主题设置入口只显示华为外观中心的「主题氛围」页（allowedTabs 仅 [0]），
// 与插件管理页弹窗共用同一套组件、控件样式与读写桥，不越界展示播放页设置。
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
        allowedTabs: [0]
        initialTab: 0
        plugin: root.plugin
        context: root.page
    }
}