import React from "react";
import { AbsoluteFill } from "remotion";
import {
  Aberr,
  C,
  CN,
  CRT,
  Center,
  Glow,
  H,
  MONO,
  Rain,
  SERIF,
  Stamp,
  W,
  fmtInt,
  inOut,
  ip,
  outExpo,
  rateY,
  rnd,
  slam,
  typed,
  useRealT,
  useT,
} from "./ui";
import { BAR, BEAT } from "./data";
import { BrandenburgGate, Coin, Cylinder, Door10, Facade, Globe, Handset, Lock, Scale, SkylineDetailed, YAxis } from "./models";
import { Box3D, Floor3D, GOLD, Glass, Tilt, extrude } from "./three";
import { CandleSVG, genCandles } from "./charts";

/* ------------------------------------------------------------------ */
/* Shared pieces                                                       */
/* ------------------------------------------------------------------ */

const BigNum: React.FC<{
  text: string;
  color?: string;
  size?: number;
  scale?: number;
  opacity?: number;
  font?: string;
}> = ({ text, color = C.white, size = 260, scale = 1, opacity = 1, font = MONO }) => (
  <div
    style={{
      fontFamily: font,
      fontWeight: 600,
      fontSize: size,
      color,
      scale: String(scale),
      opacity,
      letterSpacing: -2,
      textShadow: color === C.red ? `0 0 40px ${C.redGlow}` : `0 0 30px rgba(46,196,198,0.35)`,
      whiteSpace: "nowrap",
    }}
  >
    {text}
  </div>
);

/** The ERM "price cage": centre 2.95, band 3.132 / 2.778. */
const Cage: React.FC<{
  tCenter: number;
  tUpper: number;
  tLower: number;
  tEmph: number;
  bars?: number; // 0..1 vertical cage bars
  trace?: [number, number]; // authored start/end of a live price trace inside the band
}> = ({ tCenter, tUpper, tLower, tEmph, bars = 0, trace }) => {
  const t = useT();
  const L = 220;
  const R = 1600;
  const top = 160;
  const bottom = 900;
  const y = (r: number) => rateY(r, top, bottom, 2.6, 3.3);
  const draw = (t0: number) => ip(t, [t0, t0 + 1.2], [0, 1], outExpo);
  const emph = ip(t, [tEmph, tEmph + 0.4], [0, 1]);
  const pulse = 0.65 + 0.35 * Math.sin(t * 5);
  const line = (r: number, color: string, t0: number, label: string, dash?: boolean, width = 3) => {
    const p = draw(t0);
    return (
      <g opacity={p > 0 ? 1 : 0}>
        <line
          x1={L}
          y1={y(r)}
          x2={L + (R - L) * p}
          y2={y(r)}
          stroke={color}
          strokeWidth={width}
          strokeDasharray={dash ? "18 14" : undefined}
          style={{ filter: `drop-shadow(0 0 10px ${color})` }}
        />
        <text x={R + 30} y={y(r) + 14} fill={color} fontFamily={MONO} fontSize={40} opacity={p}>
          {label}
        </text>
      </g>
    );
  };
  // live price trace: wanders around the centre, then sags toward the floor
  const price = (u: number) => 2.95 + 0.045 * Math.sin(u * 9) * (1 - u) - 0.11 * u * u + 0.006 * Math.sin(u * 53) + 0.004 * Math.sin(u * 97);
  const tu = trace ? ip(t, trace, [0, 1]) : 0;
  const tracePts: string[] = [];
  if (trace) for (let i = 0; i <= 120 * tu; i++) tracePts.push(`${L + (i / 120) * (R - L)},${y(price(i / 120))}`);
  const head = trace ? { x: L + tu * (R - L), r: price(tu) } : null;
  const tag = (r: number, label: string, color: string, t0: number) => (
    <text x={L + 24} y={y(r) - 16} fill={color} fontFamily={CN} fontSize={28} letterSpacing={3} opacity={draw(t0) * 0.9}>
      {label}
    </text>
  );
  return (
    <Tilt rx={9} ry={-7 + Math.sin(t * 0.25) * 2.5} z={-40}>
    <svg width={W} height={H} style={{ position: "absolute", overflow: "visible" }}>
      <YAxis x={L - 20} top={top} bottom={bottom} lo={2.6} hi={3.3} step={0.1} opacity={draw(tCenter)} />
      <defs>
        <linearGradient id="band" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor={C.red} stopOpacity={0.06} />
          <stop offset="0.5" stopColor={C.teal} stopOpacity={0.05} />
          <stop offset="1" stopColor={C.red} stopOpacity={0.1} />
        </linearGradient>
      </defs>
      <rect x={L} y={y(3.132)} width={(R - L) * draw(tLower)} height={y(2.778) - y(3.132)} fill="url(#band)" />
      {/* grid */}
      {new Array(15).fill(0).map((_, i) => (
        <line key={`v${i}`} x1={L + i * 100} y1={top - 40} x2={L + i * 100} y2={bottom + 40} stroke={C.teal} strokeOpacity={0.07} />
      ))}
      {new Array(9).fill(0).map((_, i) => (
        <line key={`h${i}`} x1={L} y1={top + i * 92} x2={R} y2={top + i * 92} stroke={C.teal} strokeOpacity={0.07} />
      ))}
      {/* cage bars */}
      {new Array(28).fill(0).map((_, i) => (
        <line
          key={`c${i}`}
          x1={L + 25 + i * 50}
          x2={L + 25 + i * 50}
          y1={y(3.132)}
          y2={y(3.132) + (y(2.778) - y(3.132)) * bars}
          stroke={C.teal}
          strokeOpacity={0.35}
          strokeWidth={2}
        />
      ))}
      {line(2.95, C.teal, tCenter, "2.950", true)}
      {line(3.132, C.red, tUpper, "3.132")}
      {line(2.778, C.red, tLower, "2.778", false, 3 + emph * 4)}
      {emph > 0 ? (
        <rect x={L} y={y(2.778) - 8} width={R - L} height={16} fill={C.red} opacity={0.18 * pulse * emph} />
      ) : null}
      <text x={L} y={top - 60} fill={C.dim} fontFamily={MONO} fontSize={30} opacity={draw(tCenter)}>
        £ / DM · ERM BAND ±6%
      </text>
      {emph > 0 ? (
        <text x={L + 20} y={y(2.778) + 70} fill={C.red} fontFamily={CN} fontSize={52} opacity={emph}>
          生死线
        </text>
      ) : null}
      {tag(3.132, "上限 CEILING  +6%", C.red, tUpper)}
      {tag(2.95, "中心汇率 CENTRAL", C.teal, tCenter)}
      {tag(2.778, "下限 FLOOR  −6%", C.red, tLower)}
      {/* ±6% bracket */}
      <g opacity={draw(tLower)}>
        <path d={`M${R + 175} ${y(3.132)} h14 V${y(2.778)} h-14`} fill="none" stroke={C.white} strokeOpacity={0.5} strokeWidth={2} />
        <text x={R + 200} y={(y(3.132) + y(2.778)) / 2 + 10} fill={C.white} fontFamily={MONO} fontSize={28} opacity={0.7}>
          ±6%
        </text>
      </g>
      {tracePts.length > 1 ? (
        <>
          <polyline points={tracePts.join(" ")} fill="none" stroke={C.white} strokeWidth={3} strokeOpacity={0.9} style={{ filter: `drop-shadow(0 0 6px ${C.teal})` }} />
          {head ? (
            <g>
              <circle cx={head.x} cy={y(head.r)} r={9} fill="#fff" style={{ filter: `drop-shadow(0 0 12px ${C.teal})` }} />
              <rect x={head.x + 16} y={y(head.r) - 22} width={120} height={40} fill="rgba(10,13,18,0.85)" stroke={C.teal} strokeOpacity={0.6} />
              <text x={head.x + 28} y={y(head.r) + 8} fill={C.white} fontFamily={MONO} fontSize={26}>
                {head.r.toFixed(3)}
              </text>
            </g>
          ) : null}
        </>
      ) : null}
    </svg>
    </Tilt>
  );
};

/** Price pinned at the floor, a tiny chart. */
const MiniChart: React.FC<{ t: number; w?: number; h?: number }> = ({ t, w = 640, h = 360 }) => {
  const pts: string[] = [];
  for (let i = 0; i <= 60; i++) {
    const x = (i / 60) * w;
    const base = 2.95 - (i / 60) * 0.16;
    const r = base + Math.sin(i * 0.7 + t) * 0.008;
    pts.push(`${x},${rateY(r, 20, h - 20, 2.7, 3.2)}`);
  }
  const yFloor = rateY(2.778, 20, h - 20, 2.7, 3.2);
  return (
    <svg width={w} height={h}>
      <defs>
        <pattern id="hatch" width="14" height="14" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">
          <line x1="0" y1="0" x2="0" y2="14" stroke={C.dim} strokeWidth="2" />
        </pattern>
      </defs>
      <rect x={0} y={0} width={w} height={rateY(2.9, 20, h - 20, 2.7, 3.2)} fill="url(#hatch)" opacity={0.35} />
      <text x={20} y={60} fill={C.white} fontFamily={CN} fontSize={34}>
        上涨空间极小
      </text>
      <line x1={0} x2={w} y1={yFloor} y2={yFloor} stroke={C.red} strokeWidth={4} />
      <defs>
        <linearGradient id="mc-area" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor={C.teal} stopOpacity={0.35} />
          <stop offset="1" stopColor={C.teal} stopOpacity={0} />
        </linearGradient>
      </defs>
      <polygon points={`0,${h} ${pts.join(" ")} ${w},${h}`} fill="url(#mc-area)" opacity={0.35} />
      <g transform="translate(0,20)">
        <CandleSVG data={genCandles("mini", 34, 2.95, 2.795, 0.011, { curve: 0.1 })} shown={ip(t, [3.8, 6.8], [4, 34])} w={w} h={h - 40} lo={2.7} hi={3.2} ma={5} />
      </g>
      <text x={w - 140} y={yFloor + 44} fill={C.red} fontFamily={MONO} fontSize={32}>
        2.778
      </text>
    </svg>
  );
};

const NameCard: React.FC<{ t0: number; name: string; role: string; x: number; y: number }> = ({
  t0,
  name,
  role,
  x,
  y,
}) => {
  const t = useT();
  const a = ip(t, [t0, t0 + 0.4], [0, 1]);
  return (
    <div
      style={{
        position: "absolute",
        left: x,
        top: y,
        opacity: a,
        translate: `${ip(t, [t0, t0 + 0.6], [-30, 0], outExpo)}px 0px`,
        borderLeft: `6px solid ${C.teal}`,
        padding: "16px 28px",
        background: "rgba(10,13,18,0.75)",
      }}
    >
      <div style={{ fontFamily: MONO, fontSize: 52, color: C.white, letterSpacing: 4 }}>
        {name.slice(0, typed(t, t0, 30, name.length))}
      </div>
      <div style={{ fontFamily: MONO, fontSize: 28, color: C.teal, letterSpacing: 3, marginTop: 6 }}>{role}</div>
    </div>
  );
};

/** Grid of popping order windows (SELL GBP etc.). */
const OrderStorm: React.FC<{ t0: number; rate: number; label: string; color: string; max?: number }> = ({
  t0,
  rate,
  label,
  color,
  max = 60,
}) => {
  const t = useT();
  const n = Math.min(max, Math.floor(Math.max(0, t - t0) * rate * (1 + Math.max(0, t - t0) * 0.6)));
  return (
    <AbsoluteFill>
      {new Array(n).fill(0).map((_, i) => {
        const x = 80 + rnd(`ox${label}${i}`) * 1500;
        const y = 80 + rnd(`oy${label}${i}`) * 760;
        // spawn time of order i (inverse of the count formula above)
        const spawn = (-1 + Math.sqrt(1 + (2.4 * (i + 1)) / rate)) / 1.2;
        const age = Math.max(0, t - t0 - spawn);
        return (
          <div
            key={i}
            style={{
              position: "absolute",
              left: x,
              top: y,
              scale: String(1 + 0.35 * Math.exp(-age * 16)),
              opacity: Math.min(1, age * 14 + 0.15),
              width: 300,
              padding: "10px 16px",
              border: `2px solid ${color}`,
              background: "rgba(8,10,16,0.9)",
              fontFamily: MONO,
              fontSize: 30,
              color,
              boxShadow: `0 0 20px ${color}55`,
            }}
          >
            <div style={{ fontSize: 18, color: C.dim }}>ORDER #{(92091600 + i * 37).toString()}</div>
            {label} {fmtInt(5 + rnd(`oa${label}${i}`) * 495)}M
          </div>
        );
      })}
    </AbsoluteFill>
  );
};

const ReserveBar: React.FC<{ level: number }> = ({ level }) => {
  const t = useT();
  const crit = level < 0.25;
  return (
    <div style={{ position: "absolute", left: 110, bottom: 210, width: 560 }}>
      <div style={{ fontFamily: MONO, fontSize: 26, color: crit ? C.red : C.dim, letterSpacing: 3, marginBottom: 10 }}>
        {crit ? (Math.floor(t * 6) % 2 ? "RESERVES CRITICAL" : "") : "BoE FX RESERVES"}
      </div>
      <div style={{ height: 34, border: `2px solid ${crit ? C.red : C.teal}`, padding: 4 }}>
        <div
          style={{
            height: "100%",
            width: `${Math.max(0, level) * 100}%`,
            background: level < 0.5 ? C.red : C.teal,
            boxShadow: `0 0 18px ${level < 0.5 ? C.red : C.teal}`,
          }}
        />
      </div>
    </div>
  );
};

/** Crack lines radiating from a point. */
const Crack: React.FC<{ x: number; y: number; grow: number; seed: string; color?: string }> = ({
  x,
  y,
  grow,
  seed,
  color = C.white,
}) => {
  const paths: string[] = [];
  for (let k = 0; k < 12; k++) {
    let px = x;
    let py = y;
    let ang = (k / 12) * Math.PI * 2 + rnd(`${seed}a${k}`) * 0.4;
    let d = `M${px} ${py}`;
    const segs = 7;
    for (let s = 0; s < segs; s++) {
      const len = (40 + rnd(`${seed}l${k}${s}`) * 90) * grow;
      ang += (rnd(`${seed}t${k}${s}`) - 0.5) * 0.8;
      px += Math.cos(ang) * len;
      py += Math.sin(ang) * len * 0.6;
      d += ` L${px} ${py}`;
    }
    paths.push(d);
  }
  return (
    <svg width={W} height={H} style={{ position: "absolute" }}>
      {paths.map((d, i) => (
        <path key={i} d={d} fill="none" stroke={color} strokeWidth={i % 3 === 0 ? 3 : 1.5} opacity={0.9} />
      ))}
    </svg>
  );
};

/* ------------------------------------------------------------------ */
/* Prologue                                                            */
/* ------------------------------------------------------------------ */

export const S01: React.FC = () => {
  const t = useT();
  const date = "16.09.1992";
  const n = typed(t, 0.5, 6.25, date.length);
  const cityIn = ip(t, [2.8, 3.6], [0, 1]);
  return (
    <AbsoluteFill style={{ background: C.char }}>
      <AbsoluteFill style={{ opacity: cityIn, scale: String(ip(t, [2.8, 6], [1.08, 1.0])) }}>
        <AbsoluteFill style={{ background: `linear-gradient(${C.bg}, #04060A)` }} />
        {[0, 1].map((k) => (
          <div
            key={k}
            style={{
              position: "absolute",
              left: k ? 1320 : 520,
              top: 980,
              width: 90,
              height: 1300,
              transformOrigin: "50% 0%",
              rotate: `${180 + (k ? -1 : 1) * (14 + Math.sin(t * 0.5 + k * 2) * 12)}deg`,
              background: "linear-gradient(rgba(190,220,255,0.16), transparent 80%)",
              filter: "blur(10px)",
            }}
          />
        ))}
        <SkylineDetailed seed="london" t={t} baseY={H + 40} />
        {[0, 1, 2].map((k) => (
          <div
            key={`fog${k}`}
            style={{
              position: "absolute",
              left: -400 + ((t * (18 + k * 10) + k * 500) % 800) - 200,
              top: 620 + k * 120,
              width: 2600,
              height: 220,
              background: "radial-gradient(ellipse at center, rgba(150,175,205,0.10), transparent 70%)",
              filter: "blur(8px)",
            }}
          />
        ))}
        <Rain count={160} opacity={0.4} speed={0.35} />
      </AbsoluteFill>
      <Center>
        <Glow
          color={C.white}
          size={20}
          style={{
            fontFamily: MONO,
            fontSize: ip(t, [2.8, 3.6], [150, 90], outExpo),
            color: C.white,
            letterSpacing: 12,
            translate: `0px ${ip(t, [2.8, 3.6], [0, -330], outExpo)}px`,
          }}
        >
          {date.slice(0, n)}
          <span style={{ opacity: Math.floor(t * 3) % 2 ? 0 : 1 }}>▌</span>
        </Glow>
        <div
          style={{
            fontFamily: MONO,
            fontSize: 42,
            letterSpacing: 26,
            color: C.teal,
            opacity: ip(t, [2.2, 2.8], [0, 1]),
            translate: `0px ${ip(t, [2.8, 3.6], [20, -330], outExpo)}px`,
          }}
        >
          LONDON
        </div>
      </Center>
    </AbsoluteFill>
  );
};

export const S02: React.FC = () => {
  const t = useT();
  const remain = Math.max(0, 24 * 3600 - Math.pow(Math.max(0, t - 2.6), 2.2) * 2600);
  const hh = Math.floor(remain / 3600);
  const mm = Math.floor((remain % 3600) / 60);
  const ss = Math.floor(remain % 60);
  const pad = (v: number) => v.toString().padStart(2, "0");
  const curveFlash = t > 2.0 && t < 2.5;
  return (
    <AbsoluteFill style={{ background: C.bg }}>
      <Center>
        <div style={{ fontFamily: MONO, fontSize: 40, letterSpacing: 10, color: C.dim, opacity: ip(t, [0.2, 0.8], [0, 1]) }}>
          BUDAPEST · 1930 → NEW YORK · 1992
        </div>
        <Aberr amount={4}>
          <BigNum
            text={t < 2.6 ? "24:00:00" : `${pad(hh)}:${pad(mm)}:${pad(ss)}`}
            color={t > 2.6 ? C.red : C.white}
            size={230}
            opacity={ip(t, [0.5, 1.2], [0, 1])}
          />
        </Aberr>
        <div style={{ fontFamily: CN, fontSize: 48, color: C.white, opacity: ip(t, [3.2, 3.8], [0, 1]) }}>不到二十四小时</div>
        <div style={{ width: 1000, height: 6, background: "rgba(221,230,238,0.12)", marginTop: 26, opacity: ip(t, [2.4, 2.8], [0, 1]) }}>
          <div style={{ height: "100%", width: `${(remain / 86400) * 100}%`, background: t > 2.6 ? C.red : C.teal, boxShadow: `0 0 12px ${t > 2.6 ? C.red : C.teal}` }} />
        </div>
      </Center>
      <svg width={W} height={H} style={{ position: "absolute" }}>
        {(() => {
          const stops: [number, string, string][] = [
            [0.4, "1930", "BUDAPEST"],
            [0.9, "1947", "LONDON"],
            [1.4, "1956", "NEW YORK"],
            [1.9, "1992", "QUANTUM FUND"],
          ];
          const x0 = 360;
          const x1 = 1560;
          const yy = 860;
          const draw = ip(t, [0.3, 2.1], [0, 1], outExpo);
          return (
            <g opacity={ip(t, [3.0, 3.6], [1, 0.35])}>
              <line x1={x0} x2={x0 + (x1 - x0) * draw} y1={yy} y2={yy} stroke={C.teal} strokeOpacity={0.6} strokeWidth={2} />
              {stops.map(([t0, yr, city], i) => {
                const x = x0 + (i / (stops.length - 1)) * (x1 - x0);
                const o = ip(t, [t0, t0 + 0.25], [0, 1]);
                return (
                  <g key={yr} opacity={o}>
                    <circle cx={x} cy={yy} r={9 + 8 * Math.exp(-Math.max(0, t - t0) * 6)} fill={i === 3 ? C.red : C.teal} style={{ filter: `drop-shadow(0 0 10px ${i === 3 ? C.red : C.teal})` }} />
                    <text x={x} y={yy - 26} textAnchor="middle" fill={C.white} fontFamily={MONO} fontSize={40}>
                      {yr}
                    </text>
                    <text x={x} y={yy + 46} textAnchor="middle" fill={C.dim} fontFamily={MONO} fontSize={24} letterSpacing={4}>
                      {city}
                    </text>
                  </g>
                );
              })}
            </g>
          );
        })()}
      </svg>
      {curveFlash ? (
        <AbsoluteFill style={{ background: "rgba(10,13,18,0.92)" }}>
          <svg width={W} height={H}>
            <polyline
              points="0,300 300,330 600,360 900,380 1050,400 1100,900 1920,1000"
              fill="none"
              stroke={C.red}
              strokeWidth={8}
              style={{ filter: `drop-shadow(0 0 20px ${C.red})` }}
            />
          </svg>
        </AbsoluteFill>
      ) : null}
    </AbsoluteFill>
  );
};

export const S03: React.FC = () => {
  const t = useT();
  const cut = t > 4.5;
  return (
    <AbsoluteFill style={{ background: C.char }}>
      <Center style={{ scale: String(ip(t, [0, 6], [1, 1.22])) }}>
        <div style={{ opacity: ip(t, [0, 0.8], [0, 1]), translate: `0px ${cut ? 40 : 0}px`, rotate: cut ? "1.5deg" : "0deg" }}>
          <Facade color={cut ? C.red : C.teal} />
        </div>
      </Center>
      <div
        style={{
          position: "absolute",
          top: 90,
          width: "100%",
          textAlign: "center",
          fontFamily: MONO,
          fontSize: 34,
          letterSpacing: 10,
          color: cut ? C.red : C.teal,
        }}
      >
        {cut ? "1694 — 1992 · DEFENCE BREACHED" : "BANK OF ENGLAND · EST. 1694"}
      </div>
    </AbsoluteFill>
  );
};

export const S04: React.FC = () => {
  const t = useT();
  const v = ip(t, [0.3, 1.3], [0, 1e9], outExpo);
  const burn = ip(t, [3.1, 3.5, 3.9], [0, 1, 0]);
  const title = t > 3.5;
  return (
    <AbsoluteFill style={{ background: C.char }}>
      {!title ? (
        <Center>
          <BigNum text={`$${fmtInt(v)}`} color={C.red} size={170} scale={ip(t, [0.3, 3.2], [0.9, 1.05])} />
          <div style={{ fontFamily: MONO, fontSize: 34, letterSpacing: 8, color: C.dim, marginTop: 20 }}>PROFIT · 24H</div>
        </Center>
      ) : (
        <Center>
          <div
            style={{
              fontFamily: CN,
              fontSize: 150,
              fontWeight: 700,
              color: C.white,
              letterSpacing: 24,
              opacity: ip(t, [3.5, 4.3], [0, 1]),
              scale: String(ip(t, [3.5, 7], [1.08, 1])),
              textShadow: "0 0 40px rgba(221,230,238,0.25)",
            }}
          >
            黑色星期三
          </div>
          <div style={{ fontFamily: CN, fontSize: 88, color: C.white, marginTop: 10, opacity: ip(t, [4.0, 4.6], [0, 1]) }}>
            击穿 <span style={{ fontFamily: MONO, color: C.red, textShadow: `0 0 30px ${C.red}` }}>2.778</span>
          </div>
          <div style={{ fontFamily: MONO, fontSize: 32, letterSpacing: 14, color: C.teal, marginTop: 40, opacity: ip(t, [4.6, 5.2], [0, 1]) }}>
            BLACK WEDNESDAY · 16.09.1992
          </div>
        </Center>
      )}
      <AbsoluteFill
        style={{
          background: "radial-gradient(circle at 70% 40%, #FFF3D6 0%, #FF8A3D 25%, #B3122E 55%, transparent 75%)",
          opacity: burn,
          mixBlendMode: "screen",
        }}
      />
    </AbsoluteFill>
  );
};

/* ------------------------------------------------------------------ */
/* Act I                                                               */
/* ------------------------------------------------------------------ */

export const S05: React.FC = () => {
  const t = useT();
  const closed = ip(t, [2.7, 3.0], [0, 1], Easing2);
  return (
    <AbsoluteFill style={{ background: C.bg }}>
      <svg width={W} height={H} style={{ position: "absolute" }}>
        {new Array(12).fill(0).map((_, i) => {
          const a = (i / 12) * Math.PI * 2 + t * 0.06;
          return (
            <text
              key={i}
              x={960 + Math.cos(a) * 400}
              y={500 + Math.sin(a) * 400 + 18}
              fill="#E9D9A6"
              fontSize={52}
              textAnchor="middle"
              opacity={ip(t, [0.2 + i * 0.08, 0.6 + i * 0.08], [0, 0.8])}
            >
              ★
            </text>
          );
        })}
      </svg>
      <Floor3D t={t} top={830} opacity={0.3} />
      <Center style={{ translate: "0px -70px" }}>
        <Lock closed={closed} />
      </Center>
      {t < 3.4
        ? (() => {
            const back = Math.floor(ip(t, [0.25, 2.3], [0, 23], (u) => u * u * (3 - 2 * u)));
            const mi = 9 - back;
            const yr = 1992 + Math.floor((mi - 1) / 12);
            const mo = ((((mi - 1) % 12) + 12) % 12) + 1;
            const done = back >= 23;
            return (
              <div style={{ position: "absolute", left: 120, top: 380, fontFamily: MONO, opacity: ip(t, [0, 0.2, 2.9, 3.3], [0, 1, 1, 0]) }}>
                <div style={{ fontSize: 26, letterSpacing: 8, color: done ? C.white : C.teal, opacity: done ? 1 : Math.floor(t * 6) % 2 ? 0.4 : 1 }}>{done ? "■ 1990" : "◀◀ REWIND"}</div>
                <div style={{ fontSize: 120, fontWeight: 700, color: C.white, textShadow: extrude(C.teal, 8), marginTop: 6 }}>
                  {yr}.{String(mo).padStart(2, "0")}
                </div>
                <div style={{ width: 430, height: 4, background: "rgba(221,230,238,0.15)", marginTop: 16 }}>
                  <div style={{ width: `${(back / 23) * 100}%`, height: "100%", background: C.teal, boxShadow: `0 0 12px ${C.teal}` }} />
                </div>
              </div>
            );
          })()
        : null}
      <div
        style={{
          position: "absolute",
          right: 80,
          top: 250,
          textAlign: "right",
          transformOrigin: "100% 50%",
          fontFamily: MONO,
          fontWeight: 700,
          fontSize: 58,
          color: C.white,
          letterSpacing: 6,
          opacity: ip(t, [3.0, 3.4], [0, 1]),
          scale: String(t < 3.0 ? 1 : slam(t, 3.0, 1.2)),
          textShadow: extrude(C.teal, 8),
        }}
      >
        £1 = DM 2.95
      </div>
      <div style={{ position: "absolute", right: 120, top: 110, textAlign: "right", opacity: ip(t, [2.6, 3.2], [0, 1]) }}>
        <div style={{ fontFamily: MONO, fontSize: 56, color: C.white, letterSpacing: 6 }}>ERM</div>
        <div style={{ fontFamily: CN, fontSize: 36, color: C.teal }}>欧洲汇率机制 · 1990.10.08</div>
      </div>
    </AbsoluteFill>
  );
};

const Easing2 = (n: number) => 1 - Math.pow(1 - n, 3);

export const S06: React.FC = () => {
  const t = useT();
  return (
    <AbsoluteFill style={{ background: `radial-gradient(ellipse at 50% 40%, #0F1D33 0%, ${C.char} 70%)` }}>
      <Floor3D t={t} top={900} opacity={0.3} />
      <Cage tCenter={0.5} tUpper={3.0} tLower={4.0} tEmph={6.0} trace={[1.0, 10]} />
    </AbsoluteFill>
  );
};

export const S07: React.FC = () => {
  const t = useT();
  const fireworks = t > 5.0;
  return (
    <AbsoluteFill style={{ background: C.char }}>
      {!fireworks ? (
        <AbsoluteFill style={{ scale: String(ip(t, [0, 5.0], [1, 1.06])) }}>
          <Cage tCenter={-5} tUpper={-5} tLower={-5} tEmph={-5} bars={ip(t, [0.4, 3.5], [0, 1], inOut)} />
          <div
            style={{
              position: "absolute",
              left: 0,
              right: 0,
              top: 470,
              textAlign: "center",
              fontFamily: CN,
              fontSize: 96,
              color: C.white,
              letterSpacing: 20,
              opacity: ip(t, [3.0, 3.6], [0, 1]),
              textShadow: "0 0 30px rgba(0,0,0,0.9)",
            }}
          >
            承诺 · 枷锁
          </div>
        </AbsoluteFill>
      ) : (
        <AbsoluteFill style={{ background: "linear-gradient(#04060C, #0B1426 70%, #120E10)" }}>
          <svg width={W} height={H} style={{ position: "absolute" }}>
            {new Array(14).fill(0).map((_, k) => {
              const cx = k % 2 ? 1250 + rnd(`fx${k}`) * 520 : 150 + rnd(`fx${k}`) * 520;
              const cy = 150 + rnd(`fy${k}`) * 260;
              const t0 = 5.0 + rnd(`ft${k}`) * 2.6;
              const p = (t - t0) / 1.5;
              if (p < 0 || p > 1) return null;
              const palette = ["#FFD36B", "#E5173F", "#F4F7FA", "#2EC4C6"];
              const col = palette[k % 4];
              return (
                <g key={k} opacity={1 - p * p}>
                  {new Array(32).fill(0).map((_, j) => {
                    const a = (j / 32) * Math.PI * 2;
                    const r = Math.sqrt(p) * (170 + rnd(`fr${k}`) * 110);
                    const r0 = Math.max(0, r - 26);
                    const sag = p * p * 70;
                    return (
                      <line
                        key={j}
                        x1={cx + Math.cos(a) * r0}
                        y1={cy + Math.sin(a) * r0 + sag * 0.7}
                        x2={cx + Math.cos(a) * r}
                        y2={cy + Math.sin(a) * r + sag}
                        stroke={col}
                        strokeWidth={3}
                        strokeLinecap="round"
                      />
                    );
                  })}
                  <circle cx={cx} cy={cy} r={30 * (1 - p)} fill={col} opacity={0.35 * (1 - p)} />
                </g>
              );
            })}
          </svg>
          <div style={{ position: "absolute", left: 310, top: 400, opacity: ip(t, [5.0, 5.6], [0, 1]), translate: `0px ${ip(t, [5.0, 6.2], [40, 0], outExpo)}px` }}>
            <BrandenburgGate glow={0.8 + 0.4 * Math.sin(t * 3)} />
          </div>
          {/* crowd */}
          <svg width={W} height={H} style={{ position: "absolute" }}>
            {new Array(70).fill(0).map((_, i) => {
              const x = (i / 70) * W + rnd(`cx${i}`) * 20;
              const h = 60 + rnd(`ch${i}`) * 60;
              const bob = Math.abs(Math.sin(t * 4 + rnd(`cb${i}`) * 6)) * 10;
              const y = H - h + bob;
              return (
                <g key={i} fill="#030408">
                  <circle cx={x} cy={y - 18} r={14} />
                  <rect x={x - 22} y={y - 6} width={44} height={h + 10} rx={16} />
                  {i % 9 === 0 ? <line x1={x + 14} y1={y} x2={x + 30} y2={y - 60 - bob} stroke="#030408" strokeWidth={8} strokeLinecap="round" /> : null}
                </g>
              );
            })}
          </svg>
          <div style={{ position: "absolute", left: 0, right: 0, top: 120, textAlign: "center" }}>
            <Aberr amount={3}>
              <div style={{ fontFamily: MONO, fontSize: 72, color: C.white, letterSpacing: 12 }}>03.10.1990</div>
            </Aberr>
            <div style={{ display: "flex", justifyContent: "center", margin: "12px 0" }}>
              {["#111", "#E5173F", "#FFD36B"].map((c) => (
                <div key={c} style={{ width: 90 * ip(t, [5.2, 5.8], [0, 1], outExpo), height: 6, background: c, boxShadow: c === "#111" ? "none" : `0 0 10px ${c}` }} />
              ))}
            </div>
            <div style={{ fontFamily: CN, fontSize: 56, color: C.white, letterSpacing: 12, fontWeight: 900 }}>两德统一</div>
          </div>
        </AbsoluteFill>
      )}
    </AbsoluteFill>
  );
};

export const S08: React.FC = () => {
  const t = useT();
  const de = ip(t, [0.5, 3.5], [6.0, 8.75], outExpo);
  const ue = ip(t, [4.2, 7.0], [6.9, 10], outExpo);
  const house = ip(t, [4.6, 7.4], [0, 1], outExpo);
  const steps: [string, number][] = [
    ["1990", 6.0],
    ["91·2", 6.5],
    ["91·8", 7.5],
    ["91·12", 8.0],
    ["92·7", 8.75],
  ];
  const rightIn = ip(t, [3.8, 4.6], [0, 1], outExpo);
  const hp = new Array(13).fill(0).map((_, i) => {
    const u = i / 12;
    const v = 1 - u * 0.75 - Math.sin(u * 7) * 0.05;
    return [40 + u * 620 * house, 40 + (1 - v) * 220] as [number, number];
  });
  return (
    <AbsoluteFill style={{ background: `radial-gradient(ellipse at 50% 45%, #10203A 0%, ${C.bg} 75%)` }}>
      <Floor3D t={t} top={860} opacity={0.3} />
      <Tilt rx={5} ry={Math.sin(t * 0.2) * 2} z={-60}>
        <Glass style={{ left: 110, top: 120, width: 820, height: 760, transformOrigin: "100% 50%", transform: "rotateY(12deg)", padding: "40px 50px", opacity: ip(t, [0, 0.6], [0, 1]) }}>
          <div style={{ fontFamily: MONO, fontSize: 36, letterSpacing: 8, color: C.white }}>BUNDESBANK</div>
          <div style={{ fontFamily: CN, fontSize: 30, color: C.teal, letterSpacing: 4 }}>德国央行 · 贴现率</div>
          <div style={{ fontFamily: MONO, fontSize: 130, fontWeight: 700, color: C.white, textShadow: extrude(C.teal, 10), marginTop: 10 }}>
            {de.toFixed(2)}%<span style={{ color: C.teal }}>↑</span>
          </div>
          <div style={{ position: "absolute", left: 60, right: 60, bottom: 110, height: 300, display: "flex", alignItems: "flex-end", justifyContent: "space-around", transformStyle: "preserve-3d", transform: "translateZ(90px) rotateX(10deg) rotateY(-14deg)" }}>
            {steps.map(([lab, v], i) => {
              const on = ip(de, [steps[i][1] - 0.4, steps[i][1]], [0, 1]);
              const grow = i === 0 ? ip(t, [0.4, 0.9], [0, 1]) : on;
              return (
                <div key={lab} style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 10, transformStyle: "preserve-3d" }}>
                  <div style={{ fontFamily: MONO, fontSize: 24, color: C.white, opacity: grow }}>{v.toFixed(2)}</div>
                  <Box3D w={80} h={Math.max(2, (v / 9) * 250 * grow)} d={80} col={C.teal} glow={i === steps.length - 1 && grow > 0.9} />
                  <div style={{ fontFamily: MONO, fontSize: 20, color: C.dim }}>{lab}</div>
                </div>
              );
            })}
          </div>
          <div style={{ position: "absolute", left: 50, bottom: 40, fontFamily: CN, fontSize: 34, color: C.white, opacity: ip(t, [2.5, 3.2], [0, 1]) }}>
            马克：越来越硬
          </div>
        </Glass>
        <Glass
          col={C.red}
          style={{ left: 990, top: 120, width: 820, height: 760, transformOrigin: "0% 50%", transform: `rotateY(${-12 - 80 * (1 - rightIn)}deg)`, padding: "40px 50px", opacity: rightIn }}
        >
          <div style={{ fontFamily: MONO, fontSize: 36, letterSpacing: 8, color: C.white }}>UNITED KINGDOM</div>
          <div style={{ fontFamily: CN, fontSize: 30, color: C.red, letterSpacing: 4 }}>英国 · 衰退</div>
          <div style={{ fontFamily: CN, fontSize: 28, color: C.dim, marginTop: 24 }}>失业率</div>
          <div style={{ fontFamily: MONO, fontSize: 120, fontWeight: 700, color: C.red, textShadow: extrude(C.red, 10) }}>≈{ue.toFixed(1)}%↑</div>
          <div style={{ fontFamily: CN, fontSize: 28, color: C.dim, marginTop: 20 }}>房价 HOUSE PRICES ▼</div>
          <svg width={720} height={280} style={{ marginTop: 6 }}>
            <defs>
              <linearGradient id="s08-hp" x1="0" y1="0" x2="0" y2="1">
                <stop offset="0" stopColor={C.red} stopOpacity={0.35} />
                <stop offset="1" stopColor={C.red} stopOpacity={0} />
              </linearGradient>
            </defs>
            {[0, 1, 2, 3].map((i) => (
              <line key={i} x1={40} x2={680} y1={40 + i * 70} y2={40 + i * 70} stroke={C.white} strokeOpacity={0.06} />
            ))}
            <polygon points={`40,270 ${hp.map((p) => p.join(",")).join(" ")} ${hp[hp.length - 1][0]},270`} fill="url(#s08-hp)" />
            <polyline points={hp.map((p) => p.join(",")).join(" ")} fill="none" stroke={C.red} strokeWidth={5} style={{ filter: `drop-shadow(0 0 8px ${C.red})` }} />
            <circle cx={hp[hp.length - 1][0]} cy={hp[hp.length - 1][1]} r={9} fill="#fff" opacity={house} />
          </svg>
        </Glass>
      </Tilt>
    </AbsoluteFill>
  );
};

export const S09: React.FC = () => {
  const t = useT();
  const bomb = t > 6.0;
  const remain = Math.max(0, 6 - Math.floor((t - 6.0) * 2) * 0.5);
  return (
    <AbsoluteFill style={{ background: C.char }}>
      {!bomb ? (
        <>
          <Center style={{ translate: "0px -60px" }}>
            <CRT width={1300} height={560} label="ARCHIVE · 10 DOWNING STREET · 1992">
              <div style={{ position: "absolute", right: 70, top: 40, opacity: ip(t, [0, 0.8], [0, 1]), scale: String(ip(t, [0, 6], [1.04, 1])) }}>
                <Door10 glow={0.8 + 0.2 * Math.sin(t * 2)} />
              </div>
              <NameCard t0={0.3} name="JOHN MAJOR" role="PRIME MINISTER · 首相" x={70} y={110} />
              <NameCard t0={1.2} name="NORMAN LAMONT" role="CHANCELLOR · 财政大臣" x={190} y={290} />
            </CRT>
          </Center>
          <div
            style={{
              position: "absolute",
              width: "100%",
              top: 770,
              textAlign: "center",
              fontFamily: CN,
              fontSize: 72,
              color: C.white,
              letterSpacing: 16,
              opacity: ip(t, [3.0, 3.4], [0, 1]),
            }}
          >
            不贬值 · 不退出
          </div>
        </>
      ) : (
        <>
          <Cage tCenter={-5} tUpper={-5} tLower={-5} tEmph={-5} />
          <Center style={{ translate: "0px -330px" }}>
            <BigNum text={`00:00:${remain.toFixed(1).padStart(4, "0")}`} color={C.red} size={120} />
          </Center>
        </>
      )}
    </AbsoluteFill>
  );
};

/* ------------------------------------------------------------------ */
/* Act II                                                              */
/* ------------------------------------------------------------------ */

export const S10: React.FC = () => {
  const t = useT();
  return (
    <AbsoluteFill style={{ background: `linear-gradient(#060A14, ${C.bg})` }}>
      <AbsoluteFill style={{ scale: String(ip(t, [0, 9], [1.12, 1])) }}>
        <SkylineDetailed seed="nyc" t={t} baseY={H + 120} tint="#5FA8FF" />
      </AbsoluteFill>
      <AbsoluteFill style={{ background: "linear-gradient(90deg, rgba(5,7,12,0.85), transparent 70%)" }} />
      <div style={{ position: "absolute", left: 110, top: 100, fontFamily: MONO, fontSize: 36, letterSpacing: 10, color: C.teal, opacity: ip(t, [0.2, 0.8], [0, 1]) }}>
        NEW YORK · QUANTUM FUND
      </div>
      <div style={{ position: "absolute", left: 960, top: 200, opacity: ip(t, [0, 0.8], [0, 1]), scale: String(ip(t, [0, 10], [0.9, 0.98])) }}>
        <Globe
          t={t}
          r={330}
          arc={ip(t, [0.6, 2.8], [0, 1], inOut)}
          from={[51.5, -0.13, "LONDON"]}
          to={[40.7, -74.0, "NEW YORK"]}
        />
      </div>
      <div style={{ position: "absolute", left: 1000, top: 930, fontFamily: MONO, fontSize: 24, letterSpacing: 6, color: C.dim, opacity: ip(t, [3.4, 4.0], [0, 1]) }}>
        LONDON ⟷ NEW YORK · 5,570 KM
      </div>
      <NameCard t0={3.0} name="GEORGE SOROS" role="QUANTUM FUND" x={110} y={360} />
      <NameCard t0={5.5} name="STANLEY DRUCKENMILLER" role="LEAD PORTFOLIO MANAGER" x={110} y={560} />
    </AbsoluteFill>
  );
};

export const S11: React.FC = () => {
  const t = useT();
  return (
    <AbsoluteFill style={{ background: C.bg }}>
      <AbsoluteFill style={{ opacity: ip(t, [3.6, 4.2], [1, 0.12]) }}>
        <Scale tilt={ip(t, [0.3, 1.5], [0, -6], outExpo)} rightBlock={0} leftLabel="最坏：小额亏损" rightLabel="" />
      </AbsoluteFill>
      <Center style={{ opacity: ip(t, [3.8, 4.4], [0, 1]), translate: "0px -40px" }}>
        <div style={{ border: `1px solid ${C.tealDim}`, background: "rgba(10,13,18,0.85)" }}>
          <MiniChart t={t} w={1100} h={560} />
        </div>
      </Center>
      <div style={{ position: "absolute", left: 110, top: 100, fontFamily: MONO, fontSize: 34, letterSpacing: 8, color: C.dim }}>
        ASYMMETRIC BET · 不对称赌局
      </div>
    </AbsoluteFill>
  );
};

export const S12: React.FC = () => {
  const t = useT();
  const drop = ip(t, [1.0, 1.3], [0, 1]);
  const coin = t > 6.0;
  return (
    <AbsoluteFill style={{ background: C.bg }}>
      <AbsoluteFill style={{ opacity: coin ? ip(t, [6.0, 6.5], [1, 0.15]) : 1 }}>
        <Scale tilt={ip(t, [1.0, 1.6], [-6, 16], outExpo)} rightBlock={drop} leftLabel="输：小钱" rightLabel="赢：天文数字" />
      </AbsoluteFill>
      {coin ? (
        <Center>
          <Coin angle={(t - 6) * 2.4} />
        </Center>
      ) : null}
    </AbsoluteFill>
  );
};

export const S13: React.FC = () => {
  const t = useT();
  const strike = ip(t, [2.0, 2.3], [0, 1]);
  const jugular = t > 6.0;
  return (
    <AbsoluteFill style={{ background: jugular || t > 5.5 ? "#000" : C.char }}>
      {t < 5.5 ? (
        <Center>
          <div style={{ position: "relative" }}>
            <BigNum text="$1.5B" size={260} />
            <div
              style={{
                position: "absolute",
                left: -20,
                top: "52%",
                height: 14,
                width: `${strike * 110}%`,
                background: C.red,
                rotate: "-4deg",
                boxShadow: `0 0 30px ${C.red}`,
              }}
            />
          </div>
          <div style={{ fontFamily: CN, fontSize: 44, color: C.dim, marginTop: 20, opacity: ip(t, [2.4, 3.0], [0, 1]) }}>
            太保守了。
          </div>
        </Center>
      ) : null}
      {jugular ? (
        <Center>
          <div
            style={{
              fontFamily: SERIF,
              fontWeight: 900,
              fontSize: 116,
              color: C.white,
              letterSpacing: 4,
              scale: String(ip(t, [6.0, 9], [1.04, 1])),
              opacity: ip(t, [6.0, 6.1], [0, 1]),
            }}
          >
            GO FOR THE JUGULAR
          </div>
          <div style={{ fontFamily: CN, fontSize: 64, color: C.red, marginTop: 10, letterSpacing: 20 }}>直击咽喉</div>
          <div style={{ fontFamily: CN, fontSize: 28, color: C.dim, marginTop: 40 }}>据德鲁肯米勒回忆</div>
        </Center>
      ) : null}
    </AbsoluteFill>
  );
};

export const S14: React.FC = () => {
  const t = useT();
  const phase = t < 2.5 ? 0 : t < 5.5 ? 1 : t < 9.5 ? 2 : 3;
  return (
    <AbsoluteFill style={{ background: C.char }}>
      {phase === 0 ? (
        <Center>
          <BigNum text={`$${fmtInt(ip(t, [0.2, 1.2], [1.5e9, 1e10], outExpo))}`} color={C.red} size={150} scale={t < 1.2 ? 1 : slam(t, 1.2, 1.15)} />
        </Center>
      ) : null}
      {phase === 1 ? (
        <AbsoluteFill>
          <Floor3D t={t} top={820} opacity={0.3} />
          {new Array(18).fill(0).map((_, i) => {
            const p = ((t - 2.5) * 0.45 + rnd(`fl${i}`)) % 1;
            const y = 140 + rnd(`fy${i}`) * 700;
            const isDM = p > 0.5;
            return (
              <div
                key={i}
                style={{
                  position: "absolute",
                  left: 100 + p * 1650,
                  top: y,
                  fontFamily: isDM ? MONO : SERIF,
                  fontSize: isDM ? 40 : 56,
                  color: isDM ? C.teal : C.white,
                  opacity: Math.sin(p * Math.PI) * 0.25,
                }}
              >
                {isDM ? "DM" : "£"}
              </div>
            );
          })}
          <Tilt rx={10} ry={-8 + Math.sin(t * 0.4) * 3} z={-40}>
            {(
              [
                ["①", "BORROW £", "借入英镑", C.white, 2.6],
                ["②", "SELL £", "抛售英镑", C.red, 3.1],
                ["③", "BUY DM", "买入马克", C.teal, 3.6],
              ] as [string, string, string, string, number][]
            ).map(([n, en, cn, col, t0], i) => {
              const e = ip(t, [t0, t0 + 0.4], [0, 1], outExpo);
              return (
                <Glass
                  key={en}
                  col={col === C.white ? C.teal : col}
                  style={{
                    left: 170 + i * 560,
                    top: 330,
                    width: 460,
                    height: 300,
                    padding: "34px 40px",
                    opacity: e,
                    transform: `translateZ(${(1 - e) * -300}px)`,
                  }}
                >
                  <div style={{ fontFamily: MONO, fontSize: 30, color: C.dim }}>{n}</div>
                  <div style={{ fontFamily: MONO, fontSize: 66, fontWeight: 700, color: col, textShadow: extrude(col === C.red ? C.red : C.teal, 8), marginTop: 10 }}>{en}</div>
                  <div style={{ fontFamily: CN, fontSize: 40, color: C.white, marginTop: 14, letterSpacing: 6 }}>{cn}</div>
                </Glass>
              );
            })}
            <svg width={W} height={H} style={{ position: "absolute", overflow: "visible" }}>
              {[0, 1].map((i) => {
                const x0 = 630 + i * 560;
                const on = ip(t, [3.1 + i * 0.5, 3.4 + i * 0.5], [0, 1]);
                return (
                  <g key={i} opacity={on}>
                    <line x1={x0 + 10} x2={x0 + 90} y1={480} y2={480} stroke={C.white} strokeWidth={4} strokeOpacity={0.7} />
                    <polygon points={`${x0 + 90},468 ${x0 + 110},480 ${x0 + 90},492`} fill={C.white} />
                    {[0, 1, 2].map((k) => {
                      const u = ((t * 1.2 + k / 3) % 1);
                      return <circle key={k} cx={x0 + 10 + u * 90} cy={480} r={5} fill={i ? C.teal : C.red} style={{ filter: `drop-shadow(0 0 8px ${i ? C.teal : C.red})` }} />;
                    })}
                  </g>
                );
              })}
            </svg>
          </Tilt>
          <div style={{ position: "absolute", left: 0, right: 0, top: 720, textAlign: "center", fontFamily: MONO, fontSize: 40, color: C.red, letterSpacing: 10, opacity: ip(t, [4.2, 4.6], [0, 1]) }}>
            SHORT £ · TARGET &lt; 2.778
          </div>
        </AbsoluteFill>
      ) : null}
      {phase === 2 ? (
        <AbsoluteFill>
        <Floor3D t={t} col={C.red} top={850} opacity={0.25} />
        <Tilt rx={6} ry={7 - (t - 5.5) * 1.2} z={-30}>
        <Center>
          <CRT width={1250} height={620} label="HANDELSBLATT · 15.09.1992">
            <div style={{ padding: "90px 90px" }}>
              <div style={{ fontFamily: MONO, fontSize: 30, color: C.dim, letterSpacing: 6 }}>BUNDESBANK · PRESIDENT</div>
              <div style={{ fontFamily: MONO, fontSize: 70, color: C.white, letterSpacing: 4, marginTop: 10 }}>HELMUT SCHLESINGER</div>
              <Aberr amount={3} style={{ fontFamily: CN, fontSize: 64, color: C.red, marginTop: 70, opacity: ip(t, [8.0, 8.3], [0, 1]) }}>
                “一些货币，可能需要调整。”
              </Aberr>
            </div>
          </CRT>
        </Center>
        </Tilt>
        </AbsoluteFill>
      ) : null}
      {phase === 3 ? (() => {
        const hx = 150 + ip(t, [9.5, 12.2], [0, 1300], (u) => u * (0.6 + 0.4 * u));
        const secs = Math.min(59.9, 55 + ip(t, [9.5, 12], [0, 5]));
        return (
          <AbsoluteFill>
            <Floor3D t={t} col={C.red} top={800} opacity={0.22} />
            <svg width={W} height={H} style={{ position: "absolute" }}>
              <defs>
                <linearGradient id="fuse-burn" gradientUnits="userSpaceOnUse" x1={150} x2={Math.max(151, hx)} y1={0} y2={0}>
                  <stop offset="0" stopColor="#1A1E26" />
                  <stop offset="0.85" stopColor="#5A2A12" />
                  <stop offset="1" stopColor="#FF8A3D" />
                </linearGradient>
              </defs>
              {/* the wall: a 3D slab */}
              <polygon points="1500,150 1530,132 1530,912 1500,930" fill="#5A0A1C" />
              <rect x={1488} y={150} width={14} height={780} fill={C.red} style={{ filter: `drop-shadow(0 0 18px ${C.red})` }} />
              <line x1={150} y1={540} x2={1490} y2={540} stroke="#3A4250" strokeWidth={8} strokeDasharray="4 10" />
              <line x1={150} y1={540} x2={hx} y2={540} stroke="url(#fuse-burn)" strokeWidth={10} />
              <line x1={Math.max(150, hx - 260)} y1={540} x2={hx} y2={540} stroke="#FF8A3D" strokeWidth={4} opacity={0.6} style={{ filter: "drop-shadow(0 0 12px #FF8A3D)" }} />
              {new Array(18).fill(0).map((_, i) => {
                const age = ((t * 3 + rnd(`sp${i}`)) % 1);
                const a = -Math.PI / 2 + (rnd(`sa${i}`) - 0.5) * 2.6;
                const d = age * (60 + rnd(`sd${i}`) * 90);
                return (
                  <circle
                    key={i}
                    cx={hx + Math.cos(a) * d - age * 30}
                    cy={540 + Math.sin(a) * d + age * age * 80}
                    r={2.5 * (1 - age) + 0.5}
                    fill={i % 3 ? "#FFD36B" : "#fff"}
                    opacity={1 - age}
                  />
                );
              })}
              <circle cx={hx} cy={540} r={14 + Math.sin(t * 50) * 5} fill="#FFB347" style={{ filter: "drop-shadow(0 0 30px #FF8A3D)" }} />
            </svg>
            <div style={{ position: "absolute", left: 1560, top: 500, fontFamily: MONO, fontSize: 64, fontWeight: 700, color: C.red, textShadow: extrude(C.red, 8) }}>2.778</div>
            <div style={{ position: "absolute", left: 0, right: 0, top: 200, textAlign: "center", fontFamily: MONO }}>
              <div style={{ fontSize: 30, color: C.dim, letterSpacing: 12 }}>15.09.1992 · FRANKFURT → LONDON</div>
              <div style={{ fontSize: 110, fontWeight: 700, color: C.white, letterSpacing: 6, textShadow: extrude(C.teal, 8) }}>
                23:59:{secs.toFixed(1).padStart(4, "0")}
              </div>
            </div>
          </AbsoluteFill>
        );
      })() : null}
    </AbsoluteFill>
  );
};

/* ------------------------------------------------------------------ */
/* Act III                                                             */
/* ------------------------------------------------------------------ */

export const S15: React.FC = () => {
  const t = useT();
  return (
    <AbsoluteFill style={{ background: C.char }}>
      <Floor3D t={t} col={C.red} top={760} opacity={0.25} />
      <Center style={{ opacity: ip(t, [0, 0.4, 3.0, 5.0], [0, 1, 1, 0.12]), translate: "0px -40px" }}>
        <div style={{ fontFamily: MONO, fontSize: 34, color: C.dim, letterSpacing: 14 }}>LONDON · FX OPEN</div>
        <div style={{ fontFamily: MONO, fontSize: 220, fontWeight: 700, color: C.white, textShadow: extrude(C.red, 12) }}>08:00</div>
      </Center>
      <OrderStorm t0={0.6} rate={3} label="SELL GBP" color={C.red} />
      <Stamp text="WED 16 SEP 1992 · 08:00" />
    </AbsoluteFill>
  );
};

export const S16: React.FC = () => {
  const t = useT();
  const rt = useRealT();
  const beat = Math.floor(rt / BEAT);
  const variant = beat % 3;
  return (
    <AbsoluteFill style={{ background: C.char }}>
      <Floor3D t={t} top={800} opacity={0.28} />
      <Center style={{ opacity: 0.18, scale: String(1.15 + (rt % BEAT) * 0.02), translate: "0px 60px" }}>
        <Facade color={C.teal} />
      </Center>
      <Center>
        {variant === 0 ? <BigNum text="BUY £" color={C.teal} size={220} scale={slam(rt, beat * BEAT, 1.12)} /> : null}
        {variant === 1 ? (
          <div style={{ fontFamily: CN, fontSize: 300, color: C.teal, scale: String(slam(rt, beat * BEAT, 1.15)), textShadow: `0 0 40px ${C.teal}` }}>买</div>
        ) : null}
        {variant === 2 ? (
          <div style={{ fontFamily: MONO, fontSize: 70, color: C.white, letterSpacing: 6 }}>
            BANK OF ENGLAND · BID {(2.778 + rnd(`bid${beat}`) * 0.004).toFixed(4)}
          </div>
        ) : null}
      </Center>
      <ReserveBar level={ip(t, [0, 7], [1, 0.45])} />
      <Stamp text="WED 16 SEP 1992 · 08:40" />
    </AbsoluteFill>
  );
};

export const S17: React.FC = () => {
  const t = useT();
  const v = ip(t, [0, 2.2, 4.0, 5.5], [2.79, 2.787, 2.785, 2.78]) + (rnd(Math.floor(t * 12)) - 0.5) * 0.0008;
  const black = t > 5.5;
  const flash = Math.sin(t * (6 + t * 6)) > 0;
  return (
    <AbsoluteFill style={{ background: black ? "#000" : C.char }}>
      {!black ? (
        <svg width={1760} height={560} style={{ position: "absolute", left: 80, top: 421, opacity: 0.5, overflow: "visible" }}>
          <CandleSVG
            data={genCandles("s17", 40, 2.803, 2.7786, 0.0022, { pin: 2.778, ramp: 1.6, curve: 0.5 })}
            shown={ip(t, [0, 5.4], [3, 40])}
            w={1760}
            h={560}
            lo={2.772}
            hi={2.81}
            volH={110}
            ma={5}
          />
        </svg>
      ) : null}
      {!black ? (
        <Center style={{ translate: "0px -60px" }}>
          <div style={{ fontFamily: MONO, fontSize: 48, color: C.dim, letterSpacing: 10 }}>£ / DM</div>
          <BigNum text={v.toFixed(3)} color={v < 2.786 ? C.red : C.white} size={300} />
        </Center>
      ) : null}
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          top: 760,
          height: 8,
          background: C.red,
          opacity: black ? 1 : flash ? 1 : 0.35,
          boxShadow: `0 0 ${ip(t, [0, 5.5], [10, 60])}px ${C.red}`,
        }}
      />
      <div style={{ position: "absolute", right: 120, top: 790, fontFamily: MONO, fontSize: 44, color: C.red }}>2.778</div>
    </AbsoluteFill>
  );
};

export const S18: React.FC = () => {
  const rt = useRealT();
  const beat = Math.floor(rt / BEAT);
  const v = beat % 4;
  return (
    <AbsoluteFill style={{ background: C.char }}>
      {beat === 0 || v === 0 ? (
        <AbsoluteFill>
          <div style={{ position: "absolute", left: 0, right: 0, top: 536, height: 12, background: C.red, boxShadow: `0 0 50px ${C.red}` }} />
          <Crack x={960} y={542} grow={ip(rt - beat * BEAT, [0, 0.25], [0.2, 1.4], outExpo)} seed={`c${beat}`} />
          <Center style={{ translate: "0px -200px" }}>
            <BigNum text="2.778" color={C.red} size={200} scale={slam(rt, beat * BEAT, 1.4)} />
          </Center>
        </AbsoluteFill>
      ) : null}
      {v === 1 ? (
        <Center>
          <div style={{ fontFamily: CN, fontSize: 280, color: C.white, scale: String(slam(rt, beat * BEAT, 1.2)) }}>触线</div>
        </Center>
      ) : null}
      {v === 2 ? (
        <Center>
          <Aberr amount={8}>
            <BigNum text="SELL GBP" color={C.red} size={230} scale={slam(rt, beat * BEAT, 1.2)} />
          </Aberr>
        </Center>
      ) : null}
      {v === 3 ? (
        <Center>
          <div style={{ scale: String(slam(rt, beat * BEAT, 1.15)), translate: `0px ${ip(rt - beat * BEAT, [0, 0.12], [-80, 0])}px` }}>
            <Handset />
          </div>
        </Center>
      ) : null}
    </AbsoluteFill>
  );
};

export const S19: React.FC = () => {
  const t = useT();
  const twelve = t > 4.0;
  return (
    <AbsoluteFill style={{ background: C.char }}>
      <Center style={{ opacity: ip(t, [0, 0.6], [0, 0.28]), scale: String(ip(t, [0, 8], [1.25, 1.12])), translate: "0px 60px" }}>
        <Facade color={twelve ? C.red : C.teal} />
      </Center>
      <Stamp text="WED 16 SEP 1992 · 11:00" />
      <div style={{ position: "absolute", left: 110, top: 200, fontFamily: CN, fontSize: 52, color: C.white }}>英格兰银行 · 加息</div>
      <Center>
        {t > 2.0 && !twelve ? <BigNum text="10%" size={420} scale={slam(t, 2.0, 1.5)} /> : null}
        {twelve ? <BigNum text="12%" color={C.red} size={480} scale={slam(t, 4.0, 1.8)} /> : null}
      </Center>
      {twelve
        ? new Array(14).fill(0).map((_, i) => {
            const p = ip(t, [4.0, 5.5], [0, 1], outExpo);
            const a = rnd(`sh${i}`) * Math.PI * 2;
            return (
              <div
                key={i}
                style={{
                  position: "absolute",
                  left: 960 + Math.cos(a) * p * 900,
                  top: 540 + Math.sin(a) * p * 600,
                  width: 40 + rnd(`sw${i}`) * 80,
                  height: 10 + rnd(`sh2${i}`) * 30,
                  background: C.white,
                  opacity: 1 - p,
                  rotate: `${p * 400 * (rnd(`sr${i}`) - 0.5)}deg`,
                }}
              />
            );
          })
        : null}
    </AbsoluteFill>
  );
};

export const S20: React.FC = () => {
  const t = useT();
  return (
    <AbsoluteFill style={{ background: C.char }}>
      {t < 1.0 ? (
        <Center>
          <div style={{ fontFamily: CN, fontSize: 150, fontWeight: 900, color: C.white, letterSpacing: 30, scale: String(slam(t, 0, 1.3)), textShadow: extrude(C.red, 10) }}>没用。</div>
        </Center>
      ) : (
        <>
          <OrderStorm t0={1.0} rate={10} label="SELL GBP" color={C.red} max={90} />
          {new Array(6).fill(0).map((_, i) => {
            const t0 = 1.5 + i * 0.9;
            const p = ip(t, [t0, t0 + 0.6], [0, 1]);
            if (p <= 0 || p >= 1) return null;
            return (
              <div
                key={i}
                style={{
                  position: "absolute",
                  left: rnd(`rp${i}`) * 1400,
                  top: 100 + p * 700,
                  width: 360,
                  height: 90,
                  background: "#EDE6D6",
                  opacity: 0.85 * (1 - p),
                  rotate: `${(rnd(`rr${i}`) - 0.5) * 60 + p * 90}deg`,
                  clipPath: "polygon(0 0, 100% 10%, 92% 100%, 4% 85%)",
                  fontFamily: MONO,
                  fontSize: 28,
                  color: "#222",
                  padding: 14,
                }}
              >
                QUOTE £/DM 2.77{i}
              </div>
            );
          })}
        </>
      )}
    </AbsoluteFill>
  );
};

export const S21: React.FC = () => {
  const t = useT();
  const black = t >= 3.5 && t < 4.0;
  const big = t >= 4.0;
  return (
    <AbsoluteFill style={{ background: black || big ? "#000" : C.char }}>
      {t < 3.5 ? (
        <>
          <Stamp text="WED 16 SEP 1992 · 14:15" />
          <Center style={{ translate: "0px 30px" }}>
            <CRT width={1200} height={560} label="ARCHIVE · HM TREASURY">
              <NameCard t0={0.4} name="NORMAN LAMONT" role="CHANCELLOR OF THE EXCHEQUER" x={90} y={170} />
              <div style={{ position: "absolute", left: 90, top: 370, fontFamily: CN, fontSize: 48, color: C.white, opacity: ip(t, [1.5, 2.0], [0, 1]) }}>
                “明天，加到……”
              </div>
              <svg width={300} height={300} style={{ position: "absolute", right: 70, top: 110, opacity: ip(t, [0, 0.5], [0, 1]) }} viewBox="-150 -150 300 300">
                <circle r={130} fill="rgba(5,8,14,0.8)" stroke={C.red} strokeOpacity={0.6} strokeWidth={4} />
                {new Array(12).fill(0).map((_, i) => {
                  const a = (i / 12) * Math.PI * 2;
                  return <line key={i} x1={Math.sin(a) * 108} y1={-Math.cos(a) * 108} x2={Math.sin(a) * 124} y2={-Math.cos(a) * 124} stroke={C.white} strokeWidth={i % 3 ? 2 : 5} />;
                })}
                <line x1={0} y1={0} x2={Math.sin((2.25 / 12) * Math.PI * 2) * 62} y2={-Math.cos((2.25 / 12) * Math.PI * 2) * 62} stroke={C.white} strokeWidth={8} strokeLinecap="round" />
                <line x1={0} y1={0} x2={Math.sin((15 / 60) * Math.PI * 2) * 100} y2={-Math.cos((15 / 60) * Math.PI * 2) * 100} stroke={C.white} strokeWidth={5} strokeLinecap="round" />
                {(() => {
                  const a = (Math.floor(t * 2) / 60) * Math.PI * 2;
                  return <line x1={0} y1={0} x2={Math.sin(a) * 112} y2={-Math.cos(a) * 112} stroke={C.red} strokeWidth={2} />;
                })()}
                <circle r={8} fill={C.red} />
                <text y={70} textAnchor="middle" fill={C.dim} fontFamily={MONO} fontSize={20} letterSpacing={3}>
                  14:15
                </text>
              </svg>
            </CRT>
          </Center>
        </>
      ) : null}
      {big ? (
        <Center style={{ translate: `0px ${ip(t, [4.0, 4.15, 4.4], [0, 20, 0])}px` }}>
          <BigNum text="15%" color={C.red} size={620} scale={slam(t, 4.0, 2.4)} />
          <div style={{ fontFamily: MONO, fontSize: 40, color: C.white, letterSpacing: 16, opacity: ip(t, [4.6, 5.0], [0, 1]) }}>EFFECTIVE TOMORROW</div>
        </Center>
      ) : null}
    </AbsoluteFill>
  );
};

export const S22: React.FC = () => {
  const t = useT();
  const rt = useRealT();
  const beat = Math.floor(rt / BEAT);
  const cities = [
    ["LONDON", "14:30"],
    ["NEW YORK", "09:30"],
    ["FRANKFURT", "15:30"],
    ["TOKYO", "22:30"],
  ];
  const chambers = t > 7.0;
  const [city, time] = cities[beat % 4];
  const geo: Record<string, [number, number]> = {
    LONDON: [51.5, -0.13],
    "NEW YORK": [40.7, -74.0],
    FRANKFURT: [50.1, 8.7],
    TOKYO: [35.7, 139.7],
  };
  const [glat, glon] = geo[city];
  return (
    <AbsoluteFill style={{ background: C.char }}>
      {!chambers ? (
        <div style={{ position: "absolute", left: 960 - 470, top: 540 - 470, opacity: 0.55, scale: String(1 + 0.04 * Math.exp(-(rt - beat * BEAT) * 8)) }}>
          <Globe t={rt} r={430} lon0={glon - 6 + (rt - beat * BEAT) * 10} lat0={glat * 0.7} spin={0} arc={0} from={[glat, glon, ""]} color={C.red} hot />
        </div>
      ) : null}
      {!chambers ? (
        <Center>
          <div style={{ fontFamily: MONO, fontSize: 40, color: C.teal, letterSpacing: 12 }}>{time} LOCAL</div>
          <div style={{ fontFamily: MONO, fontWeight: 600, fontSize: 200, color: C.white, scale: String(slam(rt, beat * BEAT, 1.15)) }}>{city}</div>
          <div style={{ fontFamily: MONO, fontSize: 60, color: C.red, letterSpacing: 10 }}>SELL £ ▼</div>
        </Center>
      ) : (
        <Center>
          <Cylinder lit={Math.floor((rt - 2 * BAR) / BEAT) % 6} />
          <div style={{ fontFamily: MONO, fontSize: 50, color: C.red, letterSpacing: 14, marginTop: 10 }}>EMPTY</div>
        </Center>
      )}
      <ReserveBar level={ip(t, [0, 11], [0.3, 0.06])} />
    </AbsoluteFill>
  );
};

export const S23: React.FC = () => {
  const t = useT();
  const rt = useRealT();
  const beat = Math.floor(rt / BEAT);
  const shatter = t >= 8.0;
  const p = ip(t, [8.0, 11.5], [0, 1], outExpo);
  return (
    <AbsoluteFill style={{ background: C.char }}>
      {!shatter ? (
        <>
          <svg width={1700} height={720} style={{ position: "absolute", left: 110, top: 130, opacity: 0.45, overflow: "visible" }}>
            <line x1={0} x2={1700} y1={402 - ((2.778 - 2.7745) / 0.0115) * 402} y2={402 - ((2.778 - 2.7745) / 0.0115) * 402} stroke={C.red} strokeWidth={3} strokeDasharray="12 8" />
            <CandleSVG
              data={genCandles("s23", 12, 2.7802, 2.7786, 0.0016, { pin: 2.778, ramp: 3 })}
              shown={Math.min(12, beat + 1)}
              w={1700}
              h={720}
              lo={2.7745}
              hi={2.786}
              volH={300}
              pop={Math.exp(-(rt - beat * BEAT) * 10)}
            />
          </svg>
          <Center>
            {beat % 2 === 0 ? (
              <div style={{ fontFamily: CN, fontSize: 340, color: C.red, scale: String(slam(rt, beat * BEAT, 1.25)), textShadow: `0 0 50px ${C.red}` }}>卖</div>
            ) : (
              <Aberr amount={10}>
                <BigNum text="SELL" color={C.white} size={300} scale={slam(rt, beat * BEAT, 1.25)} />
              </Aberr>
            )}
          </Center>
          <ReserveBar level={ip(t, [0, 8], [0.06, 0])} />
          <div style={{ position: "absolute", left: 0, right: 0, top: 880, height: 8, background: C.red, opacity: Math.floor(t * 8) % 2 ? 1 : 0.4 }} />
        </>
      ) : (
        <AbsoluteFill>
          {/* shards of the red line */}
          {new Array(40).fill(0).map((_, i) => {
            const x0 = (i / 40) * W;
            const vx = (rnd(`vx${i}`) - 0.5) * 900;
            const vy = -200 + rnd(`vy${i}`) * 1100;
            return (
              <div
                key={i}
                style={{
                  position: "absolute",
                  left: x0 + vx * p,
                  top: 540 + vy * p * p,
                  width: 30 + rnd(`w${i}`) * 50,
                  height: 10,
                  background: C.red,
                  boxShadow: `0 0 16px ${C.red}`,
                  rotate: `${(rnd(`r${i}`) - 0.5) * 720 * p}deg`,
                  opacity: 1 - p * 0.7,
                }}
              />
            );
          })}
          {/* the 90-degree cliff */}
          <svg width={W} height={H} style={{ position: "absolute" }}>
            <polyline
              points={`120,300 700,330 1100,350 1150,${350 + ip(t, [8.3, 9.3], [0, 600], outExpo)} 1800,${350 + ip(t, [8.3, 9.3], [0, 650], outExpo)}`}
              fill="none"
              stroke={C.white}
              strokeWidth={6}
              style={{ filter: `drop-shadow(0 0 12px ${C.white})` }}
            />
          </svg>
          <Center style={{ translate: `${(rnd(Math.floor(t * 20)) - 0.5) * 30}px 0px` }}>
            <Aberr amount={12}>
              <BigNum text={ip(t, [8.0, 12], [2.778, 2.62]).toFixed(3)} color={C.red} size={220} />
            </Aberr>
            <div style={{ fontFamily: MONO, fontSize: 34, color: C.white, letterSpacing: 12, opacity: Math.floor(t * 10) % 2 ? 1 : 0.2 }}>
              DATA OVERLOAD · ERR_FLOOR_BREACHED
            </div>
          </Center>
        </AbsoluteFill>
      )}
    </AbsoluteFill>
  );
};

/* ------------------------------------------------------------------ */
/* Epilogue                                                            */
/* ------------------------------------------------------------------ */

export const S24: React.FC = () => {
  const t = useT();
  const flashes = [0.4, 0.7, 1.1, 1.5, 1.9, 2.4, 2.8, 3.3, 3.9, 4.4];
  const fl = flashes.reduce((m, f) => Math.max(m, ip(t, [f, f + 0.05, f + 0.2], [0, 1, 0])), 0);
  const broken = ip(t, [7.0, 7.9], [0, 1], outExpo);
  return (
    <AbsoluteFill style={{ background: "#05070C" }}>
      <Stamp text="WED 16 SEP 1992 · 19:30" />
      <AbsoluteFill style={{ flexDirection: "row", alignItems: "center", padding: "0 140px", gap: 100 }}>
        <div style={{ opacity: ip(t, [0.2, 1], [0, 1]), scale: "1.1" }}>
          <Lock closed={1} broken={broken} color={broken > 0 ? C.red : C.teal} />
        </div>
        <div>
          <div style={{ fontFamily: MONO, fontSize: 34, color: C.teal, letterSpacing: 8, opacity: ip(t, [2.6, 3.0], [0, 1]) }}>HM TREASURY · STATEMENT</div>
          {[
            ["英国退出欧洲汇率机制", 4.6],
            ["加息取消", 6.0],
            ["英镑自由浮动", 7.0],
          ].map(([txt, t0]) => (
            <div
              key={txt as string}
              style={{
                fontFamily: CN,
                fontSize: 82,
                color: C.white,
                marginTop: 26,
                opacity: ip(t, [t0 as number, (t0 as number) + 0.5], [0, 1]),
                translate: `${ip(t, [t0 as number, (t0 as number) + 0.6], [30, 0], outExpo)}px 0px`,
              }}
            >
              {txt}
            </div>
          ))}
        </div>
      </AbsoluteFill>
      <AbsoluteFill style={{ background: "linear-gradient(to top, rgba(70,110,150,0.32) 0%, rgba(70,110,150,0.12) 18%, transparent 30%)" }} />
      <svg width={W} height={H} style={{ position: "absolute" }}>
        {new Array(16).fill(0).map((_, i) => {
          const x = 40 + i * 122 + (rnd(`pc${i}`) - 0.5) * 40;
          const y = 915 + rnd(`py${i}`) * 50;
          const fi = flashes.findIndex((f) => t >= f && t < f + 0.25);
          const mine = fi >= 0 && (fi * 7) % 16 === i;
          const glow = mine ? ip(t, [flashes[fi], flashes[fi] + 0.04, flashes[fi] + 0.25], [0, 1, 0]) : 0;
          const camX = x + (rnd(`cx${i}`) - 0.5) * 30;
          const camY = y - 70 - rnd(`cy${i}`) * 30;
          return (
            <g key={i}>
              <ellipse cx={x} cy={y + 120} rx={78} ry={90} fill="#04060A" stroke="rgba(140,180,210,0.35)" strokeWidth={2} />
              <circle cx={x} cy={y} r={44} fill="#04060A" stroke="rgba(140,180,210,0.4)" strokeWidth={2} />
              <rect x={camX - 34} y={camY - 22} width={68} height={44} rx={6} fill="#0A0E15" stroke="rgba(120,160,190,0.3)" strokeWidth={2} />
              <rect x={camX - 12} y={camY - 40} width={24} height={18} fill="#0A0E15" stroke="rgba(120,160,190,0.3)" strokeWidth={2} />
              {glow > 0 ? <circle cx={camX} cy={camY - 32} r={20 + glow * 90} fill="#fff" opacity={glow * 0.9} style={{ filter: "blur(6px)" }} /> : null}
            </g>
          );
        })}
      </svg>
      <AbsoluteFill style={{ background: "#fff", opacity: fl * 0.75 }} />
    </AbsoluteFill>
  );
};

export const S25: React.FC = () => {
  const t = useT();
  const L = 160;
  const R = 1760;
  const top = 160;
  const bottom = 640;
  const y = (r: number) => rateY(r, top, bottom, 2.3, 3.0);
  const pts: [number, number][] = [
    [0, 2.95],
    [0.35, 2.82],
    [0.5, 2.778],
    [0.56, 2.65],
    [0.7, 2.55],
    [0.82, 2.48],
    [1, 2.41],
  ];
  const prog = ip(t, [0.1, 4.5], [0, 1], (u) => 1 - (1 - u) ** 2);
  const visible = pts.filter((p) => p[0] <= prog);
  {
    const j = pts.findIndex((p) => p[0] > prog);
    if (j > 0) {
      const [x0, r0] = pts[j - 1];
      const [x1, r1] = pts[j];
      visible.push([prog, r0 + ((prog - x0) / (x1 - x0)) * (r1 - r0)]);
    }
  }
  const poly = visible.map(([x, r]) => `${L + x * (R - L)},${y(r)}`).join(" ");
  const loss = ip(t, [5.4, 7.0], [0, 3.3e9], outExpo);
  return (
    <AbsoluteFill style={{ background: C.char }}>
      <svg width={W} height={H} style={{ position: "absolute" }}>
        <defs>
          <linearGradient id="s25-area" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0" stopColor={C.teal} stopOpacity={0.3} />
            <stop offset="1" stopColor={C.teal} stopOpacity={0} />
          </linearGradient>
        </defs>
        <YAxis x={L - 20} top={top} bottom={bottom} lo={2.3} hi={3.0} step={0.1} />
        {new Array(8).fill(0).map((_, i) => (
          <line key={i} x1={L} x2={R} y1={top + i * ((bottom - top) / 7)} y2={top + i * ((bottom - top) / 7)} stroke={C.white} strokeOpacity={0.05} />
        ))}
        {visible.length > 1 ? (
          <polygon
            points={`${L},${bottom} ${poly} ${L + visible[visible.length - 1][0] * (R - L)},${bottom}`}
            fill="url(#s25-area)"
          />
        ) : null}
        <line x1={L} x2={R} y1={y(2.778)} y2={y(2.778)} stroke={C.red} strokeDasharray="10 10" strokeOpacity={0.6} strokeWidth={3} />
        <text x={R - 120} y={y(2.778) - 16} fill={C.red} fontFamily={MONO} fontSize={30} opacity={0.7}>
          2.778
        </text>
        <polyline points={poly} fill="none" stroke={C.teal} strokeWidth={6} style={{ filter: `drop-shadow(0 0 10px ${C.teal})` }} />
        {[
          [0.82, 2.5, "2.50", 2.9],
          [1, 2.4, "2.40", 4.3],
        ].map(([x, r, lab, t0]) => (
          <g key={lab as string} opacity={ip(t, [t0 as number, (t0 as number) + 0.3], [0, 1])}>
            <circle cx={L + (x as number) * (R - L)} cy={y(r as number)} r={14} fill={C.red} style={{ filter: `drop-shadow(0 0 14px ${C.red})` }} />
            <text x={L + (x as number) * (R - L) - 40} y={y(r as number) + 64} fill={C.red} fontFamily={MONO} fontSize={44}>
              {lab}
            </text>
          </g>
        ))}
        <g opacity={ip(t, [4.5, 4.9], [0, 1])}>
          <line x1={1820} x2={1820} y1={y(2.778)} y2={y(2.41)} stroke={C.red} strokeWidth={4} />
          <line x1={1800} x2={1840} y1={y(2.778)} y2={y(2.778)} stroke={C.red} strokeWidth={4} />
          <line x1={1800} x2={1840} y1={y(2.41)} y2={y(2.41)} stroke={C.red} strokeWidth={4} />
          <text x={1790} y={(y(2.778) + y(2.41)) / 2 + 10} textAnchor="end" fill={C.red} fontFamily={MONO} fontWeight={700} fontSize={84} style={{ filter: `drop-shadow(0 0 16px ${C.redGlow})` }}>
            −13%
          </text>
          <text x={1790} y={(y(2.778) + y(2.41)) / 2 + 46} textAnchor="end" fill={C.dim} fontFamily={MONO} fontSize={22} letterSpacing={4}>
            VS ERM FLOOR
          </text>
        </g>
        <text x={L} y={bottom + 70} fill={C.dim} fontFamily={MONO} fontSize={28}>
          SEP 1992
        </text>
        <text x={R - 140} y={bottom + 70} fill={C.dim} fontFamily={MONO} fontSize={28}>
          OCT 1992
        </text>
      </svg>
      {t > 5.4 ? (
        <div style={{ position: "absolute", left: 0, right: 0, top: 760, textAlign: "center" }}>
          <span style={{ fontFamily: MONO, fontSize: 96, color: C.red, textShadow: `0 0 30px ${C.redGlow}` }}>-£{fmtInt(loss)}</span>
          <span style={{ fontFamily: CN, fontSize: 36, color: C.dim, marginLeft: 30 }}>英国财政部损失（估算）</span>
        </div>
      ) : null}
    </AbsoluteFill>
  );
};

export const S26: React.FC = () => {
  const t = useT();
  const gain = ip(t, [0.3, 3.0], [0, 1e9], (u) => 1 - (1 - u) ** 2);
  const dim = ip(t, [4.6, 5.2], [1, 0.18]);
  const bricks = 10;
  return (
    <AbsoluteFill style={{ background: "radial-gradient(ellipse at 50% 60%, #15120A 0%, #05070C 70%)" }}>
      <Floor3D t={t} col={GOLD} top={760} opacity={0.22 * dim} speed={40} />
      <Tilt rx={16} ry={-22 + t * 1.2} z={-80}>
        <div style={{ position: "absolute", left: 960, top: 820, transformStyle: "preserve-3d", opacity: dim }}>
          {new Array(bricks).fill(0).map((_, i) => {
            const th = (i + 0.5) / bricks;
            const on = gain / 1e9 >= th;
            const tOn = 0.3 + 2.7 * (1 - Math.sqrt(1 - th));
            const drop = on ? Math.exp(-Math.max(0, t - tOn) * 12) : 1;
            const col = i % 2;
            const row = Math.floor(i / 2);
            return (
              <div
                key={i}
                style={{
                  position: "absolute",
                  left: (col ? 20 : -300),
                  top: -row * 74 - 70 - drop * 260,
                  opacity: on ? 1 - drop * 0.6 : 0,
                  transformStyle: "preserve-3d",
                }}
              >
                <Box3D
                  w={280}
                  h={70}
                  d={140}
                  col={GOLD}
                  label={<span style={{ fontFamily: MONO, fontSize: 22, color: "#3A2A08", fontWeight: 700, letterSpacing: 3 }}>$100M</span>}
                />
              </div>
            );
          })}
        </div>
      </Tilt>
      <div style={{ position: "absolute", left: 0, right: 0, top: 150, textAlign: "center", opacity: ip(t, [0, 0.4], [0, 1]) * ip(t, [4.6, 5.2], [1, 0.4]) }}>
        <div style={{ fontFamily: MONO, fontWeight: 700, fontSize: 150, color: "#F4ECD2", textShadow: extrude(GOLD, 12) }}>+${fmtInt(gain)}</div>
        <div style={{ fontFamily: MONO, fontSize: 28, letterSpacing: 12, color: GOLD, opacity: 0.8 }}>QUANTUM FUND · PROFIT</div>
      </div>
      <Center style={{ translate: "0px 120px" }}>
        <div
          style={{
            fontFamily: SERIF,
            fontWeight: 700,
            fontSize: 92,
            color: C.white,
            textAlign: "center",
            letterSpacing: 3,
            opacity: ip(t, [5.0, 6.0], [0, 1]),
            textShadow: "0 0 40px rgba(0,0,0,0.9)",
          }}
        >
          THE MAN WHO BROKE
          <br />
          THE BANK OF ENGLAND
        </div>
      </Center>
    </AbsoluteFill>
  );
};

export const S27: React.FC = () => {
  const t = useT();
  const lines: [number, string, string][] = [
    [0.3, "国家意志，可以和市场对抗一时，", C.white],
    [2.0, "却扭转不了冰冷的经济规律。", C.white],
    [3.8, "没有永远不倒的帝国。", C.white],
    [5.4, "只有永远流动、永远在寻找裂缝的——", C.white],
    [6.9, "资本。", C.white],
  ];
  const fadeAll = ip(t, [8.2, 8.9], [1, 0]);
  return (
    <AbsoluteFill style={{ background: "#03050A" }}>
      <AbsoluteFill style={{ scale: String(ip(t, [0, 9], [1.25, 1.0])), opacity: ip(t, [0, 1], [0, 0.55]) * fadeAll }}>
        <AbsoluteFill style={{ background: `linear-gradient(#03050A, ${C.bg})` }} />
        <SkylineDetailed seed="london-end" t={t} baseY={H + 60} />
        <svg width={W} height={H} style={{ position: "absolute" }}>
          {new Array(14).fill(0).map((_, i) => {
            const y0 = 120 + i * 62 + (rnd(`fy${i}`) - 0.5) * 40;
            const a = 80 + rnd(`fa${i}`) * 160;
            const sp = 260 + rnd(`fs${i}`) * 260;
            const col = i % 5 === 2 ? C.red : C.teal;
            return (
              <path
                key={i}
                d={`M -100 ${y0} C 500 ${y0 + a}, 1300 ${y0 - a}, 2020 ${y0 + a * 0.4}`}
                fill="none"
                stroke={col}
                strokeWidth={3}
                strokeOpacity={0.9}
                strokeDasharray="160 520"
                strokeDashoffset={-t * sp - rnd(`fo${i}`) * 680}
                style={{ filter: `drop-shadow(0 0 6px ${col})` }}
              />
            );
          })}
        </svg>
        <Rain count={220} opacity={0.35} speed={0.25} />
      </AbsoluteFill>
      <AbsoluteFill style={{ background: "rgba(3,5,10,0.45)" }} />
      <Center style={{ opacity: fadeAll }}>
        {lines.map(([t0, txt, color]) => (
          <div
            key={txt}
            style={{
              fontFamily: CN,
              fontSize: txt === "资本。" ? 96 : 54,
              color,
              letterSpacing: txt === "资本。" ? 30 : 6,
              marginTop: txt === "资本。" ? 40 : 18,
              opacity: ip(t, [t0, t0 + 0.8], [0, 1]),
            }}
          >
            {txt}
          </div>
        ))}
      </Center>
    </AbsoluteFill>
  );
};

export const SHOT_COMPONENTS: Record<string, React.FC> = {
  S01, S02, S03, S04, S05, S06, S07, S08, S09, S10, S11, S12, S13, S14,
  S15, S16, S17, S18, S19, S20, S21, S22, S23, S24, S25, S26, S27,
};
