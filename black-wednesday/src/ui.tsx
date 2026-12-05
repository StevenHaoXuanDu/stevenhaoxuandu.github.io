import React from "react";
import {
  AbsoluteFill,
  Easing,
  interpolate,
  random,
  useCurrentFrame,
  useVideoConfig,
} from "remotion";

export const C = {
  bg: "#0B1426",
  char: "#0A0D12",
  teal: "#2EC4C6",
  tealDim: "rgba(46,196,198,0.35)",
  white: "#DDE6EE",
  dim: "rgba(221,230,238,0.5)",
  red: "#E5173F",
  redGlow: "rgba(229,23,63,0.6)",
};

export const CN = '"NotoSerifSC", "WenQuanYi Zen Hei", serif';
export const MONO = '"JBMono", "NotoSerifSC", monospace';
export const SERIF = '"Cinzel", Georgia, serif';

export const W = 1920;
export const H = 1080;

const CL = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/** Local time in seconds inside the current Sequence. */
/** Maps real local seconds (inside a shot) to the shot's authored seconds. */
export const WarpContext = React.createContext<((t: number) => number) | null>(null);

/** Real local time in seconds inside the current Sequence (use for beat-locked logic). */
export const useRealT = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  return frame / fps;
};

/** Authored local time: real time passed through the shot's warp so key moments hit bar lines. */
export const useT = () => {
  const real = useRealT();
  const warp = React.useContext(WarpContext);
  return warp ? warp(real) : real;
};

export const ip = (
  t: number,
  input: number[],
  output: number[],
  easing?: (n: number) => number,
) => interpolate(t, input, output, { ...CL, easing });

export const outExpo = Easing.bezier(0.16, 1, 0.3, 1);
export const inOut = Easing.bezier(0.65, 0, 0.35, 1);

/** Pseudo-random in [0,1), deterministic per key. */
export const rnd = (key: string | number) => random(String(key));

/** A decaying "slam" scale: big at t0, settles to 1. */
export const slam = (t: number, t0: number, from = 2.2) =>
  t < t0 ? 0 : 1 + (from - 1) * Math.exp(-(t - t0) * 14);

/** Typewriter: number of visible chars. */
export const typed = (t: number, t0: number, cps: number, len: number) =>
  Math.max(0, Math.min(len, Math.floor((t - t0) * cps)));

export const fmtInt = (n: number) =>
  Math.round(n).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",");

export const Glow: React.FC<{
  color?: string;
  size?: number;
  children: React.ReactNode;
  style?: React.CSSProperties;
}> = ({ color = C.teal, size = 18, children, style }) => (
  <div style={{ textShadow: `0 0 ${size}px ${color}`, ...style }}>
    {children}
  </div>
);

/** Text with a slight RGB split, like a worn VHS / CRT. */
export const Aberr: React.FC<{
  children: React.ReactNode;
  amount?: number;
  style?: React.CSSProperties;
}> = ({ children, amount = 3, style }) => (
  <div
    style={{
      textShadow: `${amount}px 0 0 rgba(229,23,63,0.55), ${-amount}px 0 0 rgba(46,196,198,0.55)`,
      ...style,
    }}
  >
    {children}
  </div>
);

export const Center: React.FC<{
  children: React.ReactNode;
  style?: React.CSSProperties;
}> = ({ children, style }) => (
  <AbsoluteFill
    style={{
      justifyContent: "center",
      alignItems: "center",
      flexDirection: "column",
      ...style,
    }}
  >
    {children}
  </AbsoluteFill>
);

/** Top-left timestamp chip, terminal style. */
export const Stamp: React.FC<{ text: string; t0?: number }> = ({
  text,
  t0 = 0,
}) => {
  const t = useT();
  const n = typed(t, t0, 40, text.length);
  return (
    <div
      style={{
        position: "absolute",
        left: 110,
        top: 96,
        fontFamily: MONO,
        fontSize: 34,
        letterSpacing: 3,
        color: C.white,
        padding: "10px 18px",
        border: `1px solid ${C.tealDim}`,
        background: "rgba(10,13,18,0.6)",
      }}
    >
      <span style={{ color: C.red }}>●</span> {text.slice(0, n)}
      <span style={{ opacity: Math.floor(t * 3) % 2 ? 0 : 1 }}>▌</span>
    </div>
  );
};

/** Slow procedural rain. */
export const Rain: React.FC<{ count?: number; opacity?: number; speed?: number }> = ({
  count = 140,
  opacity = 0.35,
  speed = 1,
}) => {
  const t = useT();
  return (
    <svg width={W} height={H} style={{ position: "absolute", opacity }}>
      {new Array(count).fill(0).map((_, i) => {
        const x = rnd(`rx${i}`) * (W + 200) - 100;
        const len = 30 + rnd(`rl${i}`) * 60;
        const v = (700 + rnd(`rv${i}`) * 700) * speed;
        const y = ((rnd(`ry${i}`) * (H + 200) + t * v) % (H + 200)) - 100;
        return (
          <line
            key={i}
            x1={x}
            y1={y}
            x2={x - len * 0.18}
            y2={y + len}
            stroke={C.white}
            strokeOpacity={0.25 + rnd(`ro${i}`) * 0.4}
            strokeWidth={1.2}
          />
        );
      })}
    </svg>
  );
};

/** Procedural night skyline with lit windows. */
export const Skyline: React.FC<{
  seed: string;
  tint?: string;
  baseY?: number;
  opacity?: number;
}> = ({ seed, tint = C.teal, baseY = H, opacity = 1 }) => {
  const t = useT();
  const buildings: React.ReactNode[] = [];
  let x = -40;
  let i = 0;
  while (x < W + 40) {
    const w = 70 + rnd(`${seed}w${i}`) * 140;
    const h = 220 + rnd(`${seed}h${i}`) ** 1.6 * 560;
    const top = baseY - h;
    buildings.push(
      <rect key={`b${i}`} x={x} y={top} width={w - 6} height={h} fill="#070A10" stroke={tint} strokeOpacity={0.18} />,
    );
    const cols = Math.floor((w - 20) / 22);
    const rows = Math.floor((h - 30) / 30);
    for (let c = 0; c < cols; c++) {
      for (let r = 0; r < rows; r++) {
        const k = `${seed}${i}-${c}-${r}`;
        const lit = rnd(k) > 0.78;
        if (!lit) continue;
        const flick = rnd(`${k}f`) > 0.97 ? (Math.sin(t * 9 + rnd(k) * 20) > 0 ? 1 : 0.2) : 1;
        buildings.push(
          <rect
            key={k}
            x={x + 10 + c * 22}
            y={top + 16 + r * 30}
            width={10}
            height={14}
            fill={rnd(`${k}c`) > 0.85 ? "#E9D9A6" : tint}
            opacity={(0.25 + rnd(`${k}o`) * 0.5) * flick}
          />,
        );
      }
    }
    x += w;
    i++;
  }
  return (
    <svg width={W} height={H} style={{ position: "absolute", opacity }}>
      {buildings}
    </svg>
  );
};

/** A CRT-like monitor panel to frame "archive" moments. */
export const CRT: React.FC<{
  children: React.ReactNode;
  width?: number;
  height?: number;
  label?: string;
}> = ({ children, width = 1100, height = 620, label }) => {
  const t = useT();
  return (
    <div
      style={{
        position: "relative",
        width,
        height,
        borderRadius: 36,
        overflow: "hidden",
        background: "radial-gradient(ellipse at center, #13233F 0%, #070B14 80%)",
        boxShadow: `0 0 0 3px rgba(46,196,198,0.25), 0 0 80px rgba(46,196,198,0.15) inset`,
      }}
    >
      {children}
      <div
        style={{
          position: "absolute",
          inset: 0,
          background:
            "repeating-linear-gradient(0deg, rgba(0,0,0,0.35) 0px, rgba(0,0,0,0.35) 2px, transparent 2px, transparent 5px)",
        }}
      />
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          height: 120,
          top: ((t * 220) % (height + 200)) - 120,
          background: "linear-gradient(transparent, rgba(221,230,238,0.06), transparent)",
        }}
      />
      {label ? (
        <div
          style={{
            position: "absolute",
            left: 28,
            bottom: 22,
            fontFamily: MONO,
            fontSize: 22,
            color: C.dim,
            letterSpacing: 2,
          }}
        >
          ▶ {label}
        </div>
      ) : null}
    </div>
  );
};

/** Maps an exchange rate to a y coordinate inside a chart box. */
export const rateY = (rate: number, top: number, bottom: number, lo = 2.35, hi = 3.25) =>
  bottom - ((rate - lo) / (hi - lo)) * (bottom - top);
