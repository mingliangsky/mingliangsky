// 华为音乐：独立的原生主题与播放页实现。
// 设计原则：宿主当前未开放的注册/控制接口只跳过对应功能，不让插件整体激活失败；
// 待宿主后续开放对应 API 后，在下方预留的注册分支中补回即可。

const THEME_ID = "huawei-music";
const SKIN_ID = "huawei-music-player";

const themeDefaults = { redGlow: 45, coverAmbient: true, brand: true };
const skinDefaults = {
  glass: true,
  ambient: true,
  pulse: true,
  lyricScale: 100,
  // 5.9.5：这两项设置面板里早就在写，但 defaults 里没声明，校验也不认 ——
  // 首次运行/重置时读回来是 undefined，只能靠各控件自己写 `!== false` 兜默认值。
  lyricGap: 100,
  wheel: true,
  keyboard: true
};

function object(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}
function range(value, min, max) {
  return typeof value === "number" && isFinite(value) && value >= min && value <= max;
}
function bool(value) {
  return typeof value === "boolean";
}
function validateTheme(value) {
  if (!object(value)) return false;
  return (value.redGlow === undefined || range(value.redGlow, 0, 100)) &&
    (value.coverAmbient === undefined || bool(value.coverAmbient)) &&
    (value.brand === undefined || bool(value.brand));
}
function validateSkin(value) {
  if (!object(value)) return { errors: ["设置必须是对象"] };
  const errors = [];
  for (const key of ["glass", "ambient", "pulse", "wheel", "keyboard"])
    if (value[key] !== undefined && !bool(value[key])) errors.push(key + " 必须是布尔值");
  if (value.lyricScale !== undefined && !range(value.lyricScale, 80, 150))
    errors.push("lyricScale 必须在 80..150 之间");
  if (value.lyricGap !== undefined && !range(value.lyricGap, 40, 200))
    errors.push("lyricGap 必须在 40..200 之间");
  return errors.length ? { errors } : true;
}

function colors(dark) {
  // 5.9.1（P2）：主界面配色往华为那套压一档 —— 侧栏比主区略深、卡片比主区略亮、
  // 边框压到只起分界作用，红只在真正需要被看见的地方出现。
  return dark ? {
    shell: "#141314", sidebar: "#191819", main: "#1f1e1f", card: "#292829",
    elevated: "#333233", player: "#1b1a1b", text: "#f2f0f1",
    secondaryText: "#a29ea2", border: "#343233", accent: "#f04438"
  } : {
    shell: "#f4f3f4", sidebar: "#f2f1f2", main: "#fbfafb", card: "#ffffff",
    elevated: "#eae7e9", player: "#ffffff", text: "#1f1c1f",
    secondaryText: "#6f686d", border: "#e6e1e4", accent: "#e63329"
  };
}
function mini(dark) {
  const c = colors(dark);
  return { background: c.player, text: c.text, secondaryText: c.secondaryText,
    card: c.card, border: c.border, accent: c.accent, accentText: "#ffffff" };
}
function variant(dark) {
  return {
    palette: colors(dark),
    background: { kind: "gradient", angle: 180, stops: dark ? [
      { position: 0, color: "#1f1e1f" }, { position: 0.55, color: "#1f1e1f" }, { position: 1, color: "#1c1b1c" }
    ] : [
      { position: 0, color: "#ffffff" }, { position: 0.55, color: "#fbfafb" }, { position: 1, color: "#f5f3f4" }
    ] },
    accentGradient: { height: 100, opacity: 0.55, angle: 180, stops: [
      { position: 0, color: dark ? "#0cf04438" : "#08e63329" },
      { position: 1, color: "#00000000" }
    ] },
    material: { blurSigma: 34, backdropFillOpacity: dark ? 0.64 : 0.7 },
    surface: { floating: dark ? 0.78 : 0.84, dialog: 0.94 },
    mini: mini(dark),
    pageTransition: { enabled: true, durationMs: 200, mode: "out-in", enterOpacity: 0, enterY: 5, leaveOpacity: 0, leaveY: -5 }
  };
}

const THEME_DEFINITION = {
  id: THEME_ID,
  title: "华为音乐",
  description: "华为红、通透玻璃与简洁字体层级。",
  type: "dynamic",
  defaultMode: "dark",
  preview: "assets/preview.png",
  light: variant(false),
  dark: variant(true),
  backgroundComponent: "qml/ThemeBackdrop.qml",
  sidebarComponent: "qml/Brand.qml",
  playerComponent: "qml/ThemePlayerBar.qml",
  settingsComponent: "qml/ThemeSettings.qml",
  defaults: themeDefaults,
  validate: validateTheme
};

const SKIN_DEFINITION = {
  id: SKIN_ID,
  title: "华为音乐播放页",
  description: "平板双栏、透明玻璃、原生歌词与鹅卵石播放控件。",
  component: "qml/PlayerSkin.qml",
  preview: "assets/preview.png",
  titlebar: "host",
  tools: "host",
  settingsComponent: "qml/SkinSettings.qml",
  defaults: skinDefaults,
  validate: validateSkin
};

let themeLease = null;
let skinLease = null;
let bridgeHandles = [];
// 播放页关闭后皮肤实例会被宿主销毁，所以「从播放页进了详情」这件事只能记在
// 插件主进程里；常驻播放条每次路由变化都来问一次，命中就自行把播放页弹回来。
let returnRoute = "";

function registerReturnBridge(ctx) {
  if (!hasMethod(ctx, "registerCommand")) return;
  const arm = safeCall(ctx, "registerCommand", ["huawei.return-arm", function (args) {
    returnRoute = object(args) ? String(args.route || "") : "";
    return returnRoute;
  }], "往返桥注册");
  if (arm && typeof arm.dispose === "function") bridgeHandles.push(arm);
  const consume = safeCall(ctx, "registerCommand", ["huawei.return-consume", function (args) {
    const name = object(args) ? String(args.route || "") : "";
    if (!returnRoute || !name || name !== returnRoute) return false;
    returnRoute = "";
    return true;
  }], "往返桥注册");
  if (consume && typeof consume.dispose === "function") bridgeHandles.push(consume);
}

function hasApi(api) {
  return object(api);
}
function hasMethod(api, method) {
  return hasApi(api) && typeof api[method] === "function";
}
function safeCall(api, method, args, fallbackLabel) {
  if (!hasMethod(api, method)) {
    console.warn(`[huawei-music] ${fallbackLabel} 接口暂未开放，已跳过。`);
    return null;
  }
  try {
    return api[method](...args);
  } catch (error) {
    console.warn(`[huawei-music] ${fallbackLabel} 调用失败，已跳过：`, error && error.message ? error.message : error);
    return null;
  }
}

// P2：宿主 0.1.13 已经把「区域样式规则」放开了 —— ui.parts 能按 role 查到真实控件，
// ui.styles.registerRule(id, selector, values, priority) 就能改它们的 radius / background /
// foreground / border。之前判断「radius 不生效」是因为选择器写错了（role 必须精确匹配，
// 空对象 {} 才是全匹配）。下面按华为的圆角梯度登记一批规则。
const UI_STYLE_RULES = [
  // 小徽章（音质 VIP / Hi-Res / 倍速）：短边接近胶囊，读起来比直角块轻。
  { id: "huawei.badge", selector: { role: "control.badge" }, values: { radius: 10 }, priority: 60 },
  // 标签胶囊（control.tag 是卡片里那类带底的文字块）。
  { id: "huawei.tag", selector: { role: "control.tag" }, values: { radius: 8 }, priority: 60 },
  // 列表行：悬停/选中时才看得见，圆角跟播放列的卡片对齐。
  { id: "huawei.songrow", selector: { role: "song.row" }, values: { radius: 12 }, priority: 60 },
  // 浮层（右键菜单、下拉、弹层）：华为这一代 PC 端弹层是 20 圆角。
  { id: "huawei.floating", selector: { role: "panel.floating" }, values: { radius: 20 }, priority: 60 },
  // 图标按钮：只影响悬停底色，给成极大值 → 悬停块变正圆，跟播放页的圆钮统一。
  { id: "huawei.iconbutton", selector: { role: "control.iconButton" }, values: { radius: 999 }, priority: 60 }
];

let styleHandles = [];

function applyUiStyleRules(ui) {
  const styles = hasApi(ui) ? ui.styles : null;
  if (!hasMethod(styles, "registerRule")) return;
  for (const rule of UI_STYLE_RULES) {
    const handle = safeCall(styles, "registerRule", [rule.id, rule.selector, rule.values, rule.priority], "样式规则 " + rule.id);
    if (handle && typeof handle.dispose === "function") styleHandles.push(handle);
  }
}

function activate(ctx) {
  const appearance = (object(ctx) && (ctx.theme || ctx.appearance)) || null;
  const ui = (object(ctx) && ctx.ui) || null;
  const lyricsPage = hasApi(ui) ? ui.lyricsPage || null : null;

  registerReturnBridge(ctx);
  applyUiStyleRules(ui);

  // TODO(plugin-api): 当宿主后续开放主题注册句柄时，此分支会自动恢复；当前缺失仅跳过主题，不阻断插件激活。
  themeLease = safeCall(appearance, "registerTheme", [THEME_DEFINITION], "主题注册");

  // TODO(plugin-api): 当宿主后续开放播放页皮肤注册句柄时，此分支会自动恢复；当前缺失仅跳过皮肤，不回滚主题。
  skinLease = safeCall(lyricsPage, "registerSkin", [SKIN_DEFINITION], "播放页皮肤注册");
}

function deactivate() {
  if (themeLease && typeof themeLease.dispose === "function") themeLease.dispose();
  if (skinLease && typeof skinLease.dispose === "function") skinLease.dispose();
  for (const handle of styleHandles)
    if (handle && typeof handle.dispose === "function") handle.dispose();
  styleHandles = [];
  for (const handle of bridgeHandles)
    if (handle && typeof handle.dispose === "function") handle.dispose();
  bridgeHandles = [];
  returnRoute = "";
  themeLease = null;
  skinLease = null;
}

export { activate, deactivate };
