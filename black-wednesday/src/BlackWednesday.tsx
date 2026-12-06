import React from "react";
import { AbsoluteFill, Sequence, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import { Audio } from "@remotion/media";
import { loadFont } from "@remotion/fonts";
import { BAR, DROP, DROP_END, FIFTEEN, JUGULAR, SHATTER, SHOTS, bar, pw, pwSmooth, rateAt, snapBeat } from "./data";
import { INSERT_CUTS, Inserts } from "./inserts";
import "./cjk-fonts";
import { SHOT_COMPONENTS } from "./shots";
import { C, CN, MONO, WarpContext, ip } from "./ui";
import {
  ActCard,
  BeatMeter,
  Brackets,
  Letterbox,
  LightSweep,
  Particles,
  ScanBar,
  Shockwaves,
  Spectrum,
  Strobe,
  Ticker,
  clock,
  featureAt,
  pulseAt,
} from "./deco";

loadFont({ family: "JBMono", url: staticFile("fonts/jetbrains-mono-latin-400-normal.woff2"), weight: "400" });
loadFont({ family: "JBMono", url: staticFile("fonts/jetbrains-mono-latin-700-normal.woff2"), weight: "700" });
loadFont({ family: "Cinzel", url: staticFile("fonts/cinzel-latin-700-normal.woff2"), weight: "700" });
loadFont({ family: "Cinzel", url: staticFile("fonts/cinzel-latin-900-normal.woff2"), weight: "900" });

const useGlobalT = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  return frame / fps;
};

/** Big impact moments (seconds → strength). */
const HITS: [number, number][] = [
  [bar(3), 12],
  [bar(8), 10],
  [bar(32), 14],
  [JUGULAR, 18],
  [DROP, 50],
  [bar(62), 20],
  [bar(63), 32],
  [FIFTEEN, 55],
  [SHATTER, 48],
];
const FLASHES = [bar(1), bar(3) - 0.15, bar(8), bar(32), JUGULAR, DROP, bar(63), FIFTEEN, SHATTER];

const shakeAt = (t: number) => {
  let amp = 0;
  for (const [h, s] of HITS) {
    if (t >= h) amp += s * Math.exp(-(t - h) * 9);
  }
  if (t >= DROP && t < SHATTER + BAR) {
    const c = clock(t);
    amp += (c.beatInBar === 0 ? 14 : 8) * Math.exp(-c.sinceBeat * 14);
  }
  return amp;
};

/** Whole-picture motion: shake, kick zoom, brightness, RGB split in the drop. */
const Shake: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const frame = useCurrentFrame();
  const t = useGlobalT();
  const a = shakeAt(t);
  const p = pulseAt(frame, t);
  const drop = t >= DROP && t < DROP_END;
  const split = drop ? 2 + p * 10 + a * 0.15 : t >= bar(32) && t < bar(48) ? p * 4 : 0;
  return (
    <AbsoluteFill>
      <svg width={0} height={0} style={{ position: "absolute" }}>
        <filter id="rgbsplit" x="0" y="0" width="100%" height="100%" colorInterpolationFilters="sRGB">
          <feColorMatrix in="SourceGraphic" type="matrix" values="1 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 1 0" result="r" />
          <feOffset in="r" dx={split} dy={0} result="ro" />
          <feColorMatrix in="SourceGraphic" type="matrix" values="0 0 0 0 0  0 1 0 0 0  0 0 1 0 0  0 0 0 1 0" result="gb" />
          <feOffset in="gb" dx={-split} dy={0} result="gbo" />
          <feBlend in="ro" in2="gbo" mode="screen" />
        </filter>
      </svg>
      <AbsoluteFill
        style={{
          translate: `${Math.sin(t * 97) * a}px ${Math.cos(t * 71) * a}px`,
          scale: String(1 + a / 500 + p * 0.022),
          filter: `${split > 0.5 ? "url(#rgbsplit) " : ""}brightness(${1 + p * 0.28}) contrast(${1 + p * 0.12})`,
        }}
      >
        {children}
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

const Flash: React.FC = () => {
  const t = useGlobalT();
  const o = FLASHES.reduce((m, f) => Math.max(m, ip(t, [f, f + 0.03, f + 0.25], [0, 1, 0])), 0);
  if (o <= 0) return null;
  return <AbsoluteFill style={{ background: "#F4F7FA", opacity: o * 0.85, pointerEvents: "none" }} />;
};

/** Cut accent: a few thin displaced RGB slices and a soft flash, gone in ~5 frames. */
const CUTS = [...SHOTS.map((s) => s.from).filter((f) => f >= 6), ...INSERT_CUTS].sort((a, b) => a - b);
const CutGlitch: React.FC = () => {
  const t = useGlobalT();
  const cut = CUTS.find((c) => t >= c && t < c + 0.17);
  if (cut === undefined) return null;
  const dt = t - cut;
  const k = 1 - dt / 0.17;
  const frame = Math.floor(dt * 30);
  return (
    <AbsoluteFill style={{ pointerEvents: "none" }}>
      {new Array(5).fill(0).map((_, i) => {
        const r = Math.sin((cut * 13.7 + i * 7.3 + frame * 3.1) * 12.9898) * 43758.5453;
        const f = r - Math.floor(r);
        return (
          <div
            key={i}
            style={{
              position: "absolute",
              left: 0,
              right: 0,
              top: `${8 + f * 84}%`,
              height: 2 + f * 5,
              translate: `${(f - 0.5) * 260 * k}px 0px`,
              background: i % 2 ? C.red : C.teal,
              opacity: 0.55 * k,
              boxShadow: `0 0 12px ${i % 2 ? C.red : C.teal}`,
              mixBlendMode: "screen",
            }}
          />
        );
      })}
      <AbsoluteFill style={{ background: "radial-gradient(ellipse at center, rgba(255,255,255,0.22), transparent 70%)", opacity: k * k }} />
    </AbsoluteFill>
  );
};

/** Each shot: warped clock, a punch-in from the cut and a slow pseudo-3D camera drift. */
const ShotWrap: React.FC<{ children: React.ReactNode; warp: [number, number][]; index: number }> = ({ children, warp, index }) => {
  const t = useGlobalTLocal();
  const fn = React.useCallback((x: number) => pwSmooth(x, warp), [warp]);
  const punch = 1 + 0.07 * Math.exp(-t * 9);
  const blur = 10 * Math.exp(-t * 16);
  const dir = index % 2 === 0 ? 1 : -1;
  const ry = dir * (9 * Math.exp(-t * 6) + 1.6 * Math.sin(t * 0.45 + index));
  const rx = 1.1 * Math.sin(t * 0.33 + index * 1.7) + 4 * Math.exp(-t * 6);
  return (
    <WarpContext.Provider value={fn}>
      <AbsoluteFill style={{ perspective: "2400px" }}>
        <AbsoluteFill
          style={{
            transform: `rotateX(${rx}deg) rotateY(${ry}deg) scale(${punch * 1.045})`,
            filter: blur > 0.3 ? `blur(${blur}px)` : undefined,
          }}
        >
          {children}
        </AbsoluteFill>
      </AbsoluteFill>
    </WarpContext.Provider>
  );
};
/** Inside a Sequence, useCurrentFrame is already local. */
const useGlobalTLocal = useGlobalT;


/** Persistent £/DM monitor, top-right, with a live sparkline. */
const Hud: React.FC = () => {
  const t = useGlobalT();
  const visible = t >= bar(20) && t < DROP_END && !(t >= bar(55) && t < DROP);
  if (!visible) return null;
  const pinned = t >= DROP && t < SHATTER;
  const jitter = pinned ? (Math.floor(t * 8) % 3) * 0.0004 : 0;
  const r = rateAt(t) + jitter;
  const danger = r < 2.8;
  const c = clock(t);
  const period = t < bar(40) ? 4 : t < DROP ? 1 : 0;
  const blink = c.sinceBeat < 0.12 && (period <= 1 || c.beatIdx % period === 0);
  const fadeIn = ip(t, [bar(20), bar(20) + 0.6], [0, 1]);
  const color = danger ? C.red : C.teal;
  const floorY = 40 - ((2.778 - 2.76) / 0.16) * 40;
  return (
    <div
      style={{
        position: "absolute",
        right: 90,
        top: 86,
        padding: "12px 20px",
        border: `1px solid ${color}`,
        background: "rgba(8,10,16,0.6)",
        fontFamily: MONO,
        color: C.white,
        opacity: fadeIn * (blink ? 1 : 0.78),
        boxShadow: danger ? `0 0 ${blink ? 40 : 18}px ${C.redGlow}` : blink ? `0 0 18px ${C.tealDim}` : "none",
        minWidth: 300,
        scale: String(blink ? 1.03 : 1),
      }}
    >
      <div style={{ fontSize: 18, letterSpacing: 4, color: C.dim, display: "flex", justifyContent: "space-between" }}>
        <span>LIVE · £/DM</span>
        <span style={{ color: blink ? color : C.dim }}>●</span>
      </div>
      <div style={{ display: "flex", alignItems: "center", gap: 16 }}>
        <div style={{ fontSize: 56, fontWeight: 700, color: danger ? C.red : C.white }}>{r.toFixed(3)}</div>
        <svg width={120} height={44} viewBox="0 0 280 44" preserveAspectRatio="none">
          <line x1={0} x2={280} y1={floorY} y2={floorY} stroke={C.red} strokeDasharray="6 6" strokeWidth={2} />
          {new Array(10).fill(0).map((_, k) => {
            const val = (tt: number) => rateAt(tt) + (Math.sin(tt * 7.3) + Math.sin(tt * 3.1)) * 0.0015;
            const t1 = t - (10 - k) * 0.5;
            const o = val(t1);
            const cc = val(t1 + 0.5);
            const hh = Math.max(o, cc) + 0.0012 + 0.001 * Math.abs(Math.sin(k * 3.7 + Math.floor(t1 * 2)));
            const ll = Math.min(o, cc) - 0.0012 - 0.001 * Math.abs(Math.cos(k * 2.3 + Math.floor(t1 * 2)));
            const Y = (v: number) => Math.max(0, Math.min(44, 40 - ((v - 2.76) / 0.16) * 40));
            const col = cc >= o ? C.teal : C.red;
            const x = k * 28 + 4;
            return (
              <g key={k}>
                <line x1={x + 10} x2={x + 10} y1={Y(hh)} y2={Y(ll)} stroke={col} strokeWidth={3} />
                <rect x={x} y={Math.min(Y(o), Y(cc))} width={20} height={Math.max(3, Math.abs(Y(o) - Y(cc)))} fill={col} />
              </g>
            );
          })}
        </svg>
      </div>
      <div style={{ height: 4, marginTop: 4, background: "rgba(221,230,238,0.12)", position: "relative" }}>
        <div
          style={{
            position: "absolute",
            left: 0,
            top: 0,
            bottom: 0,
            width: `${Math.max(0, Math.min(1, (r - 2.6) / (3.132 - 2.6))) * 100}%`,
            background: color,
          }}
        />
      </div>
      <div style={{ fontSize: 16, color: C.red, marginTop: 6, letterSpacing: 2 }}>FLOOR 2.778</div>
    </div>
  );
};

/** Captions: authored times → real via inverse warp, snapped to the beat, revealed per character. */
const Captions: React.FC = () => {
  const t = useGlobalT();
  let text = "";
  let a = 0;
  let local = 0;
  let start = 0;
  for (const s of SHOTS) {
    if (t < s.from || t >= s.to) continue;
    local = t - s.from;
    const toReal = (x: number) => snapBeat(s.from + pw(x, s.warp, true)) - s.from;
    s.captions.forEach(([st0, txt], i) => {
      const st = Math.max(0, toReal(st0));
      const end = i + 1 < s.captions.length ? toReal(s.captions[i + 1][0]) : s.to - s.from - 0.1;
      if (local >= st && local < end) {
        text = txt;
        start = st;
        a = ip(local, [end - 0.12, end], [1, 0]);
      }
    });
  }
  if (!text) return null;
  const lb = t < bar(5) || t >= DROP_END;
  const chars = Array.from(text);
  const drop = t >= DROP && t < DROP_END;
  return (
    <div style={{ position: "absolute", left: 0, right: 0, bottom: lb ? 34 : 92, textAlign: "center", opacity: a }}>
      <span
        style={{
          fontFamily: CN,
          fontSize: drop ? 50 : 46,
          fontWeight: drop ? 900 : 500,
          color: C.white,
          letterSpacing: 3,
          padding: "8px 26px",
          background: lb ? "transparent" : "rgba(5,7,12,0.55)",
          textShadow: "0 2px 12px rgba(0,0,0,0.9)",
          borderLeft: lb ? "none" : `3px solid ${drop ? C.red : C.teal}`,
        }}
      >
        {chars.map((ch, i) => {
          const ct = local - start - i * 0.018;
          return (
            <span
              key={i}
              style={{
                display: "inline-block",
                opacity: ip(ct, [0, 0.12], [0, 1]),
                translate: `0px ${ip(ct, [0, 0.2], [14, 0])}px`,
                filter: ct < 0.15 ? `blur(${ip(ct, [0, 0.15], [6, 0])}px)` : undefined,
                color: ct < 0.1 ? (drop ? C.red : C.teal) : undefined,
              }}
            >
              {ch === " " ? " " : ch}
            </span>
          );
        })}
      </span>
    </div>
  );
};

/** Film grain + scanlines + a vignette that tightens on the kick. */
const Film: React.FC<{ credit: string }> = ({ credit }) => {
  const frame = useCurrentFrame();
  const t = useGlobalT();
  const seed = frame % 12;
  const p = pulseAt(frame, t);
  const f = featureAt(frame);
  return (
    <AbsoluteFill style={{ pointerEvents: "none" }}>
      <svg width="100%" height="100%" style={{ position: "absolute", opacity: 0.1 + f.high * 0.06, mixBlendMode: "overlay" }}>
        <filter id={`grain${seed}`}>
          <feTurbulence type="fractalNoise" baseFrequency="0.85" numOctaves="2" seed={seed} stitchTiles="stitch" />
          <feColorMatrix type="saturate" values="0" />
        </filter>
        <rect width="100%" height="100%" filter={`url(#grain${seed})`} />
      </svg>
      <AbsoluteFill
        style={{
          background:
            "repeating-linear-gradient(0deg, rgba(0,0,0,0.12) 0px, rgba(0,0,0,0.12) 1px, transparent 1px, transparent 4px)",
        }}
      />
      <AbsoluteFill
        style={{
          background: `radial-gradient(ellipse at center, transparent ${50 - p * 12}%, rgba(0,0,0,${0.72 + p * 0.18}) 100%)`,
        }}
      />
      <AbsoluteFill style={{ background: "rgba(11,20,38,0.12)", mixBlendMode: "multiply" }} />
      <AbsoluteFill style={{ background: "#000", opacity: ip(t, [239.3, 240], [0, 1]) }} />
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          bottom: 40,
          textAlign: "center",
          fontFamily: MONO,
          fontSize: 26,
          letterSpacing: 8,
          color: C.dim,
          opacity: ip(t, [235.5, 236.5], [0, 1]),
        }}
      >
        {credit}
      </div>
    </AbsoluteFill>
  );
};

export type Props = { credit: string };

export const BlackWednesday: React.FC<Props> = ({ credit }) => {
  const { fps } = useVideoConfig();
  return (
    <AbsoluteFill style={{ background: C.char }}>
      <Shake>
        {SHOTS.map((s, i) => {
          const Comp = SHOT_COMPONENTS[s.id];
          const from = Math.round(s.from * fps);
          const to = Math.round(s.to * fps);
          return (
            <Sequence key={s.id} name={s.id} from={from} durationInFrames={to - from}>
              <ShotWrap warp={s.warp} index={i}>
                <Comp />
              </ShotWrap>
            </Sequence>
          );
        })}
        <Inserts />
        <Shockwaves />
        <LightSweep />
        <Particles />
      </Shake>
      <ScanBar />
      <Spectrum />
      <Brackets />
      <BeatMeter />
      <Ticker />
      <Hud />
      <ActCard />
      <Letterbox />
      <Captions />
      <CutGlitch />
      <Strobe />
      <Flash />
      <Film credit={credit} />
      <Audio src={staticFile("soundtrack.wav")} />
    </AbsoluteFill>
  );
};
