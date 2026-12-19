// 华为音乐：独立的原生主题与播放页实现。
// 设计原则：宿主当前未开放的注册/控制接口只跳过对应功能，不让插件整体激活失败；
// 待宿主后续开放对应 API 后，在下方预留的注册分支中补回即可。

const THEME_ID = "huawei-music";
const SKIN_ID = "huawei-music-player";

const themeDefaults = {
  redGlow: 45,
  coverAmbient: true,
  ambientStrength: 55,
  ambientMotion: true,
  immersiveLight: true,
  immersiveStrength: 60,
  brand: true
};
const skinDefaults = {
  glass: true,
  ambient: true,
  pulse: true,
  lyricScale: 120,
  // 5.9.5：这两项设置面板里早就在写，但 defaults 里没声明，校验也不认 ——
  // 首次运行/重置时读回来是 undefined，只能靠各控件自己写 `!== false` 兜默认值。
  // 1.2.2：默认字号 120%、行距 130%，换行更松、读着更接近华为音乐本体。
  lyricGap: 130,
  // 副行颜色（翻译/罗马音）：宿主 lyrics 域没有副行字段，只能作为皮肤私有设置；
  // 空色 + 不跟封面 = 沿用宿主默认。
  lyricSecondaryColor: "",
  lyricSecondaryUseCover: false,
  wheel: true,
  keyboard: true,
  // 1.2.2 特别版：封面倾斜/按压/扫光与光感专辑墙氛围背景，默认开启但可单独关闭。
  coverTilt: true,
  albumWall: true,
  // 1.2.2：宿主液态玻璃背景（需要 graphics + backdropRead 授权；未授权时自动回退深色背景）。
  liquidGlass: true,
  // 1.1.0 性能档位：auto=窗口失焦/最小化自动降载，smooth=保留实时频谱但停掉背景/封面/呼吸循环，saver=省电模式关闭实时频谱并降低时钟采样。
  performanceMode: "auto"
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
    (value.ambientStrength === undefined || range(value.ambientStrength, 0, 100)) &&
    (value.ambientMotion === undefined || bool(value.ambientMotion)) &&
    (value.immersiveLight === undefined || bool(value.immersiveLight)) &&
    (value.immersiveStrength === undefined || range(value.immersiveStrength, 0, 100)) &&
    (value.brand === undefined || bool(value.brand));
}
function validateSkin(value) {
  if (!object(value)) return { errors: ["设置必须是对象"] };
  const errors = [];
  for (const key of ["glass", "ambient", "pulse", "wheel", "keyboard", "coverTilt", "albumWall", "liquidGlass"])
    if (value[key] !== undefined && !bool(value[key])) errors.push(key + " 必须是布尔值");
  if (value.lyricScale !== undefined && !range(value.lyricScale, 80, 150))
    errors.push("lyricScale 必须在 80..150 之间");
  if (value.lyricGap !== undefined && !range(value.lyricGap, 40, 200))
    errors.push("lyricGap 必须在 40..200 之间");
  if (value.lyricSecondaryColor !== undefined && typeof value.lyricSecondaryColor !== "string")
    errors.push("lyricSecondaryColor 必须是颜色字符串");
  if (value.lyricSecondaryUseCover !== undefined && !bool(value.lyricSecondaryUseCover))
    errors.push("lyricSecondaryUseCover 必须是布尔值");
  if (value.performanceMode !== undefined && !["auto", "smooth", "saver"].includes(value.performanceMode))
    errors.push("performanceMode 必须是 auto、smooth 或 saver");
  return errors.length ? { errors } : true;
}

function colors(dark) {
  // 5.9.1（P2）：主界面配色往华为那套压一档 —— 侧栏比主区略深、卡片比主区略亮、
  // 边框压到只起分界作用，红只在真正需要被看见的地方出现。
  return dark ? {
    shell: "#121112", sidebar: "#171617", main: "#1e1d1f", card: "#272628",
    elevated: "#313032", player: "#191819", text: "#f3f1f2",
    secondaryText: "#a8a3a8", border: "#353335", accent: "#f04438"
  } : {
    shell: "#f3f2f3", sidebar: "#efedef", main: "#fbfafb", card: "#ffffff",
    elevated: "#eae7ea", player: "#ffffff", text: "#1e1b1e",
    secondaryText: "#6d666b", border: "#e4dfe3", accent: "#e63329"
  };
}
// 迷你播放器不替换组件、不改图标：直接沿用宿主原生迷你窗（全部原生能力与图标），
// 只通过主题的 mini 调色板把底色、文字层级与强调色换成华为这一套。
function mini(dark) {
  return dark ? {
    background: "#1b1a1c", text: "#f5f3f4", secondaryText: "#a29ca1",
    card: "#27262a", border: "#343236", accent: "#f04438", accentText: "#ffffff"
  } : {
    background: "#ffffff", text: "#1e1b1e", secondaryText: "#6d666b",
    card: "#ffffff", border: "#e4dfe3", accent: "#e63329", accentText: "#ffffff"
  };
}
function variant(dark) {
  return {
    palette: colors(dark),
    background: { kind: "gradient", angle: 180, stops: dark ? [
      { position: 0, color: "#201f21" }, { position: 0.52, color: "#1e1d1f" }, { position: 1, color: "#191819" }
    ] : [
      { position: 0, color: "#ffffff" }, { position: 0.52, color: "#fbfafb" }, { position: 1, color: "#f3f0f2" }
    ] },
    accentGradient: { height: 100, opacity: 0.62, angle: 180, stops: [
      { position: 0, color: dark ? "#12f04438" : "#0ce63329" },
      { position: 1, color: "#00000000" }
    ] },
    material: { blurSigma: 38, backdropFillOpacity: dark ? 0.66 : 0.72 },
    surface: { floating: dark ? 0.8 : 0.86, dialog: 0.95 },
    // 浮层调色板：宿主原生迷你窗展开歌词时，歌词区的 MiniLyricBackdrop 用 Theme.floating.elevated
    // （快照里的 floating.background）做 84–95% 的底色；默认偏亮灰，会跟迷你窗顶部氛围底在 y=64
    // 处出现明暗断层。这里压到和迷你氛围底同色系（深色 #1e1d1f / 浅色 #fbfafb），让歌词区与顶栏融为一体。
    floating: dark ? {
      background: "#1e1d1f", text: "#f5f3f4", secondaryText: "#a29ca1",
      card: "#232226", border: "#3a373b", accent: "#f04438", accentText: "#ffffff"
    } : {
      background: "#fbfafb", text: "#1e1b1e", secondaryText: "#6d666b",
      card: "#ffffff", border: "#e4dfe3", accent: "#e63329", accentText: "#ffffff"
    },
    mini: mini(dark),
    pageTransition: { enabled: true, durationMs: 220, mode: "out-in", enterOpacity: 0, enterY: 6, leaveOpacity: 0, leaveY: -6 }
  };
}

const THEME_DEFINITION = {
  id: THEME_ID,
  title: "华为音乐",
  description: "华为红、通透玻璃与简洁字体层级。",
  type: "dynamic",
  defaultMode: "dark",
  preview: "assets/preview.jpg",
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
  preview: "assets/preview.jpg",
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

// 宿主右侧工具列的「分享」没有公开 part，改不了它的样式和提示；
// 但分享动作本身走 ctx.sharing，注册处理器就能把本轮分享接过来，
// 弹出的就是插件这张华为风分享卡（复制链接 / 复制文字 / 复制分享卡图片）。
// 播放页不再自建分享按钮，全页只有宿主工具列这一个分享入口。
let shareLease = null;
const SHARE_PANEL = "qml/ShareSheet.qml";

function shareField(value) {
  return typeof value === "string" ? value : "";
}

function sharePayloadOf(input) {
  const meta = object(input) && object(input.metadata) ? input.metadata : {};
  const pick = function (key) {
    const value = meta[key];
    if (typeof value === "string") return value;
    if (Array.isArray(value) && value.length > 0 && typeof value[0] === "string") return value.join(" / ");
    return "";
  };
  const target = object(input) && object(input.target) ? input.target : {};
  return {
    title: shareField(input && input.title) || pick("title"),
    artist: pick("artist") || pick("artists"),
    album: pick("album"),
    cover: pick("cover") || pick("coverUrl") || pick("cover_url") || pick("artwork") || pick("picUrl"),
    hash: target.type === "song" && typeof target.id === "string" ? target.id : "",
    url: shareField(input && input.url),
    appUrl: shareField(input && input.appUrl),
    text: shareField(input && input.text)
  };
}

function presentSharePanel(ctx, input) {
  const payload = sharePayloadOf(input);
  if (!payload.url && !payload.appUrl && !payload.text) return false;
  try { ctx.io.writeValue("share.panel", payload); } catch (error) { /* 存储不可用就退回宿主默认行为 */ }
  const op = safeCall(ctx.ui, "showDialog", [{
    component: SHARE_PANEL,
    width: 432,
    height: 704,
    modal: true,
    closeOnMask: true
  }], "分享面板");
  return !!(op && op.id);
}

function installShareHandler(ctx) {
  if (shareLease) return;
  shareLease = safeCall(ctx.sharing, "registerHandler", ["huawei-share-panel", {
    types: ["song"],
    handle: function (input) { return presentSharePanel(ctx, input); }
  }], "分享处理器注册");
}

// 首次授权合并：宿主会把同一插件在同一轮事件处理里并发发起的授权请求
// 合并成一张清单，用户点一次「允许」即可同时授予分享、页面导航和宿主设置。
// 已授权的项跳过；单独缺失时仍会各自弹出，不影响功能降级。
function registerHostPermissions(ctx) {
  const permissions = ctx.permissions;
  if (!hasApi(permissions)) return;
  if (hasMethod(permissions, "granted") && permissions.granted("sharing")) {
    installShareHandler(ctx);
  }
  if (!hasMethod(permissions, "request")) return;
  const requests = [
    ["sharing", "在宿主分享入口里同时提供复制链接与复制文字", function () { installShareHandler(ctx); }],
    ["navigation", "从播放页打开歌曲、歌手与专辑详情", null],
    ["hostSettings", "同步宿主歌词位置、隐藏已播放等歌词设置", null],
    ["backdropRead", "读取宿主背景纹理，在宿主提供纹理时以液态玻璃材质渲染播放页背景", null]
  ];
  for (const item of requests) {
    const capability = item[0];
    if (hasMethod(permissions, "granted") && permissions.granted(capability)) continue;
    const op = safeCall(permissions, "request", [capability, item[1]], capability + " 授权");
    if (!op) continue;
    if (item[2]) {
      // EchoPluginOperation 没有 finished 属性；按 state 判断（2=成功），
      // 已完成但错过 completed 的同步结果也能装上处理器。
      const install = function () {
        if (op.state === 2) item[2]();
      };
      if (typeof op.state === "number" && op.state >= 2) install();
      else if (op.completed && typeof op.completed.connect === "function") op.completed.connect(install);
    }
  }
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
  { id: "huawei.iconbutton", selector: { role: "control.iconButton" }, values: { radius: 999 }, priority: 60 },
  // 迷你播放器（宿主原生）：卡片自身只留形状（圆角 / 裁剪），把纯色底与描边让给下面的氛围底层
  // （qml/MiniAmbient.qml 负责渐变、封面氛围罩染、华为红余光与发丝描边）。
  { id: "huawei.miniPanel", selector: { role: "mini.panel", surface: "mini" }, values: { background: "#00000000", borderWidth: 0 }, priority: 60 }
];

let styleHandles = [];
let miniAmbientLease = null;

// 迷你播放器氛围底：ui.parts 以 background 装饰层挂在 mini.panel 卡片上，
// 宿主的原生控制条与歌词/队列面板照常画在上面，不改任何宿主组件与图标。
function applyMiniAmbient(ui) {
  const parts = hasApi(ui) ? ui.parts : null;
  if (!hasMethod(parts, "contribute")) return;
  miniAmbientLease = safeCall(parts, "contribute", [
    "huawei.mini-ambient",
    { role: "mini.panel", surface: "mini" },
    { operation: "insert", position: "background", component: "qml/MiniAmbient.qml", priority: 40 }
  ], "迷你播放器氛围底");
}

function applyUiStyleRules(ui) {
  const styles = hasApi(ui) ? ui.styles : null;
  if (!hasMethod(styles, "registerRule")) return;
  for (const rule of UI_STYLE_RULES) {
    const handle = safeCall(styles, "registerRule", [rule.id, rule.selector, rule.values, rule.priority], "样式规则 " + rule.id);
    if (handle && typeof handle.dispose === "function") styleHandles.push(handle);
  }
}

// 重装/更新之后宿主会把播放页皮肤回退成自带的封面样式（皮肤实例在文件被替换时销毁，
// 宿主按「皮肤失败即回封面并重置选择」的规则处理），而整站主题是保留的。
// 这里只在「主题还是华为、皮肤停在宿主默认」这一种组合下把皮肤自己接回来：
// 用户手动选过其它宿主皮肤（写真、简洁歌词…）时不抢，尊重显式选择。
const HOST_DEFAULT_SKINS = ["", "cover", "default"];

function ensureSkinSelection(appearance) {
  if (!hasMethod(appearance, "useSkin")) return;
  let snapshot = null;
  try { snapshot = appearance.snapshot || null; } catch (error) { snapshot = null; }
  if (!object(snapshot) || snapshot.previewing === true) return;
  const selected = String(snapshot.selectedSkin == null ? "" : snapshot.selectedSkin);
  const theme = String(snapshot.selectedTheme == null ? "" : snapshot.selectedTheme);
  if (selected.indexOf(SKIN_ID) >= 0) return;
  if (theme.indexOf(THEME_ID) < 0) return;
  if (HOST_DEFAULT_SKINS.indexOf(selected) < 0) return;
  const applied = safeCall(appearance, "useSkin", [SKIN_ID], "播放页皮肤自愈");
  if (applied) console.info("[huawei-music] 播放页皮肤曾被宿主回退为默认，已自动恢复为「华为音乐播放页」。");
}

function activate(ctx) {
  const appearance = (object(ctx) && (ctx.theme || ctx.appearance)) || null;
  const appearanceApi = (object(ctx) && ctx.appearance) || null;
  const ui = (object(ctx) && ctx.ui) || null;
  const lyricsPage = hasApi(ui) ? ui.lyricsPage || null : null;

  registerReturnBridge(ctx);
  registerHostPermissions(ctx);

  // TODO(plugin-api): 当宿主后续开放主题注册句柄时，此分支会自动恢复；当前缺失仅跳过主题，不阻断插件激活。
  themeLease = safeCall(appearance, "registerTheme", [THEME_DEFINITION], "主题注册");
  // 1.2.2：把主题级「沉浸光感」设置通过内部桥接给播放页皮肤（皮肤配置与主题配置作用域独立）。
  if (themeLease && hasMethod(ctx, "registerCommand")) {
    const lightBridge = safeCall(ctx, "registerCommand", ["huawei.theme-light", function () {
      try {
        const conf = themeLease.configuration || null;
        const values = conf && object(conf.values) ? conf.values : {};
        return {
          immersiveLight: values.immersiveLight !== false,
          immersiveStrength: typeof values.immersiveStrength === "number" ? values.immersiveStrength : 60
        };
      } catch (error) {
        return { immersiveLight: true, immersiveStrength: 60 };
      }
    }], "主题光感桥注册");
    if (lightBridge && typeof lightBridge.dispose === "function") bridgeHandles.push(lightBridge);
  }

  // 主题注册成功之后再做样式规则，避免样式规则异常反过来影响主题进入主题中心。
  applyUiStyleRules(ui);
  applyMiniAmbient(ui);

  // TODO(plugin-api): 当宿主后续开放播放页皮肤注册句柄时，此分支会自动恢复；当前缺失仅跳过皮肤，不回滚主题。
  skinLease = safeCall(lyricsPage, "registerSkin", [SKIN_DEFINITION], "播放页皮肤注册");

  // 皮肤注册完成后再自愈，否则 useSkin 找不到目标。
  // 刚切换安装来源那一次，皮肤注册可能还没提交完，1.2s 后再补看一次，避免偶发不生效。
  if (skinLease) {
    ensureSkinSelection(appearanceApi);
    // 一次性的补检定时器也收进句柄表：插件若在这 1.2s 内被停用/卸载，随 deactivate 一起撤掉，
    // 不会在停用之后还去调用宿主的 useSkin。
    const healTimer = safeCall(ctx, "setTimer", ["huawei.skin-heal", 1200, false, function () {
      ensureSkinSelection(appearanceApi);
    }], "皮肤自愈补检");
    if (healTimer && typeof healTimer.dispose === "function") bridgeHandles.push(healTimer);
  }
}

function deactivate() {
  if (themeLease && typeof themeLease.dispose === "function") themeLease.dispose();
  if (skinLease && typeof skinLease.dispose === "function") skinLease.dispose();
  for (const handle of styleHandles)
    if (handle && typeof handle.dispose === "function") handle.dispose();
  styleHandles = [];
  if (miniAmbientLease && typeof miniAmbientLease.dispose === "function") miniAmbientLease.dispose();
  miniAmbientLease = null;
  for (const handle of bridgeHandles)
    if (handle && typeof handle.dispose === "function") handle.dispose();
  bridgeHandles = [];
  if (shareLease && typeof shareLease.dispose === "function") shareLease.dispose();
  shareLease = null;
  returnRoute = "";
  themeLease = null;
  skinLease = null;
}

export { activate, deactivate };
