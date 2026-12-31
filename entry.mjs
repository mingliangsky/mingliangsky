// 华为音乐：独立的原生主题与播放页实现。
// 设计原则：宿主当前未开放的注册/控制接口只跳过对应功能，不让插件整体激活失败；
// 待宿主后续开放对应 API 后，在下方预留的注册分支中补回即可。

const THEME_ID = "huawei-music";
const SKIN_ID = "huawei-music-player";
const PLUGIN_VERSION = "1.2.5";
// 主激活上下文（剪贴板桥等共用），在 activate 时赋值。
let activeCtx = null;

// 1.2.3 · 生态融合：宿主联动偏好与运行期租约（封面兜底、浮层材质）。
// 1.2.5 大改版：按用户拍板移除「替换宿主窗口与托盘图标」模块与 appIcons 权限。
const HOST_LINK_DEFAULTS = {
  coverFallback: true,
  // 1.2.5：宿主 0.1.18 修复卸载闪退后恢复浮层材质联动，出厂默认仍关闭（见 hostGlassGate）。
  hostGlassLink: false
};
let linkPrefs = Object.assign({}, HOST_LINK_DEFAULTS);
let linkLoaded = false;
let linkMessage = "";
let coverFallbackLease = null;
let coverFallbackPending = false;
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
  // colorMode: inherit（跟随软件设置，默认，宿主「深浅色模式」可调）/ default（主题默认深色）/ system / light / dark
  colorMode: "inherit",
  backgroundShade: 0,
  windowFrosted: false,
  floatingFrosted: false,
  // 窗口毛玻璃只有在透明度 > 0 时才看得到桌面透出，所以透明度也交给主题保存，
  // 否则用户在宿主外观设置里看到「提高透明度可看到窗口后方的模糊效果」却无从调整。
  transparency: 0
};
// 批次 3（B）：宿主 0.1.17 主题设置继承特性。这是 requires.features 声明与 ctx.supports 探测项，不是权限，
// 不会触发额外授权弹窗。extends 只取 echo（不取 solid，避免向配色注入 seedColor 覆盖华为红）。
const SETTINGS_INHERITANCE_FEATURE = "appearance.settingsInheritance";

// 传给宿主的主题默认值：4 个普通标准项（遮罩/透明度/窗口与弹出层毛玻璃）从 Echo schema.defaults 继承，
// 与 themeDefaults 中对应值（0 / 0 / false / false）完全一致；插件自有项与 colorMode 显式给出。
// 注意 colorMode 不能省：本主题 defaultMode 为 dark，宿主会把 schema 默认推成 "default"（主题默认深色），
// 必须保留 "inherit" 才能维持「跟随软件设置、不接管宿主深浅色」的既定行为。
function themeHostDefaults() {
  const d = Object.assign({}, themeDefaults);
  delete d.backgroundShade;
  delete d.windowFrosted;
  delete d.floatingFrosted;
  delete d.transparency;
  return d;
}
const COLOR_MODES = ["inherit", "default", "system", "light", "dark"];
const PERFORMANCE_MODES = ["auto", "smooth", "saver"];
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
  // 1.2.3：专辑墙已整体移除；封面倾斜保留。1.2.5 起播放页封面沉浸背景固定开启，不再暴露 matteTint 设置。
  coverTilt: true,
  // 实验版与正式版共用的封面副色开关：默认关闭，旧配置缺省时也按关闭处理。
  coverAccentOn: false,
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
  return (value.redGlow === undefined || range(value.redGlow, 0, 100)) &&
    (value.brand === undefined || bool(value.brand)) &&
    (value.colorMode === undefined || COLOR_MODES.includes(value.colorMode)) &&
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
  for (const key of ["glass", "ambient", "coverBlur", "wheel", "coverTilt", "coverAccentOn"])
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
  if (value.performanceMode !== undefined && !PERFORMANCE_MODES.includes(value.performanceMode))
    errors.push("performanceMode 必须是 auto、smooth 或 saver");
  return errors.length ? { errors } : true;
}

function colors(dark) {
  // 1.2.5 · 对齐鸿蒙 7 底色层级：浅色页面 #F1F3F5 + 卡片 #FFFFFF；深色页面 #000000 + 卡片 #191A1C，
  // 强调红改用系统警示红 #E84026，次级文字与描边全部换成中性灰，不再偏暖紫。
  return dark ? {
    shell: "#000000", sidebar: "#0d0e0f", main: "#000000", card: "#191a1c",
    elevated: "#202224", player: "#111213", text: "#e6e6e6",
    secondaryText: "#999999", border: "#2b2c2e", accent: "#e84026"
  } : {
    shell: "#e6e8eb", sidebar: "#eef0f2", main: "#f1f3f5", card: "#ffffff",
    elevated: "#e5e7ea", player: "#ffffff", text: "#1a1a1c",
    secondaryText: "#66696c", border: "#d1d3d6", accent: "#e84026"
  };
}
// 迷你播放器不替换组件、不改图标：直接沿用宿主原生迷你窗（全部原生能力与图标），
// 只通过主题的 mini 调色板把底色、文字层级与强调色换成华为这一套。
function mini(dark) {
  return dark ? {
    background: "#141517", text: "#e6e6e6", secondaryText: "#999999",
    card: "#202224", border: "#2e3033", accent: "#e84026", accentText: "#ffffff"
  } : {
    background: "#ffffff", text: "#1a1a1c", secondaryText: "#66696c",
    card: "#f7f8fa", border: "#e0e2e5", accent: "#e84026", accentText: "#ffffff"
  };
}
function variant(dark) {
  return {
    palette: colors(dark),
    background: { kind: "gradient", angle: 180, stops: dark ? [
      { position: 0, color: "#08090a" }, { position: 0.52, color: "#030303" }, { position: 1, color: "#000000" }
    ] : [
      { position: 0, color: "#f8f9fa" }, { position: 0.52, color: "#f1f3f5" }, { position: 1, color: "#e9ecef" }
    ] },
    accentGradient: { height: 100, opacity: 0.62, angle: 180, stops: [
      { position: 0, color: dark ? "#12e84026" : "#16e84026" },
      { position: 1, color: "#00000000" }
    ] },
    material: { blurSigma: 38, backdropFillOpacity: dark ? 0.66 : 0.72 },
    surface: { floating: dark ? 0.8 : 0.86, dialog: 0.95 },
    // 浮层调色板：宿主原生迷你窗展开歌词时，歌词区的 MiniLyricBackdrop 用 Theme.floating.elevated
    // （快照里的 floating.background）做 84–95% 的底色；1.2.5 改为鸿蒙 7 中性深灰 / 浅色纯白，
    // 与迷你氛围底同色系，避免歌词区与顶栏出现明暗断层。
    floating: dark ? {
      background: "#191a1c", text: "#e6e6e6", secondaryText: "#999999",
      card: "#202224", border: "#2e3033", accent: "#e84026", accentText: "#ffffff"
    } : {
      background: "#fbfcfd", text: "#1a1a1c", secondaryText: "#66696c",
      card: "#ffffff", border: "#d1d3d6", accent: "#e84026", accentText: "#ffffff"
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
  // 批次 3（B）：声明继承宿主 Echo 预设默认行为（extendsTheme = "echo"，保持 type "default" 静态分组不变）。
  extends: "echo",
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
  // 批次 3：显式保留这 5 个 settingsSections（不引入 Echo 的 accent/atmosphere/panelOpacity，
  // 避免宿主氛围层或面板不透明度覆盖华为视觉）；initial/重置值经 themeHostDefaults 从 Echo schema 继承。
  settingsOrder: "hostFirst",
  settingsSections: ["colorMode", "backgroundShade", "transparency", "windowFrost", "floatingFrost"],
  defaults: themeHostDefaults(),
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

function cleanPatchPart(part, scope) {
  const clean = {};
  if (!object(part)) return clean;
  // 每笔写入只接受当前作用域声明的设置键：旧版 matteTint / glass 等已移除字段
  // 不会从界面被重新写回，也避免未知键把宿主整笔配置校验打回。
  const allowed = scope === "theme" ? themeDefaults : skinDefaults;
  for (const key of Object.keys(part)) {
    if (!Object.prototype.hasOwnProperty.call(allowed, key)) continue;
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
    colorMode: COLOR_MODES.includes(t.colorMode) ? t.colorMode : "inherit",
    backgroundShade: range(t.backgroundShade, 0, 85) ? Math.round(t.backgroundShade) : 0,
    transparency: range(t.transparency, 0, 100) ? Math.round(t.transparency) : 0,
    windowFrosted: bool(t.windowFrosted) ? t.windowFrosted : false,
    floatingFrosted: bool(t.floatingFrosted) ? t.floatingFrosted : false
  };
  const skin = {
    coverTilt: bool(s.coverTilt) ? s.coverTilt : true,
    coverAccentOn: bool(s.coverAccentOn) ? s.coverAccentOn : false,
    wheel: bool(s.wheel) ? s.wheel : true,
    lyricScale: range(s.lyricScale, 80, 150) ? Math.round(s.lyricScale) : 120,
    lyricGap: range(s.lyricGap, 40, 200) ? Math.round(s.lyricGap) : 130,
    lyricWeight: range(s.lyricWeight, 300, 700) ? Math.round(s.lyricWeight) : 500,
    lyricLetterSpacing: range(s.lyricLetterSpacing, -1, 3) ? Math.round(Number(s.lyricLetterSpacing) * 100) / 100 : 0,
    uiFontFamily: typeof s.uiFontFamily === "string" ? s.uiFontFamily.trim().slice(0, 64) : "",
    lyricSecondaryColor: typeof s.lyricSecondaryColor === "string" ? s.lyricSecondaryColor.trim().slice(0, 64) : "",
    lyricSecondaryUseCover: bool(s.lyricSecondaryUseCover) ? s.lyricSecondaryUseCover : false,
    performanceMode: PERFORMANCE_MODES.includes(s.performanceMode) ? s.performanceMode : "auto"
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

// 宿主 0.1.18（commit bd26c52）已修复 EchoPluginAppearance::setOverride 在
// permissions.revoked 回调里捕获裸 this 的卸载闪退（Issue #98）：revoked 回调
// 改为按值捕获 installationId，不再访问已销毁的 EchoPluginContext。
// 因此恢复浮层材质联动，安全闸只保留「宿主是否开放 setOverride 接口」。
// 出厂仍是关闭：用户在「宿主联动」里手动打开，授权仍并入同一张清单。
const HOST_GLASS_LINK_SAFE = true;
const HOST_GLASS_LINK_DISABLED_REASON = "当前宿主版本的浮层材质接口存在卸载闪退缺陷，已暂停浮层材质联动（等待宿主修复）。";

function hostGlassApiReady(ctx) {
  return !!(ctx && ctx.appearance && hasMethod(ctx.appearance, "setOverride"));
}

// 浮层材质安全闸：接口在不在 + 安全门（0.1.18 起已放行；保留门位以便再遇宿主缺陷时一键关闸）。
function hostGlassGate(ctx) {
  if (!hostGlassApiReady(ctx))
    return { ok: false, reason: "当前宿主未开放临时浮层材质覆盖。" };
  if (!HOST_GLASS_LINK_SAFE)
    return { ok: false, reason: HOST_GLASS_LINK_DISABLED_REASON };
  return { ok: true, reason: "" };
}

function linkSupport(ctx) {
  const coverApi = linkCoverApi(ctx);
  const ui = ctx && ctx.ui ? ctx.ui : null;
  return {
    cover: !!(coverApi && hasMethod(coverApi, "setFallback")),
    appearance: hostGlassGate(ctx).ok,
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
        return api.createThemedIconCoverUrl("music", "#e84026");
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

function syncHostGlass(ctx) {
  if (!ctx || activeCtx !== ctx) return Promise.resolve();
  const api = ctx.appearance;
  const want = hostGlassGate(ctx).ok && linkPrefs.hostGlassLink === true &&
    permissionGranted(ctx, "appearance") && hostGlassThemeActive(ctx);
  if (!want) {
    if (hostGlassLease && typeof hostGlassLease.dispose === "function") {
      try { hostGlassLease.dispose(); } catch (error) {}
    }
    hostGlassLease = null;
    if (!hostGlassGate(ctx).ok && linkPrefs.hostGlassLink === true) {
      linkMessage = hostGlassGate(ctx).reason;
    }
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
  // 底栏上方渐隐属于主题级壳层过渡，只认主题字段（不把 extensionSkin 算进来），避免跨主题串色。
  const want = hostThemeActive(ctx) && hasApi(ui) && hasMethod(ui, "registerSurface");
  if (!want) {
    if (nativeSurfaceLease && typeof nativeSurfaceLease.dispose === "function") {
      try { nativeSurfaceLease.dispose(); } catch (error) {}
    }
    nativeSurfaceLease = null;
    return;
  }
  if (nativeSurfaceLease) return;
  const target = "lyrics.aboveControls";
  // 宿主底栏 PlayerBar 上方的过渡层（lyrics.aboveControls，随 bar.lyricStyle 显示）：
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
    syncShellSurfaceStyles(ctx);
    syncThemeScopedRules(ctx);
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
      hostGlass: !!(hostGlassLease && hostGlassLease.active !== false)
    },
    themeActive: hostGlassThemeActive(ctx),
    support: support,
    // 浮层材质接口是否开放（QML 状态行与开关用）。
    hostGlassApi: hostGlassApiReady(ctx),
    granted: {
      cover: permissionGranted(ctx, "cover"),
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
      else if (clean.hostGlassLink === true && !permissionGranted(ctx, "appearance"))
        message = "未获得「浮层材质」授权：请在插件管理 → 插件授权中允许。";
      else if (clean.hostGlassLink === true && !hostGlassGate(ctx).ok)
        message = hostGlassGate(ctx).reason;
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
// 1.2.5 大改版：移除 appIcons（替换宿主窗口/托盘图标）后剩 4 条弹窗权限，仍同轮并发汇总为一张清单。
function registerHostPermissions(ctx) {
  const permissions = ctx.permissions;
  if (!hasApi(permissions)) return;
  if (!hasMethod(permissions, "request")) return;
  const requests = [
    ["navigation", "从播放页打开歌曲、歌手与专辑详情", null],
    ["hostSettings", "同步宿主歌词位置、隐藏已播放、浮窗材质与音量动效等宿主设置", null],
    ["cover", "在宿主缺少封面时显示华为红主题音乐占位图标", function () { syncCoverFallback(activeCtx); }],
    ["appearance", "在华为主题生效时联动宿主浮层材质（可随时关闭恢复）", function () { syncHostGlass(activeCtx); }]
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
let miniPanelWatch = null;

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
  // 1.2.5 · S2 补齐：0.1.18 ui.parts.changes 观察者（运行时探测 observe，旧宿主无此方法自动跳过）。
  // 宿主隐藏/重建 mini.panel 后若氛围底租约失效，在通道 added 时自动重新挂回，无需用户重进主题。
  if (!miniPanelWatch && hasMethod(parts, "observe")) {
    miniPanelWatch = safeCall(parts, "observe", [
      "huawei.mini-panel-watch",
      { role: "mini.panel", surface: "mini" },
      function (ev) {
        if (!activeCtx || !hostThemeActive(activeCtx) || !ev || ev.type !== "added") return;
        if (miniAmbientLease && miniAmbientLease.active === true) return;
        disposeHandle(miniAmbientLease);
        miniAmbientLease = null;
        const cur = hasApi(activeCtx.ui) ? activeCtx.ui : null;
        if (cur) applyMiniAmbient(cur);
      }
    ], "迷你播放器重建监听");
  }
}

// 主题级规则门控：圆角 UI_STYLE_RULES 与迷你氛围底只在华为主题（非仅皮肤）生效时下发，切到其它主题立即释放。
function hostThemeActive(ctx) {
  try {
    const snap = ctx && ctx.appearance ? ctx.appearance.snapshot : null;
    if (!object(snap)) return false;
    const t = String(snap.selectedTheme || "") + " " + String(snap.extensionTheme || "");
    return t.indexOf(THEME_ID) >= 0;
  } catch (error) { return false; }
}

function clearThemeScopedRules() {
  for (const handle of styleHandles) disposeHandle(handle);
  styleHandles = [];
  disposeHandle(styleBatch);
  styleBatch = null;
  disposeHandle(miniPanelWatch);
  miniPanelWatch = null;
  disposeHandle(miniAmbientLease);
  miniAmbientLease = null;
}

function syncThemeScopedRules(ctx) {
  const c = ctx || activeCtx;
  if (!c || activeCtx !== c || !hostThemeActive(c)) {
    clearThemeScopedRules();
    return;
  }
  const ui = hasApi(c.ui) ? c.ui : null;
  if (!ui) return;
  if (styleHandles.length === 0 && styleBatch === null) applyUiStyleRules(ui);
  if (!miniAmbientLease) applyMiniAmbient(ui);
}

let shellStyleHandles = [];
let shellStyleKey = "";

function shellSurfaceRules(dark) {
  // A1 主壳一体：只在华为主题生效时应用；侧栏与底栏统一暖色衬底，歌曲行只染悬停态。
  // 不动非悬停/当前播放行背景（Theme.selected 与原生行高亮完整保留），不改标题栏以免接缝。
  return dark ? [
    { id: "huawei.shell.sidebar", selector: { role: "shell.sidebar" }, values: { background: "#211d1b" }, priority: 60 },
    { id: "huawei.shell.playerbar", selector: { role: "shell.playerbar" }, values: { background: "#26211f" }, priority: 60 },
    { id: "huawei.songrow.hover", selector: { role: "song.row", state: { hovered: true } }, values: { background: "#302623" }, priority: 60 }
  ] : [
    { id: "huawei.shell.sidebar", selector: { role: "shell.sidebar" }, values: { background: "#f6f1ef" }, priority: 60 },
    { id: "huawei.shell.playerbar", selector: { role: "shell.playerbar" }, values: { background: "#fbf6f4" }, priority: 60 },
    { id: "huawei.songrow.hover", selector: { role: "song.row", state: { hovered: true } }, values: { background: "#f3e8e5" }, priority: 60 }
  ];
}

function clearShellSurfaceStyles() {
  for (const handle of shellStyleHandles) disposeHandle(handle);
  shellStyleHandles = [];
  shellStyleKey = "";
}

function syncShellSurfaceStyles(ctx) {
  const c = ctx || activeCtx;
  if (!c || activeCtx !== c || !hostThemeActive(c)) {
    if (shellStyleHandles.length > 0 || shellStyleKey !== "") clearShellSurfaceStyles();
    return;
  }
  let dark = true;
  try {
    const snap = c.appearance && c.appearance.snapshot ? c.appearance.snapshot : null;
    if (snap && snap.dark === false) dark = false;
  } catch (error) {}
  const nextKey = dark ? "dark" : "light";
  if (shellStyleKey === nextKey && shellStyleHandles.length > 0) return;
  clearShellSurfaceStyles();
  const styles = hasApi(c.ui) ? c.ui.styles : null;
  if (!hasMethod(styles, "registerRule")) return;
  const rules = shellSurfaceRules(dark);
  const handles = [];
  for (const rule of rules) {
    const handle = safeCall(styles, "registerRule", [rule.id, rule.selector, rule.values, rule.priority], "壳层样式 " + rule.id);
    if (!handle) {
      for (const h of handles) disposeHandle(h);
      shellStyleKey = "";
      return;
    }
    handles.push(handle);
  }
  shellStyleHandles = handles;
  shellStyleKey = nextKey;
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
// 0.1.17 本轮回访修正：不再每次激活都强接皮肤——用 ctx.io 持久化上次看到的 selectedSkin：
//   - 上次记录是华为皮肤、本次启动掉回宿主默认皮肤（cover/default/空）且华主题仍在 → 判定为宿主回退，自愈接回；
//   - 上次记录本身就是默认皮肤或用户其它皮肤 → 视为用户显式选择，本次启动不强改。
const HOST_DEFAULT_SKINS = ["", "cover", "default"];
const SKIN_WATCH_KEY = "skin.last-selection";
let skinWatchLastSkin = null;
let skinWatchLoaded = false;
let skinWatchToken = 0;
let skinWatchConn = null;

function skinWatchThemeActive(snapshot) {
  if (activeCtx) return hostThemeActive(activeCtx);
  const t = String(snapshot && snapshot.selectedTheme != null ? snapshot.selectedTheme : "") + " " +
    String(snapshot && snapshot.extensionTheme != null ? snapshot.extensionTheme : "");
  return t.indexOf(THEME_ID) >= 0;
}

function currentSkinName(appearance) {
  let snapshot = null;
  try { snapshot = appearance && appearance.snapshot ? appearance.snapshot : null; } catch (error) { snapshot = null; }
  if (!object(snapshot) || snapshot.selectedSkin == null) return "";
  return String(snapshot.selectedSkin);
}

function persistSkinWatch(ctx, skinStr) {
  skinWatchLastSkin = skinStr;
  if (!ctx || !object(ctx.io) || !hasMethod(ctx.io, "writeValue")) return;
  safeCall(ctx.io, "writeValue", [SKIN_WATCH_KEY, { lastSkin: skinStr }], "保存上次播放页皮肤选择");
}

function ensureSkinSelection(appearance) {
  if (!hasMethod(appearance, "useSkin")) return false;
  let snapshot = null;
  try { snapshot = appearance.snapshot || null; } catch (error) { snapshot = null; }
  if (!object(snapshot) || snapshot.previewing === true) return false;
  const selected = String(snapshot.selectedSkin == null ? "" : snapshot.selectedSkin);
  if (selected.indexOf(SKIN_ID) >= 0) return false;
  if (!skinWatchThemeActive(snapshot)) return false;
  if (HOST_DEFAULT_SKINS.indexOf(selected) < 0) return false;
  const applied = safeCall(appearance, "useSkin", [SKIN_ID], "播放页皮肤自愈");
  if (applied) console.info("[huawei-music] 检测到播放页皮肤从华为皮肤回退为默认，已自动接回「华为音乐播放页」。");
  return !!applied;
}

function deinitSkinWatch() {
  skinWatchToken += 1;
  skinWatchLoaded = false;
  skinWatchLastSkin = null;
  if (skinWatchConn) {
    try { skinWatchConn(); } catch (error) {}
  }
  skinWatchConn = null;
}

function initSkinWatch(ctx, appearanceApi) {
  deinitSkinWatch();
  const myToken = skinWatchToken;
  let appearance = appearanceApi;
  if (!appearance && ctx) appearance = (ctx.appearance || ctx.theme || null);
  if (!appearance) return;
  const appObj = appearance;

  // 运行期用户每次切换皮肤都如实记录（自愈写回 SKIN_ID 也照常记录，下一轮读到即「上次在用华为皮肤」）。
  if (appObj.changed && typeof appObj.changed.connect === "function") {
    const onWatch = function () {
      if (activeCtx !== ctx || myToken !== skinWatchToken) return;
      const cur = currentSkinName(appObj);
      if (skinWatchLoaded) persistSkinWatch(ctx, cur);
      else skinWatchLastSkin = cur;
    };
    try {
      appObj.changed.connect(onWatch);
      skinWatchConn = function () {
        try { appObj.changed.disconnect(onWatch); } catch (error) {}
      };
    } catch (error) { skinWatchConn = null; }
  }

  const finishInitial = function (stored) {
    if (activeCtx !== ctx || myToken !== skinWatchToken) return;
    const prevSkin = stored && typeof stored.lastSkin === "string" ? stored.lastSkin : null;
    skinWatchLoaded = true;
    let snapshot = null;
    try { snapshot = appObj.snapshot || null; } catch (error) { snapshot = null; }
    const cur = currentSkinName(appObj);
    const curIsDefault = HOST_DEFAULT_SKINS.indexOf(cur) >= 0;
    // prevSkin === null 表示从未写过记录（全新安装首次启用）：若华主题下停在默认皮肤，帮助接回一次；
    // prevSkin 含 SKIN_ID 而当前掉回默认皮肤：典型宿主覆盖安装回退，接回一次。
    const looksLikeHostRollback = prevSkin === null || prevSkin.indexOf(SKIN_ID) >= 0;
    const healed = (curIsDefault && looksLikeHostRollback && skinWatchThemeActive(snapshot))
      ? ensureSkinSelection(appObj) : false;
    if (!healed) persistSkinWatch(ctx, currentSkinName(appObj));
    else persistSkinWatch(ctx, SKIN_ID);

    // 皮肤注册异步落盘可能晚于本次检查：仅在本次确实触发了自愈且仍是默认皮肤时补检一次。
    if (healed && hasMethod(ctx, "setTimer")) {
      const healTimer = safeCall(ctx, "setTimer", ["huawei.skin-heal", 1200, false, function () {
        if (activeCtx !== ctx || myToken !== skinWatchToken || !object(appObj.snapshot)) return;
        if (HOST_DEFAULT_SKINS.indexOf(currentSkinName(appObj)) < 0) return;
        if (ensureSkinSelection(appObj)) persistSkinWatch(ctx, SKIN_ID);
      }], "皮肤自愈延迟补检");
      if (healTimer && typeof healTimer.dispose === "function") bridgeHandles.push(healTimer);
    }
  };

  if (object(ctx.io) && hasMethod(ctx.io, "readValue")) {
    let op = null;
    try { op = ctx.io.readValue(SKIN_WATCH_KEY); } catch (error) { op = null; }
    operationResult(op).then(finishInitial, function () { finishInitial(null); });
  } else {
    finishInitial(null);
  }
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

function supportsSettingsInheritance(ctx) {
  if (!ctx || typeof ctx.supports !== "function") return false;
  try { return ctx.supports(SETTINGS_INHERITANCE_FEATURE) === true; } catch (error) { return false; }
}

function buildThemeDefinition(ctx) {
  const def = Object.assign({}, THEME_DEFINITION, { defaults: themeHostDefaults() });
  // 双保险：清单 requires.features 已声明，运行期再按 ctx.supports 探测一次；不支持则不传 extends。
  if (!supportsSettingsInheritance(ctx)) delete def.extends;
  return def;
}

function registerThemeSafely(appearance, ctx) {
  const def = buildThemeDefinition(ctx);
  const first = safeCall(appearance, "registerTheme", [def], "主题注册");
  if (first) return first;
  if (!hasMethod(appearance, "registerTheme")) return null;
  // 二级回退：宿主不认 extends 但认 settingsSections 时，只剥掉继承声明保住原生标准控件。
  if (def.extends) {
    const noInherit = Object.assign({}, def);
    delete noInherit.extends;
    const mid = safeCall(appearance, "registerTheme", [noInherit], "主题注册（去继承回退）");
    if (mid) {
      console.info("[huawei-music] 宿主未接受 extends 设置继承，已退回仅标准设置项注册主题。");
      return mid;
    }
  }
  if (!THEME_DEFINITION.settingsSections) return null;
  const legacy = Object.assign({}, def);
  delete legacy.settingsSections;
  delete legacy.extends;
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
  // 批次 3：支持则带 extends "echo" 继承 + 标准设置项注册，逐级回退见 registerThemeSafely。
  themeLease = registerThemeSafely(appearance, ctx);

  // 主题注册成功之后再按当前主题门控下发样式规则与迷你氛围底，避免规则异常影响主题注册与串染其它主题。
  syncThemeScopedRules(ctx);
  syncNativeSurface(ctx);
  syncShellSurfaceStyles(ctx);

  // TODO(plugin-api): 当宿主后续开放播放页皮肤注册句柄时，此分支会自动恢复；当前缺失仅跳过皮肤，不回滚主题。
  skinLease = safeCall(lyricsPage, "registerSkin", [SKIN_DEFINITION], "播放页皮肤注册");

  // 皮肤注册成功后再按持久化记录判断是否属于宿主回退；定时器与监听全部随 deactivate 撤掉。
  if (skinLease) {
    initSkinWatch(ctx, appearanceApi);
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
      const part = cleanPatchPart(object(args) ? args.part : null, scope);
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
  deinitSkinWatch();
  if (hostGlassThemeConn) hostGlassThemeConn();
  hostGlassThemeConn = null;
  disposeHandle(coverFallbackLease);
  coverFallbackLease = null;
  coverFallbackPending = false;
  clearShellSurfaceStyles();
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
  clearThemeScopedRules();
  disposeHandle(nativeSurfaceLease);
  nativeSurfaceLease = null;
  for (const handle of bridgeHandles) disposeHandle(handle);
  bridgeHandles = [];
  themeLease = null;
  skinLease = null;
}

export { activate, deactivate };
