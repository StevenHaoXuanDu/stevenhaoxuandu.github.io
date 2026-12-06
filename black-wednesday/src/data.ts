/**
 * Timeline locked to SLOW MOTION (CASTLE. Remix): 104 BPM, the song's main drop at 2:25.
 * Shots are authored in their own "authored seconds"; `warp` maps real local time → authored
 * time so key moments land on bar lines. Captions use authored time too.
 */
export const BPM = 104;
export const BEAT = 60 / BPM;
export const BAR = BEAT * 4;
/** First downbeat of the song in video time (see scripts/make_mix.py). */
export const GRID_START = 145 - 131.571 + 0.033;
export const bar = (n: number) => GRID_START + n * BAR;
export const DROP = bar(57); // 145.000
export const DROP_END = bar(81); // 200.38: outro starts
export const SHATTER = bar(78);
export const JUGULAR = bar(39);
export const FIFTEEN = bar(71);

/** Song sections in video time, used for decoration intensity. */
export const SECTIONS: { from: number; to: number; name: string; energy: number }[] = [
  { from: 0, to: bar(0), name: "cold", energy: 0 },
  { from: bar(0), to: bar(8), name: "intro", energy: 0.25 },
  { from: bar(8), to: bar(24), name: "verse", energy: 0.6 },
  { from: bar(24), to: bar(32), name: "breakdown", energy: 0.35 },
  { from: bar(32), to: bar(48), name: "groove", energy: 0.75 },
  { from: bar(48), to: bar(56), name: "break", energy: 0.5 },
  { from: bar(56), to: bar(57), name: "gap", energy: 0.1 },
  { from: bar(57), to: bar(81), name: "drop", energy: 1 },
  { from: bar(81), to: 240, name: "outro", energy: 0.15 },
];
export const sectionAt = (t: number) => SECTIONS.find((s) => t >= s.from && t < s.to) ?? SECTIONS[SECTIONS.length - 1];

export type Shot = {
  id: string;
  from: number;
  to: number;
  /** [real local seconds, authored seconds] anchors; the last one should be [to-from, authored length]. */
  warp: [number, number][];
  captions: [number, string][];
};

const B = BAR;

export const SHOTS: Shot[] = [
  { id: "S01", from: 0, to: bar(-3), warp: [[0, 0], [bar(-3), 6]], captions: [[0.4, "1992年9月16日。"], [3.0, "伦敦。"]] },
  { id: "S02", from: bar(-3), to: bar(0), warp: [[0, 0], [3 * B, 6]], captions: [[0.3, "一个出生在布达佩斯的金融家，"], [3.2, "在不到二十四小时里，"]] },
  { id: "S03", from: bar(0), to: bar(2), warp: [[0, 0], [B, 4.5], [2 * B, 6]], captions: [[0.2, "击穿了一家近三百年历史的中央银行的防线。"], [3.2, "逼一个老牌帝国，当着全世界的面，低头认输。"]] },
  { id: "S04", from: bar(2), to: bar(5), warp: [[0, 0], [B - 0.3, 3.1], [B, 3.5], [3 * B, 7]], captions: [[0.2, "而他自己，赚走了十亿美元。"], [3.6, "他叫，乔治·索罗斯。"]] },
  { id: "S05", from: bar(5), to: bar(8), warp: [[0, 0], [B, 3.0], [3 * B, 10]], captions: [[0.3, "故事要从两年前说起。"], [2.6, "1990年10月，英国加入欧洲汇率机制——ERM。"], [6.0, "想融入欧洲，就得先交出一样东西——汇率的自由。"]] },
  { id: "S06", from: bar(8), to: bar(12), warp: [[0, 0.5], [B, 3.0], [2 * B, 4.0], [3 * B, 6.0], [4 * B, 10]], captions: [[0.5, "英镑被锁定在：1英镑兑2.95德国马克。"], [3.0, "上下只允许浮动6%。往上，是3.132。"], [5.6, "往下，是一条生死线——2.778。"]] },
  { id: "S07", from: bar(12), to: bar(16), warp: [[0, 0], [2 * B, 5.0], [4 * B, 8]], captions: [[0.2, "跌到这里，英格兰银行就必须不计代价，买入英镑。"], [3.0, "这是承诺，也是枷锁。"], [5.0, "而就在同一个月，两德统一。"]] },
  { id: "S08", from: bar(16), to: bar(20), warp: [[0, 0], [4 * B, 10]], captions: [[0.2, "为了压住统一带来的通胀，德国央行一再加息，马克越来越硬。"], [4.2, "而英国，正陷在衰退里——房价下跌，失业攀升。"], [7.8, "它需要降息，需要一个更便宜的英镑。"]] },
  { id: "S09", from: bar(20), to: bar(24), warp: [[0, 0], [2 * B, 6.0], [4 * B, 12]], captions: [[0.2, "但首相梅杰和财政大臣拉蒙特，一步不退。"], [3.5, "不贬值，不退出。"], [6.0, "一个被严重高估的汇率，就这样摆在了全世界面前——"], [9.0, "像一颗拧好了倒计时的炸弹。"]] },
  { id: "S10", from: bar(24), to: bar(28), warp: [[0, 0], [B, 3.0], [2 * B, 5.5], [4 * B, 10]], captions: [[0.3, "大西洋对岸，纽约。量子基金。"], [3.0, "索罗斯，和他的首席操盘手斯坦利·德鲁肯米勒，"], [6.3, "看见了这颗炸弹。"]] },
  { id: "S11", from: bar(28), to: bar(32), warp: [[0, 0], [2 * B, 3.8], [4 * B, 10]], captions: [[0.2, "他们看到的，是一场几乎不会输的赌局。"], [3.8, "英镑被死死压在区间底部，几乎不可能暴涨。"], [7.4, "做空它，就算判断错了，最多赔掉一点利差。"]] },
  { id: "S12", from: bar(32), to: bar(36), warp: [[0, 0.98], [2 * B, 6.0], [4 * B, 10]], captions: [[0.98, "可一旦2.778失守，英镑就会自由落体。"], [3.2, "输，是小钱。赢，是天文数字。"], [6.0, "这样的牌，一辈子可能只有一次。"]] },
  { id: "S13", from: bar(36), to: bar(40), warp: [[0, 0], [B, 2.0], [3 * B - BEAT, 5.5], [3 * B, 6.0], [4 * B, 8]], captions: [[0.2, "德鲁肯米勒准备押上15亿美元。"], [2.6, "索罗斯听完，只说了一句："], [4.0, "“既然你这么有把握，就该——”"], [6.0, "“直击咽喉。”"]] },
  { id: "S14", from: bar(40), to: bar(48), warp: [[0, 0], [2 * B, 2.5], [4 * B, 5.5], [5 * B, 8.0], [6 * B, 9.5], [8 * B, 12]], captions: [[0.2, "筹码，被加到100亿美元。"], [2.6, "借入英镑，抛出，换成马克。然后，等。"], [5.6, "9月15日，德国央行行长施莱辛格的一段采访流出："], [8.0, "“一些货币，可能需要调整。”"], [9.6, "导火索，点燃了。"]] },
  { id: "S15", from: bar(48), to: bar(52), warp: [[0, 0], [4 * B, 8]], captions: [[0.2, "9月16日，星期三。清晨。伦敦开市。"], [3.6, "来自四面八方的抛单，像潮水一样涌来。"]] },
  { id: "S16", from: bar(52), to: bar(55), warp: [[0, 0], [3 * B, 6]], captions: [[0.2, "英格兰银行入场，一笔接一笔，买入英镑。"], [3.0, "买，买，还是买。"], [5.0, "储备，在流血。"]] },
  { id: "S17", from: bar(55), to: bar(57), warp: [[0, 0], [B, 4.0], [2 * B - BEAT, 5.5], [2 * B, 6]], captions: [[0.2, "汇率，一点一点，往下压——"]] },
  { id: "S18", from: bar(57), to: bar(61), warp: [[0, 0], [4 * B, 8]], captions: [[0.6, "2.778。触线。"], [4.0, "红线，裂开第一道缝。"]] },
  { id: "S19", from: bar(61), to: bar(65), warp: [[0, 0], [B, 2.0], [2 * B, 4.0], [4 * B, 8]], captions: [[0.2, "上午十一点。加息。"], [2.0, "10%，到12%。"]] },
  { id: "S20", from: bar(65), to: bar(68), warp: [[0, 0], [3 * B, 7]], captions: [[0.1, "没用。"], [2.0, "市场根本不信。抛盘，反而更凶。"]] },
  { id: "S21", from: bar(68), to: bar(72), warp: [[0, 0], [3 * B - BEAT, 3.5], [3 * B, 4.0], [4 * B, 8]], captions: [[0.2, "下午两点十五分。"], [1.5, "拉蒙特宣布：明天，加到15%。"], [3.4, ""]] },
  { id: "S22", from: bar(72), to: bar(76), warp: [[0, 0], [2 * B, 7.0], [4 * B, 12]], captions: [[0.2, "这不是反击。这是底牌。"], [3.5, "全世界的交易员同时看懂了："], [6.5, "英国，已经没有子弹了。"]] },
  { id: "S23", from: bar(76), to: bar(81), warp: [[0, 0], [2 * B, 8.0], [5 * B, 12]], captions: [[0.2, "卖。继续卖。"], [3.0, "英格兰银行的储备，一小时一小时被掏空。"], [8.0, "2.778，粉碎。"]] },
  { id: "S24", from: bar(81), to: bar(85), warp: [[0, 0], [3 * B, 7.0], [4 * B, 10]], captions: [[0.3, "当晚七点半，财政部门外。"], [2.6, "拉蒙特面对闪光灯宣布："], [4.6, "英国，退出欧洲汇率机制。加息，取消。"], [7.0, "英镑，自由浮动。"]] },
  { id: "S25", from: bar(85), to: bar(89), warp: [[0, 0], [4 * B, 10]], captions: [[0.2, "枷锁一断，英镑一路下坠。"], [2.4, "几周之内，跌破2.50，逼近2.40马克。"], [5.6, "英国财政部的损失，超过33亿英镑。"]] },
  { id: "S26", from: bar(89), to: bar(93), warp: [[0, 0], [4 * B, 10]], captions: [[0.2, "而索罗斯，一战净赚10亿美元。"], [3.4, "从此，他有了一个名字——"], [5.6, "“打垮英格兰银行的人”。"]] },
  { id: "S27", from: bar(93), to: 240, warp: [[0, 0], [240 - bar(93), 9]], captions: [] },
];

/** Piecewise-linear interpolation through anchor pairs. */
export const pw = (x: number, pts: [number, number][], inv = false) => {
  const a = pts.map((p) => (inv ? p[1] : p[0]));
  const b = pts.map((p) => (inv ? p[0] : p[1]));
  if (x <= a[0]) return b[0] + (x - a[0]) * ((b[1] - b[0]) / (a[1] - a[0]));
  for (let i = 1; i < a.length; i++) {
    if (x <= a[i]) return b[i - 1] + ((x - a[i - 1]) / (a[i] - a[i - 1])) * (b[i] - b[i - 1]);
  }
  const n = a.length - 1;
  return b[n] + (x - a[n]) * ((b[n] - b[n - 1]) / (a[n] - a[n - 1]));
};

/**
 * Monotone cubic (Fritsch–Carlson) through anchor pairs: same anchors as `pw`, but the speed
 * changes smoothly, so warped animations never lurch at an anchor.
 */
export const pwSmooth = (x: number, pts: [number, number][]) => {
  const n = pts.length;
  if (n < 3) return pw(x, pts);
  const xs = pts.map((p) => p[0]);
  const ys = pts.map((p) => p[1]);
  const d: number[] = [];
  for (let i = 0; i < n - 1; i++) d.push((ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i]));
  const m: number[] = new Array(n).fill(0);
  m[0] = d[0];
  m[n - 1] = d[n - 2];
  for (let i = 1; i < n - 1; i++) m[i] = d[i - 1] * d[i] <= 0 ? 0 : (2 * d[i - 1] * d[i]) / (d[i - 1] + d[i]);
  if (x <= xs[0]) return ys[0] + (x - xs[0]) * m[0];
  if (x >= xs[n - 1]) return ys[n - 1] + (x - xs[n - 1]) * m[n - 1];
  let i = 0;
  while (x > xs[i + 1]) i++;
  const h = xs[i + 1] - xs[i];
  const u = (x - xs[i]) / h;
  const h00 = 2 * u ** 3 - 3 * u ** 2 + 1;
  const h10 = u ** 3 - 2 * u ** 2 + u;
  const h01 = -2 * u ** 3 + 3 * u ** 2;
  const h11 = u ** 3 - u ** 2;
  return h00 * ys[i] + h10 * h * m[i] + h01 * ys[i + 1] + h11 * h * m[i + 1];
};

/** Global £/DM rate keyframes for the HUD (seconds → rate). */
export const RATE_KEYS: [number, number][] = [
  [bar(5), 2.95],
  [bar(16), 2.93],
  [bar(20), 2.9],
  [bar(24), 2.85],
  [bar(32), 2.83],
  [bar(40), 2.814],
  [bar(48), 2.792],
  [bar(52), 2.787],
  [bar(55), 2.79],
  [bar(56), 2.781],
  [DROP - 0.05, 2.7795],
  [DROP, 2.778],
  [SHATTER, 2.778],
  [SHATTER + 1, 2.7],
  [DROP_END, 2.62],
];

/** Snap a global time to the nearest beat (no-op before the song starts). */
export const snapBeat = (t: number) =>
  t < GRID_START ? t : GRID_START + Math.round((t - GRID_START) / BEAT) * BEAT;

/* ------------------------------------------------------------------ */
/* Market data used by the ticker, quote boards and price wall         */
/* ------------------------------------------------------------------ */

const clampKeys = (t: number, keys: [number, number][]) => {
  if (t <= keys[0][0]) return keys[0][1];
  if (t >= keys[keys.length - 1][0]) return keys[keys.length - 1][1];
  return pw(t, keys);
};

/** £/DM in video time (narrative path, matches the HUD). */
export const rateAt = (t: number) => clampKeys(t, RATE_KEYS);

/** USD/DM: dollar sliding toward its 1992 lows, then recovering after the crisis. */
const USD_DEM: [number, number][] = [
  [bar(5), 1.52],
  [bar(16), 1.5],
  [bar(20), 1.45],
  [bar(26), 1.4],
  [bar(48), 1.44],
  [DROP, 1.46],
  [DROP_END, 1.48],
];
export const usdDemAt = (t: number) => clampKeys(t, USD_DEM);
export const DEM_FRF = 3.3539;

/** UK base rate: 14% on ERM entry, cut to 10% by 1992, then 12% and 15% on the day. */
export const ukBaseAt = (t: number) => {
  if (t >= FIFTEEN) return 15;
  if (t >= bar(62)) return 12;
  if (t < bar(16)) return 14;
  const n = Math.min(8, Math.floor((t - bar(16)) / (BAR / 2)));
  return 14 - 0.5 * n;
};

/** Bundesbank discount rate: 6% (1990) → 8.75% (Jul 1992) → 8.25% (14 Sep 1992). */
export const bubaDiscAt = (t: number) => {
  if (t >= bar(44)) return 8.25;
  if (t < bar(16)) return 6;
  const steps = [6, 6.5, 7.5, 8, 8.75];
  return steps[Math.min(4, Math.floor((t - bar(16)) / BAR))];
};

/** Cutaways: each fills the two beats before bar n, then the picture snaps back on the downbeat. */
export const INSERT_BARS = [2, 5, 7, 10, 13, 16, 18, 20, 22, 26, 28, 30, 32, 34, 38, 42, 44, 46, 49, 52, 54, 64, 67, 74, 80, 85, 87, 93];
export const insertStart = (n: number) => bar(n) - 2 * BEAT;
