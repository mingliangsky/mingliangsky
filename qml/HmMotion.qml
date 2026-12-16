pragma ComponentBehavior: Bound
import QtQuick

// 全插件的动效时长只认这 6 个值，别再写裸数字。
// 之前 110/120/140/160/180/220/260/320/420/1600 十种时长散在 5 个文件里，
// 同样是悬停高亮，播控排 110ms、歌名行 140ms、队列面板 140ms，切来切去手感不一致。
//   fast    120  悬停、按下、颜色反馈
//   base    180  状态切换（收藏、歌词行变色）
//   slow    240  淡入淡出、封面切换
//   page    320  大位移（滚动吸附、封面缩放）
//   pulse   420  光晕跟随播放状态
//   ambient 1600 呼吸节奏（与频谱共用）
Item {
    visible: false
    width: 0
    height: 0
    readonly property int fast: 120
    readonly property int base: 180
    readonly property int slow: 240
    readonly property int page: 320
    readonly property int pulse: 420
    readonly property int ambient: 1600
}