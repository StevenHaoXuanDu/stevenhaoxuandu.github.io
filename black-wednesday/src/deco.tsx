import React from "react";
import { AbsoluteFill, useCurrentFrame, useVideoConfig } from "remotion";
import { FEATURES_B64, FEATURE_STRIDE } from "./audio-features";
import { BAR, BEAT, DEM_FRF, DROP, DROP_END, GRID_START, bar, bubaDiscAt, rateAt, sectionAt, ukBaseAt, usdDemAt } from "./data";
import { C, CN, MONO, ip, rnd } from "./ui";

/* ------------------------------------------------------------------ */
/* Audio features                                                      */
/* ------------------------------------------------------------------ */

let decoded: Uint8Array | null = null;
const feats = () => {
  if (!decoded) {
    const bin = atob(FEATURES_B64);
    decoded = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) decoded[i] = bin.charCodeAt(i);
  }
  return decoded;
};

export const featureAt = (frame: number) => {
  const f = feats();
  const n = f.length / FEATURE_STRIDE;
  const i = Math.max(0, Math.min(n - 1, frame)) * FEATURE_STRIDE;
  return {
    bass: f[i] / 255,
    kick: f[i + 1] / 255,
    high: f[i + 2] / 255,
    band: (b: number) => f[i + 3 + b] / 255,
  };
};

export const useGlobal = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  return { frame, t: frame / fps };
};

/** Beat clock for a global time. */
export const clock = (t: number) => {
  const rel = t - GRID_START;
  const beatIdx = Math.floor(rel / BEAT);
  return {
    beatIdx,
    barIdx: Math.floor(rel / BAR),
    beatInBar: ((beatIdx % 4) + 4) % 4,
    sinceBeat: rel - beatIdx * BEAT,
    sinceBar: rel - Math.floor(rel / BAR) * BAR,
  };
};

/** 0..1 "hit" for the music: bass envelope above its floor, scaled by section energy. */
export const pulseAt = (frame: number, t: number) => {
  const f = featureAt(frame);
  const sec = sectionAt(t);
  const p = Math.max(0, (f.bass - 0.45) / 0.55);
  return Math.min(1, p * (0.35 + sec.energy) + f.kick * 0.6);
};

const inMusic = (t: number) => t >= GRID_START && t < DROP_END + 18;

/* ------------------------------------------------------------------ */
/* Letterbox: cinematic bars in the prologue, the silent bar and epilogue */
/* ------------------------------------------------------------------ */

export const Letterbox: React.FC = () => {
  const { t } = useGlobal();
  const pro = ip(t, [bar(5) - 0.35, bar(5)], [1, 0]);
  const gap = Math.min(ip(t, [bar(56), bar(56) + 0.3], [0, 1]), ip(t, [DROP - 0.02, DROP], [1, 0]));
  const epi = ip(t, [DROP_END, DROP_END + 1.2], [0, 1]);
  const h = Math.max(pro * 118, gap * 230, epi * 118);
  if (h < 1) return null;
  return (
    <AbsoluteFill style={{ pointerEvents: "none" }}>
      <div style={{ position: "absolute", left: 0, right: 0, top: 0, height: h, background: "#000" }} />
      <div style={{ position: "absolute", left: 0, right: 0, bottom: 0, height: h, background: "#000" }} />
    </AbsoluteFill>
  );
};

/* ------------------------------------------------------------------ */
/* Corner brackets that breathe on every beat                           */
/* ------------------------------------------------------------------ */

export const Brackets: React.FC = () => {
  const { t } = useGlobal();
  if (t < bar(5) || t >= DROP_END) return null;
  const c = clock(t);
  const drop = t >= DROP;
  const kick = Math.exp(-c.sinceBeat * 10) * (c.beatInBar === 0 ? 1 : 0.55);
  const inset = 34 + kick * 16;
  const len = 70 + kick * 26;
  const col = drop ? C.red : C.teal;
  const o = 0.35 + sectionAt(t).energy * 0.45 + kick * 0.2;
  const corner = (x: number, y: number, sx: number, sy: number) => (
    <path
      d={`M${x} ${y + sy * len} L${x} ${y} L${x + sx * len} ${y}`}
      fill="none"
      stroke={col}
      strokeWidth={3}
      style={{ filter: `drop-shadow(0 0 ${6 + kick * 12}px ${col})` }}
    />
  );
  return (
    <svg width={1920} height={1080} style={{ position: "absolute", opacity: o, pointerEvents: "none" }}>
      {corner(inset, inset, 1, 1)}
      {corner(1920 - inset, inset, -1, 1)}
      {corner(inset, 1080 - inset, 1, -1)}
      {corner(1920 - inset, 1080 - inset, -1, -1)}
      {/* centre crosshair ticks */}
      {[-1, 1].map((s) => (
        <g key={s} opacity={0.5}>
          <line x1={960 + s * 30} x2={960 + s * (30 + 18 + kick * 20)} y1={inset} y2={inset} stroke={col} strokeWidth={2} />
          <line x1={960 + s * 30} x2={960 + s * (30 + 18 + kick * 20)} y1={1080 - inset} y2={1080 - inset} stroke={col} strokeWidth={2} />
        </g>
      ))}
    </svg>
  );
};

/* ------------------------------------------------------------------ */
/* Beat meter + timecode                                               */
/* ------------------------------------------------------------------ */

export const BeatMeter: React.FC = () => {
  const { t } = useGlobal();
  if (t < bar(5) || t >= DROP_END) return null;
  const c = clock(t);
  const drop = t >= DROP;
  const col = drop ? C.red : C.teal;
  const tc = (x: number) => {
    const m = Math.floor(x / 60);
    const s = Math.floor(x % 60);
    const f = Math.floor((x % 1) * 30);
    return `${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}:${String(f).padStart(2, "0")}`;
  };
  return (
    <div
      style={{
        position: "absolute",
        left: 64,
        top: 520,
        fontFamily: MONO,
        fontSize: 15,
        letterSpacing: 3,
        color: C.dim,
        writingMode: "vertical-rl",
        rotate: "180deg",
        display: "flex",
        alignItems: "center",
        gap: 14,
        opacity: 0.85,
      }}
    >
      <span>104 BPM · BAR {String(c.barIdx + 1).padStart(3, "0")} · T {tc(t)}</span>
      {[3, 2, 1, 0].map((b) => (
        <span
          key={b}
          style={{
            display: "inline-block",
            width: 10,
            height: 10,
            background: b === c.beatInBar ? col : "transparent",
            border: `1px solid ${col}`,
            boxShadow: b === c.beatInBar ? `0 0 10px ${col}` : "none",
          }}
        />
      ))}
    </div>
  );
};

/* ------------------------------------------------------------------ */
/* Spectrum bars along the bottom edge                                 */
/* ------------------------------------------------------------------ */

export const Spectrum: React.FC = () => {
  const { frame, t } = useGlobal();
  if (!inMusic(t)) return null;
  const f = featureAt(frame);
  const drop = t >= DROP && t < DROP_END;
  const amp = 60 + sectionAt(t).energy * 150;
  const fade = Math.min(ip(t, [GRID_START, GRID_START + 3], [0, 1]), ip(t, [DROP_END + 10, DROP_END + 18], [1, 0]));
  const n = 64;
  const w = 1920 / n;
  return (
    <svg width={1920} height={1080} style={{ position: "absolute", opacity: 0.32 * fade, pointerEvents: "none" }}>
      <defs>
        <linearGradient id="spec-g" x1="0" y1="1" x2="0" y2="0">
          <stop offset="0" stopColor={drop ? C.red : C.teal} stopOpacity={0.9} />
          <stop offset="1" stopColor={drop ? C.red : C.teal} stopOpacity={0} />
        </linearGradient>
      </defs>
      {new Array(n).fill(0).map((_, i) => {
        const b = i < n / 2 ? n / 2 - 1 - i : i - n / 2;
        const v = f.band(b) ** 1.6;
        const h = 4 + v * amp;
        return <rect key={i} x={i * w + 2} y={1080 - h} width={w - 4} height={h} fill="url(#spec-g)" />;
      })}
    </svg>
  );
};

/* ------------------------------------------------------------------ */
/* Shockwave rings on downbeats                                        */
/* ------------------------------------------------------------------ */

export const Shockwaves: React.FC = () => {
  const { t } = useGlobal();
  const sec = sectionAt(t);
  if (!["verse", "groove", "drop"].includes(sec.name) && t > DROP + 0.001) return null;
  const c = clock(t);
  const drop = t >= DROP && t < DROP_END;
  const rings: { age: number; strong: boolean }[] = [];
  // ring every bar (every beat 1+3 in the drop); keep the last two alive
  const step = drop ? BEAT * 2 : BAR;
  const since = drop ? (t - GRID_START) % step : c.sinceBar;
  if (["verse", "groove", "drop"].includes(sec.name)) {
    rings.push({ age: since, strong: c.beatInBar === 0 || c.beatInBar === 1 });
    if (since < 0.3) rings.push({ age: since + step, strong: false });
  }
  if (t >= DROP && t < DROP + 1.5) rings.push({ age: t - DROP, strong: true });
  const col = drop ? C.red : C.teal;
  return (
    <svg width={1920} height={1080} style={{ position: "absolute", pointerEvents: "none", mixBlendMode: "screen" }}>
      {rings.map((r, i) => {
        const p = r.age / (drop ? 0.9 : 1.2);
        if (p > 1) return null;
        const rad = 40 + p ** 0.6 * 1150;
        return (
          <circle
            key={i}
            cx={960}
            cy={540}
            r={rad}
            fill="none"
            stroke={col}
            strokeWidth={(r.strong ? 10 : 5) * (1 - p)}
            opacity={(1 - p) * (r.strong ? 0.55 : 0.3)}
          />
        );
      })}
    </svg>
  );
};

/* ------------------------------------------------------------------ */
/* Diagonal light sweeps                                                */
/* ------------------------------------------------------------------ */

export const LightSweep: React.FC = () => {
  const { t } = useGlobal();
  const sec = sectionAt(t);
  if (!["verse", "groove", "drop", "break"].includes(sec.name)) return null;
  const every = sec.name === "drop" ? BAR : BAR * 2;
  const since = (t - GRID_START) % every;
  const p = since / 0.7;
  if (p > 1) return null;
  const x = -800 + p * 3600;
  const col = sec.name === "drop" ? "rgba(255,120,140,0.35)" : "rgba(140,240,255,0.25)";
  return (
    <AbsoluteFill style={{ pointerEvents: "none", mixBlendMode: "screen", overflow: "hidden" }}>
      <div
        style={{
          position: "absolute",
          left: x,
          top: -400,
          width: 260,
          height: 1900,
          rotate: "22deg",
          background: `linear-gradient(90deg, transparent, ${col}, rgba(255,255,255,0.35), ${col}, transparent)`,
          filter: "blur(6px)",
        }}
      />
    </AbsoluteFill>
  );
};

/* ------------------------------------------------------------------ */
/* Floating dust that bursts outward on downbeats in the drop           */
/* ------------------------------------------------------------------ */

export const Particles: React.FC = () => {
  const { frame, t } = useGlobal();
  const f = featureAt(frame);
  const c = clock(t);
  const drop = t >= DROP && t < DROP_END;
  const burst = drop ? Math.exp(-c.sinceBar * 3) * 140 + Math.exp(-c.sinceBeat * 8) * 30 : 0;
  const n = 110;
  return (
    <svg width={1920} height={1080} style={{ position: "absolute", pointerEvents: "none", mixBlendMode: "screen" }}>
      {new Array(n).fill(0).map((_, i) => {
        const bx = rnd(`px${i}`) * 1920;
        const by = (((rnd(`py${i}`) * 1180 - t * (14 + rnd(`pv${i}`) * 30)) % 1180) + 1180) % 1180 - 50;
        const sway = Math.sin(t * (0.3 + rnd(`ps${i}`)) + i) * 20;
        const dx = bx - 960;
        const dy = by - 540;
        const d = Math.hypot(dx, dy) + 1;
        const x = bx + sway + (dx / d) * burst;
        const y = by + (dy / d) * burst;
        const size = 0.8 + rnd(`pz${i}`) * 2.4;
        const o = (0.15 + rnd(`po${i}`) * 0.35) * (0.5 + f.high * 1.2) * (drop ? 1.4 : 1);
        return <circle key={i} cx={x} cy={y} r={size} fill={drop && i % 3 === 0 ? C.red : C.white} opacity={Math.min(1, o)} />;
      })}
    </svg>
  );
};

/* ------------------------------------------------------------------ */
/* Ticker tape across the top in Act III                                */
/* ------------------------------------------------------------------ */

const pad = (s: string, n: number) => s.padStart(n, " ");

/** Live ticker text: prices and rates at time t (fixed width so the scroll never jumps). */
const tickerText = (t: number) => {
  const r = rateAt(t);
  const usd = usdDemAt(t);
  const pct = (x: number) => pad(`${x.toFixed(2)}%`, 6);
  return [
    `GBP/DEM ${r.toFixed(4)} ▼`,
    `GBP/USD ${(r / usd).toFixed(4)}`,
    `USD/DEM ${usd.toFixed(4)}`,
    `GBP/FRF ${(r * DEM_FRF).toFixed(4)}`,
    `UK BASE ${pct(ukBaseAt(t))}`,
    `BUBA DISC ${pct(bubaDiscAt(t))}`,
    `ERM FLOOR 2.7780`,
    `CEILING 3.1320`,
    t >= bar(48) ? "SELL GBP" : "CENTRAL 2.9500",
  ].join("  ·  ") + "  ·  ";
};

export const Ticker: React.FC = () => {
  const { t } = useGlobal();
  if (t < bar(5) || t >= DROP_END) return null;
  const drop = t >= DROP;
  const speed = drop ? 420 : t >= bar(48) ? 200 : 120;
  const text = tickerText(t);
  const unit = text.length * 22 * 0.6 + text.length * 3;
  const x = -(((t - bar(5)) * speed) % unit);
  const c = clock(t);
  const flash = drop && c.sinceBeat < 0.08;
  const o = ip(t, [bar(5), bar(5) + 0.5], [0, 1]);
  return (
    <div
      style={{
        position: "absolute",
        left: 0,
        right: 0,
        top: 22,
        height: 40,
        overflow: "hidden",
        opacity: o,
        background: drop ? (flash ? C.red : "rgba(229,23,63,0.75)") : "rgba(10,13,18,0.8)",
        borderTop: `1px solid ${drop ? C.red : C.tealDim}`,
        borderBottom: `1px solid ${drop ? C.red : C.tealDim}`,
        pointerEvents: "none",
      }}
    >
      <div
        style={{
          position: "absolute",
          left: x,
          top: 6,
          whiteSpace: "pre",
          fontFamily: MONO,
          fontSize: 22,
          letterSpacing: 3,
          color: drop ? "#fff" : C.teal,
        }}
      >
        {text.repeat(4)}
      </div>
    </div>
  );
};

/* ------------------------------------------------------------------ */
/* Strobe on drop downbeats                                            */
/* ------------------------------------------------------------------ */

export const Strobe: React.FC = () => {
  const { t } = useGlobal();
  if (t < DROP || t >= DROP_END) return null;
  const c = clock(t);
  let o = 0;
  if (c.beatInBar === 0 && c.sinceBeat < 2 / 30) o = 0.32;
  else if (c.sinceBeat < 1 / 30) o = 0.1;
  if (o === 0) return null;
  return <AbsoluteFill style={{ background: "#fff", opacity: o, pointerEvents: "none" }} />;
};

/* ------------------------------------------------------------------ */
/* Scanning line once per bar                                          */
/* ------------------------------------------------------------------ */

export const ScanBar: React.FC = () => {
  const { t } = useGlobal();
  if (!inMusic(t) || t >= DROP_END) return null;
  const c = clock(t);
  const y = (c.sinceBar / BAR) * 1180 - 50;
  const col = t >= DROP ? C.red : C.teal;
  return (
    <div
      style={{
        position: "absolute",
        left: 0,
        right: 0,
        top: y,
        height: 2,
        background: col,
        opacity: 0.18,
        boxShadow: `0 0 16px ${col}`,
        pointerEvents: "none",
      }}
    />
  );
};

/* ------------------------------------------------------------------ */
/* Big beat counter flash on act openings                              */
/* ------------------------------------------------------------------ */

const ACT_CARDS: [number, string, string][] = [
  [bar(5), "ACT I", "帝国的枷锁"],
  [bar(24), "ACT II", "潜伏的鳄鱼"],
  [bar(48), "ACT III", "黑色星期三"],
  [DROP_END, "EPILOGUE", "帝国的黄昏"],
];

export const ActCard: React.FC = () => {
  const { t } = useGlobal();
  const card = ACT_CARDS.find(([at]) => t >= at && t < at + BAR);
  if (!card) return null;
  const [at, en, cn] = card;
  const local = t - at;
  const o = Math.min(ip(local, [0, 0.15], [0, 1]), ip(local, [BAR - 0.4, BAR], [1, 0]));
  const wipe = ip(local, [0, 0.35], [0, 1]);
  return (
    <div style={{ position: "absolute", right: 110, bottom: 190, textAlign: "right", opacity: o, pointerEvents: "none" }}>
      <div style={{ fontFamily: MONO, fontSize: 22, letterSpacing: 10, color: C.teal }}>{en}</div>
      <div style={{ height: 3, width: 300 * wipe, background: C.teal, marginLeft: "auto", margin: "8px 0 8px auto", boxShadow: `0 0 12px ${C.teal}` }} />
      <div style={{ fontFamily: CN, fontSize: 40, color: C.white, letterSpacing: 8, fontWeight: 900 }}>{cn}</div>
    </div>
  );
};
