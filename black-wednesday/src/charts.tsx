/** Stock-terminal style charts: candlesticks with volume bars and a moving average. */
import React from "react";
import { C, MONO, rnd } from "./ui";

export type OHLC = { o: number; h: number; l: number; c: number; v: number };

/**
 * Deterministic candle series drifting from `from` to `to`.
 * `size` is a typical candle body in price units; `pin` keeps every low at or above a floor;
 * `ramp` grows volume toward the end of the series.
 */
export const genCandles = (
  seed: string,
  n: number,
  from: number,
  to: number,
  size: number,
  opts: { pin?: number; ramp?: number; curve?: number } = {},
): OHLC[] => {
  const out: OHLC[] = [];
  const curve = opts.curve ?? 0.3;
  let prev = from;
  for (let i = 0; i < n; i++) {
    const u = n === 1 ? 1 : i / (n - 1);
    const mid = from + (to - from) * (u * (1 - curve + curve * u)) + Math.sin(i * 1.7 + seed.length) * size * 0.4;
    const o = prev + (rnd(`${seed}o${i}`) - 0.5) * size * 0.3;
    let c = mid + (rnd(`${seed}c${i}`) - 0.6) * size;
    let h = Math.max(o, c) + rnd(`${seed}h${i}`) * size * 0.6;
    let l = Math.min(o, c) - rnd(`${seed}l${i}`) * size * 0.6;
    let oo = o;
    if (opts.pin !== undefined) {
      const p = opts.pin;
      c = Math.max(c, p + size * 0.05);
      oo = Math.max(oo, p + size * 0.05);
      l = Math.max(l, p);
      h = Math.max(h, Math.max(oo, c) + size * 0.1);
    }
    const v = 0.25 + rnd(`${seed}v${i}`) * 0.45 + (opts.ramp ?? 0) * u * u * u + (c < oo ? 0.15 : 0);
    out.push({ o: oo, h, l, c, v });
    prev = c;
  }
  return out;
};

export const CandleSVG: React.FC<{
  data: OHLC[];
  shown: number;
  w: number;
  h: number;
  lo: number;
  hi: number;
  volH?: number;
  ma?: number;
  up?: string;
  down?: string;
  maColor?: string;
  pop?: number;
}> = ({ data, shown, w, h, lo, hi, volH = 0, ma = 0, up = C.teal, down = C.red, maColor = "#E2C275", pop = 0 }) => {
  const n = data.length;
  const ph = volH ? h - volH - 18 : h;
  const y = (v: number) => ph - ((v - lo) / (hi - lo)) * ph;
  const step = w / n;
  const bw = Math.max(3, step * 0.62);
  const vis = data.slice(0, Math.max(0, Math.min(n, Math.floor(shown))));
  const vmax = Math.max(...data.map((d) => d.v));
  const maPts: string[] = [];
  if (ma > 1) {
    vis.forEach((_, i) => {
      if (i < ma - 1) return;
      let s = 0;
      for (let k = i - ma + 1; k <= i; k++) s += vis[k].c;
      maPts.push(`${i * step + step / 2},${y(s / ma)}`);
    });
  }
  return (
    <g>
      {vis.map((d, i) => {
        const isUp = d.c >= d.o;
        const col = isUp ? up : down;
        const x = i * step + (step - bw) / 2;
        const last = i === vis.length - 1;
        const grow = last ? 1 + pop * 0.5 : 1;
        return (
          <g key={i}>
            <line x1={x + bw / 2} x2={x + bw / 2} y1={y(d.h)} y2={y(d.l)} stroke={col} strokeWidth={Math.max(1.5, bw * 0.12)} />
            <rect
              x={x - (bw * (grow - 1)) / 2}
              y={y(Math.max(d.o, d.c))}
              width={bw * grow}
              height={Math.max(2, Math.abs(y(d.o) - y(d.c)))}
              fill={isUp ? "transparent" : col}
              stroke={col}
              strokeWidth={isUp ? Math.max(1.5, bw * 0.12) : 0}
              style={last && pop > 0 ? { filter: `drop-shadow(0 0 ${8 + pop * 20}px ${col})` } : undefined}
            />
            {volH ? <rect x={x} y={h - (d.v / vmax) * volH} width={bw} height={(d.v / vmax) * volH} fill={col} opacity={0.55} /> : null}
          </g>
        );
      })}
      {maPts.length > 1 ? <polyline points={maPts.join(" ")} fill="none" stroke={maColor} strokeWidth={2.5} strokeOpacity={0.9} /> : null}
      {volH ? <line x1={0} x2={w} y1={ph + 9} y2={ph + 9} stroke={C.white} strokeOpacity={0.12} /> : null}
      {volH ? (
        <text x={4} y={ph + 34} fill={C.dim} fontFamily={MONO} fontSize={16} letterSpacing={3}>
          VOL
        </text>
      ) : null}
    </g>
  );
};
