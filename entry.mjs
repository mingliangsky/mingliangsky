// 华为音乐：独立的原生主题与播放页实现。
// 设计原则：宿主当前未开放的注册/控制接口只跳过对应功能，不让插件整体激活失败；
// 待宿主后续开放对应 API 后，在下方预留的注册分支中补回即可。

const THEME_ID = "huawei-music";
const SKIN_ID = "huawei-music-player";
// 主激活上下文（快捷键 / 剪贴板桥共用），在 activate 时赋值。
let activeCtx = null;

// 1.2.3 · 生态融合：宿主联动偏好与运行期租约（封面兜底、应用图标、浮层材质、快捷卡片、公共命令）。
const HOST_LINK_DEFAULTS = {
  coverFallback: true,
  appIcon: false,
  hostGlassLink: false,
  footprints: true
};
let linkPrefs = Object.assign({}, HOST_LINK_DEFAULTS);
let footprintEnabled = false;
let footprintHandles = [];
let footprintGeneration = 0;
let linkLoaded = false;
let linkMessage = "";
let coverFallbackLease = null;
let coverFallbackPending = false;
let appIconLease = null;
let appIconPending = false;
let hostGlassLease = null;
let hostGlassPending = false;
let hostGlassThemeConn = null;
let shortcutCardHandles = [];
let publicCommandHandles = [];
let pendingImports = {};
let importSeq = 0;
let linkLoadPromise = Promise.resolve();
// 1.2.3 · 宿主原生界面融合：成组样式事务 / 模型菜单子菜单 / 原生表面。
let styleBatch = null;
let nativeSurfaceLease = null;

const themeDefaults = {
  redGlow: 45,
  brand: true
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
  keyboard: true,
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
  return (value.redGlow === undefined || range(value.redGlow, 0, 100)) &&
    (value.brand === undefined || bool(value.brand));
}
function validateSkin(value) {
  if (!object(value)) return { errors: ["设置必须是对象"] };
  const errors = [];
  for (const key of ["glass", "ambient", "coverBlur", "wheel", "keyboard", "coverTilt", "matteTint"])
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
    pageTransition: { enabled: true, durationMs: 180, mode: "out-in", easing: [0.22, 1, 0.36, 1], enterOpacity: 0, enterY: 4, leaveOpacity: 0, leaveY: -4 }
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

// 1.2.3 · 听歌足迹 2.0：统计播放次数、聆听时长、活跃天数/连续天数、单曲与歌手/专辑榜、最近播放，
// 并按天保留近 120 天明细（歌曲线索、时段）用于时间筛选、当日详情、档案弹层；另含目标与里程碑。
// 落在插件私有键值存储 footprint.stats（旧数据缺字段时按 0 / 空补齐，不丢已有次数）。
const FOOTPRINT_DAY_LIMIT = 120;
const FOOTPRINT_DAY_TRACK_LIMIT = 30;

function zeroArray(n) {
  const out = [];
  for (let i = 0; i < n; i++) out.push(0);
  return out;
}

function emptyFootprint() {
  return {
    totalPlays: 0, totalSeconds: 0, days: {}, secondsByDay: {}, tracks: [], artists: [], recent: [],
    hours: zeroArray(24), weekdays: zeroArray(7),
    totalTracksSeen: 0, totalArtistsSeen: 0,
    daily: {}, goals: { dailyMinutes: 30, dailyPlays: 0, weeklyPlays: 0 }, milestones: [],
    since: "", lastId: "", lastAt: 0, lastArtist: ""
  };
}
let footprint = emptyFootprint();
let footprintLoaded = false;
let footprintDirty = false;
let footprintTimer = null;
let footprintListenTimer = null;
let footprintListenAt = 0;
// 读盘完成前到达的 trackchange 先排队，读完后回放，避免清空覆盖掉这几秒的播放。
let footprintPending = [];

function footprintToday() {
  const d = new Date();
  const pad = function (n) { return n < 10 ? "0" + n : "" + n; };
  return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
}

// 相对今天往前 offset 天的自然日键（用中午 12 点做基准，避开夏令时切换的边界）。
function footprintDayKey(offset) {
  const d = new Date();
  d.setHours(12, 0, 0, 0);
  const t = new Date(d.getTime() - (Number(offset) || 0) * 86400000);
  const pad = function (n) { return n < 10 ? "0" + n : "" + n; };
  return t.getFullYear() + "-" + pad(t.getMonth() + 1) + "-" + pad(t.getDate());
}

function footprintNum(value, digits) {
  const n = Number(value);
  if (!isFinite(n) || n <= 0) return 0;
  const factor = Math.pow(10, digits || 0);
  return Math.round(n * factor) / factor;
}

function footprintParseDay(key) {
  const p = String(key || "").split("-");
  if (p.length < 3) return NaN;
  return Date.UTC(Number(p[0]), Number(p[1]) - 1, Number(p[2]));
}

function footprintNormalizeGoals(raw) {
  const src = object(raw) ? raw : {};
  const clampInt = function (value, def, min, max) {
    const n = Math.round(Number(value));
    if (!isFinite(n)) return def;
    return Math.max(min, Math.min(max, n));
  };
  return {
    dailyMinutes: clampInt(src.dailyMinutes, 30, 0, 240),
    dailyPlays: clampInt(src.dailyPlays, 0, 0, 300),
    weeklyPlays: clampInt(src.weeklyPlays, 0, 0, 1000)
  };
}

function footprintNormalizeDaily(raw, days, secDays) {
  const out = {};
  if (object(raw)) {
    const keys = Object.keys(raw).sort().slice(-FOOTPRINT_DAY_LIMIT);
    for (const key of keys) {
      const src = raw[key];
      if (!object(src)) continue;
      const entry = {
        plays: Math.max(0, Math.round(Number(src.plays) || 0)),
        seconds: footprintNum(src.seconds, 1),
        hours: zeroArray(24),
        tracks: []
      };
      if (Array.isArray(src.hours)) {
        for (let i = 0; i < 24; i++) entry.hours[i] = Math.max(0, Math.round(Number(src.hours[i]) || 0));
      }
      if (Array.isArray(src.tracks)) {
        for (const item of src.tracks) {
          if (!object(item) || !item.id) continue;
          const count = Math.max(0, Math.round(Number(item.count) || 0));
          const seconds = footprintNum(item.seconds, 1);
          if (count <= 0 && seconds <= 0) continue;
          entry.tracks.push({
            id: String(item.id), title: String(item.title || ""), artist: String(item.artist || ""),
            album: String(item.album || ""), count: count, seconds: seconds
          });
        }
      } else if (object(src.tracks)) {
        for (const id of Object.keys(src.tracks)) {
          const item = src.tracks[id];
          if (!object(item)) continue;
          const count = Math.max(0, Math.round(Number(item.count) || 0));
          const seconds = footprintNum(item.seconds, 1);
          if (count <= 0 && seconds <= 0) continue;
          entry.tracks.push({
            id: String(id), title: String(item.title || ""), artist: String(item.artist || ""),
            album: String(item.album || ""), count: count, seconds: seconds
          });
        }
      }
      entry.tracks.sort(function (a, b) { return (b.count - a.count) || (b.seconds - a.seconds); });
      if (entry.tracks.length > FOOTPRINT_DAY_TRACK_LIMIT) entry.tracks.length = FOOTPRINT_DAY_TRACK_LIMIT;
      out[key] = entry;
    }
  }
  // 旧数据只有按天总次数/总时长：按天补出空歌单明细，时间筛选的次数与时长仍能对上。
  const dayKeys = object(days) ? Object.keys(days) : [];
  for (const key of dayKeys) {
    if (out[key]) continue;
    out[key] = {
      plays: Math.max(0, Math.round(Number(days[key]) || 0)),
      seconds: footprintNum(secDays && secDays[key], 1),
      hours: zeroArray(24), tracks: []
    };
  }
  const secKeys = object(secDays) ? Object.keys(secDays) : [];
  for (const key of secKeys) {
    if (out[key]) continue;
    out[key] = { plays: 0, seconds: footprintNum(secDays[key], 1), hours: zeroArray(24), tracks: [] };
  }
  const keys = Object.keys(out).sort();
  while (keys.length > FOOTPRINT_DAY_LIMIT) delete out[keys.shift()];
  return out;
}

function footprintEnsureDaily(target, day) {
  if (!object(target.daily)) target.daily = {};
  let entry = object(target.daily[day]) ? target.daily[day] : null;
  if (!entry) {
    entry = { plays: 0, seconds: 0, hours: zeroArray(24), tracks: [] };
    target.daily[day] = entry;
  }
  if (!Array.isArray(entry.hours) || entry.hours.length !== 24) entry.hours = zeroArray(24);
  if (!Array.isArray(entry.tracks)) entry.tracks = [];
  return entry;
}

function footprintPruneDaily(target) {
  if (!object(target.daily)) { target.daily = {}; return; }
  const keys = Object.keys(target.daily).sort();
  while (keys.length > FOOTPRINT_DAY_LIMIT) delete target.daily[keys.shift()];
}

function footprintStreakInfo(days) {
  const activeKeys = Object.keys(days || {}).filter(function (key) { return (Number(days[key]) || 0) > 0; }).sort();
  let longest = 0;
  let run = 0;
  let prevTime = 0;
  for (const key of activeKeys) {
    const t = footprintParseDay(key);
    if (!isFinite(t)) continue;
    run = (prevTime && t - prevTime === 86400000) ? run + 1 : 1;
    prevTime = t;
    if (run > longest) longest = run;
  }
  const day = footprintToday();
  const yesterday = footprintDayKey(1);
  let streak = 0;
  if ((Number(days[day]) || 0) > 0 || (Number(days[yesterday]) || 0) > 0) {
    const startOffset = (Number(days[day]) || 0) > 0 ? 0 : 1;
    for (let i = startOffset; i < 400; i++) {
      if ((Number(days[footprintDayKey(i)]) || 0) > 0) streak++;
      else break;
    }
  }
  return { activeDays: activeKeys.length, streak: streak, longestStreak: longest };
}

function footprintTopTrackCount(target) {
  let max = 0;
  for (const t of (Array.isArray(target.tracks) ? target.tracks : [])) max = Math.max(max, Math.round(Number(t.count) || 0));
  return max;
}

function footprintEarliestTrackAt(target, index) {
  const list = [];
  for (const t of (Array.isArray(target.tracks) ? target.tracks : [])) {
    const at = Number(t.firstAt) || Number(t.lastAt) || 0;
    if (at > 0) list.push(at);
  }
  list.sort(function (a, b) { return a - b; });
  if (list.length > index) return list[index];
  return Number(target.lastAt) || 0;
}

const FOOTPRINT_MILESTONES = [
  { id: "first", title: "第一次心动", desc: "记录下第一首歌", icon: "sparkle",
    reached: function (f) { return (Number(f.totalPlays) || 0) >= 1; },
    at: function (f) { return footprintEarliestTrackAt(f, 0) || Number(f.lastAt) || Date.now(); } },
  { id: "tracks10", title: "十首新歌", desc: "听过 10 首不同的歌", icon: "prism",
    reached: function (f) { return Math.max(Number(f.totalTracksSeen) || 0, (f.tracks || []).length) >= 10; },
    at: function (f) { return footprintEarliestTrackAt(f, 9) || Number(f.lastAt) || Date.now(); } },
  { id: "plays100", title: "百次回响", desc: "累计播放 100 次", icon: "wave",
    reached: function (f) { return (Number(f.totalPlays) || 0) >= 100; },
    at: function (f) { return Number(f.lastAt) || Date.now(); } },
  { id: "hour1", title: "一小时陪伴", desc: "累计聆听 1 小时", icon: "glow",
    reached: function (f) { return (Number(f.totalSeconds) || 0) >= 3600; },
    at: function (f) { return Number(f.lastAt) || Date.now(); } },
  { id: "streak3", title: "三日之约", desc: "连续听歌 3 天", icon: "grid",
    reached: function (f) { return footprintStreakInfo(f.days).longestStreak >= 3; },
    at: function (f) { return Number(f.lastAt) || Date.now(); } },
  { id: "loop10", title: "单曲循环", desc: "同一首歌播放 10 次", icon: "queue",
    reached: function (f) { return footprintTopTrackCount(f) >= 10; },
    at: function (f) { return Number(f.lastAt) || Date.now(); } },
  { id: "tracks20", title: "二十首风景", desc: "听过 20 首不同的歌", icon: "cover",
    reached: function (f) { return Math.max(Number(f.totalTracksSeen) || 0, (f.tracks || []).length) >= 20; },
    at: function (f) { return footprintEarliestTrackAt(f, 19) || Number(f.lastAt) || Date.now(); } },
  { id: "hour10", title: "十小时长情", desc: "累计聆听 10 小时", icon: "badge",
    reached: function (f) { return (Number(f.totalSeconds) || 0) >= 36000; },
    at: function (f) { return Number(f.lastAt) || Date.now(); } },
  { id: "streak7", title: "七日不断", desc: "连续听歌 7 天", icon: "sparkle",
    reached: function (f) { return footprintStreakInfo(f.days).longestStreak >= 7; },
    at: function (f) { return Number(f.lastAt) || Date.now(); } },
  { id: "plays500", title: "五百次陪伴", desc: "累计播放 500 次", icon: "pulse",
    reached: function (f) { return (Number(f.totalPlays) || 0) >= 500; },
    at: function (f) { return Number(f.lastAt) || Date.now(); } }
];

function syncFootprintMilestones(target, backfill) {
  const existing = {};
  if (Array.isArray(target.milestones)) {
    for (const item of target.milestones) {
      if (object(item) && item.id) existing[String(item.id)] = item;
    }
  }
  const before = JSON.stringify(Array.isArray(target.milestones) ? target.milestones : []);
  const next = [];
  const now = Date.now();
  for (const def of FOOTPRINT_MILESTONES) {
    let reached = false;
    try { reached = def.reached(target) === true; } catch (error) { reached = false; }
    if (!reached) continue;
    const old = existing[def.id];
    let at = old ? Math.max(0, Number(old.at) || 0) : 0;
    if (!at) {
      if (backfill) {
        try { at = Number(def.at(target)) || now; } catch (error) { at = now; }
      } else at = now;
    }
    next.push({ id: def.id, at: at });
  }
  target.milestones = next;
  return before !== JSON.stringify(next);
}

function normalizeFootprint(raw) {
  const out = emptyFootprint();
  if (!object(raw)) return out;
  out.totalPlays = Math.max(0, Math.round(Number(raw.totalPlays) || 0));
  out.totalSeconds = footprintNum(raw.totalSeconds, 0);
  out.since = typeof raw.since === "string" ? raw.since : "";
  if (Array.isArray(raw.hours)) {
    for (let i = 0; i < 24; i++) out.hours[i] = Math.max(0, Math.round(Number(raw.hours[i]) || 0));
  }
  if (Array.isArray(raw.weekdays)) {
    for (let i = 0; i < 7; i++) out.weekdays[i] = Math.max(0, Math.round(Number(raw.weekdays[i]) || 0));
  }
  out.totalTracksSeen = Math.max(0, Math.round(Number(raw.totalTracksSeen) || 0));
  out.totalArtistsSeen = Math.max(0, Math.round(Number(raw.totalArtistsSeen) || 0));
  if (object(raw.days)) {
    for (const key of Object.keys(raw.days)) {
      const n = Math.round(Number(raw.days[key]) || 0);
      if (n > 0) out.days[key] = n;
    }
  }
  if (object(raw.secondsByDay)) {
    for (const key of Object.keys(raw.secondsByDay)) {
      const n = footprintNum(raw.secondsByDay[key], 1);
      if (n > 0) out.secondsByDay[key] = n;
    }
  }
  if (Array.isArray(raw.tracks)) {
    for (const item of raw.tracks) {
      if (!object(item) || !item.id || !item.title) continue;
      out.tracks.push({
        id: String(item.id), title: String(item.title), artist: String(item.artist || ""),
        album: String(item.album || ""),
        count: Math.max(1, Math.round(Number(item.count) || 1)), lastAt: Number(item.lastAt) || 0,
        firstAt: Number(item.firstAt) || Number(item.lastAt) || 0,
        seconds: footprintNum(item.seconds, 0), durationMs: footprintNum(item.durationMs, 0)
      });
      if (out.tracks.length >= 60) break;
    }
  }
  if (Array.isArray(raw.artists)) {
    for (const item of raw.artists) {
      if (!object(item) || !item.name) continue;
      out.artists.push({
        name: String(item.name), count: Math.max(1, Math.round(Number(item.count) || 1)),
        seconds: footprintNum(item.seconds, 0), lastAt: Number(item.lastAt) || 0
      });
      if (out.artists.length >= 80) break;
    }
  }
  // 用已有歌曲记录补齐歌手榜（旧版数据没有歌手榜；或某歌手的历史次数大于当前记录时取较大值）。
  // 歌曲榜只保留 Top 60、歌手榜单独累计，所以正常情况下歌手榜次数 ≥ 歌曲榜汇总，取 max 不会重复累加。
  if (out.tracks.length > 0) {
    const agg = {};
    for (const t of out.tracks) {
      const name = String(t.artist || "").trim();
      if (!name) continue;
      if (!agg[name]) agg[name] = { count: 0, seconds: 0, lastAt: 0 };
      agg[name].count += Number(t.count) || 0;
      agg[name].seconds += Number(t.seconds) || 0;
      agg[name].lastAt = Math.max(agg[name].lastAt, Number(t.lastAt) || 0);
    }
    for (const name of Object.keys(agg)) {
      const src = agg[name];
      let dst = null;
      for (const a of out.artists) if (a.name === name) { dst = a; break; }
      if (!dst) out.artists.push({ name: name, count: src.count, seconds: footprintNum(src.seconds, 0), lastAt: src.lastAt });
      else {
        if (src.count > dst.count) dst.count = src.count;
        if (src.seconds > dst.seconds) dst.seconds = footprintNum(src.seconds, 0);
        if (src.lastAt > dst.lastAt) dst.lastAt = src.lastAt;
      }
    }
    out.artists.sort(function (a, b) { return (b.count - a.count) || (b.seconds - a.seconds) || (b.lastAt - a.lastAt); });
    if (out.artists.length > 80) out.artists.length = 80;
  }
  if (Array.isArray(raw.recent)) {
    for (const item of raw.recent) {
      if (!object(item) || !item.title) continue;
      out.recent.push({
        id: String(item.id || ""), title: String(item.title), artist: String(item.artist || ""),
        album: String(item.album || ""), day: typeof item.day === "string" ? item.day : "",
        at: Number(item.at) || 0
      });
      if (out.recent.length >= 40) break;
    }
  }
  out.lastId = typeof raw.lastId === "string" ? raw.lastId : "";
  out.lastAt = Number(raw.lastAt) || 0;
  out.lastArtist = typeof raw.lastArtist === "string" ? raw.lastArtist : "";
  // 探索过的歌曲/歌手总数：旧数据没有该字段，用现有榜单长度补齐。
  if (out.totalTracksSeen < out.tracks.length) out.totalTracksSeen = out.tracks.length;
  if (out.totalArtistsSeen < out.artists.length) out.totalArtistsSeen = out.artists.length;
  // 旧数据没有时段/星期分布：用最近播放的时间戳回填。
  let hourSum = 0;
  let daySum = 0;
  for (let i = 0; i < 24; i++) hourSum += out.hours[i];
  for (let i = 0; i < 7; i++) daySum += out.weekdays[i];
  if (hourSum === 0 && daySum === 0 && out.recent.length > 0) {
    for (const item of out.recent) {
      if (!item.at) continue;
      const d = new Date(Number(item.at));
      if (isNaN(d.getTime())) continue;
      out.hours[d.getHours()] += 1;
      out.weekdays[d.getDay()] += 1;
    }
  }
  out.daily = footprintNormalizeDaily(raw.daily, out.days, out.secondsByDay);
  out.goals = footprintNormalizeGoals(raw.goals);
  out.milestones = Array.isArray(raw.milestones) ? raw.milestones : [];
  syncFootprintMilestones(out, true);
  return out;
}

// 1.2.3 · 听歌足迹结构化存储：SQLite 命名库 footprint 的 footprint_stats 表与原有 KV 双写。
// KV 保留作为兼容/回退副本；加载时若数据库副本的总播放次数更新则采用数据库副本，旧数据首次自动迁入。
let footprintDb = null;
let footprintDbTried = false;

function writeFootprintDb() {
  if (!footprintDb || !hasMethod(footprintDb, "run")) return;
  const text = JSON.stringify(footprint);
  safeCall(footprintDb, "run", [
    "INSERT INTO footprint_stats(key,json) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET json=excluded.json",
    ["stats", text]
  ], "写听歌足迹数据库");
}

function adoptFootprint(raw, allowDowngrade) {
  const next = normalizeFootprint(raw);
  if (!next) return;
  if (!footprintLoaded || allowDowngrade === true || (Number(next.totalPlays) || 0) >= (Number(footprint.totalPlays) || 0))
    footprint = next;
  if (!footprint.since) footprint.since = footprintToday();
  const wasLoaded = footprintLoaded;
  footprintLoaded = true;
  footprintListenAt = Date.now();
  footprintDirty = true;
  if (!wasLoaded) {
    const queued = footprintPending;
    footprintPending = [];
    for (const item of queued) recordFootprint(item);
  }
}

function openFootprintDb(ctx) {
  if (footprintDbTried) return;
  footprintDbTried = true;
  if (!ctx || !object(ctx.sqlite) || !hasMethod(ctx.sqlite, "open")) return;
  const gen = footprintGeneration;
  const op = safeCall(ctx.sqlite, "open", [{
    name: "footprint",
    migrations: [{ version: 1, sql: "CREATE TABLE IF NOT EXISTS footprint_stats(key TEXT PRIMARY KEY, json TEXT NOT NULL);" }]
  }], "打开听歌足迹数据库");
  if (!op) return;
  operationResult(op).then(function (db) {
    if (!footprintEnabled || gen !== footprintGeneration) return;
    if (!db || !hasMethod(db, "get")) return;
    footprintDb = db;
    const getOp = safeCall(db, "get", ["SELECT json FROM footprint_stats WHERE key = ?", ["stats"]], "读听歌足迹数据库");
    operationResult(getOp).then(function (row) {
      if (!footprintEnabled || gen !== footprintGeneration) return;
      if (!row || typeof row.json !== "string") {
        if (footprintLoaded) writeFootprintDb();
        return;
      }
      let parsed = null;
      try { parsed = JSON.parse(row.json); } catch (error) { parsed = null; }
      if (!parsed || typeof parsed !== "object") return;
      const dbFoot = normalizeFootprint(parsed);
      if (dbFoot && (!footprintLoaded || (Number(dbFoot.totalPlays) || 0) > (Number(footprint.totalPlays) || 0)))
        adoptFootprint(dbFoot, true);
    });
  });
}

function loadFootprint(ctx) {
  openFootprintDb(ctx);
  if (!ctx || !object(ctx.io) || !hasMethod(ctx.io, "readValue")) { footprintLoaded = true; return; }
  const op = safeCall(ctx.io, "readValue", ["footprint.stats"], "读听歌足迹");
  if (!op) { footprintLoaded = true; return; }
  const gen = footprintGeneration;
  const adopt = function () {
    if (!footprintEnabled || gen !== footprintGeneration) return;
    if (op.state === 2) adoptFootprint(op.result, false);
    else if (!footprintLoaded) { footprintLoaded = true; footprint.since = footprintToday(); footprintListenAt = Date.now(); }
  };
  if (typeof op.state === "number" && op.state >= 2) adopt();
  else if (op.completed && typeof op.completed.connect === "function") op.completed.connect(adopt);
}

function flushFootprint() {
  if (!footprintDirty || !footprintLoaded) return;
  const ctx = activeCtx;
  if (!ctx || !object(ctx.io) || !hasMethod(ctx.io, "writeValue")) return;
  footprintDirty = false;
  safeCall(ctx.io, "writeValue", ["footprint.stats", footprint], "写听歌足迹");
  writeFootprintDb();
}

function footprintTrackMeta(target, id) {
  if (Array.isArray(target.tracks)) {
    for (const t of target.tracks) if (t.id === id) return { id: id, title: t.title, artist: t.artist || "", album: t.album || "" };
  }
  if (Array.isArray(target.recent)) {
    for (const r of target.recent) if (r.id === id) return { id: id, title: r.title, artist: r.artist || "", album: r.album || "" };
  }
  return null;
}

function recordFootprint(snapshot) {
  if (!object(snapshot) || !snapshot.hasTrack) return;
  if (!footprintLoaded) {
    if (footprintPending.length < 20) footprintPending.push(snapshot);
    return;
  }
  const track = object(snapshot.track) ? snapshot.track : {};
  const title = String(snapshot.title || track.title || "").trim();
  if (!title) return;
  const artist = String(snapshot.artist || track.artist || "").trim();
  const album = String(snapshot.album || track.album || "").trim();
  const durationMs = footprintNum(snapshot.durationMs || track.durationMs, 0);
  const id = String(track.hash || track.id || track.songId || (title + "|" + artist));
  const now = Date.now();
  // 同一首 8 秒内连续 trackchange 视为宿主状态刷新，不重复计数。
  if (footprint.lastId === id && footprint.lastAt && now - footprint.lastAt < 8000) return;
  footprint.totalPlays = (Number(footprint.totalPlays) || 0) + 1;
  const day = footprintToday();
  if (!footprint.since) footprint.since = day;
  footprint.days = object(footprint.days) ? footprint.days : {};
  footprint.days[day] = (Number(footprint.days[day]) || 0) + 1;
  const dayKeys = Object.keys(footprint.days).sort();
  while (dayKeys.length > 120) delete footprint.days[dayKeys.shift()];
  // 时段 / 星期分布。
  const nowDate = new Date(now);
  footprint.hours = Array.isArray(footprint.hours) && footprint.hours.length === 24 ? footprint.hours : zeroArray(24);
  footprint.weekdays = Array.isArray(footprint.weekdays) && footprint.weekdays.length === 7 ? footprint.weekdays : zeroArray(7);
  footprint.hours[nowDate.getHours()] = (Number(footprint.hours[nowDate.getHours()]) || 0) + 1;
  footprint.weekdays[nowDate.getDay()] = (Number(footprint.weekdays[nowDate.getDay()]) || 0) + 1;
  // 按天明细（歌曲 + 时段次数），供时间筛选、当日详情与档案趋势使用。
  const dayEntry = footprintEnsureDaily(footprint, day);
  dayEntry.plays = Math.round(Number(dayEntry.plays) || 0) + 1;
  dayEntry.hours[nowDate.getHours()] = (Number(dayEntry.hours[nowDate.getHours()]) || 0) + 1;
  let dayTrack = null;
  for (const dt of dayEntry.tracks) if (dt.id === id) { dayTrack = dt; break; }
  if (!dayTrack) {
    dayTrack = { id: id, title: title, artist: artist, album: album, count: 0, seconds: 0 };
    dayEntry.tracks.push(dayTrack);
  }
  dayTrack.title = title;
  dayTrack.artist = artist;
  if (album) dayTrack.album = album;
  dayTrack.count = Math.round(Number(dayTrack.count) || 0) + 1;
  dayEntry.tracks.sort(function (a, b) { return (b.count - a.count) || (b.seconds - a.seconds); });
  if (dayEntry.tracks.length > FOOTPRINT_DAY_TRACK_LIMIT) dayEntry.tracks.length = FOOTPRINT_DAY_TRACK_LIMIT;
  footprintPruneDaily(footprint);
  footprint.tracks = Array.isArray(footprint.tracks) ? footprint.tracks : [];
  let entry = null;
  for (const t of footprint.tracks) if (t.id === id) { entry = t; break; }
  if (!entry) {
    entry = { id: id, title: title, artist: artist, album: album, count: 0, lastAt: 0, firstAt: now, seconds: 0, durationMs: durationMs };
    footprint.tracks.push(entry);
    footprint.totalTracksSeen = (Number(footprint.totalTracksSeen) || 0) + 1;
  }
  entry.title = title;
  entry.artist = artist;
  if (album) entry.album = album;
  if (durationMs) entry.durationMs = durationMs;
  entry.count = (Number(entry.count) || 0) + 1;
  entry.lastAt = now;
  footprint.tracks.sort(function (a, b) { return (b.count - a.count) || (b.lastAt - a.lastAt); });
  if (footprint.tracks.length > 60) footprint.tracks.length = 60;
  // 歌手榜按歌曲计数同步累加。
  footprint.artists = Array.isArray(footprint.artists) ? footprint.artists : [];
  if (artist) {
    let artistEntry = null;
    for (const a of footprint.artists) if (a.name === artist) { artistEntry = a; break; }
    if (!artistEntry) {
      artistEntry = { name: artist, count: 0, seconds: 0, lastAt: 0 };
      footprint.artists.push(artistEntry);
      footprint.totalArtistsSeen = (Number(footprint.totalArtistsSeen) || 0) + 1;
    }
    artistEntry.count = (Number(artistEntry.count) || 0) + 1;
    artistEntry.lastAt = now;
    footprint.artists.sort(function (a, b) { return (b.count - a.count) || (b.seconds - a.seconds) || (b.lastAt - a.lastAt); });
    if (footprint.artists.length > 80) footprint.artists.length = 80;
  }
  // 最近播放时间线（新的在前）。
  footprint.recent = Array.isArray(footprint.recent) ? footprint.recent : [];
  footprint.recent.unshift({ id: id, title: title, artist: artist, album: album, day: day, at: now });
  if (footprint.recent.length > 40) footprint.recent.length = 40;
  // 统计新歌/新歌手探索数：榜单被裁剪后 totalTracksSeen / totalArtistsSeen 仍然精准。
  footprint.totalTracksSeen = Math.max(Number(footprint.totalTracksSeen) || 0, footprint.tracks.length);
  footprint.totalArtistsSeen = Math.max(Number(footprint.totalArtistsSeen) || 0, footprint.artists.length);
  footprint.lastId = id;
  footprint.lastAt = now;
  footprint.lastArtist = artist;
  footprintListenAt = now;
  syncFootprintMilestones(footprint, false);
  footprintDirty = true;
}

// 聆听时长采样：每 5 秒看一次当前是否真的在播放，只累计播放中的墙钟时间（单次最多 10 秒，防休眠/卡顿跳变）。
function sampleFootprintListening() {
  const now = Date.now();
  const prev = footprintListenAt || now;
  footprintListenAt = now;
  if (!footprintLoaded) return;
  const ctx = activeCtx;
  const pl = ctx && ctx.player ? ctx.player : null;
  if (!pl || pl.playing !== true || pl.hasTrack !== true) return;
  const dt = Math.min(10, Math.max(0, (now - prev) / 1000));
  if (dt <= 0) return;
  footprint.totalSeconds = footprintNum((Number(footprint.totalSeconds) || 0) + dt, 1);
  const day = footprintToday();
  footprint.secondsByDay = object(footprint.secondsByDay) ? footprint.secondsByDay : {};
  footprint.secondsByDay[day] = footprintNum((Number(footprint.secondsByDay[day]) || 0) + dt, 1);
  const secKeys = Object.keys(footprint.secondsByDay).sort();
  while (secKeys.length > 120) delete footprint.secondsByDay[secKeys.shift()];
  const dayEntry = footprintEnsureDaily(footprint, day);
  dayEntry.seconds = footprintNum((Number(dayEntry.seconds) || 0) + dt, 1);
  if (footprint.lastId) {
    let dayTrack = null;
    for (const dtItem of dayEntry.tracks) if (dtItem.id === footprint.lastId) { dayTrack = dtItem; break; }
    if (!dayTrack) {
      const meta = footprintTrackMeta(footprint, footprint.lastId);
      if (meta && meta.title) {
        dayTrack = { id: footprint.lastId, title: meta.title, artist: meta.artist, album: meta.album, count: 0, seconds: 0 };
        dayEntry.tracks.push(dayTrack);
      }
    }
    if (dayTrack) dayTrack.seconds = footprintNum((Number(dayTrack.seconds) || 0) + dt, 1);
  }
  if (footprint.lastId && Array.isArray(footprint.tracks)) {
    for (const t of footprint.tracks) {
      if (t.id === footprint.lastId) {
        t.seconds = footprintNum((Number(t.seconds) || 0) + dt, 1);
        if (footprint.lastArtist) t.artist = footprint.lastArtist;
        break;
      }
    }
  }
  if (footprint.lastArtist && Array.isArray(footprint.artists)) {
    for (const a of footprint.artists) {
      if (a.name === footprint.lastArtist) {
        a.seconds = footprintNum((Number(a.seconds) || 0) + dt, 1);
        break;
      }
    }
  }
  syncFootprintMilestones(footprint, false);
  footprintDirty = true;
}

function footprintRangeInfo(rangeKey) {
  const todayKey = footprintToday();
  let key = String(rangeKey === undefined || rangeKey === null ? "all" : rangeKey);
  // 1.2.3：自定义区间编码为 custom:YYYY-MM-DD:YYYY-MM-DD；非法/倒序/超出今天时自动纠正或回退全部。
  if (key.indexOf("custom:") === 0) {
    const parts = key.split(":");
    const re = /^\d{4}-\d{2}-\d{2}$/;
    if (parts.length === 3 && re.test(parts[1]) && re.test(parts[2])) {
      let start = parts[1];
      let end = parts[2];
      if (start > end) { const swap = start; start = end; end = swap; }
      if (end > todayKey) end = todayKey;
      if (start > todayKey) start = todayKey;
      if (start <= end && isFinite(footprintParseDay(start)) && isFinite(footprintParseDay(end)))
        return { key: "custom", start: start, end: end, label: start.slice(5) + " ~ " + end.slice(5) };
    }
    key = "all";
  }
  if (key !== "7" && key !== "30" && key !== "90" && key !== "year") key = "all";
  let start = "";
  let label = "全部";
  if (key === "7") { start = footprintDayKey(6); label = "近 7 天"; }
  else if (key === "30") { start = footprintDayKey(29); label = "近 30 天"; }
  else if (key === "90") { start = footprintDayKey(89); label = "近 90 天"; }
  else if (key === "year") { start = todayKey.slice(0, 4) + "-01-01"; label = "今年"; }
  return { key: key, start: start, end: todayKey, label: label };
}

function footprintRangeAggregate(start, end, day) {
  const daily = object(footprint.daily) ? footprint.daily : {};
  let plays = 0;
  let seconds = 0;
  let activeDays = 0;
  const hours = zeroArray(24);
  const weekdays = zeroArray(7);
  const trackMap = {};
  const artistMap = {};
  const seenTracks = {};
  const seenArtists = {};
  const upper = end || day;
  const keys = Object.keys(daily).filter(function (key) { return (!start || key >= start) && key <= upper; }).sort();
  for (const key of keys) {
    const entry = daily[key];
    if (!object(entry)) continue;
    const p = Math.max(0, Math.round(Number(entry.plays) || 0));
    const s = footprintNum(entry.seconds, 1);
    plays += p;
    seconds += s;
    if (p > 0) activeDays++;
    if (Array.isArray(entry.hours)) {
      for (let i = 0; i < 24; i++) hours[i] += Math.max(0, Math.round(Number(entry.hours[i]) || 0));
    }
    const dateMs = footprintParseDay(key);
    if (isFinite(dateMs) && p > 0) weekdays[new Date(dateMs).getUTCDay()] += p;
    const list = Array.isArray(entry.tracks) ? entry.tracks : [];
    for (const item of list) {
      if (!object(item) || !item.id) continue;
      const id = String(item.id);
      const count = Math.max(0, Math.round(Number(item.count) || 0));
      const sec = footprintNum(item.seconds, 1);
      if (count <= 0 && sec <= 0) continue;
      const title = String(item.title || "");
      const artist = String(item.artist || "").trim();
      const album = String(item.album || "").trim();
      if (!trackMap[id]) {
        trackMap[id] = { id: id, title: title, artist: artist, album: album, count: 0, seconds: 0, lastAt: 0, firstAt: 0 };
      }
      const tr = trackMap[id];
      if (title) tr.title = title;
      if (artist) tr.artist = artist;
      if (album) tr.album = album;
      tr.count += count;
      tr.seconds = footprintNum(tr.seconds + sec, 1);
      if (count > 0) seenTracks[id] = true;
      if (artist && (count > 0 || sec > 0)) seenArtists[artist] = true;
      if (artist && count > 0) {
        if (!artistMap[artist]) artistMap[artist] = { name: artist, count: 0, seconds: 0, lastAt: 0 };
        artistMap[artist].count += count;
      }
      if (artist) {
        if (!artistMap[artist]) artistMap[artist] = { name: artist, count: 0, seconds: 0, lastAt: 0 };
        artistMap[artist].seconds = footprintNum(artistMap[artist].seconds + sec, 1);
      }
    }
  }
  const tracks = Object.keys(trackMap).map(function (id) { return trackMap[id]; });
  tracks.sort(function (a, b) { return (b.count - a.count) || (b.seconds - a.seconds) || (b.lastAt - a.lastAt); });
  if (tracks.length > 60) tracks.length = 60;
  const artists = Object.keys(artistMap).map(function (name) { return artistMap[name]; });
  artists.sort(function (a, b) { return (b.count - a.count) || (b.seconds - a.seconds) || (b.lastAt - a.lastAt); });
  const albums = footprintAlbumsFromTracks(tracks);
  return {
    plays: plays, seconds: footprintNum(seconds, 0), activeDays: activeDays,
    tracks: tracks, artists: artists, albums: albums, hours: hours, weekdays: weekdays,
    tracksSeen: Object.keys(seenTracks).length, artistsSeen: Object.keys(seenArtists).length
  };
}

function footprintAlbumsFromTracks(tracks) {
  const map = {};
  for (const t of tracks || []) {
    const album = String(t.album || "").trim();
    if (!album) continue;
    if (!map[album]) map[album] = { name: album, artist: String(t.artist || "").trim(), count: 0, seconds: 0 };
    map[album].count += Number(t.count) || 0;
    map[album].seconds += Number(t.seconds) || 0;
  }
  const albums = Object.keys(map).map(function (key) { return map[key]; });
  albums.sort(function (a, b) { return (b.count - a.count) || (b.seconds - a.seconds); });
  return albums;
}

function footprintDayDetail(dateKey) {
  const day = footprintToday();
  let key = String(dateKey || day);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(key)) key = day;
  const daily = object(footprint.daily) ? footprint.daily[key] : null;
  const days = object(footprint.days) ? footprint.days : {};
  const secDays = object(footprint.secondsByDay) ? footprint.secondsByDay : {};
  const plays = daily ? Math.max(0, Math.round(Number(daily.plays) || 0)) : Math.round(Number(days[key]) || 0);
  const seconds = daily ? footprintNum(daily.seconds, 0) : footprintNum(secDays[key], 0);
  const hours = daily && Array.isArray(daily.hours) && daily.hours.length === 24 ? daily.hours.slice() : zeroArray(24);
  let hourSum = 0;
  for (let i = 0; i < 24; i++) hourSum += Number(hours[i]) || 0;
  const tracks = [];
  if (daily && Array.isArray(daily.tracks)) {
    for (const t of daily.tracks) {
      if (!object(t) || !t.title) continue;
      tracks.push({
        id: String(t.id || ""), title: String(t.title), artist: String(t.artist || ""),
        album: String(t.album || ""), count: Math.round(Number(t.count) || 0),
        seconds: footprintNum(t.seconds, 0)
      });
    }
    tracks.sort(function (a, b) { return (b.count - a.count) || (b.seconds - a.seconds); });
  }
  const recent = [];
  for (const r of (Array.isArray(footprint.recent) ? footprint.recent : [])) {
    if (r.day !== key) continue;
    recent.push({ id: r.id, title: r.title, artist: r.artist, album: r.album, at: Number(r.at) || 0 });
    if (recent.length >= 12) break;
  }
  return {
    ok: true, date: key, plays: plays, seconds: seconds, hours: hours, hasHours: hourSum > 0,
    tracks: tracks, recent: recent, isToday: key === day
  };
}

function footprintDetail(kind, key) {
  const k = String(kind || "");
  const wanted = String(key || "");
  const day = footprintToday();
  const rangeStart = footprintDayKey(29);
  const daily = object(footprint.daily) ? footprint.daily : {};
  const trendMap = {};
  const trendKeys = [];
  for (let i = 29; i >= 0; i--) trendKeys.push(footprintDayKey(i));
  for (const dk of trendKeys) trendMap[dk] = 0;
  const allTracks = Array.isArray(footprint.tracks) ? footprint.tracks : [];
  const allArtists = Array.isArray(footprint.artists) ? footprint.artists : [];
  let title = "";
  let subtitle = "";
  let count = 0;
  let seconds = 0;
  let firstAt = 0;
  let lastAt = 0;
  let items = [];
  const meta = [];
  if (k === "track") {
    let tr = null;
    for (const t of allTracks) if (t.id === wanted) { tr = t; break; }
    if (!tr) return { ok: false, error: "not_found" };
    title = tr.title;
    subtitle = [tr.artist, tr.album].filter(function (s) { return !!s; }).join(" · ");
    count = Math.round(Number(tr.count) || 0);
    seconds = footprintNum(tr.seconds, 0);
    firstAt = Number(tr.firstAt) || Number(tr.lastAt) || 0;
    lastAt = Number(tr.lastAt) || 0;
    const matched = [];
    for (const dk of trendKeys) {
      const d = daily[dk];
      if (!object(d) || !Array.isArray(d.tracks)) continue;
      for (const dt of d.tracks) {
        if (dt.id === wanted) {
          trendMap[dk] += Math.round(Number(dt.count) || 0);
          matched.push({ date: dk, title: tr.title, artist: tr.artist, count: Math.round(Number(dt.count) || 0), seconds: footprintNum(dt.seconds, 0) });
        }
      }
    }
    items = matched;
    meta.push({ label: "专辑", value: tr.album || "—" });
    meta.push({ label: "歌手", value: tr.artist || "—" });
  } else if (k === "artist") {
    let ar = null;
    for (const a of allArtists) if (a.name === wanted) { ar = a; break; }
    if (!ar) return { ok: false, error: "not_found" };
    title = ar.name;
    count = Math.round(Number(ar.count) || 0);
    seconds = footprintNum(ar.seconds, 0);
    lastAt = Number(ar.lastAt) || 0;
    const related = allTracks.filter(function (t) { return String(t.artist || "").trim() === wanted; });
    related.sort(function (a, b) { return (b.count - a.count) || (b.seconds - a.seconds); });
    items = related.slice(0, 12).map(function (t) {
      if ((Number(t.firstAt) || 0) > 0 && (!firstAt || Number(t.firstAt) < firstAt)) firstAt = Number(t.firstAt);
      return { id: t.id, title: t.title, artist: t.artist, album: t.album, count: Math.round(Number(t.count) || 0), seconds: footprintNum(t.seconds, 0) };
    });
    for (const dk of trendKeys) {
      const d = daily[dk];
      if (!object(d) || !Array.isArray(d.tracks)) continue;
      for (const dt of d.tracks) {
        if (String(dt.artist || "").trim() === wanted) trendMap[dk] += Math.round(Number(dt.count) || 0);
      }
    }
    subtitle = qsTrSafe("听过 " + items.length + " 首歌");
    meta.push({ label: "歌曲数", value: String(related.length) });
  } else if (k === "album") {
    const related = allTracks.filter(function (t) { return String(t.album || "").trim() === wanted; });
    if (related.length === 0) return { ok: false, error: "not_found" };
    related.sort(function (a, b) { return (b.count - a.count) || (b.seconds - a.seconds); });
    title = wanted;
    subtitle = String(related[0].artist || "");
    for (const t of related) {
      count += Math.round(Number(t.count) || 0);
      seconds += footprintNum(t.seconds, 0);
      if ((Number(t.firstAt) || 0) > 0 && (!firstAt || Number(t.firstAt) < firstAt)) firstAt = Number(t.firstAt);
      lastAt = Math.max(lastAt, Number(t.lastAt) || 0);
    }
    items = related.slice(0, 12).map(function (t) {
      return { id: t.id, title: t.title, artist: t.artist, album: t.album, count: Math.round(Number(t.count) || 0), seconds: footprintNum(t.seconds, 0) };
    });
    for (const dk of trendKeys) {
      const d = daily[dk];
      if (!object(d) || !Array.isArray(d.tracks)) continue;
      for (const dt of d.tracks) {
        if (String(dt.album || "").trim() === wanted) trendMap[dk] += Math.round(Number(dt.count) || 0);
      }
    }
    meta.push({ label: "歌曲数", value: String(related.length) });
    meta.push({ label: "歌手", value: related[0].artist || "—" });
  } else {
    return { ok: false, error: "bad_kind" };
  }
  const trend = trendKeys.map(function (dk) { return { date: dk, count: trendMap[dk] || 0 }; });
  return {
    ok: true, kind: k, title: title, subtitle: subtitle,
    count: count, seconds: footprintNum(seconds, 0), firstAt: firstAt, lastAt: lastAt,
    trend: trend, items: items, meta: meta
  };
}

function qsTrSafe(text) { return String(text || ""); }

function setFootprintGoals(args) {
  const src = object(args) ? args : {};
  const current = footprintNormalizeGoals(footprint.goals);
  const next = {
    dailyMinutes: src.dailyMinutes !== undefined ? src.dailyMinutes : current.dailyMinutes,
    dailyPlays: src.dailyPlays !== undefined ? src.dailyPlays : current.dailyPlays,
    weeklyPlays: src.weeklyPlays !== undefined ? src.weeklyPlays : current.weeklyPlays
  };
  footprint.goals = footprintNormalizeGoals(next);
  footprintDirty = true;
  flushFootprint();
  return {
    ok: true,
    goals: footprint.goals,
    report: footprintReport(object(args) && args.range ? args.range : "all")
  };
}

function footprintReport(rangeKey) {
  const day = footprintToday();
  const yesterday = footprintDayKey(1);
  const days = object(footprint.days) ? footprint.days : {};
  const secDays = object(footprint.secondsByDay) ? footprint.secondsByDay : {};
  const range = footprintRangeInfo(rangeKey);
  // 近 7 天固定补全为连续 7 个自然日（没播的日子记 0），柱状图不会只剩一两根。
  const recent = [];
  let weekPlays = 0;
  let weekSeconds = 0;
  for (let i = 6; i >= 0; i--) {
    const key = footprintDayKey(i);
    const count = Math.round(Number(days[key]) || 0);
    const seconds = footprintNum(secDays[key], 0);
    weekPlays += count;
    weekSeconds += seconds;
    recent.push({ date: key, count: count, seconds: seconds });
  }
  // 前 7 天（第 7–13 天前）用于周环比。
  let prevWeekPlays = 0;
  let prevWeekSeconds = 0;
  for (let i = 7; i <= 13; i++) {
    prevWeekPlays += Math.round(Number(days[footprintDayKey(i)]) || 0);
    prevWeekSeconds += footprintNum(secDays[footprintDayKey(i)], 0);
  }
  // 活跃天数、连续听歌天数（今天还没听则从昨天往前数）与历史最长连续纪录（均为全部时间）。
  const streakInfo = footprintStreakInfo(days);
  const allActiveDays = streakInfo.activeDays;
  const streak = streakInfo.streak;
  const longestStreak = streakInfo.longestStreak;
  const allTracks = Array.isArray(footprint.tracks) ? footprint.tracks.slice() : [];
  const allArtists = Array.isArray(footprint.artists) ? footprint.artists.slice() : [];
  allArtists.sort(function (a, b) { return (b.count - a.count) || (b.seconds - a.seconds) || (b.lastAt - a.lastAt); });
  const allAlbums = footprintAlbumsFromTracks(allTracks);
  if (allAlbums.length > 12) allAlbums.length = 12;
  const allHours = Array.isArray(footprint.hours) && footprint.hours.length === 24 ? footprint.hours.slice() : zeroArray(24);
  const allWeekdays = Array.isArray(footprint.weekdays) && footprint.weekdays.length === 7 ? footprint.weekdays.slice() : zeroArray(7);
  const allTotalPlays = Number(footprint.totalPlays) || 0;
  const allTotalSeconds = footprintNum(footprint.totalSeconds, 0);
  const allTracksSeen = Math.max(Number(footprint.totalTracksSeen) || 0, allTracks.length);
  const allArtistsSeen = Math.max(Number(footprint.totalArtistsSeen) || 0, allArtists.length);

  // 区间聚合：全部时间直接用全局聚合；近 30/90 天与今年用按天明细重算。
  let totalPlays = allTotalPlays;
  let totalSeconds = allTotalSeconds;
  let activeDays = allActiveDays;
  let totalTracksSeen = allTracksSeen;
  let totalArtistsSeen = allArtistsSeen;
  let tracks = allTracks;
  let artists = allArtists;
  let albums = allAlbums;
  let hours = allHours;
  let weekdays = allWeekdays;
  let recentList = Array.isArray(footprint.recent) ? footprint.recent.slice(0, 12) : [];
  if (range.key !== "all") {
    const rangeEnd = range.end || day;
    const agg = footprintRangeAggregate(range.start, rangeEnd, day);
    totalPlays = agg.plays;
    totalSeconds = agg.seconds;
    activeDays = agg.activeDays;
    totalTracksSeen = agg.tracksSeen;
    totalArtistsSeen = agg.artistsSeen;
    tracks = agg.tracks;
    artists = agg.artists;
    albums = agg.albums;
    if (albums.length > 12) albums.length = 12;
    hours = agg.hours;
    weekdays = agg.weekdays;
    recentList = (Array.isArray(footprint.recent) ? footprint.recent : []).filter(function (item) {
      return String(item.day || "") >= range.start && String(item.day || "") <= rangeEnd;
    }).slice(0, 12);
  }

  // 近 30 天趋势。
  const last30 = [];
  for (let i = 29; i >= 0; i--) {
    const key = footprintDayKey(i);
    last30.push({ date: key, count: Math.round(Number(days[key]) || 0), seconds: footprintNum(secDays[key], 0) });
  }
  // 近 10 周热力图：10 列 × 7 行，最后一列的最后一天是今天。
  const heatWeeks = [];
  for (let w = 0; w < 10; w++) {
    const week = [];
    for (let d = 0; d < 7; d++) {
      const key = footprintDayKey(69 - w * 7 - d);
      week.push({ date: key, count: Math.round(Number(days[key]) || 0), seconds: footprintNum(secDays[key], 0) });
    }
    heatWeeks.push(week);
  }
  // 本月 / 上月（按自然月汇总 120 天内的数据）。
  const nowDate = new Date();
  const pad2 = function (n) { return n < 10 ? "0" + n : "" + n; };
  const monthPrefix = day.slice(0, 7);
  const prevPrefix = (nowDate.getMonth() === 0 ? nowDate.getFullYear() - 1 : nowDate.getFullYear()) + "-"
    + pad2(nowDate.getMonth() === 0 ? 12 : nowDate.getMonth());
  let monthPlays = 0;
  let monthSeconds = 0;
  let prevMonthPlays = 0;
  let prevMonthSeconds = 0;
  for (const key of Object.keys(days)) {
    const prefix = key.slice(0, 7);
    if (prefix === monthPrefix) {
      monthPlays += Math.round(Number(days[key]) || 0);
      monthSeconds += footprintNum(secDays[key], 0);
    } else if (prefix === prevPrefix) {
      prevMonthPlays += Math.round(Number(days[key]) || 0);
      prevMonthSeconds += footprintNum(secDays[key], 0);
    }
  }

  // 时段 / 星期分布（区间）。
  let nightPlays = 0;
  for (const h of [22, 23, 0, 1, 2, 3, 4]) nightPlays += Number(allHours[h]) || 0;
  let morningPlays = 0;
  for (const h of [6, 7, 8, 9]) morningPlays += Number(allHours[h]) || 0;
  let afternoonPlays = 0;
  for (const h of [12, 13, 14, 15, 16, 17]) afternoonPlays += Number(allHours[h]) || 0;
  let eveningPlays = 0;
  for (const h of [18, 19, 20, 21]) eveningPlays += Number(allHours[h]) || 0;

  // 额外成就所需的全时间统计。
  let maxDayPlays = 0;
  let weekendPlays = 0;
  for (const key of Object.keys(days)) {
    const c = Math.round(Number(days[key]) || 0);
    if (c > maxDayPlays) maxDayPlays = c;
    const ms = footprintParseDay(key);
    if (isFinite(ms)) {
      const wd = new Date(ms).getUTCDay();
      if (wd === 0 || wd === 6) weekendPlays += c;
    }
  }
  const maxTrackCount = footprintTopTrackCount(footprint);
  const albumCount = allAlbums.length;

  // 听歌成就：24 枚，分「坚持 / 探索 / 时长 / 回响 / 时刻」五类；每项给出当前进度与目标，前端按 unit 格式化。
  const achDefs = [
    { id: "first", group: "回响", title: "初来乍到", desc: "记录第一次播放", icon: "sparkle", unit: "plays", progress: allTotalPlays, target: 1 },
    { id: "hundred", group: "回响", title: "百首听众", desc: "累计播放 100 次", icon: "wave", unit: "plays", progress: allTotalPlays, target: 100 },
    { id: "thousand", group: "回响", title: "千曲行者", desc: "累计播放 1000 次", icon: "pulse", unit: "plays", progress: allTotalPlays, target: 1000 },
    { id: "loop", group: "回响", title: "单曲循环", desc: "同一首歌播放 10 次", icon: "queue", unit: "plays", progress: maxTrackCount, target: 10 },
    { id: "repeat25", group: "回响", title: "深度单曲", desc: "同一首歌播放 25 次", icon: "queue", unit: "plays", progress: maxTrackCount, target: 25 },
    { id: "tracks50", group: "探索", title: "听歌半百", desc: "听过 50 首不同的歌", icon: "prism", unit: "tracks", progress: allTracksSeen, target: 50 },
    { id: "explore", group: "探索", title: "广纳百歌", desc: "听过 20 首不同的歌", icon: "prism", unit: "tracks", progress: allTracksSeen, target: 20 },
    { id: "collector", group: "探索", title: "乐迷收藏", desc: "听过 10 位歌手", icon: "cover", unit: "artists", progress: allArtistsSeen, target: 10 },
    { id: "artists20", group: "探索", title: "群星环绕", desc: "听过 20 位歌手", icon: "cover", unit: "artists", progress: allArtistsSeen, target: 20 },
    { id: "album8", group: "探索", title: "专辑巡礼", desc: "听过 8 张专辑", icon: "grid", unit: "albums", progress: albumCount, target: 8 },
    { id: "hour", group: "时长", title: "一小时", desc: "累计聆听 1 小时", icon: "glow", unit: "seconds", progress: allTotalSeconds, target: 3600 },
    { id: "tenhours", group: "时长", title: "十小时", desc: "累计聆听 10 小时", icon: "badge", unit: "seconds", progress: allTotalSeconds, target: 36000 },
    { id: "fiftyhours", group: "时长", title: "半百时光", desc: "累计聆听 50 小时", icon: "glow", unit: "seconds", progress: allTotalSeconds, target: 180000 },
    { id: "daylong", group: "时长", title: "日夜相伴", desc: "累计聆听 24 小时", icon: "gauge", unit: "seconds", progress: allTotalSeconds, target: 86400 },
    { id: "streak3", group: "坚持", title: "三日之约", desc: "连续听歌 3 天", icon: "grid", unit: "days", progress: longestStreak, target: 3 },
    { id: "streak7", group: "坚持", title: "七日不断", desc: "连续听歌 7 天", icon: "sparkle", unit: "days", progress: longestStreak, target: 7 },
    { id: "streak30", group: "坚持", title: "月度常客", desc: "连续听歌 30 天", icon: "badge", unit: "days", progress: longestStreak, target: 30 },
    { id: "active", group: "坚持", title: "长情陪伴", desc: "累计活跃 30 天", icon: "sparkle", unit: "days", progress: allActiveDays, target: 30 },
    { id: "daily30", group: "坚持", title: "单日爆发", desc: "单日播放 30 次", icon: "pulse", unit: "plays", progress: maxDayPlays, target: 30 },
    { id: "weekend", group: "坚持", title: "周末玩家", desc: "周末累计播放 30 次", icon: "sun", unit: "plays", progress: weekendPlays, target: 30 },
    { id: "night", group: "时刻", title: "夜猫子", desc: "深夜 22–5 点听歌 10 次", icon: "opacity", unit: "plays", progress: nightPlays, target: 10 },
    { id: "morning", group: "时刻", title: "清晨耳朵", desc: "早晨 6–9 点听歌 10 次", icon: "sun", unit: "plays", progress: morningPlays, target: 10 },
    { id: "afternoon", group: "时刻", title: "午后旋律", desc: "午后 12–17 点听歌 20 次", icon: "wave", unit: "plays", progress: afternoonPlays, target: 20 },
    { id: "evening", group: "时刻", title: "华灯初上", desc: "傍晚 18–21 点听歌 30 次", icon: "glow", unit: "plays", progress: eveningPlays, target: 30 }
  ];
  const achievements = achDefs.map(function (a) {
    const progress = Math.max(0, Math.round(Number(a.progress) || 0));
    return {
      id: a.id, group: a.group, title: a.title, desc: a.desc, icon: a.icon, unit: a.unit,
      progress: progress, target: a.target, unlocked: progress >= a.target
    };
  });

  // 里程碑：定义顺序 + 是否解锁 + 解锁时间。
  const milestoneMap = {};
  for (const m of (Array.isArray(footprint.milestones) ? footprint.milestones : [])) {
    if (object(m) && m.id) milestoneMap[String(m.id)] = Number(m.at) || 0;
  }
  const milestones = FOOTPRINT_MILESTONES.map(function (def) {
    const at = milestoneMap[def.id] || 0;
    return { id: def.id, title: def.title, desc: def.desc, icon: def.icon, unlocked: at > 0, at: at };
  });

  // 目标与连续达成。
  const goals = footprintNormalizeGoals(footprint.goals);
  const todayCount = Math.round(Number(days[day]) || 0);
  const todaySeconds = footprintNum(secDays[day], 0);
  const yesterdayCount = Math.round(Number(days[yesterday]) || 0);
  const yesterdaySeconds = footprintNum(secDays[yesterday], 0);
  const dailyGoalOn = goals.dailyMinutes > 0 || goals.dailyPlays > 0;
  const dayMet = function (key) {
    if (!dailyGoalOn) return false;
    const p = Math.round(Number(days[key]) || 0);
    const s = Number(secDays[key]) || 0;
    if (goals.dailyMinutes > 0 && s < goals.dailyMinutes * 60 - 0.5) return false;
    if (goals.dailyPlays > 0 && p < goals.dailyPlays) return false;
    return true;
  };
  let goalStreak = 0;
  if (dailyGoalOn && (dayMet(day) || dayMet(yesterday))) {
    const startOffset = dayMet(day) ? 0 : 1;
    for (let i = startOffset; i < 400; i++) {
      if (dayMet(footprintDayKey(i))) goalStreak++;
      else break;
    }
  }
  let secRatio = 1;
  if (goals.dailyMinutes > 0) secRatio = Math.max(0, Math.min(1, todaySeconds / (goals.dailyMinutes * 60)));
  let playRatio = 1;
  if (goals.dailyPlays > 0) playRatio = Math.max(0, Math.min(1, todayCount / goals.dailyPlays));
  const goalDailyRatio = dailyGoalOn ? Math.min(secRatio, playRatio) : 0;
  const weekOffset = (new Date().getDay() + 6) % 7;
  let goalWeeklyPlays = 0;
  for (let i = 0; i <= weekOffset; i++) goalWeeklyPlays += Math.round(Number(days[footprintDayKey(i)]) || 0);
  const goalWeeklyRatio = goals.weeklyPlays > 0 ? Math.max(0, Math.min(1, goalWeeklyPlays / goals.weeklyPlays)) : 0;

  return {
    range: range,
    totalPlays: totalPlays,
    totalSeconds: totalSeconds,
    allPlays: allTotalPlays,
    allSeconds: allTotalSeconds,
    allActiveDays: allActiveDays,
    allTracksSeen: allTracksSeen,
    allArtistsSeen: allArtistsSeen,
    today: day,
    yesterday: yesterday,
    todayCount: todayCount,
    todaySeconds: todaySeconds,
    since: footprint.since || day,
    activeDays: activeDays,
    streak: streak,
    longestStreak: longestStreak,
    weekPlays: weekPlays,
    weekSeconds: footprintNum(weekSeconds, 0),
    prevWeekPlays: prevWeekPlays,
    prevWeekSeconds: footprintNum(prevWeekSeconds, 0),
    recentDays: recent,
    last30: last30,
    heatWeeks: heatWeeks,
    hours: hours,
    weekdays: weekdays,
    monthPlays: monthPlays,
    monthSeconds: footprintNum(monthSeconds, 0),
    prevMonthPlays: prevMonthPlays,
    prevMonthSeconds: footprintNum(prevMonthSeconds, 0),
    totalTracksSeen: totalTracksSeen,
    totalArtistsSeen: totalArtistsSeen,
    albums: albums,
    achievements: achievements,
    milestones: milestones,
    goals: {
      dailyMinutes: goals.dailyMinutes, dailyPlays: goals.dailyPlays, weeklyPlays: goals.weeklyPlays,
      todayCount: todayCount, todaySeconds: todaySeconds,
      dailyOn: dailyGoalOn, dailyMet: dailyGoalOn && dayMet(day), dailyRatio: goalDailyRatio,
      streak: goalStreak, weekPlays: goalWeeklyPlays, weeklyRatio: goalWeeklyRatio
    },
    tracks: tracks,
    artists: artists.slice(0, 10).map(function (a) {
      return { name: a.name, count: Number(a.count) || 0, seconds: footprintNum(a.seconds, 0), lastAt: Number(a.lastAt) || 0 };
    }),
    recent: recentList
  };
}

function installFootprint(ctx) {
  loadFootprint(ctx);
  footprintListenAt = Date.now();
  if (hasMethod(ctx.player, "on")) {
    // immediate=false：只记录真实的切歌事件；immediate=true 会在每次启动/启用插件时把当前已加载的歌曲误计一次播放。
    const reg = safeCall(ctx.player, "on", ["huawei-footprint", "trackchange", function (snapshot) {
      recordFootprint(snapshot);
    }, false], "听歌足迹监听");
    if (reg && typeof reg.dispose === "function") footprintHandles.push(reg);
  }
  footprintTimer = safeCall(ctx, "setTimer", ["huawei.footprint-flush", 15000, true, function () {
    flushFootprint();
  }], "听歌足迹落盘定时器");
  if (footprintTimer && typeof footprintTimer.dispose === "function") footprintHandles.push(footprintTimer);
  footprintListenTimer = safeCall(ctx, "setTimer", ["huawei.footprint-listen", 5000, true, function () {
    sampleFootprintListening();
  }], "听歌足迹时长采样");
  if (footprintListenTimer && typeof footprintListenTimer.dispose === "function") footprintHandles.push(footprintListenTimer);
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
    files: !!(ctx && ctx.files && hasMethod(ctx.files, "requestDirectory") && hasMethod(ctx.files, "requestFiles")),
    tasks: !!(ctx && ctx.tasks && hasMethod(ctx.tasks, "registerTask")),
    plugins: !!(ctx && ctx.plugins && hasMethod(ctx.plugins, "registerCommand")),
    navigation: !!(ui && ui.navigation && hasMethod(ui.navigation, "navigate")),
    footprints: true
  };
}

function hostGlassThemeActive(ctx) {
  const appearance = ctx && ctx.appearance ? ctx.appearance : null;
  if (!appearance) return false;
  let snap = null;
  try { snap = appearance.snapshot || null; } catch (error) { snap = null; }
  if (!object(snap)) return false;
  const selected = String(snap.selectedTheme == null ? "" : snap.selectedTheme);
  return selected.indexOf(THEME_ID) >= 0;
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
  if (hostGlassLease || hostGlassPending) return Promise.resolve();
  hostGlassPending = true;
  let op = null;
  try {
    op = api.setOverride("huawei.link-glass", {
      dark: {
        material: { floatingFrosted: true, blurSigma: 42, backdropFillOpacity: 0.68 },
        surface: { floating: 0.84, dialog: 0.94 },
        pageTransition: { enabled: true, durationMs: 180, mode: "out-in", easing: [0.22, 1, 0.36, 1], enterOpacity: 0, enterY: 4, leaveOpacity: 0, leaveY: -4 }
      },
      light: {
        material: { floatingFrosted: true, blurSigma: 42, backdropFillOpacity: 0.76 },
        surface: { floating: 0.9, dialog: 0.96 },
        pageTransition: { enabled: true, durationMs: 180, mode: "out-in", easing: [0.22, 1, 0.36, 1], enterOpacity: 0, enterY: 4, leaveOpacity: 0, leaveY: -4 }
      }
    }, 12);
  } catch (error) { op = null; }
  if (!op) { hostGlassPending = false; return Promise.resolve(); }
  return operationResult(op).then(function (lease) {
    hostGlassPending = false;
    const still = activeCtx === ctx && linkPrefs.hostGlassLink === true &&
      permissionGranted(ctx, "appearance") && hostGlassThemeActive(ctx);
    if (!still) {
      if (lease && typeof lease.dispose === "function") { try { lease.dispose(); } catch (error) {} }
      return;
    }
    if (lease) hostGlassLease = lease;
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

function registerFootprintBridges(ctx) {
  if (!hasMethod(ctx, "registerCommand")) return;
  const footReadCmd = safeCall(ctx, "registerCommand", ["huawei.footprint-read", function (args) {
    const rangeKey = object(args) && args.range ? args.range : "all";
    return footprintReport(rangeKey);
  }], "听歌足迹读取桥");
  if (footReadCmd && typeof footReadCmd.dispose === "function") footprintHandles.push(footReadCmd);
  const footClearCmd = safeCall(ctx, "registerCommand", ["huawei.footprint-clear", function (args) {
    const keepGoals = footprintNormalizeGoals(footprint.goals);
    footprint = emptyFootprint();
    footprint.goals = keepGoals;
    footprint.since = footprintToday();
    footprintListenAt = Date.now();
    footprintDirty = true;
    flushFootprint();
    return footprintReport(object(args) && args.range ? args.range : "all");
  }], "听歌足迹清空桥");
  if (footClearCmd && typeof footClearCmd.dispose === "function") footprintHandles.push(footClearCmd);
  const footDayCmd = safeCall(ctx, "registerCommand", ["huawei.footprint-day", function (args) {
    return footprintDayDetail(object(args) ? args.date : "");
  }], "听歌足迹当日详情桥");
  if (footDayCmd && typeof footDayCmd.dispose === "function") footprintHandles.push(footDayCmd);
  const footDetailCmd = safeCall(ctx, "registerCommand", ["huawei.footprint-detail", function (args) {
    return footprintDetail(object(args) ? args.kind : "", object(args) ? args.key : "");
  }], "听歌足迹档案详情桥");
  if (footDetailCmd && typeof footDetailCmd.dispose === "function") footprintHandles.push(footDetailCmd);
  const footGoalCmd = safeCall(ctx, "registerCommand", ["huawei.footprint-goal", function (args) {
    return setFootprintGoals(args);
  }], "听歌足迹目标设置桥");
  if (footGoalCmd && typeof footGoalCmd.dispose === "function") footprintHandles.push(footGoalCmd);
}

function enableFootprints(ctx) {
  if (!ctx || activeCtx !== ctx || footprintEnabled) return;
  footprintEnabled = true;
  footprintGeneration += 1;
  registerFootprintEntry(ctx);
  registerFootprintBackupCommands(ctx);
  registerFootprintBridges(ctx);
  installFootprint(ctx);
}

function disableFootprints() {
  flushFootprint();
  footprintEnabled = false;
  footprintGeneration += 1;
  for (const handle of footprintHandles)
    if (handle && typeof handle.dispose === "function") { try { handle.dispose(); } catch (error) {} }
  footprintHandles = [];
  footprintTimer = null;
  footprintListenTimer = null;
  footprintListenAt = 0;
  footprintDirty = false;
  footprint = emptyFootprint();
  footprintLoaded = false;
  footprintPending = [];
  footprintDb = null;
  footprintDbTried = false;
  pendingImports = {};
}

function syncFootprints(ctx) {
  if (!ctx || activeCtx !== ctx) return;
  const want = linkPrefs.footprints === true;
  if (want && !footprintEnabled) enableFootprints(ctx);
  else if (!want && footprintEnabled) disableFootprints();
}

function applyLinkEffects(ctx) {
  if (!ctx || activeCtx !== ctx) return Promise.resolve();
  syncNativeSurface(ctx);
  syncFootprints(ctx);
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
    // 宿主切换主题后，通知外观中心/联动页刷新状态（如果它正开着）。
    if (ctx.ui && ctx.ui.state && hasMethod(ctx.ui.state, "set")) {
      try { ctx.ui.state.set("huawei.link.hostChanged", Date.now()); } catch (error) {}
    }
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
      hostGlass: !!(hostGlassLease && hostGlassLease.active !== false),
      footprints: footprintEnabled
    },
    support: support,
    granted: {
      cover: permissionGranted(ctx, "cover"),
      appIcons: permissionGranted(ctx, "appIcons"),
      appearance: permissionGranted(ctx, "appearance"),
      localFiles: !!(ctx && ctx.files && hasMethod(ctx.files, "requestDirectory"))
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
}

// 听歌足迹改为外观中心开关控制：开启时注册侧栏/页面/快捷卡片/公共命令，关闭时全部释放。
function registerFootprintEntry(ctx) {
  const ui = ctx && ctx.ui ? ctx.ui : null;
  if (hasMethod(ui, "registerPage")) {
    const page = safeCall(ui, "registerPage", ["footprints", "qml/FootprintsPage.qml"], "注册听歌足迹页");
    if (page && typeof page.dispose === "function") footprintHandles.push(page);
  }
  if (hasMethod(ui, "registerSidebarItem")) {
    const side = safeCall(ui, "registerSidebarItem", ["huawei-footprints", {
      title: "听歌足迹",
      icon: "clock",
      pageId: "footprints",
      section: "plugins",
      order: 11
    }], "注册听歌足迹侧栏");
    if (side && typeof side.dispose === "function") footprintHandles.push(side);
  }
  if (hasMethod(ui, "registerShortcutCard")) {
    const footCard = safeCall(ui, "registerShortcutCard", ["huawei.card-footprints", {
      title: "听歌足迹",
      icon: "clock",
      pageId: "footprints",
      section: "plugins",
      order: 12
    }], "听歌足迹快捷卡片");
    if (footCard && typeof footCard.dispose === "function") footprintHandles.push(footCard);
  }
  const registry = ctx && ctx.plugins ? ctx.plugins : null;
  if (registry && hasMethod(registry, "registerCommand")) {
    const defs = [
      ["open-footprints", function () {
        try {
          if (ctx.ui && typeof ctx.ui.navigate === "function") ctx.ui.navigate("footprints", {});
        } catch (error) {}
        return { ok: true };
      }, { title: "打开听歌足迹", description: "打开华为音乐的听歌足迹页" }],
      ["get-footprint-summary", function () {
        return {
          totalPlays: footprint.totalPlays,
          totalSeconds: footprint.totalSeconds,
          activeDays: Object.keys(footprint.days || {}).length,
          tracksSeen: Math.max(Number(footprint.totalTracksSeen) || 0, (footprint.tracks || []).length),
          artistsSeen: Math.max(Number(footprint.totalArtistsSeen) || 0, (footprint.artists || []).length),
          since: footprint.since || "",
          goals: footprintNormalizeGoals(footprint.goals)
        };
      }, { title: "读取听歌足迹摘要", description: "返回总播放次数、聆听时长与活跃天数" }]
    ];
    for (const item of defs) {
      const handle = safeCall(registry, "registerCommand", [item[0], "1.0.0", item[1], item[2]], "公共命令 " + item[0]);
      if (handle && typeof handle.dispose === "function") footprintHandles.push(handle);
    }
  }
}

// ── 1.2.3 · 听歌足迹 2.1：JSON/CSV 导出、JSON 预览与合并/覆盖恢复、任务中心 ──
const FOOTPRINT_BACKUP_FORMAT = "huawei-music-footprint-backup";

function footprintSummaryOf(data) {
  const src = normalizeFootprint(data);
  const dayKeys = Object.keys(src.days || {}).sort();
  return {
    totalPlays: src.totalPlays,
    totalSeconds: src.totalSeconds,
    activeDays: dayKeys.length,
    tracksSeen: Math.max(Number(src.totalTracksSeen) || 0, (src.tracks || []).length),
    artistsSeen: Math.max(Number(src.totalArtistsSeen) || 0, (src.artists || []).length),
    since: src.since || (dayKeys.length ? dayKeys[0] : ""),
    firstDay: dayKeys.length ? dayKeys[0] : "",
    lastDay: dayKeys.length ? dayKeys[dayKeys.length - 1] : "",
    goals: footprintNormalizeGoals(src.goals)
  };
}

function csvCell(value) {
  let text = value == null ? "" : String(value);
  if (/[",\r\n]/.test(text)) text = '"' + text.replace(/"/g, '""') + '"';
  return text;
}
function csvRow(cells) {
  const out = [];
  for (const cell of cells) out.push(csvCell(cell));
  return out.join(",");
}

function footprintCsvText(data) {
  const src = normalizeFootprint(data);
  const lines = [];
  lines.push(csvRow(["华为音乐听歌足迹导出", new Date().toISOString()]));
  lines.push("");
  lines.push(csvRow(["概览", "数值"]));
  lines.push(csvRow(["累计播放次数", src.totalPlays]));
  lines.push(csvRow(["累计聆听时长（秒）", Math.round(src.totalSeconds)]));
  lines.push(csvRow(["累计聆听时长（分钟）", Math.round(src.totalSeconds / 60)]));
  lines.push(csvRow(["活跃天数", Object.keys(src.days || {}).length]));
  lines.push(csvRow(["记录起始日", src.since || ""]));
  lines.push(csvRow(["累计听过歌曲", Math.max(Number(src.totalTracksSeen) || 0, (src.tracks || []).length)]));
  lines.push(csvRow(["累计听过歌手", Math.max(Number(src.totalArtistsSeen) || 0, (src.artists || []).length)]));
  lines.push("");
  lines.push(csvRow(["歌曲榜", "歌手", "专辑", "播放次数", "聆听时长（秒）"]));
  for (const t of (src.tracks || []).slice(0, 60))
    lines.push(csvRow([t.title, t.artist, t.album, t.count, Math.round(Number(t.seconds) || 0)]));
  lines.push("");
  lines.push(csvRow(["歌手榜", "播放次数", "聆听时长（秒）"]));
  for (const a of (src.artists || []).slice(0, 80))
    lines.push(csvRow([a.name, a.count, Math.round(Number(a.seconds) || 0)]));
  lines.push("");
  lines.push(csvRow(["日期", "播放次数", "聆听时长（秒）"]));
  const days = Object.keys(src.days || {}).sort();
  for (const day of days)
    lines.push(csvRow([day, src.days[day] || 0, Math.round(Number((src.secondsByDay || {})[day]) || 0)]));
  return "\ufeff" + lines.join("\r\n") + "\r\n";
}

function beginFootTask(ctx, id, name) {
  if (!ctx || !ctx.tasks || !hasMethod(ctx.tasks, "registerTask")) return null;
  try {
    return ctx.tasks.registerTask(id, {
      name: name,
      status: "pending",
      priority: 8,
      retention: {
        completed: { mode: "auto", delayMs: 2800 },
        error: { mode: "manual" },
        aborted: { mode: "auto", delayMs: 1200 }
      }
    });
  } catch (error) { return null; }
}
function patchTask(task, percent, label) {
  if (!task || typeof task.update !== "function") return;
  try { task.update({ progress: { percent: Math.max(0, Math.min(100, Math.round(percent))), label: label || "" } }); } catch (error) {}
}
function finishTask(task, status, label) {
  if (!task || typeof task.finish !== "function") return;
  try {
    const patch = status === "completed"
      ? { progress: { percent: 100, label: label || "已完成" } }
      : { error: label || "操作失败" };
    task.finish(status, patch);
  } catch (error) {}
}

function childFile(base, name) {
  const ref = object(base) ? base : {};
  return {
    grantId: String(ref.grantId || ""),
    revision: String(ref.revision || ""),
    path: name
  };
}

function footprintExportBackup(ctx) {
  if (!ctx || ctx !== activeCtx) return Promise.resolve({ ok: false, error: "inactive", message: "插件尚未就绪。" });
  const gen = footprintGeneration;
  const files = ctx.files;
  if (!hasMethod(files, "requestDirectory") || !hasMethod(files, "writeText"))
    return Promise.resolve({ ok: false, error: "unsupported", message: "当前宿主版本不支持文件导出。" });
  let req = null;
  try {
    req = files.requestDirectory({ purpose: "导出华为音乐听歌足迹备份", access: "read-write", persist: false });
  } catch (error) { req = null; }
  return operationOutcome(req).then(function (sel) {
    if (!footprintEnabled || gen !== footprintGeneration || ctx !== activeCtx)
      return { ok: false, canceled: true, error: "inactive" };
    const dir = sel && sel.ok && sel.result && sel.result.directory ? sel.result.directory : null;
    if (!dir) {
      if (sel && sel.canceled) return { ok: false, canceled: true };
      return { ok: false, error: "dialog", message: sel && sel.error ? sel.error : "未能打开文件夹选择框。" };
    }
    const task = beginFootTask(ctx, "huawei.footprint-export", "导出听歌足迹备份");
    if (task) { try { task.start({ progress: { percent: 10, label: "正在整理备份数据" } }); } catch (error) {} }
    const base = dir.file || { grantId: dir.id || "", revision: dir.revision || "", path: "" };
    const stamp = footprintToday();
    const jsonName = "huawei-footprint-" + stamp + ".json";
    const csvName = "huawei-footprint-" + stamp + ".csv";
    const payload = {
      format: FOOTPRINT_BACKUP_FORMAT,
      version: 1,
      exportedAt: new Date().toISOString(),
      pluginVersion: "1.2.3",
      summary: footprintSummaryOf(footprint),
      data: JSON.parse(JSON.stringify(footprint))
    };
    patchTask(task, 35, "正在写入 JSON 备份");
    let writeJson = null;
    try {
      writeJson = files.writeText(childFile(base, jsonName), JSON.stringify(payload, null, 2), { conflict: "replace", encoding: "utf-8" });
    } catch (error) { writeJson = null; }
    return operationOutcome(writeJson).then(function (first) {
      if (!first.ok) throw new Error(first.error || "写入 JSON 备份失败");
      if (!footprintEnabled || gen !== footprintGeneration || ctx !== activeCtx) {
        finishTask(task, "aborted", "插件已停用");
        return { ok: false, canceled: true, error: "inactive" };
      }
      patchTask(task, 72, "正在写入 CSV 报表");
      let writeCsv = null;
      try {
        writeCsv = files.writeText(childFile(base, csvName), footprintCsvText(footprint), { conflict: "replace", encoding: "utf-8" });
      } catch (error) { writeCsv = null; }
      return operationOutcome(writeCsv).then(function (second) {
        if (!second.ok) throw new Error(second.error || "写入 CSV 报表失败");
        finishTask(task, "completed", "已导出 " + jsonName + " 与 " + csvName);
        if (hasMethod(ctx.toast, "success"))
          safeCall(ctx.toast, "success", ["已导出听歌足迹备份（JSON + CSV）", { title: "华为音乐" }], "提示");
        return {
          ok: true,
          jsonName: jsonName,
          csvName: csvName,
          folder: dir.displayPath || dir.name || "",
          summary: footprintSummaryOf(footprint)
        };
      });
    });
  }).catch(function (error) {
    return { ok: false, error: "io", message: error && error.message ? error.message : "导出失败，未写入完整备份。" };
  }).then(function (result) {
    if (result && result.ok !== true && result.canceled !== true) {
      // 任务失败时尽量把用户可见错误挂到任务中心（任务句柄已在闭包里，这里只补 toast）。
      if (ctx && hasMethod(ctx.toast, "warning"))
        safeCall(ctx.toast, "warning", [result.message || "导出失败", { title: "华为音乐" }], "提示");
    }
    return result;
  });
}

function prunePendingImports() {
  const cutoff = Date.now() - 15 * 60 * 1000;
  for (const token of Object.keys(pendingImports)) {
    if (!pendingImports[token] || pendingImports[token].at < cutoff) delete pendingImports[token];
  }
}

function footprintImportRead(ctx) {
  if (!ctx || ctx !== activeCtx) return Promise.resolve({ ok: false, error: "inactive", message: "插件尚未就绪。" });
  const gen = footprintGeneration;
  const files = ctx.files;
  if (!hasMethod(files, "requestFiles") || !hasMethod(files, "readText"))
    return Promise.resolve({ ok: false, error: "unsupported", message: "当前宿主版本不支持文件导入。" });
  let req = null;
  try {
    req = files.requestFiles({
      purpose: "选择华为音乐听歌足迹备份",
      access: "read",
      persist: false,
      multiple: false,
      filters: [{ name: "听歌足迹 JSON 备份", extensions: ["json"] }]
    });
  } catch (error) { req = null; }
  return operationOutcome(req).then(function (sel) {
    if (!footprintEnabled || gen !== footprintGeneration || ctx !== activeCtx)
      return { ok: false, canceled: true, error: "inactive" };
    const grant = sel && sel.ok && sel.result && Array.isArray(sel.result.files) ? sel.result.files[0] : null;
    if (!grant || !grant.file) {
      if (sel && sel.canceled) return { ok: false, canceled: true };
      return { ok: false, error: "dialog", message: sel && sel.error ? sel.error : "未能打开文件选择框。" };
    }
    let readOp = null;
    try { readOp = files.readText(grant.file, { encoding: "utf-8", maxBytes: 8 * 1024 * 1024 }); } catch (error) { readOp = null; }
    return operationOutcome(readOp).then(function (read) {
      if (!footprintEnabled || gen !== footprintGeneration || ctx !== activeCtx)
        return { ok: false, canceled: true, error: "inactive" };
      if (!read.ok || !read.result) return { ok: false, error: "read", message: read.error || "读取备份文件失败。" };
      const text = String(read.result.text || "").replace(/^\ufeff/, "");
      let parsed = null;
      try { parsed = JSON.parse(text); } catch (error) { parsed = null; }
      if (!object(parsed)) return { ok: false, error: "parse", message: "这个文件不是有效的 JSON 备份。" };
      const raw = parsed.format === FOOTPRINT_BACKUP_FORMAT ? parsed.data : (object(parsed.data) && !("totalPlays" in parsed) ? parsed.data : parsed);
      if (!object(raw) || (typeof raw.totalPlays !== "number" && !object(raw.days) && !Array.isArray(raw.tracks)))
        return { ok: false, error: "format", message: "这个 JSON 不是华为音乐听歌足迹备份。" };
      const normalized = normalizeFootprint(raw);
      const summary = footprintSummaryOf(normalized);
      if (!(summary.totalPlays > 0) && !(summary.activeDays > 0))
        return { ok: false, error: "empty", message: "备份里没有可恢复的听歌足迹数据。" };
      prunePendingImports();
      importSeq += 1;
      const token = "imp-" + Date.now() + "-" + importSeq;
      pendingImports[token] = {
        data: normalized,
        fileName: String(grant.name || "听歌足迹备份"),
        at: Date.now()
      };
      return {
        ok: true,
        token: token,
        fileName: String(grant.name || "听歌足迹备份"),
        backup: summary
      };
    });
  }).catch(function (error) {
    return { ok: false, error: "io", message: error && error.message ? error.message : "读取备份失败。" };
  });
}

function mergeFootprintDaily(a, b) {
  const out = {};
  const keys = {};
  if (object(a)) for (const key of Object.keys(a)) keys[key] = true;
  if (object(b)) for (const key of Object.keys(b)) keys[key] = true;
  for (const key of Object.keys(keys)) {
    const left = object(a) && object(a[key]) ? a[key] : null;
    const right = object(b) && object(b[key]) ? b[key] : null;
    if (!left) { out[key] = JSON.parse(JSON.stringify(right)); continue; }
    if (!right) { out[key] = JSON.parse(JSON.stringify(left)); continue; }
    const entry = {
      plays: Math.max(Number(left.plays) || 0, Number(right.plays) || 0),
      seconds: Math.max(Number(left.seconds) || 0, Number(right.seconds) || 0),
      hours: zeroArray(24),
      tracks: []
    };
    for (let i = 0; i < 24; i++)
      entry.hours[i] = Math.max(Number(left.hours && left.hours[i]) || 0, Number(right.hours && right.hours[i]) || 0);
    const byId = {};
    for (const src of [left.tracks || [], right.tracks || []]) {
      for (const item of src) {
        if (!object(item) || !item.id) continue;
        const id = String(item.id);
        const cur = byId[id] || { id: id, title: "", artist: "", album: "", count: 0, seconds: 0 };
        if (!cur.title && item.title) cur.title = String(item.title);
        if (!cur.artist && item.artist) cur.artist = String(item.artist);
        if (!cur.album && item.album) cur.album = String(item.album);
        cur.count = Math.max(cur.count, Math.round(Number(item.count) || 0));
        cur.seconds = Math.max(cur.seconds, footprintNum(item.seconds, 1));
        byId[id] = cur;
      }
    }
    entry.tracks = Object.keys(byId).map(function (id) { return byId[id]; });
    entry.tracks.sort(function (x, y) { return (y.count - x.count) || (y.seconds - x.seconds); });
    if (entry.tracks.length > FOOTPRINT_DAY_TRACK_LIMIT) entry.tracks.length = FOOTPRINT_DAY_TRACK_LIMIT;
    out[key] = entry;
  }
  const sorted = Object.keys(out).sort();
  while (sorted.length > FOOTPRINT_DAY_LIMIT) delete out[sorted.shift()];
  return out;
}

function mergeFootprint(current, incoming) {
  const a = normalizeFootprint(current);
  const b = normalizeFootprint(incoming);
  const out = emptyFootprint();
  out.totalPlays = Math.max(a.totalPlays, b.totalPlays);
  out.totalSeconds = Math.max(a.totalSeconds, b.totalSeconds);
  out.since = a.since && b.since ? (a.since <= b.since ? a.since : b.since) : (a.since || b.since);
  for (let i = 0; i < 24; i++) out.hours[i] = Math.max(a.hours[i] || 0, b.hours[i] || 0);
  for (let i = 0; i < 7; i++) out.weekdays[i] = Math.max(a.weekdays[i] || 0, b.weekdays[i] || 0);
  const dayKeys = {};
  for (const src of [a, b]) for (const key of Object.keys(src.days || {})) dayKeys[key] = true;
  for (const key of Object.keys(dayKeys)) {
    const maxPlays = Math.max(Number(a.days[key]) || 0, Number(b.days[key]) || 0);
    if (maxPlays > 0) out.days[key] = maxPlays;
    const maxSec = Math.max(Number(a.secondsByDay[key]) || 0, Number(b.secondsByDay[key]) || 0);
    if (maxSec > 0) out.secondsByDay[key] = maxSec;
  }
  const trackMap = {};
  for (const src of [a.tracks || [], b.tracks || []]) {
    for (const item of src) {
      if (!object(item) || !item.id) continue;
      const id = String(item.id);
      const cur = trackMap[id] || {
        id: id, title: String(item.title || ""), artist: String(item.artist || ""), album: String(item.album || ""),
        count: 0, lastAt: 0, firstAt: 0, seconds: 0, durationMs: 0
      };
      if (!cur.title && item.title) cur.title = String(item.title);
      if (!cur.artist && item.artist) cur.artist = String(item.artist);
      if (!cur.album && item.album) cur.album = String(item.album);
      cur.count = Math.max(cur.count, Number(item.count) || 0);
      cur.seconds = Math.max(cur.seconds, Number(item.seconds) || 0);
      cur.durationMs = Math.max(cur.durationMs, Number(item.durationMs) || 0);
      cur.lastAt = Math.max(cur.lastAt, Number(item.lastAt) || 0);
      const first = Number(item.firstAt) || Number(item.lastAt) || 0;
      if (first > 0 && (!cur.firstAt || first < cur.firstAt)) cur.firstAt = first;
      trackMap[id] = cur;
    }
  }
  out.tracks = Object.keys(trackMap).map(function (id) { return trackMap[id]; });
  out.tracks.sort(function (x, y) { return (y.count - x.count) || (y.seconds - x.seconds) || (y.lastAt - x.lastAt); });
  if (out.tracks.length > 60) out.tracks.length = 60;
  out.totalTracksSeen = Math.max(a.totalTracksSeen || 0, b.totalTracksSeen || 0, out.tracks.length);
  const artistMap = {};
  for (const src of [a.artists || [], b.artists || []]) {
    for (const item of src) {
      if (!object(item) || !item.name) continue;
      const name = String(item.name);
      const cur = artistMap[name] || { name: name, count: 0, seconds: 0, lastAt: 0 };
      cur.count = Math.max(cur.count, Number(item.count) || 0);
      cur.seconds = Math.max(cur.seconds, Number(item.seconds) || 0);
      cur.lastAt = Math.max(cur.lastAt, Number(item.lastAt) || 0);
      artistMap[name] = cur;
    }
  }
  out.artists = Object.keys(artistMap).map(function (name) { return artistMap[name]; });
  out.artists.sort(function (x, y) { return (y.count - x.count) || (y.seconds - x.seconds) || (y.lastAt - x.lastAt); });
  if (out.artists.length > 80) out.artists.length = 80;
  out.totalArtistsSeen = Math.max(a.totalArtistsSeen || 0, b.totalArtistsSeen || 0, out.artists.length);
  const recentSeen = {};
  for (const src of [a.recent || [], b.recent || []]) {
    for (const item of src) {
      if (!object(item) || !item.title) continue;
      const key = String(item.id || "") + "|" + String(item.at || 0) + "|" + String(item.day || "");
      if (!recentSeen[key]) recentSeen[key] = {
        id: String(item.id || ""), title: String(item.title), artist: String(item.artist || ""),
        album: String(item.album || ""), day: typeof item.day === "string" ? item.day : "", at: Number(item.at) || 0
      };
    }
  }
  out.recent = Object.keys(recentSeen).map(function (key) { return recentSeen[key]; });
  out.recent.sort(function (x, y) { return (y.at || 0) - (x.at || 0); });
  if (out.recent.length > 40) out.recent.length = 40;
  if ((b.lastAt || 0) > (a.lastAt || 0)) {
    out.lastAt = b.lastAt; out.lastId = b.lastId; out.lastArtist = b.lastArtist;
  } else {
    out.lastAt = a.lastAt; out.lastId = a.lastId; out.lastArtist = a.lastArtist;
  }
  out.daily = mergeFootprintDaily(a.daily, b.daily);
  out.goals = a.goals; // 合并保留当前目标，不把旧备份的目标覆盖回来
  const msMap = {};
  for (const src of [a.milestones || [], b.milestones || []]) {
    for (const item of src) {
      if (!object(item) || !item.id) continue;
      const id = String(item.id);
      const at = Math.max(0, Number(item.at) || 0);
      if (!msMap[id]) msMap[id] = { id: id, at: at };
      else if (at > 0 && (!msMap[id].at || at < msMap[id].at)) msMap[id].at = at;
    }
  }
  out.milestones = Object.keys(msMap).map(function (id) { return msMap[id]; });
  const normalized = normalizeFootprint(out);
  if (normalized.totalPlays < (out.days ? Object.keys(out.days).length : 0)) {
    // 不用额外逻辑：normalize 已保留原始次数，这里只确保不出现负数。
  }
  return normalized;
}

function footprintImportApply(ctx, args) {
  if (!ctx || ctx !== activeCtx) return Promise.resolve({ ok: false, error: "inactive", message: "插件尚未就绪。" });
  const gen = footprintGeneration;
  prunePendingImports();
  const token = object(args) ? String(args.token || "") : "";
  const mode = object(args) && args.mode === "merge" ? "merge" : "replace";
  const pending = token && pendingImports[token] ? pendingImports[token] : null;
  if (!pending) return Promise.resolve({ ok: false, error: "expired", message: "导入预览已过期，请重新选择备份文件。" });
  const task = beginFootTask(ctx, "huawei.footprint-import", mode === "merge" ? "合并听歌足迹备份" : "恢复听歌足迹备份");
  if (task) { try { task.start({ progress: { percent: 20, label: mode === "merge" ? "正在合并数据" : "正在恢复数据" } }); } catch (error) {} }
  // 覆盖恢复前在插件私有存储里保留一份恢复前快照，防止误操作无处回头。
  let snapshotOp = null;
  try {
    snapshotOp = ctx.io.writeValue("footprint.before-import", {
      at: Date.now(),
      mode: mode,
      source: pending.fileName,
      data: JSON.parse(JSON.stringify(footprint))
    });
  } catch (error) { snapshotOp = null; }
  return (snapshotOp ? operationOutcome(snapshotOp) : Promise.resolve({ ok: true })).then(function () {
    if (activeCtx !== ctx || !footprintEnabled || gen !== footprintGeneration) {
      finishTask(task, "aborted", "插件已停用");
      return { ok: false, error: "inactive", message: "插件已停用，未应用恢复。" };
    }
    const snapshotTake = function () { return JSON.parse(JSON.stringify(footprint)); };
    const before = snapshotTake();
    let next = null;
    try {
      next = mode === "merge" ? mergeFootprint(footprint, pending.data) : normalizeFootprint(pending.data);
    } catch (error) { next = null; }
    if (!next) {
      finishTask(task, "error", "备份数据无法应用");
      return { ok: false, error: "apply", message: "备份数据无法应用。" };
    }
    if (!next.since) next.since = footprintToday();
    footprint = next;
    footprintLoaded = true;
    footprintListenAt = Date.now();
    footprintDirty = true;
    flushFootprint();
    delete pendingImports[token];
    patchTask(task, 90, "正在写入本机存储");
    finishTask(task, "completed", mode === "merge" ? "已合并听歌足迹备份" : "已恢复听歌足迹备份");
    if (hasMethod(ctx.toast, "success"))
      safeCall(ctx.toast, "success", [mode === "merge" ? "已合并听歌足迹备份" : "已从备份恢复听歌足迹", { title: "华为音乐" }], "提示");
    return {
      ok: true,
      mode: mode,
      summary: footprintSummaryOf(footprint),
      before: footprintSummaryOf(before),
      report: footprintReport("all")
    };
  }).catch(function (error) {
    finishTask(task, "error", error && error.message ? error.message : "恢复失败");
    return { ok: false, error: "io", message: error && error.message ? error.message : "恢复失败。" };
  });
}

function registerFootprintBackupCommands(ctx) {
  if (!hasMethod(ctx, "registerCommand")) return;
  const exportCmd = safeCall(ctx, "registerCommand", ["huawei.footprint-export", function () {
    return footprintExportBackup(ctx);
  }], "听歌足迹导出桥");
  if (exportCmd && typeof exportCmd.dispose === "function") footprintHandles.push(exportCmd);
  const importReadCmd = safeCall(ctx, "registerCommand", ["huawei.footprint-import-read", function () {
    return footprintImportRead(ctx);
  }], "听歌足迹导入预览桥");
  if (importReadCmd && typeof importReadCmd.dispose === "function") footprintHandles.push(importReadCmd);
  const importApplyCmd = safeCall(ctx, "registerCommand", ["huawei.footprint-import-apply", function (args) {
    return footprintImportApply(ctx, args);
  }], "听歌足迹导入恢复桥");
  if (importApplyCmd && typeof importApplyCmd.dispose === "function") footprintHandles.push(importApplyCmd);
}

// 插件页设置入口：外观中心唯一入口（不再注册侧栏独立页面）。
// 听歌足迹的页面与侧栏由外观中心「听歌足迹」开关动态注册/释放。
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
    ["appIcons", "可选将宿主窗口与托盘图标替换为华为红图标（默认关闭，可恢复）", function () { syncAppIcons(activeCtx); }]
    // 注意：localFiles 是 manifest capability（经 ctx.files 原生选择框按需授权），不属于 ResourceCapability，不能放进 permissions.request。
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

function activate(ctx) {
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
  themeLease = safeCall(appearance, "registerTheme", [THEME_DEFINITION], "主题注册");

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

  // 1.2.3：歌曲右键菜单（下一首播放 / 添加到候播队列）与外观中心/听歌足迹的读写桥。
  if (hasMethod(ctx, "registerCommand")) {
    // 1.2.3 · 外观中心 / 听歌足迹页面的读写桥。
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
  registerPages(ctx);
  registerLyricEffect(ctx);
}

function deactivate() {
  disableFootprints();
  if (hostGlassThemeConn) hostGlassThemeConn();
  hostGlassThemeConn = null;
  if (coverFallbackLease && typeof coverFallbackLease.dispose === "function") {
    try { coverFallbackLease.dispose(); } catch (error) {}
  }
  coverFallbackLease = null;
  coverFallbackPending = false;
  if (appIconLease && typeof appIconLease.dispose === "function") {
    try { appIconLease.dispose(); } catch (error) {}
  }
  appIconLease = null;
  appIconPending = false;
  if (hostGlassLease && typeof hostGlassLease.dispose === "function") {
    try { hostGlassLease.dispose(); } catch (error) {}
  }
  hostGlassLease = null;
  hostGlassPending = false;
  for (const handle of shortcutCardHandles)
    if (handle && typeof handle.dispose === "function") { try { handle.dispose(); } catch (error) {} }
  shortcutCardHandles = [];
  for (const handle of publicCommandHandles)
    if (handle && typeof handle.dispose === "function") { try { handle.dispose(); } catch (error) {} }
  publicCommandHandles = [];
  linkLoaded = false;
  linkMessage = "";
  linkPrefs = Object.assign({}, HOST_LINK_DEFAULTS);
  linkLoadPromise = Promise.resolve();
  activeCtx = null;
  if (themeLease && typeof themeLease.dispose === "function") themeLease.dispose();
  if (skinLease && typeof skinLease.dispose === "function") skinLease.dispose();
  for (const handle of styleHandles)
    if (handle && typeof handle.dispose === "function") handle.dispose();
  styleHandles = [];
  if (styleBatch && typeof styleBatch.dispose === "function") {
    try { styleBatch.dispose(); } catch (error) {}
  }
  styleBatch = null;
  if (nativeSurfaceLease && typeof nativeSurfaceLease.dispose === "function") {
    try { nativeSurfaceLease.dispose(); } catch (error) {}
  }
  nativeSurfaceLease = null;
  if (miniAmbientLease && typeof miniAmbientLease.dispose === "function") miniAmbientLease.dispose();
  miniAmbientLease = null;
  for (const handle of bridgeHandles)
    if (handle && typeof handle.dispose === "function") handle.dispose();
  bridgeHandles = [];
  themeLease = null;
  skinLease = null;
}

export { activate, deactivate };
