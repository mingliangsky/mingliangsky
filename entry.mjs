// 华为音乐：独立的原生主题与播放页实现。
// 设计原则：宿主当前未开放的注册/控制接口只跳过对应功能，不让插件整体激活失败；
// 待宿主后续开放对应 API 后，在下方预留的注册分支中补回即可。

const THEME_ID = "huawei-music";
const SKIN_ID = "huawei-music-player";
const PLUGIN_VERSION = "1.2.4";
// 主激活上下文（剪贴板桥等共用），在 activate 时赋值。
let activeCtx = null;

// 1.2.3 · 生态融合：宿主联动偏好与运行期租约（封面兜底、应用图标、浮层材质）。
const HOST_LINK_DEFAULTS = {
  coverFallback: true,
  appIcon: false,
  hostGlassLink: false
};
let linkPrefs = Object.assign({}, HOST_LINK_DEFAULTS);
let linkLoaded = false;
let linkMessage = "";
let coverFallbackLease = null;
let coverFallbackPending = false;
let appIconLease = null;
let appIconPending = false;
let hostGlassLease = null;
let hostGlassPending = false;
let hostGlassThemeConn = null;
let linkLoadPromise = Promise.resolve();
// 1.2.3 · 宿主原生界面融合：成组样式事务 / 模型菜单子菜单 / 原生表面。
let styleBatch = null;
let nativeSurfaceLease = null;

const themeDefaults = {
  redGlow: 45,
  brand: true,
  // 0.1.17 · 宿主主题标准设置项：键名与宿主「外观设置」里的标准控件一致，
  // 值随主题自己的配置保存（按主题独立），不再写宿主全局 appearance 设置。
  // colorMode: default（主题默认深色）/ inherit（跟随软件设置）/ system / light / dark
  colorMode: "default",
  backgroundShade: 0,
  windowFrosted: false,
  floatingFrosted: false,
  // 窗口毛玻璃只有在透明度 > 0 时才看得到桌面透出，所以透明度也交给主题保存，
  // 否则用户在宿主外观设置里看到「提高透明度可看到窗口后方的模糊效果」却无从调整。
  transparency: 0
};
const skinDefaults = {
  lyricScale: 120,
  // 5.9.5：这两项设置面板里早就在写，但 defaults 里没声明，校验也不认 ——
  // 首次运行/重置时读回来是 undefined，只能靠各控件自己写 `!== false` 兜默认值。
  // 1.2.2：默认字号 120%、行距 130%，换行更松、读着更接近华为音乐本体。
  lyricGap: 130,
  // 1.2.3：歌词主行字重（400 常规 / 500 中等 / 600 半粗 / 700 粗体）与字距（-1.0..3.0px）。
  lyricWeight: 500,
  lyricLetterSpacing: 0,
  // 1.2.3：播放页与歌词字族（空=HarmonyOS Sans SC；"__system__"=跟随宿主默认；其余为已安装字体族名）。
  uiFontFamily: "",
  // 副行颜色（翻译/罗马音）：宿主 lyrics 域没有副行字段，只能作为皮肤私有设置；
  // 空色 + 不跟封面 = 沿用宿主默认。
  lyricSecondaryColor: "",
  lyricSecondaryUseCover: false,
  wheel: true,
  // 1.2.3：专辑墙已整体移除；封面倾斜保留，播放页底色使用专辑哑光变色。
  coverTilt: true,
  matteTint: true,
  // 1.1.0 性能档位：auto=窗口失焦/最小化自动降载，smooth=停掉封面浮动与背景循环，saver=关闭动态封面与重动效并降低时钟采样。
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
  // 标准设置项（0.1.17）与华为自有设置项放在同一份 values 里校验：
  // 未知键一律放行，避免宿主新增标准项时整笔配置被拒。
  const modes = ["inherit", "default", "system", "light", "dark"];
  return (value.redGlow === undefined || range(value.redGlow, 0, 100)) &&
    (value.brand === undefined || bool(value.brand)) &&
    (value.colorMode === undefined || modes.includes(value.colorMode)) &&
    (value.backgroundShade === undefined ||
      (range(value.backgroundShade, 0, 85) && Math.round(value.backgroundShade) === value.backgroundShade)) &&
    (value.windowFrosted === undefined || bool(value.windowFrosted)) &&
    (value.floatingFrosted === undefined || bool(value.floatingFrosted)) &&
    (value.transparency === undefined ||
      (range(value.transparency, 0, 100) && Math.round(value.transparency) === value.transparency));
}
function validateSkin(value) {
  if (!object(value)) return { errors: ["设置必须是对象"] };
  const errors = [];
  for (const key of ["glass", "ambient", "coverBlur", "wheel", "coverTilt", "matteTint"])
    if (value[key] !== undefined && !bool(value[key])) errors.push(key + " 必须是布尔值");
  if (value.lyricScale !== undefined && !range(value.lyricScale, 80, 150))
    errors.push("lyricScale 必须在 80..150 之间");
  if (value.lyricGap !== undefined && !range(value.lyricGap, 40, 200))
    errors.push("lyricGap 必须在 40..200 之间");
  if (value.lyricWeight !== undefined && !range(value.lyricWeight, 300, 700))
    errors.push("lyricWeight 必须在 300..700 之间");
  if (value.lyricLetterSpacing !== undefined && !range(value.lyricLetterSpacing, -1, 3))
    errors.push("lyricLetterSpacing 必须在 -1..3 之间");
  if (value.uiFontFamily !== undefined && (typeof value.uiFontFamily !== "string" || value.uiFontFamily.length > 64))
    errors.push("uiFontFamily 必须是不超过 64 个字符的字体族名");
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
    // 1.2.4 修订 · 浅色专用色板：拉开壳层 / 侧栏 / 主区 / 卡片四级明度差，
    // 加深描边与次级文字，强调色压深一档（白底上对比更足），不再是一整片白。
    shell: "#efebed", sidebar: "#f3eff1", main: "#faf8f9", card: "#ffffff",
    elevated: "#e9e4e8", player: "#ffffff", text: "#191518",
    secondaryText: "#5f585d", border: "#e2dbe0", accent: "#d92b20"
  };
}
// 迷你播放器不替换组件、不改图标：直接沿用宿主原生迷你窗（全部原生能力与图标），
// 只通过主题的 mini 调色板把底色、文字层级与强调色换成华为这一套。
function mini(dark) {
  return dark ? {
    background: "#1b1a1c", text: "#f5f3f4", secondaryText: "#a29ca1",
    card: "#27262a", border: "#343236", accent: "#f04438", accentText: "#ffffff"
  } : {
    background: "#ffffff", text: "#1b171a", secondaryText: "#5f585d",
    card: "#faf8f9", border: "#e2dbe0", accent: "#d92b20", accentText: "#ffffff"
  };
}
function variant(dark) {
  return {
    palette: colors(dark),
    background: { kind: "gradient", angle: 180, stops: dark ? [
      { position: 0, color: "#201f21" }, { position: 0.52, color: "#1e1d1f" }, { position: 1, color: "#191819" }
    ] : [
      { position: 0, color: "#f9f6f8" }, { position: 0.52, color: "#f4f0f2" }, { position: 1, color: "#ebe6ea" }
    ] },
    accentGradient: { height: 100, opacity: 0.62, angle: 180, stops: [
      { position: 0, color: dark ? "#12f04438" : "#16d92b20" },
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
      background: "#f8f5f7", text: "#1b171a", secondaryText: "#5f585d",
      card: "#ffffff", border: "#e2dbe0", accent: "#d92b20", accentText: "#ffffff"
    },
    mini: mini(dark),
    pageTransition: { enabled: true, durationMs: 180, mode: "out-in", easing: [0.22, 1, 0.36, 1], enterOpacity: 0, enterY: 4, leaveOpacity: 0, leaveY: -4 }
  };
}

const THEME_DEFINITION = {
  id: THEME_ID,
  title: "华为音乐",
  description: "华为红、通透玻璃与简洁字体层级。",
  type: "default",
  defaultMode: "dark",
  preview: "assets/preview.jpg",
  light: variant(false),
  dark: variant(true),
  backgroundComponent: "qml/ThemeBackdrop.qml",
  sidebarComponent: "qml/Brand.qml",
  playerComponent: "qml/ThemePlayerBar.qml",
  settingsComponent: "qml/ThemeSettings.qml",
  // 0.1.17 · 宿主主题标准设置项：深浅色模式、背景遮罩、窗口毛玻璃、弹出层毛玻璃。
  // 宿主「外观设置」弹窗里会按这个顺序渲染标准控件，值存在主题自己的配置里。
  // settingsOrder 必须显式给值：实测省略会被宿主判 Invalid settingsOrder 导致整份定义被拒；
  // hostFirst = 标准项排在插件自定义外观中心之前（宿主界面里原生控件在最上面）。
  settingsOrder: "hostFirst",
  settingsSections: ["colorMode", "backgroundShade", "transparency", "windowFrost", "floatingFrost"],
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
// 分享卡与桌面悬浮歌词已移除：分享入口交回宿主/第三方分享插件处理，不再拦截 ctx.sharing。
// 返回导航已迁移至官方 ui.navigation + ui.state，不再维护内部往返命令桥。

function operationResult(op) {
  return new Promise(function (resolve) {
    if (!op) { resolve(null); return; }
    let settled = false;
    const finish = function () {
      if (settled) return;
      let state = -1;
      try { state = Number(op.state); } catch (error) { state = -1; }
      if (state < 2) return;
      settled = true;
      try { if (op.changed && typeof op.changed.disconnect === "function") op.changed.disconnect(finish); } catch (error) {}
      try { if (op.completed && typeof op.completed.disconnect === "function") op.completed.disconnect(finish); } catch (error) {}
      let value = null;
      if (state === 2) { try { value = op.result; } catch (error) { value = null; } }
      resolve(value == null ? null : value);
    };
    try { if (op.changed && typeof op.changed.connect === "function") op.changed.connect(finish); } catch (error) {}
    try { if (op.completed && typeof op.completed.connect === "function") op.completed.connect(finish); } catch (error) {}
    finish();
  });
}

// 与 operationResult 类似，但同时保留失败状态/错误文本，文件与联动操作需要区分「取消」和「失败」。
function operationOutcome(op) {
  return new Promise(function (resolve) {
    if (!op) { resolve({ ok: false, canceled: true, state: -1, result: null, error: "" }); return; }
    let settled = false;
    const finish = function () {
      if (settled) return;
      let state = -1;
      try { state = Number(op.state); } catch (error) { state = -1; }
      if (state < 2) return;
      settled = true;
      try { if (op.changed && typeof op.changed.disconnect === "function") op.changed.disconnect(finish); } catch (error) {}
      try { if (op.completed && typeof op.completed.disconnect === "function") op.completed.disconnect(finish); } catch (error) {}
      let result = null;
      if (state === 2) { try { result = op.result; } catch (error) { result = null; } }
      let error = "";
      try { error = String(op.errorMessage || op.error || ""); } catch (err) { error = ""; }
      if (!error && state === 3) {
        try { error = String(op.errorCode || ""); } catch (err) { error = ""; }
      }
      resolve({ ok: state === 2, canceled: state === 4 || (state === 3 && /cancel/i.test(error)), state: state, result: result, error: error });
    };
    try { if (op.changed && typeof op.changed.connect === "function") op.changed.connect(finish); } catch (error) {}
    try { if (op.completed && typeof op.completed.connect === "function") op.completed.connect(finish); } catch (error) {}
    finish();
  });
}

// 1.2.3 · 宿主歌词动效：只做极轻的排版微调（字距 +0.2px），不改颜色/不接管滚动，保留宿主原绑定。
function registerLyricEffect(ctx) {
  const api = ctx && ctx.lyricEffects ? ctx.lyricEffects : null;
  if (!hasApi(api) || !hasMethod(api, "registerEffect")) return;
  const lease = safeCall(api, "registerEffect", ["huawei.lyric-polish", {
    scopes: ["page", "desktop"],
    order: 12,
    style: { letterSpacing: 0.2 }
  }], "歌词动效注册");
  if (lease && typeof lease.dispose === "function") bridgeHandles.push(lease);
}

function skinValues() {
  const conf = skinLease && skinLease.configuration ? skinLease.configuration : null;
  return conf && object(conf.values) ? conf.values : {};
}

function themeValues() {
  const conf = themeLease && themeLease.configuration ? themeLease.configuration : null;
  return conf && object(conf.values) ? conf.values : {};
}

function configSnapshot() {
  return {
    theme: themeValues(),
    skin: skinValues()
  };
}

function cleanPatchPart(part) {
  const clean = {};
  if (!object(part)) return clean;
  for (const key of Object.keys(part)) {
    const value = part[key];
    if (typeof value === "boolean") clean[key] = value;
    // 1.2.3：不再把所有数值四舍五入并截到 0..200 —— 字重 300..700、字距 -1..3 都要保留小数/负值，
// 具体范围交给 theme/skin 各自 validate 校验，避免合法字段被清洗成非法值后被宿主整笔拒绝。
    else if (typeof value === "number" && Number.isFinite(value))
      clean[key] = Math.max(-1000, Math.min(1000, Math.round(value * 100) / 100));
    else if (typeof value === "string" && value.length <= 64) clean[key] = value;
  }
  return clean;
}

// 1.2.4 · 外观中心「我的预设」：保存主题氛围 + 播放页与歌词 + 性能的插件侧组合。
// 存在插件私有 KV（appearance.presets），不改宿主配置结构，也不新增权限。
const PRESET_STORE_KEY = "appearance.presets";
const PRESET_STORE_VERSION = 1;
const PRESET_MAX = 6;
function cleanPresetName(value) {
  return String(value == null ? "" : value).replace(/\s+/g, " ").trim().slice(0, 24);
}
function normalizePreset(raw, index) {
  if (!object(raw)) return null;
  const name = cleanPresetName(raw.name);
  if (!name) return null;
  const t = object(raw.theme) ? raw.theme : {};
  const s = object(raw.skin) ? raw.skin : {};
  const theme = {
    redGlow: range(t.redGlow, 0, 100) ? Math.round(t.redGlow) : 45,
    brand: bool(t.brand) ? t.brand : true,
    // 0.1.17 标准项一并进预设：套用预设时深浅色、遮罩、毛玻璃也一起还原。
    colorMode: ["inherit", "default", "system", "light", "dark"].includes(t.colorMode) ? t.colorMode : "default",
    backgroundShade: range(t.backgroundShade, 0, 85) ? Math.round(t.backgroundShade) : 0,
    transparency: range(t.transparency, 0, 100) ? Math.round(t.transparency) : 0,
    windowFrosted: bool(t.windowFrosted) ? t.windowFrosted : false,
    floatingFrosted: bool(t.floatingFrosted) ? t.floatingFrosted : false
  };
  const skin = {
    matteTint: bool(s.matteTint) ? s.matteTint : true,
    coverTilt: bool(s.coverTilt) ? s.coverTilt : true,
    wheel: bool(s.wheel) ? s.wheel : true,
    lyricScale: range(s.lyricScale, 80, 150) ? Math.round(s.lyricScale) : 120,
    lyricGap: range(s.lyricGap, 40, 200) ? Math.round(s.lyricGap) : 130,
    lyricWeight: range(s.lyricWeight, 300, 700) ? Math.round(s.lyricWeight) : 500,
    lyricLetterSpacing: range(s.lyricLetterSpacing, -1, 3) ? Math.round(Number(s.lyricLetterSpacing) * 100) / 100 : 0,
    uiFontFamily: typeof s.uiFontFamily === "string" ? s.uiFontFamily.trim().slice(0, 64) : "",
    lyricSecondaryColor: typeof s.lyricSecondaryColor === "string" ? s.lyricSecondaryColor.trim().slice(0, 64) : "",
    lyricSecondaryUseCover: bool(s.lyricSecondaryUseCover) ? s.lyricSecondaryUseCover : false,
    performanceMode: ["auto", "smooth", "saver"].includes(s.performanceMode) ? s.performanceMode : "auto"
  };
  let id = typeof raw.id === "string" && raw.id.length > 0 ? raw.id.slice(0, 64) : "";
  if (!id) id = "preset-" + Date.now() + "-" + index;
  return { id: id, name: name, theme: theme, skin: skin };
}
function normalizePresets(raw) {
  const list = [];
  if (!Array.isArray(raw)) return list;
  for (let i = 0; i < raw.length && list.length < PRESET_MAX; i++) {
    const preset = normalizePreset(raw[i], list.length);
    if (!preset) continue;
    let id = preset.id;
    let suffix = 1;
    while (list.some(function (item) { return item.id === id; })) {
      id = preset.id + "-" + suffix;
      suffix += 1;
    }
    preset.id = id;
    list.push(preset);
  }
  return list;
}
// 1.2.4：存储带版本号，兼容早期直接存数组的格式；读取时统一清洗，写回升级为新结构。
function normalizePresetStore(raw) {
  if (Array.isArray(raw)) return normalizePresets(raw);
  if (object(raw) && Array.isArray(raw.items)) return normalizePresets(raw.items);
  if (object(raw) && Array.isArray(raw.presets)) return normalizePresets(raw.presets);
  return [];
}
function registerPresetCommands(ctx) {
  if (!hasMethod(ctx, "registerCommand")) return;
  const readHandle = safeCall(ctx, "registerCommand", ["huawei.preset-read", function () {
    if (!ctx || !object(ctx.io) || !hasMethod(ctx.io, "readValue"))
      return Promise.resolve({ presets: [], version: PRESET_STORE_VERSION });
    let op = null;
    try { op = ctx.io.readValue(PRESET_STORE_KEY); } catch (error) { op = null; }
    return operationResult(op).then(function (stored) {
      return { presets: normalizePresetStore(stored), version: PRESET_STORE_VERSION };
    }, function () {
      return { presets: [], version: PRESET_STORE_VERSION };
    });
  }], "外观预设读取桥");
  if (readHandle && typeof readHandle.dispose === "function") bridgeHandles.push(readHandle);

  const writeHandle = safeCall(ctx, "registerCommand", ["huawei.preset-write", function (args) {
    const presets = normalizePresets(object(args) ? args.presets : null);
    const payload = { version: PRESET_STORE_VERSION, items: presets };
    if (!ctx || !object(ctx.io) || !hasMethod(ctx.io, "writeValue"))
      return Promise.resolve({ ok: false, presets: presets, version: PRESET_STORE_VERSION, error: "storage-unavailable" });
    let op = null;
    try { op = ctx.io.writeValue(PRESET_STORE_KEY, payload); } catch (error) { op = null; }
    return operationOutcome(op).then(function (outcome) {
      return {
        ok: !!(outcome && outcome.ok),
        presets: presets,
        version: PRESET_STORE_VERSION,
        error: outcome && outcome.error ? outcome.error : ""
      };
    }, function () {
      return { ok: false, presets: presets, version: PRESET_STORE_VERSION, error: "" };
    });
  }], "外观预设写入桥");
  if (writeHandle && typeof writeHandle.dispose === "function") bridgeHandles.push(writeHandle);
}

// ── 1.2.3 · 生态融合：宿主联动偏好与运行时租约 ──
function normalizeLinkPrefs(raw) {
  const out = Object.assign({}, HOST_LINK_DEFAULTS);
  if (object(raw)) {
    for (const key of Object.keys(HOST_LINK_DEFAULTS)) {
      if (typeof raw[key] === "boolean") out[key] = raw[key];
    }
  }
  return out;
}

function permissionGranted(ctx, capability) {
  if (!ctx || !object(ctx.permissions) || !hasMethod(ctx.permissions, "granted")) return true;
  try { return ctx.permissions.granted(capability) !== false; } catch (error) { return false; }
}

function linkCoverApi(ctx) {
  if (!ctx) return null;
  return ctx.cover || (ctx.ui && ctx.ui.cover) || null;
}

function linkSupport(ctx) {
  const coverApi = linkCoverApi(ctx);
  const ui = ctx && ctx.ui ? ctx.ui : null;
  return {
    cover: !!(coverApi && hasMethod(coverApi, "setFallback")),
    appIcons: !!(ctx && ctx.appIcons && hasMethod(ctx.appIcons, "set")),
    appearance: !!(ctx && ctx.appearance && hasMethod(ctx.appearance, "setOverride")),
    navigation: !!(ui && ui.navigation && hasMethod(ui.navigation, "navigate"))
  };
}

function hostGlassThemeActive(ctx) {
  const appearance = ctx && ctx.appearance ? ctx.appearance : null;
  if (!appearance) return false;
  let snap = null;
  try { snap = appearance.snapshot || null; } catch (error) { snap = null; }
  if (!object(snap)) return false;
  // 0.1.17：插件主题以外观覆盖方式生效时 selectedTheme 仍是 Echo / 纯色，
  // 真实生效标识存放在 extensionTheme（设置页同源字段）；两处都检查，
  // 避免浮层材质联动在插件主题已生效时误报「待生效」。
  const selected = String(snap.selectedTheme == null ? "" : snap.selectedTheme);
  const extTheme = String(snap.extensionTheme == null ? "" : snap.extensionTheme);
  const extSkin = String(snap.extensionSkin == null ? "" : snap.extensionSkin);
  return (selected + " " + extTheme + " " + extSkin).indexOf(THEME_ID) >= 0;
}

function syncCoverFallback(ctx) {
  if (!ctx || activeCtx !== ctx) return Promise.resolve();
  const api = linkCoverApi(ctx);
  const want = linkPrefs.coverFallback === true && permissionGranted(ctx, "cover") && hasMethod(api, "setFallback");
  if (!want) {
    if (coverFallbackLease && typeof coverFallbackLease.dispose === "function") {
      try { coverFallbackLease.dispose(); } catch (error) {}
    }
    coverFallbackLease = null;
    if (hasMethod(api, "invalidate")) { try { api.invalidate(); } catch (error) {} }
    return Promise.resolve();
  }
  if (coverFallbackLease && coverFallbackLease.active === false) {
    try { if (typeof coverFallbackLease.dispose === "function") coverFallbackLease.dispose(); } catch (error) {}
    coverFallbackLease = null;
  }
  if (coverFallbackLease || coverFallbackPending) return Promise.resolve();
  coverFallbackPending = true;
  let op = null;
  try {
    op = api.setFallback("huawei.music-cover", function (context) {
      try {
        // 统一华为红，仅宿主缺封面/加载失败时由宿主调用；正常封面不受影响。
        return api.createThemedIconCoverUrl("music", "#f04438");
      } catch (error) { return ""; }
    }, 20);
  } catch (error) { op = null; }
  if (!op) { coverFallbackPending = false; return Promise.resolve(); }
  return operationResult(op).then(function (lease) {
    coverFallbackPending = false;
    if (activeCtx !== ctx || linkPrefs.coverFallback !== true || !permissionGranted(ctx, "cover")) {
      if (lease && typeof lease.dispose === "function") { try { lease.dispose(); } catch (error) {} }
      return;
    }
    if (lease) coverFallbackLease = lease;
  });
}

function syncAppIcons(ctx) {
  if (!ctx || activeCtx !== ctx) return Promise.resolve();
  const api = ctx.appIcons;
  const want = linkPrefs.appIcon === true && permissionGranted(ctx, "appIcons") && hasMethod(api, "set");
  if (!want) {
    if (appIconLease && typeof appIconLease.dispose === "function") {
      try { appIconLease.dispose(); } catch (error) {}
    }
    appIconLease = null;
    return Promise.resolve();
  }
  if (appIconLease || appIconPending) return Promise.resolve();
  appIconPending = true;
  let op = null;
  try {
    op = api.set("huawei.brand-icon", {
      window: "assets/app-icon.png",
      tray: "assets/tray-icon.png"
    }, 30);
  } catch (error) { op = null; }
  if (!op) { appIconPending = false; return Promise.resolve(); }
  return operationResult(op).then(function (lease) {
    appIconPending = false;
    if (activeCtx !== ctx || linkPrefs.appIcon !== true || !permissionGranted(ctx, "appIcons")) {
      if (lease && typeof lease.dispose === "function") { try { lease.dispose(); } catch (error) {} }
      return;
    }
    if (lease) appIconLease = lease;
  });
}

function syncHostGlass(ctx) {
  if (!ctx || activeCtx !== ctx) return Promise.resolve();
  const api = ctx.appearance;
  const want = linkPrefs.hostGlassLink === true && permissionGranted(ctx, "appearance") &&
    hasMethod(api, "setOverride") && hostGlassThemeActive(ctx);
  if (!want) {
    if (hostGlassLease && typeof hostGlassLease.dispose === "function") {
      try { hostGlassLease.dispose(); } catch (error) {}
    }
    hostGlassLease = null;
    return Promise.resolve();
  }
  // 租约被宿主回收/暂停（如重新加载主题）后 active 会变 false，必须释放旧租约再重建，
  // 否则会一直守着失效句柄，状态栏停留在「待生效」。
  if (hostGlassLease && hostGlassLease.active === false) {
    try { if (typeof hostGlassLease.dispose === "function") hostGlassLease.dispose(); } catch (error) {}
    hostGlassLease = null;
  }
  if (hostGlassLease || hostGlassPending) return Promise.resolve();
  hostGlassPending = true;
  // 0.1.17：浮层「开不开玻璃」由主题标准项 floatingFrosted 决定（用户可见的开关），
  // 这里只调玻璃参数（模糊半径、填充透明度、浮层底色），不再硬写 floatingFrosted，
  // 否则用户关掉弹出层毛玻璃后会被联动强行覆盖回开启状态。
  let op = null;
  try {
    op = api.setOverride("huawei.link-glass", {
      dark: {
        material: { blurSigma: 42, backdropFillOpacity: 0.68 },
        surface: { floating: 0.84, dialog: 0.94 },
        pageTransition: { enabled: true, durationMs: 180, mode: "out-in", easing: [0.22, 1, 0.36, 1], enterOpacity: 0, enterY: 4, leaveOpacity: 0, leaveY: -4 }
      },
      light: {
        material: { blurSigma: 42, backdropFillOpacity: 0.76 },
        surface: { floating: 0.9, dialog: 0.96 },
        pageTransition: { enabled: true, durationMs: 180, mode: "out-in", easing: [0.22, 1, 0.36, 1], enterOpacity: 0, enterY: 4, leaveOpacity: 0, leaveY: -4 }
      }
    }, 12);
  } catch (error) {
    op = null;
    linkMessage = "浮层材质联动调用失败：" + (error && error.message ? error.message : error);
  }
  if (!op) { hostGlassPending = false; return Promise.resolve(); }
  return operationOutcome(op).then(function (outcome) {
    hostGlassPending = false;
    const lease = outcome && outcome.ok ? outcome.result : null;
    const still = activeCtx === ctx && linkPrefs.hostGlassLink === true &&
      permissionGranted(ctx, "appearance") && hostGlassThemeActive(ctx);
    if (!still) {
      if (lease && typeof lease.dispose === "function") { try { lease.dispose(); } catch (error) {} }
      return;
    }
    if (lease) {
      hostGlassLease = lease;
      linkMessage = "";
    } else {
      const detail = outcome && outcome.error ? String(outcome.error) :
        ("state=" + (outcome ? outcome.state : "?") + " result=" + (outcome && outcome.result == null ? "null" : typeof outcome.result));
      linkMessage = "浮层材质联动未生效：" + detail;
      console.warn("[huawei-music] 浮层材质联动未生效：", detail);
    }
  });
}

function syncNativeSurface(ctx) {
  if (!ctx || activeCtx !== ctx) return;
  const ui = ctx.ui;
  const want = hostGlassThemeActive(ctx) && hasApi(ui) && hasMethod(ui, "registerSurface");
  if (!want) {
    if (nativeSurfaceLease && typeof nativeSurfaceLease.dispose === "function") {
      try { nativeSurfaceLease.dispose(); } catch (error) {}
    }
    nativeSurfaceLease = null;
    return;
  }
  if (nativeSurfaceLease) return;
  const target = "lyrics.aboveControls";
  // 宿主原生歌词页（未选我们的自绘播放页时）底部控制区上方的过渡层：
  // 只加一条与底栏同色系的渐隐，不加红晕、不加玻璃框，避免遮住歌词。
  const lease = safeCall(ui, "registerSurface", [
    "huawei.native-lyrics-fade", target, "qml/NativeLyricsFade.qml"
  ], "原生歌词控制区表面");
  if (lease) nativeSurfaceLease = lease;
}

function applyLinkEffects(ctx) {
  if (!ctx || activeCtx !== ctx) return Promise.resolve();
  syncNativeSurface(ctx);
  return Promise.all([
    syncCoverFallback(ctx),
    syncAppIcons(ctx),
    syncHostGlass(ctx)
  ]);
}

function registerHostGlassWatcher(ctx) {
  const app = ctx && ctx.appearance ? ctx.appearance : null;
  if (!app || !app.changed || typeof app.changed.connect !== "function") return;
  const onChange = function () {
    if (activeCtx !== ctx) return;
    syncHostGlass(ctx);
    syncNativeSurface(ctx);
  };
  try {
    app.changed.connect(onChange);
    hostGlassThemeConn = function () {
      try { app.changed.disconnect(onChange); } catch (error) {}
    };
  } catch (error) { hostGlassThemeConn = null; }
}

function linkStatus() {
  const ctx = activeCtx;
  const support = linkSupport(ctx);
  return {
    loaded: linkLoaded,
    prefs: Object.assign({}, linkPrefs),
    active: {
      coverFallback: !!(coverFallbackLease && coverFallbackLease.active !== false),
      appIcon: !!(appIconLease && appIconLease.active !== false),
      hostGlass: !!(hostGlassLease && hostGlassLease.active !== false)
    },
    themeActive: hostGlassThemeActive(ctx),
    support: support,
    granted: {
      cover: permissionGranted(ctx, "cover"),
      appIcons: permissionGranted(ctx, "appIcons"),
      appearance: permissionGranted(ctx, "appearance")
    },
    message: linkMessage
  };
}

function saveLinkPrefs(ctx) {
  if (!ctx || !object(ctx.io)) return;
  safeCall(ctx.io, "writeValue", ["link.prefs", linkPrefs], "保存宿主联动偏好");
}

function loadLinkPrefs(ctx) {
  linkLoadPromise = new Promise(function (resolve) {
    if (!ctx || !object(ctx.io) || !hasMethod(ctx.io, "readValue")) {
      linkLoaded = true;
      applyLinkEffects(ctx).then(resolve, resolve);
      return;
    }
    let op = null;
    try { op = ctx.io.readValue("link.prefs"); } catch (error) { op = null; }
    operationResult(op).then(function (stored) {
      if (activeCtx !== ctx) { resolve(); return; }
      linkPrefs = normalizeLinkPrefs(stored);
      linkLoaded = true;
      applyLinkEffects(ctx).then(resolve, resolve);
    }, function () {
      if (activeCtx === ctx) {
        linkPrefs = normalizeLinkPrefs(null);
        linkLoaded = true;
        applyLinkEffects(ctx).then(resolve, resolve);
      } else resolve();
    });
  });
}

function registerLinkCommands(ctx) {
  if (!hasMethod(ctx, "registerCommand")) return;
  const readCmd = safeCall(ctx, "registerCommand", ["huawei.link-read", function () {
    return linkStatus();
  }], "宿主联动读取桥");
  if (readCmd && typeof readCmd.dispose === "function") bridgeHandles.push(readCmd);

  const patchCmd = safeCall(ctx, "registerCommand", ["huawei.link-patch", function (args) {
    const part = object(args) && object(args.part) ? args.part : {};
    const clean = {};
    for (const key of Object.keys(HOST_LINK_DEFAULTS)) {
      if (typeof part[key] === "boolean") clean[key] = part[key];
    }
    if (Object.keys(clean).length === 0) return linkStatus();
    return linkLoadPromise.then(function () {
      if (activeCtx !== ctx) return linkStatus();
      linkPrefs = Object.assign({}, linkPrefs, clean);
      saveLinkPrefs(ctx);
      const support = linkSupport(ctx);
      let message = "";
      if (clean.coverFallback === true && !permissionGranted(ctx, "cover"))
        message = "未获得「封面兜底」授权：请在插件管理 → 插件授权中允许。";
      else if (clean.coverFallback === true && !support.cover)
        message = "当前宿主版本还不支持封面兜底接口。";
      else if (clean.appIcon === true && !permissionGranted(ctx, "appIcons"))
        message = "未获得「应用图标」授权：请在插件管理 → 插件授权中允许。";
      else if (clean.appIcon === true && !support.appIcons)
        message = "当前宿主版本还不支持自定义应用图标。";
      else if (clean.hostGlassLink === true && !permissionGranted(ctx, "appearance"))
        message = "未获得「浮层材质」授权：请在插件管理 → 插件授权中允许。";
      else if (clean.hostGlassLink === true && !support.appearance)
        message = "当前宿主版本还不支持临时浮层材质覆盖。";
      linkMessage = message;
      return applyLinkEffects(ctx).then(function () { return linkStatus(); });
    });
  }], "宿主联动修改桥");
  if (patchCmd && typeof patchCmd.dispose === "function") bridgeHandles.push(patchCmd);

  const resetCmd = safeCall(ctx, "registerCommand", ["huawei.link-reset", function () {
    return linkLoadPromise.then(function () {
      if (activeCtx !== ctx) return linkStatus();
      linkPrefs = Object.assign({}, HOST_LINK_DEFAULTS);
      linkMessage = "";
      saveLinkPrefs(ctx);
      return applyLinkEffects(ctx).then(function () { return linkStatus(); });
    });
  }], "宿主联动复位桥");
  if (resetCmd && typeof resetCmd.dispose === "function") bridgeHandles.push(resetCmd);
}

// 插件页设置入口：外观中心唯一入口（不再注册侧栏独立页面）。
function registerPages(ctx) {
  if (!object(ctx.ui)) return;
  // 插件管理页的「设置」齿轮只在注册了 settingsComponent 后启用；
  // 这里指向嵌入模式的华为外观中心。
  if (hasMethod(ctx.ui, "registerSettings")) {
    const settingsConfig = safeCall(ctx.ui, "registerSettings", ["qml/AppearanceCenterSettings.qml"], "注册插件设置弹窗");
    if (settingsConfig && typeof settingsConfig.dispose === "function") bridgeHandles.push(settingsConfig);
  }
}

// 首次授权合并：宿主会把同一插件在同一轮事件处理里并发发起的授权请求
// 合并成一张清单，用户点一次「允许」即可同时授予页面导航、宿主设置与生态联动权限。
// 已授权的项跳过；单独缺失时仍会各自弹出，不影响功能降级。
// 1.2.3：桌面悬浮歌词条已移除，「独立窗口」不再出现在授权清单中；
// 液态玻璃背景已从播放页与 manifest 能力中整体移除，不再申请 backdropRead 背景纹理权限。
function registerHostPermissions(ctx) {
  const permissions = ctx.permissions;
  if (!hasApi(permissions)) return;
  if (!hasMethod(permissions, "request")) return;
  const requests = [
    ["navigation", "从播放页打开歌曲、歌手与专辑详情", null],
    ["hostSettings", "同步宿主歌词位置、隐藏已播放、浮窗材质与音量动效等宿主设置", null],
    // 1.2.3 · 生态融合：同轮并发汇总，仍只弹一张「插件授权」清单。
    ["cover", "在宿主缺少封面时显示华为红主题音乐占位图标", function () { syncCoverFallback(activeCtx); }],
    ["appearance", "在华为主题生效时联动宿主浮层材质（可随时关闭恢复）", function () { syncHostGlass(activeCtx); }],
    ["appIcons", "可选将宿主窗口与托盘图标替换为插件图标（默认关闭，可恢复）", function () { syncAppIcons(activeCtx); }]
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
  const parts = hasApi(ui) ? ui.parts : null;
  const registerFallback = function () {
    if (!hasMethod(styles, "registerRule")) return;
    for (const rule of UI_STYLE_RULES) {
      const handle = safeCall(styles, "registerRule", [rule.id, rule.selector, rule.values, rule.priority], "样式规则 " + rule.id);
      if (handle && typeof handle.dispose === "function") styleHandles.push(handle);
    }
  };
  // 1.2.3：优先用 ui.transactions 的成组提交，把整批华为圆角规则一次原子发布；
  // 准备失败时保留旧修订，这里再退回逐条 registerRule，保证旧宿主与拒绝场景仍生效。
  if (hasMethod(parts, "applyBatch")) {
    const entries = UI_STYLE_RULES.map(function (rule) {
      return { id: rule.id, selector: rule.selector, style: rule.values };
    });
    const batch = safeCall(parts, "applyBatch", ["huawei.surface-styles", entries], "原生界面成组样式");
    if (batch) {
      const fallback = function () {
        if (styleBatch !== batch) return;
        try { if (typeof batch.dispose === "function") batch.dispose(); } catch (error) {}
        styleBatch = null;
        registerFallback();
      };
      styleBatch = batch;
      if (batch.state === "failed" || (batch.active === false && batch.state !== "preparing")) {
        fallback();
        return;
      }
      if (batch.rejected && typeof batch.rejected.connect === "function") {
        try { batch.rejected.connect(function () { if (batch.active !== true) fallback(); }); } catch (error) {}
      }
      return;
    }
  }
  registerFallback();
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

function disposeHandle(handle) {
  if (!handle || typeof handle.dispose !== "function") return;
  try { handle.dispose(); } catch (error) {
    console.warn("[huawei-music] 释放句柄失败：", error && error.message ? error.message : error);
  }
}

// 0.1.17 · 主题标准设置项的回退：宿主不认 settingsSections（旧宿主）或校验拒绝时，
// 剥掉标准项按旧协议再注册一次，保证主题本身不会因为新字段整块消失。
const STANDARD_THEME_KEYS = ["colorMode", "backgroundShade", "windowFrosted", "floatingFrosted", "transparency"];

function registerThemeSafely(appearance) {
  const first = safeCall(appearance, "registerTheme", [THEME_DEFINITION], "主题注册");
  if (first) return first;
  if (!hasMethod(appearance, "registerTheme") || !THEME_DEFINITION.settingsSections) return null;
  const legacy = Object.assign({}, THEME_DEFINITION);
  delete legacy.settingsSections;
  const defaults = Object.assign({}, themeDefaults);
  for (const key of STANDARD_THEME_KEYS) delete defaults[key];
  legacy.defaults = defaults;
  const retry = safeCall(appearance, "registerTheme", [legacy], "主题注册（标准设置项回退）");
  if (retry) console.info("[huawei-music] 宿主未接受主题标准设置项，已按旧协议注册主题。");
  return retry;
}

function activate(ctx) {
  // 宿主热重载或异常重入时先释放上一轮句柄，避免主题/皮肤与命令句柄叠加。
  if (activeCtx || themeLease || skinLease || bridgeHandles.length > 0) deactivate();
  const appearance = (object(ctx) && (ctx.theme || ctx.appearance)) || null;
  const appearanceApi = (object(ctx) && ctx.appearance) || null;
  const ui = (object(ctx) && ctx.ui) || null;
  const lyricsPage = hasApi(ui) ? ui.lyricsPage || null : null;

  activeCtx = ctx;
  registerHostPermissions(ctx);
  registerHostGlassWatcher(ctx);
  registerLinkCommands(ctx);
  loadLinkPrefs(ctx);

  // TODO(plugin-api): 当宿主后续开放主题注册句柄时，此分支会自动恢复；当前缺失仅跳过主题，不阻断插件激活。
  // 0.1.17：先按带标准设置项的定义注册，失败再退回旧协议（见 registerThemeSafely）。
  themeLease = registerThemeSafely(appearance);

  // 主题注册成功之后再做样式规则，避免样式规则异常反过来影响主题进入主题中心。
  applyUiStyleRules(ui);
  applyMiniAmbient(ui);
  syncNativeSurface(ctx);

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

  // 1.2.3：外观中心的读写桥。
  if (hasMethod(ctx, "registerCommand")) {
    // 1.2.3 · 外观中心读写桥。
    const cfgReadCmd = safeCall(ctx, "registerCommand", ["huawei.config-read", function () {
      return configSnapshot();
    }], "外观中心读取桥");
    if (cfgReadCmd && typeof cfgReadCmd.dispose === "function") bridgeHandles.push(cfgReadCmd);
    const cfgPatchCmd = safeCall(ctx, "registerCommand", ["huawei.config-patch", function (args) {
      const scope = object(args) && args.scope === "theme" ? "theme" : "skin";
      const part = cleanPatchPart(object(args) ? args.part : null);
      const lease = scope === "theme" ? themeLease : skinLease;
      const conf = lease && lease.configuration ? lease.configuration : null;
      if (!conf || typeof conf.patch !== "function" || Object.keys(part).length === 0)
        return { ok: false, snapshot: configSnapshot(), error: "unavailable" };
      // 宿主的 configuration.patch 是异步落盘：受理后 values 要等 changed 才更新，
      // 因此这里只回「是否受理」，旧快照仅供参考；页面轮询 config-read 确认落盘后再定稿。
      let accepted = false;
      try { accepted = conf.patch(part) === true; } catch (error) { accepted = false; }
      return {
        ok: accepted,
        snapshot: configSnapshot(),
        error: accepted ? "" : String(conf.errorMessage || "")
      };
    }], "外观中心修改桥");
    if (cfgPatchCmd && typeof cfgPatchCmd.dispose === "function") bridgeHandles.push(cfgPatchCmd);
  }
  registerPresetCommands(ctx);
  registerPages(ctx);
  registerLyricEffect(ctx);
}

function deactivate() {
  if (hostGlassThemeConn) hostGlassThemeConn();
  hostGlassThemeConn = null;
  disposeHandle(coverFallbackLease);
  coverFallbackLease = null;
  coverFallbackPending = false;
  disposeHandle(appIconLease);
  appIconLease = null;
  appIconPending = false;
  disposeHandle(hostGlassLease);
  hostGlassLease = null;
  hostGlassPending = false;
  linkLoaded = false;
  linkMessage = "";
  linkPrefs = Object.assign({}, HOST_LINK_DEFAULTS);
  linkLoadPromise = Promise.resolve();
  activeCtx = null;
  disposeHandle(themeLease);
  disposeHandle(skinLease);
  for (const handle of styleHandles) disposeHandle(handle);
  styleHandles = [];
  disposeHandle(styleBatch);
  styleBatch = null;
  disposeHandle(nativeSurfaceLease);
  nativeSurfaceLease = null;
  disposeHandle(miniAmbientLease);
  miniAmbientLease = null;
  for (const handle of bridgeHandles) disposeHandle(handle);
  bridgeHandles = [];
  themeLease = null;
  skinLease = null;
}

export { activate, deactivate };
