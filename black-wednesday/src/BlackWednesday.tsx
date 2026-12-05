import React from "react";
import { AbsoluteFill, Sequence, staticFile, useCurrentFrame, useVideoConfig, interpolate } from "remotion";
import { Audio } from "@remotion/media";
import { loadFont } from "@remotion/fonts";
import { BEAT, DROP, GRID_START, RATE_KEYS, SHOTS, snapBeat } from "./data";
import "./cjk-fonts";
import { SHOT_COMPONENTS } from "./shots";
import { C, CN, MONO, ip } from "./ui";

loadFont({ family: "JBMono", url: staticFile("fonts/jetbrains-mono-latin-400-normal.woff2"), weight: "400" });
loadFont({ family: "JBMono", url: staticFile("fonts/jetbrains-mono-latin-700-normal.woff2"), weight: "700" });
loadFont({ family: "Cinzel", url: staticFile("fonts/cinzel-latin-700-normal.woff2"), weight: "700" });
loadFont({ family: "Cinzel", url: staticFile("fonts/cinzel-latin-900-normal.woff2"), weight: "900" });

const useGlobalT = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  return frame / fps;
};

/** Big impact moments (seconds → strength) on top of every drop beat. */
const HITS: [number, number][] = [
  [21.5, 10],
  [111, 14],
  [145, 46],
  [155, 18],
  [157, 30],
  [173, 50],
  [197, 44],
];
const FLASHES = [16.5, 21.3, 145, 157, 173, 197];

/** Heartbeat thumps in the cold open (mirrors scripts/make_audio.py). */
const HEARTBEATS: number[] = (() => {
  const out: number[] = [];
  let h = 6;
  while (h < 17) {
    out.push(h);
    h += h < 12 ? 1 : 0.75;
  }
  return out;
})();

/** 0..1 pulse that follows the kick drum / heartbeat of the soundtrack. */
const pulseAt = (t: number) => {
  if (t < GRID_START) {
    let p = 0;
    for (const h of HEARTBEATS) if (t >= h) p = Math.max(p, 0.7 * Math.exp(-(t - h) * 9));
    return p;
  }
  const sinceBar = (t - GRID_START) % (BEAT * 4);
  const sinceBeat = (t - GRID_START) % BEAT;
  const sinceKick = t < 53 ? (t - GRID_START) % (BEAT * 2) : sinceBeat;
  if (t < 125) return 0.55 * Math.exp(-sinceKick * 10) + 0.45 * Math.exp(-sinceBar * 7);
  if (t < 144.5) {
    const step = t < 133 ? 0.25 : t < 139 ? 0.125 : 0.0625;
    return (0.3 + 0.7 * ((t - 125) / 19.5)) * Math.exp(-((t - 125) % step) * 30);
  }
  if (t < 145) return 0;
  if (t < 199.5) return Math.exp(-sinceBeat * 12) * (0.7 + 0.3 * Math.exp(-sinceBar * 5));
  if (t >= 201 && t < 226) return 0.35 * Math.exp(-((t - 201) % 1) * 8) * ip(t, [201, 226], [1, 0]);
  return 0;
};

const shakeAt = (t: number) => {
  let amp = 0;
  for (const [h, s] of HITS) {
    if (t >= h) amp += s * Math.exp(-(t - h) * 9);
  }
  if (t >= DROP && t < 197) {
    const b = DROP + Math.floor((t - DROP) / 0.5) * 0.5;
    amp += 9 * Math.exp(-(t - b) * 16);
  }
  return amp;
};

const Shake: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const t = useGlobalT();
  const a = shakeAt(t);
  const p = pulseAt(t);
  return (
    <AbsoluteFill
      style={{
        translate: `${Math.sin(t * 97) * a}px ${Math.cos(t * 71) * a}px`,
        scale: String(1 + a / 500 + p * 0.018),
        filter: `brightness(${1 + p * 0.22})`,
      }}
    >
      {children}
    </AbsoluteFill>
  );
};

const Flash: React.FC = () => {
  const t = useGlobalT();
  const o = FLASHES.reduce((m, f) => Math.max(m, ip(t, [f, f + 0.03, f + 0.25], [0, 1, 0])), 0);
  return <AbsoluteFill style={{ background: "#F4F7FA", opacity: o * 0.85, pointerEvents: "none" }} />;
};


/** Hard-cut accent: RGB slices + flash for a few frames at every shot change. */
const CUTS = SHOTS.map((s) => s.from).filter((f) => f >= 6);
const CutGlitch: React.FC = () => {
  const t = useGlobalT();
  const cut = CUTS.find((c) => t >= c && t < c + 0.14);
  if (cut === undefined) return null;
  const dt = t - cut;
  const k = 1 - dt / 0.14;
  const frame = Math.floor(dt * 30);
  return (
    <AbsoluteFill style={{ pointerEvents: "none" }}>
      {new Array(9).fill(0).map((_, i) => {
        const r = Math.sin((cut * 13.7 + i * 7.3 + frame * 3.1) * 12.9898) * 43758.5453;
        const f = r - Math.floor(r);
        return (
          <div
            key={i}
            style={{
              position: "absolute",
              left: 0,
              right: 0,
              top: `${f * 100}%`,
              height: 6 + f * 50,
              translate: `${(f - 0.5) * 160 * k}px 0px`,
              background: i % 2 ? C.red : C.teal,
              opacity: 0.35 * k,
              mixBlendMode: "screen",
            }}
          />
        );
      })}
      <AbsoluteFill style={{ background: "#fff", opacity: 0.22 * k * k }} />
    </AbsoluteFill>
  );
};

const rateAt = (t: number) => {
  const xs = RATE_KEYS.map((k) => k[0]);
  const ys = RATE_KEYS.map((k) => k[1]);
  return interpolate(t, xs, ys, { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
};

/** Persistent £/DM monitor, top-right. */
const Hud: React.FC = () => {
  const t = useGlobalT();
  const visible = t >= 63 && t < 200.5 && !(t >= 139 && t < 145);
  if (!visible) return null;
  const pinned = t >= 145 && t < 197;
  const jitter = pinned ? (Math.floor(t * 8) % 3) * 0.0004 : 0;
  const r = rateAt(t) + jitter;
  const danger = r < 2.8;
  const period = t < 113 ? BEAT * 4 : t < 145 ? BEAT : BEAT / 2;
  const blink = (t - GRID_START) % period < 0.12;
  const fadeIn = ip(t, [63, 64], [0, 1]);
  const color = danger ? C.red : C.teal;
  return (
    <div
      style={{
        position: "absolute",
        right: 90,
        top: 80,
        padding: "14px 22px",
        border: `1px solid ${color}`,
        background: "rgba(8,10,16,0.55)",
        fontFamily: MONO,
        color: C.white,
        opacity: fadeIn * (blink ? 1 : 0.68),
        boxShadow: danger ? `0 0 24px ${C.redGlow}` : "none",
        minWidth: 300,
      }}
    >
      <div style={{ fontSize: 20, letterSpacing: 4, color: C.dim }}>LIVE · £/DM</div>
      <div style={{ fontSize: 58, fontWeight: 600, color: danger ? C.red : C.white }}>{r.toFixed(3)}</div>
      <div style={{ height: 4, marginTop: 6, background: "rgba(221,230,238,0.12)", position: "relative" }}>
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
      <div style={{ fontSize: 18, color: C.red, marginTop: 6, letterSpacing: 2 }}>FLOOR 2.778</div>
    </div>
  );
};

const Captions: React.FC = () => {
  const t = useGlobalT();
  let text = "";
  let a = 0;
  let pop = 1;
  for (const s of SHOTS) {
    if (t < s.from || t >= s.to) continue;
    const local = t - s.from;
    const snap = (x: number) => snapBeat(s.from + x) - s.from;
    s.captions.forEach(([st0, txt], i) => {
      const st = snap(st0);
      const end = i + 1 < s.captions.length ? snap(s.captions[i + 1][0]) : s.to - s.from - 0.15;
      if (local >= st && local < end) {
        text = txt;
        a = Math.min(ip(local, [st, st + 0.12], [0, 1]), ip(local, [end - 0.12, end], [1, 0]));
        pop = 1 + 0.06 * Math.exp(-(local - st) * 14);
      }
    });
  }
  if (!text) return null;
  return (
    <div
      style={{
        position: "absolute",
        left: 0,
        right: 0,
        bottom: 92,
        textAlign: "center",
        opacity: a,
        scale: String(pop),
      }}
    >
      <span
        style={{
          fontFamily: CN,
          fontSize: 46,
          color: C.white,
          letterSpacing: 3,
          padding: "8px 26px",
          background: "rgba(5,7,12,0.55)",
          textShadow: "0 2px 12px rgba(0,0,0,0.9)",
        }}
      >
        {text}
      </span>
    </div>
  );
};

/** Film grain + scanlines + vignette, with extra VHS wobble on glitch hits. */
const Film: React.FC<{ credit: string }> = ({ credit }) => {
  const frame = useCurrentFrame();
  const t = useGlobalT();
  const seed = frame % 12;
  return (
    <AbsoluteFill style={{ pointerEvents: "none" }}>
      <svg width="100%" height="100%" style={{ position: "absolute", opacity: 0.11, mixBlendMode: "overlay" }}>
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
          background: "radial-gradient(ellipse at center, transparent 50%, rgba(0,0,0,0.75) 100%)",
        }}
      />
      {/* teal/midnight grade wash */}
      <AbsoluteFill style={{ background: "rgba(11,20,38,0.12)", mixBlendMode: "multiply" }} />
      {/* end card fade */}
      <AbsoluteFill style={{ background: "#000", opacity: ip(t, [239.3, 240], [0, 1]) }} />
      {/* credit */}
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          bottom: 100,
          textAlign: "center",
          fontFamily: MONO,
          fontSize: 28,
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
        {SHOTS.map((s) => {
          const Comp = SHOT_COMPONENTS[s.id];
          return (
            <Sequence
              key={s.id}
              name={s.id}
              from={Math.round(s.from * fps)}
              durationInFrames={Math.round((s.to - s.from) * fps)}
            >
              <Comp />
            </Sequence>
          );
        })}
      </Shake>
      <Hud />
      <Captions />
      <CutGlitch />
      <Flash />
      <Film credit={credit} />
      <Audio src={staticFile("soundtrack.wav")} />
    </AbsoluteFill>
  );
};
